///|
let style_re : @jsregex.Regex = try! @jsregex.Regex::compile("style.*:\\S*#.*;")

///|
let class_def_re : @jsregex.Regex = try! @jsregex.Regex::compile(
  "classDef.*:\\S*#.*;",
)

///|
let entity_re : @jsregex.Regex = try! @jsregex.Regex::compile("#\\w+;")

///|
/// Protect `#name;` and `#123;` entity codes from the diagram grammars,
/// where `#` and `;` have meanings of their own: they are rewritten with
/// placeholder characters that the serializer turns back into entities.
/// A trailing `;` after a color in `style` and `classDef` lines is dropped
/// first, so that `#f9f;` is not mistaken for an entity.
pub fn encode_entities(text : String) -> String {
  guard text.contains("#") else { return text }
  let drop_last = (found : @jsregex.Match) => {
    match found.text() {
      [.. prefix, ';'] => prefix.to_owned()
      s => s
    }
  }
  let text = style_re.replace_all(text, drop_last)
  let text = class_def_re.replace_all(text, drop_last)
  entity_re.replace_all(text, found => {
    let matched = found.text()
    guard matched is ['#', .. inner, ';'] else { return matched }
    let digits = match inner {
      ['+', .. rest] => rest
      _ => inner
    }
    if !digits.is_empty() && digits.all(c => c is ('0'..<='9')) {
      "ﬂ°°\{inner}¶ß"
    } else {
      "ﬂ°\{inner}¶ß"
    }
  })
}
