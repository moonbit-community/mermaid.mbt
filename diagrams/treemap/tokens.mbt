///|
/// The token types of `treemap.langium`, in the order Langium's lexer
/// tries them. The grammar has no keywords and hides line breaks, so a
/// treemap is one stream of items; white space is an `INDENTATION` token
/// wherever it stands, at the start of a line or not.
let token_types : Array[@langium.TokenType] = [
  @langium.acc_descr_token(),
  @langium.acc_title_token(),
  @langium.title_token(),
  @langium.regex_token("TREEMAP_KEYWORD", re"^(?:treemap-beta|treemap)"),
  // Explicit JS `\s` class (`[\t\n\v\f\r \u00a0...]`).
  @langium.regex_token(
    "CLASS_DEF", re"^classDef[\t\n\v\f\r \u00a0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000\ufeff]+([a-zA-Z_][a-zA-Z0-9_]+)(?:[\t\n\v\f\r \u00a0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000\ufeff]+([^;\r\n]*))?;?",
  ),
  @langium.literal_token("STYLE_SEPARATOR", ":::"),
  @langium.literal_token("SEPARATOR", ":"),
  @langium.literal_token("COMMA", ","),
  @langium.regex_token("INDENTATION", re"^[ \t]+"),
  @langium.regex_token("ML_COMMENT", re"^%%[^\n]*", hidden=true),
  @langium.regex_token("NL", re"^\r?\n", hidden=true),
  @langium.regex_token("ID2", re"^[a-zA-Z_][a-zA-Z0-9_]*"),
  @langium.regex_token("NUMBER2", re"^[0-9_.,]+"),
  @langium.regex_token("STRING2", re"^(?:\"[^\"]*\"|'[^']*')"),
]
