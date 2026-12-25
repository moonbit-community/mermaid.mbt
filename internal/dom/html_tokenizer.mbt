// The tokenizer of the HTML standard, for the documents the sanitizer
// parses: DOMPurify hands label text to `DOMParser.parseFromString(text,
// 'text/html')`, and what that parse makes of hostile markup decides what
// survives. The tree is built in `html_tree.mbt`.

///|
/// A token of the HTML tokenizer. Text comes in runs whose character
/// references are already resolved.
priv enum HtmlToken {
  StartTag(String, Array[(String, String)], Bool)
  EndTag(String)
  Chars(String)
  /// One character of a run, as the tree builder takes them.
  Char(Char)
  /// A comment or, as Chrome reads `<?target data?>`, a processing
  /// instruction: the node to insert, which the tree builder places as
  /// it does a comment.
  Comment(HNode)
  /// A DOCTYPE: its name, whether it names public or system identifiers,
  /// and whether it forces quirks mode.
  Doctype(String, Bool, Bool)
  EndOfFile
}

///|
/// How the tokenizer reads text, as the tree builder sets it after the
/// start tag of an element whose content is not markup.
priv enum ContentState {
  Data
  Rcdata
  Rawtext
  ScriptData
  Plaintext
}

///|
priv struct Tokenizer {
  chars : Array[Char]
  mut pos : Int32
  mut state : ContentState
  /// The name of the last start tag: the end tag that ends raw text.
  mut last_start_tag : String
  /// Whether Chrome's fast-path parser takes the markup, which resolves
  /// character references in attribute values as in text.
  fast_path : Bool
  /// Whether `<![CDATA[` starts a CDATA section: only in foreign content.
  mut cdata_allowed : Bool
  /// Whether NUL is dropped from text, as Blink's input stream does in
  /// the data state outside foreign content; elsewhere it reads U+FFFD.
  mut skip_nul : Bool
}

///|
/// The input stream: line breaks normalized to line feeds.
fn Tokenizer::new(html : String, fast_path : Bool) -> Tokenizer {
  let normalized = if html.contains("\r") {
    html.replace_all(old="\r\n", new="\n").replace_all(old="\r", new="\n")
  } else {
    html
  }
  {
    chars: normalized.to_array(),
    pos: 0,
    state: Data,
    last_start_tag: "",
    fast_path,
    cdata_allowed: false,
    skip_nul: true,
  }
}

///|
fn is_html_space(c : Char) -> Bool {
  c is (' ' | '\t' | '\n' | '\u{c}' | '\r')
}

///|
fn is_ascii_alpha(c : Char) -> Bool {
  c is ('a'..<='z' | 'A'..<='Z')
}

///|
fn ascii_lower(c : Char) -> Char {
  if c is ('A'..<='Z') {
    Int32::unsafe_to_char(c.to_int() + 32)
  } else {
    c
  }
}

///|
/// ASCII lowercase, as the tokenizer and DOMPurify (`toLowerCase` of
/// names that are ASCII where it matters) apply it.
fn ascii_lowercase(text : String) -> String {
  if !text.iter().any(c => c is ('A'..<='Z')) {
    return text
  }
  let out = StringBuilder()
  for c in text {
    out.write_char(ascii_lower(c))
  }
  out.to_string()
}

///|
fn Tokenizer::slice(self : Tokenizer, start : Int32, end : Int32) -> String {
  String::from_array(self.chars[start:end])
}

///|
/// A NUL becomes U+FFFD wherever the tokenizer does not hand it on as it
/// is.
fn replace_nul(text : String) -> String {
  if text.contains("\u{0}") {
    text.replace_all(old="\u{0}", new="\u{fffd}")
  } else {
    text
  }
}

///|
fn Tokenizer::next(self : Tokenizer) -> HtmlToken {
  if self.pos >= self.chars.length() {
    return EndOfFile
  }
  match self.state {
    Plaintext => {
      let text = self.slice(self.pos, self.chars.length())
      self.pos = self.chars.length()
      Chars(replace_nul(text))
    }
    Rcdata => self.raw_text(true)
    Rawtext => self.raw_text(false)
    ScriptData => self.script_data()
    Data => self.data()
  }
}

///|
fn Tokenizer::data(self : Tokenizer) -> HtmlToken {
  let chars = self.chars
  let n = chars.length()
  if chars[self.pos] != '<' {
    let start = self.pos
    while self.pos < n && chars[self.pos] != '<' {
      self.pos += 1
    }
    let text = self.slice(start, self.pos)
    guard self.skip_nul && text.contains_char('\u{0}') else {
      return Chars(resolve_references(text, fast_path=self.fast_path))
    }
    // A dropped NUL still ends a character reference.
    let out = StringBuilder()
    for piece in text.split("\u{0}") {
      out.write_string(
        resolve_references(piece.to_owned(), fast_path=self.fast_path),
      )
    }
    return Chars(out.to_string())
  }
  if self.pos + 1 >= n {
    self.pos += 1
    return Chars("<")
  }
  match chars[self.pos + 1] {
    'a'..<='z' | 'A'..<='Z' => {
      self.pos += 1
      self.tag(false)
    }
    '/' => {
      if self.pos + 2 >= n {
        self.pos += 2
        return Chars("</")
      }
      let c = chars[self.pos + 2]
      if is_ascii_alpha(c) {
        self.pos += 2
        self.tag(true)
      } else if c == '>' {
        // `</>` is dropped.
        self.pos += 3
        self.next()
      } else {
        self.pos += 2
        self.bogus_comment()
      }
    }
    '!' => {
      self.pos += 2
      self.markup_declaration()
    }
    '?' => {
      self.pos += 2
      self.processing_instruction()
    }
    // NUL reads U+FFFD outside the data state.
    '\u{0}' => {
      self.pos += 2
      Chars("<\u{fffd}")
    }
    _ => {
      self.pos += 1
      Chars("<")
    }
  }
}

///|
/// A processing instruction, after its `<?`. A target that is no name, or
/// is `xml` or `xml-stylesheet`, makes a comment of it from the question
/// mark on; one the input ends in is dropped, and so is the rest of it.
fn Tokenizer::processing_instruction(self : Tokenizer) -> HtmlToken {
  let chars = self.chars
  let n = chars.length()
  let start = self.pos
  let as_comment = () => {
    self.pos = start - 1
    self.bogus_comment()
  }
  if self.pos >= n {
    self.pos = n
    return EndOfFile
  }
  guard is_ascii_alpha(chars[self.pos]) || chars[self.pos] == '_' else {
    return as_comment()
  }
  while self.pos < n &&
        chars[self.pos] is ('a'..<='z' | 'A'..<='Z' | '0'..<='9' | '-' | '_') {
    self.pos += 1
  }
  if self.pos >= n {
    self.pos = n
    return EndOfFile
  }
  let target = self.slice(start, self.pos)
  guard chars[self.pos] is ('\t' | '\n' | '\u{c}' | ' ' | '?' | '>') &&
    !(ascii_lowercase(target) is ("xml" | "xml-stylesheet")) else {
    return as_comment()
  }
  while self.pos < n && chars[self.pos] is ('\t' | '\n' | '\u{c}' | ' ') {
    self.pos += 1
  }
  let data = StringBuilder()
  while self.pos < n {
    let c = chars[self.pos]
    self.pos += 1
    if c == '>' {
      return Comment(Pi(target, data.to_string()))
    }
    if c == '?' && self.pos < n && chars[self.pos] == '>' {
      self.pos += 1
      return Comment(Pi(target, data.to_string()))
    }
    data.write_char(c)
  }
  self.pos = n
  EndOfFile
}

///|
/// A tag, from the first letter of its name. A tag the input ends in is
/// dropped, and so is the rest of the input.
fn Tokenizer::tag(self : Tokenizer, is_end : Bool) -> HtmlToken {
  let chars = self.chars
  let n = chars.length()
  let name = StringBuilder()
  while self.pos < n {
    let c = chars[self.pos]
    if is_html_space(c) {
      self.pos += 1
      break
    }
    if c == '/' {
      break
    }
    if c == '>' {
      self.pos += 1
      return self.emit_tag(name.to_string(), [], false, is_end)
    }
    name.write_char(if c == '\u{0}' { '\u{fffd}' } else { ascii_lower(c) })
    self.pos += 1
  }
  let name = name.to_string()
  let attributes : Array[(String, String)] = []
  let add = (attribute_name : String, value : String) => {
    if !attributes.iter().any(a => a.0 == attribute_name) {
      attributes.push((attribute_name, value))
    }
  }
  let decode = (start : Int32, end : Int32) => {
    resolve_references(
      replace_nul(self.slice(start, end)),
      in_attribute=true,
      fast_path=self.fast_path,
    )
  }
  // Before attribute name.
  while true {
    while self.pos < n && is_html_space(chars[self.pos]) {
      self.pos += 1
    }
    if self.pos >= n {
      break
    }
    let c = chars[self.pos]
    if c == '>' {
      self.pos += 1
      return self.emit_tag(name, attributes, false, is_end)
    }
    if c == '/' {
      // Self-closing start tag.
      self.pos += 1
      if self.pos >= n {
        break
      }
      if chars[self.pos] == '>' {
        self.pos += 1
        return self.emit_tag(name, attributes, true, is_end)
      }
      continue
    }
    // Attribute name.
    let attribute_name = StringBuilder()
    if c == '=' {
      attribute_name.write_char('=')
      self.pos += 1
    }
    while self.pos < n &&
          !(is_html_space(chars[self.pos]) ||
          chars[self.pos] is ('/' | '>' | '=')) {
      let c = chars[self.pos]
      attribute_name.write_char(
        if c == '\u{0}' {
          '\u{fffd}'
        } else {
          ascii_lower(c)
        },
      )
      self.pos += 1
    }
    let attribute_name = attribute_name.to_string()
    // After attribute name.
    while self.pos < n && is_html_space(chars[self.pos]) {
      self.pos += 1
    }
    if self.pos >= n {
      break
    }
    if chars[self.pos] != '=' {
      add(attribute_name, "")
      continue
    }
    // Before attribute value.
    self.pos += 1
    while self.pos < n && is_html_space(chars[self.pos]) {
      self.pos += 1
    }
    if self.pos >= n {
      break
    }
    let c = chars[self.pos]
    if c is ('"' | '\'') {
      let start = self.pos + 1
      self.pos = start
      while self.pos < n && chars[self.pos] != c {
        self.pos += 1
      }
      if self.pos >= n {
        break
      }
      add(attribute_name, decode(start, self.pos))
      self.pos += 1
      // After attribute value (quoted): anything but white space, `/`
      // and `>` starts the next attribute.
    } else if c == '>' {
      add(attribute_name, "")
      self.pos += 1
      return self.emit_tag(name, attributes, false, is_end)
    } else {
      let start = self.pos
      while self.pos < n &&
            !(is_html_space(chars[self.pos]) || chars[self.pos] == '>') {
        self.pos += 1
      }
      if self.pos >= n {
        break
      }
      add(attribute_name, decode(start, self.pos))
    }
  }
  // The input ended in the tag.
  self.pos = n
  EndOfFile
}

///|
fn Tokenizer::emit_tag(
  self : Tokenizer,
  name : String,
  attributes : Array[(String, String)],
  self_closing : Bool,
  is_end : Bool,
) -> HtmlToken {
  if is_end {
    EndTag(name)
  } else {
    self.last_start_tag = name
    StartTag(name, attributes, self_closing)
  }
}

///|
/// Whether an end tag for the last start tag begins at `at`, the `<`:
/// `</name` in any case, followed by white space, `/` or `>`.
fn Tokenizer::appropriate_end_tag_at(self : Tokenizer, at : Int32) -> Bool {
  let chars = self.chars
  let n = chars.length()
  let name = self.last_start_tag
  if name == "" || at + 1 >= n || chars[at + 1] != '/' {
    return false
  }
  let mut i = at + 2
  for c in name {
    if i >= n || ascii_lower(chars[i]) != c {
      return false
    }
    i += 1
  }
  i < n && (is_html_space(chars[i]) || chars[i] is ('/' | '>'))
}

///|
/// RCDATA (`<title>`, `<textarea>`) and RAWTEXT (`<style>`, `<xmp>`,
/// `<iframe>`, `<noembed>`, `<noframes>`): text up to the end tag of the
/// element.
fn Tokenizer::raw_text(self : Tokenizer, references : Bool) -> HtmlToken {
  let chars = self.chars
  let n = chars.length()
  let start = self.pos
  let mut i = start
  while i < n {
    if chars[i] == '<' && self.appropriate_end_tag_at(i) {
      break
    }
    i += 1
  }
  if i == start {
    self.pos = i + 2
    return self.tag(true)
  }
  self.pos = i
  let text = replace_nul(self.slice(start, i))
  Chars(
    if references {
      resolve_references(text, fast_path=self.fast_path)
    } else {
      text
    },
  )
}

///|
priv enum ScriptState {
  Script
  LessThan
  EndTagOpen
  EscapeStart
  EscapeStartDash
  Escaped
  EscapedDash
  EscapedDashDash
  EscapedLessThan
  EscapedEndTagOpen
  DoubleEscapeStart
  DoubleEscaped
  DoubleEscapedDash
  DoubleEscapedDashDash
  DoubleEscapedLessThan
  DoubleEscapeEnd
}

///|
/// Script data: text up to the `</script>` that ends it, which the
/// escape states of the tokenizer decide (`<!--<script>` hides one).
fn Tokenizer::script_data(self : Tokenizer) -> HtmlToken {
  let chars = self.chars
  let n = chars.length()
  let start = self.pos
  let mut state : ScriptState = Script
  let temp = StringBuilder()
  let mut i = start
  let mut end = n
  while i < n {
    let c = chars[i]
    match state {
      Script => {
        if c == '<' {
          state = LessThan
        }
        i += 1
      }
      LessThan =>
        if c == '/' {
          state = EndTagOpen
          i += 1
        } else if c == '!' {
          state = EscapeStart
          i += 1
        } else {
          state = Script
        }
      EndTagOpen => {
        if is_ascii_alpha(c) && self.appropriate_end_tag_at(i - 2) {
          end = i - 2
          break
        }
        state = Script
      }
      EscapeStart =>
        if c == '-' {
          state = EscapeStartDash
          i += 1
        } else {
          state = Script
        }
      EscapeStartDash =>
        if c == '-' {
          state = EscapedDashDash
          i += 1
        } else {
          state = Script
        }
      Escaped => {
        if c == '-' {
          state = EscapedDash
        } else if c == '<' {
          state = EscapedLessThan
        }
        i += 1
      }
      EscapedDash => {
        state = if c == '-' {
          EscapedDashDash
        } else if c == '<' {
          EscapedLessThan
        } else {
          Escaped
        }
        i += 1
      }
      EscapedDashDash => {
        state = if c == '-' {
          EscapedDashDash
        } else if c == '<' {
          EscapedLessThan
        } else if c == '>' {
          Script
        } else {
          Escaped
        }
        i += 1
      }
      EscapedLessThan =>
        if c == '/' {
          state = EscapedEndTagOpen
          i += 1
        } else if is_ascii_alpha(c) {
          temp.reset()
          state = DoubleEscapeStart
        } else {
          state = Escaped
        }
      EscapedEndTagOpen => {
        if is_ascii_alpha(c) && self.appropriate_end_tag_at(i - 2) {
          end = i - 2
          break
        }
        state = Escaped
      }
      DoubleEscapeStart =>
        if is_html_space(c) || c is ('/' | '>') {
          state = if temp.to_string() == "script" {
            DoubleEscaped
          } else {
            Escaped
          }
          i += 1
        } else if is_ascii_alpha(c) {
          temp.write_char(ascii_lower(c))
          i += 1
        } else {
          state = Escaped
        }
      DoubleEscaped => {
        if c == '-' {
          state = DoubleEscapedDash
        } else if c == '<' {
          state = DoubleEscapedLessThan
        }
        i += 1
      }
      DoubleEscapedDash => {
        state = if c == '-' {
          DoubleEscapedDashDash
        } else if c == '<' {
          DoubleEscapedLessThan
        } else {
          DoubleEscaped
        }
        i += 1
      }
      DoubleEscapedDashDash => {
        state = if c == '-' {
          DoubleEscapedDashDash
        } else if c == '<' {
          DoubleEscapedLessThan
        } else if c == '>' {
          Script
        } else {
          DoubleEscaped
        }
        i += 1
      }
      DoubleEscapedLessThan =>
        if c == '/' {
          temp.reset()
          state = DoubleEscapeEnd
          i += 1
        } else {
          state = DoubleEscaped
        }
      DoubleEscapeEnd =>
        if is_html_space(c) || c is ('/' | '>') {
          state = if temp.to_string() == "script" {
            Escaped
          } else {
            DoubleEscaped
          }
          i += 1
        } else if is_ascii_alpha(c) {
          temp.write_char(ascii_lower(c))
          i += 1
        } else {
          state = DoubleEscaped
        }
    }
  }
  if end == start {
    self.pos = end + 2
    return self.tag(true)
  }
  self.pos = end
  Chars(replace_nul(self.slice(start, end)))
}

///|
/// After `<!`: a comment, a DOCTYPE, a CDATA section in foreign content,
/// or a bogus comment.
fn Tokenizer::markup_declaration(self : Tokenizer) -> HtmlToken {
  let chars = self.chars
  let n = chars.length()
  let starts_with = (word : String, case_sensitive : Bool) => {
    let mut i = self.pos
    for c in word {
      if i >= n {
        return false
      }
      let d = if case_sensitive { chars[i] } else { ascii_lower(chars[i]) }
      if d != c {
        return false
      }
      i += 1
    }
    true
  }
  if starts_with("--", true) {
    self.pos += 2
    self.comment()
  } else if starts_with("doctype", false) {
    self.pos += 7
    self.doctype()
  } else if self.cdata_allowed && starts_with("[CDATA[", true) {
    self.pos += 7
    let start = self.pos
    let mut i = start
    while i < n &&
          !(chars[i] == ']' &&
          i + 2 < n &&
          chars[i + 1] == ']' &&
          chars[i + 2] == '>') {
      i += 1
    }
    let text = self.slice(start, i)
    self.pos = if i < n { i + 3 } else { n }
    if text == "" {
      self.next()
    } else {
      Chars(text)
    }
  } else {
    self.bogus_comment()
  }
}

///|
fn Tokenizer::bogus_comment(self : Tokenizer) -> HtmlToken {
  let chars = self.chars
  let n = chars.length()
  let start = self.pos
  while self.pos < n && chars[self.pos] != '>' {
    self.pos += 1
  }
  let data = replace_nul(self.slice(start, self.pos))
  if self.pos < n {
    self.pos += 1
  }
  Comment(Cmt(data))
}

///|
priv enum CommentState {
  Start
  StartDash
  Body
  LessThan
  LessThanBang
  LessThanBangDash
  LessThanBangDashDash
  EndDash
  End
  EndBang
}

///|
/// A comment, after its `<!--`.
fn Tokenizer::comment(self : Tokenizer) -> HtmlToken {
  let chars = self.chars
  let n = chars.length()
  let data = StringBuilder()
  let mut state : CommentState = Start
  while self.pos < n {
    let c = chars[self.pos]
    match state {
      Start =>
        if c == '-' {
          state = StartDash
          self.pos += 1
        } else if c == '>' {
          self.pos += 1
          return Comment(Cmt(data.to_string()))
        } else {
          state = Body
        }
      StartDash =>
        if c == '-' {
          state = End
          self.pos += 1
        } else if c == '>' {
          self.pos += 1
          return Comment(Cmt(data.to_string()))
        } else {
          data.write_char('-')
          state = Body
        }
      Body => {
        if c == '<' {
          data.write_char(c)
          state = LessThan
        } else if c == '-' {
          state = EndDash
        } else {
          data.write_char(if c == '\u{0}' { '\u{fffd}' } else { c })
        }
        self.pos += 1
      }
      LessThan =>
        if c == '!' {
          data.write_char(c)
          state = LessThanBang
          self.pos += 1
        } else if c == '<' {
          data.write_char(c)
          self.pos += 1
        } else {
          state = Body
        }
      LessThanBang =>
        if c == '-' {
          state = LessThanBangDash
          self.pos += 1
        } else {
          state = Body
        }
      LessThanBangDash =>
        if c == '-' {
          state = LessThanBangDashDash
          self.pos += 1
        } else {
          state = EndDash
        }
      LessThanBangDashDash => state = End
      EndDash =>
        if c == '-' {
          state = End
          self.pos += 1
        } else {
          data.write_char('-')
          state = Body
        }
      End =>
        if c == '>' {
          self.pos += 1
          return Comment(Cmt(data.to_string()))
        } else if c == '!' {
          state = EndBang
          self.pos += 1
        } else if c == '-' {
          data.write_char('-')
          self.pos += 1
        } else {
          data.write_string("--")
          state = Body
        }
      EndBang =>
        if c == '-' {
          data.write_string("--!")
          state = EndDash
          self.pos += 1
        } else if c == '>' {
          self.pos += 1
          return Comment(Cmt(data.to_string()))
        } else {
          data.write_string("--!")
          state = Body
        }
    }
  }
  Comment(Cmt(data.to_string()))
}

///|
/// A DOCTYPE, after the keyword: it ends at the first `>`, quoted or not.
fn Tokenizer::doctype(self : Tokenizer) -> HtmlToken {
  let chars = self.chars
  let n = chars.length()
  while self.pos < n && is_html_space(chars[self.pos]) {
    self.pos += 1
  }
  let name = StringBuilder()
  while self.pos < n &&
        !(is_html_space(chars[self.pos]) || chars[self.pos] == '>') {
    name.write_char(ascii_lower(chars[self.pos]))
    self.pos += 1
  }
  let rest_start = self.pos
  while self.pos < n && chars[self.pos] != '>' {
    self.pos += 1
  }
  let eof = self.pos >= n
  let rest = self.slice(rest_start, self.pos)
  if !eof {
    self.pos += 1
  }
  let name = name.to_string()
  Doctype(name, !rest.iter().all(is_html_space), eof || name == "")
}
