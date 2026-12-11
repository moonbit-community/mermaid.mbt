///|
/// The double next to `x` towards +∞ (`up`) or -∞, for finite `x > 0`.
fn neighbour(x : Double, up : Bool) -> Double {
  let bits = x.reinterpret_as_int64()
  (if up { bits + 1L } else { bits - 1L }).reinterpret_as_double()
}

///|
fn check_exact(x : Double, k : Int32) -> Unit raise {
  match scaled_round_exact(x, k) {
    Some(n) =>
      if BigInt::from_int64(n) != scaled_round(x, k) {
        fail(
          "scaled_round_exact(\{x}, \{k}) = \{n}, want \{scaled_round(x, k)}",
        )
      }
    None => ()
  }
}

///|
test "scaled_round_exact agrees with the exact rounding" {
  // xorshift64*, seeded: the same numbers on every run.
  let mut state = 0x9E3779B97F4A7C15UL
  let next = () => {
    state = state ^ (state >> 12)
    state = state ^ (state << 25)
    state = state ^ (state >> 27)
    state * 0x2545F4914F6CDD1DUL
  }
  let mut checked = 0
  for _ in 0..<20000 {
    let k = (next() % 23UL).to_int()
    // A uniform pick of magnitudes from 1e-12 to 1e16 ...
    let exponent = (next() % 28UL).to_int() - 12
    let mantissa = (next() >> 11).to_double() / 9007199254740992.0
    let x = if exponent >= 0 {
      mantissa * exact_pow10[exponent]
    } else {
      mantissa / exact_pow10[-exponent]
    }
    check_exact(x, k)
    // ... and the doubles nearest a tie, where the rounding is decided by
    // bits `x * 10^k` loses.
    let scale = exact_pow10[k]
    let n = (next() % 4503599627370496UL).to_double().floor()
    let n = if n / scale < 1.0e15 { n } else { (n / 1.0e9).floor() }
    let tie = (n + 0.5) / scale
    if tie > 0.0 {
      check_exact(tie, k)
      check_exact(neighbour(tie, true), k)
      check_exact(neighbour(tie, false), k)
    }
    checked += 1
  }
  inspect(checked, content="20000")
  // The cases `toFixed` is known for.
  inspect(to_fixed(1.005, 2), content="1.00")
  inspect(to_fixed(1.255, 2), content="1.25")
  inspect(to_fixed(0.5, 0), content="1")
  inspect(to_fixed(2.5, 0), content="3")
  inspect(to_fixed(-0.0004, 3), content="-0.000")
  inspect(to_fixed(-0.0, 3), content="0.000")
  inspect(to_fixed(123.456, 1), content="123.5")
  inspect(to_fixed(1.0e20, 2), content="100000000000000000000.00")
}
