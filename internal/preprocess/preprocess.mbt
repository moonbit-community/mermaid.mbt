///|
/// A diagram's text after preprocessing, with the configuration it carried.
pub struct Diagram {
  /// The text handed to the diagram's parser: no frontmatter, directives
  /// or comments.
  code : String
  /// The same text with its comments left in, for the diagrams whose
  /// grammars read them (mermaid's `withComments`).
  with_comments : String
  /// The frontmatter `title`, if any.
  title : String?
  /// Frontmatter `config` merged with the `init` directive.
  config : Json
}

///|
/// Normalize line endings, and turn double-quoted attributes of HTML tags
/// into single-quoted ones, which the diagram grammars can digest.
fn cleanup_text(code : String) -> String {
  let code = if code.contains("\r") {
    code.replace_all(old="\r\n", new="\n").replace_all(old="\r", new="\n")
  } else {
    code
  }
  guard code.contains("<") else { return code }
  let n = code.length()
  let out = StringBuilder(capacity=n)
  let mut i = 0
  let mut copied = 0
  while code[i:].find("<") is Some(rel) {
    let lt = i + rel
    // `<(\w+)([^>]*)>`
    if lt + 1 < n && is_word_unit(code[lt + 1]) {
      guard code[lt + 1:].find(">") is Some(close_rel) else { break }
      let close = lt + 1 + close_rel
      let mut name_end = lt + 1
      while name_end < close && is_word_unit(code[name_end]) {
        name_end += 1
      }
      out.write_view(code[copied:name_end])
      write_requoted(out, code[name_end:close])
      out.write_char('>')
      i = close + 1
      copied = i
      continue
    }
    i = lt + 1
  }
  out.write_view(code[copied:])
  out.to_string()
}

///|
/// Write `attributes` to `out`, turning `="value"` into `='value'`.
fn write_requoted(out : StringBuilder, attributes : StringView) -> Unit {
  for rest = attributes {
    match rest.find("=\"") {
      None => {
        out.write_view(rest)
        break
      }
      Some(open) => {
        let after_open = rest[open + 2:]
        match after_open.find("\"") {
          Some(close) => {
            out.write_view(rest[:open])
            out.write_string("='")
            out.write_view(after_open[:close])
            out.write_char('\'')
            continue after_open[close + 1:]
          }
          None => {
            // Unclosed `="`: no closing `"` exists in the remainder.
            out.write_view(rest)
            break
          }
        }
      }
    }
  }
}

///|
/// lodash's `merge`: objects merge recursively, everything else is
/// replaced, `null` included (only `undefined`, which JSON lacks, keeps the
/// previous value). A `null` that clears a frontmatter value is then
/// dropped by the directive's sanitization.
fn deep_merge(base : Json, extra : Json) -> Json {
  match (base, extra) {
    (Object(a), Object(b)) => {
      let merged = a.copy()
      for key, value in b {
        merged[key] = match merged.get(key) {
          Some(current) => deep_merge(current, value)
          None => value
        }
      }
      Json::object(merged)
    }
    _ => extra
  }
}

///|
/// Prepare diagram text for parsing: clean it up, split off the YAML
/// frontmatter and `%%{init}%%` directives into configuration, and drop
/// comments.
pub fn preprocess(code : String) -> Diagram raise {
  let normalized = cleanup_text(code)
  let front = extract_front_matter(normalized)
  let mut front_config = front.config.unwrap_or(Json::object(Map([])))
  if front.display_mode is Some(mode) {
    // Supported for legacy reasons: `displayMode` belongs to gantt.
    let gantt = deep_merge(
      match front_config {
        Object({ "gantt": Object(gantt), .. }) => Json::object(gantt)
        _ => Json::object(Map([]))
      },
      { "displayMode": Json::string(mode) },
    )
    front_config = deep_merge(front_config, { "gantt": gantt })
  }
  let mut directive = detect_init(front.text).unwrap_or(Json::object(Map([])))
  if wrap_directive(front.text) is Some(wrap) {
    directive = deep_merge(directive, { "wrap": wrap })
  }
  let with_comments = remove_directives(front.text)
  {
    code: cleanup_comments(with_comments),
    with_comments,
    title: front.title,
    config: deep_merge(front_config, directive),
  }
}
