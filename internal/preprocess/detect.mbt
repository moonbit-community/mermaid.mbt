///|
/// No diagram type matches the text.
#derive(Eq, Debug)
pub(all) suberror UnknownDiagramError {
  UnknownDiagramError(String)
}

///|
fn is_space(c : Char) -> Bool {
  c is (' ' | '\t' | '\n' | '\r' | '\u{0b}' | '\u{0c}' | '\u{a0}' | '\u{feff}')
}

///|
fn is_word(c : Char) -> Bool {
  c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9' | '_')
}

///|
/// What may follow a keyword for a detector to accept it.
priv enum After {
  /// Anything.
  Any
  /// A word boundary (`\b`).
  Boundary
  /// Whitespace or the end of the text.
  Space
  /// Whitespace, a colon or the end of the text.
  SpaceOrColon
}

///|
let c4_kinds : ReadOnlyArray[String] = [
  "C4Container", "C4Component", "C4Dynamic", "C4Deployment",
]

///|
let simple_detectors_early : ReadOnlyArray[(String, String)] = [
  ("kanban", "kanban"),
  ("classDiagram", "classDiagram"),
  ("erDiagram", "er"),
  ("gantt", "gantt"),
  ("info", "info"),
  ("pie", "pie"),
  ("requirement", "requirement"),
  ("sequenceDiagram", "sequence"),
]

///|
let simple_detectors_main : ReadOnlyArray[(String, String)] = [
  ("graph", "flowchart-v2"),
  ("flowchart", "flowchart-v2"),
  ("timeline", "timeline"),
  ("gitGraph", "gitGraph"),
  ("stateDiagram", "stateDiagram"),
  ("journey", "journey"),
  ("quadrantChart", "quadrantChart"),
  ("sankey", "sankey"),
  ("packet", "packet"),
  ("xychart", "xychart"),
  ("block", "block"),
  ("eventmodeling", "eventmodeling"),
  ("treeView-beta", "treeView"),
  ("radar-beta", "radar"),
]

///|
let railroad_detectors : ReadOnlyArray[(String, String)] = [
  ("railroad-beta", "railroad"),
  ("railroad-ebnf-beta", "railroadEbnf"),
  ("railroad-abnf-beta", "railroadAbnf"),
  ("railroad-peg-beta", "railroadPeg"),
]

///|
fn strip_prefix_ignore_ascii_case(
  text : StringView,
  prefix : StringView,
) -> StringView? {
  let mut rest = text
  for expected in prefix {
    guard rest is [actual, .. tail] &&
      actual.to_ascii_lowercase() == expected.to_ascii_lowercase() else {
      return None
    }
    rest = tail
  }
  Some(rest)
}

///|
/// Whether `trimmed` (already stripped of leading whitespace) starts with
/// `keyword` followed by an acceptable boundary.
fn starts_with(
  trimmed : StringView,
  keyword : StringView,
  after~ : After = Any,
  ignore_case~ : Bool = false,
) -> Bool {
  let rest = if ignore_case {
    strip_prefix_ignore_ascii_case(trimmed, keyword)
  } else {
    trimmed.strip_prefix(keyword)
  }
  guard rest is Some(rest) else { return false }
  match (after, rest) {
    (Any, _) => true
    (Boundary, [c, ..]) => !is_word(c)
    (Boundary, []) => true
    (Space, [c, ..]) => is_space(c)
    (Space, []) => true
    (SpaceOrColon, [c, ..]) => is_space(c) || c == ':'
    (SpaceOrColon, []) => true
  }
}

///|
/// The diagram type of `text`, tried in mermaid's registration order: the
/// first detector to match wins. `text` must already be free of
/// frontmatter, directives and comments.
fn detect(text : String) -> String? {
  if text.trim().equal_ignore_ascii_case("error") {
    return Some("error")
  }
  let trimmed = text.trim_start(chars=" \t\n\r\u{0b}\u{0c}\u{a0}\u{feff}")
  if starts_with(trimmed, "---") {
    return Some("---")
  }
  if starts_with(trimmed, "flowchart-elk") {
    return Some("flowchart-elk")
  }
  if starts_with(trimmed, "mindmap") {
    return Some("mindmap")
  }
  if starts_with(trimmed, "architecture") {
    return Some("architecture")
  }
  if starts_with(trimmed, "agentflow-beta", after=Boundary) {
    return Some("agentflow")
  }
  if starts_with(trimmed, "C4Context") ||
    c4_kinds.any(keyword => text.contains(keyword)) {
    return Some("c4")
  }
  for entry in simple_detectors_early {
    if starts_with(trimmed, entry.0) {
      return Some(entry.1)
    }
  }
  if starts_with(trimmed, "swimlane-beta", after=Boundary) {
    return Some("swimlane")
  }
  for entry in simple_detectors_main {
    if starts_with(trimmed, entry.0) {
      return Some(entry.1)
    }
  }
  if starts_with(trimmed, "ishikawa-beta", after=Boundary, ignore_case=true) ||
    starts_with(trimmed, "ishikawa", after=Boundary, ignore_case=true) {
    return Some("ishikawa")
  }
  if starts_with(trimmed, "treemap") {
    return Some("treemap")
  }
  for entry in railroad_detectors {
    if starts_with(trimmed, entry.0, ignore_case=true) {
      return Some(entry.1)
    }
  }
  if starts_with(trimmed, "venn-beta") {
    return Some("venn")
  }
  if starts_with(trimmed, "wardley-beta", ignore_case=true) {
    return Some("wardley")
  }
  if starts_with(trimmed, "cynefin-beta", after=SpaceOrColon) {
    return Some("cynefin")
  }
  if starts_with(trimmed, "usecase-beta", after=Space) {
    return Some("usecase")
  }
  None
}

///|
/// Detect the diagram type of raw diagram text: frontmatter, directives
/// and comments are looked past.
pub fn detect_type(text : String) -> String raise UnknownDiagramError {
  let text = match match_front_matter(text) {
    Some(front) => text[front.length:].to_owned()
    None => text
  }
  let text = strip_any_comments(remove_directives(text))
  match detect(text) {
    Some(diagram_type) => diagram_type
    None =>
      raise UnknownDiagramError(
        "No diagram type detected matching given configuration for text: \{text}",
      )
  }
}
