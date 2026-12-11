// Hand-written matchers for marked's 6 multi-line block rules:
// `block_html`, `block_def`, `block_table`, `block_lheading`,
// `block_blockquote`, and `block_paragraph`, sharing common block-interruption
// helpers. All offsets are UTF-16 code-unit indices.

///|
fn to_ascii_lower(c : Int32) -> Int32 {
  if c >= 'A'.to_int() && c <= 'Z'.to_int() {
    c + 32
  } else {
    c
  }
}

///|
/// The 63 CommonMark type-6 HTML block tag names (lowercase).
fn is_html_block_tag(name : String) -> Bool {
  match name {
    "address"
    | "article"
    | "aside"
    | "base"
    | "basefont"
    | "blockquote"
    | "body"
    | "caption"
    | "center"
    | "col"
    | "colgroup"
    | "dd"
    | "details"
    | "dialog"
    | "dir"
    | "div"
    | "dl"
    | "dt"
    | "fieldset"
    | "figcaption"
    | "figure"
    | "footer"
    | "form"
    | "frame"
    | "frameset"
    | "h1"
    | "h2"
    | "h3"
    | "h4"
    | "h5"
    | "h6"
    | "head"
    | "header"
    | "hr"
    | "html"
    | "iframe"
    | "legend"
    | "li"
    | "link"
    | "main"
    | "menu"
    | "menuitem"
    | "meta"
    | "nav"
    | "noframes"
    | "ol"
    | "optgroup"
    | "option"
    | "p"
    | "param"
    | "search"
    | "section"
    | "summary"
    | "table"
    | "tbody"
    | "td"
    | "tfoot"
    | "th"
    | "thead"
    | "title"
    | "tr"
    | "track"
    | "ul" => true
    _ => false
  }
}

///|
/// Match `<\/?(address|...|ul)(?: +|\n|\/?>)` at `pos` (where `source[pos]` is
/// `'<'`), returning the offset right after the delimiter `(?: +|\n|\/?>)` if
/// it matches. When `ci` is true, tag letters are matched case-insensitively.
fn match_html_type6_open(source : String, pos : Int32, ci~ : Bool) -> Int32? {
  let n = source.length()
  guard pos + 2 < n && code_at(source, pos) == '<'.to_int() else { return None }
  let mut i = pos + 1
  if code_at(source, i) == '/'.to_int() {
    i += 1
  }
  let name_start = i
  // Longest type-6 tag name is 10 chars (`blockquote`, `figcaption`).
  let limit = (name_start + 11).min(n)
  while i < limit {
    let c = code_at(source, i)
    let ok = if ci {
      is_ascii_alnum(c)
    } else {
      (c >= 'a'.to_int() && c <= 'z'.to_int()) || is_ascii_digit(c)
    }
    if ok {
      i += 1
    } else {
      break
    }
  }
  let len = i - name_start
  guard len >= 1 && len <= 10 else { return None }
  let tag = if ci {
    let buf = StringBuilder(capacity=len)
    for k in name_start..<i {
      buf.write_char(to_ascii_lower(code_at(source, k)).unsafe_to_char())
    }
    buf.to_string()
  } else {
    source.exact_view(start=name_start, end=i).to_owned()
  }
  guard is_html_block_tag(tag) else { return None }
  guard i < n else { return None }
  let d = code_at(source, i)
  if d == ' '.to_int() {
    let mut j = i + 1
    while j < n && code_at(source, j) == ' '.to_int() {
      j += 1
    }
    Some(j)
  } else if d == '\n'.to_int() || d == '>'.to_int() {
    Some(i + 1)
  } else if d == '/'.to_int() &&
    i + 1 < n &&
    code_at(source, i + 1) == '>'.to_int() {
    Some(i + 2)
  } else {
    None
  }
}

///|
/// Match `[\s\S]*?(?:(?:\n[ \t]*)+\n|$)` starting at `from`.
fn scan_to_blank_line_or_eof(source : String, from : Int32) -> Int32 {
  let n = source.length()
  let mut i = from
  while i < n {
    if code_at(source, i) == '\n'.to_int() {
      let mut j = i
      let mut best_nl = -1
      while j < n && code_at(source, j) == '\n'.to_int() {
        let mut k = j + 1
        while k < n && code_at(source, k) is (' ' | '\t') {
          k += 1
        }
        if k < n && code_at(source, k) == '\n'.to_int() {
          best_nl = k + 1
          j = k
        } else {
          break
        }
      }
      if best_nl > 0 {
        return best_nl
      }
    }
    i += 1
  }
  n
}

///|
/// Whether `source[pos:]` starts case-insensitively with `script`, `pre`,
/// `style`, or `textarea` (prefix check, matching `(?!script|pre|style|textarea)`).
fn has_raw_html_tag_prefix_ci(source : String, pos : Int32) -> Bool {
  has_ascii_prefix_ci(source, pos, "script") ||
  has_ascii_prefix_ci(source, pos, "pre") ||
  has_ascii_prefix_ci(source, pos, "style") ||
  has_ascii_prefix_ci(source, pos, "textarea")
}

///|
/// Whether `source[pos:]` matches `(?=[ \t]*(?:\n|$))`.
fn followed_by_blank_eol_or_eof(source : String, pos : Int32) -> Bool {
  let n = source.length()
  let mut i = pos
  while i < n && code_at(source, i) is (' ' | '\t') {
    i += 1
  }
  i == n || code_at(source, i) == '\n'.to_int()
}

///|
/// Case-insensitive `block_html`:
/// `/^ {0,3}(?:<(script|pre|style|textarea)[\s>][\s\S]*?(?:<\/\1>[^\n]*\n+|$)|<!--(?:-?>|[\s\S]*?(?:-->|$))[^\n]*(\n+|$)|<\?[\s\S]*?(?:\?>\n*|$)|<![A-Z][\s\S]*?(?:>\n*|$)|<!\[CDATA\[[\s\S]*?(?:\]\]>\n*|$)|<\/?(address|...|ul)(?: +|\n|\/?>)[\s\S]*?(?:(?:\n[ \t]*)+\n|$)|<(?!script|pre|style|textarea)([a-z][\w-]*)(?: +[a-zA-Z:_][\w.:-]*(?: *= *"[^"\n]*"| *= *'[^'\n]*'| *= *[^\s"'=<>`]+)?)*? *\/?>(?=[ \t]*(?:\n|$))[\s\S]*?(?:(?:\n[ \t]*)+\n|$)|<\/(?!script|pre|style|textarea)[a-z][\w-]*\s*>(?=[ \t]*(?:\n|$))[\s\S]*?(?:(?:\n[ \t]*)+\n|$))/i`
fn match_block_html(source : String, pos : Int32) -> Int32? {
  let n = source.length()
  let lt = skip_up_to_spaces(source, pos, 3)
  guard lt + 1 < n && code_at(source, lt) == '<'.to_int() else { return None }
  let next = code_at(source, lt + 1)

  // Branch 1: `<(script|pre|style|textarea)[\s>][\s\S]*?(?:<\/\1>[^\n]*\n+|$)`
  let raw_tag : String? = if has_ascii_prefix_ci(source, lt + 1, "script") {
    Some("script")
  } else if has_ascii_prefix_ci(source, lt + 1, "pre") {
    Some("pre")
  } else if has_ascii_prefix_ci(source, lt + 1, "style") {
    Some("style")
  } else if has_ascii_prefix_ci(source, lt + 1, "textarea") {
    Some("textarea")
  } else {
    None
  }
  if raw_tag is Some(tag) {
    let after_name = lt + 1 + tag.length()
    if after_name < n &&
      (
        code_at(source, after_name) == '>'.to_int() ||
        is_js_space_unit(code_at(source, after_name))
      ) {
      let close_pat = "</" + tag + ">"
      let close_len = close_pat.length()
      let mut i = after_name + 1
      while i + close_len <= n {
        if code_at(source, i) == '<'.to_int() &&
          has_ascii_prefix_ci(source, i, close_pat) {
          let mut j = i + close_len
          while j < n && code_at(source, j) != '\n'.to_int() {
            j += 1
          }
          if j < n && code_at(source, j) == '\n'.to_int() {
            while j < n && code_at(source, j) == '\n'.to_int() {
              j += 1
            }
            return Some(j)
          }
          // Closing tag on the last line without `\n`: regex falls through to `$`.
          return Some(n)
        }
        i += 1
      }
      return Some(n)
    }
  }

  // Branches 2, 4, 5: `<!...`
  if next == '!'.to_int() {
    // Branch 2: `<!--(?:-?>|[\s\S]*?(?:-->|$))[^\n]*(\n+|$)`
    if lt + 3 < n &&
      code_at(source, lt + 2) == '-'.to_int() &&
      code_at(source, lt + 3) == '-'.to_int() {
      let body = lt + 4
      let mut i = if body < n && code_at(source, body) == '>'.to_int() {
        body + 1
      } else if body + 1 < n &&
        code_at(source, body) == '-'.to_int() &&
        code_at(source, body + 1) == '>'.to_int() {
        body + 2
      } else {
        match source.exact_view(start=body, end=n).find("-->") {
          Some(rel) => body + rel + 3
          None => n
        }
      }
      while i < n && code_at(source, i) != '\n'.to_int() {
        i += 1
      }
      while i < n && code_at(source, i) == '\n'.to_int() {
        i += 1
      }
      return Some(i)
    }
    // Branch 4: `<![A-Z][\s\S]*?(?:>\n*|$)` (case-insensitive because `/i`)
    if lt + 2 < n && is_ascii_alpha(code_at(source, lt + 2)) {
      let mut i = match source.exact_view(start=lt + 3, end=n).find(">") {
        Some(rel) => lt + 3 + rel + 1
        None => return Some(n)
      }
      while i < n && code_at(source, i) == '\n'.to_int() {
        i += 1
      }
      return Some(i)
    }
    // Branch 5: `<!\[CDATA\[[\s\S]*?(?:\]\]>\n*|$)` (case-insensitive because `/i`)
    if has_ascii_prefix_ci(source, lt, "<![cdata[") {
      let mut i = match source.exact_view(start=lt + 9, end=n).find("]]>") {
        Some(rel) => lt + 9 + rel + 3
        None => return Some(n)
      }
      while i < n && code_at(source, i) == '\n'.to_int() {
        i += 1
      }
      return Some(i)
    }
    return None
  }

  // Branch 3: `<\?[\s\S]*?(?:\?>\n*|$)`
  if next == '?'.to_int() {
    let mut i = match source.exact_view(start=lt + 2, end=n).find("?>") {
      Some(rel) => lt + 2 + rel + 2
      None => return Some(n)
    }
    while i < n && code_at(source, i) == '\n'.to_int() {
      i += 1
    }
    return Some(i)
  }

  // Branch 6: `<\/?(address|...|ul)(?: +|\n|\/?>)[\s\S]*?(?:(?:\n[ \t]*)+\n|$)`
  if match_html_type6_open(source, lt, ci=true) is Some(after_open) {
    return Some(scan_to_blank_line_or_eof(source, after_open))
  }

  // Branch 7: `<(?!script|pre|style|textarea)([a-z][\w-]*)...`
  if is_ascii_alpha(next) && !has_raw_html_tag_prefix_ci(source, lt + 1) {
    let mut i = lt + 2
    while i < n &&
          (
            is_ascii_word(code_at(source, i)) ||
            code_at(source, i) == '-'.to_int()
          ) {
      i += 1
    }
    while true {
      let sp_start = i
      while i < n && code_at(source, i) == ' '.to_int() {
        i += 1
      }
      if i < n && code_at(source, i) == '>'.to_int() {
        let tag_end = i + 1
        if followed_by_blank_eol_or_eof(source, tag_end) {
          return Some(scan_to_blank_line_or_eof(source, tag_end))
        }
        return None
      }
      if i + 1 < n &&
        code_at(source, i) == '/'.to_int() &&
        code_at(source, i + 1) == '>'.to_int() {
        let tag_end = i + 2
        if followed_by_blank_eol_or_eof(source, tag_end) {
          return Some(scan_to_blank_line_or_eof(source, tag_end))
        }
        return None
      }
      // Next attribute requires ` +` followed by `[a-zA-Z:_]`.
      guard i > sp_start && i < n else { return None }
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
      let after_attr = i
      while i < n && code_at(source, i) == ' '.to_int() {
        i += 1
      }
      if i < n && code_at(source, i) == '='.to_int() {
        i += 1
        while i < n && code_at(source, i) == ' '.to_int() {
          i += 1
        }
        guard i < n else { return None }
        let q = code_at(source, i)
        if q == '"'.to_int() || q == '\''.to_int() {
          i += 1
          while i < n &&
                code_at(source, i) != q &&
                code_at(source, i) != '\n'.to_int() {
            i += 1
          }
          guard i < n && code_at(source, i) == q else { return None }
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
        i = after_attr
      }
    }
  }

  // Branch 8: `<\/(?!script|pre|style|textarea)[a-z][\w-]*\s*>(?=[ \t]*(?:\n|$))...`
  if next == '/'.to_int() &&
    lt + 2 < n &&
    is_ascii_alpha(code_at(source, lt + 2)) &&
    !has_raw_html_tag_prefix_ci(source, lt + 2) {
    let mut i = lt + 3
    while i < n &&
          (
            is_ascii_word(code_at(source, i)) ||
            code_at(source, i) == '-'.to_int()
          ) {
      i += 1
    }
    while i < n && is_js_space_unit(code_at(source, i)) {
      i += 1
    }
    if i < n && code_at(source, i) == '>'.to_int() {
      let tag_end = i + 1
      if followed_by_blank_eol_or_eof(source, tag_end) {
        return Some(scan_to_blank_line_or_eof(source, tag_end))
      }
    }
  }
  None
}

///|
/// Match ` *(?:\n+|$)` at `pos`, returning the end offset if it matches.
fn match_spaces_eol_or_eof(source : String, pos : Int32) -> Int32? {
  let n = source.length()
  let mut i = pos
  while i < n && code_at(source, i) == ' '.to_int() {
    i += 1
  }
  if i == n {
    Some(n)
  } else if code_at(source, i) == '\n'.to_int() {
    while i < n && code_at(source, i) == '\n'.to_int() {
      i += 1
    }
    Some(i)
  } else {
    None
  }
}

///|
/// Match optional `block_def` title + ` *(?:\n+|$)` starting at `dest_end`.
fn match_def_tail(source : String, dest_end : Int32) -> Int32? {
  let n = source.length()
  // Try with optional title first (greedy `?`).
  // Separator: ` +(?:\n[ \t]*)?` or ` *\n[ \t]*`.
  let mut sp = dest_end
  while sp < n && code_at(source, sp) == ' '.to_int() {
    sp += 1
  }
  let sep_positions : Array[Int32] = []
  if sp < n && code_at(source, sp) == '\n'.to_int() {
    let mut after_nl = sp + 1
    while after_nl < n && code_at(source, after_nl) is (' ' | '\t') {
      after_nl += 1
    }
    sep_positions.push(after_nl)
    if sp > dest_end {
      sep_positions.push(sp)
    }
  } else if sp > dest_end {
    sep_positions.push(sp)
  }
  for t_start in sep_positions {
    if t_start >= n {
      continue
    }
    let q = code_at(source, t_start)
    if q == '"'.to_int() {
      // `"(?:\\"?|[^"\\])*"` with escaped-quote backtracking (last-to-first).
      let candidates : Array[Int32] = []
      let mut i = t_start + 1
      while i < n {
        let c = code_at(source, i)
        if c == '"'.to_int() {
          candidates.push(i + 1)
          break
        } else if c == '\\'.to_int() {
          i += 1
          if i < n && code_at(source, i) == '"'.to_int() {
            candidates.push(i + 1)
            i += 1
          }
        } else {
          i += 1
        }
      }
      let mut idx = candidates.length() - 1
      while idx >= 0 {
        if match_spaces_eol_or_eof(source, candidates[idx]) is Some(end) {
          return Some(end)
        }
        idx -= 1
      }
    } else if q == '\''.to_int() {
      // `'[^'\n]*(?:\n[^'\n]+)*\n?'`
      let mut i = t_start + 1
      while i < n &&
            code_at(source, i) != '\''.to_int() &&
            code_at(source, i) != '\n'.to_int() {
        i += 1
      }
      while i < n && code_at(source, i) == '\n'.to_int() {
        if i + 1 < n && code_at(source, i + 1) == '\''.to_int() {
          i += 1
          break
        }
        if i + 1 < n && code_at(source, i + 1) != '\n'.to_int() {
          i += 2
          while i < n &&
                code_at(source, i) != '\''.to_int() &&
                code_at(source, i) != '\n'.to_int() {
            i += 1
          }
        } else {
          break
        }
      }
      if i < n && code_at(source, i) == '\''.to_int() {
        if match_spaces_eol_or_eof(source, i + 1) is Some(end) {
          return Some(end)
        }
      }
    } else if q == '('.to_int() {
      // `\([^()]*\)`
      let mut i = t_start + 1
      while i < n &&
            code_at(source, i) != '('.to_int() &&
            code_at(source, i) != ')'.to_int() {
        i += 1
      }
      if i < n && code_at(source, i) == ')'.to_int() {
        if match_spaces_eol_or_eof(source, i + 1) is Some(end) {
          return Some(end)
        }
      }
    }
  }
  // Fallback: without title.
  match_spaces_eol_or_eof(source, dest_end)
}

///|
/// `/^ {0,3}\[((?!\s*\])(?:\\[\s\S]|[^\[\]\\])+)\]: *(?:\n[ \t]*)?([^<\s][^\s]*|<.*?>)(?:(?: +(?:\n[ \t]*)?| *\n[ \t]*)((?:"(?:\\"?|[^"\\])*"|'[^'\n]*(?:\n[^'\n]+)*\n?'|\([^()]*\))))? *(?:\n+|$)/`.
/// Returns `(end, label)` matching `(found.end, found.group(1))`.
fn match_block_def(source : String, pos : Int32) -> (Int32, String)? {
  let n = source.length()
  let lb = skip_up_to_spaces(source, pos, 3)
  guard lb < n && code_at(source, lb) == '['.to_int() else { return None }
  let label_start = lb + 1
  guard scan_ref_label(source, label_start) is Some(label_end) else {
    return None
  }
  guard label_end + 1 < n && code_at(source, label_end + 1) == ':'.to_int() else {
    return None
  }
  let mut dest_start = label_end + 2
  while dest_start < n && code_at(source, dest_start) == ' '.to_int() {
    dest_start += 1
  }
  if dest_start < n && code_at(source, dest_start) == '\n'.to_int() {
    dest_start += 1
    while dest_start < n && code_at(source, dest_start) is (' ' | '\t') {
      dest_start += 1
    }
  }
  guard dest_start < n else { return None }
  let first = code_at(source, dest_start)
  if first == '<'.to_int() {
    // `<.*?>`: try each `>` on the current JS-dot line lazily (earliest first).
    let mut j = dest_start + 1
    while j < n && is_js_dot(code_at(source, j)) {
      if code_at(source, j) == '>'.to_int() {
        if match_def_tail(source, j + 1) is Some(end) {
          let label = source
            .exact_view(start=label_start, end=label_end)
            .to_owned()
          return Some((end, label))
        }
      }
      j += 1
    }
    None
  } else if !is_js_space_unit(first) {
    // `[^<\s][^\s]*`
    let mut dest_end = dest_start + 1
    while dest_end < n && !is_js_space_unit(code_at(source, dest_end)) {
      dest_end += 1
    }
    if match_def_tail(source, dest_end) is Some(end) {
      let label = source.exact_view(start=label_start, end=label_end).to_owned()
      Some((end, label))
    } else {
      None
    }
  } else {
    None
  }
}

///|
/// Whether `source[pos:]` starts with any of the 7 block-interruption patterns
/// shared by `block_blockquote`, `block_table`, and `block_paragraph`:
/// - ` {0,3}((?:-[\t ]*){3,}|(?:_[ \t]*){3,}|(?:\*[ \t]*){3,})(?:\n+|$)`
/// - ` {0,3}#{1,6}(?:\s|$)`
/// - ` {0,3}>`
/// - ` {0,3}(?:`{3,}(?=[^`\n]*\n)|~{3,})[^\n]*\n`
/// - ` {0,3}(?:[*+-]|1[.)]) `
/// - `<\/?(?:address|...|ul)(?: +|\n|\/?>)` (case-sensitive, no leading spaces)
/// - `<(?:script|pre|style|textarea|!--)` (case-sensitive, no leading spaces)
fn starts_common_interrupt(source : String, pos : Int32) -> Bool {
  let n = source.length()
  guard pos < n else { return false }
  let c0 = code_at(source, pos)
  if c0 == '<'.to_int() {
    if match_html_type6_open(source, pos, ci=false) is Some(_) {
      return true
    }
    let rest = source.exact_view(start=pos, end=n)
    if rest.has_prefix("<script") ||
      rest.has_prefix("<pre") ||
      rest.has_prefix("<style") ||
      rest.has_prefix("<textarea") ||
      rest.has_prefix("<!--") {
      return true
    }
  }
  let s = skip_up_to_spaces(source, pos, 3)
  guard s < n else { return false }
  let c = code_at(source, s)
  if c == '>'.to_int() {
    return true
  }
  if c == '#'.to_int() {
    let mut i = s
    while i < n && code_at(source, i) == '#'.to_int() {
      i += 1
    }
    let count = i - s
    if count >= 1 &&
      count <= 6 &&
      (i == n || is_js_space_unit(code_at(source, i))) {
      return true
    }
    return false
  }
  if c == '`'.to_int() || c == '~'.to_int() {
    let mut i = s
    while i < n && code_at(source, i) == c {
      i += 1
    }
    if i - s >= 3 {
      while i < n && code_at(source, i) != '\n'.to_int() {
        if c == '`'.to_int() && code_at(source, i) == '`'.to_int() {
          return false
        }
        i += 1
      }
      if i < n && code_at(source, i) == '\n'.to_int() {
        return true
      }
    }
    return false
  }
  if c is ('*' | '+' | '-') {
    if s + 1 < n && code_at(source, s + 1) == ' '.to_int() {
      return true
    }
  }
  if c == '1'.to_int() &&
    s + 2 < n &&
    (
      code_at(source, s + 1) == '.'.to_int() ||
      code_at(source, s + 1) == ')'.to_int()
    ) &&
    code_at(source, s + 2) == ' '.to_int() {
    return true
  }
  if c is ('-' | '_' | '*') {
    if match_block_hr(source, pos) is Some(_) {
      return true
    }
  }
  false
}

///|
/// Whether `source[pos:]` starts with ` +\n`.
fn starts_spaces_nl(source : String, pos : Int32) -> Bool {
  let n = source.length()
  guard pos < n && code_at(source, pos) == ' '.to_int() else { return false }
  let mut i = pos + 1
  while i < n && code_at(source, i) == ' '.to_int() {
    i += 1
  }
  i < n && code_at(source, i) == '\n'.to_int()
}

///|
/// Match the header and delimiter row of `block_table` at `pos`:
/// `^ *([^\n ].*)\n {0,3}((?:\| *)?:?-+:? *(?:\| *:?-+:? *)*(?:\| *)?)(?=\n|$)`.
/// Returns `(h_start, h_end, d_start, d_end)`.
fn match_table_header_and_delim(
  source : String,
  pos : Int32,
) -> (Int32, Int32, Int32, Int32)? {
  let n = source.length()
  let mut h_start = pos
  while h_start < n && code_at(source, h_start) == ' '.to_int() {
    h_start += 1
  }
  guard h_start < n && code_at(source, h_start) != '\n'.to_int() else {
    return None
  }
  // `[^\n ].*\n` where `.` is JS dot.
  let mut h_end = h_start + 1
  while h_end < n && is_js_dot(code_at(source, h_end)) {
    h_end += 1
  }
  guard h_end < n && code_at(source, h_end) == '\n'.to_int() else {
    return None
  }
  let d_start = skip_up_to_spaces(source, h_end + 1, 3)
  let mut i = d_start
  // Optional leading `\| *`
  if i < n && code_at(source, i) == '|'.to_int() {
    i += 1
    while i < n && code_at(source, i) == ' '.to_int() {
      i += 1
    }
  }
  // First cell `:?-+:? *`
  if i < n && code_at(source, i) == ':'.to_int() {
    i += 1
  }
  let dash0 = i
  while i < n && code_at(source, i) == '-'.to_int() {
    i += 1
  }
  guard i > dash0 else { return None }
  if i < n && code_at(source, i) == ':'.to_int() {
    i += 1
  }
  while i < n && code_at(source, i) == ' '.to_int() {
    i += 1
  }
  // `(?:\| *:?-+:? *)*(?:\| *)?`
  while i < n && code_at(source, i) == '|'.to_int() {
    i += 1
    while i < n && code_at(source, i) == ' '.to_int() {
      i += 1
    }
    if i == n || code_at(source, i) == '\n'.to_int() {
      break
    }
    if code_at(source, i) == ':'.to_int() {
      i += 1
    }
    let dash = i
    while i < n && code_at(source, i) == '-'.to_int() {
      i += 1
    }
    guard i > dash else { return None }
    if i < n && code_at(source, i) == ':'.to_int() {
      i += 1
    }
    while i < n && code_at(source, i) == ' '.to_int() {
      i += 1
    }
  }
  guard i == n || code_at(source, i) == '\n'.to_int() else { return None }
  Some((h_start, h_end, d_start, i))
}

///|
/// `block_table`: returns `(end, header, delimiter)`.
fn match_block_table(source : String, pos : Int32) -> (Int32, String, String)? {
  let n = source.length()
  guard match_table_header_and_delim(source, pos)
    is Some((h_start, h_end, d_start, d_end)) else {
    return None
  }
  let header = source.exact_view(start=h_start, end=h_end).to_owned()
  let delim = source.exact_view(start=d_start, end=d_end).to_owned()
  if d_end == n {
    return Some((n, header, delim))
  }
  // Consume `\n` after delimiter row, then scan body rows.
  let mut i = d_end + 1
  while i < n {
    // Reject ` *\n`
    let mut sp = i
    while sp < n && code_at(source, sp) == ' '.to_int() {
      sp += 1
    }
    if sp < n && code_at(source, sp) == '\n'.to_int() {
      break
    }
    // Reject `(?: {4}| {0,3}\t)[^\n]`
    let sp4 = skip_up_to_spaces(source, i, 4)
    if sp4 - i == 4 {
      if sp4 < n && code_at(source, sp4) != '\n'.to_int() {
        break
      }
    } else if sp4 < n &&
      code_at(source, sp4) == '\t'.to_int() &&
      sp4 + 1 < n &&
      code_at(source, sp4 + 1) != '\n'.to_int() {
      break
    }
    if starts_common_interrupt(source, i) {
      break
    }
    // `.*(?:\n|$)`: if a non-`\n` line terminator appears before `\n`, the row
    // cannot complete and the body loop stops before this line.
    let mut row_end = i
    while row_end < n && is_js_dot(code_at(source, row_end)) {
      row_end += 1
    }
    if row_end < n && code_at(source, row_end) != '\n'.to_int() {
      break
    }
    i = if row_end < n { row_end + 1 } else { n }
  }
  while i < n && code_at(source, i) == '\n'.to_int() {
    i += 1
  }
  Some((i, header, delim))
}

///|
/// Whether `source[pos:]` matches the negative lookahead of `block_lheading`:
/// `(?:[*+-]|\d{1,9}[.)]) |(?: {4}| {0,3}\t)| {0,3}(?:`{3,}|~{3,})| {0,3}>| {0,3}#{1,6}| {0,3}<[^\n>]+>\n| {0,3}\|?(?:[:\- ]*\|)+[\:\- ]*\n`.
fn starts_lheading_forbidden(source : String, pos : Int32) -> Bool {
  let n = source.length()
  guard pos < n else { return false }
  // `(?:[*+-]|\d{1,9}[.)]) ` (no leading spaces!)
  if scan_any_list_marker(source, pos) is Some(m_end) &&
    m_end < n &&
    code_at(source, m_end) == ' '.to_int() {
    return true
  }
  // `(?: {4}| {0,3}\t)`
  let sp4 = skip_up_to_spaces(source, pos, 4)
  if sp4 - pos == 4 || (sp4 < n && code_at(source, sp4) == '\t'.to_int()) {
    return true
  }
  let s = sp4 // `sp4 - pos <= 3` here
  guard s < n else { return false }
  let c = code_at(source, s)
  if c == '>'.to_int() || c == '#'.to_int() {
    return true
  }
  if c == '`'.to_int() || c == '~'.to_int() {
    if s + 2 < n && code_at(source, s + 1) == c && code_at(source, s + 2) == c {
      return true
    }
  }
  // ` {0,3}<[^\n>]+>\n`
  if c == '<'.to_int() {
    let mut j = s + 1
    while j < n &&
          code_at(source, j) != '\n'.to_int() &&
          code_at(source, j) != '>'.to_int() {
      j += 1
    }
    if j > s + 1 &&
      j + 1 < n &&
      code_at(source, j) == '>'.to_int() &&
      code_at(source, j + 1) == '\n'.to_int() {
      return true
    }
  }
  // ` {0,3}\|?(?:[:\- ]*\|)+[\:\- ]*\n`: 1+ chars from `[:\- |]` with >= 1 `|`, then `\n`.
  if c is ('|' | ':' | '-' | ' ') {
    let mut j = s
    let mut has_pipe = false
    while j < n {
      let ch = code_at(source, j)
      if ch == '|'.to_int() {
        has_pipe = true
        j += 1
      } else if ch is (':' | '-' | ' ') {
        j += 1
      } else {
        break
      }
    }
    if has_pipe && j < n && code_at(source, j) == '\n'.to_int() {
      return true
    }
  }
  false
}

///|
/// Match setext underline ` {0,3}(=+|-+) *(?:\n+|$)` at `pos`.
fn match_setext_underline(source : String, pos : Int32) -> Int32? {
  let n = source.length()
  let s = skip_up_to_spaces(source, pos, 3)
  guard s < n else { return None }
  let ch = code_at(source, s)
  guard ch == '='.to_int() || ch == '-'.to_int() else { return None }
  let mut i = s + 1
  while i < n && code_at(source, i) == ch {
    i += 1
  }
  match_spaces_eol_or_eof(source, i)
}

///|
/// `block_lheading`:
/// `/^(?!<forbidden>)((?:.|\n(?!\s*?\n|<forbidden>))+?)\n {0,3}(=+|-+) *(?:\n+|$)/`.
fn match_block_lheading(source : String, pos : Int32) -> Int32? {
  let n = source.length()
  guard pos < n && !starts_lheading_forbidden(source, pos) else { return None }
  let mut i = pos
  while i < n {
    if i > pos && code_at(source, i) == '\n'.to_int() {
      // Lazy `+?`: try the setext underline before consuming another line.
      if match_setext_underline(source, i + 1) is Some(end) {
        return Some(end)
      }
    }
    let c = code_at(source, i)
    if c == '\n'.to_int() {
      // Check `(?!\s*?\n|<forbidden>)` at `i + 1`.
      let next = i + 1
      let mut ws = next
      while ws < n &&
            is_js_space_unit(code_at(source, ws)) &&
            code_at(source, ws) != '\n'.to_int() {
        ws += 1
      }
      if ws < n && code_at(source, ws) == '\n'.to_int() {
        return None
      }
      if starts_lheading_forbidden(source, next) {
        return None
      }
      i += 1
    } else if is_js_dot(c) {
      i += 1
      while i < n && is_js_dot(code_at(source, i)) {
        i += 1
      }
    } else {
      return None
    }
  }
  None
}

///|
/// `block_blockquote`:
/// `/^( {0,3}> ?(([^\n]+(?:\n(?!<common>| +\n)[^\n]+)*)|[^\n]*)(?:\n|$))+/`.
fn match_block_blockquote(source : String, pos : Int32) -> Int32? {
  let n = source.length()
  let mut i = pos
  let mut matched = false
  while i < n {
    let gt = skip_up_to_spaces(source, i, 3)
    guard gt < n && code_at(source, gt) == '>'.to_int() else { break }
    matched = true
    i = gt + 1
    if i < n && code_at(source, i) == ' '.to_int() {
      i += 1
    }
    if i < n && code_at(source, i) != '\n'.to_int() {
      while i < n && code_at(source, i) != '\n'.to_int() {
        i += 1
      }
      while i < n && code_at(source, i) == '\n'.to_int() {
        let next = i + 1
        if next >= n ||
          code_at(source, next) == '\n'.to_int() ||
          starts_common_interrupt(source, next) ||
          starts_spaces_nl(source, next) {
          break
        }
        i = next + 1
        while i < n && code_at(source, i) != '\n'.to_int() {
          i += 1
        }
      }
    }
    if i < n && code_at(source, i) == '\n'.to_int() {
      i += 1
    }
  }
  if matched {
    Some(i)
  } else {
    None
  }
}

///|
/// `block_paragraph`:
/// `/^([^\n]+(?:\n(?!<common>|<table>| +\n)[^\n]+)*)/`.
fn match_block_paragraph(source : String, pos : Int32) -> Int32? {
  let n = source.length()
  guard pos < n && code_at(source, pos) != '\n'.to_int() else { return None }
  let mut i = pos + 1
  while i < n && code_at(source, i) != '\n'.to_int() {
    i += 1
  }
  while i < n && code_at(source, i) == '\n'.to_int() {
    let next = i + 1
    if next >= n ||
      code_at(source, next) == '\n'.to_int() ||
      starts_common_interrupt(source, next) ||
      starts_spaces_nl(source, next) ||
      match_table_header_and_delim(source, next) is Some(_) {
      break
    }
    i = next + 1
    while i < n && code_at(source, i) != '\n'.to_int() {
      i += 1
    }
  }
  Some(i)
}
