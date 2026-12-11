///|
// Explicit JS `.` (`[^\n\r\u2028\u2029]`) and JS `\S` (complement of ECMAScript
// `\s`) because core Regex `.` matches newlines and has no `\S`.
let style_re : @string.Regex = re"style[^\n\r\u2028\u2029]*:[^\t\n\v\f\r \u00a0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000\ufeff]*#[^\n\r\u2028\u2029]*;"

///|
let class_def_re : @string.Regex = re"classDef[^\n\r\u2028\u2029]*:[^\t\n\v\f\r \u00a0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000\ufeff]*#[^\n\r\u2028\u2029]*;"

///|
// Explicit ASCII `\w` (`[0-9A-Za-z_]`) matching JS non-`/u` semantics.
let entity_re : @string.Regex = re"#([0-9A-Za-z_]+);"

///|
/// Protect `#name;` and `#123;` entity codes from the diagram grammars,
/// where `#` and `;` have meanings of their own: they are rewritten with
/// placeholder characters that the serializer turns back into entities.
/// A trailing `;` after a color in `style` and `classDef` lines is dropped
/// first, so that `#f9f;` is not mistaken for an entity.
pub fn encode_entities(text : String) -> String {
  guard text.contains("#") else { return text }
  let drop_last = (found : @string.MatchResult) => {
    match found.content() {
      [.. prefix, ';'] => prefix
      s => s
    }
  }
  let text = style_re.replace_by(text, drop_last)
  let text = class_def_re.replace_by(text, drop_last)
  entity_re
  .replace_by(text, found => {
    guard found.group(1) is Some(inner) else { return found.content() }
    if inner.all(c => c is ('0'..<='9')) {
      "ﬂ°°\{inner}¶ß"
    } else {
      "ﬂ°\{inner}¶ß"
    }
  })
  .to_owned()
}
