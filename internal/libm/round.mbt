///|
/// Round to the nearest integer, ties to even: the `frintn` instruction.
fn round_even(x : Double) -> Double {
  let magic = 4503599627370496.0
  if x.abs() >= magic || x != x {
    x
  } else if x < 0.0 {
    x - magic + magic
  } else {
    x + magic - magic
  }
}
