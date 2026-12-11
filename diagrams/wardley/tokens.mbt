///|
fn scan_word_tail(rest : StringView, start : Int32) -> Int32 {
  let n = rest.length()
  let mut i = start
  while i < n {
    let u = rest[i]
    if u is ('A'..<='Z' | 'a'..<='z' | '0'..<='9' | '_' | '(' | ')' | '&') {
      i += 1
    } else if u == '-' && !(i + 1 < n && rest[i + 1] == '>') {
      i += 1
    } else {
      break
    }
  }
  i
}

///|
/// Equivalent to JS:
/// `(?!title\s|accTitle|accDescr)[A-Za-z](?:[A-Za-z0-9_()&]|-(?!>))*(?:[ \t]+[A-Za-z(](?:[A-Za-z0-9_()&]|-(?!>))*)*`
fn match_name_with_spaces(rest : StringView) -> Int32? {
  if rest.has_prefix("accTitle") || rest.has_prefix("accDescr") {
    return None
  }
  if rest.strip_prefix("title") is Some(after) &&
    after is [c, ..] &&
    @langium.is_js_ws_char(c) {
    return None
  }
  let n = rest.length()
  guard n > 0 && rest[0] is ('A'..<='Z' | 'a'..<='z') else { return None }
  let mut pos = scan_word_tail(rest, 1)
  while pos < n {
    let mut after_ws = pos
    while after_ws < n && rest[after_ws] is (' ' | '\t') {
      after_ws += 1
    }
    if after_ws > pos &&
      after_ws < n &&
      rest[after_ws] is ('A'..<='Z' | 'a'..<='z' | '(') {
      pos = scan_word_tail(rest, after_ws + 1)
    } else {
      break
    }
  }
  Some(pos)
}

///|
/// Equivalent to JS `0|[1-9][0-9]*(?!\.)`, preserving greedy backtracking on
/// trailing dots.
fn match_wardley_int(rest : StringView) -> Int32? {
  let n = rest.length()
  guard n > 0 else { return None }
  if rest[0] == '0' {
    return Some(1)
  }
  guard rest[0] is ('1'..<='9') else { return None }
  let mut i = 1
  while i < n && rest[i] is ('0'..<='9') {
    i += 1
  }
  if i == n || rest[i] != '.' {
    Some(i)
  } else if i >= 2 {
    Some(i - 1)
  } else {
    None
  }
}

///|
/// The token types of `wardley.langium`, in the order Langium's lexer
/// tries them (read out of the bundle): punctuation, the grammar's own
/// terminals, then those of `common.langium`.
///
/// The keywords are regular-expression terminals here, not Langium
/// keywords, so none gives way to a longer name: a name that starts with
/// `size`, `note`, `build`, ... is cut after the keyword, and upstream
/// then rejects the line. `NAME_WITH_SPACES` comes after them and takes
/// the words of a name, spaces included, as one token.
let token_types : Array[@langium.TokenType] = [
  @langium.keyword_token("["),
  @langium.keyword_token(","),
  @langium.keyword_token("]"),
  @langium.keyword_token("@"),
  @langium.keyword_token("/"),
  @langium.keyword_token("("),
  @langium.keyword_token(")"),
  @langium.keyword_token("-", longer_alt=["ARROW", "LINK_ARROW", "YAML"]),
  @langium.keyword_token("{"),
  @langium.keyword_token("}"),
  @langium.regex_token("WARDLEY_NUMBER", re"^[0-9]+\.[0-9]+"),
  @langium.literal_token("ARROW", "->"),
  @langium.regex_token("LINK_PORT", re"^(?:\+<>|\+>|\+<)"),
  @langium.regex_token(
    "LINK_ARROW", re"^(?:-->|-\.->|>|\+'[^']*'<>|\+'[^']*'<|\+'[^']*'>)",
  ),
  @langium.regex_token("LINK_LABEL", re"^;[^\n\r]+"),
  @langium.regex_token("STRATEGY", re"^(?:build|buy|outsource|market)"),
  @langium.literal_token("KW_WARDLEY", "wardley-beta"),
  @langium.literal_token("KW_SIZE", "size"),
  @langium.literal_token("KW_EVOLUTION", "evolution"),
  @langium.literal_token("KW_ANCHOR", "anchor"),
  @langium.literal_token("KW_COMPONENT", "component"),
  @langium.literal_token("KW_LABEL", "label"),
  @langium.literal_token("KW_INERTIA", "inertia"),
  @langium.literal_token("KW_EVOLVE", "evolve"),
  @langium.literal_token("KW_PIPELINE", "pipeline"),
  @langium.literal_token("KW_NOTE", "note"),
  @langium.literal_token("KW_ANNOTATIONS", "annotations"),
  @langium.literal_token("KW_ANNOTATION", "annotation"),
  @langium.literal_token("KW_ACCELERATOR", "accelerator"),
  @langium.literal_token("KW_DEACCELERATOR", "deaccelerator"),
  @langium.matcher_token("NAME_WITH_SPACES", match_name_with_spaces),
  @langium.regex_token("WS", re"^[ \t]+", hidden=true),
  @langium.acc_descr_token(),
  @langium.acc_title_token(),
  @langium.title_token(),
  @langium.matcher_token("INT", match_wardley_int),
  @langium.quoted_string_token(),
  @langium.regex_token("ID", re"^[0-9A-Za-z_](?:[\-0-9A-Za-z_]*[0-9A-Za-z_])?"),
  @langium.regex_token("NEWLINE", re"^\r?\n"),
  @langium.regex_token("WHITESPACE", re"^[\t ]+", hidden=true),
  @langium.yaml_token(),
  @langium.directive_token(),
  @langium.single_line_comment_token(),
]
