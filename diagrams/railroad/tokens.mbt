// The token types of the four grammars, in the order Langium's lexer
// tries them, read out of the bundle
// (`createRailroadServices().Railroad.parser.Lexer.definition` and its
// three siblings): keywords longest first, then the terminals in grammar
// order. The first type that matches wins, unless one of its longer
// alternatives matches more.

///|
/// The diagram's keyword, which white space, a comment or the end must
/// follow; an identifier that goes on is an identifier.
fn diagram_keyword(keyword : String, identifier : String) -> @langium.TokenType {
  @langium.diagram_keyword_token(keyword, longer_alt=[identifier])
}

///|
/// The terminals every grammar starts with: the title and the
/// accessibility texts. Unlike those of the common grammar they take no
/// white space before them.
fn common_terminals() -> Array[@langium.TokenType] {
  [
    @langium.title_token(leading_ws=false),
    @langium.acc_title_token(leading_ws=false),
    @langium.acc_descr_token(leading_ws=false),
  ]
}

///|
/// The hidden terminals every grammar has: white space, line breaks
/// included, frontmatter, directives and `%%` comments.
fn hidden_terminals() -> Array[@langium.TokenType] {
  [
    @langium.regex_token("WHITESPACE", re"^[\t \r\n]+", hidden=true),
    @langium.yaml_token(),
    @langium.directive_token(),
    @langium.single_line_comment_token(),
  ]
}

///|
/// An identifier of the constructor, EBNF and PEG notations.
let identifier_re : @string.Regex = re"^[A-Z_a-z][0-9A-Za-z_\-]*"

///|
/// A `/* ... */` comment.
fn block_comment_token() -> @langium.TokenType {
  @langium.matcher_token(
    "BLOCK_COMMENT",
    rest => {
      if rest.has_prefix("/*") {
        rest[2:].find("*/").map(i => i + 4)
      } else {
        None
      }
    },
    hidden=true,
  )
}

///|
/// `railroad.langium`: the constructors are keywords.
let ir_tokens : Array[@langium.TokenType] = [
  diagram_keyword("railroad-beta", "ID"),
  @langium.keyword_token("nonterminal", longer_alt=["ID"]),
  @langium.keyword_token("zeroOrMore", longer_alt=["ID"]),
  @langium.keyword_token("oneOrMore", longer_alt=["ID"]),
  @langium.keyword_token("sequence", longer_alt=["ID"]),
  @langium.keyword_token("optional", longer_alt=["ID"]),
  @langium.keyword_token("terminal", longer_alt=["ID"]),
  @langium.keyword_token("special", longer_alt=["ID"]),
  @langium.keyword_token("choice", longer_alt=["ID"]),
  @langium.keyword_token("="),
  @langium.keyword_token(";"),
  @langium.keyword_token("("),
  @langium.keyword_token(","),
  @langium.keyword_token(")"),
  ..common_terminals(),
  @langium.regex_token("ID", identifier_re),
  @langium.quoted_string_token(),
  ..hidden_terminals(),
  block_comment_token(),
]

///|
/// `railroad-ebnf.langium`. An opening parenthesis gives way to an ISO
/// comment `(* ... *)`, a question mark to a special sequence `? ... ?`
/// and a minus to frontmatter.
let ebnf_tokens : Array[@langium.TokenType] = [
  diagram_keyword("railroad-ebnf-beta", "ID"),
  @langium.keyword_token("::="),
  @langium.keyword_token("="),
  @langium.keyword_token(";"),
  @langium.keyword_token("|"),
  @langium.keyword_token(","),
  @langium.keyword_token("(", longer_alt=["ISO_COMMENT"]),
  @langium.keyword_token(")"),
  @langium.keyword_token("["),
  @langium.keyword_token("]"),
  @langium.keyword_token("{"),
  @langium.keyword_token("}"),
  @langium.keyword_token("?", longer_alt=["SPECIAL_SEQUENCE"]),
  @langium.keyword_token("*"),
  @langium.keyword_token("+"),
  @langium.keyword_token("-", longer_alt=["YAML"]),
  ..common_terminals(),
  @langium.regex_token("ID", identifier_re),
  @langium.quoted_string_token(),
  // At least one character that is not white space between the question
  // marks, and no semicolon: a special sequence stays within its rule.
  // Equivalent to JS `\?(?=[^?;]*[^?\s;][^?;]*\?)[^?;]*\?`.
  @langium.regex_token(
    "SPECIAL_SEQUENCE", re"^\?[^?;]*[^?\t\n\v\f\r \u00a0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000\ufeff;][^?;]*\?",
  ),
  ..hidden_terminals(),
  block_comment_token(),
  @langium.matcher_token(
    "ISO_COMMENT",
    rest => {
      if rest.has_prefix("(*") {
        rest[2:].find("*)").map(i => i + 4)
      } else {
        None
      }
    },
    hidden=true,
  ),
]

///|
/// `railroad-abnf.langium`. A semicolon gives way to a comment, which
/// runs to the end of the line: the semicolon that ends a rule must be
/// the last character of its line.
let abnf_tokens : Array[@langium.TokenType] = [
  diagram_keyword("railroad-abnf-beta", "RULENAME"),
  @langium.keyword_token("="),
  @langium.keyword_token(";", longer_alt=["COMMENT"]),
  @langium.keyword_token("/"),
  @langium.keyword_token("("),
  @langium.keyword_token(")"),
  @langium.keyword_token("["),
  @langium.keyword_token("]"),
  ..common_terminals(),
  @langium.regex_token("RULENAME", re"^[A-Za-z][A-Za-z0-9\-]*"),
  @langium.regex_token("STRING", re"^\"[^\"]*\""),
  @langium.regex_token(
    "NUMVAL", re"^%[xXdDbB][0-9A-Fa-f]+(?:-[0-9A-Fa-f]+|\.[0-9A-Fa-f]+)*",
  ),
  @langium.regex_token("REPEAT", re"^[0-9]*\*[0-9]*"),
  @langium.regex_token("EXACT_REPEAT", re"^[0-9]+"),
  ..hidden_terminals(),
  @langium.regex_token("COMMENT", re"^;[^\n\r]*", hidden=true),
]

///|
/// `railroad-peg.langium`.
let peg_tokens : Array[@langium.TokenType] = [
  diagram_keyword("railroad-peg-beta", "ID"),
  @langium.keyword_token("<-"),
  @langium.keyword_token(";"),
  @langium.keyword_token("/"),
  @langium.keyword_token("&"),
  @langium.keyword_token("!"),
  @langium.keyword_token("?"),
  @langium.keyword_token("*"),
  @langium.keyword_token("+"),
  @langium.keyword_token("("),
  @langium.keyword_token(")"),
  @langium.keyword_token("."),
  ..common_terminals(),
  @langium.regex_token("ID", identifier_re),
  @langium.quoted_string_token(),
  ..hidden_terminals(),
  @langium.regex_token("LINE_COMMENT", re"^#[^\n\r]*", hidden=true),
]
