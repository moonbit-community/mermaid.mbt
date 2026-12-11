// The token stream of the git graph grammar, cut the way Langium's lexer
// (chevrotain) cuts it: at every position the token types are tried in a
// fixed order and the first one that matches wins, whatever its length.
// That order is what makes `branch 1abc` or `branch title-fix` a syntax
// error upstream, so it is reproduced rather than approximated.

///|
#derive(Eq)
priv enum TokenKind {
  Keyword(String)
  AccDescr
  AccTitle
  Title
  Int
  Str
  Newline
  Reference
}

///|
priv struct Token {
  kind : TokenKind
  text : String
  offset : Int32
}

///|
/// The grammar's keywords, longest first, as Langium orders them. Keywords
/// that are also references give way to a longer reference: `commits` is
/// a branch name, not `commit` followed by `s`.
let keywords : Array[String] = [
  "cherry-pick", "HIGHLIGHT", "gitGraph:", "checkout", "gitGraph", "REVERSE", "parent:",
  "commit", "NORMAL", "branch", "switch", "order:", "merge", "type:", "msg:", "tag:",
  "id:", "LR", "TB", "BT", ":",
]

///|
/// Match JS `0|[1-9][0-9]*(?!\.)`, including backtracking `[1-9][0-9]*` by one
/// digit when a multi-digit integer is followed by `.` (e.g. `"12.5"` -> `"1"`).
fn match_int(rest : StringView) -> Int32? {
  if rest.is_empty() {
    return None
  }
  let c0 = rest.code_unit_at(0).to_int()
  if c0 == '0'.to_int() {
    return Some(1)
  }
  if c0 < '1'.to_int() || c0 > '9'.to_int() {
    return None
  }
  let n = rest.length()
  let mut i = 1
  while i < n {
    let c = rest.code_unit_at(i).to_int()
    if c >= '0'.to_int() && c <= '9'.to_int() {
      i += 1
    } else {
      break
    }
  }
  if i < n && rest.code_unit_at(i).to_int() == '.'.to_int() {
    if i > 1 {
      Some(i - 1)
    } else {
      None
    }
  } else {
    Some(i)
  }
}

///|
/// The token table of `gitGraph.langium` and `common.langium`, in chevrotain
/// precedence order.
let token_types : Array[@langium.TokenType] = {
  let types : Array[@langium.TokenType] = []
  for word in keywords {
    if word == "gitGraph" {
      types.push(@langium.diagram_keyword_token(word, longer_alt=["REFERENCE"]))
    } else if !word.contains(":") {
      types.push(@langium.keyword_token(word, longer_alt=["REFERENCE"]))
    } else {
      types.push(@langium.keyword_token(word))
    }
  }
  types.push(@langium.acc_descr_token())
  types.push(@langium.acc_title_token())
  types.push(@langium.title_token())
  types.push(@langium.matcher_token("INT", match_int))
  types.push(@langium.quoted_string_token())
  types.push(@langium.regex_token("NEWLINE", re"^\r?\n"))
  types.push(@langium.regex_token("WHITESPACE", re"^[\t ]+", hidden=true))
  types.push(@langium.yaml_token())
  types.push(@langium.directive_token())
  types.push(@langium.single_line_comment_token())
  types.push(
    @langium.regex_token(
      "REFERENCE", re"^[0-9A-Za-z_](?:[\-./0-9A-Za-z_]*[\-0-9A-Za-z_])?",
    ),
  )
  types
}

///|
/// Cut `input` into tokens, hidden ones dropped. A position where no
/// token type matches is an error, as it is for mermaid's parser.
fn tokenize(input : String) -> Array[Token] raise @langium.ParseError {
  @langium.tokenize(input, token_types).map(tok => {
    let kind : TokenKind = match tok.kind {
      "ACC_DESCR" => AccDescr
      "ACC_TITLE" => AccTitle
      "TITLE" => Title
      "INT" => Int
      "STRING" => Str
      "NEWLINE" => Newline
      "REFERENCE" => Reference
      kw => Keyword(kw)
    }
    { kind, text: tok.text, offset: tok.offset, }
  })
}
