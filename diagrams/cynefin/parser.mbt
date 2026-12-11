///|
/// A feature the port does not reproduce exactly.
#derive(Eq, Debug)
pub(all) suberror Unsupported {
  Unsupported(String)
}

///|
/// ECMAScript `\s` characters (must stay in sync with the regex literals below).
const JS_WS_CHARS : String = "\t\n\u{0b}\u{0c}\r \u{a0}\u{1680}\u{2000}\u{2001}\u{2002}\u{2003}\u{2004}\u{2005}\u{2006}\u{2007}\u{2008}\u{2009}\u{200a}\u{2028}\u{2029}\u{202f}\u{205f}\u{3000}\u{feff}"

///|
let blank_runs : @string.Regex = re"[\t ]{2,}"

///|
/// The common value converter reads title and accessibility tokens again
/// with its own patterns.
let title_pattern : @string.Regex = re"title([\t ][^\n\r]*|)"

///|
let acc_title_pattern : @string.Regex = re"accTitle[\t ]*:([^\n\r]*)"

///|
// Explicit JS `\s` class (`[\t\n\v\f\r \u00a0...]`) is used because core Regex
// does not provide `\s`.
let acc_descr_pattern : @string.Regex = re"accDescr(?:[\t ]*:([^\n\r]*)|[\t\n\v\f\r \u00a0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000\ufeff]*[{]([^}]*)[}])"

///|
// Equivalent to JS `/^\s*/gm` (matching non-empty whitespace runs).
let multiline_leading_ws : @string.Regex = re"(^|[\n\r\u2028\u2029])[\t\n\v\f\r \u00a0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000\ufeff]+"

///|
// Equivalent to JS `/\s+$/gm`.
let multiline_trailing_ws : @string.Regex = re"[\t\n\v\f\r \u00a0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000\ufeff]+($|[\n\r\u2028\u2029])"

///|
let blank_lines : @string.Regex = re"[\n\r]{2,}"

///|
/// The value of a TITLE, ACC_TITLE or ACC_DESCR token: one line, trimmed
/// and with runs of blanks collapsed, or the lines of a `{ ... }` block
/// without their indentation and blank lines.
fn metadata_value(pattern : @string.Regex, token : String) -> String {
  guard pattern.execute(token) is Some(found) else { return "" }
  if found.group(1) is Some(line) {
    return blank_runs
      .replace_by(line.trim(chars=JS_WS_CHARS), _ => " ")
      .to_owned()
  }
  guard found.group(2) is Some(block) else { return "" }
  let block = multiline_leading_ws.replace_by(block, m => {
    m.group(1).unwrap_or("")
  })
  let block = multiline_trailing_ws.replace_by(block, m => {
    m.group(1).unwrap_or("")
  })
  let block = blank_runs.replace_by(block, _ => " ")
  blank_lines.replace_by(block, _ => "\n").to_owned()
}

///|
fn sanitized(text : String) -> String raise Unsupported {
  @journeycommon.sanitize_text(text) catch {
    @journeycommon.SanitizeError(message) => raise Unsupported(message)
  }
}

///|
/// Parse a Cynefin diagram:
///
/// ```text
/// Cynefin: NEWLINE* ("cynefin-beta" | "cynefin-beta:") NEWLINE*
///          ((ACC_DESCR | ACC_TITLE | TITLE) EOL
///           | DomainBlock | Transition | NEWLINE)*
/// DomainBlock: DOMAIN_NAME NEWLINE* (STRING NEWLINE*)*
/// Transition: DOMAIN_NAME "-->" DOMAIN_NAME (":" STRING)? EOL
/// ```
pub fn parse(source : String) -> Cynefin raise {
  let tokens = @langium.TokenStream::new(
    @langium.tokenize(source, token_types),
    source.length(),
  )
  let diagram = Cynefin::new()
  let skip_newlines = () => {
    while tokens.accept("NEWLINE") is Some(_) {

    }
  }
  // EOL: one or more line breaks, or the end of the text.
  let end_of_line = () => {
    if tokens.at("EOF") {
      return
    }
    tokens.expect("NEWLINE") |> ignore
    skip_newlines()
  }
  skip_newlines()
  if tokens.accept("cynefin-beta:") is None {
    tokens.expect("cynefin-beta") |> ignore
  }
  while !tokens.at("EOF") {
    if tokens.accept("NEWLINE") is Some(_) {
      continue
    }
    if tokens.accept("ACC_DESCR") is Some(token) {
      let value = metadata_value(acc_descr_pattern, token.text)
      if value != "" {
        diagram.acc_description = @journeycommon.acc_description(value) catch {
          @journeycommon.SanitizeError(message) => raise Unsupported(message)
        }
      }
      end_of_line()
    } else if tokens.accept("ACC_TITLE") is Some(token) {
      let value = metadata_value(acc_title_pattern, token.text)
      if value != "" {
        diagram.acc_title = @journeycommon.acc_title(value) catch {
          @journeycommon.SanitizeError(message) => raise Unsupported(message)
        }
      }
      end_of_line()
    } else if tokens.accept("TITLE") is Some(token) {
      let value = metadata_value(title_pattern, token.text)
      if value != "" {
        diagram.title = sanitized(value)
      }
      end_of_line()
    } else if tokens.accept("DOMAIN_NAME") is Some(from) {
      if tokens.accept("-->") is Some(_) {
        let to = tokens.expect("DOMAIN_NAME")
        let label = if tokens.accept(":") is Some(_) {
          Some(unquote(tokens.expect("STRING").text))
        } else {
          None
        }
        end_of_line()
        diagram.add_transition(from.text, to.text, label)
      } else {
        skip_newlines()
        let items = []
        while tokens.accept("STRING") is Some(item) {
          items.push(unquote(item.text))
          skip_newlines()
        }
        diagram.domains[from.text] = items
      }
    } else {
      tokens.fail("Expecting a domain, a transition or a title")
    }
  }
  diagram
}
