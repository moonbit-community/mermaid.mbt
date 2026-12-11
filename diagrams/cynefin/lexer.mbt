// The token types of `cynefin.langium`, in the order the lexer tries
// them: the keywords, longest first, then the grammar's own terminal and
// the common ones. Domain names are a terminal without a word boundary,
// so `complexity` is the token `complex` followed by text no terminal
// matches.

///|
let token_types : Array[@langium.TokenType] = [
  @langium.keyword_token("cynefin-beta:"),
  // Upstream's token builder forbids text right after the bare keyword.
  @langium.diagram_keyword_token("cynefin-beta"),
  @langium.keyword_token("-->"),
  @langium.keyword_token(":"),
  @langium.regex_token(
    "DOMAIN_NAME", re"^(?:complex|complicated|clear|chaotic|confusion)",
  ),
  @langium.acc_descr_token(),
  @langium.acc_title_token(),
  @langium.title_token(),
  @langium.quoted_string_token(),
  @langium.regex_token("NEWLINE", re"^\r?\n"),
  @langium.regex_token("WHITESPACE", re"^[\t ]+", hidden=true),
  @langium.yaml_token(),
  @langium.directive_token(),
  @langium.single_line_comment_token(),
]

///|
/// The value of a STRING token: without its quotes, escapes resolved.
fn unquote(token : String) -> String {
  let out = StringBuilder()
  let mut i = 1
  while i < token.length() - 1 {
    let unit = token[i]
    if unit == '\\' {
      i += 1
      match token[i] {
        'b' => out.write_char('\b')
        'f' => out.write_char('\u{0c}')
        'n' => out.write_char('\n')
        'r' => out.write_char('\r')
        't' => out.write_char('\t')
        'v' => out.write_char('\u{0b}')
        '0' => out.write_char('\u{00}')
        _ => out.write_view(token[i:i + 1])
      }
    } else {
      out.write_view(token[i:i + 1])
    }
    i += 1
  }
  out.to_string()
}
