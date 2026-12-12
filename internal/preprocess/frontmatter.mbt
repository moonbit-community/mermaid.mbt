///|
/// Where a YAML frontmatter block sits in the text.
priv struct FrontMatterMatch {
  /// The whitespace before the opening fence, which the closing fence must
  /// repeat.
  indent : String
  body : String
  /// How much of the text the block occupies, fences included.
  length : Int32
}

///|
fn is_space_unit(unit : UInt16) -> Bool {
  unit is (' ' | '\t' | '\n' | '\r' | 0x0b | 0x0c | 0xa0 | 0xfeff)
}

///|
fn is_line_break(unit : UInt16) -> Bool {
  unit is ('\n' | '\r')
}

///|
/// Find a frontmatter block at the start of `text`: a line of `---`, the
/// YAML body, and a closing `---` at the same indentation.
fn match_front_matter(text : String) -> FrontMatterMatch? {
  let n = text.length()
  let mut cursor = 0
  while cursor < n &&
        is_space_unit(text[cursor]) &&
        !is_line_break(text[cursor]) {
    cursor += 1
  }
  guard text[cursor:].has_prefix("---") else { return None }
  let indent = text[:cursor].to_owned()
  // Every line break in the whitespace after the opening fence could end it.
  let opening_ends = []
  for i = cursor + 3; i < n && is_space_unit(text[i]); i = i + 1 {
    if is_line_break(text[i]) {
      opening_ends.push(i)
    }
  }
  guard !opening_ends.is_empty() else { return None }
  let closing_fence = "\{indent}---"
  // If a closing fence follows the line break at `i`, the index of the last
  // line break in the whitespace after it.
  let closing_end = (i : Int32) => {
    guard i < n &&
      is_line_break(text[i]) &&
      text[i + 1:].has_prefix(closing_fence) else {
      return None
    }
    let mut index : Int32? = None
    for j = i + 1 + closing_fence.length()
        j < n && is_space_unit(text[j])
        j = j + 1 {
      if is_line_break(text[j]) {
        index = Some(j)
      }
    }
    index
  }
  let mut last_closing : Int32? = None
  for i in (opening_ends[0] + 1)..<n {
    if closing_end(i) is Some(_) {
      last_closing = Some(i)
    }
  }
  guard last_closing is Some(last_closing) else { return None }
  // The longest opening that still leaves a closing fence behind.
  let mut opening_end = opening_ends[0]
  for candidate in opening_ends {
    if candidate < last_closing {
      opening_end = candidate
    }
  }
  let body_start = opening_end + 1
  for i in body_start..<=last_closing {
    if closing_end(i) is Some(end) {
      return Some({
        indent,
        body: text[body_start:i].to_owned(),
        length: end + 1,
      })
    }
  }
  None
}

///|
/// The frontmatter fields mermaid reads.
priv struct FrontMatter {
  text : String
  title : String?
  display_mode : String?
  config : Json?
}

///|
/// `value.toString()` for a truthy YAML value, `None` for a falsy one, as
/// in `if (parsed.title) metadata.title = parsed.title.toString()`.
fn scalar_text(value : Json) -> String? {
  match value {
    Null | False | String("") => None
    Number(n, ..) if n == 0.0 || n.is_nan() => None
    value => Some(js_string(value))
  }
}

///|
/// JavaScript's `String(value)` for a value of JSON: arrays join their
/// elements with commas (`null` as nothing), objects are
/// `[object Object]`.
fn js_string(value : Json) -> String {
  match value {
    Null => "null"
    True => "true"
    False => "false"
    Number(n, ..) => if n == 0.0 { "0" } else { n.to_string() }
    String(s) => s
    Array(items) =>
      items
      .map(item => if item is Null { "" } else { js_string(item) })
      .join(",")
    Object(_) => "[object Object]"
  }
}

///|
/// Split frontmatter off `text` and read its metadata. Invalid YAML is an
/// error, as it is upstream.
fn extract_front_matter(text : String) -> FrontMatter raise {
  guard match_front_matter(text) is Some(front) else {
    return { text, title: None, display_mode: None, config: None, }
  }
  let body = if front.indent.is_empty() {
    front.body
  } else {
    front.body
    .split("\n")
    .map(line => line.strip_prefix(front.indent).unwrap_or(line))
    .collect()
    .join("\n")
  }
  // mermaid loads it with js-yaml, which takes quoted scalars indented
  // less than YAML 1.2 asks.
  let parsed : Json = match
    @yaml.Yaml::load_from_string(body, lenient_quoted_scalar_indentation=true) {
    [document] => Json(document)
    [] => Json::null()
    _ => fail("expected a single document in the stream, but found more")
  }
  let field = (name : String) => {
    match parsed {
      Object(fields) => fields.get(name).unwrap_or(Json::null())
      _ => Json::null()
    }
  }
  {
    text: text[front.length:].to_owned(),
    title: scalar_text(field("title")),
    display_mode: scalar_text(field("displayMode")),
    config: match field("config") {
      Null | False => None
      config => Some(config)
    },
  }
}
