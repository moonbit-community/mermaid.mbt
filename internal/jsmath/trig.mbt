// sin and cos as V8 computes them. V8 takes its trigonometric functions
// from llvm-libc, whose sin and cos are correctly rounded, while fdlibm
// and the platform libm round a few percent of arguments the other way.
// d3 prints coordinates at full precision, so that last bit shows up in
// the output.
//
// Here the functions are evaluated in double-double arithmetic, about 106
// bits, and rounded once at the end.

///|
/// pi/2 as an expansion of four doubles.
let pio2 : FixedArray[Double] = [
  1.5707963267948966, 6.123233995736766e-17, -1.4973849048591698e-33, 5.562271104316826e-50,
]

///|
/// Reduce `x` modulo pi/2: returns `(n, r)` with `x = n * pi/2 + r` and
/// `|r| <= pi/4`. Only the low two bits of `n` matter.
fn reduce(x : Double) -> (Int32, DD) {
  let n = (x * 0.6366197723675814).round()
  if n == 0.0 {
    return (0, DD::from_double(x))
  }
  let mut r_hi = x
  let mut r_lo = 0.0
  for part in pio2 {
    let p_hi = two_prod_hi(n, part)
    let p_lo = low.val
    r_hi = add_hi(r_hi, r_lo, -p_hi, -p_lo)
    r_lo = low.val
  }
  // Keep the quadrant small enough for an Int whatever the magnitude.
  let quadrant = n - (n / 4.0).floor() * 4.0
  (quadrant.to_int(), { hi: r_hi, lo: r_lo, })
}

///|
/// The Taylor series of sine at `r`, `|r| <= pi/4`.
fn sin_series(r : DD) -> DD {
  let r2_hi = mul_hi(r.hi, r.lo, r.hi, r.lo)
  let r2_lo = low.val
  let mut term_hi = r.hi
  let mut term_lo = r.lo
  let mut sum_hi = term_hi
  let mut sum_lo = term_lo
  for k in 1..<20 {
    term_hi = mul_hi(term_hi, term_lo, r2_hi, r2_lo)
    term_lo = low.val
    term_hi = div_double_hi(
      term_hi,
      term_lo,
      -((2 * k).to_double() * (2 * k + 1).to_double()),
    )
    term_lo = low.val
    sum_hi = add_hi(sum_hi, sum_lo, term_hi, term_lo)
    sum_lo = low.val
    if term_hi.abs() < 1.0e-36 {
      break
    }
  }
  { hi: sum_hi, lo: sum_lo, }
}

///|
/// The Taylor series of cosine at `r`, `|r| <= pi/4`.
fn cos_series(r : DD) -> DD {
  let r2_hi = mul_hi(r.hi, r.lo, r.hi, r.lo)
  let r2_lo = low.val
  let mut term_hi = 1.0
  let mut term_lo = 0.0
  let mut sum_hi = term_hi
  let mut sum_lo = term_lo
  for k in 1..<20 {
    term_hi = mul_hi(term_hi, term_lo, r2_hi, r2_lo)
    term_lo = low.val
    term_hi = div_double_hi(
      term_hi,
      term_lo,
      -((2 * k - 1).to_double() * (2 * k).to_double()),
    )
    term_lo = low.val
    sum_hi = add_hi(sum_hi, sum_lo, term_hi, term_lo)
    sum_lo = low.val
    if term_hi.abs() < 1.0e-36 {
      break
    }
  }
  { hi: sum_hi, lo: sum_lo, }
}

///|
/// `Math.sin`.
pub fn sin(x : Double) -> Double {
  if x == 0.0 || x != x {
    return x
  }
  if x.is_inf() {
    return x - x
  }
  let (n, r) = reduce(x)
  match n & 3 {
    0 => sin_series(r).to_double()
    1 => cos_series(r).to_double()
    2 => -sin_series(r).to_double()
    _ => -cos_series(r).to_double()
  }
}

///|
/// `Math.cos`.
pub fn cos(x : Double) -> Double {
  if x != x {
    return x
  }
  if x.is_inf() {
    return x - x
  }
  let (n, r) = reduce(x)
  match n & 3 {
    0 => cos_series(r).to_double()
    1 => -sin_series(r).to_double()
    2 => -cos_series(r).to_double()
    _ => sin_series(r).to_double()
  }
}
