// Hand-written linear-time matchers for marked's GitHub-flavoured block
// rules (replacing the `@jsregex` block rules in `marked_rules.mbt` and the
// dynamically compiled list regexes in `marked.mbt`).
// All positions and lengths are UTF-16 code-unit offsets, matching JavaScript.

///|
/// Whether `c` is matched by JavaScript's `.` without the `s` flag
/// (`[^\n\r\u2028\u2029]`).
fn is_js_dot(c : Int32) -> Bool {
  !(c is ('\n' | '\r' | 0x2028 | 0x2029))
}

///|
fn is_ascii_digit(c : Int32) -> Bool {
  c >= '0'.to_int() && c <= '9'.to_int()
}

///|
/// Return the offset after up to `max_spaces` leading ASCII `' '` characters
/// starting at `pos`.
fn skip_up_to_spaces(source : String, pos : Int32, max_spaces : Int32) -> Int32 {
  let limit = (pos + max_spaces).min(source.length())
  let mut i = pos
  while i < limit && code_at(source, i) == ' '.to_int() {
    i += 1
  }
  i
}

///|
/// `/^(?:[ \t]*(?:\n|$))+/`, returning `Some(end)` only when `end > pos`.
fn match_block_newline(source : String, pos : Int32) -> Int32? {
  let n = source.length()
  let mut i = pos
  while i < n {
    let line_start = i
    while i < n &&
          (
            code_at(source, i) == ' '.to_int() ||
            code_at(source, i) == '\t'.to_int()
          ) {
      i += 1
    }
    if i < n && code_at(source, i) == '\n'.to_int() {
      i += 1
    } else if i == n {
      break
    } else {
      i = line_start
      break
    }
  }
  if i > pos {
    Some(i)
  } else {
    None
  }
}

///|
/// `/^((?: {4}| {0,3}\t)[^\n]+(?:\n(?:[ \t]*(?:\n|$))*)?)+/`.
fn match_block_code(source : String, pos : Int32) -> Int32? {
  let n = source.length()
  let mut i = pos
  while i < n {
    // Indentation: ` {4}` or ` {0,3}\t`.
    let mut after_indent = skip_up_to_spaces(source, i, 4)
    if after_indent - i < 4 {
      if after_indent < n && code_at(source, after_indent) == '\t'.to_int() {
        after_indent += 1
      } else {
        break
      }
    }
    // Requires at least one non-newline char on the indented line.
    if after_indent >= n || code_at(source, after_indent) == '\n'.to_int() {
      break
    }
    i = after_indent + 1
    while i < n && code_at(source, i) != '\n'.to_int() {
      i += 1
    }
    if i < n && code_at(source, i) == '\n'.to_int() {
      i += 1
      // Optional run of blank lines `(?:[ \t]*(?:\n|$))*`.
      while i < n {
        let blank_start = i
        while i < n &&
              (
                code_at(source, i) == ' '.to_int() ||
                code_at(source, i) == '\t'.to_int()
              ) {
          i += 1
        }
        if i < n && code_at(source, i) == '\n'.to_int() {
          i += 1
        } else if i == n {
          break
        } else {
          i = blank_start
          break
        }
      }
    }
  }
  if i > pos {
    Some(i)
  } else {
    None
  }
}

///|
/// `code_remove_indent.replace_all(raw, _ => "")`, where
/// `code_remove_indent = /^(?: {1,4}| {0,3}\t)/m`.
/// Note: alternative ` {1,4}` precedes ` {0,3}\t`, so a line starting with
/// 1..3 spaces followed by `\t` strips only the spaces (leaving `\t`); `\t` is
/// stripped only when it is at column 0.
fn remove_code_indent(raw : String) -> String {
  let n = raw.length()
  let out = StringBuilder(capacity=n)
  let mut i = 0
  while i < n {
    let sp_end = skip_up_to_spaces(raw, i, 4)
    if sp_end > i {
      i = sp_end
    } else if code_at(raw, i) == '\t'.to_int() {
      i += 1
    }
    let content_start = i
    while i < n && is_js_dot(code_at(raw, i)) {
      i += 1
    }
    if i < n {
      i += 1
    }
    out.write_view(raw.exact_view(start=content_start, end=i))
  }
  out.to_string()
}

///|
/// `/^ {0,3}(`{3,}(?=[^`\n]*(?:\n|$))|~{3,})([^\n]*)(?:\n|$)(?:|([\s\S]*?)(?:\n|$))(?: {0,3}\1[~`]* *(?=\n|$)|$)/`.
fn match_block_fences(source : String, pos : Int32) -> Int32? {
  let n = source.length()
  let fence_start = skip_up_to_spaces(source, pos, 3)
  guard fence_start < n else { return None }
  let ch = code_at(source, fence_start)
  guard ch == '`'.to_int() || ch == '~'.to_int() else { return None }
  let mut fence_end = fence_start
  while fence_end < n && code_at(source, fence_end) == ch {
    fence_end += 1
  }
  let k = fence_end - fence_start
  guard k >= 3 else { return None }
  // Scan rest of opening line; backtick fences forbid `` ` `` in the info string.
  let mut i = fence_end
  while i < n && code_at(source, i) != '\n'.to_int() {
    if ch == '`'.to_int() && code_at(source, i) == '`'.to_int() {
      return None
    }
    i += 1
  }
  if i == n {
    return Some(n)
  }
  // Consume opening `\n`, then check each line start for a closing fence
  // ` {0,3}\1[~`]* *(?=\n|$)` without consuming the trailing `\n`.
  let mut line_start = i + 1
  while line_start < n {
    let close_start = skip_up_to_spaces(source, line_start, 3)
    let mut j = close_start
    let mut matched = 0
    while matched < k && j < n && code_at(source, j) == ch {
      j += 1
      matched += 1
    }
    if matched == k {
      while j < n &&
            (
              code_at(source, j) == '~'.to_int() ||
              code_at(source, j) == '`'.to_int()
            ) {
        j += 1
      }
      while j < n && code_at(source, j) == ' '.to_int() {
        j += 1
      }
      if j == n || code_at(source, j) == '\n'.to_int() {
        return Some(j)
      }
    }
    while line_start < n && code_at(source, line_start) != '\n'.to_int() {
      line_start += 1
    }
    if line_start == n {
      return Some(n)
    }
    line_start += 1
  }
  Some(n)
}

///|
/// `/^ {0,3}(#{1,6})(?=\s|$)(.*)(?:\n+|$)/`.
fn match_block_heading(source : String, pos : Int32) -> Int32? {
  let n = source.length()
  let hash_start = skip_up_to_spaces(source, pos, 3)
  let mut i = hash_start
  while i < n && code_at(source, i) == '#'.to_int() {
    i += 1
  }
  let count = i - hash_start
  guard count >= 1 && count <= 6 else { return None }
  guard i == n || is_js_space_unit(code_at(source, i)) else { return None }
  while i < n && is_js_dot(code_at(source, i)) {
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
/// `/^ {0,3}((?:-[\t ]*){3,}|(?:_[ \t]*){3,}|(?:\*[ \t]*){3,})(?:\n+|$)/`.
fn match_block_hr(source : String, pos : Int32) -> Int32? {
  let n = source.length()
  let start = skip_up_to_spaces(source, pos, 3)
  guard start < n else { return None }
  let marker = code_at(source, start)
  guard marker is ('-' | '_' | '*') else { return None }
  let mut i = start
  let mut count = 0
  while i < n {
    let c = code_at(source, i)
    if c == marker {
      count += 1
      i += 1
      while i < n &&
            (
              code_at(source, i) == ' '.to_int() ||
              code_at(source, i) == '\t'.to_int()
            ) {
        i += 1
      }
    } else {
      break
    }
  }
  guard count >= 3 else { return None }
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
/// `table_align_chars.replace_all(delimiter, _ => "")`, where
/// `table_align_chars = /^\||\| *$/`.
fn strip_table_align_chars(delimiter : String) -> String {
  let n = delimiter.length()
  let mut start = 0
  if start < n && code_at(delimiter, start) == '|'.to_int() {
    start += 1
  }
  let mut end = n
  let mut k = n
  while k > start && code_at(delimiter, k - 1) == ' '.to_int() {
    k -= 1
  }
  if k > start && code_at(delimiter, k - 1) == '|'.to_int() {
    end = k - 1
  }
  if start == 0 && end == n {
    delimiter
  } else {
    delimiter.exact_view(start~, end~).to_owned()
  }
}

///|
/// `/^ {0,3}>/`.
fn is_blockquote_start(line : String) -> Bool {
  let i = skip_up_to_spaces(line, 0, 3)
  i < line.length() && code_at(line, i) == '>'.to_int()
}

///|
/// `blockquote_setext_replace.replace_all(quoted, f => "\n    " + f.group(1))`,
/// where `blockquote_setext_replace = /\n {0,3}((?:=+|-+) *)(?=\n|$)/g`.
fn replace_blockquote_setext(quoted : String) -> String {
  let n = quoted.length()
  let out = StringBuilder(capacity=n)
  let mut copied = 0
  let mut i = 0
  let mut changed = false
  while i < n {
    if code_at(quoted, i) == '\n'.to_int() {
      let g1_start = skip_up_to_spaces(quoted, i + 1, 3)
      if g1_start < n {
        let ch = code_at(quoted, g1_start)
        if ch == '='.to_int() || ch == '-'.to_int() {
          let mut j = g1_start + 1
          while j < n && code_at(quoted, j) == ch {
            j += 1
          }
          while j < n && code_at(quoted, j) == ' '.to_int() {
            j += 1
          }
          if j == n || code_at(quoted, j) == '\n'.to_int() {
            out.write_view(quoted.exact_view(start=copied, end=i))
            out.write_string("\n    ")
            out.write_view(quoted.exact_view(start=g1_start, end=j))
            copied = j
            i = j
            changed = true
            continue
          }
        }
      }
    }
    i += 1
  }
  if !changed {
    return quoted
  }
  out.write_view(quoted.exact_view(start=copied, end=n))
  out.to_string()
}

///|
/// `blockquote_setext_replace2.replace_all(text, _ => "")`, where
/// `blockquote_setext_replace2 = /^ {0,3}>[ \t]?/gm`.
fn strip_blockquote_markers(text : String) -> String {
  let n = text.length()
  let out = StringBuilder(capacity=n)
  let mut i = 0
  while i < n {
    let gt = skip_up_to_spaces(text, i, 3)
    if gt < n && code_at(text, gt) == '>'.to_int() {
      i = gt + 1
      if i < n &&
        (code_at(text, i) == ' '.to_int() || code_at(text, i) == '\t'.to_int()) {
        i += 1
      }
    }
    let start = i
    while i < n && is_js_dot(code_at(text, i)) {
      i += 1
    }
    if i < n {
      i += 1
    }
    out.write_view(text.exact_view(start~, end=i))
  }
  out.to_string()
}

///|
/// Scan a list marker `(?:[*+-]|\d{1,9}[.)])` at `pos`. Returns the offset
/// right after the marker if present.
fn scan_any_list_marker(source : String, pos : Int32) -> Int32? {
  let n = source.length()
  guard pos < n else { return None }
  let c = code_at(source, pos)
  if c is ('*' | '+' | '-') {
    return Some(pos + 1)
  }
  if is_ascii_digit(c) {
    let mut i = pos + 1
    let max_digits = (pos + 9).min(n)
    while i < max_digits && is_ascii_digit(code_at(source, i)) {
      i += 1
    }
    if i < n &&
      (code_at(source, i) == '.'.to_int() || code_at(source, i) == ')'.to_int()) {
      return Some(i + 1)
    }
  }
  None
}

///|
/// `/^( {0,3}(?:[*+-]|\d{1,9}[.)]))([ \t][^\n]+?)?(?:\n|$)/`: returns the
/// trimmed bullet marker (e.g. `"-"`, `"1."`) if `source` starts with a list.
fn match_block_list_bullet(source : String, pos : Int32) -> String? {
  let n = source.length()
  let m_start = skip_up_to_spaces(source, pos, 3)
  guard scan_any_list_marker(source, m_start) is Some(m_end) else {
    return None
  }
  if m_end == n || code_at(source, m_end) == '\n'.to_int() {
    return Some(source.exact_view(start=m_start, end=m_end).to_owned())
  }
  if code_at(source, m_end) is (' ' | '\t') &&
    m_end + 1 < n &&
    code_at(source, m_end + 1) != '\n'.to_int() {
    return Some(source.exact_view(start=m_start, end=m_end).to_owned())
  }
  None
}

///|
/// Match one item of a list whose bullet kind is given by `ordered` and
/// `delim` (for unordered lists `delim` is `*`/`+`/`-`; for ordered lists
/// `delim` is `.`/`)`):
/// `/^( {0,3}<marker>)((?:[\t ][^\n]*)?(?:\n|$))/`.
/// Returns `(end, bullet_end)`.
fn match_list_item(
  rest : String,
  ordered : Bool,
  delim : Int32,
) -> (Int32, Int32)? {
  let n = rest.length()
  let m_start = skip_up_to_spaces(rest, 0, 3)
  guard m_start < n else { return None }
  let m_end = if ordered {
    guard is_ascii_digit(code_at(rest, m_start)) else { return None }
    let mut i = m_start + 1
    let max_digits = (m_start + 9).min(n)
    while i < max_digits && is_ascii_digit(code_at(rest, i)) {
      i += 1
    }
    guard i < n && code_at(rest, i) == delim else { return None }
    i + 1
  } else {
    guard code_at(rest, m_start) == delim else { return None }
    m_start + 1
  }
  if m_end == n {
    return Some((n, m_end))
  }
  let next = code_at(rest, m_end)
  if next == '\n'.to_int() {
    return Some((m_end + 1, m_end))
  }
  guard next == ' '.to_int() || next == '\t'.to_int() else { return None }
  let mut i = m_end + 1
  while i < n && code_at(rest, i) != '\n'.to_int() {
    i += 1
  }
  if i < n {
    i += 1
  }
  Some((i, m_end))
}

///|
/// `list_tabs.replace_all(line, tabs => " ".repeat(3 * tabs.text().length()))`,
/// where `list_tabs = /^\t+/`.
fn expand_list_leading_tabs(line : String) -> String {
  let n = line.length()
  let mut count = 0
  while count < n && code_at(line, count) == '\t'.to_int() {
    count += 1
  }
  if count == 0 {
    line
  } else {
    " ".repeat(3 * count) + line.exact_view(start=count, end=n).to_owned()
  }
}

///|
/// `/^[ \t]*$/`.
fn is_ascii_blank_line(line : String) -> Bool {
  for i in 0..<line.length() {
    let c = code_at(line, i)
    if c != ' '.to_int() && c != '\t'.to_int() {
      return false
    }
  }
  true
}

///|
/// `/^ {0,<up_to>}(?:[*+-]|\d{1,9}[.)])((?:[ \t][^\n]*)?(?:\n|$))/`.
fn list_starts_next_bullet(text : String, up_to : Int32) -> Bool {
  let n = text.length()
  let m_start = skip_up_to_spaces(text, 0, up_to)
  guard scan_any_list_marker(text, m_start) is Some(m_end) else { return false }
  m_end == n || code_at(text, m_end) is ('\n' | ' ' | '\t')
}

///|
/// `/^ {0,<up_to>}((?:- *){3,}|(?:_ *){3,}|(?:\* *){3,})(?:\n+|$)/`.
fn list_starts_hr(text : String, up_to : Int32) -> Bool {
  let n = text.length()
  let start = skip_up_to_spaces(text, 0, up_to)
  guard start < n else { return false }
  let marker = code_at(text, start)
  guard marker is ('-' | '_' | '*') else { return false }
  let mut i = start
  let mut count = 0
  while i < n {
    if code_at(text, i) == marker {
      count += 1
      i += 1
      while i < n && code_at(text, i) == ' '.to_int() {
        i += 1
      }
    } else {
      break
    }
  }
  count >= 3 && (i == n || code_at(text, i) == '\n'.to_int())
}

///|
/// `/^ {0,<up_to>}(?:```|~~~)/`.
fn list_starts_fences(text : String, up_to : Int32) -> Bool {
  let i = skip_up_to_spaces(text, 0, up_to)
  let rest = text.exact_view(start=i, end=text.length())
  rest.has_prefix("```") || rest.has_prefix("~~~")
}

///|
/// `/^ {0,<up_to>}#/`.
fn list_starts_heading(text : String, up_to : Int32) -> Bool {
  let i = skip_up_to_spaces(text, 0, up_to)
  i < text.length() && code_at(text, i) == '#'.to_int()
}

///|
/// `/^ {0,<up_to>}<(?:[a-z].*>|!--)/i`.
fn list_starts_html(text : String, up_to : Int32) -> Bool {
  let n = text.length()
  let i = skip_up_to_spaces(text, 0, up_to)
  guard i + 1 < n && code_at(text, i) == '<'.to_int() else { return false }
  let next = code_at(text, i + 1)
  if is_ascii_alpha(next) {
    let mut j = i + 2
    while j < n && is_js_dot(code_at(text, j)) {
      if code_at(text, j) == '>'.to_int() {
        return true
      }
      j += 1
    }
    return false
  }
  text.exact_view(start=i, end=n).has_prefix("<!--")
}
