// DOMPurify 3.4.12 as mermaid 12.2.0 runs it on the text of labels:
// `sanitizeText` of `diagrams/common/common.ts`, with the hooks mermaid
// installs to keep the `target` of links. The markup is parsed as
// `DOMParser` parses it (`html_tokenizer.mbt`, `html_tree.mbt`), the tree
// walked in document order as DOMPurify's node iterator walks it, and the
// body serialized again.

///|
fn name_set(names : Array[String]) -> Map[String, Unit] {
  Map(names.map(name => (name.to_lower(), ())))
}

///|
let purify_html_tags : Array[String] = [
  "a", "abbr", "acronym", "address", "area", "article", "aside", "audio", "b", "bdi",
  "bdo", "big", "blink", "blockquote", "body", "br", "button", "canvas", "caption",
  "center", "cite", "code", "col", "colgroup", "content", "data", "datalist", "dd",
  "decorator", "del", "details", "dfn", "dialog", "dir", "div", "dl", "dt", "element",
  "em", "fieldset", "figcaption", "figure", "font", "footer", "form", "h1", "h2",
  "h3", "h4", "h5", "h6", "head", "header", "hgroup", "hr", "html", "i", "img", "input",
  "ins", "kbd", "label", "legend", "li", "main", "map", "mark", "marquee", "menu",
  "menuitem", "meter", "nav", "nobr", "ol", "optgroup", "option", "output", "p",
  "picture", "pre", "progress", "q", "rp", "rt", "ruby", "s", "samp", "search", "section",
  "select", "shadow", "slot", "small", "source", "spacer", "span", "strike", "strong",
  "style", "sub", "summary", "sup", "table", "tbody", "td", "template", "textarea",
  "tfoot", "th", "thead", "time", "tr", "track", "tt", "u", "ul", "var", "video",
  "wbr",
]

///|
let purify_svg_tags : Array[String] = [
  "svg", "a", "altglyph", "altglyphdef", "altglyphitem", "animatecolor", "animatemotion",
  "animatetransform", "circle", "clippath", "defs", "desc", "ellipse", "enterkeyhint",
  "exportparts", "filter", "font", "g", "glyph", "glyphref", "hkern", "image", "inputmode",
  "line", "lineargradient", "marker", "mask", "metadata", "mpath", "part", "path",
  "pattern", "polygon", "polyline", "radialgradient", "rect", "stop", "style", "switch",
  "symbol", "text", "textpath", "title", "tref", "tspan", "view", "vkern",
]

///|
let purify_svg_filters : Array[String] = [
  "feBlend", "feColorMatrix", "feComponentTransfer", "feComposite", "feConvolveMatrix",
  "feDiffuseLighting", "feDisplacementMap", "feDistantLight", "feDropShadow", "feFlood",
  "feFuncA", "feFuncB", "feFuncG", "feFuncR", "feGaussianBlur", "feImage", "feMerge",
  "feMergeNode", "feMorphology", "feOffset", "fePointLight", "feSpecularLighting",
  "feSpotLight", "feTile", "feTurbulence",
]

///|
let purify_svg_disallowed : Array[String] = [
  "animate", "color-profile", "cursor", "discard", "font-face", "font-face-format",
  "font-face-name", "font-face-src", "font-face-uri", "foreignobject", "hatch", "hatchpath",
  "mesh", "meshgradient", "meshpatch", "meshrow", "missing-glyph", "script", "set",
  "solidcolor", "unknown", "use",
]

///|
let purify_mathml_tags : Array[String] = [
  "math", "menclose", "merror", "mfenced", "mfrac", "mglyph", "mi", "mlabeledtr",
  "mmultiscripts", "mn", "mo", "mover", "mpadded", "mphantom", "mroot", "mrow", "ms",
  "mspace", "msqrt", "mstyle", "msub", "msup", "msubsup", "mtable", "mtd", "mtext",
  "mtr", "munder", "munderover", "mprescripts",
]

///|
let purify_mathml_disallowed : Array[String] = [
  "maction", "maligngroup", "malignmark", "mlongdiv", "mscarries", "mscarry", "msgroup",
  "mstack", "msline", "msrow", "semantics", "annotation", "annotation-xml", "mprescripts",
  "none",
]

///|
/// `ALLOWED_TAGS` by default, with `#text` for `KEEP_CONTENT`.
let purify_allowed_tags : Map[String, Unit] = name_set(
  [
    ..purify_html_tags, ..purify_svg_tags, ..purify_svg_filters, ..purify_mathml_tags,
  ],
)

///|
let purify_all_svg_tags : Map[String, Unit] = name_set(
  [..purify_svg_tags, ..purify_svg_filters, ..purify_svg_disallowed],
)

///|
let purify_all_mathml_tags : Map[String, Unit] = name_set(
  [..purify_mathml_tags, ..purify_mathml_disallowed],
)

///|
/// Elements removed with their content rather than replaced by it.
let purify_forbid_contents : Map[String, Unit] = name_set([
  "annotation-xml", "audio", "colgroup", "desc", "foreignobject", "head", "iframe",
  "math", "mi", "mn", "mo", "ms", "mtext", "noembed", "noframes", "noscript", "plaintext",
  "script", "selectedcontent", "style", "svg", "template", "thead", "title", "video",
  "xmp",
])

///|
let purify_allowed_attributes : Map[String, Unit] = name_set([
  // HTML
  "accept", "action", "align", "alt", "autocapitalize", "autocomplete", "autopictureinpicture",
  "autoplay", "background", "bgcolor", "border", "capture", "cellpadding", "cellspacing",
  "checked", "cite", "class", "clear", "color", "cols", "colspan", "command", "commandfor",
  "controls", "controlslist", "coords", "crossorigin", "datetime", "decoding", "default",
  "dir", "disabled", "disablepictureinpicture", "disableremoteplayback", "download",
  "draggable", "enctype", "enterkeyhint", "exportparts", "face", "for", "headers",
  "height", "hidden", "high", "href", "hreflang", "id", "inert", "inputmode", "integrity",
  "ismap", "kind", "label", "lang", "list", "loading", "loop", "low", "max", "maxlength",
  "media", "method", "min", "minlength", "multiple", "muted", "name", "nonce", "noshade",
  "novalidate", "nowrap", "open", "optimum", "part", "pattern", "placeholder", "playsinline",
  "popover", "popovertarget", "popovertargetaction", "poster", "preload", "pubdate",
  "radiogroup", "readonly", "rel", "required", "rev", "reversed", "role", "rows",
  "rowspan", "spellcheck", "scope", "selected", "shape", "size", "sizes", "slot",
  "span", "srclang", "start", "src", "srcset", "step", "style", "summary", "tabindex",
  "title", "translate", "type", "usemap", "valign", "value", "width", "wrap", "xmlns",
  // SVG
   "accent-height", "accumulate", "additive", "alignment-baseline", "amplitude",
  "ascent", "attributename", "attributetype", "azimuth", "basefrequency", "baseline-shift",
  "begin", "bias", "by", "class", "clip", "clippathunits", "clip-path", "clip-rule",
  "color", "color-interpolation", "color-interpolation-filters", "color-profile",
  "color-rendering", "cx", "cy", "d", "dx", "dy", "diffuseconstant", "direction",
  "display", "divisor", "dominant-baseline", "dur", "edgemode", "elevation", "end",
  "exponent", "fill", "fill-opacity", "fill-rule", "filter", "filterunits", "flood-color",
  "flood-opacity", "font-family", "font-size", "font-size-adjust", "font-stretch",
  "font-style", "font-variant", "font-weight", "fx", "fy", "g1", "g2", "glyph-name",
  "glyphref", "gradientunits", "gradienttransform", "height", "href", "id", "image-rendering",
  "in", "in2", "intercept", "k", "k1", "k2", "k3", "k4", "kerning", "keypoints",
  "keysplines", "keytimes", "lang", "lengthadjust", "letter-spacing", "kernelmatrix",
  "kernelunitlength", "lighting-color", "local", "marker-end", "marker-mid", "marker-start",
  "markerheight", "markerunits", "markerwidth", "maskcontentunits", "maskunits",
  "max", "mask", "mask-type", "media", "method", "mode", "min", "name", "numoctaves",
  "offset", "operator", "opacity", "order", "orient", "orientation", "origin", "overflow",
  "paint-order", "path", "pathlength", "patterncontentunits", "patterntransform",
  "patternunits", "points", "preservealpha", "preserveaspectratio", "primitiveunits",
  "r", "rx", "ry", "radius", "refx", "refy", "repeatcount", "repeatdur", "restart",
  "result", "rotate", "scale", "seed", "shape-rendering", "slope", "specularconstant",
  "specularexponent", "spreadmethod", "startoffset", "stddeviation", "stitchtiles",
  "stop-color", "stop-opacity", "stroke-dasharray", "stroke-dashoffset", "stroke-linecap",
  "stroke-linejoin", "stroke-miterlimit", "stroke-opacity", "stroke", "stroke-width",
  "style", "surfacescale", "systemlanguage", "tabindex", "tablevalues", "targetx",
  "targety", "transform", "transform-origin", "text-anchor", "text-decoration", "text-orientation",
  "text-rendering", "textlength", "type", "u1", "u2", "unicode", "values", "viewbox",
  "visibility", "version", "vert-adv-y", "vert-origin-x", "vert-origin-y", "width",
  "word-spacing", "wrap", "writing-mode", "xchannelselector", "ychannelselector",
  "x", "x1", "x2", "xmlns", "y", "y1", "y2", "z", "zoomandpan",
  // MathML
   "accent", "accentunder", "align", "bevelled", "close", "columnalign", "columnlines",
  "columnspacing", "columnspan", "denomalign", "depth", "dir", "display", "displaystyle",
  "encoding", "fence", "frame", "height", "href", "id", "largeop", "length", "linethickness",
  "lquote", "lspace", "mathbackground", "mathcolor", "mathsize", "mathvariant", "maxsize",
  "minsize", "movablelimits", "notation", "numalign", "open", "rowalign", "rowlines",
  "rowspacing", "rowspan", "rspace", "rquote", "scriptlevel", "scriptminsize", "scriptsizemultiplier",
  "selection", "separator", "separators", "stretchy", "subscriptshift", "supscriptshift",
  "symmetric", "voffset", "width", "xmlns",
  // XML
   "xlink:href", "xml:id", "xlink:title", "xml:space", "xmlns:xlink",
])

///|
/// Attributes whose values are never addresses.
let purify_uri_safe_attributes : Map[String, Unit] = name_set([
  "alt", "class", "for", "id", "label", "name", "pattern", "placeholder", "role",
  "summary", "title", "value", "style", "xmlns",
])

///|
/// Elements whose `src` or `href` may be a `data:` address.
let purify_data_uri_tags : Map[String, Unit] = name_set([
  "audio", "video", "img", "source", "image", "track",
])

///|
/// The names of a form's properties whose shadowing by a control makes
/// DOMPurify drop the form (`_isClobbered`).
let form_clobbering_names : Array[String] = [
  "nodeName", "textContent", "removeChild", "attributes", "removeAttribute", "setAttribute",
  "namespaceURI", "insertBefore", "hasChildNodes", "nodeType", "childNodes",
]

///|
/// `String.prototype.toLowerCase` of a name: of the characters outside
/// ASCII only the Kelvin sign lowercases to an ASCII letter, which is
/// all that matters for the names DOMPurify looks up.
fn purify_lower(name : String) -> String {
  if !name.iter().any(c => c is ('A'..<='Z' | '\u{212a}')) {
    return name
  }
  let out = StringBuilder()
  for c in name {
    out.write_char(if c == '\u{212a}' { 'k' } else { ascii_lower(c) })
  }
  out.to_string()
}

///|
/// The lowercase name DOMPurify gives an element (`nodeName`, lowercased).
fn HElem::purify_tag(self : HElem) -> String {
  purify_lower(self.name)
}

///|
fn clone_node(node : HNode) -> HNode {
  match node {
    El(element) => {
      let copy = HElem::new(element.ns, element.name, element.attrs.copy())
      for child in element.children {
        let child = clone_node(child)
        if child is El(child_element) {
          child_element.parent = Some(copy)
        }
        copy.children.push(child)
      }
      El(copy)
    }
    Txt(text) => {
      let copy = StringBuilder()
      copy.write_string(text.to_string())
      Txt(copy)
    }
    Cmt(data) => Cmt(data)
    Pi(target, data) => Pi(target, data)
  }
}

///|
fn HElem::text_content(self : HElem, out : StringBuilder) -> Unit {
  for child in self.children {
    match child {
      El(element) => element.text_content(out)
      Txt(text) => out.write_string(text.to_string())
      Cmt(_) | Pi(_, _) => ()
    }
  }
}

// Serializing, as `innerHTML` does.

///|
fn purify_escape_text(text : String, out : StringBuilder) -> Unit {
  for c in text {
    match c {
      '&' => out.write_string("&amp;")
      '<' => out.write_string("&lt;")
      '>' => out.write_string("&gt;")
      '\u{a0}' => out.write_string("&nbsp;")
      _ => out.write_char(c)
    }
  }
}

///|
fn HElem::serialize_children(self : HElem, out : StringBuilder) -> Unit {
  let raw = self.ns == Html &&
    self.name
    is ("style"
    | "script"
    | "xmp"
    | "iframe"
    | "noembed"
    | "noframes"
    | "plaintext")
  for child in self.children {
    match child {
      El(element) => element.serialize(out)
      Txt(text) =>
        if raw {
          out.write_string(text.to_string())
        } else {
          purify_escape_text(text.to_string(), out)
        }
      Cmt(data) => {
        out.write_string("<!--")
        out.write_string(data)
        out.write_string("-->")
      }
      Pi(target, data) => {
        out.write_string("<?")
        out.write_string(target)
        out.write_char(' ')
        out.write_string(data)
        out.write_string("?>")
      }
    }
  }
}

///|
fn HElem::serialize(self : HElem, out : StringBuilder) -> Unit {
  out.write_char('<')
  out.write_string(self.name)
  for attribute in self.attrs {
    out.write_char(' ')
    out.write_string(attribute.0)
    out.write_string("=\"")
    escape_attribute(attribute.1, out)
    out.write_char('"')
  }
  out.write_char('>')
  if self.ns == Html &&
    self.name
    is ("area"
    | "base"
    | "basefont"
    | "bgsound"
    | "br"
    | "col"
    | "embed"
    | "frame"
    | "hr"
    | "img"
    | "input"
    | "keygen"
    | "link"
    | "meta"
    | "param"
    | "source"
    | "track"
    | "wbr") {
    return
  }
  self.serialize_children(out)
  out.write_string("</")
  out.write_string(self.name)
  out.write_char('>')
}

///|
/// `/<[/\w!]/`: something that reads as markup. The expression is global,
/// but DOMPurify resets its `lastIndex` before every test.
fn has_markup_probe(text : String) -> Bool {
  let mut after_lt = false
  for c in text {
    if after_lt && c is ('/' | '!' | '_' | 'a'..<='z' | 'A'..<='Z' | '0'..<='9') {
      return true
    }
    after_lt = c == '<'
  }
  false
}

// Attributes.

///|
fn HElem::attr_index(self : HElem, name : String) -> Int32? {
  for i, attribute in self.attrs {
    if attribute.0 == name {
      return Some(i)
    }
  }
  None
}

///|
fn HElem::set_attr(self : HElem, name : String, value : String) -> Unit {
  match self.attr_index(name) {
    Some(i) => self.attrs[i] = (name, value)
    None => self.attrs.push((name, value))
  }
}

///|
fn HElem::remove_attr(self : HElem, name : String) -> Unit {
  if self.attr_index(name) is Some(i) {
    self.attrs.remove(i) |> ignore
  }
}

///|
/// `_removeAttribute`: an `is` attribute is set empty again rather than
/// removed, as removing it does not undo what it did.
fn HElem::purify_remove_attr(self : HElem, name : String) -> Unit {
  self.remove_attr(name)
  if name == "is" {
    self.set_attr(name, "")
  }
}

///|
/// `ATTR_WHITESPACE`, which DOMPurify strips from a value before it tests
/// it as an address.
fn is_attribute_whitespace(c : Char) -> Bool {
  let code = c.to_int()
  code <= 0x20 ||
  code == 0xA0 ||
  code == 0x1680 ||
  code == 0x180E ||
  (code >= 0x2000 && code <= 0x2029) ||
  code == 0x205F ||
  code == 0x3000
}

///|
/// `IS_ALLOWED_URI`, tested against the value without white space: no
/// scheme, or a well-known one.
fn purify_allowed_uri(value : String) -> Bool {
  let chars = value.iter().filter(c => !is_attribute_whitespace(c)).collect()
  guard chars is [first, ..] else { return false }
  if !is_ascii_alpha(first) {
    return true
  }
  let mut i = 0
  while i < chars.length() &&
        (is_ascii_alpha(chars[i]) || chars[i] is ('+' | '.' | '-')) {
    i += 1
  }
  if i == chars.length() || chars[i] != ':' {
    return true
  }
  ascii_lowercase(String::from_array(chars[:i]))
  is ("ftp"
  | "ftps"
  | "http"
  | "https"
  | "mailto"
  | "tel"
  | "callto"
  | "sms"
  | "cid"
  | "xmpp"
  | "matrix")
}

///|
/// `DATA_ATTR`: `/^data-[\-\w.·-￿]+$/`.
fn is_data_attribute(name : String) -> Bool {
  guard name.strip_prefix("data-") is Some(rest) && !rest.is_empty() else {
    return false
  }
  rest
  .iter()
  .all(c => {
    c is ('-' | '_' | '.' | 'a'..<='z' | 'A'..<='Z' | '0'..<='9') ||
    c.to_int() >= 0xB7
  })
}

///|
/// `ARIA_ATTR`: `/^aria-[\-\w]+$/`.
fn is_aria_attribute(name : String) -> Bool {
  guard name.strip_prefix("aria-") is Some(rest) && !rest.is_empty() else {
    return false
  }
  rest.iter().all(c => c is ('-' | '_' | 'a'..<='z' | 'A'..<='Z' | '0'..<='9'))
}

///|
/// `_isValidAttribute` under the default configuration.
fn purify_valid_attribute(tag : String, name : String, value : String) -> Bool {
  if name == "patchsrc" {
    return false
  }
  if name == "for" && !(tag is ("label" | "output")) {
    return false
  }
  if name is ("id" | "name") && is_clobbering_name(value) {
    return false
  }
  if is_data_attribute(name) || is_aria_attribute(name) {
    return true
  }
  if !purify_allowed_attributes.contains(name) {
    return false
  }
  if purify_uri_safe_attributes.contains(name) || purify_allowed_uri(value) {
    return true
  }
  if name is ("src" | "xlink:href" | "href") &&
    tag != "script" &&
    value.has_prefix("data:") &&
    purify_data_uri_tags.contains(tag) {
    return true
  }
  value == ""
}

///|
let temporary_target : String = "data-temp-href-target"

///|
/// `_sanitizeAttributes`, with mermaid's hooks around it: a link's
/// `target` is kept, and `_blank` gets `rel="noopener"`.
fn HElem::purify_attributes(self : HElem) -> Unit {
  let tag = self.purify_tag()
  let link = self.ns == Html && self.name == "a"
  if link && self.attr_index("target") is Some(i) {
    self.set_attr(temporary_target, self.attrs[i].1)
  }
  let mut l = self.attrs.length()
  while l > 0 {
    l -= 1
    guard l < self.attrs.length() else { continue }
    let (name, initial) = self.attrs[l]
    let lower = purify_lower(name)
    let value = if name == "value" { initial } else { @js.trim(initial) }
    if !is_safe_for_xml(value) ||
      (lower == "attributename" && value.contains("href")) ||
      !purify_valid_attribute(tag, lower, value) {
      self.purify_remove_attr(name)
      continue
    }
    if value != initial {
      self.set_attr(name, value)
    }
  }
  if link && self.attr_index(temporary_target) is Some(i) {
    self.set_attr("target", self.attrs[i].1)
    self.remove_attr(temporary_target)
    if self.attr_index("target") is Some(i) && self.attrs[i].1 == "_blank" {
      self.set_attr("rel", "noopener")
    }
  }
}

// Elements.

///|
/// `_checkValidNamespace`: an element is where its namespace may be.
fn purify_valid_namespace(element : HElem, parent : HElem) -> Bool {
  let tag = element.purify_tag()
  let parent_tag = parent.purify_tag()
  let mathml_text = parent_tag is ("mi" | "mo" | "mn" | "ms" | "mtext")
  match element.ns {
    Svg =>
      match parent.ns {
        Html => tag == "svg"
        MathMl =>
          tag == "svg" && (parent_tag == "annotation-xml" || mathml_text)
        Svg => purify_all_svg_tags.contains(tag)
      }
    MathMl =>
      match parent.ns {
        Html => tag == "math"
        Svg => tag == "math" && parent_tag == "annotation-xml"
        MathMl => purify_all_mathml_tags.contains(tag)
      }
    Html => {
      if parent.ns == Svg && parent_tag != "annotation-xml" {
        return false
      }
      if parent.ns == MathMl && !mathml_text {
        return false
      }
      !purify_all_mathml_tags.contains(tag) &&
      (
        tag is ("title" | "style" | "font" | "a" | "script") ||
        !purify_all_svg_tags.contains(tag)
      )
    }
  }
}

///|
fn HElem::any_descendant(self : HElem, pred : (HElem) -> Bool) -> Bool {
  for child in self.children {
    if child is El(element) && (pred(element) || element.any_descendant(pred)) {
      return true
    }
  }
  false
}

///|
priv enum PurifyOutcome {
  Kept
  Removed
}

///|
/// `_sanitizeElements` for a child of `parent`, at `index`.
fn purify_node(
  parent : HElem,
  index : Int32,
  forbid_style : Bool,
) -> PurifyOutcome raise SanitizeError {
  let node = parent.children[index]
  let remove = () => {
    parent.children.remove(index) |> ignore
    Removed
  }
  guard node is El(element) else {
    // Text is kept; comments are not allowed.
    return if node is Txt(_) { Kept } else { remove() }
  }
  if element.is_named("form") &&
    element.any_descendant(control => {
      control.attrs
      .iter()
      .any(a => a.0 is ("id" | "name") && form_clobbering_names.contains(a.1))
    }) {
    raise Unmodelled("a form whose properties a control shadows")
  }
  let tag = element.purify_tag()
  // `_isUnsafeNode`: text that reads as markup where it is written out
  // as it is, or beside a comment.
  if !element.children.is_empty() &&
    !element.children.iter().any(child => child is El(_)) {
    let text = StringBuilder()
    element.text_content(text)
    let inner = StringBuilder()
    element.serialize_children(inner)
    if has_markup_probe(text.to_string()) && has_markup_probe(inner.to_string()) {
      return remove()
    }
  }
  if (forbid_style && tag == "style") || !purify_allowed_tags.contains(tag) {
    parent.children.remove(index) |> ignore
    if !purify_forbid_contents.contains(tag) {
      // The content takes the element's place.
      for i, child in element.children {
        let copy = clone_node(child)
        if copy is El(copy_element) {
          copy_element.parent = Some(parent)
        }
        parent.children.insert(index + i, copy)
      }
    }
    return Removed
  }
  if !purify_valid_namespace(element, parent) {
    return remove()
  }
  element.purify_attributes()
  Kept
}

///|
/// The walk of DOMPurify's node iterator below `parent`: a removed node's
/// place is taken by its next sibling, or by the content it leaves.
fn purify_children(
  parent : HElem,
  forbid_style : Bool,
) -> Unit raise SanitizeError {
  let mut i = 0
  while i < parent.children.length() {
    match purify_node(parent, i, forbid_style) {
      Removed => ()
      Kept => {
        if parent.children[i] is El(element) {
          purify_children(element, forbid_style)
        }
        i += 1
      }
    }
  }
}

///|
/// `DOMPurify.sanitize(dirty)`, with `FORBID_TAGS: ['style']` when
/// `forbid_style`, and mermaid's hooks installed. Raises `Unmodelled` for
/// markup whose parse is not modelled (`<template>`, `<select>`, legacy
/// DOCTYPEs) and for forms that controls clobber.
pub fn purify(
  dirty : String,
  forbid_style~ : Bool = false,
) -> String raise SanitizeError {
  if !dirty.contains("<") {
    return dirty
  }
  let leading = StringBuilder()
  for c in dirty {
    guard c is ('\r' | '\n' | '\t' | ' ') else { break }
    leading.write_char(c)
  }
  guard parse_html_document(dirty, fast_path_parses(dirty, "body"))
    is Some(body) else {
    return ""
  }
  if !leading.is_empty() {
    body.children.insert(0, Txt(leading))
  }
  purify_children(body, forbid_style)
  let out = StringBuilder()
  body.serialize_children(out)
  out.to_string()
}

///|
/// mermaid's `lineBreakRegex`, `/<\/?br\s*\/?>/gi`, replaced by `with`.
fn replace_line_break_tags(text : String, replacement : String) -> String {
  let chars = text.to_array()
  let n = chars.length()
  let out = StringBuilder()
  let mut i = 0
  while i < n {
    if chars[i] == '<' {
      let mut j = i + 1
      if j < n && chars[j] == '/' {
        j += 1
      }
      if j + 1 < n && chars[j] is ('b' | 'B') && chars[j + 1] is ('r' | 'R') {
        j += 2
        while j < n && @js.is_space(chars[j]) {
          j += 1
        }
        if j < n && chars[j] == '/' {
          j += 1
        }
        if j < n && chars[j] == '>' {
          out.write_string(replacement)
          i = j + 1
          continue
        }
      }
    }
    out.write_char(chars[i])
    i += 1
  }
  out.to_string()
}

///|
/// mermaid's `sanitizeMore`: under the levels that remove scripts
/// (`strict`, the default, `antiscript`, `sandbox`) HTML labels go through
/// DOMPurify; under any level but `loose` they are escaped instead.
/// `security_level` is `None` where the configuration has none.
pub fn sanitize_more(
  text : String,
  security_level~ : String?,
  html_labels~ : Bool,
) -> String raise SanitizeError {
  guard html_labels else { return text }
  match security_level {
    Some("antiscript" | "strict" | "sandbox") => purify(text)
    Some("loose") => text
    _ =>
      replace_line_break_tags(text, "#br#")
      .replace_all(old="<", new="&lt;")
      .replace_all(old=">", new="&gt;")
      .replace_all(old="=", new="&equals;")
      .replace_all(old="#br#", new="<br/>")
  }
}

///|
/// mermaid's `sanitizeText` without a `dompurifyConfig`: `sanitizeMore`,
/// then DOMPurify without `<style>`.
pub fn sanitize_label_text(
  text : String,
  security_level~ : String?,
  html_labels~ : Bool,
) -> String raise SanitizeError {
  if text == "" {
    return text
  }
  purify(sanitize_more(text, security_level~, html_labels~), forbid_style=true)
}
