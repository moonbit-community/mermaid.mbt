// The tree construction stage of the HTML standard, for a document
// parsed from a string as `DOMParser` does it (scripting disabled, quirks
// mode unless a DOCTYPE says otherwise), as Chrome builds it where it
// departs from the standard. Of the document only the body
// matters to the sanitizer. `<template>`, `<select>` and the DOCTYPEs of
// legacy documents are not modelled: they raise `Unmodelled`.

///|
#derive(Eq)
priv enum HtmlNs {
  Html
  Svg
  MathMl
}

///|
/// An element of the parsed document.
priv struct HElem {
  ns : HtmlNs
  /// The local name: lowercase, but for SVG elements in the case the
  /// parser gives them (`foreignObject`).
  name : String
  attrs : Array[(String, String)]
  children : Array[HNode]
  mut parent : HElem?
}

///|
priv enum HNode {
  El(HElem)
  Txt(StringBuilder)
  Cmt(String)
  /// A processing instruction: its target and data.
  Pi(String, String)
}

///|
fn HElem::new(
  ns : HtmlNs,
  name : String,
  attrs : Array[(String, String)],
) -> HElem {
  { ns, name, attrs, children: [], parent: None, }
}

///|
fn HElem::is_named(self : HElem, name : String) -> Bool {
  self.ns == Html && self.name == name
}

///|
fn HElem::is_any(self : HElem, names : Array[String]) -> Bool {
  self.ns == Html && names.contains(self.name)
}

///|
fn HElem::get_attr(self : HElem, name : String) -> String? {
  for attribute in self.attrs {
    if attribute.0 == name {
      return Some(attribute.1)
    }
  }
  None
}

///|
fn HElem::index_in_parent(self : HElem) -> Int32? {
  guard self.parent is Some(parent) else { return None }
  for i, child in parent.children {
    if child is El(element) && physical_equal(element, self) {
      return Some(i)
    }
  }
  None
}

///|
/// Detach the element from its parent.
fn HElem::detach(self : HElem) -> Unit {
  if self.index_in_parent() is Some(i) && self.parent is Some(parent) {
    parent.children.remove(i) |> ignore
  }
  self.parent = None
}

///|
fn HElem::append(self : HElem, child : HElem) -> Unit {
  child.detach()
  child.parent = Some(self)
  self.children.push(El(child))
}

///|
priv enum InsertionMode {
  Initial
  BeforeHtml
  BeforeHead
  InHead
  InHeadNoscript
  AfterHead
  InBody
  Text
  InTable
  InTableText
  InCaption
  InColumnGroup
  InTableBody
  InRow
  InCell
  AfterBody
  AfterAfterBody
}

///|
priv enum Formatting {
  Marker
  /// An element and the attributes of the token it was made for.
  Entry(HElem, Array[(String, String)])
}

///|
priv struct TreeBuilder {
  tokenizer : Tokenizer
  mut mode : InsertionMode
  mut original_mode : InsertionMode
  html : HElem
  mut head : HElem?
  mut body : HElem?
  mut form : HElem?
  stack : Array[HElem]
  formatting : Array[Formatting]
  mut frameset_ok : Bool
  mut quirks : Bool
  mut foster_parenting : Bool
  mut skip_line_feed : Bool
  pending_table_text : StringBuilder
  /// A `<frameset>` took the place of the body: the sanitizer then
  /// returns nothing.
  mut frameset : Bool
  /// The markup that is not modelled, if any.
  mut unmodelled : String?
}

///|
/// The body of the document `html` parses into, or `None` where a
/// frameset takes its place.
fn parse_html_document(
  html : String,
  fast_path : Bool,
) -> HElem? raise SanitizeError {
  let builder : TreeBuilder = {
    tokenizer: Tokenizer::new(html, fast_path),
    mode: Initial,
    original_mode: Initial,
    html: HElem::new(Html, "html", []),
    head: None,
    body: None,
    form: None,
    stack: [],
    formatting: [],
    frameset_ok: true,
    quirks: true,
    foster_parenting: false,
    skip_line_feed: false,
    pending_table_text: StringBuilder(),
    frameset: false,
    unmodelled: None,
  }
  while true {
    builder.tokenizer.cdata_allowed = builder.stack.last() is Some(node) &&
      node.ns != Html
    builder.tokenizer.skip_nul = !(builder.stack.last() is Some(node) &&
      node.ns != Html &&
      !is_html_integration_point(node) &&
      !is_mathml_text_integration_point(node))
    let token = builder.tokenizer.next()
    match token {
      Chars(text) =>
        for c in text {
          if builder.skip_line_feed {
            builder.skip_line_feed = false
            if c == '\n' {
              continue
            }
          }
          builder.dispatch(Char(c))
        }
      _ => {
        builder.skip_line_feed = false
        builder.dispatch(token)
      }
    }
    if builder.unmodelled is Some(_) || builder.frameset {
      break
    }
    if token is EndOfFile {
      break
    }
  }
  if builder.unmodelled is Some(what) {
    raise Unmodelled(what)
  }
  if builder.frameset {
    return None
  }
  builder.body
}

///|
fn TreeBuilder::refuse(self : TreeBuilder, what : String) -> Unit {
  if self.unmodelled is None {
    self.unmodelled = Some(what)
  }
}

///|
fn TreeBuilder::current(self : TreeBuilder) -> HElem {
  self.stack[self.stack.length() - 1]
}

///|
fn is_mathml_text_integration_point(node : HElem) -> Bool {
  node.ns == MathMl && node.name is ("mi" | "mo" | "mn" | "ms" | "mtext")
}

///|
fn is_html_integration_point(node : HElem) -> Bool {
  match node.ns {
    MathMl =>
      node.name == "annotation-xml" &&
      node.get_attr("encoding").map(ascii_lowercase)
      is Some("text/html" | "application/xhtml+xml")
    Svg => node.name is ("foreignObject" | "desc" | "title")
    Html => false
  }
}

///|
/// The tree construction dispatcher: HTML rules or those of foreign
/// content.
fn TreeBuilder::dispatch(self : TreeBuilder, token : HtmlToken) -> Unit {
  guard self.stack.last() is Some(node) && node.ns != Html else {
    self.process(token)
    return
  }
  let html_rules = match token {
    StartTag(name, _, _) =>
      (
        is_mathml_text_integration_point(node) &&
        !(name is ("mglyph" | "malignmark"))
      ) ||
      (node.ns == MathMl && node.name == "annotation-xml" && name == "svg") ||
      is_html_integration_point(node)
    Char(_) =>
      is_mathml_text_integration_point(node) || is_html_integration_point(node)
    EndOfFile => true
    _ => false
  }
  if html_rules {
    self.process(token)
  } else {
    self.foreign(token)
  }
}

///|
fn TreeBuilder::process(self : TreeBuilder, token : HtmlToken) -> Unit {
  if self.unmodelled is Some(_) || self.frameset {
    return
  }
  match self.mode {
    Initial => self.initial(token)
    BeforeHtml => self.before_html(token)
    BeforeHead => self.before_head(token)
    InHead => self.in_head(token)
    InHeadNoscript => self.in_head_noscript(token)
    AfterHead => self.after_head(token)
    InBody => self.in_body(token)
    Text => self.text(token)
    InTable => self.in_table(token)
    InTableText => self.in_table_text(token)
    InCaption => self.in_caption(token)
    InColumnGroup => self.in_column_group(token)
    InTableBody => self.in_table_body(token)
    InRow => self.in_row(token)
    InCell => self.in_cell(token)
    AfterBody => self.after_body(token)
    AfterAfterBody => self.after_after_body(token)
  }
}

///|
fn TreeBuilder::reprocess(
  self : TreeBuilder,
  mode : InsertionMode,
  token : HtmlToken,
) -> Unit {
  self.mode = mode
  self.process(token)
}

// Inserting nodes.

///|
/// The appropriate place for inserting a node: a parent, and the index
/// to insert at (`None`: at the end).
fn TreeBuilder::insertion_place(
  self : TreeBuilder,
  override_target? : HElem,
) -> (HElem, Int32?) {
  let target = override_target.unwrap_or(self.current())
  if self.foster_parenting &&
    target.is_any(["table", "tbody", "tfoot", "thead", "tr"]) {
    let mut last_table : Int32? = None
    for i in self.stack.length()>..0 {
      if self.stack[i].is_named("table") {
        last_table = Some(i)
        break
      }
    }
    guard last_table is Some(index) else { return (self.stack[0], None) }
    let table = self.stack[index]
    if table.parent is Some(parent) && table.index_in_parent() is Some(at) {
      return (parent, Some(at))
    }
    return (self.stack[index - 1], None)
  }
  (target, None)
}

///|
fn insert_node_at(parent : HElem, at : Int32?, node : HNode) -> Unit {
  if node is El(element) {
    element.detach()
    element.parent = Some(parent)
  }
  match at {
    Some(i) => parent.children.insert(i, node)
    None => parent.children.push(node)
  }
}

///|
fn TreeBuilder::insert_char(self : TreeBuilder, c : Char) -> Unit {
  let (parent, at) = self.insertion_place()
  let before = match at {
    Some(i) => i - 1
    None => parent.children.length() - 1
  }
  if before >= 0 && parent.children[before] is Txt(text) {
    text.write_char(c)
    return
  }
  let text = StringBuilder()
  text.write_char(c)
  insert_node_at(parent, at, Txt(text))
}

///|
fn TreeBuilder::insert_comment(self : TreeBuilder, node : HNode) -> Unit {
  let (parent, at) = self.insertion_place()
  insert_node_at(parent, at, node)
}

///|
fn TreeBuilder::insert_element(
  self : TreeBuilder,
  ns : HtmlNs,
  name : String,
  attrs : Array[(String, String)],
) -> HElem {
  let element = HElem::new(ns, name, attrs)
  let (parent, at) = self.insertion_place()
  insert_node_at(parent, at, El(element))
  self.stack.push(element)
  element
}

///|
fn TreeBuilder::insert_html(
  self : TreeBuilder,
  name : String,
  attrs : Array[(String, String)],
) -> HElem {
  self.insert_element(Html, name, attrs)
}

///|
fn TreeBuilder::pop(self : TreeBuilder) -> Unit {
  self.stack.pop() |> ignore
}

///|
fn TreeBuilder::pop_until(self : TreeBuilder, name : String) -> Unit {
  while self.stack.pop() is Some(node) {
    if node.is_named(name) {
      return
    }
  }
}

///|
fn TreeBuilder::pop_until_any(
  self : TreeBuilder,
  names : Array[String],
) -> Unit {
  while self.stack.pop() is Some(node) {
    if node.is_any(names) {
      return
    }
  }
}

///|
fn TreeBuilder::stack_index(self : TreeBuilder, element : HElem) -> Int32? {
  for i in self.stack.length()>..0 {
    if physical_equal(self.stack[i], element) {
      return Some(i)
    }
  }
  None
}

///|
fn TreeBuilder::remove_from_stack(self : TreeBuilder, element : HElem) -> Unit {
  if self.stack_index(element) is Some(i) {
    self.stack.remove(i) |> ignore
  }
}

// Scopes.

///|
priv enum Scope {
  Default
  ListItem
  Button
  Table
}

///|
fn scope_boundary(node : HElem, scope : Scope) -> Bool {
  match node.ns {
    Html =>
      match scope {
        Table => node.name is ("html" | "table" | "template")
        _ =>
          node.name
          is ("applet"
          | "caption"
          | "html"
          | "table"
          | "td"
          | "th"
          | "marquee"
          | "object"
          | "template") ||
          (scope is ListItem && node.name is ("ol" | "ul")) ||
          (scope is Button && node.name == "button")
      }
    MathMl =>
      !(scope is Table) &&
      node.name is ("mi" | "mo" | "mn" | "ms" | "mtext" | "annotation-xml")
    Svg =>
      !(scope is Table) && node.name is ("foreignObject" | "desc" | "title")
  }
}

///|
fn TreeBuilder::in_scope_any(
  self : TreeBuilder,
  names : Array[String],
  scope : Scope,
) -> Bool {
  for i in self.stack.length()>..0 {
    let node = self.stack[i]
    if node.is_any(names) {
      return true
    }
    if scope_boundary(node, scope) {
      return false
    }
  }
  false
}

///|
fn TreeBuilder::in_scope(
  self : TreeBuilder,
  name : String,
  scope : Scope,
) -> Bool {
  self.in_scope_any([name], scope)
}

///|
fn TreeBuilder::element_in_scope(self : TreeBuilder, element : HElem) -> Bool {
  for i in self.stack.length()>..0 {
    let node = self.stack[i]
    if physical_equal(node, element) {
      return true
    }
    if scope_boundary(node, Default) {
      return false
    }
  }
  false
}

///|
let implied_end_tags : Array[String] = [
  "dd", "dt", "li", "optgroup", "option", "p", "rb", "rp", "rt", "rtc",
]

///|
fn TreeBuilder::generate_implied_end_tags(
  self : TreeBuilder,
  except? : String,
) -> Unit {
  while self.stack.last() is Some(node) &&
        node.is_any(implied_end_tags) &&
        Some(node.name) != except {
    self.pop()
  }
}

///|
fn TreeBuilder::close_p(self : TreeBuilder) -> Unit {
  self.generate_implied_end_tags(except="p")
  self.pop_until("p")
}

///|
fn TreeBuilder::close_p_in_button_scope(self : TreeBuilder) -> Unit {
  if self.in_scope("p", Button) {
    self.close_p()
  }
}

///|
/// Chrome leaves out `search`: as an end tag's way down the stack, or the
/// adoption agency's furthest block, it is an ordinary element.
let special_html : Array[String] = [
  "address", "applet", "area", "article", "aside", "base", "basefont", "bgsound",
  "blockquote", "body", "br", "button", "caption", "center", "col", "colgroup", "dd",
  "details", "dir", "div", "dl", "dt", "embed", "fieldset", "figcaption", "figure",
  "footer", "form", "frame", "frameset", "h1", "h2", "h3", "h4", "h5", "h6", "head",
  "header", "hgroup", "hr", "html", "iframe", "img", "input", "keygen", "li", "link",
  "listing", "main", "marquee", "menu", "meta", "nav", "noembed", "noframes", "noscript",
  "object", "ol", "p", "param", "plaintext", "pre", "script", "section", "select",
  "source", "style", "summary", "table", "tbody", "td", "template", "textarea", "tfoot",
  "th", "thead", "title", "tr", "track", "ul", "wbr", "xmp",
]

///|
fn is_special(node : HElem) -> Bool {
  match node.ns {
    Html => special_html.contains(node.name)
    MathMl =>
      node.name is ("mi" | "mo" | "mn" | "ms" | "mtext" | "annotation-xml")
    Svg => node.name is ("foreignObject" | "desc" | "title")
  }
}

// The list of active formatting elements.

///|
fn TreeBuilder::formatting_index(self : TreeBuilder, element : HElem) -> Int32? {
  for i in self.formatting.length()>..0 {
    if self.formatting[i] is Entry(entry, _) && physical_equal(entry, element) {
      return Some(i)
    }
  }
  None
}

///|
fn TreeBuilder::push_formatting(
  self : TreeBuilder,
  element : HElem,
  attrs : Array[(String, String)],
) -> Unit {
  // Chrome leaves an element with an `is` attribute off the list: no end
  // tag adopts it and nothing reconstructs it.
  if attrs.iter().any(attribute => attribute.0 == "is") {
    return
  }
  // Noah's Ark: at most three identical entries after the last marker.
  let mut same = 0
  let mut earliest : Int32? = None
  for i in self.formatting.length()>..0 {
    guard self.formatting[i] is Entry(entry, entry_attrs) else { break }
    if entry.name == element.name &&
      entry.ns == element.ns &&
      same_attributes(entry_attrs, attrs) {
      same += 1
      earliest = Some(i)
    }
  }
  if same >= 3 && earliest is Some(i) {
    self.formatting.remove(i) |> ignore
  }
  self.formatting.push(Entry(element, attrs))
}

///|
fn same_attributes(
  a : Array[(String, String)],
  b : Array[(String, String)],
) -> Bool {
  a.length() == b.length() &&
  a.iter().all(attribute => b.iter().any(other => other == attribute))
}

///|
fn TreeBuilder::reconstruct_formatting(self : TreeBuilder) -> Unit {
  let n = self.formatting.length()
  if n == 0 {
    return
  }
  let open = (entry : Formatting) => {
    match entry {
      Marker => true
      Entry(element, _) => self.stack_index(element) is Some(_)
    }
  }
  if open(self.formatting[n - 1]) {
    return
  }
  let mut i = n - 1
  while i > 0 {
    if open(self.formatting[i - 1]) {
      break
    }
    i -= 1
  }
  while i < n {
    guard self.formatting[i] is Entry(element, attrs) else { break }
    let copy = self.insert_html(element.name, attrs.copy())
    self.formatting[i] = Entry(copy, attrs)
    i += 1
  }
}

///|
fn TreeBuilder::clear_formatting_to_marker(self : TreeBuilder) -> Unit {
  while self.formatting.pop() is Some(entry) {
    if entry is Marker {
      return
    }
  }
}

///|
/// The adoption agency algorithm, for an end tag (or the start tag of
/// `<a>` and `<nobr>`). False when the token is to be handled as any
/// other end tag.
fn TreeBuilder::adoption_agency(self : TreeBuilder, subject : String) -> Bool {
  let current = self.current()
  if current.is_named(subject) && self.formatting_index(current) is None {
    self.pop()
    return true
  }
  for _ in 0..<8 {
    // The last formatting element of that name after the last marker.
    let mut formatting_at : Int32? = None
    for i in self.formatting.length()>..0 {
      match self.formatting[i] {
        Marker => break
        Entry(element, _) =>
          if element.is_named(subject) {
            formatting_at = Some(i)
            break
          }
      }
    }
    guard formatting_at is Some(formatting_at) else { return false }
    guard self.formatting[formatting_at]
      is Entry(formatting_element, formatting_attrs) else {
      return true
    }
    guard self.stack_index(formatting_element) is Some(stack_at) else {
      self.formatting.remove(formatting_at) |> ignore
      return true
    }
    if !self.element_in_scope(formatting_element) {
      return true
    }
    let mut furthest_at : Int32? = None
    for i in (stack_at + 1)..<self.stack.length() {
      if is_special(self.stack[i]) {
        furthest_at = Some(i)
        break
      }
    }
    guard furthest_at is Some(furthest_at) else {
      while self.stack.length() > stack_at {
        self.pop()
      }
      self.formatting.remove(formatting_at) |> ignore
      return true
    }
    let furthest_block = self.stack[furthest_at]
    let common_ancestor = self.stack[stack_at - 1]
    let mut bookmark = formatting_at
    let mut node_at = furthest_at
    let mut last_node = furthest_block
    let mut inner = 0
    while true {
      inner += 1
      node_at -= 1
      let node = self.stack[node_at]
      if physical_equal(node, formatting_element) {
        break
      }
      let mut node_formatting = self.formatting_index(node)
      if inner > 3 && node_formatting is Some(i) {
        self.formatting.remove(i) |> ignore
        if i < bookmark {
          bookmark -= 1
        }
        node_formatting = None
      }
      guard node_formatting is Some(i) else {
        self.stack.remove(node_at) |> ignore
        continue
      }
      guard self.formatting[i] is Entry(_, attrs) else { break }
      let copy = HElem::new(Html, node.name, attrs.copy())
      self.formatting[i] = Entry(copy, attrs)
      self.stack[node_at] = copy
      if physical_equal(last_node, furthest_block) {
        bookmark = i + 1
      }
      copy.append(last_node)
      last_node = copy
    }
    last_node.detach()
    let (parent, at) = self.insertion_place(override_target=common_ancestor)
    insert_node_at(parent, at, El(last_node))
    let copy = HElem::new(
      Html,
      formatting_element.name,
      formatting_attrs.copy(),
    )
    for child in furthest_block.children {
      if child is El(element) {
        element.parent = Some(copy)
      }
      copy.children.push(child)
    }
    furthest_block.children.clear()
    furthest_block.append(copy)
    // The bookmark counts the entry about to be removed.
    let old_at = self.formatting_index(formatting_element).unwrap()
    if old_at < bookmark {
      bookmark -= 1
    }
    self.formatting.remove(old_at) |> ignore
    self.formatting.insert(bookmark, Entry(copy, formatting_attrs))
    self.remove_from_stack(formatting_element)
    let block_at = self.stack_index(furthest_block).unwrap()
    self.stack.insert(block_at + 1, copy)
  }
  true
}

// The insertion modes.

///|
fn TreeBuilder::initial(self : TreeBuilder, token : HtmlToken) -> Unit {
  match token {
    Char(c) if is_html_space(c) => ()
    Comment(_) => ()
    Doctype(name, has_ids, force_quirks) => {
      if has_ids {
        self.refuse("a DOCTYPE with identifiers")
        return
      }
      self.quirks = force_quirks || name != "html"
      self.mode = BeforeHtml
    }
    _ => self.reprocess(BeforeHtml, token)
  }
}

///|
fn TreeBuilder::before_html(self : TreeBuilder, token : HtmlToken) -> Unit {
  match token {
    Doctype(_, _, _) | Comment(_) => ()
    Char(c) if is_html_space(c) => ()
    StartTag("html", _, _) => {
      self.stack.push(self.html)
      self.mode = BeforeHead
    }
    EndTag(name) if !(name is ("head" | "body" | "html" | "br")) => ()
    _ => {
      self.stack.push(self.html)
      self.reprocess(BeforeHead, token)
    }
  }
}

///|
fn TreeBuilder::before_head(self : TreeBuilder, token : HtmlToken) -> Unit {
  match token {
    Char(c) if is_html_space(c) => ()
    Comment(node) => self.insert_comment(node)
    Doctype(_, _, _) => ()
    StartTag("html", _, _) => self.in_body(token)
    StartTag("head", attrs, _) => {
      self.head = Some(self.insert_html("head", attrs))
      self.mode = InHead
    }
    EndTag(name) if !(name is ("head" | "body" | "html" | "br")) => ()
    _ => {
      self.head = Some(self.insert_html("head", []))
      self.reprocess(InHead, token)
    }
  }
}

///|
/// The generic raw text and RCDATA element parsing algorithms.
fn TreeBuilder::raw_text_element(
  self : TreeBuilder,
  name : String,
  attrs : Array[(String, String)],
  state : ContentState,
) -> Unit {
  self.insert_html(name, attrs) |> ignore
  self.tokenizer.state = state
  self.original_mode = self.mode
  self.mode = Text
}

///|
fn TreeBuilder::in_head(self : TreeBuilder, token : HtmlToken) -> Unit {
  match token {
    Char(c) if is_html_space(c) => self.insert_char(c)
    Comment(node) => self.insert_comment(node)
    Doctype(_, _, _) => ()
    StartTag("html", _, _) => self.in_body(token)
    StartTag(
      "base"
      | "basefont"
      | "bgsound"
      | "link"
      | "meta" as name,
      attrs,
      _,
    ) => {
      self.insert_html(name, attrs) |> ignore
      self.pop()
    }
    StartTag("title", attrs, _) => self.raw_text_element("title", attrs, Rcdata)
    StartTag("noframes" | "style" as name, attrs, _) =>
      self.raw_text_element(name, attrs, Rawtext)
    StartTag("noscript", attrs, _) => {
      // Scripting is disabled in a document from `DOMParser`.
      self.insert_html("noscript", attrs) |> ignore
      self.mode = InHeadNoscript
    }
    StartTag("script", attrs, _) =>
      self.raw_text_element("script", attrs, ScriptData)
    EndTag("head") => {
      self.pop()
      self.mode = AfterHead
    }
    StartTag("template", _, _) | EndTag("template") => self.refuse("<template>")
    StartTag("head", _, _) => ()
    EndTag(name) if !(name is ("body" | "html" | "br")) => ()
    _ => {
      self.pop()
      self.reprocess(AfterHead, token)
    }
  }
}

///|
fn TreeBuilder::in_head_noscript(self : TreeBuilder, token : HtmlToken) -> Unit {
  match token {
    Doctype(_, _, _) => ()
    StartTag("html", _, _) => self.in_body(token)
    EndTag("noscript") => {
      self.pop()
      self.mode = InHead
    }
    Char(c) if is_html_space(c) => self.in_head(token)
    Comment(_)
    | StartTag(
      "basefont"
      | "bgsound"
      | "link"
      | "meta"
      | "noframes"
      | "style",
      _,
      _,
    ) => self.in_head(token)
    StartTag("head" | "noscript", _, _) => ()
    EndTag(name) if name != "br" => ()
    _ => {
      self.pop()
      self.reprocess(InHead, token)
    }
  }
}

///|
fn TreeBuilder::after_head(self : TreeBuilder, token : HtmlToken) -> Unit {
  match token {
    Char(c) if is_html_space(c) => self.insert_char(c)
    Comment(node) => self.insert_comment(node)
    Doctype(_, _, _) => ()
    StartTag("html", _, _) => self.in_body(token)
    StartTag("body", attrs, _) => {
      self.body = Some(self.insert_html("body", attrs))
      self.frameset_ok = false
      self.mode = InBody
    }
    StartTag("frameset", _, _) => self.frameset = true
    StartTag(
      "base"
      | "basefont"
      | "bgsound"
      | "link"
      | "meta"
      | "noframes"
      | "script"
      | "style"
      | "template"
      | "title",
      _,
      _,
    ) => {
      guard self.head is Some(head) else { return }
      self.stack.push(head)
      self.in_head(token)
      self.remove_from_stack(head)
    }
    EndTag("template") => self.refuse("<template>")
    StartTag("head", _, _) => ()
    EndTag(name) if !(name is ("body" | "html" | "br")) => ()
    _ => {
      self.body = Some(self.insert_html("body", []))
      self.reprocess(InBody, token)
    }
  }
}

///|
fn TreeBuilder::text(self : TreeBuilder, token : HtmlToken) -> Unit {
  match token {
    Char(c) => self.insert_char(c)
    EndOfFile => {
      self.pop()
      self.reprocess(self.original_mode, token)
    }
    _ => {
      self.pop()
      self.mode = self.original_mode
    }
  }
  if !(token is Char(_)) {
    self.tokenizer.state = Data
  }
}

///|
let closes_p : Array[String] = [
  "address", "article", "aside", "blockquote", "center", "details", "dialog", "dir",
  "div", "dl", "fieldset", "figcaption", "figure", "footer", "header", "hgroup",
  "main", "menu", "nav", "ol", "p", "search", "section", "summary", "ul",
]

///|
let block_end_tags : Array[String] = [
  "address", "article", "aside", "blockquote", "button", "center", "details", "dialog",
  "dir", "div", "dl", "fieldset", "figcaption", "figure", "footer", "header", "hgroup",
  "listing", "main", "menu", "nav", "ol", "pre", "search", "section", "summary",
  "ul",
]

///|
let headings : Array[String] = ["h1", "h2", "h3", "h4", "h5", "h6"]

///|
let formatting_names : Array[String] = [
  "b", "big", "code", "em", "font", "i", "s", "small", "strike", "strong", "tt",
  "u",
]

///|
/// The MathML attribute whose case the parser restores.
fn adjust_mathml_attributes(
  attrs : Array[(String, String)],
) -> Array[(String, String)] {
  attrs.map(attribute => {
    if attribute.0 == "definitionurl" {
      ("definitionURL", attribute.1)
    } else {
      attribute
    }
  })
}

///|
fn adjust_svg_attributes(
  attrs : Array[(String, String)],
) -> Array[(String, String)] {
  attrs.map(attribute => {
    match svg_attribute_names.get(attribute.0) {
      Some(name) => (name, attribute.1)
      None => attribute
    }
  })
}

///|
fn TreeBuilder::in_body(self : TreeBuilder, token : HtmlToken) -> Unit {
  match token {
    Char('\u{0}') => ()
    Char(c) => {
      self.reconstruct_formatting()
      self.insert_char(c)
      if !is_html_space(c) {
        self.frameset_ok = false
      }
    }
    Comment(node) => self.insert_comment(node)
    Doctype(_, _, _) => ()
    StartTag("html", _, _) => ()
    StartTag(
      "base"
      | "basefont"
      | "bgsound"
      | "link"
      | "meta"
      | "noframes"
      | "script"
      | "style"
      | "template"
      | "title",
      _,
      _,
    )
    | EndTag("template") => self.in_head(token)
    StartTag("body", _, _) =>
      if self.stack.length() > 1 && self.stack[1].is_named("body") {
        self.frameset_ok = false
      }
    StartTag("frameset", _, _) =>
      if self.stack.length() > 1 &&
        self.stack[1].is_named("body") &&
        self.frameset_ok {
        self.frameset = true
      }
    EndOfFile => ()
    EndTag("body") =>
      if self.in_scope("body", Default) {
        self.mode = AfterBody
      }
    EndTag("html") =>
      if self.in_scope("body", Default) {
        self.reprocess(AfterBody, token)
      }
    StartTag(name, attrs, _) if closes_p.contains(name) => {
      self.close_p_in_button_scope()
      self.insert_html(name, attrs) |> ignore
    }
    StartTag(name, attrs, _) if headings.contains(name) => {
      self.close_p_in_button_scope()
      if self.current().is_any(headings) {
        self.pop()
      }
      self.insert_html(name, attrs) |> ignore
    }
    StartTag("pre" | "listing" as name, attrs, _) => {
      self.close_p_in_button_scope()
      self.insert_html(name, attrs) |> ignore
      self.skip_line_feed = true
      self.frameset_ok = false
    }
    StartTag("form", attrs, _) =>
      if self.form is None {
        self.close_p_in_button_scope()
        self.form = Some(self.insert_html("form", attrs))
      }
    StartTag("li" | "dd" | "dt" as name, attrs, _) => {
      self.frameset_ok = false
      let matches = if name == "li" { ["li"] } else { ["dd", "dt"] }
      for i in self.stack.length()>..0 {
        let node = self.stack[i]
        if node.is_any(matches) {
          self.generate_implied_end_tags(except=node.name)
          self.pop_until(node.name)
          break
        }
        if is_special(node) && !node.is_any(["address", "div", "p"]) {
          break
        }
      }
      self.close_p_in_button_scope()
      self.insert_html(name, attrs) |> ignore
    }
    StartTag("plaintext", attrs, _) => {
      self.close_p_in_button_scope()
      self.insert_html("plaintext", attrs) |> ignore
      self.tokenizer.state = Plaintext
    }
    StartTag("button", attrs, _) => {
      if self.in_scope("button", Default) {
        self.generate_implied_end_tags()
        self.pop_until("button")
      }
      self.reconstruct_formatting()
      self.insert_html("button", attrs) |> ignore
      self.frameset_ok = false
    }
    StartTag("a", attrs, _) => {
      for i in self.formatting.length()>..0 {
        match self.formatting[i] {
          Marker => break
          Entry(element, _) =>
            if element.is_named("a") {
              self.adoption_agency("a") |> ignore
              if self.formatting_index(element) is Some(at) {
                self.formatting.remove(at) |> ignore
              }
              self.remove_from_stack(element)
              break
            }
        }
      }
      self.reconstruct_formatting()
      let element = self.insert_html("a", attrs)
      self.push_formatting(element, attrs)
    }
    StartTag(name, attrs, _) if formatting_names.contains(name) => {
      self.reconstruct_formatting()
      let element = self.insert_html(name, attrs)
      self.push_formatting(element, attrs)
    }
    StartTag("nobr", attrs, _) => {
      self.reconstruct_formatting()
      if self.in_scope("nobr", Default) {
        self.adoption_agency("nobr") |> ignore
        self.reconstruct_formatting()
      }
      let element = self.insert_html("nobr", attrs)
      self.push_formatting(element, attrs)
    }
    StartTag("applet" | "marquee" | "object" as name, attrs, _) => {
      self.reconstruct_formatting()
      self.insert_html(name, attrs) |> ignore
      self.formatting.push(Marker)
      self.frameset_ok = false
    }
    StartTag("table", attrs, _) => {
      if !self.quirks {
        self.close_p_in_button_scope()
      }
      self.insert_html("table", attrs) |> ignore
      self.frameset_ok = false
      self.mode = InTable
    }
    StartTag(
      "area"
      | "br"
      | "embed"
      | "img"
      | "keygen"
      | "wbr" as name,
      attrs,
      _,
    ) => {
      self.reconstruct_formatting()
      self.insert_html(name, attrs) |> ignore
      self.pop()
      self.frameset_ok = false
    }
    StartTag("input", attrs, _) => {
      self.reconstruct_formatting()
      self.insert_html("input", attrs) |> ignore
      self.pop()
      let hidden = attrs
        .iter()
        .any(a => a.0 == "type" && ascii_lowercase(a.1) == "hidden")
      if !hidden {
        self.frameset_ok = false
      }
    }
    StartTag("param" | "source" | "track" as name, attrs, _) => {
      self.insert_html(name, attrs) |> ignore
      self.pop()
    }
    StartTag("hr", attrs, _) => {
      self.close_p_in_button_scope()
      self.insert_html("hr", attrs) |> ignore
      self.pop()
      self.frameset_ok = false
    }
    StartTag("image", attrs, self_closing) =>
      self.in_body(StartTag("img", attrs, self_closing))
    StartTag("textarea", attrs, _) => {
      self.insert_html("textarea", attrs) |> ignore
      self.skip_line_feed = true
      self.tokenizer.state = Rcdata
      self.original_mode = self.mode
      self.frameset_ok = false
      self.mode = Text
    }
    StartTag("xmp", attrs, _) => {
      self.close_p_in_button_scope()
      self.reconstruct_formatting()
      self.frameset_ok = false
      self.raw_text_element("xmp", attrs, Rawtext)
    }
    StartTag("iframe", attrs, _) => {
      self.frameset_ok = false
      self.raw_text_element("iframe", attrs, Rawtext)
    }
    StartTag("noembed", attrs, _) =>
      self.raw_text_element("noembed", attrs, Rawtext)
    StartTag("select", _, _) => self.refuse("<select>")
    StartTag("optgroup" | "option" as name, attrs, _) => {
      if self.current().is_named("option") {
        self.pop()
      }
      self.reconstruct_formatting()
      self.insert_html(name, attrs) |> ignore
    }
    StartTag("rb" | "rtc" as name, attrs, _) => {
      if self.in_scope("ruby", Default) {
        self.generate_implied_end_tags()
      }
      self.insert_html(name, attrs) |> ignore
    }
    StartTag("rp" | "rt" as name, attrs, _) => {
      if self.in_scope("ruby", Default) {
        self.generate_implied_end_tags(except="rtc")
      }
      self.insert_html(name, attrs) |> ignore
    }
    StartTag("math", attrs, self_closing) => {
      self.reconstruct_formatting()
      self.insert_element(MathMl, "math", adjust_mathml_attributes(attrs))
      |> ignore
      if self_closing {
        self.pop()
      }
    }
    StartTag("svg", attrs, self_closing) => {
      self.reconstruct_formatting()
      self.insert_element(Svg, "svg", adjust_svg_attributes(attrs)) |> ignore
      if self_closing {
        self.pop()
      }
    }
    StartTag(
      "caption"
      | "col"
      | "colgroup"
      | "frame"
      | "head"
      | "tbody"
      | "td"
      | "tfoot"
      | "th"
      | "thead"
      | "tr",
      _,
      _,
    ) => ()
    StartTag(name, attrs, _) => {
      self.reconstruct_formatting()
      self.insert_html(name, attrs) |> ignore
    }
    EndTag(name) if block_end_tags.contains(name) =>
      if self.in_scope(name, Default) {
        self.generate_implied_end_tags()
        self.pop_until(name)
      }
    EndTag("form") => {
      let node = self.form
      self.form = None
      guard node is Some(node) && self.element_in_scope(node) else { return }
      self.generate_implied_end_tags()
      self.remove_from_stack(node)
    }
    EndTag("p") => {
      if !self.in_scope("p", Button) {
        self.insert_html("p", []) |> ignore
      }
      self.close_p()
    }
    EndTag("li") =>
      if self.in_scope("li", ListItem) {
        self.generate_implied_end_tags(except="li")
        self.pop_until("li")
      }
    EndTag("dd" | "dt" as name) =>
      if self.in_scope(name, Default) {
        self.generate_implied_end_tags(except=name)
        self.pop_until(name)
      }
    EndTag(name) if headings.contains(name) =>
      if self.in_scope_any(headings, Default) {
        self.generate_implied_end_tags()
        self.pop_until_any(headings)
      }
    EndTag(name) if name == "a" ||
      name == "nobr" ||
      formatting_names.contains(name) =>
      if !self.adoption_agency(name) {
        self.any_other_end_tag(name)
      }
    EndTag("applet" | "marquee" | "object" as name) =>
      if self.in_scope(name, Default) {
        self.generate_implied_end_tags()
        self.pop_until(name)
        self.clear_formatting_to_marker()
      }
    EndTag("br") => self.in_body(StartTag("br", [], false))
    EndTag(name) => self.any_other_end_tag(name)
    Chars(_) => ()
  }
}

///|
fn TreeBuilder::any_other_end_tag(self : TreeBuilder, name : String) -> Unit {
  for i in self.stack.length()>..0 {
    let node = self.stack[i]
    if node.is_named(name) {
      self.generate_implied_end_tags(except=name)
      while self.stack.length() > i {
        self.pop()
      }
      return
    }
    if is_special(node) {
      return
    }
  }
}

///|
/// Breakout tags: these leave foreign content.
let foreign_breakout : Array[String] = [
  "b", "big", "blockquote", "body", "br", "center", "code", "dd", "div", "dl", "dt",
  "em", "embed", "h1", "h2", "h3", "h4", "h5", "h6", "head", "hr", "i", "img", "li",
  "listing", "menu", "meta", "nobr", "ol", "p", "pre", "ruby", "s", "small", "span",
  "strong", "strike", "sub", "sup", "table", "tt", "u", "ul", "var",
]

///|
/// The rules for parsing tokens in foreign content.
fn TreeBuilder::foreign(self : TreeBuilder, token : HtmlToken) -> Unit {
  match token {
    Char('\u{0}') => self.insert_char('\u{fffd}')
    Char(c) => {
      self.insert_char(c)
      if !is_html_space(c) {
        self.frameset_ok = false
      }
    }
    Comment(node) => self.insert_comment(node)
    Doctype(_, _, _) => ()
    EndTag("br" | "p") => {
      while self.stack.last() is Some(node) &&
            !(node.ns == Html ||
            is_mathml_text_integration_point(node) ||
            is_html_integration_point(node)) {
        self.pop()
      }
      self.process(token)
    }
    StartTag(name, attrs, _) if foreign_breakout.contains(name) ||
      (
        name == "font" &&
        attrs.iter().any(a => a.0 is ("color" | "face" | "size"))
      ) => {
      while self.stack.last() is Some(node) &&
            !(node.ns == Html ||
            is_mathml_text_integration_point(node) ||
            is_html_integration_point(node)) {
        self.pop()
      }
      self.process(token)
    }
    StartTag(name, attrs, self_closing) => {
      let ns = self.current().ns
      let (name, attrs) = if ns == Svg {
        (svg_tag_names.get(name).unwrap_or(name), adjust_svg_attributes(attrs))
      } else {
        (name, adjust_mathml_attributes(attrs))
      }
      self.insert_element(ns, name, attrs) |> ignore
      if self_closing {
        self.pop()
      }
    }
    EndTag(name) => {
      // As Blink has it: under an SVG element the name takes SVG's case
      // first, names are compared as they are, and the HTML rules get the
      // name so cased (`</clipPath>` closes no HTML `clippath`).
      let name = if self.current().ns == Svg {
        svg_tag_names.get(name).unwrap_or(name)
      } else {
        name
      }
      let mut i = self.stack.length() - 1
      while i > 0 {
        let node = self.stack[i]
        if node.name == name {
          while self.stack.length() > i {
            self.pop()
          }
          return
        }
        i -= 1
        if self.stack[i].ns == Html {
          self.process(EndTag(name))
          return
        }
      }
    }
    _ => ()
  }
}

///|
fn TreeBuilder::clear_to_context(
  self : TreeBuilder,
  names : Array[String],
) -> Unit {
  while !self.current().is_any(names) {
    self.pop()
  }
}

///|
fn TreeBuilder::reset_insertion_mode(self : TreeBuilder) -> Unit {
  for i in self.stack.length()>..0 {
    let node = self.stack[i]
    let last = i == 0
    if node.ns != Html {
      if last {
        self.mode = InBody
        return
      }
      continue
    }
    match node.name {
      "td" | "th" if !last => {
        self.mode = InCell
        return
      }
      "tr" => {
        self.mode = InRow
        return
      }
      "tbody" | "thead" | "tfoot" => {
        self.mode = InTableBody
        return
      }
      "caption" => {
        self.mode = InCaption
        return
      }
      "colgroup" => {
        self.mode = InColumnGroup
        return
      }
      "table" => {
        self.mode = InTable
        return
      }
      "head" if !last => {
        self.mode = InHead
        return
      }
      "body" => {
        self.mode = InBody
        return
      }
      "html" => {
        self.mode = if self.head is None { BeforeHead } else { AfterHead }
        return
      }
      _ =>
        if last {
          self.mode = InBody
          return
        }
    }
  }
}

///|
fn TreeBuilder::in_table(self : TreeBuilder, token : HtmlToken) -> Unit {
  match token {
    Char(_) if self.current().is_any(["table", "tbody", "tfoot", "thead", "tr"]) => {
      self.pending_table_text.reset()
      self.original_mode = self.mode
      self.reprocess(InTableText, token)
    }
    Comment(node) => self.insert_comment(node)
    Doctype(_, _, _) => ()
    StartTag("caption", attrs, _) => {
      self.clear_to_context(["table", "template", "html"])
      self.formatting.push(Marker)
      self.insert_html("caption", attrs) |> ignore
      self.mode = InCaption
    }
    StartTag("colgroup", attrs, _) => {
      self.clear_to_context(["table", "template", "html"])
      self.insert_html("colgroup", attrs) |> ignore
      self.mode = InColumnGroup
    }
    StartTag("col", _, _) => {
      self.clear_to_context(["table", "template", "html"])
      self.insert_html("colgroup", []) |> ignore
      self.reprocess(InColumnGroup, token)
    }
    StartTag("tbody" | "tfoot" | "thead" as name, attrs, _) => {
      self.clear_to_context(["table", "template", "html"])
      self.insert_html(name, attrs) |> ignore
      self.mode = InTableBody
    }
    StartTag("td" | "th" | "tr", _, _) => {
      self.clear_to_context(["table", "template", "html"])
      self.insert_html("tbody", []) |> ignore
      self.reprocess(InTableBody, token)
    }
    StartTag("table", _, _) =>
      if self.in_scope("table", Table) {
        self.pop_until("table")
        self.reset_insertion_mode()
        self.process(token)
      }
    EndTag("table") =>
      if self.in_scope("table", Table) {
        self.pop_until("table")
        self.reset_insertion_mode()
      }
    EndTag(
      "body"
      | "caption"
      | "col"
      | "colgroup"
      | "html"
      | "tbody"
      | "td"
      | "tfoot"
      | "th"
      | "thead"
      | "tr",
    ) => ()
    StartTag("style" | "script" | "template", _, _) | EndTag("template") =>
      self.in_head(token)
    StartTag("input", attrs, _) if attrs
      .iter()
      .any(a => a.0 == "type" && ascii_lowercase(a.1) == "hidden") => {
      self.insert_html("input", attrs) |> ignore
      self.pop()
    }
    StartTag("form", attrs, _) =>
      if self.form is None {
        self.form = Some(self.insert_html("form", attrs))
        self.pop()
      }
    EndOfFile => self.in_body(token)
    _ => {
      self.foster_parenting = true
      self.in_body(token)
      self.foster_parenting = false
    }
  }
}

///|
fn TreeBuilder::in_table_text(self : TreeBuilder, token : HtmlToken) -> Unit {
  match token {
    Char('\u{0}') => ()
    Char(c) => self.pending_table_text.write_char(c)
    _ => {
      let pending = self.pending_table_text.to_string()
      self.pending_table_text.reset()
      if pending.iter().all(is_html_space) {
        for c in pending {
          self.insert_char(c)
        }
      } else {
        for c in pending {
          self.foster_parenting = true
          self.in_body(Char(c))
          self.foster_parenting = false
        }
      }
      self.reprocess(self.original_mode, token)
    }
  }
}

///|
fn TreeBuilder::in_caption(self : TreeBuilder, token : HtmlToken) -> Unit {
  let close_caption = () => {
    if !self.in_scope("caption", Table) {
      return false
    }
    self.generate_implied_end_tags()
    self.pop_until("caption")
    self.clear_formatting_to_marker()
    self.mode = InTable
    true
  }
  match token {
    EndTag("caption") => close_caption() |> ignore
    StartTag(
      "caption"
      | "col"
      | "colgroup"
      | "tbody"
      | "td"
      | "tfoot"
      | "th"
      | "thead"
      | "tr",
      _,
      _,
    )
    | EndTag("table") => if close_caption() { self.process(token) }
    EndTag(
      "body"
      | "col"
      | "colgroup"
      | "html"
      | "tbody"
      | "td"
      | "tfoot"
      | "th"
      | "thead"
      | "tr",
    ) => ()
    _ => self.in_body(token)
  }
}

///|
fn TreeBuilder::in_column_group(self : TreeBuilder, token : HtmlToken) -> Unit {
  match token {
    Char(c) if is_html_space(c) => self.insert_char(c)
    Comment(node) => self.insert_comment(node)
    Doctype(_, _, _) => ()
    StartTag("html", _, _) => self.in_body(token)
    StartTag("col", attrs, _) => {
      self.insert_html("col", attrs) |> ignore
      self.pop()
    }
    EndTag("colgroup") =>
      if self.current().is_named("colgroup") {
        self.pop()
        self.mode = InTable
      }
    EndTag("col") => ()
    StartTag("template", _, _) | EndTag("template") => self.in_head(token)
    EndOfFile => self.in_body(token)
    _ =>
      if self.current().is_named("colgroup") {
        self.pop()
        self.reprocess(InTable, token)
      }
  }
}

///|
fn TreeBuilder::in_table_body(self : TreeBuilder, token : HtmlToken) -> Unit {
  let context = ["tbody", "tfoot", "thead", "template", "html"]
  match token {
    StartTag("tr", attrs, _) => {
      self.clear_to_context(context)
      self.insert_html("tr", attrs) |> ignore
      self.mode = InRow
    }
    StartTag("th" | "td", _, _) => {
      self.clear_to_context(context)
      self.insert_html("tr", []) |> ignore
      self.reprocess(InRow, token)
    }
    EndTag("tbody" | "tfoot" | "thead" as name) =>
      if self.in_scope(name, Table) {
        self.clear_to_context(context)
        self.pop()
        self.mode = InTable
      }
    StartTag("caption" | "col" | "colgroup" | "tbody" | "tfoot" | "thead", _, _)
    | EndTag("table") =>
      if self.in_scope_any(["tbody", "thead", "tfoot"], Table) {
        self.clear_to_context(context)
        self.pop()
        self.reprocess(InTable, token)
      }
    EndTag(
      "body"
      | "caption"
      | "col"
      | "colgroup"
      | "html"
      | "td"
      | "th"
      | "tr",
    ) => ()
    _ => self.in_table(token)
  }
}

///|
fn TreeBuilder::in_row(self : TreeBuilder, token : HtmlToken) -> Unit {
  let context = ["tr", "template", "html"]
  let close_row = () => {
    if !self.in_scope("tr", Table) {
      return false
    }
    self.clear_to_context(context)
    self.pop()
    self.mode = InTableBody
    true
  }
  match token {
    StartTag("th" | "td" as name, attrs, _) => {
      self.clear_to_context(context)
      self.insert_html(name, attrs) |> ignore
      self.mode = InCell
      self.formatting.push(Marker)
    }
    EndTag("tr") => close_row() |> ignore
    StartTag(
      "caption"
      | "col"
      | "colgroup"
      | "tbody"
      | "tfoot"
      | "thead"
      | "tr",
      _,
      _,
    )
    | EndTag("table") => if close_row() { self.process(token) }
    EndTag("tbody" | "tfoot" | "thead" as name) =>
      if self.in_scope(name, Table) && close_row() {
        self.process(token)
      }
    EndTag("body" | "caption" | "col" | "colgroup" | "html" | "td" | "th") => ()
    _ => self.in_table(token)
  }
}

///|
fn TreeBuilder::in_cell(self : TreeBuilder, token : HtmlToken) -> Unit {
  let close_cell = () => {
    self.generate_implied_end_tags()
    self.pop_until_any(["td", "th"])
    self.clear_formatting_to_marker()
    self.mode = InRow
  }
  match token {
    EndTag("td" | "th" as name) =>
      if self.in_scope(name, Table) {
        self.generate_implied_end_tags()
        self.pop_until(name)
        self.clear_formatting_to_marker()
        self.mode = InRow
      }
    StartTag(
      "caption"
      | "col"
      | "colgroup"
      | "tbody"
      | "td"
      | "tfoot"
      | "th"
      | "thead"
      | "tr",
      _,
      _,
    ) =>
      if self.in_scope_any(["td", "th"], Table) {
        close_cell()
        self.process(token)
      }
    EndTag("body" | "caption" | "col" | "colgroup" | "html") => ()
    EndTag("table" | "tbody" | "tfoot" | "thead" | "tr" as name) =>
      if self.in_scope(name, Table) {
        close_cell()
        self.process(token)
      }
    _ => self.in_body(token)
  }
}

///|
fn TreeBuilder::after_body(self : TreeBuilder, token : HtmlToken) -> Unit {
  match token {
    Char(c) if is_html_space(c) => self.in_body(token)
    Comment(node) => self.html.children.push(node)
    Doctype(_, _, _) => ()
    StartTag("html", _, _) => self.in_body(token)
    EndTag("html") => self.mode = AfterAfterBody
    EndOfFile => ()
    _ => self.reprocess(InBody, token)
  }
}

///|
fn TreeBuilder::after_after_body(self : TreeBuilder, token : HtmlToken) -> Unit {
  match token {
    Comment(_) | Doctype(_, _, _) | EndOfFile => ()
    Char(c) if is_html_space(c) => self.in_body(token)
    StartTag("html", _, _) => self.in_body(token)
    _ => self.reprocess(InBody, token)
  }
}
