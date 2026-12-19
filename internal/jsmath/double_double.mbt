///|
/// An unevaluated sum `hi + lo` of two doubles with `|lo|` at most half a
/// unit in the last place of `hi`: about 106 bits of precision.
#valtype
priv struct DD {
  hi : Double
  lo : Double
}

// The arithmetic comes in two forms. The functions ending in `_hi` take
// double-doubles as pairs of doubles and return the high half of the
// result, leaving its low half in `low`: an out-parameter, read right
// after the call. They allocate nothing, which matters on the JavaScript
// backend, where every `DD` is an object and the series below make
// hundreds of them per call. The `DD` methods wrap them, and both forms
// round every operation the same way.

///|
/// The low half of the last result of a `_hi` function.
let low : Ref[Double] = { val: 0.0, }

///|
/// The exact sum of two doubles.
fn two_sum_hi(a : Double, b : Double) -> Double {
  let s = a + b
  let bb = s - a
  low.val = a - (s - bb) + (b - bb)
  s
}

///|
/// The exact sum of two doubles when `|a| >= |b|`.
fn quick_two_sum_hi(a : Double, b : Double) -> Double {
  let s = a + b
  low.val = b - (s - a)
  s
}

///|
/// The exact product of two doubles, each split into two halves of 26
/// bits (Dekker).
fn two_prod_hi(a : Double, b : Double) -> Double {
  let p = a * b
  let t = 134217729.0 * a
  let ah = t - (t - a)
  let al = a - ah
  let t = 134217729.0 * b
  let bh = t - (t - b)
  let bl = b - bh
  low.val = ah * bh - p + ah * bl + al * bh + al * bl
  p
}

///|
/// `(a_hi + a_lo) + (b_hi + b_lo)`.
fn add_hi(a_hi : Double, a_lo : Double, b_hi : Double, b_lo : Double) -> Double {
  let s_hi = two_sum_hi(a_hi, b_hi)
  let s_lo = low.val
  let t_hi = two_sum_hi(a_lo, b_lo)
  let t_lo = low.val
  let s_hi = quick_two_sum_hi(s_hi, s_lo + t_hi)
  let s_lo = low.val
  quick_two_sum_hi(s_hi, s_lo + t_lo)
}

///|
/// `(a_hi + a_lo) * (b_hi + b_lo)`.
fn mul_hi(a_hi : Double, a_lo : Double, b_hi : Double, b_lo : Double) -> Double {
  let p_hi = two_prod_hi(a_hi, b_hi)
  let p_lo = low.val
  quick_two_sum_hi(p_hi, p_lo + (a_hi * b_lo + a_lo * b_hi))
}

///|
/// `(hi + lo) / divisor`.
fn div_double_hi(hi : Double, lo : Double, divisor : Double) -> Double {
  let q1 = hi / divisor
  let p_hi = two_prod_hi(q1, divisor)
  let p_lo = low.val
  let r_hi = add_hi(hi, lo, -p_hi, -p_lo)
  let r_lo = low.val
  let q2 = r_hi / divisor
  let p_hi = two_prod_hi(q2, divisor)
  let p_lo = low.val
  let r_hi = add_hi(r_hi, r_lo, -p_hi, -p_lo)
  let q3 = r_hi / divisor
  let q_hi = quick_two_sum_hi(q1, q2)
  let q_lo = low.val
  add_hi(q_hi, q_lo, q3, 0.0)
}

///|
/// The double-double whose high half `hi` a `_hi` function just
/// returned.
fn with_low(hi : Double) -> DD {
  { hi, lo: low.val, }
}

///|
/// The exact sum of two doubles.
fn two_sum(a : Double, b : Double) -> DD {
  with_low(two_sum_hi(a, b))
}

///|
/// The exact sum of two doubles when `|a| >= |b|`.
fn quick_two_sum(a : Double, b : Double) -> DD {
  with_low(quick_two_sum_hi(a, b))
}

///|
/// The exact product of two doubles.
fn two_prod(a : Double, b : Double) -> DD {
  with_low(two_prod_hi(a, b))
}

///|
fn DD::from_double(value : Double) -> DD {
  { hi: value, lo: 0.0, }
}

///|
fn DD::add(self : DD, other : DD) -> DD {
  with_low(add_hi(self.hi, self.lo, other.hi, other.lo))
}

///|
fn DD::neg(self : DD) -> DD {
  { hi: -self.hi, lo: -self.lo, }
}

///|
fn DD::mul(self : DD, other : DD) -> DD {
  with_low(mul_hi(self.hi, self.lo, other.hi, other.lo))
}

///|
fn DD::to_double(self : DD) -> Double {
  self.hi + self.lo
}
