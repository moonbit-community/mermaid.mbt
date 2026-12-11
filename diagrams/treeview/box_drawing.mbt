// Tree views drawn with box-drawing characters (`├──`, `└──`, `│`, or the
// heavy `┣━━`, `┗━━`, `┃`) are rewritten into the indentation-based form
// the grammar reads. A port of `boxDrawingPreprocessor.ts`.

///|
/// ECMAScript `\s` characters (must stay in sync with `is_js_ws` and regex
/// literals in `parser.mbt`).
const JS_WS_CHARS : String = "\t\n\u{0b}\u{0c}\r \u{a0}\u{1680}\u{2000}\u{2001}\u{2002}\u{2003}\u{2004}\u{2005}\u{2006}\u{2007}\u{2008}\u{2009}\u{200a}\u{2028}\u{2029}\u{202f}\u{205f}\u{3000}\u{feff}"

///|
fn is_js_ws(c : Char) -> Bool {
  c
  is ('\t'
  | '\n'
  | '\u{0b}'
  | '\u{0c}'
  | '\r'
  | ' '
  | '\u{a0}'
  | '\u{1680}'
  | '\u{2000}'..<='\u{200a}'
  | '\u{2028}'
  | '\u{2029}'
  | '\u{202f}'
  | '\u{205f}'
  | '\u{3000}'
  | '\u{feff}')
}

///|
fn is_box_char(c : Char) -> Bool {
  c is ('─' | '━' | '│' | '┃' | '└' | '┗' | '├' | '┣')
}

///|
fn has_box_char(line : StringView) -> Bool {
  for c in line {
    if is_box_char(c) {
      return true
    }
  }
  false
}

///|
fn find_branch_index(line : String) -> Int32? {
  for i in 0..<line.length() {
    if line[i] is ('└' | '┗' | '├' | '┣') {
      return Some(i)
    }
  }
  None
}

///|
fn is_decoration_only(line : StringView) -> Bool {
  !line.is_empty() && line.all(c => is_js_ws(c) || c is ('│' | '┃'))
}

///|
fn is_box_and_space_only(line : StringView) -> Bool {
  !line.is_empty() && line.all(c => is_js_ws(c) || is_box_char(c))
}

///|
fn is_metadata_line(line : StringView) -> Bool {
  let trimmed = line.trim_start(chars=JS_WS_CHARS)
  if trimmed.strip_prefix("title") is Some(rest) {
    rest.has_prefix(" ") || rest.has_prefix("\t")
  } else if trimmed.strip_prefix("accTitle") is Some(rest) {
    rest.trim_start(chars="\t ").has_prefix(":")
  } else if trimmed.strip_prefix("accDescr") is Some(rest) {
    let rest = rest.trim_start(chars="\t ")
    rest.has_prefix(":") || rest.has_prefix("{")
  } else {
    false
  }
}

///|
fn is_comment_line(line : StringView) -> Bool {
  line.trim_start(chars=JS_WS_CHARS).has_prefix("%%")
}

///|
fn has_leading_space(line : StringView) -> Bool {
  line is [c, ..] && is_js_ws(c)
}

///|
/// Spaces per depth level in the rewritten text.
const INDENT_UNIT : String = "    "

///|
/// Tabs count as four columns, so that depth can be read off the column of
/// the branch character.
fn expand_tabs(line : String) -> String {
  line.replace_all(old="\t", new="    ")
}

///|
/// The text with box-drawing prefixes turned into indentation, or the text
/// itself when it does not use them.
///
/// Upstream also keeps a map from rewritten to original line numbers, to
/// correct the positions in the grammar's error messages; the port's
/// messages carry no line numbers, so it is not kept here.
fn preprocess_box_drawing(input : String) -> String raise TreeViewError {
  let lines : Array[String] = input.split("\n").map(l => l.to_owned()).collect()
  let mut keyword_index = -1
  for i, line in lines {
    if @journeycommon.js_trim(line) == "treeView-beta" {
      keyword_index = i
      break
    }
  }
  if keyword_index == -1 {
    return input
  }
  let passes_through = (line : String) => {
    line.trim(chars=JS_WS_CHARS).is_empty() ||
    is_comment_line(line) ||
    is_metadata_line(line)
  }
  // The lines that hold nodes decide whether this is the box-drawing form
  // and how many columns one level takes.
  let content : Array[String] = []
  for line in lines[keyword_index + 1:] {
    if passes_through(line) || is_decoration_only(line) {
      continue
    }
    content.push(expand_tabs(line))
  }
  if !content.any(line => has_box_char(line)) {
    return input
  }
  // The first branch character away from the margin gives the width of a
  // level; four columns when every branch is at the margin.
  let mut segment_width = 4
  for line in content {
    if find_branch_index(line) is Some(start) && start > 0 {
      segment_width = start
      break
    }
  }
  let output : Array[String] = lines[:keyword_index + 1].to_owned()
  for i in (keyword_index + 1)..<lines.length() {
    let line = lines[i]
    if passes_through(line) {
      output.push(line)
      continue
    }
    if is_decoration_only(line) {
      continue
    }
    let normalized = expand_tabs(line)
    if find_branch_index(normalized) is Some(branch_start) {
      // `Math.round` of the column over the level width.
      let depth = (branch_start.to_double() / segment_width.to_double() + 0.5)
        .floor()
        .to_int() +
        1
      let n = normalized.length()
      let mut position = branch_start + 1
      while position < n && normalized[position] is ('─' | '━') {
        position += 1
      }
      while position < n && normalized[position] == ' ' {
        position += 1
      }
      let content = normalized[position:].trim_end(chars=JS_WS_CHARS)
      if content.is_empty() {
        raise TreeViewError(
          "Line \{i + 1}: Empty node — expected a filename or directory name after the box-drawing prefix",
        )
      }
      output.push("\{INDENT_UNIT.repeat(depth)}\{content}")
    } else if is_box_and_space_only(normalized) {
      continue
    } else if has_box_char(normalized) {
      // A box character inside a name (`Section ─ A.txt`): a root item.
      output.push(line)
    } else if has_leading_space(normalized) {
      raise TreeViewError(
        "Line \{i + 1}: Unexpected indentation without box-drawing characters. " +
        "In box-drawing format, use ├── or └── prefixes for indented nodes.",
      )
    } else {
      output.push(line)
    }
  }
  output.join("\n")
}
