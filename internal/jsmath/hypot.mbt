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
