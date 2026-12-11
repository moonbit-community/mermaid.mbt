///|
/// Equivalent to JS `(?:[0-9]+\.[0-9]+(?!\.))|(?:0|[1-9][0-9]*(?!\.))`,
/// preserving greedy backtracking when followed by a trailing dot.
fn match_radar_number(rest : StringView) -> Int32? {
  let n = rest.length()
  let mut i = 0
  while i < n && rest[i] is ('0'..<='9') {
    i += 1
  }
  if i == 0 {
    return None
  }
  // Branch 1: `[0-9]+\.[0-9]+(?!\.)`
  if i < n && rest[i] == '.' {
    let mut j = i + 1
    while j < n && rest[j] is ('0'..<='9') {
      j += 1
    }
    let frac_len = j - (i + 1)
    if frac_len > 0 {
      if j == n || rest[j] != '.' {
        return Some(j)
      }
      if frac_len >= 2 {
        return Some(j - 1)
      }
    }
  }
  // Branch 2: `0|[1-9][0-9]*(?!\.)`
  if rest[0] == '0' {
    return Some(1)
  }
  if i == n || rest[i] != '.' {
    return Some(i)
  }
  if i >= 2 {
    return Some(i - 1)
  }
  None
}

///|
/// The token types of `radar.langium`, in the order Langium's lexer tries
/// them: keywords longest first, then the grammar's own terminal, then
/// those of `common.langium`. Keywords made of identifier characters give
/// way to a longer identifier.
let token_types : Array[@langium.TokenType] = [
  @langium.keyword_token("radar-beta:"),
  // `radar-beta` must be followed by white space, a comment or the end.
  @langium.diagram_keyword_token("radar-beta", longer_alt=["ID"]),
  @langium.keyword_token("showLegend", longer_alt=["ID"]),
  @langium.keyword_token("graticule", longer_alt=["ID"]),
  @langium.keyword_token("curve", longer_alt=["ID"]),
  @langium.keyword_token("ticks", longer_alt=["ID"]),
  @langium.keyword_token("axis", longer_alt=["ID"]),
  @langium.keyword_token("max", longer_alt=["ID"]),
  @langium.keyword_token("min", longer_alt=["ID"]),
  @langium.keyword_token(":"),
  @langium.keyword_token(","),
  @langium.keyword_token("["),
  @langium.keyword_token("]"),
  @langium.keyword_token("{"),
  @langium.keyword_token("}"),
  @langium.regex_token("GRATICULE", re"^(?:circle|polygon)"),
  @langium.regex_token("BOOLEAN", re"^(?:true|false)"),
  @langium.acc_descr_token(),
  @langium.acc_title_token(),
  @langium.title_token(),
  @langium.matcher_token("NUMBER", match_radar_number),
  @langium.quoted_string_token(),
  @langium.regex_token("ID", re"^[0-9A-Za-z_](?:[\-0-9A-Za-z_]*[0-9A-Za-z_])?"),
  @langium.regex_token("NEWLINE", re"^\r?\n"),
  @langium.regex_token("WHITESPACE", re"^[\t ]+", hidden=true),
  @langium.yaml_token(),
  @langium.directive_token(),
  @langium.single_line_comment_token(),
]
