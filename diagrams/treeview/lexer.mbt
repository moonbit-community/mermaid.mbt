// The token types of `treeView.langium`, in the order the lexer tries
// them: at every position the first one that matches wins, whatever its
// length. Line breaks are hidden, so the structure of the tree rests on
// the INDENTATION tokens alone, and on which terminal swallows a run of
// blanks first.

///|
/// Equivalent to JS:
/// `(?!:::|icon\(|##)[^ \t\n\r"'](?:(?![ \t]+:::[ \t]*[A-Za-z_]|[ \t]+icon\(|[ \t]+##)[^\n\r])*`
fn match_bare_name(rest : StringView) -> Int32? {
  if rest.has_prefix(":::") || rest.has_prefix("icon(") || rest.has_prefix("##") {
    return None
  }
  guard rest is [first, ..] &&
    !(first is (' ' | '\t' | '\n' | '\r' | '"' | '\'')) else {
    return None
  }
  let n = rest.length()
  let mut pos = first.utf16_len()
  while pos < n {
    let u = rest[pos]
    if u is ('\n' | '\r') {
      break
    }
    if u is (' ' | '\t') {
      let mut after = pos + 1
      while after < n && rest[after] is (' ' | '\t') {
        after += 1
      }
      let tail = rest[after:]
      if tail.has_prefix("icon(") || tail.has_prefix("##") {
        break
      }
      if tail.has_prefix(":::") {
        let mut k = after + 3
        while k < n && rest[k] is (' ' | '\t') {
          k += 1
        }
        if k < n && rest[k] is ('A'..<='Z' | 'a'..<='z' | '_') {
          break
        }
      }
      // Advance past the entire blank run at once (strictly O(line length)).
      pos = after
      continue
    }
    pos += 1
  }
  Some(pos)
}

///|
/// `WS` is left out: it never matches, INDENTATION being the same pattern
/// ahead of it.
let token_types : Array[@langium.TokenType] = [
  // The keyword must not run into other text (upstream's token builder
  // adds the lookahead), and gives way to a bare name that reads
  // further: `treeView-beta.md` is a name.
  @langium.diagram_keyword_token("treeView-beta", longer_alt=["BARE_NAME"]),
  @langium.acc_descr_token(),
  @langium.acc_title_token(),
  @langium.title_token(),
  @langium.regex_token(
    "CLASS_ANNOTATION", re"^[ \t]+:::[ \t]*[A-Za-z_][0-9A-Za-z_\-]*",
  ),
  @langium.regex_token(
    "ICON_ANNOTATION", re"^[ \t]+icon\([0-9A-Za-z_\-]*(?::[0-9A-Za-z_\-]+)?\)",
  ),
  @langium.regex_token("DESC_ANNOTATION", re"^[ \t]+##[^\n\r]*"),
  @langium.regex_token("INDENTATION", re"^[ \t]+"),
  @langium.regex_token("QUOTED_NAME", re"^(?:\"[^\"]*\"|'[^']*')"),
  @langium.regex_token("ML_COMMENT", re"^%%[^\n]*", hidden=true),
  @langium.regex_token("NL", re"^\r?\n", hidden=true),
  @langium.matcher_token("BARE_NAME", match_bare_name),
]
