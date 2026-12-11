// Hand-written linear-time matchers for marked's GitHub-flavoured inline
// rules (replacing the `@jsregex` inline rules in `marked_rules.mbt`).
// All positions and lengths are UTF-16 code-unit offsets, matching JavaScript.

///|
fn code_at(s : String, i : Int32) -> Int32 {
  s.code_unit_at(i).to_int()
}

///|
fn is_ascii_alpha(c : Int32) -> Bool {
  (c >= 'a'.to_int() && c <= 'z'.to_int()) ||
  (c >= 'A'.to_int() && c <= 'Z'.to_int())
}

///|
fn is_ascii_alnum(c : Int32) -> Bool {
  is_ascii_alpha(c) || (c >= '0'.to_int() && c <= '9'.to_int())
}

///|
fn is_ascii_word(c : Int32) -> Bool {
  is_ascii_alnum(c) || c == '_'.to_int()
}

///|
/// `[!"#$%&'()*+,\-./:;<=>?@\[\]\\^_`{|}~]`: ASCII punctuation escapable by `\`.
fn is_md_ascii_punct(c : Int32) -> Bool {
  c is (0x21..<=0x2f | 0x3a..<=0x40 | 0x5b..<=0x60 | 0x7b..<=0x7e)
}

///|
/// `[a-zA-Z0-9.!#$%&'*+/=?_`{|}~-]`: local-part characters for email autolinks
/// and `inline_text` stop detection.
fn is_email_local_char(c : Int32) -> Bool {
  is_ascii_alnum(c) ||
  c
  is ('.'
  | '!'
  | '#'
  | '$'
  | '%'
  | '&'
  | '\''
  | '*'
  | '+'
  | '/'
  | '='
  | '?'
  | '_'
  | '`'
  | '{'
  | '|'
  | '}'
  | '~'
  | '-')
}

///|
/// Per-source scan cache used by `inline_level` to avoid quadratic/cubic
/// re-scanning on pathological inputs (e.g. `"[](" * N`, `"<!--" * N`,
/// `"a_" * N`, `"~a " * N`).
priv struct InlineScanCache {
  /// Index of the last non-JS-whitespace code unit in `source` (-1 if blank).
  last_non_ws : Int32
  /// Index of the last `')'` in `source` (-1 if none).
  last_rparen : Int32
  /// Earliest starting position where a terminator search reached EOF without
  /// finding its terminator (`n + 1` while none has failed).
  mut no_comment_from : Int32
  mut no_pi_from : Int32
  mut no_cdata_from : Int32
  mut no_decl_from : Int32
  /// Earliest starting position where `match_inline_del` scanned to EOF
  /// without seeing `\` or any valid closing run (for k=1 / k=2).
  mut no_del1_from : Int32
  mut no_del2_from : Int32
  /// Cached range `[failed_bare_start, failed_bare_max]` for which
  /// `match_inline_link` branch 2 found no valid tail.
  mut failed_bare_start : Int32
  mut failed_bare_max : Int32
  /// Cached result for `has_email_prefix` over a maximal run of email-local
  /// characters `[email_run_start, email_run_end)`.
  mut email_run_start : Int32
  mut email_run_end : Int32
  mut email_run_hit : Bool
  /// Cached result for `has_two_spaces_nl` over a maximal run of `' '`
  /// `[space_run_start, space_run_end)`.
  mut space_run_start : Int32
  mut space_run_end : Int32
  mut space_run_nl : Bool
}

///|
fn InlineScanCache::new(source : String) -> InlineScanCache {
  let n = source.length()
  let mut last_non_ws = -1
  let mut i = n - 1
  while i >= 0 {
    if !is_js_space_unit(code_at(source, i)) {
      last_non_ws = i
      break
    }
    i -= 1
  }
  let mut last_rparen = -1
  let mut j = n - 1
  while j >= 0 {
    if code_at(source, j) == ')'.to_int() {
      last_rparen = j
      break
    }
    j -= 1
  }
  let inf = n + 1
  {
    last_non_ws,
    last_rparen,
    no_comment_from: inf,
    no_pi_from: inf,
    no_cdata_from: inf,
    no_decl_from: inf,
    no_del1_from: inf,
    no_del2_from: inf,
    failed_bare_start: inf,
    failed_bare_max: -1,
    email_run_start: inf,
    email_run_end: -1,
    email_run_hit: false,
    space_run_start: inf,
    space_run_end: -1,
    space_run_nl: false,
  }
}

///|
/// `js_space_runs.replace_all(text, _ => " ")`: collapse every run of JS `\s`
/// code units to a single ASCII space.
fn collapse_js_spaces(text : String) -> String {
  let n = text.length()
  let mut has_ws = false
  for i in 0..<n {
    if is_js_space_unit(code_at(text, i)) {
      has_ws = true
      break
    }
  }
  if !has_ws {
    return text
  }
  let out = StringBuilder(capacity=n)
  let mut i = 0
  while i < n {
    if is_js_space_unit(code_at(text, i)) {
      out.write_char(' ')
      i += 1
      while i < n && is_js_space_unit(code_at(text, i)) {
        i += 1
      }
    } else {
      let start = i
      i += 1
      while i < n && !is_js_space_unit(code_at(text, i)) {
        i += 1
      }
      out.write_view(text.exact_view(start~, end=i))
    }
  }
  out.to_string()
}

///|
/// `/^<a /i`.
fn is_a_tag_start(text : String) -> Bool {
  text.length() >= 3 &&
  text.code_unit_at(0) == '<' &&
  (text.code_unit_at(1) == 'a' || text.code_unit_at(1) == 'A') &&
  text.code_unit_at(2) == ' '
}

///|
/// `/^<\/a>/i`.
fn is_a_tag_end(text : String) -> Bool {
  text.length() >= 4 &&
  text.code_unit_at(0) == '<' &&
  text.code_unit_at(1) == '/' &&
  (text.code_unit_at(2) == 'a' || text.code_unit_at(2) == 'A') &&
  text.code_unit_at(3) == '>'
}

///|
/// `/^\\([!"#$%&'()*+,\-./:;<=>?@\[\]\\^_`{|}~])/`: returns `(escaped_char, end)`.
fn match_inline_escape(source : String, pos : Int32) -> (Char, Int32)? {
  let n = source.length()
  guard pos + 1 < n && source.code_unit_at(pos) == '\\' else { return None }
  let c = code_at(source, pos + 1)
  guard is_md_ascii_punct(c) else { return None }
  Some((c.unsafe_to_char(), pos + 2))
}

///|
/// `/^<!--(?:-?>|[\s\S]*?-->)|^<\/[a-zA-Z][\w:-]*\s*>|^<[a-zA-Z][\w-]*(?:\s+[a-zA-Z:_][\w.:-]*(?:\s*=\s*"[^"]*"|\s*=\s*'[^']*'|\s*=\s*[^\s"'=<>`]+)?)*?\s*\/?>|^<\?[\s\S]*?\?>|^<![a-zA-Z]+\s[\s\S]*?>|^<!\[CDATA\[[\s\S]*?\]\]>/`
fn match_inline_tag(
  source : String,
  pos : Int32,
  cache : InlineScanCache,
) -> Int32? {
  let n = source.length()
  guard pos + 1 < n && source.code_unit_at(pos) == '<' else { return None }
  let next = code_at(source, pos + 1)
  if next == '!'.to_int() {
    // HTML comment: `<!--(?:-?>|[\s\S]*?-->)`
    if pos + 3 < n &&
      code_at(source, pos + 2) == '-'.to_int() &&
      code_at(source, pos + 3) == '-'.to_int() {
      let body = pos + 4
      if body < n && code_at(source, body) == '>'.to_int() {
        return Some(body + 1)
      }
      if body + 1 < n &&
        code_at(source, body) == '-'.to_int() &&
        code_at(source, body + 1) == '>'.to_int() {
        return Some(body + 2)
      }
      if body >= cache.no_comment_from {
        return None
      }
      match source.exact_view(start=body, end=n).find("-->") {
        Some(rel) => return Some(body + rel + 3)
        None => {
          cache.no_comment_from = body
          return None
        }
      }
    }
    // CDATA: `<![CDATA[[\s\S]*?]]>`
    if source.exact_view(start=pos, end=n).has_prefix("<![CDATA[") {
      let body = pos + 9
      if body >= cache.no_cdata_from {
        return None
      }
      match source.exact_view(start=body, end=n).find("]]>") {
        Some(rel) => return Some(body + rel + 3)
        None => {
          cache.no_cdata_from = body
          return None
        }
      }
    }
    // Declaration: `<![a-zA-Z]+\s[\s\S]*?>`
    if pos + 2 < n && is_ascii_alpha(code_at(source, pos + 2)) {
      let mut i = pos + 3
      while i < n && is_ascii_alpha(code_at(source, i)) {
        i += 1
      }
      if i < n && is_js_space_unit(code_at(source, i)) {
        let body = i + 1
        if body >= cache.no_decl_from {
          return None
        }
        match source.exact_view(start=body, end=n).find(">") {
          Some(rel) => return Some(body + rel + 1)
          None => {
            cache.no_decl_from = body
            return None
          }
        }
      }
    }
    return None
  }
  if next == '?'.to_int() {
    // Processing instruction: `<\?[\s\S]*?\?>`
    let body = pos + 2
    if body >= cache.no_pi_from {
      return None
    }
    match source.exact_view(start=body, end=n).find("?>") {
      Some(rel) => return Some(body + rel + 2)
      None => {
        cache.no_pi_from = body
        return None
      }
    }
  }
  if next == '/'.to_int() {
    // Closing tag: `<\/[a-zA-Z][\w:-]*\s*>`
    guard pos + 2 < n && is_ascii_alpha(code_at(source, pos + 2)) else {
      return None
    }
    let mut i = pos + 3
    while i < n {
      let c = code_at(source, i)
      if is_ascii_word(c) || c == ':'.to_int() || c == '-'.to_int() {
        i += 1
      } else {
        break
      }
    }
    while i < n && is_js_space_unit(code_at(source, i)) {
      i += 1
    }
    if i < n && code_at(source, i) == '>'.to_int() {
      return Some(i + 1)
    }
    return None
  }
  if is_ascii_alpha(next) {
    // Opening tag:
    // `<[a-zA-Z][\w-]*(?:\s+[a-zA-Z:_][\w.:-]*(?:\s*=\s*"[^"]*"|\s*=\s*'[^']*'|\s*=\s*[^\s"'=<>`]+)?)*?\s*\/?>`
    let mut i = pos + 2
    while i < n {
      let c = code_at(source, i)
      if is_ascii_word(c) || c == '-'.to_int() {
        i += 1
      } else {
        break
      }
    }
    while true {
      let ws_start = i
      while i < n && is_js_space_unit(code_at(source, i)) {
        i += 1
      }
      if i < n && code_at(source, i) == '>'.to_int() {
        return Some(i + 1)
      }
      if i + 1 < n &&
        code_at(source, i) == '/'.to_int() &&
        code_at(source, i + 1) == '>'.to_int() {
        return Some(i + 2)
      }
      // Next attribute requires at least one whitespace character before its name.
      guard i > ws_start && i < n else { return None }
      let c = code_at(source, i)
      guard is_ascii_alpha(c) || c == ':'.to_int() || c == '_'.to_int() else {
        return None
      }
      i += 1
      while i < n {
        let ch = code_at(source, i)
        if is_ascii_word(ch) ||
          ch == '.'.to_int() ||
          ch == ':'.to_int() ||
          ch == '-'.to_int() {
          i += 1
        } else {
          break
        }
      }
      let after_name = i
      while i < n && is_js_space_unit(code_at(source, i)) {
        i += 1
      }
      if i < n && code_at(source, i) == '='.to_int() {
        i += 1
        while i < n && is_js_space_unit(code_at(source, i)) {
          i += 1
        }
        guard i < n else { return None }
        let q = code_at(source, i)
        if q == '"'.to_int() || q == '\''.to_int() {
          i += 1
          while i < n && code_at(source, i) != q {
            i += 1
          }
          guard i < n else { return None }
          i += 1
        } else {
          let val_start = i
          while i < n {
            let v = code_at(source, i)
            if is_js_space_unit(v) || v is ('"' | '\'' | '=' | '<' | '>' | '`') {
              break
            }
            i += 1
          }
          guard i > val_start else { return None }
        }
      } else {
        i = after_name
      }
    }
  }
  None
}

///|
/// Scan the bracketed link label `((?:\[(?:\\[\s\S]|[^\[\]\\])*\]|\\[\s\S]|`[^`]*`|[^\[\]\\`])*?)`
/// starting right after the opening `[` at `start`. Returns the index of the
/// closing `]`.
fn scan_link_text(source : String, start : Int32) -> Int32? {
  let n = source.length()
  let mut i = start
  while i < n {
    let c = code_at(source, i)
    if c == ']'.to_int() {
      return Some(i)
    } else if c == '\\'.to_int() {
      guard i + 1 < n else { return None }
      i += 2
    } else if c == '['.to_int() {
      // Single-level nested `[...]`: `\[(?:\\[\s\S]|[^\[\]\\])*\]`
      i += 1
      let mut closed = false
      while i < n {
        let ch = code_at(source, i)
        if ch == ']'.to_int() {
          i += 1
          closed = true
          break
        } else if ch == '\\'.to_int() {
          guard i + 1 < n else { return None }
          i += 2
        } else if ch == '['.to_int() {
          return None
        } else {
          i += 1
        }
      }
      guard closed else { return None }
    } else if c == '`'.to_int() {
      // Backtick span: `` `[^`]*` ``
      i += 1
      while i < n && code_at(source, i) != '`'.to_int() {
        i += 1
      }
      guard i < n else { return None }
      i += 1
    } else {
      i += 1
    }
  }
  None
}

///|
/// Scan a non-blank reference label `((?!\s*\])(?:\\[\s\S]|[^\[\]\\])+)`
/// starting right after the opening `[` at `start`. Returns the index of the
/// closing `]`.
fn scan_ref_label(source : String, start : Int32) -> Int32? {
  let n = source.length()
  // Negative lookahead `(?!\s*\])` also guarantees `i > start` at `]`.
  let mut ws = start
  while ws < n && is_js_space_unit(code_at(source, ws)) {
    ws += 1
  }
  if ws < n && code_at(source, ws) == ']'.to_int() {
    return None
  }
  let mut i = start
  while i < n {
    let c = code_at(source, i)
    if c == ']'.to_int() {
      return Some(i)
    } else if c == '\\'.to_int() {
      guard i + 1 < n else { return None }
      i += 2
    } else if c == '['.to_int() {
      return None
    } else {
      i += 1
    }
  }
  None
}

///|
/// Match optional link title followed by `\s*\)`:
/// `("(?:\\"?|[^"\\])*"|'(?:\\'?|[^'\\])*'|\((?:\\\)?|[^)\\])*\))\s*\)`.
/// Because `\\"?` (and `\\'?`, `\\\)?`) has an optional closing character, the
/// regex engine can backtrack and let an escaped close character end the title
/// if the later close is not followed by `\s*\)`. We record all candidate ends
/// up to and including the first unescaped close, and try them from last to
/// first.
fn scan_link_title_and_close(source : String, pos : Int32) -> Int32? {
  let n = source.length()
  guard pos < n else { return None }
  let open = code_at(source, pos)
  let close = if open == '"'.to_int() {
    '"'.to_int()
  } else if open == '\''.to_int() {
    '\''.to_int()
  } else if open == '('.to_int() {
    ')'.to_int()
  } else {
    return None
  }
  let candidates : Array[Int32] = []
  let mut i = pos + 1
  while i < n {
    let c = code_at(source, i)
    if c == close {
      candidates.push(i + 1)
      break
    } else if c == '\\'.to_int() {
      i += 1
      if i < n && code_at(source, i) == close {
        candidates.push(i + 1)
        i += 1
      }
    } else {
      i += 1
    }
  }
  let mut idx = candidates.length() - 1
  while idx >= 0 {
    let mut k = candidates[idx]
    while k < n && is_js_space_unit(code_at(source, k)) {
      k += 1
    }
    if k < n && code_at(source, k) == ')'.to_int() {
      return Some(k + 1)
    }
    idx -= 1
  }
  None
}

///|
/// Match the tail of `inline_link` after the destination:
/// `(?:(?:[ \t]*(?:\n[ \t]*)?)<title>)?\s*\)`.
fn match_link_tail(source : String, dest_end : Int32) -> Int32? {
  let n = source.length()
  // Optional separator `[ \t]*(?:\n[ \t]*)?` + title (tried first, greedy).
  let mut sep = dest_end
  while sep < n &&
        (
          code_at(source, sep) == ' '.to_int() ||
          code_at(source, sep) == '\t'.to_int()
        ) {
    sep += 1
  }
  if sep < n && code_at(source, sep) == '\n'.to_int() {
    sep += 1
    while sep < n &&
          (
            code_at(source, sep) == ' '.to_int() ||
            code_at(source, sep) == '\t'.to_int()
          ) {
      sep += 1
    }
  }
  if scan_link_title_and_close(source, sep) is Some(end) {
    return Some(end)
  }
  // Without title: `\s*\)`.
  let mut k = dest_end
  while k < n && is_js_space_unit(code_at(source, k)) {
    k += 1
  }
  if k < n && code_at(source, k) == ')'.to_int() {
    Some(k + 1)
  } else {
    None
  }
}

///|
/// `/^!?\[((?:\[(?:\\[\s\S]|[^\[\]\\])*\]|\\[\s\S]|`[^`]*`|[^\[\]\\`])*?)\]\(\s*(<(?:\\.|[^\n<>\\])+>|[^ \t\n\x00-\x1f]*)(?:(?:[ \t]*(?:\n[ \t]*)?)("(?:\\"?|[^"\\])*"|'(?:\\'?|[^'\\])*'|\((?:\\\)?|[^)\\])*\)))?\s*\)/`
/// Returns `(end, text_len, href)` matching `found.end`, `group(1).length()`, `group(2)`.
fn match_inline_link(
  source : String,
  pos : Int32,
  cache : InlineScanCache,
) -> (Int32, Int32, String)? {
  let n = source.length()
  let mut i = pos
  if i < n && code_at(source, i) == '!'.to_int() {
    i += 1
  }
  guard i < n && code_at(source, i) == '['.to_int() else { return None }
  // Fast exit: any valid link needs a closing `)` after `[`.
  guard cache.last_rparen > i else { return None }
  let text_start = i + 1
  guard scan_link_text(source, text_start) is Some(text_end) else {
    return None
  }
  let text_len = text_end - text_start
  guard text_end + 1 < n && code_at(source, text_end + 1) == '('.to_int() else {
    return None
  }
  let mut dest_start = text_end + 2
  while dest_start < n && is_js_space_unit(code_at(source, dest_start)) {
    dest_start += 1
  }
  guard cache.last_rparen >= dest_start else { return None }
  // Branch 1: `<(?:\\.|[^\n<>\\])+>` (where JS `.` excludes `\n`, `\r`, `\u2028`, `\u2029`).
  if dest_start < n && code_at(source, dest_start) == '<'.to_int() {
    let mut j = dest_start + 1
    let mut ok = false
    while j < n {
      let c = code_at(source, j)
      if c == '>'.to_int() {
        ok = j > dest_start + 1
        j += 1
        break
      } else if c == '\\'.to_int() {
        if j + 1 >= n {
          break
        }
        let esc = code_at(source, j + 1)
        if esc is ('\n' | '\r' | 0x2028 | 0x2029) {
          break
        }
        j += 2
      } else if c == '\n'.to_int() || c == '<'.to_int() {
        break
      } else {
        j += 1
      }
    }
    if ok {
      if match_link_tail(source, j) is Some(end) {
        let href = source.exact_view(start=dest_start, end=j).to_owned()
        return Some((end, text_len, href))
      }
    }
  }
  // Branch 2: greedy `[^ \t\n\x00-\x1f]*`, backtracking to find the longest
  // destination whose tail matches `(?:sep title)? \s* \)`.
  // If an earlier attempt already proved no `dest_end` in
  // `[failed_bare_start, failed_bare_max]` works, any subrange starting inside
  // it shares the same `max_end` and must also fail.
  if dest_start >= cache.failed_bare_start &&
    dest_start <= cache.failed_bare_max {
    return None
  }
  let mut max_end = dest_start
  while max_end < n {
    let c = code_at(source, max_end)
    if c <= 0x1f || c == ' '.to_int() {
      break
    }
    max_end += 1
  }
  // Check `max_end` first (may be followed by whitespace separator + title).
  if match_link_tail(source, max_end) is Some(end) {
    let href = source.exact_view(start=dest_start, end=max_end).to_owned()
    return Some((end, text_len, href))
  }
  // For `dest_end < max_end`, `source[dest_end]` is neither ASCII space/tab/LF
  // nor control, so `sep` is empty and only `')'`, `'\"'`, `'\''`, `'('`, or
  // non-ASCII JS whitespace can start a valid tail. Furthermore, once a title
  // opener fails without a matching close char between it and the previous
  // failed opener of the same kind, earlier openers of the same kind hit the
  // exact same closing candidates and also fail.
  let mut fail_dquote = false
  let mut fail_squote = false
  let mut fail_lparen = false
  let mut dest_end = max_end - 1
  while dest_end >= dest_start {
    let c = code_at(source, dest_end)
    if c == ')'.to_int() {
      let href = source.exact_view(start=dest_start, end=dest_end).to_owned()
      return Some((dest_end + 1, text_len, href))
    } else if c == '"'.to_int() {
      if !fail_dquote {
        if scan_link_title_and_close(source, dest_end) is Some(end) {
          let href = source
            .exact_view(start=dest_start, end=dest_end)
            .to_owned()
          return Some((end, text_len, href))
        }
        fail_dquote = true
      }
    } else if c == '\''.to_int() {
      if !fail_squote {
        if scan_link_title_and_close(source, dest_end) is Some(end) {
          let href = source
            .exact_view(start=dest_start, end=dest_end)
            .to_owned()
          return Some((end, text_len, href))
        }
        fail_squote = true
      }
    } else if c == '('.to_int() {
      if !fail_lparen {
        if scan_link_title_and_close(source, dest_end) is Some(end) {
          let href = source
            .exact_view(start=dest_start, end=dest_end)
            .to_owned()
          return Some((end, text_len, href))
        }
        fail_lparen = true
      }
    } else if is_js_space_unit(c) {
      let mut k = dest_end + 1
      while k < n && is_js_space_unit(code_at(source, k)) {
        k += 1
      }
      if k < n && code_at(source, k) == ')'.to_int() {
        let href = source.exact_view(start=dest_start, end=dest_end).to_owned()
        return Some((k + 1, text_len, href))
      }
    }
    dest_end -= 1
  }
  cache.failed_bare_start = dest_start
  cache.failed_bare_max = max_end
  None
}

///|
/// Scan `/^!?\[<link_text>\]\[<ref_label>\]/` without allocating strings.
/// Returns `(end, g1_start, g1_end, g2_start, g2_end)`.
fn scan_inline_reflink(
  source : String,
  pos : Int32,
) -> (Int32, Int32, Int32, Int32, Int32)? {
  let n = source.length()
  let mut i = pos
  if i < n && code_at(source, i) == '!'.to_int() {
    i += 1
  }
  guard i < n && code_at(source, i) == '['.to_int() else { return None }
  let g1_start = i + 1
  guard scan_link_text(source, g1_start) is Some(g1_end) else { return None }
  guard g1_end + 1 < n && code_at(source, g1_end + 1) == '['.to_int() else {
    return None
  }
  let g2_start = g1_end + 2
  guard scan_ref_label(source, g2_start) is Some(g2_end) else { return None }
  Some((g2_end + 1, g1_start, g1_end, g2_start, g2_end))
}

///|
/// `/^!?\[<link_text>\]\[<ref_label>\]/`: returns `(end, group1, group2)`.
fn match_inline_reflink(
  source : String,
  pos : Int32,
) -> (Int32, String, String)? {
  guard scan_inline_reflink(source, pos)
    is Some((end, g1_start, g1_end, g2_start, g2_end)) else {
    return None
  }
  Some(
    (
      end,
      source.exact_view(start=g1_start, end=g1_end).to_owned(),
      source.exact_view(start=g2_start, end=g2_end).to_owned(),
    ),
  )
}

///|
/// Scan `/^!?\[<ref_label>\](?:\[\])?/` without allocating strings.
/// Returns `(end_with_opt_brackets, g1_start, g1_end)` where `g1_end + 1` is
/// the end without the optional `[]`.
fn scan_inline_nolink(source : String, pos : Int32) -> (Int32, Int32, Int32)? {
  let n = source.length()
  let mut i = pos
  if i < n && code_at(source, i) == '!'.to_int() {
    i += 1
  }
  guard i < n && code_at(source, i) == '['.to_int() else { return None }
  let g1_start = i + 1
  guard scan_ref_label(source, g1_start) is Some(g1_end) else { return None }
  let mut end = g1_end + 1
  if end + 1 < n &&
    code_at(source, end) == '['.to_int() &&
    code_at(source, end + 1) == ']'.to_int() {
    end += 2
  }
  Some((end, g1_start, g1_end))
}

///|
/// `/^!?\[<ref_label>\](?:\[\])?/`: returns `(end, group1)`.
fn match_inline_nolink(source : String, pos : Int32) -> (Int32, String)? {
  guard scan_inline_nolink(source, pos) is Some((end, g1_start, g1_end)) else {
    return None
  }
  Some((end, source.exact_view(start=g1_start, end=g1_end).to_owned()))
}

///|
/// Build right-to-left lookup table `ref_close[i]`: index of the matching `]`
/// for `(?:\\[\s\S]|[^\[\]\\])*\]` starting at `i`, or `-1` if none.
fn build_ref_close_table(source : String) -> FixedArray[Int32] {
  let n = source.length()
  let table = FixedArray::make(n + 1, -1)
  let mut i = n - 1
  while i >= 0 {
    let c = code_at(source, i)
    if c == ']'.to_int() {
      table[i] = i
    } else if c == '['.to_int() {
      table[i] = -1
    } else if c == '\\'.to_int() {
      table[i] = if i + 1 < n { table[i + 2] } else { -1 }
    } else {
      table[i] = table[i + 1]
    }
    i -= 1
  }
  table
}

///|
/// Build right-to-left lookup table `link_close[i]`: index of the matching `]`
/// for `scan_link_text(source, i)`, or `-1` if none.
fn build_link_close_table(
  source : String,
  ref_close : FixedArray[Int32],
) -> FixedArray[Int32] {
  let n = source.length()
  let table = FixedArray::make(n + 1, -1)
  let mut next_bt = -1
  let mut i = n - 1
  while i >= 0 {
    let c = code_at(source, i)
    if c == ']'.to_int() {
      table[i] = i
    } else if c == '\\'.to_int() {
      table[i] = if i + 1 < n { table[i + 2] } else { -1 }
    } else if c == '['.to_int() {
      let inner = if i + 1 < n { ref_close[i + 1] } else { -1 }
      table[i] = if inner >= 0 { table[inner + 1] } else { -1 }
    } else if c == '`'.to_int() {
      table[i] = if next_bt >= 0 { table[next_bt + 1] } else { -1 }
      next_bt = i
    } else {
      table[i] = table[i + 1]
    }
    i -= 1
  }
  table
}

///|
/// Build right-to-left lookup table `next_non_ws[i]`: index of the first
/// non-JS-whitespace code unit at or after `i`, or `n` if none.
fn build_next_non_ws_table(source : String) -> FixedArray[Int32] {
  let n = source.length()
  let table = FixedArray::make(n + 1, n)
  let mut i = n - 1
  while i >= 0 {
    table[i] = if is_js_space_unit(code_at(source, i)) {
      table[i + 1]
    } else {
      i
    }
    i -= 1
  }
  table
}

///|
/// Check `scan_ref_label` using precomputed `ref_close` and `next_non_ws`
/// tables in O(1) time.
fn lookup_ref_label(
  start : Int32,
  ref_close : FixedArray[Int32],
  next_non_ws : FixedArray[Int32],
) -> Int32 {
  let close = ref_close[start]
  if close < 0 || next_non_ws[start] >= close {
    -1
  } else {
    close
  }
}

///|
/// Unanchored search for `inline_reflink_search`:
/// `!?\[<link_text>\]\[<ref_label>\]|!?\[<ref_label>\](?:\[\])?(?!\()`
fn find_inline_reflink_search_with_tables(
  source : String,
  from : Int32,
  ref_close : FixedArray[Int32],
  link_close : FixedArray[Int32],
  next_non_ws : FixedArray[Int32],
) -> (Int32, Int32)? {
  let n = source.length()
  let mut i = from
  while i < n {
    let c = code_at(source, i)
    if c == '!'.to_int() || c == '['.to_int() {
      let bracket = if c == '!'.to_int() { i + 1 } else { i }
      if bracket < n && code_at(source, bracket) == '['.to_int() {
        let g1_start = bracket + 1
        // Alternative 1: `!?\[<link_text>\]\[<ref_label>\]`
        let g1_end = link_close[g1_start]
        if g1_end >= 0 &&
          g1_end + 1 < n &&
          code_at(source, g1_end + 1) == '['.to_int() {
          let g2_end = lookup_ref_label(g1_end + 2, ref_close, next_non_ws)
          if g2_end >= 0 {
            return Some((i, g2_end + 1))
          }
        }
        // Alternative 2: `!?\[<ref_label>\](?:\[\])?(?!\()`
        // If taking optional `[]` lands on `(`, backtrack to drop `[]`
        // (then the next char is `[`, which passes `(?!\()`).
        let label_end = lookup_ref_label(g1_start, ref_close, next_non_ws)
        if label_end >= 0 {
          let after_label = label_end + 1
          let with_empty = if after_label + 1 < n &&
            code_at(source, after_label) == '['.to_int() &&
            code_at(source, after_label + 1) == ']'.to_int() {
            after_label + 2
          } else {
            after_label
          }
          if with_empty >= n || code_at(source, with_empty) != '('.to_int() {
            return Some((i, with_empty))
          }
          if with_empty > after_label {
            return Some((i, after_label))
          }
        }
      }
    }
    i += 1
  }
  None
}

///|
/// Unanchored search for `inline_block_skip`:
/// `\[[^\[\]]*?\]\((?:\\[\s\S]|[^\\\(\)]|\((?:\\[\s\S]|[^\\\(\)])*\))*\)|`[^`]*?`|<(?! )[^<>]*?>`
fn find_inline_block_skip(source : String, from : Int32) -> (Int32, Int32)? {
  let n = source.length()
  let mut i = from
  while i < n {
    let c = code_at(source, i)
    if c == '['.to_int() {
      // `\[[^\[\]]*?\]\((?:\\[\s\S]|[^\\\(\)]|\((?:\\[\s\S]|[^\\\(\)])*\))*\)`
      let mut j = i + 1
      while j < n &&
            code_at(source, j) != '['.to_int() &&
            code_at(source, j) != ']'.to_int() {
        j += 1
      }
      if j + 1 < n &&
        code_at(source, j) == ']'.to_int() &&
        code_at(source, j + 1) == '('.to_int() {
        let mut k = j + 2
        let mut ok = false
        while k < n {
          let ch = code_at(source, k)
          if ch == ')'.to_int() {
            k += 1
            ok = true
            break
          } else if ch == '\\'.to_int() {
            if k + 1 >= n {
              break
            }
            k += 2
          } else if ch == '('.to_int() {
            // One level of nested `(...)`
            k += 1
            let mut inner_closed = false
            while k < n {
              let ich = code_at(source, k)
              if ich == ')'.to_int() {
                k += 1
                inner_closed = true
                break
              } else if ich == '\\'.to_int() {
                if k + 1 >= n {
                  break
                }
                k += 2
              } else if ich == '('.to_int() {
                break
              } else {
                k += 1
              }
            }
            if !inner_closed {
              break
            }
          } else {
            k += 1
          }
        }
        if ok {
          return Some((i, k))
        }
      }
    } else if c == '`'.to_int() {
      // `` `[^`]*?` ``
      let mut j = i + 1
      while j < n && code_at(source, j) != '`'.to_int() {
        j += 1
      }
      if j < n {
        return Some((i, j + 1))
      }
    } else if c == '<'.to_int() {
      // `<(?! )[^<>]*?>`
      if i + 1 < n && code_at(source, i + 1) != ' '.to_int() {
        let mut j = i + 1
        while j < n &&
              code_at(source, j) != '<'.to_int() &&
              code_at(source, j) != '>'.to_int() {
          j += 1
        }
        if j < n && code_at(source, j) == '>'.to_int() {
          return Some((i, j + 1))
        }
      }
    }
    i += 1
  }
  None
}

///|
/// `/^(`+)([^`]|[^`][\s\S]*?[^`])\1(?!`)/`.
fn match_inline_code(
  source : String,
  pos : Int32,
  _cache : InlineScanCache,
) -> Int32? {
  let n = source.length()
  guard pos < n && code_at(source, pos) == '`'.to_int() else { return None }
  let mut k = 0
  while pos + k < n && code_at(source, pos + k) == '`'.to_int() {
    k += 1
  }
  // Must have at least one non-backtick char after the opening run.
  guard pos + k < n else { return None }
  let mut i = pos + k + 1
  while i < n {
    if code_at(source, i) == '`'.to_int() {
      let mut run = 0
      while i + run < n && code_at(source, i + run) == '`'.to_int() {
        run += 1
      }
      if run == k {
        return Some(i + k)
      }
      i += run
    } else {
      i += 1
    }
  }
  None
}

///|
/// `/^( {2,}|\\)\n(?!\s*$)/`.
fn match_inline_br(
  source : String,
  pos : Int32,
  cache : InlineScanCache,
) -> Int32? {
  let n = source.length()
  guard pos < n else { return None }
  let end = if code_at(source, pos) == '\\'.to_int() {
    guard pos + 1 < n && code_at(source, pos + 1) == '\n'.to_int() else {
      return None
    }
    pos + 2
  } else if code_at(source, pos) == ' '.to_int() {
    let mut i = pos
    while i < n && code_at(source, i) == ' '.to_int() {
      i += 1
    }
    guard i - pos >= 2 && i < n && code_at(source, i) == '\n'.to_int() else {
      return None
    }
    i + 1
  } else {
    return None
  }
  // `(?!\s*$)`: must have at least one non-JS-whitespace char remaining.
  if cache.last_non_ws >= end {
    Some(end)
  } else {
    None
  }
}

///|
/// `/^(~~?)(?=[^\s~])((?:\\[\s\S]|[^\\])*?(?:\\[\s\S]|[^\s~\\]))\1(?=[^~]|$)/`.
fn match_inline_del(
  source : String,
  pos : Int32,
  cache : InlineScanCache,
) -> Int32? {
  let n = source.length()
  guard pos < n && code_at(source, pos) == '~'.to_int() else { return None }
  let mut k = 0
  while pos + k < n && code_at(source, pos + k) == '~'.to_int() {
    k += 1
  }
  guard k == 1 || k == 2 else { return None }
  let body_start = pos + k
  guard body_start < n && !is_js_space_unit(code_at(source, body_start)) else {
    return None
  }
  if k == 1 && body_start >= cache.no_del1_from {
    return None
  }
  if k == 2 && body_start >= cache.no_del2_from {
    return None
  }
  let mut i = body_start
  let mut prev_ok = false
  while i < n {
    if prev_ok && code_at(source, i) == '~'.to_int() {
      if k == 1 {
        if i + 1 == n || code_at(source, i + 1) != '~'.to_int() {
          return Some(i + 1)
        }
      } else if i + 1 < n &&
        code_at(source, i + 1) == '~'.to_int() &&
        (i + 2 == n || code_at(source, i + 2) != '~'.to_int()) {
        return Some(i + 2)
      }
    }
    let c = code_at(source, i)
    if c == '\\'.to_int() {
      if i + 1 >= n {
        break
      }
      prev_ok = true
      i += 2
    } else {
      prev_ok = !is_js_space_unit(c) && c != '~'.to_int()
      i += 1
    }
  }
  // Any later body start `b'` has `source[b' - 1] == '~'` (never the first
  // unit of a `\x` pair), so its escape boundaries and closing candidates are
  // a subset of this scan's and will also fail.
  if k == 1 {
    cache.no_del1_from = body_start
  } else {
    cache.no_del2_from = body_start
  }
  None
}

///|
/// Scan a single DNS label `[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?`
/// starting at `pos`. Returns the end offset (always directly after an
/// alphanumeric character); the caller rejects a label that ends in `-` or
/// exceeds 63 characters because the next character will not be `.` or `>`.
fn scan_autolink_domain_label(source : String, pos : Int32) -> Int32? {
  let n = source.length()
  guard pos < n && is_ascii_alnum(code_at(source, pos)) else { return None }
  let limit = (pos + 63).min(n)
  let mut end = pos + 1
  let mut last_alnum = pos + 1
  while end < limit {
    let c = code_at(source, end)
    if is_ascii_alnum(c) {
      end += 1
      last_alnum = end
    } else if c == '-'.to_int() {
      end += 1
    } else {
      break
    }
  }
  Some(last_alnum)
}

///|
/// `/^<([a-zA-Z][a-zA-Z0-9+.-]{1,31}:[^\s\x00-\x1f<>]*|[a-zA-Z0-9.!#$%&'*+/=?_`{|}~-]+(@)[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+(?![-_]))>/`
fn match_inline_autolink(
  source : String,
  pos : Int32,
  _cache : InlineScanCache,
) -> Int32? {
  let n = source.length()
  guard pos + 2 < n && code_at(source, pos) == '<'.to_int() else { return None }
  // Branch 1: URI autolink `<scheme:path>`.
  let start = pos + 1
  if is_ascii_alpha(code_at(source, start)) {
    let mut i = start + 1
    let scheme_max = (start + 32).min(n)
    while i < scheme_max {
      let c = code_at(source, i)
      if is_ascii_alnum(c) ||
        c == '+'.to_int() ||
        c == '.'.to_int() ||
        c == '-'.to_int() {
        i += 1
      } else {
        break
      }
    }
    if i >= start + 2 && i < n && code_at(source, i) == ':'.to_int() {
      i += 1
      while i < n {
        let c = code_at(source, i)
        if c <= 0x1f ||
          is_js_space_unit(c) ||
          c == '<'.to_int() ||
          c == '>'.to_int() {
          break
        }
        i += 1
      }
      if i < n && code_at(source, i) == '>'.to_int() {
        return Some(i + 1)
      }
    }
  }
  // Branch 2: email autolink `<local@domain.tld>`.
  let mut i = start
  while i < n && is_email_local_char(code_at(source, i)) {
    i += 1
  }
  guard i > start && i < n && code_at(source, i) == '@'.to_int() else {
    return None
  }
  i += 1
  guard scan_autolink_domain_label(source, i) is Some(after_first) else {
    return None
  }
  i = after_first
  let mut dots = 0
  while i < n && code_at(source, i) == '.'.to_int() {
    guard scan_autolink_domain_label(source, i + 1) is Some(after_label) else {
      return None
    }
    i = after_label
    dots += 1
  }
  if dots >= 1 && i < n && code_at(source, i) == '>'.to_int() {
    Some(i + 1)
  } else {
    None
  }
}

///|
/// Case-insensitive ASCII prefix check at UTF-16 offset `pos`.
fn has_ascii_prefix_ci(source : String, pos : Int32, lower : String) -> Bool {
  let len = lower.length()
  if pos + len > source.length() {
    return false
  }
  for k in 0..<len {
    let c = code_at(source, pos + k)
    let lc = if c >= 'A'.to_int() && c <= 'Z'.to_int() { c + 32 } else { c }
    if lc != code_at(lower, k) {
      return false
    }
  }
  true
}

///|
/// `/^((?:ftp|https?):\/\/|www\.)(?:[a-zA-Z0-9\-]+\.?)+[^\s<]*|^[A-Za-z0-9._+-]+(@)[a-zA-Z0-9-_]+(?:\.[a-zA-Z0-9-_]*[a-zA-Z0-9])+(?![-_])/i`
/// Returns `(end, is_email)`.
fn match_inline_url(
  source : String,
  pos : Int32,
  cache : InlineScanCache,
) -> (Int32, Bool)? {
  let n = source.length()
  guard pos < n else { return None }
  // Branch 1: URL (`http://`, `https://`, `ftp://`, `www.`).
  let prefix_len = if has_ascii_prefix_ci(source, pos, "https://") {
    8
  } else if has_ascii_prefix_ci(source, pos, "http://") {
    7
  } else if has_ascii_prefix_ci(source, pos, "ftp://") {
    6
  } else if has_ascii_prefix_ci(source, pos, "www.") {
    4
  } else {
    0
  }
  if prefix_len > 0 {
    let host_start = pos + prefix_len
    if host_start < n {
      let first = code_at(source, host_start)
      if is_ascii_alnum(first) || first == '-'.to_int() {
        let mut i = host_start + 1
        while i < n {
          let c = code_at(source, i)
          if is_js_space_unit(c) || c == '<'.to_int() {
            break
          }
          i += 1
        }
        return Some((i, false))
      }
    }
  }
  // Branch 2: bare email `[A-Za-z0-9._+-]+@[a-zA-Z0-9-_]+(?:\.[a-zA-Z0-9-_]*[a-zA-Z0-9])+(?![-_])`.
  // Fast exit using the shared email-prefix cache: `[A-Za-z0-9._+-]` is a
  // subset of `is_email_local_char`, so if `has_email_prefix` is false, there
  // is no `@` after this run.
  if !has_email_prefix(source, pos, cache) {
    return None
  }
  let mut i = pos
  while i < n {
    let c = code_at(source, i)
    if is_ascii_alnum(c) ||
      c == '.'.to_int() ||
      c == '_'.to_int() ||
      c == '+'.to_int() ||
      c == '-'.to_int() {
      i += 1
    } else {
      break
    }
  }
  guard i > pos && i < n && code_at(source, i) == '@'.to_int() else {
    return None
  }
  i += 1
  let dom_start = i
  while i < n {
    let c = code_at(source, i)
    if is_ascii_alnum(c) || c == '-'.to_int() || c == '_'.to_int() {
      i += 1
    } else {
      break
    }
  }
  guard i > dom_start else { return None }
  // Scan `(?:\.[a-zA-Z0-9-_]*[a-zA-Z0-9])+` tracking the longest valid end
  // that also satisfies `(?![-_])`.
  let mut best_end = -1
  while i < n && code_at(source, i) == '.'.to_int() {
    let seg_start = i + 1
    let mut j = seg_start
    while j < n {
      let c = code_at(source, j)
      if is_ascii_alnum(c) || c == '-'.to_int() || c == '_'.to_int() {
        j += 1
      } else {
        break
      }
    }
    let mut k = j
    while k > seg_start {
      if is_ascii_alnum(code_at(source, k - 1)) &&
        (
          k == n ||
          (
            code_at(source, k) != '-'.to_int() &&
            code_at(source, k) != '_'.to_int()
          )
        ) {
        best_end = k
        break
      }
      k -= 1
    }
    if j > seg_start && is_ascii_alnum(code_at(source, j - 1)) {
      i = j
    } else {
      break
    }
  }
  if best_end > -1 {
    Some((best_end, true))
  } else {
    None
  }
}

///|
/// `inline_backpedal`:
/// `/(?:[^?!.,:;*_'"~()&]+|\([^)]*\)|&(?![a-zA-Z0-9]+;$)|[?!.,:;*_'"~)]+(?!$))+/`
fn is_backpedal_punct(c : Int32) -> Bool {
  c is ('?' | '!' | '.' | ',' | ':' | ';' | '*' | '_' | '\'' | '"' | '~' | ')')
}

///|
/// Whether `raw[pos:end]` matches `^[a-zA-Z0-9]+;$`.
fn is_trailing_entity_range(raw : String, pos : Int32, end : Int32) -> Bool {
  guard pos + 1 < end && code_at(raw, end - 1) == ';'.to_int() else {
    return false
  }
  for i in pos..<(end - 1) {
    if !is_ascii_alnum(code_at(raw, i)) {
      return false
    }
  }
  true
}

///|
/// Fixed point of repeatedly applying `inline_backpedal.exec` to `raw`.
/// Tokenizes once left-to-right into atomic items (normal text, balanced
/// `(...)`, `&`, and punctuation runs) and trims trailing punctuation runs and
/// `&[a-zA-Z0-9]+;` entities from the right in O(N) total time. For real URLs
/// from `url_raw` (`raw[0]` is alphanumeric), the first item is never stripped
/// so the outer loop completes in a single pass.
fn backpedal_url(raw : String) -> String {
  // Item kind: 0 = normal, 1 = balanced `(...)`, 2 = `&`, 3 = punct run.
  let mut lo = 0
  let mut hi = raw.length()
  while lo < hi {
    // Find the first starting position with a non-empty left-to-right token run
    // (stopping at the first unclosed `(`).
    let mut start = lo
    let kinds : Array[Int32] = []
    let starts : Array[Int32] = []
    let ends : Array[Int32] = []
    while start < hi {
      let mut i = start
      while i < hi {
        let c = code_at(raw, i)
        if c == '('.to_int() {
          let mut j = i + 1
          while j < hi && code_at(raw, j) != ')'.to_int() {
            j += 1
          }
          if j < hi {
            kinds.push(1)
            starts.push(i)
            ends.push(j + 1)
            i = j + 1
          } else {
            break
          }
        } else if c == '&'.to_int() {
          kinds.push(2)
          starts.push(i)
          ends.push(i + 1)
          i += 1
        } else if is_backpedal_punct(c) {
          let mut j = i + 1
          while j < hi && is_backpedal_punct(code_at(raw, j)) {
            j += 1
          }
          kinds.push(3)
          starts.push(i)
          ends.push(j)
          i = j
        } else {
          let mut j = i + 1
          while j < hi {
            let ch = code_at(raw, j)
            if ch == '('.to_int() ||
              ch == '&'.to_int() ||
              is_backpedal_punct(ch) {
              break
            }
            j += 1
          }
          kinds.push(0)
          starts.push(i)
          ends.push(j)
          i = j
        }
      }
      if !kinds.is_empty() {
        hi = ends[ends.length() - 1]
        break
      }
      start += 1
    }
    if kinds.is_empty() {
      return ""
    }
    // Trim trailing punctuation runs and `&[a-zA-Z0-9]+;` entities from the
    // right in O(N) total time.
    let mut prev_hi = hi
    while !kinds.is_empty() {
      let last = kinds.length() - 1
      let k = kinds[last]
      if k == 3 {
        let s = starts[last]
        let e = ends[last]
        // If this trailing punctuation run starts with `;`, has length >= 2,
        // and closes a preceding `&` + `[a-zA-Z0-9]+`, keep only `;` so the
        // next iteration strips the whole `&alnum+;` entity.
        if code_at(raw, s) == ';'.to_int() &&
          e - s >= 2 &&
          last >= 2 &&
          kinds[last - 1] == 0 &&
          kinds[last - 2] == 2 &&
          is_trailing_entity_range(raw, starts[last - 1], s + 1) {
          prev_hi = hi
          ends[last] = s + 1
          hi = s + 1
          continue
        }
        // If this is a single `;` closing `&` + `[a-zA-Z0-9]+`, strip the
        // entire entity `&alnum+;`.
        if code_at(raw, s) == ';'.to_int() &&
          e == s + 1 &&
          last >= 2 &&
          kinds[last - 1] == 0 &&
          kinds[last - 2] == 2 &&
          is_trailing_entity_range(raw, starts[last - 1], e) {
          prev_hi = hi
          hi = starts[last - 2]
          ignore(kinds.pop())
          ignore(starts.pop())
          ignore(ends.pop())
          ignore(kinds.pop())
          ignore(starts.pop())
          ignore(ends.pop())
          ignore(kinds.pop())
          ignore(starts.pop())
          ignore(ends.pop())
          continue
        }
        // Otherwise drop the entire trailing punctuation run.
        prev_hi = hi
        hi = s
        ignore(kinds.pop())
        ignore(starts.pop())
        ignore(ends.pop())
        continue
      }
      break
    }
    if !kinds.is_empty() {
      return raw.exact_view(start~, end=hi).to_owned()
    }
    // Every item starting at `start` was stripped (e.g. `&a;`): advance past
    // `start` within the last non-empty `prev_hi` bound (matching the regex
    // loop's shrunk string). Real `url_raw` callers always start with
    // `http`/`ftp`/`www`, so the first plain-text token is never stripped and
    // this restart path is unreachable in production.
    lo = start + 1
    hi = prev_hi
  }
  ""
}

///|
/// Whether `source[pos:]` starts with ` {2,}\n`, memoized over maximal `' '`
/// runs in `cache`.
fn has_two_spaces_nl(
  source : String,
  pos : Int32,
  cache : InlineScanCache,
) -> Bool {
  let n = source.length()
  guard pos + 2 < n &&
    code_at(source, pos) == ' '.to_int() &&
    code_at(source, pos + 1) == ' '.to_int() else {
    return false
  }
  if pos >= cache.space_run_start && pos < cache.space_run_end {
    return cache.space_run_nl && cache.space_run_end - pos >= 2
  }
  let mut i = pos + 2
  while i < n && code_at(source, i) == ' '.to_int() {
    i += 1
  }
  let nl = i < n && code_at(source, i) == '\n'.to_int()
  cache.space_run_start = pos
  cache.space_run_end = i
  cache.space_run_nl = nl
  nl
}

///|
/// Whether `source[pos:]` starts with `[a-zA-Z0-9.!#$%&'*+/=?_`{|}~-]+@`,
/// memoized over maximal runs of email-local characters in `cache`.
fn has_email_prefix(
  source : String,
  pos : Int32,
  cache : InlineScanCache,
) -> Bool {
  let n = source.length()
  guard pos < n && is_email_local_char(code_at(source, pos)) else {
    return false
  }
  if pos >= cache.email_run_start && pos < cache.email_run_end {
    return cache.email_run_hit
  }
  let mut i = pos + 1
  while i < n && is_email_local_char(code_at(source, i)) {
    i += 1
  }
  let hit = i < n && code_at(source, i) == '@'.to_int()
  cache.email_run_start = pos
  cache.email_run_end = i
  cache.email_run_hit = hit
  hit
}

///|
/// Whether `source[pos:]` starts with case-sensitive `http://`, `https://`,
/// `ftp://`, or `www.`.
fn has_inline_url_start(source : String, pos : Int32) -> Bool {
  let rest = source.exact_view(start=pos, end=source.length())
  rest.has_prefix("http://") ||
  rest.has_prefix("https://") ||
  rest.has_prefix("ftp://") ||
  rest.has_prefix("www.")
}

///|
/// `/^([`~]+|[^`~])(?:(?= {2,}\n)|(?=[a-zA-Z0-9.!#$%&'*+\/=?_`{\|}~-]+@)|[\s\S]*?(?:(?=[\\<!\[`*~_]|\b_|https?:\/\/|ftp:\/\/|www\.|$)|[^ ](?= {2,}\n)|[^a-zA-Z0-9.!#$%&'*+\/=?_`{\|}~-](?=[a-zA-Z0-9.!#$%&'*+\/=?_`{\|}~-]+@)))/`
fn match_inline_text(
  source : String,
  pos : Int32,
  cache : InlineScanCache,
) -> Int32? {
  let n = source.length()
  guard pos < n else { return None }
  let mut i = pos
  let first = code_at(source, i)
  if first == '`'.to_int() || first == '~'.to_int() {
    i += 1
    while i < n &&
          (
            code_at(source, i) == '`'.to_int() ||
            code_at(source, i) == '~'.to_int()
          ) {
      i += 1
    }
  } else {
    i += 1
  }
  // Immediate stop lookaheads right after group 1.
  if i == n ||
    has_two_spaces_nl(source, i, cache) ||
    has_email_prefix(source, i, cache) {
    return Some(i)
  }
  while i < n {
    let c = code_at(source, i)
    if c is ('\\' | '<' | '!' | '[' | '`' | '*' | '~' | '_') {
      return Some(i)
    }
    if (c == 'h'.to_int() || c == 'f'.to_int() || c == 'w'.to_int()) &&
      has_inline_url_start(source, i) {
      return Some(i)
    }
    if c != ' '.to_int() && has_two_spaces_nl(source, i + 1, cache) {
      return Some(i + 1)
    }
    if !is_email_local_char(c) && has_email_prefix(source, i + 1, cache) {
      return Some(i + 1)
    }
    i += 1
  }
  Some(n)
}
