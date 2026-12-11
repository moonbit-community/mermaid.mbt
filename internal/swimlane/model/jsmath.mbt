// The arithmetic of JavaScript that has no exact counterpart in MoonBit.

///|
/// The `<` of two JavaScript strings: by UTF-16 code units.
pub fn code_unit_less(a : String, b : String) -> Bool {
  let n = a.length().min(b.length())
  for i in 0..<n {
    let x = a.code_unit_at(i)
    let y = b.code_unit_at(i)
    if x != y {
      return x < y
    }
  }
  a.length() < b.length()
}

///|
/// The default comparator of `Array.prototype.sort` on strings.
pub fn code_unit_compare(a : String, b : String) -> Double {
  if code_unit_less(a, b) {
    -1.0
  } else if code_unit_less(b, a) {
    1.0
  } else {
    0.0
  }
}

///|
/// Whether `x` is -0.
pub fn is_neg_zero(x : Double) -> Bool {
  x == 0.0 && x.reinterpret_as_uint64() != 0UL
}
