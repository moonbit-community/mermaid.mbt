// atan2, acos and asin as V8 computes them. Like sin and cos they come
// from llvm-libc and are correctly rounded, so they are evaluated here in
// double-double arithmetic and rounded once. (llvm-libc's atan is not
// correctly rounded and is not ported.)

///|
let dd_pi : DD = { hi: 3.141592653589793, lo: 1.2246467991473532e-16, }

///|
let dd_pio2 : DD = { hi: 1.5707963267948966, lo: 6.123233995736766e-17, }

///|
/// `(a_hi + a_lo) / (b_hi + b_lo)`, leaving the low half in `low`.
fn div_hi(a_hi : Double, a_lo : Double, b_hi : Double, b_lo : Double) -> Double {
  let q1 = a_hi / b_hi
  let m_hi = mul_hi(b_hi, b_lo, q1, 0.0)
  let m_lo = low.val
  let r_hi = add_hi(a_hi, a_lo, -m_hi, -m_lo)
  let r_lo = low.val
  let q2 = r_hi / b_hi
  let m_hi = mul_hi(b_hi, b_lo, q2, 0.0)
  let m_lo = low.val
  let r_hi = add_hi(r_hi, r_lo, -m_hi, -m_lo)
  let q3 = r_hi / b_hi
  let q_hi = quick_two_sum_hi(q1, q2)
  let q_lo = low.val
  add_hi(q_hi, q_lo, q3, 0.0)
}

///|
fn DD::div(self : DD, other : DD) -> DD {
  with_low(div_hi(self.hi, self.lo, other.hi, other.lo))
}

///|
/// The square root of `hi + lo`, leaving the low half in `low`.
fn sqrt_hi(hi : Double, lo : Double) -> Double {
  if hi <= 0.0 {
    low.val = 0.0
    return 0.0
  }
  let x = 1.0 / hi.sqrt()
  let ax = hi * x
  let p_hi = two_prod_hi(ax, ax)
  let p_lo = low.val
  let rest = add_hi(hi, lo, -p_hi, -p_lo) * (x * 0.5)
  // One more Newton step keeps the full 106 bits.
  let first_hi = two_sum_hi(ax, rest)
  let first_lo = low.val
  let m_hi = mul_hi(first_hi, first_lo, first_hi, first_lo)
  let m_lo = low.val
  let correction = add_hi(hi, lo, -m_hi, -m_lo) * (x * 0.5)
  add_hi(first_hi, first_lo, correction, 0.0)
}

///|
/// The arctangent of `t_hi + t_lo`, `0 <= t <= 1`, leaving the low half
/// in `low`.
fn atan_unit_hi(t_hi : Double, t_lo : Double) -> Double {
  // Halve the angle three times, then sum the Taylor series.
  let mut t_hi = t_hi
  let mut t_lo = t_lo
  for _ in 0..<3 {
    // t / (1 + sqrt(1 + t^2))
    let s_hi = mul_hi(t_hi, t_lo, t_hi, t_lo)
    let s_lo = low.val
    let s_hi = add_hi(1.0, 0.0, s_hi, s_lo)
    let s_lo = low.val
    let s_hi = sqrt_hi(s_hi, s_lo)
    let s_lo = low.val
    let s_hi = add_hi(1.0, 0.0, s_hi, s_lo)
    let s_lo = low.val
    t_hi = div_hi(t_hi, t_lo, s_hi, s_lo)
    t_lo = low.val
  }
  let square_hi = mul_hi(t_hi, t_lo, t_hi, t_lo)
  let square_lo = -low.val
  let square_hi = -square_hi
  let mut term_hi = t_hi
  let mut term_lo = t_lo
  let mut sum_hi = t_hi
  let mut sum_lo = t_lo
  for k in 1..<40 {
    term_hi = mul_hi(term_hi, term_lo, square_hi, square_lo)
    term_lo = low.val
    let part_hi = div_double_hi(term_hi, term_lo, (2 * k + 1).to_double())
    let part_lo = low.val
    sum_hi = add_hi(sum_hi, sum_lo, part_hi, part_lo)
    sum_lo = low.val
    if part_hi.abs() < 1.0e-36 * sum_hi.abs() {
      break
    }
  }
  mul_hi(sum_hi, sum_lo, 8.0, 0.0)
}

///|
/// `atan(i / 64)` for `i` from 0 to 64, high halves.
let atan_sixty_fourths_hi : FixedArray[Double] = FixedArray::makei(65, i => {
  atan_table[i].1.reinterpret_as_double()
})

///|
/// `atan(i / 64)` for `i` from 0 to 64, low halves.
let atan_sixty_fourths_lo : FixedArray[Double] = FixedArray::makei(65, i => {
  atan_table[i].0.reinterpret_as_double()
})

///|
/// The arctangent of `t_hi + t_lo`, `0 <= t <= 1`, leaving the low half
/// in `low`, to about 80 bits rather than 106: `atan(i / 64)` from the
/// table plus the arctangent of what is left, `|u| <= 1/128`, from seven
/// terms of its series. NaN when `t` is outside the range where that
/// holds (tiny, or not a number).
fn atan_unit_fast_hi(t_hi : Double, t_lo : Double) -> Double {
  if !(t_hi >= 1.0e-180 && t_hi < 1.0078125) {
    low.val = 0.0
    return 0.0 / 0.0
  }
  let i = (64.0 * t_hi + 0.5).floor()
  let c = i * 0.015625
  // u = (t - c) / (1 + c t); `t_hi - c` is exact (Sterbenz).
  let num_hi = two_sum_hi(t_hi - c, t_lo)
  let num_lo = low.val
  let p_hi = two_prod_hi(c, t_hi)
  let p_lo = low.val
  let den_hi = add_hi(1.0, 0.0, p_hi, p_lo + c * t_lo)
  let den_lo = low.val
  let u_hi = div_hi(num_hi, num_lo, den_hi, den_lo)
  let u_lo = low.val
  // atan(u) = u (1 - s/3 + s^2 w) with s = u^2, |s| <= 2^-14: s/3 in
  // double-double, s^2 w (below 2^-30) in doubles.
  let s_hi = mul_hi(u_hi, u_lo, u_hi, u_lo)
  let s_lo = low.val
  let a_hi = mul_hi(s_hi, s_lo, 0.3333333333333333, 1.850371707708594e-17)
  let a_lo = low.val
  let w = 0.2 -
    s_hi *
    (
      0.14285714285714285 -
      s_hi * (0.1111111111111111 - s_hi * (0.09090909090909091 - s_hi / 13.0))
    )
  let q_hi = add_hi(-a_hi, -a_lo, s_hi * s_hi * w, 0.0)
  let q_lo = low.val
  let r_hi = mul_hi(u_hi, u_lo, q_hi, q_lo)
  let r_lo = low.val
  let r_hi = add_hi(u_hi, u_lo, r_hi, r_lo)
  let r_lo = low.val
  let index = i.to_int()
  add_hi(atan_sixty_fourths_hi[index], atan_sixty_fourths_lo[index], r_hi, r_lo)
}

///|
/// `hi + lo` rounded to a double when every number within `2^-66` of it,
/// relatively, rounds the same way, and NaN when it may not.
///
/// The fast arctangent is good to about `2^-80`, so a double it rounds to
/// this way is the correctly rounded one, and so is the double the slow
/// series (`2^-100` or better) rounds to: the two agree bit for bit.
fn rounded_if_clear(hi : Double, lo : Double) -> Double {
  let margin = hi.abs() * 1.3552527156068805e-20
  let rounded = hi + (lo + margin)
  if rounded == hi + (lo - margin) && hi.abs() >= 1.0e-180 {
    rounded
  } else {
    0.0 / 0.0
  }
}

///|
/// The arctangent of `numerator / denominator` for non-negative arguments
/// that are not both zero, an angle in `[0, pi/2]`, or `pi` less it when
/// `from_pi`, leaving the low half in `low`. `fast` picks the arctangent
/// of the table over the slow series.
fn angle_hi(
  numerator_hi : Double,
  numerator_lo : Double,
  denominator_hi : Double,
  denominator_lo : Double,
  from_pi : Bool,
  fast : Bool,
) -> Double {
  let atan_unit = (t_hi : Double, t_lo : Double) => {
    if fast {
      atan_unit_fast_hi(t_hi, t_lo)
    } else {
      atan_unit_hi(t_hi, t_lo)
    }
  }
  let angle_hi = if numerator_hi <= denominator_hi {
    let q_hi = div_hi(
      numerator_hi, numerator_lo, denominator_hi, denominator_lo,
    )
    atan_unit(q_hi, low.val)
  } else {
    let q_hi = div_hi(
      denominator_hi, denominator_lo, numerator_hi, numerator_lo,
    )
    let a_hi = atan_unit(q_hi, low.val)
    add_hi(dd_pio2.hi, dd_pio2.lo, -a_hi, -low.val)
  }
  if from_pi {
    add_hi(dd_pi.hi, dd_pi.lo, -angle_hi, -low.val)
  } else {
    angle_hi
  }
}

///|
/// `angle_hi` rounded to a double: from the fast arctangent when that is
/// clear, else from the slow series.
fn angle(
  numerator_hi : Double,
  numerator_lo : Double,
  denominator_hi : Double,
  denominator_lo : Double,
  from_pi : Bool,
) -> Double {
  let fast_hi = angle_hi(
    numerator_hi, numerator_lo, denominator_hi, denominator_lo, from_pi, true,
  )
  let rounded = rounded_if_clear(fast_hi, low.val)
  if !rounded.is_nan() {
    return rounded
  }
  let slow_hi = angle_hi(
    numerator_hi, numerator_lo, denominator_hi, denominator_lo, from_pi, false,
  )
  slow_hi + low.val
}

///|
/// `sqrt(1 - x^2)` from the two exact factors, leaving the low half in
/// `low`.
fn cofactor_hi(x : Double) -> Double {
  let a_hi = two_sum_hi(1.0, -x)
  let a_lo = low.val
  let b_hi = two_sum_hi(1.0, x)
  let b_lo = low.val
  let m_hi = mul_hi(a_hi, a_lo, b_hi, b_lo)
  sqrt_hi(m_hi, low.val)
}

///|
/// `Math.atan2` as V8 computes it.
pub fn atan2(y : Double, x : Double) -> Double {
  if x.is_nan() || y.is_nan() {
    return x + y
  }
  let y_negative = y.reinterpret_as_int64() < 0L
  let x_negative = x.reinterpret_as_int64() < 0L
  let signed = (angle : Double) => if y_negative { -angle } else { angle }
  if y == 0.0 {
    return if x_negative { signed(dd_pi.to_double()) } else { y }
  }
  if x == 0.0 {
    return signed(dd_pio2.to_double())
  }
  if x.is_inf() {
    return if y.is_inf() {
      signed(if x_negative { 2.356194490192345 } else { 0.7853981633974483 })
    } else if x_negative {
      signed(dd_pi.to_double())
    } else {
      signed(0.0)
    }
  }
  if y.is_inf() {
    return signed(dd_pio2.to_double())
  }
  signed(angle(y.abs(), 0.0, x.abs(), 0.0, x_negative))
}

///|
/// `Math.acos` as V8 computes it.
pub fn acos(x : Double) -> Double {
  if x.is_nan() || x.abs() > 1.0 {
    return 0x7ff8000000000000L.reinterpret_as_double()
  }
  if x == 1.0 {
    return 0.0
  }
  if x == -1.0 {
    return dd_pi.to_double()
  }
  if x == 0.0 {
    return dd_pio2.to_double()
  }
  let sine_hi = cofactor_hi(x)
  angle(sine_hi, low.val, x.abs(), 0.0, x < 0.0)
}

///|
/// `Math.asin` as V8 computes it.
pub fn asin(x : Double) -> Double {
  if x.is_nan() || x.abs() > 1.0 {
    return 0x7ff8000000000000L.reinterpret_as_double()
  }
  // Zero keeps its sign.
  if x == 0.0 {
    return x
  }
  let signed = (angle : Double) => if x < 0.0 { -angle } else { angle }
  if x.abs() == 1.0 {
    return signed(dd_pio2.to_double())
  }
  let cosine_hi = cofactor_hi(x)
  signed(angle(x.abs(), 0.0, cosine_hi, low.val, false))
}

///|
/// `Math.hypot` of two numbers as V8 computes it: scaled by the larger
/// magnitude and summed with Kahan compensation.
pub fn hypot(a : Double, b : Double) -> Double {
  if a.is_inf() || b.is_inf() {
    return 0x7ff0000000000000L.reinterpret_as_double()
  }
  if a.is_nan() || b.is_nan() {
    return 0x7ff8000000000000L.reinterpret_as_double()
  }
  let a = a.abs()
  let b = b.abs()
  let max = if a > b { a } else { b }
  if max == 0.0 {
    return 0.0
  }
  let mut sum = 0.0
  let mut compensation = 0.0
  for value in [a, b] {
    let n = value / max
    let summand = n * n - compensation
    let preliminary = sum + summand
    compensation = preliminary - sum - summand
    sum = preliminary
  }
  sum.sqrt() * max
}
