///|
/// A keyword, which gives way to an identifier that goes on.
fn word(text : String) -> @langium.TokenType {
  @langium.keyword_token(text, longer_alt=["ID"])
}

///|
/// The token types of `architecture.langium`, in the order Langium's lexer
/// tries them, read out of the bundle
/// (`createArchitectureServices().Architecture.parser.Lexer.definition`):
/// keywords longest first, then the terminals in grammar order, the
/// imported `arch.langium` ones last.
///
/// The order has consequences. A side of an edge (`L`, `R`, `T`, `B`) is
/// tried before an identifier and has no longer alternative, so an
/// identifier cannot start with one of those letters; and a title starts
/// wherever `title` is written, before an identifier could take it.
let token_types : Array[@langium.TokenType] = [
  word("architecture-beta"),
  word("junction"),
  word("service"),
  word("column"),
  word("group"),
  word("align"),
  word("row"),
  @langium.keyword_token("--", longer_alt=["YAML"]),
  word("in"),
  @langium.keyword_token(":"),
  @langium.keyword_token("-", longer_alt=["YAML"]),
  @langium.regex_token("ARROW_DIRECTION", re"^[LRTB]"),
  @langium.literal_token("ARROW_GROUP", "{group}"),
  @langium.regex_token("ARROW_INTO", re"^[<>]"),
  @langium.acc_descr_token(),
  @langium.acc_title_token(),
  @langium.title_token(),
  @langium.quoted_string_token(),
  @langium.regex_token("ID", re"^[0-9A-Za-z_](?:[\-0-9A-Za-z_]*[0-9A-Za-z_])?"),
  @langium.regex_token("NEWLINE", re"^\r?\n"),
  @langium.regex_token("WHITESPACE", re"^[\t ]+", hidden=true),
  @langium.yaml_token(),
  @langium.directive_token(),
  @langium.single_line_comment_token(),
  @langium.regex_token("ARCH_ICON", re"^\([0-9A-Za-z_\-:]+\)"),
  @langium.regex_token(
    "ARCH_TITLE", re"^\[(?:\"(?:[^\"\\]|\\[^\n\r\u2028\u2029])*\"|'(?:[^'\\]|\\[^\n\r\u2028\u2029])*'|[^\[\]\r\n]+)\]",
  ),
]
