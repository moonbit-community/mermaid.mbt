// marked's lexer with the options mermaid gives it (GitHub flavoured, no
// `breaks`), as far as labels need it: `blockTokens` for the blocks (mermaid
// writes every block but a paragraph out as its raw text), `inlineTokens` for
// the inline tokens of paragraphs. Positions are UTF-16 offsets, as in
// JavaScript.

///|
/// What JavaScript's `\s` takes for white space, by code unit.
fn is_js_space_unit(c : Int32) -> Bool {
  c
  is (0x09..<=0x0d
  | 0x20
  | 0xa0
  | 0x1680
  | 0x2000..<=0x200a
  | 0x2028
  | 0x2029
  | 0x202f
  | 0x205f
  | 0x3000
  | 0xfeff)
}

///|
/// Whether `c` is in one of the sorted `ranges`.
fn in_ranges(c : Int32, ranges : Array[(Int32, Int32)]) -> Bool {
  let mut lo = 0
  let mut hi = ranges.length()
  while lo < hi {
    let mid = (lo + hi) / 2
    let (start, end) = ranges[mid]
    if c < start {
      hi = mid
    } else if c > end {
      lo = mid + 1
    } else {
      return true
    }
  }
  false
}

///|
/// `/[\p{P}\p{S}]/u`.
fn is_punct_or_symbol(c : Int32) -> Bool {
  c >= 0 && in_ranges(c, punctuation_or_symbol)
}

///|
/// `String.prototype.slice` with its clamping, on UTF-16 offsets.
fn js_slice(text : String, start : Int32, end : Int32) -> String {
  let n = text.length()
  let clamp = (i : Int32) => if i < 0 { (n + i).max(0) } else { i.min(n) }
  let start = clamp(start)
  let end = clamp(end)
  if start >= end {
    ""
  } else {
    text.exact_view(start~, end~).to_owned()
  }
}

///|
/// JavaScript's `trim`, `trimEnd` and `trimStart` emptiness: whether the
/// text is all white space.
fn js_blank(text : String) -> Bool {
  for i in 0..<text.length() {
    if !is_js_space_unit(text.code_unit_at(i).to_int()) {
      return false
    }
  }
  true
}

///|
/// JavaScript's `trim`.
fn js_trim_text(text : String) -> String {
  let n = text.length()
  let mut start = 0
  while start < n && is_js_space_unit(text.code_unit_at(start).to_int()) {
    start += 1
  }
  let mut end = n
  while end > start && is_js_space_unit(text.code_unit_at(end - 1).to_int()) {
    end -= 1
  }
  js_slice(text, start, end)
}

///|
/// JavaScript's `trimEnd`.
fn js_trim_end(text : String) -> String {
  let mut end = text.length()
  while end > 0 && is_js_space_unit(text.code_unit_at(end - 1).to_int()) {
    end -= 1
  }
  js_slice(text, 0, end)
}

///|
/// marked's `rtrim(text, c)`: the text without the copies of `c` it ends
/// with.
fn rtrim_char(text : String, c : Char) -> String {
  let mut end = text.length()
  while end > 0 && text.code_unit_at(end - 1).to_int() == c.to_int() {
    end -= 1
  }
  js_slice(text, 0, end)
}

///|
/// `text.split("\n")`.
fn split_lines(text : String) -> Array[String] {
  text.split("\n").map(line => line.to_owned()).collect()
}

///|
/// `text.split("\n", 1)[0]`.
fn first_line(text : String) -> String {
  guard text.split_once("\n") is Some((line, _)) else { return text }
  line.to_owned()
}

///|
/// `text.search(/[^ ]/)`.
fn first_non_space(text : String) -> Int32 {
  for i in 0..<text.length() {
    if text.code_unit_at(i).to_int() != ' '.to_int() {
      return i
    }
  }
  -1
}

///|
/// The kinds of block marked's lexer finds.
#derive(Eq)
priv enum BlockKind {
  Space
  Code
  Heading
  Rule
  Quote
  List
  HtmlBlock
  Definition
  Table
  Para
}

///|
/// A block token: its raw text, and what its inline tokens are lexed from
/// (paragraphs), or the text of a quote.
priv struct BlockToken {
  kind : BlockKind
  mut raw : String
  mut text : String
}

///|
/// The state of marked's lexer that outlives a token.
priv struct MdLexer {
  /// The labels of the link definitions, lower-cased.
  links : Map[String, Bool]
  /// Inside `<a>`: bare URLs are not links there.
  mut in_link : Bool
  /// How many block quotes, or levels of emphasis, are being lexed
  /// around the current one; and whether that went past what the port
  /// lexes (see `max_quote_depth`), which makes the label unsupported.
  mut depth : Int32
  mut too_deep : Bool
}

///|
/// The blocks of `markdown`: marked's `lex`.
fn markdown_blocks(markdown : String) -> Array[MdBlock] raise LayoutError {
  let lexer = { links: Map([]), in_link: false, depth: 0, too_deep: false, }
  let source = markdown
    .replace_all(old="\r\n", new="\n")
    .replace_all(old="\r", new="\n")
  let tokens = []
  lexer.block_tokens(source, tokens, false)
  if lexer.too_deep {
    raise nesting_error()
  }
  // Inline tokens are lexed once every block is known, with all the
  // link definitions.
  let blocks = tokens.map(token => {
    match token.kind {
      Para => Paragraph(lexer.inline_tokens(token.text))
      Space => Space(token.raw)
      _ => Raw(token.raw)
    }
  })
  if lexer.too_deep {
    raise nesting_error()
  }
  blocks
}

///|
/// Append `token` to a paragraph before it, as marked does with lines
/// that cannot start a block of their own there.
fn BlockToken::absorb(self : BlockToken, raw : String, text : String) -> Unit {
  self.raw = self.raw +
    (if self.raw.has_suffix("\n") { "" } else { "\n" }) +
    raw
  self.text = "\{self.text}\n\{text}"
}

///|
/// marked's `blockTokens` at the top level, where paragraphs are lexed
/// (`state.top`); `clipped` is its `lastParagraphClipped`.
fn MdLexer::block_tokens(
  self : MdLexer,
  source : String,
  tokens : Array[BlockToken],
  clipped : Bool,
) -> Unit {
  let mut clipped = clipped
  let mut pos = 0
  let n = source.length()
  let rest = () => js_slice(source, pos, n)
  while pos < n {
    if match_block_newline(source, pos) is Some(end) {
      let len = end - pos
      // A single line break joins the block before it.
      match tokens.last() {
        Some(last) if len == 1 => last.raw = "\{last.raw}\n"
        _ =>
          tokens.push({
            kind: Space,
            raw: source.exact_view(start=pos, end~).to_owned(),
            text: "",
          })
      }
      pos = end
      continue
    }
    if match_block_code(source, pos) is Some(end) {
      let raw = source.exact_view(start=pos, end~).to_owned()
      pos = end
      let text = rtrim_char(remove_code_indent(raw), '\n')
      match tokens.last() {
        Some(last) if last.kind == Para => last.absorb(raw, text)
        _ => tokens.push({ kind: Code, raw, text, })
      }
      continue
    }
    if match_block_fences(source, pos) is Some(end) {
      tokens.push({
        kind: Code,
        raw: source.exact_view(start=pos, end~).to_owned(),
        text: "",
      })
      pos = end
      continue
    }
    if match_block_heading(source, pos) is Some(end) {
      tokens.push({
        kind: Heading,
        raw: source.exact_view(start=pos, end~).to_owned(),
        text: "",
      })
      pos = end
      continue
    }
    if match_block_hr(source, pos) is Some(end) {
      // The line breaks after the rule are not part of it.
      let mut trimmed_end = end
      while trimmed_end > pos &&
            code_at(source, trimmed_end - 1) == '\n'.to_int() {
        trimmed_end -= 1
      }
      let raw = source.exact_view(start=pos, end=trimmed_end).to_owned()
      pos = trimmed_end
      tokens.push({ kind: Rule, raw, text: "", })
      continue
    }
    if self.blockquote(rest()) is Some(token) {
      pos += token.raw.length()
      tokens.push(token)
      continue
    }
    if list_raw(rest()) is Some(raw) {
      pos += raw.length()
      tokens.push({ kind: List, raw, text: "", })
      continue
    }
    if match_block_html(source, pos) is Some(end) {
      tokens.push({
        kind: HtmlBlock,
        raw: source.exact_view(start=pos, end~).to_owned(),
        text: "",
      })
      pos = end
      continue
    }
    if match_block_def(source, pos) is Some((end, label)) {
      let raw = source.exact_view(start=pos, end~).to_owned()
      pos = end
      match tokens.last() {
        Some(last) if last.kind == Para => last.absorb(raw, raw)
        _ => {
          // `tag`: the label lower-cased, its white space collapsed. A
          // second definition of a label is dropped.
          let tag = collapse_js_spaces(label.to_lower())
          if !self.links.contains(tag) {
            self.links[tag] = true
            tokens.push({ kind: Definition, raw, text: "", })
          }
        }
      }
      continue
    }
    if table_raw(source, pos) is Some(raw) {
      pos += raw.length()
      tokens.push({ kind: Table, raw, text: "", })
      continue
    }
    if match_block_lheading(source, pos) is Some(end) {
      tokens.push({
        kind: Heading,
        raw: source.exact_view(start=pos, end~).to_owned(),
        text: "",
      })
      pos = end
      continue
    }
    if match_block_paragraph(source, pos) is Some(end) {
      let raw = source.exact_view(start=pos, end~).to_owned()
      pos = end
      match tokens.last() {
        Some(last) if clipped && last.kind == Para => last.absorb(raw, raw)
        _ => tokens.push({ kind: Para, raw, text: raw, })
      }
      clipped = false
      continue
    }
    // Every line is a paragraph at the top level; nothing is left.
    break
  }
}

///|
/// marked's `blockquote` tokenizer. The quote's lines are lexed as blocks
/// to find where it ends: a code block ends it, and a quote or list at its
/// end takes in the lines after it.
fn MdLexer::blockquote(self : MdLexer, source : String) -> BlockToken? {
  // Each level lexes the next by recursion: past the limit, stop and
  // let `markdown_blocks` refuse the label.
  if self.depth >= max_quote_depth &&
    match_block_blockquote(source, 0) is Some(_) {
    self.too_deep = true
    return None
  }
  self.depth += 1
  let quote = self.quote(source)
  self.depth -= 1
  quote
}

///|
/// `blockquote` one level down.
fn MdLexer::quote(self : MdLexer, source : String) -> BlockToken? {
  guard match_block_blockquote(source, 0) is Some(end) else { return None }
  let mut lines = split_lines(
    rtrim_char(source.exact_view(start=0, end~).to_owned(), '\n'),
  )
  let mut raw = ""
  let mut text = ""
  let tokens : Array[BlockToken] = []
  while lines.length() > 0 {
    let mut in_quote = false
    let current = []
    let mut u = 0
    while u < lines.length() {
      if is_blockquote_start(lines[u]) {
        current.push(lines[u])
        in_quote = true
      } else if !in_quote {
        current.push(lines[u])
      } else {
        break
      }
      u += 1
    }
    lines = lines[u:].to_owned()
    let quoted = current.join("\n")
    let content = strip_blockquote_markers(replace_blockquote_setext(quoted))
    raw = if raw == "" { quoted } else { "\{raw}\n\{quoted}" }
    text = if text == "" { content } else { "\{text}\n\{content}" }
    self.block_tokens(content, tokens, true)
    if lines.is_empty() {
      break
    }
    guard tokens.last() is Some(last) else { continue }
    match last.kind {
      Code => break
      Quote => {
        let joined = "\{last.raw}\n\{lines.join("\n")}"
        guard self.blockquote(joined) is Some(merged) else { break }
        tokens[tokens.length() - 1] = merged
        raw = js_slice(raw, 0, raw.length() - last.raw.length()) + merged.raw
        text = js_slice(text, 0, text.length() - last.text.length()) +
          merged.text
        break
      }
      List => {
        let joined = "\{last.raw}\n\{lines.join("\n")}"
        guard list_raw(joined) is Some(merged) else { break }
        tokens[tokens.length() - 1] = { kind: List, raw: merged, text: "", }
        raw = js_slice(raw, 0, raw.length() - last.raw.length()) + merged
        text = js_slice(text, 0, text.length() - last.raw.length()) + merged
        lines = split_lines(js_slice(joined, merged.length(), joined.length()))
        continue
      }
      _ => ()
    }
  }
  Some({ kind: Quote, raw, text, })
}

///|
/// The raw text of the list `source` starts with: marked's `list`
/// tokenizer as far as it decides where the items end. (What it lexes
/// inside the items only decides whether the list is loose.)
fn list_raw(source : String) -> String? {
  guard match_block_list_bullet(source, 0) is Some(bullet) else { return None }
  let ordered = bullet.length() > 1
  let delim = code_at(bullet, bullet.length() - 1)
  let mut rest = source
  let raw = StringBuilder()
  let mut items = 0
  while rest != "" {
    guard match_list_item(rest, ordered, delim) is Some((end, bullet_end)) &&
      match_block_hr(rest, 0) is None else {
      break
    }
    raw.write_view(rest.exact_view(start=0, end~))
    let bullet = rest.exact_view(start=0, end=bullet_end).to_owned()
    let after = rest.exact_view(start=bullet_end, end~).to_owned()
    rest = js_slice(rest, end, rest.length())
    let mut line = expand_list_leading_tabs(first_line(after))
    let mut next = first_line(rest)
    let mut blank = js_blank(line)
    let mut indent = 0
    let mut ended = false
    if blank {
      indent = bullet.length() + 1
    } else {
      indent = first_non_space(after)
      indent = if indent > 4 { 1 } else { indent }
      indent += bullet.length()
    }
    if blank && is_ascii_blank_line(next) {
      raw.write_string(next)
      raw.write_char('\n')
      rest = js_slice(rest, next.length() + 1, rest.length())
      ended = true
    }
    if !ended {
      let up_to = (indent - 1).min(3)
      while rest != "" {
        let raw_line = first_line(rest)
        next = raw_line
        let expanded = next.replace_all(old="\t", new="    ")
        if list_starts_fences(next, up_to) ||
          list_starts_heading(next, up_to) ||
          list_starts_html(next, up_to) ||
          list_starts_next_bullet(next, up_to) ||
          list_starts_hr(next, up_to) {
          break
        }
        if !(first_non_space(expanded) >= indent || js_blank(next)) {
          // A lazy continuation line, unless the item is done.
          if blank ||
            first_non_space(line.replace_all(old="\t", new="    ")) >= 4 ||
            list_starts_fences(line, up_to) ||
            list_starts_heading(line, up_to) ||
            list_starts_hr(line, up_to) {
            break
          }
        }
        if !blank && js_blank(next) {
          blank = true
        }
        raw.write_string(raw_line)
        raw.write_char('\n')
        rest = js_slice(rest, raw_line.length() + 1, rest.length())
        line = js_slice(expanded, indent, expanded.length())
      }
    }
    items += 1
  }
  if items == 0 {
    return None
  }
  Some(js_trim_end(raw.to_string()))
}

///|
/// The raw text of a table at `pos`: marked's `table` tokenizer, which
/// takes it when the header has as many cells as the delimiter row.
fn table_raw(source : String, pos : Int32) -> String? {
  guard match_block_table(source, pos) is Some((end, header_row, delimiter)) else {
    return None
  }
  guard delimiter.contains_char(':') || delimiter.contains_char('|') else {
    return None
  }
  let header = table_cell_count(header_row)
  let aligns = strip_table_align_chars(delimiter).split("|").count()
  if header == aligns {
    Some(source.exact_view(start=pos, end~).to_owned())
  } else {
    None
  }
}

///|
/// How many cells marked's `splitCells` finds in a table row: pipes not
/// escaped by an odd number of backslashes separate them, and an empty
/// first and last cell do not count.
fn table_cell_count(row : String) -> Int32 {
  let spaced = StringBuilder()
  for i in 0..<row.length() {
    let c = row.code_unit_at(i)
    if c.to_int() == '|'.to_int() {
      let mut escaped = false
      let mut back = i - 1
      while back >= 0 && row.code_unit_at(back).to_int() == '\\'.to_int() {
        escaped = !escaped
        back -= 1
      }
      spaced.write_string(if escaped { "|" } else { " |" })
    } else {
      spaced.write_string(js_slice(row, i, i + 1))
    }
  }
  let cells = spaced
    .to_string()
    .split(" |")
    .map(cell => cell.to_owned())
    .collect()
  if js_blank(cells[0]) {
    cells.remove(0) |> ignore
  }
  if cells is [.., last] && js_blank(last) {
    cells.pop() |> ignore
  }
  cells.length()
}
