// The few JavaScript built-ins whose semantics differ from MoonBit's core
// library in ways the rendered output can show. Where core already agrees
// with JavaScript, use core: `Double::round` is `Math.round` and
// `Double::signum` is `Math.sign`.

///|
/// The characters JavaScript's `\s` matches and `String.prototype.trim`
/// removes: WhiteSpace and LineTerminator of ECMA-262.
pub const WHITESPACE : String = "\t\n\u{0b}\u{0c}\r \u{a0}\u{1680}\u{2000}\u{2001}\u{2002}\u{2003}\u{2004}\u{2005}\u{2006}\u{2007}\u{2008}\u{2009}\u{200a}\u{2028}\u{2029}\u{202f}\u{205f}\u{3000}\u{feff}"

///|
/// Whether JavaScript's `\s` (and `String.prototype.trim`) takes `c` for
/// white space.
pub fn is_space(c : Char) -> Bool {
  c
  is ('\t'..<='\r'
  | ' '
  | '\u{a0}'
  | '\u{1680}'
  | '\u{2000}'..<='\u{200a}'
  | '\u{2028}'
  | '\u{2029}'
  | '\u{202f}'
  | '\u{205f}'
  | '\u{3000}'
  | '\u{feff}')
}

///|
/// `String.prototype.trim`.
pub fn trim(text : StringView) -> String {
  text.trim(chars=WHITESPACE).to_owned()
}

///|
/// `Math.min(a, b)`. Unlike `Double::min` it is `NaN` when either is, and
/// of two zeros it takes the negative one.
pub fn min(a : Double, b : Double) -> Double {
  if a.is_nan() || b.is_nan() {
    @double.not_a_number
  } else if a < b || (a == b && is_negative(a)) {
    a
  } else {
    b
  }
}

///|
/// `Math.max(a, b)`. Unlike `Double::max` it is `NaN` when either is, and
/// of two zeros it takes the positive one.
pub fn max(a : Double, b : Double) -> Double {
  if a.is_nan() || b.is_nan() {
    @double.not_a_number
  } else if a > b || (a == b && !is_negative(a)) {
    a
  } else {
    b
  }
}

///|
/// Whether the sign bit is set: true of `-0` as of every negative number.
fn is_negative(x : Double) -> Bool {
  x.reinterpret_as_int64() < 0L
}
