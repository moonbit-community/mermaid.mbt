///|
/// A keyword, which gives way to an identifier that goes on.
fn word(text : String) -> @langium.TokenType {
  @langium.keyword_token(text, longer_alt=["ID"])
}

///|
/// Equivalent to JS `\{[\t ]*\r?\n(?:[\S\s]*?\r?\n)?\}(?:\r?\n|(?!\S))`,
/// preserving the greedy-optional outer `(?:...)?` search order.
fn match_data_block(rest : StringView) -> Int32? {
  guard rest.has_prefix("{") else { return None }
  let mut header_end = 1
  while header_end < rest.length() && rest[header_end] is (' ' | '\t') {
    header_end += 1
  }
  if rest[header_end:].has_prefix("\r\n") {
    header_end += 2
  } else if rest[header_end:].has_prefix("\n") {
    header_end += 1
  } else {
    return None
  }
  let mut line = header_end
  while rest[line:].find("\n") is Some(nl) {
    line += nl + 1
    if rest[line:].has_prefix("}") &&
      @langium.match_trailing_eol_or_ws(rest[line + 1:]) is Some(extra) {
      return Some(line + 1 + extra)
    }
  }
  if rest[header_end:].has_prefix("}") &&
    @langium.match_trailing_eol_or_ws(rest[header_end + 1:]) is Some(extra) {
    return Some(header_end + 1 + extra)
  }
  None
}

///|
/// The token types of `event-modeling.langium`, in the order Langium's
/// lexer tries them, read out of the bundle
/// (`createEventModelingServices().EventModel.parser.Lexer.definition`):
/// keywords longest first, then the terminals in grammar order.
///
/// The order has consequences. An identifier comes before the title and
/// the accessibility texts, so `title` at the start of a line is an
/// identifier, and white space comes after them: they are only seen
/// behind another token of their line, with the blanks before them.
let token_types : Array[@langium.TokenType] = [
  // `eventmodeling` must be followed by white space, a comment or the end.
  @langium.diagram_keyword_token("eventmodeling", longer_alt=["ID"]),
  word("resetframe"),
  word("readmodel"),
  word("processor"),
  word("timeframe"),
  word("command"),
  word("entity"),
  word("event"),
  word("jsobj"),
  word("figma"),
  word("given"),
  word("json"),
  word("salt"),
  word("html"),
  word("text"),
  word("data"),
  word("note"),
  word("when"),
  word("then"),
  word("rmo"),
  word("cmd"),
  word("evt"),
  word("pcr"),
  word("uri"),
  @langium.keyword_token("->>"),
  word("gwt"),
  word("ui"),
  word("md"),
  word("tf"),
  @langium.keyword_token("[["),
  @langium.keyword_token("]]"),
  word("rf"),
  @langium.keyword_token("`"),
  @langium.keyword_token("."),
  @langium.regex_token("ID", re"^[_a-zA-Z][0-9A-Za-z_]*"),
  @langium.regex_token("FID", re"^[0-9]{1,3}"),
  // Data on one line: in braces, or a string in either kind of quotes,
  // each up to the last closing one of the line.
  @langium.regex_token(
    "DATA_INLINE", re"^(?:[{][^\n\r\u2028\u2029]*[}]|\"[^\n\r\u2028\u2029]*\"|'[^\n\r\u2028\u2029]*')",
  ),
  // Data over several lines: the opening brace ends its line and the
  // closing one starts its own.
  @langium.matcher_token("DATA_BLOCK", match_data_block),
  @langium.acc_descr_token(),
  @langium.acc_title_token(),
  @langium.title_token(),
  // Explicit JS `\s` class.
  @langium.regex_token(
    "WS",
    re"^[\t\n\v\f\r \u00a0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000\ufeff]+",
    hidden=true,
  ),
  @langium.yaml_token(),
  @langium.directive_token(),
  @langium.single_line_comment_token(),
  @langium.matcher_token(
    "ML_COMMENT",
    rest => {
      if rest.has_prefix("/*") {
        rest[2:].find("*/").map(i => i + 4)
      } else {
        None
      }
    },
    hidden=true,
  ),
  @langium.regex_token("SL_COMMENT", re"^//[^\n\r]*", hidden=true),
]
