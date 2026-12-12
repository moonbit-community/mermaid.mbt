///|
/// Whitespace characters recognized by comment, frontmatter, and detector
/// helpers (kept in sync with `is_space_unit` and `is_space`).
const SPACE_CHARS : String = " \t\n\r\u{0b}\u{0c}\u{a0}\u{feff}"

///|
/// Remove `%%` comment lines (but not `%%{` directives), together with any
/// blank lines before them, then trim leading whitespace.
fn cleanup_comments(text : String) -> String {
  guard text.contains("%%") else {
    let trimmed = text.trim_start(chars=SPACE_CHARS)
    return if trimmed.length() == text.length() {
      text
    } else {
      trimmed.to_owned()
    }
  }
  let n = text.length()
  let out = StringBuilder(capacity=n)
  let mut line_start = 0
  let mut copied = 0
  while line_start < n {
    let trimmed = text[line_start:].trim_start(chars=SPACE_CHARS)
    if trimmed is ['%', '%', c, ..] && c != '{' && c != '\n' {
      let cursor = n - trimmed.length()
      let end = match trimmed[2:].find("\n") {
        Some(offset) => cursor + 2 + offset + 1
        None => n
      }
      out.write_view(text[copied:line_start])
      copied = end
      line_start = end
    } else {
      match text[line_start:].find("\n") {
        Some(offset) => line_start = line_start + offset + 1
        None => break
      }
    }
  }
  out.write_view(text[copied:])
  out.to_string().trim_start(chars=SPACE_CHARS).to_owned()
}

///|
/// Replace every `%%` comment up to the end of its line, along with the
/// whitespace before it, by a single line break.
fn strip_any_comments(text : String) -> String {
  guard text.contains("%%") else { return text }
  let out = StringBuilder(capacity=text.length())
  let mut consumed = 0
  while text[consumed:].find("%%") is Some(offset) {
    let marker = consumed + offset
    guard text[marker:].find("\n") is Some(line_offset) else { break }
    out.write_view(text[consumed:marker].trim_end(chars=SPACE_CHARS))
    out.write_char('\n')
    consumed = marker + line_offset + 1
  }
  out.write_view(text[consumed:])
  out.to_string()
}
