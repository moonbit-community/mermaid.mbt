// Langium's lexer (chevrotain) as a table-driven tokenizer, for grammars
// whose token order matters: at every position the token types are tried
// in a fixed order and the first that matches wins, whatever its length.
// The order and the patterns of a grammar can be read out of the bundle
// with `createXServices().X.parser.Lexer.definition`.

///|
/// How a token type matches.
pub(all) enum TokenPattern {
  /// The text itself.
  Literal(String)
  /// A JavaScript regular expression, matched at the current position.
  Pattern(@jsregex.Regex)
  /// A compile-time-validated anchored `@string.Regex` (`re"^..."`).
  /// Callers should anchor with `^` so failed attempts short-circuit in O(1);
  /// the tokenizer also checks `before().is_empty()` as a correctness guard.
  Regex(@string.Regex)
  /// A matcher function taking the remaining input `StringView` and returning
  /// the matched length in UTF-16 code units.
  Matcher((StringView) -> Int32?)
}

///|
/// A token type of a grammar.
pub(all) struct TokenType {
  name : String
  pattern : TokenPattern
  /// Skipped and hidden tokens never reach the parser.
  hidden : Bool
  /// Token types (by name) that take over when they match more text at
  /// the same position: chevrotain's `LONGER_ALT`, which makes `axisX` an
  /// identifier rather than the keyword `axis` and an `X`.
  longer_alt : Array[String]
}

///|
/// A keyword or punctuation token, named after its text.
pub fn keyword_token(
  text : String,
  longer_alt~ : Array[String] = [],
) -> TokenType {
  { name: text, pattern: Literal(text), hidden: false, longer_alt, }
}

///|
/// A terminal matched by a fixed literal string with an explicit token name.
pub fn literal_token(
  name : String,
  text : String,
  hidden~ : Bool = false,
  longer_alt~ : Array[String] = [],
) -> TokenType {
  { name, pattern: Literal(text), hidden, longer_alt, }
}

///|
/// A terminal given by a compile-time anchored `@string.Regex` (`re"^..."`).
pub fn regex_token(
  name : String,
  regex : @string.Regex,
  hidden~ : Bool = false,
  longer_alt~ : Array[String] = [],
) -> TokenType {
  { name, pattern: Regex(regex), hidden, longer_alt, }
}

///|
/// A terminal matched by a custom `StringView -> Int32?` length function.
pub fn matcher_token(
  name : String,
  matcher : (StringView) -> Int32?,
  hidden~ : Bool = false,
  longer_alt~ : Array[String] = [],
) -> TokenType {
  { name, pattern: Matcher(matcher), hidden, longer_alt, }
}

///|
/// Whether `c` is an ECMAScript `\s` whitespace character (all 25 code points).
pub fn is_js_ws_char(c : Char) -> Bool {
  c
  is ('\t'
  | '\n'
  | '\u{0b}'
  | '\u{0c}'
  | '\r'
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
/// Whether `after` matches JS `(?!\S)` (empty or begins with an ECMAScript `\s`
/// character).
pub fn followed_by_ws_or_eof(after : StringView) -> Bool {
  !(after is [c, ..] && !is_js_ws_char(c))
}

///|
/// Equivalent to JS `(?:\r?\n|(?!\S))`: returns the extra trailing length
/// consumed (2 for `\r\n`, 1 for `\n`, 0 for EOF or JS `\s`), or `None`.
pub fn match_trailing_eol_or_ws(after : StringView) -> Int32? {
  if after.has_prefix("\r\n") {
    Some(2)
  } else if after.has_prefix("\n") {
    Some(1)
  } else if followed_by_ws_or_eof(after) {
    Some(0)
  } else {
    None
  }
}

///|
fn skip_blanks(rest : StringView) -> Int32 {
  // ASCII-only check on UTF-16 code units (`' '` / `'\t'` cannot appear as a
  // surrogate half).
  let mut i = 0
  while i < rest.length() && rest[i] is (' ' | '\t') {
    i += 1
  }
  i
}

///|
/// Length of `[^\n\r]*?(?=%%)|[^\n\r]*` from the start of `rest`.
fn line_up_to_comment(rest : StringView) -> Int32 {
  let n = rest.length()
  let mut i = 0
  while i < n {
    let u = rest[i]
    if u is ('\n' | '\r') {
      break
    }
    if u == '%' && i + 1 < n && rest[i + 1] == '%' {
      break
    }
    i += 1
  }
  i
}

///|
/// A diagram keyword (matched literally) that must be followed by `%%`,
/// whitespace, or EOF: equivalent to JS `word(?:(?=%%)|(?!\S))`.
pub fn diagram_keyword_token(
  word : String,
  longer_alt~ : Array[String] = [],
) -> TokenType {
  matcher_token(
    word,
    rest => {
      guard rest.strip_prefix(word) is Some(after) else { return None }
      if after.has_prefix("%%") || followed_by_ws_or_eof(after) {
        Some(word.length())
      } else {
        None
      }
    },
    longer_alt~,
  )
}

///|
/// Common Langium `TITLE` token:
/// `[\t ]*title(?:[\t ][^\n\r]*?(?=%%)|[\t ][^\n\r]*|)` (with optional leading
/// blanks controlled by `leading_ws`).
pub fn title_token(leading_ws~ : Bool = true) -> TokenType {
  matcher_token("TITLE", rest => {
    let mut pos = if leading_ws { skip_blanks(rest) } else { 0 }
    guard rest[pos:].has_prefix("title") else { return None }
    pos += 5
    if pos < rest.length() && rest[pos] is (' ' | '\t') {
      pos += 1
      pos += line_up_to_comment(rest[pos:])
    }
    Some(pos)
  })
}

///|
/// Common Langium `ACC_TITLE` token:
/// `[\t ]*accTitle[\t ]*:(?:[^\n\r]*?(?=%%)|[^\n\r]*)`.
pub fn acc_title_token(leading_ws~ : Bool = true) -> TokenType {
  matcher_token("ACC_TITLE", rest => {
    let mut pos = if leading_ws { skip_blanks(rest) } else { 0 }
    guard rest[pos:].has_prefix("accTitle") else { return None }
    pos += 8
    pos += skip_blanks(rest[pos:])
    guard pos < rest.length() && rest[pos] == ':' else { return None }
    pos += 1
    pos += line_up_to_comment(rest[pos:])
    Some(pos)
  })
}

///|
/// Common Langium `ACC_DESCR` token:
/// `[\t ]*accDescr(?:[\t ]*:([^\n\r]*?(?=%%)|[^\n\r]*)|\s*{([^}]*)})`.
pub fn acc_descr_token(leading_ws~ : Bool = true) -> TokenType {
  matcher_token("ACC_DESCR", rest => {
    let start = if leading_ws { skip_blanks(rest) } else { 0 }
    guard rest[start:].has_prefix("accDescr") else { return None }
    let after_kw = start + 8
    let colon_pos = after_kw + skip_blanks(rest[after_kw:])
    if colon_pos < rest.length() && rest[colon_pos] == ':' {
      let body_start = colon_pos + 1
      return Some(body_start + line_up_to_comment(rest[body_start:]))
    }
    // Block form: `\s*{[^}]*}`.
    let mut pos = after_kw
    let mut tail = rest[after_kw:]
    while tail is [c, .. next] && is_js_ws_char(c) {
      pos += c.utf16_len()
      tail = next
    }
    guard tail.strip_prefix("{") is Some(inside) else { return None }
    guard inside.find("}") is Some(close_rel) else { return None }
    Some(pos + 1 + close_rel + 1)
  })
}

///|
/// Common Langium hidden `YAML` frontmatter token:
/// `---[\t ]*\r?\n(?:[\S\s]*?\r?\n)?---(?:\r?\n|(?!\S))`.
pub fn yaml_token() -> TokenType {
  matcher_token(
    "YAML",
    rest => {
      guard rest.has_prefix("---") else { return None }
      let mut header_end = 3 + skip_blanks(rest[3:])
      if rest[header_end:].has_prefix("\r\n") {
        header_end += 2
      } else if rest[header_end:].has_prefix("\n") {
        header_end += 1
      } else {
        return None
      }
      // The outer `(?:[\S\s]*?\r?\n)?` is greedy while the inner `[\S\s]*?` is
      // lazy: try every subsequent line start earliest-first, and only fall
      // back to an empty body (closing `---` immediately at `header_end`) if
      // no later line closes the block.
      let mut line = header_end
      while rest[line:].find("\n") is Some(nl) {
        line += nl + 1
        if rest[line:].has_prefix("---") &&
          match_trailing_eol_or_ws(rest[line + 3:]) is Some(extra) {
          return Some(line + 3 + extra)
        }
      }
      if rest[header_end:].has_prefix("---") &&
        match_trailing_eol_or_ws(rest[header_end + 3:]) is Some(extra) {
        return Some(header_end + 3 + extra)
      }
      None
    },
    hidden=true,
  )
}

///|
/// Common Langium hidden `DIRECTIVE` token:
/// `[\t ]*%%{[\S\s]*?}%%(?:\r?\n|(?!\S))`.
pub fn directive_token() -> TokenType {
  matcher_token(
    "DIRECTIVE",
    rest => {
      let mut pos = skip_blanks(rest)
      guard rest[pos:].has_prefix("%%{") else { return None }
      pos += 3
      while pos < rest.length() {
        guard rest[pos:].find("}%%") is Some(rel) else { return None }
        let after_end = pos + rel + 3
        if match_trailing_eol_or_ws(rest[after_end:]) is Some(extra) {
          return Some(after_end + extra)
        }
        pos += rel + 1
      }
      None
    },
    hidden=true,
  )
}

///|
let single_line_comment_re : @string.Regex = re"^[\t ]*%%[^\n\r]*"

///|
/// Common Langium hidden `SINGLE_LINE_COMMENT` token: `[\t ]*%%[^\n\r]*`.
pub fn single_line_comment_token() -> TokenType {
  regex_token("SINGLE_LINE_COMMENT", single_line_comment_re, hidden=true)
}

///|
let quoted_string_re : @string.Regex = re"^(?:\"([^\"\\]|\\[^\n\r\u2028\u2029])*\"|'([^'\\]|\\[^\n\r\u2028\u2029])*')"

///|
/// Common Langium `STRING` token: `"([^"\\]|\\.)*"|'([^'\\]|\\.)*'`.
pub fn quoted_string_token() -> TokenType {
  regex_token("STRING", quoted_string_re)
}

///|
/// A terminal given by a JavaScript regular expression.
pub fn terminal_token(
  name : String,
  source : String,
  hidden~ : Bool = false,
  longer_alt~ : Array[String] = [],
) -> TokenType {
  let regex = try! @jsregex.Regex::compile(source)
  { name, pattern: Pattern(regex), hidden, longer_alt, }
}

///|
/// A token: the name of its type, its text and where it starts.
#derive(Debug)
pub(all) struct Token {
  kind : String
  text : String
  offset : Int32
}

///|
/// The end of the match of a token type at `at`, if it matches there.
fn TokenType::match_at(
  self : TokenType,
  input : String,
  rest : StringView,
  at : Int32,
) -> Int32? {
  match self.pattern {
    Literal(text) =>
      if rest.has_prefix(text) {
        Some(at + text.length())
      } else {
        None
      }
    Regex(regex) =>
      match regex.execute(rest) {
        Some(found) if found.before().is_empty() =>
          Some(at + found.content().length())
        _ => None
      }
    Matcher(f) => f(rest).map(len => at + len)
    Pattern(regex) =>
      match regex.match_prefix(input, from=at) {
        Some(found) => Some(found.end)
        None => None
      }
  }
}

///|
/// Cut `input` into the tokens the parser sees. A position where no token
/// type matches is an error, as it is for mermaid's parsers (chevrotain
/// would skip the character and report it).
pub fn tokenize(
  input : String,
  types : Array[TokenType],
) -> Array[Token] raise ParseError {
  let by_name : Map[String, TokenType] = Map([])
  for token_type in types {
    by_name[token_type.name] = token_type
  }
  let tokens = []
  let mut at = 0
  while at < input.length() {
    let rest = input[at:]
    let mut found : (TokenType, Int32)? = None
    for token_type in types {
      // A pattern that matches nothing is no match.
      guard token_type.match_at(input, rest, at) is Some(end) && end > at else {
        continue
      }
      let mut winner = (token_type, end)
      for name in token_type.longer_alt {
        guard by_name.get(name) is Some(alternative) else { continue }
        if alternative.match_at(input, rest, at) is Some(longer) && longer > end {
          winner = (alternative, longer)
          break
        }
      }
      found = Some(winner)
      break
    }
    guard found is Some((token_type, end)) else {
      let character = input.get_char(at).map(c => c.to_string()).unwrap_or("")
      raise ParseError(
        message="unexpected character: ->\{character}<- at offset: \{at}",
        offset=at,
      )
    }
    if !token_type.hidden {
      tokens.push({
        kind: token_type.name,
        text: input[at:end].to_owned(),
        offset: at,
      })
    }
    at = end
  }
  tokens
}

///|
/// A cursor over tokens, for recursive-descent parsers.
pub struct TokenStream {
  priv tokens : Array[Token]
  priv mut position : Int32
  priv length : Int32
}

///|
/// `length` is that of the input, for errors at its end.
pub fn TokenStream::new(tokens : Array[Token], length : Int32) -> TokenStream {
  { tokens, position: 0, length, }
}

///|
/// The kind of the next token, `"EOF"` at the end.
pub fn TokenStream::peek(self : TokenStream, ahead~ : Int32 = 0) -> String {
  if self.position + ahead < self.tokens.length() {
    self.tokens[self.position + ahead].kind
  } else {
    "EOF"
  }
}

///|
/// Whether the next token is of `kind`.
pub fn TokenStream::at(self : TokenStream, kind : String) -> Bool {
  self.peek() == kind
}

///|
/// Consume the next token when it is of `kind`.
pub fn TokenStream::accept(self : TokenStream, kind : String) -> Token? {
  if self.position < self.tokens.length() &&
    self.tokens[self.position].kind == kind {
    self.position += 1
    Some(self.tokens[self.position - 1])
  } else {
    None
  }
}

///|
/// Consume the next token, which must be of `kind`.
pub fn TokenStream::expect(
  self : TokenStream,
  kind : String,
) -> Token raise ParseError {
  match self.accept(kind) {
    Some(token) => token
    None => self.fail("Expecting token of type '\{kind}'")
  }
}

///|
/// Raise a syntax error at the next token.
pub fn[T] TokenStream::fail(
  self : TokenStream,
  message : String,
) -> T raise ParseError {
  let (found, offset) = if self.position < self.tokens.length() {
    let token = self.tokens[self.position]
    ("'\{token.text}'", token.offset)
  } else {
    ("the end of the input", self.length)
  }
  raise ParseError(message="\{message} but found \{found}", offset~)
}
