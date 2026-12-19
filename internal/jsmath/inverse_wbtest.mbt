///|
/// Park and Miller's generator: 31 random bits a draw, exact in doubles.
priv struct Draws {
  mut state : Double
}

///|
/// A double in `[0, 1)` with 62 random bits.
fn Draws::next(self : Draws) -> Double {
  let draw = () => {
    self.state = self.state * 16807.0 % 2147483647.0
    self.state
  }
  let high = draw()
  let low = draw()
  (high + low / 2147483648.0) / 2147483648.0
}

///|
test "the table holds atan(i / 64) as the slow series computes it" {
  for i in 0..<=64 {
    let slow_hi = atan_unit_hi(i.to_double() / 64.0, 0.0)
    let slow_lo = low.val
    let difference = add_hi(
      slow_hi,
      slow_lo,
      -atan_sixty_fourths_hi[i],
      -atan_sixty_fourths_lo[i],
    )
    assert_true(difference.abs() <= slow_hi * 1.0e-31)
  }
}

///|
test "the fast arctangent is good to 2^-78" {
  let draws = Draws::{ state: 20261212.0, }
  let mut worst = 0.0
  for n in 0..<20000 {
    // Uniform in [0, 1], then spread over binades down to 2^-40.
    let mut t = draws.next()
    if n % 2 == 1 {
      for _ in 0..<(n % 41) {
        t *= 0.5
      }
    }
    if t < 1.0e-180 {
      continue
    }
    let fast_hi = atan_unit_fast_hi(t, 0.0)
    let fast_lo = low.val
    let slow_hi = atan_unit_hi(t, 0.0)
    let slow_lo = low.val
    let error = add_hi(fast_hi, fast_lo, -slow_hi, -slow_lo) / slow_hi
    if error.abs() > worst {
      worst = error.abs()
    }
  }
  // 2^-78
  assert_true(worst < 3.308722450212111e-24)
}

///|
test "acos, asin and atan2 round as the slow series does" {
  let draws = Draws::{ state: 4242.0, }
  let slow = (n_hi, n_lo, d_hi, d_lo, from_pi) => {
    let hi = angle_hi(n_hi, n_lo, d_hi, d_lo, from_pi, false)
    hi + low.val
  }
  for _ in 0..<20000 {
    let x = 2.0 * draws.next() - 1.0
    let sine_hi = cofactor_hi(x)
    let sine_lo = low.val
    assert_eq(acos(x), slow(sine_hi, sine_lo, x.abs(), 0.0, x < 0.0))
    let sign = if x < 0.0 { -1.0 } else { 1.0 }
    assert_eq(asin(x), sign * slow(x.abs(), 0.0, sine_hi, sine_lo, false))
    let y = 2.0 * draws.next() - 1.0
    let sign = if y < 0.0 { -1.0 } else { 1.0 }
    assert_eq(atan2(y, x), sign * slow(y.abs(), 0.0, x.abs(), 0.0, x < 0.0))
  }
}
