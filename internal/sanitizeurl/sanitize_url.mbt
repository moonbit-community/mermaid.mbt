// `@braintree/sanitize-url` 7.1.2, which mermaid's `formatUrl` (flowchart
// click links, class diagram links) and the links of sequence diagram actors
// go through outside the loose security level.

///|
/// A link address whose normalization by the browser's URL parser the port
/// does not reproduce: internationalized host names, credentials, IPv6 and
/// unusual IPv4 spellings; also character references that make a lone
/// surrogate or name a number beyond 2^53 in binary, octal or hex.
#derive(Eq, Debug)
pub(all) suberror Unsupported {
  Unsupported(String)
}

///|
/// `String.prototype.trim`.
fn js_trim(text : StringView) -> String {
  text
  .trim(
    chars=" \t\n\u{0b}\u{0c}\r\u{a0}\u{1680}\u{2000}\u{2001}\u{2002}\u{2003}\u{2004}\u{2005}\u{2006}\u{2007}\u{2008}\u{2009}\u{200a}\u{2028}\u{2029}\u{202f}\u{205f}\u{3000}\u{feff}",
  )
  .to_owned()
}

///|
/// What a link that must not be followed becomes.
pub const BLANK_URL : String = "about:blank"

///|
/// `decodeURIComponent`, or the text itself where that would throw.
fn decode_uri(text : String) -> String {
  guard text.contains("%") else { return text }
  let chars = text.to_array()
  let out = StringBuilder()
  let hex = (c : Char) => {
    match c {
      '0'..<='9' => Some(c.to_int() - '0'.to_int())
      'a'..<='f' => Some(c.to_int() - 'a'.to_int() + 10)
      'A'..<='F' => Some(c.to_int() - 'A'.to_int() + 10)
      _ => None
    }
  }
  // The byte a `%XX` escape at `i` stands for.
  let byte_at = (i : Int32) => {
    guard i + 2 < chars.length() && chars[i] == '%' else { return None }
    match (hex(chars[i + 1]), hex(chars[i + 2])) {
      (Some(high), Some(low)) => Some(high * 16 + low)
      _ => None
    }
  }
  let mut i = 0
  while i < chars.length() {
    if chars[i] != '%' {
      out.write_char(chars[i])
      i += 1
      continue
    }
    guard byte_at(i) is Some(first) else { return text }
    // One UTF-8 sequence: the lead byte tells its length.
    let (length, lead, least) = if first < 0x80 {
      (1, first, 0)
    } else if first >= 0xC2 && first < 0xE0 {
      (2, first & 0x1F, 0x80)
    } else if first >= 0xE0 && first < 0xF0 {
      (3, first & 0x0F, 0x800)
    } else if first >= 0xF0 && first < 0xF5 {
      (4, first & 0x07, 0x10000)
    } else {
      return text
    }
    let mut code = lead
    for k in 1..<length {
      guard byte_at(i + 3 * k) is Some(next) && (next & 0xC0) == 0x80 else {
        return text
      }
      code = code * 64 + (next & 0x3F)
    }
    guard code >= least &&
      code <= 0x10FFFF &&
      !(code >= 0xD800 && code <= 0xDFFF) else {
      return text
    }
    out.write_char(Int32::unsafe_to_char(code))
    i += 3 * length
  }
  out.to_string()
}

///|
/// The characters a URL component is percent-encoded for, on top of
/// controls and everything outside ASCII.
fn percent_encode(text : StringView, reserved : String) -> String {
  let out = StringBuilder()
  let digits = "0123456789ABCDEF"
  let byte = (value : Int32) => {
    out.write_char('%')
    out.write_char(digits.get_char(value / 16).unwrap_or('0'))
    out.write_char(digits.get_char(value % 16).unwrap_or('0'))
  }
  for c in text {
    let code = c.to_int()
    if code > 0x20 && code < 0x7F && !reserved.contains_char(c) {
      out.write_char(c)
    } else if code < 0x80 {
      byte(code)
    } else if code < 0x800 {
      byte(0xC0 | (code >> 6))
      byte(0x80 | (code & 0x3F))
    } else if code < 0x10000 {
      byte(0xE0 | (code >> 12))
      byte(0x80 | ((code >> 6) & 0x3F))
      byte(0x80 | (code & 0x3F))
    } else {
      byte(0xF0 | (code >> 18))
      byte(0x80 | ((code >> 12) & 0x3F))
      byte(0x80 | ((code >> 6) & 0x3F))
      byte(0x80 | (code & 0x3F))
    }
  }
  out.to_string()
}

///|
const PATH_RESERVED : String = "\"#<>?`{}|^"

///|
const QUERY_RESERVED : String = "\"#<>'"

///|
const FRAGMENT_RESERVED : String = "\"<>`"

///|
fn is_decimal(s : StringView) -> Bool {
  !s.is_empty() && s.all(c => c is ('0'..<='9'))
}

///|
/// `new URL(url).toString()` for an `http:` or `https:` address without a
/// port or credentials, which is all that reaches here: the address has
/// exactly one colon. `None` when the browser cannot parse it.
fn normalize_http_url(url : StringView) -> String? raise Unsupported {
  guard url.split_once(":") is Some((scheme, rest)) else { return None }
  let scheme = scheme.to_lower()
  // Any number of slashes introduces the host.
  let rest = rest.trim_start(chars="/")
  let host_end = rest
    .find_by(c => c is ('/' | '?' | '#'))
    .unwrap_or(rest.length())
  let host = decode_uri(rest[:host_end].to_owned()).to_lower()
  let after_host = rest[host_end:]
  guard !host.is_empty() else { return None }
  for c in host {
    match c {
      // Internationalized names, credentials and IPv6 literals.
      '@' | '[' | '\u{80}'..<='\u{10ffff}' =>
        raise Unsupported("Unsupported link address: \{url}")
      '\u{00}'..<=' '
      | '#'
      | '/'
      | ':'
      | '<'
      | '>'
      | '?'
      | '\\'
      | ']'
      | '^'
      | '|'
      | '%'
      | '\u{7f}' =>
        // Forbidden domain code points; a colon or a delete can only come from
        // a percent escape here.
        return None
      _ => ()
    }
  }
  // A host ending in a number is an IPv4 address, in any of its spellings.
  let labels = host.split(".").collect()
  let last = match labels {
    [.., second, ""] => second
    [.., only] => only
    [] => ""
  }
  if is_decimal(last) || last.has_prefix("0x") {
    let plain = labels.length() == 4 &&
      labels.all(label => {
        is_decimal(label) &&
        (label == "0" || !label.has_prefix("0")) &&
        label.length() <= 3 &&
        (@string.parse_int(label) catch { _ => 256 }) < 256
      })
    guard plain else { raise Unsupported("Unsupported link address: \{url}") }
  }
  let path_end = after_host
    .find_by(c => c is ('?' | '#'))
    .unwrap_or(after_host.length())
  let segments : Array[String] = []
  match after_host[:path_end] {
    ['/', .. path] => {
      let raw_segments = path.split("/").collect()
      let last_index = raw_segments.length() - 1
      for index, segment in raw_segments {
        let is_last = index == last_index
        if segment == ".." ||
          segment.equal_ignore_ascii_case(".%2e") ||
          segment.equal_ignore_ascii_case("%2e.") ||
          segment.equal_ignore_ascii_case("%2e%2e") {
          ignore(segments.pop())
          if is_last {
            segments.push("")
          }
        } else if segment == "." || segment.equal_ignore_ascii_case("%2e") {
          if is_last {
            segments.push("")
          }
        } else {
          segments.push(percent_encode(segment, PATH_RESERVED))
        }
      }
    }
    _ => ()
  }
  let (query, fragment) = match after_host[path_end:] {
    ['?', .. after_q] =>
      match after_q.split_once("#") {
        Some((q, f)) => (Some(q), Some(f))
        None => (Some(after_q), None)
      }
    ['#', .. f] => (None, Some(f))
    _ => (None, None)
  }
  let query_str = match query {
    Some(q) => "?\{percent_encode(q, QUERY_RESERVED)}"
    None => ""
  }
  let frag_str = match fragment {
    Some(f) => "#\{percent_encode(f, FRAGMENT_RESERVED)}"
    None => ""
  }
  Some("\{scheme}://\{host}/\{segments.join("/")}\{query_str}\{frag_str}")
}

///|
/// `String.fromCharCode(reference)`: the code unit of the number a `\w+`
/// reference stands for (`Number` reads decimal with an exponent, `0b`,
/// `0o` and `0x` integers and `Infinity`; anything else is `NaN`, hence 0),
/// wrapped to 16 bits. `None` for a binary, octal or hex number beyond 2^53,
/// whose rounding is not ported.
fn char_code(reference : StringView) -> Int32? {
  // The value of a digit; 36 for the underscore, which no radix takes.
  let digit = (c : Char) => {
    match c {
      '0'..<='9' => c.to_int() - '0'.to_int()
      'a'..<='z' => c.to_int() - 'a'.to_int() + 10
      'A'..<='Z' => c.to_int() - 'A'.to_int() + 10
      _ => 36
    }
  }
  let prefix : (Int32, StringView)? = match reference {
    ['0', 'b' | 'B', .. rest] => Some((2, rest))
    ['0', 'o' | 'O', .. rest] => Some((8, rest))
    ['0', 'x' | 'X', .. rest] => Some((16, rest))
    _ => None
  }
  let value = match prefix {
    Some((radix, digits)) if !digits.is_empty() &&
      digits.all(c => digit(c) < radix) =>
      match (Some(@string.parse_uint64(digits, radix~)) catch { _ => None }) {
        Some(v) if v <= 1UL << 53 => v.to_double()
        _ => return None
      }
    _ => {
      let decimal = match reference.find_by(c => c is ('e' | 'E')) {
        Some(idx) =>
          is_decimal(reference[:idx]) && is_decimal(reference[idx + 1:])
        None => is_decimal(reference)
      }
      if decimal {
        @string.parse_double(reference) catch {
          _ => 0.0
        }
      } else {
        0.0
      }
    }
  }
  // `ToUint16`; `Infinity` and `NaN` give 0.
  guard !value.is_inf() else { return Some(0) }
  Some((value % 65536.0).to_int())
}

///|
let control_re : @jsregex.Regex = try! @jsregex.Regex::compile(
  "[\\u0000-\\u001F\\u007F-\\u009F\\u2000-\\u200D\\uFEFF]",
  flags="gim",
)

///|
let entity_re : @jsregex.Regex = try! @jsregex.Regex::compile(
  "&#(\\w+)(^\\w|;)?",
  flags="g",
)

///|
let control_entity_re : @jsregex.Regex = try! @jsregex.Regex::compile(
  "&(newline|tab);",
  flags="gi",
)

///|
let escaped_space_re : @jsregex.Regex = try! @jsregex.Regex::compile(
  "(\\\\|%5[cC])((%(6[eE]|72|74))|[nrt])",
  flags="g",
)

///|
let scheme_re : @jsregex.Regex = try! @jsregex.Regex::compile(
  "^.+(:|&colon;)",
  flags="im",
)

///|
let scripting_re : @jsregex.Regex = try! @jsregex.Regex::compile(
  "^([^\\w]*)(javascript|data|vbscript)",
  flags="im",
)

///|
/// What `sanitizeUrl` makes of a link: encodings that could hide a scheme
/// are undone, scripting schemes are replaced by a blank page, and a plain
/// web address comes back as the browser's URL parser spells it.
pub fn sanitize_url(url : String) -> String raise Unsupported {
  if url.is_empty() {
    return BLANK_URL
  }
  let mut decoded = decode_uri(js_trim(url))
  while true {
    decoded = control_re.replace_all(decoded, _ => "")
    let mut unported = false
    decoded = entity_re.replace_all(decoded, found => {
      // `String.fromCharCode` of the reference, read as a number.
      match char_code(found.group(1).unwrap_or("")).bind(Int32::to_char) {
        Some(c) => c.to_string()
        None => {
          unported = true
          ""
        }
      }
    })
    if unported {
      raise Unsupported("Unsupported character reference in link: \{url}")
    }
    decoded = control_entity_re.replace_all(decoded, _ => "")
    decoded = control_re.replace_all(decoded, _ => "")
    decoded = escaped_space_re.replace_all(decoded, _ => "")
    decoded = decode_uri(js_trim(decoded))
    if !(control_re.matches(decoded) ||
      entity_re.matches(decoded) ||
      control_entity_re.matches(decoded) ||
      escaped_space_re.matches(decoded)) {
      break
    }
  }
  if decoded.is_empty() {
    return BLANK_URL
  }
  if decoded is ['.' | '/', ..] {
    return decoded
  }
  // The scheme is everything up to the last colon of the first line.
  guard scheme_re.exec(decoded) is Some(found) else { return decoded }
  let scheme = js_trim(found.text().to_lower())
  if scripting_re.matches(scheme) {
    return BLANK_URL
  }
  let back_sanitized = decoded.replace_all(old="\\", new="/")
  match scheme {
    // Only single-colon `http:` / `https:` links are normalized; `mailto:` and
    // schemes containing `://` (multiple colons) pass through as-is.
    "http:" | "https:" =>
      normalize_http_url(back_sanitized).unwrap_or(BLANK_URL)
    _ => back_sanitized
  }
}
