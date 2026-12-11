///|
/// Parse a CSS color: hex, `rgb()`/`rgba()`, `hsl()`/`hsla()` or a keyword.
pub fn Channels::parse(color : String) -> Channels raise ColorError {
  if parse_hex(color, color) is Some(c) {
    return c
  }
  if parse_rgb(color) is Some(c) {
    return c
  }
  if parse_hsl(color) is Some(c) {
    return c
  }
  if keywords.get(color.to_lower()) is Some(hex) &&
    parse_hex(hex, hex) is Some(c) {
    return c
  }
  raise Unsupported(color)
}

///|
fn hex_digit(c : Char) -> Int32? {
  match c {
    '0'..<='9' => Some(c.to_int() - '0')
    'a'..<='f' => Some(c.to_int() - 'a' + 10)
    'A'..<='F' => Some(c.to_int() - 'A' + 10)
    _ => None
  }
}

///|
fn hex_pair(hi : Char, lo : Char) -> Double? {
  guard hex_digit(hi) is Some(h) && hex_digit(lo) is Some(l) else {
    return None
  }
  Some((h * 16 + l).to_double())
}

///|
/// `#rgb`, `#rgba`, `#rrggbb` and `#rrggbbaa`.
fn parse_hex(color : StringView, source : String) -> Channels? {
  match color {
    ['#', r, g, b] => {
      guard hex_pair(r, r) is Some(r) &&
        hex_pair(g, g) is Some(g) &&
        hex_pair(b, b) is Some(b) else {
        return None
      }
      Some(Channels::from_rgb(r, g, b, 1.0, source~))
    }
    ['#', r, g, b, a] => {
      guard hex_pair(r, r) is Some(r) &&
        hex_pair(g, g) is Some(g) &&
        hex_pair(b, b) is Some(b) &&
        hex_pair(a, a) is Some(a) else {
        return None
      }
      Some(Channels::from_rgb(r, g, b, a / 255.0, source~))
    }
    ['#', r1, r2, g1, g2, b1, b2] => {
      guard hex_pair(r1, r2) is Some(r) &&
        hex_pair(g1, g2) is Some(g) &&
        hex_pair(b1, b2) is Some(b) else {
        return None
      }
      Some(Channels::from_rgb(r, g, b, 1.0, source~))
    }
    ['#', r1, r2, g1, g2, b1, b2, a1, a2] => {
      guard hex_pair(r1, r2) is Some(r) &&
        hex_pair(g1, g2) is Some(g) &&
        hex_pair(b1, b2) is Some(b) &&
        hex_pair(a1, a2) is Some(a) else {
        return None
      }
      Some(Channels::from_rgb(r, g, b, a / 255.0, source~))
    }
    _ => None
  }
}

///|
/// One numeric argument of a color function, with its unit suffix.
priv struct Argument {
  value : Double
  unit : StringView
}

///|
/// Split the arguments of `name(...)`, which may be separated by commas,
/// whitespace, or (before the alpha) a slash. Returns `None` when the text is
/// not a call to `name1` or `name2`, or when an argument is not a number.
fn parse_function(
  color : StringView,
  name1 : StringView,
  name2 : StringView,
) -> Array[Argument]? {
  guard color.split_once("(") is Some((name, rest)) &&
    rest.strip_suffix(")") is Some(body) &&
    (name.equal_ignore_ascii_case(name1) || name.equal_ignore_ascii_case(name2)) else {
    return None
  }
  let arguments : Array[Argument] = []
  let is_sep = (c : Char) => c is (' ' | '\t' | '\n' | ',' | '/')
  for rest = body {
    let rest = rest.trim_start(chars=" \t\n,/")
    if rest.is_empty() {
      break Some(arguments)
    }
    let (token, next) = match rest.find_by(is_sep) {
      Some(idx) => (rest[:idx], rest[idx:])
      None => (rest, "")
    }
    guard parse_argument(token) is Some(argument) else { return None }
    arguments.push(argument)
    continue next
  }
}

///|
fn parse_argument(text : StringView) -> Argument? {
  let text = match text {
    ['+', .. rest] => rest
    _ => text
  }
  let num = for s = text {
    match s {
      [.., '0'..<='9' | '.'] => break s
      [.. init, _] => continue init
      [] => return None
    }
  }
  let unit = text[num.length():]
  let value = @string.parse_double(num) catch { _ => return None }
  Some({ value, unit, })
}

///|
fn parse_rgb(color : String) -> Channels? {
  guard parse_function(color, "rgba", "rgb") is Some(arguments) else {
    return None
  }
  let (a0, a1, a2, a3) = match arguments {
    [a0, a1, a2] => (a0, a1, a2, None)
    [a0, a1, a2, a3] => (a0, a1, a2, Some(a3))
    _ => return None
  }
  let channel = fn(argument : Argument) -> Double? {
    match argument.unit {
      "" => Some(clamp_rgb(argument.value))
      "%" => Some(clamp_rgb(argument.value * 2.55))
      _ => None
    }
  }
  guard channel(a0) is Some(r) &&
    channel(a1) is Some(g) &&
    channel(a2) is Some(b) else {
    return None
  }
  guard parse_alpha(a3) is Some(a) else { return None }
  Some(Channels::from_rgb(r, g, b, a, source=color))
}

///|
fn parse_alpha(alpha : Argument?) -> Double? {
  match alpha {
    None => Some(1.0)
    Some({ value, unit: "", }) => Some(clamp_alpha(value))
    Some({ value, unit: "%", }) => Some(clamp_alpha(value / 100.0))
    Some(_) => None
  }
}

///|
fn parse_hsl(color : String) -> Channels? {
  guard parse_function(color, "hsla", "hsl") is Some(arguments) else {
    return None
  }
  let (hue, sat, light, alpha) = match arguments {
    [hue, { value: sat, unit: "%", }, { value: light, unit: "%", }] =>
      (hue, sat, light, None)
    [hue, { value: sat, unit: "%", }, { value: light, unit: "%", }, alpha] =>
      (hue, sat, light, Some(alpha))
    _ => return None
  }
  let h = if hue.unit.is_empty() || hue.unit.equal_ignore_ascii_case("deg") {
    clamp_hue(hue.value)
  } else if hue.unit.equal_ignore_ascii_case("grad") {
    clamp_hue(hue.value * 0.9)
  } else if hue.unit.equal_ignore_ascii_case("rad") {
    clamp_hue(hue.value * 180.0 / @math.PI)
  } else if hue.unit.equal_ignore_ascii_case("turn") {
    clamp_hue(hue.value * 360.0)
  } else {
    return None
  }
  guard parse_alpha(alpha) is Some(a) else { return None }
  Some(
    Channels::from_hsl(
      h,
      clamp_percent(sat),
      clamp_percent(light),
      a,
      source=color,
    ),
  )
}
