// The customParseFormat plugin: `dayjs(text, format, true)`.
//
// Its parser is lenient in surprising ways — literal parts of the format
// are skipped by length without being compared, values are searched for
// rather than expected in place — and the strict mode makes up for it by
// formatting the result and comparing it with the input. Both halves are
// ported as they are.

///|
/// What the token parsers collect.
priv struct Parts {
  mut year : Double?
  mut month : Double?
  /// The day; the flag is its JavaScript truthiness (an ordinal that is
  /// not a proper one leaves a string, and "0" is truthy).
  mut day : (Double, Bool)?
  mut hours : Double?
  mut minutes : Double?
  mut seconds : Double?
  mut milliseconds : Double?
  /// The UTC offset in minutes, sign reversed, as the plugin keeps it.
  mut zone_offset : Double?
  mut week : Double?
  mut afternoon : Bool?
}

///|
/// One piece of a compiled format: literal text of a given length, or a
/// token with the pattern that finds its value.
priv enum Piece {
  Literal(Int32)
  Token(String, @jsregex.Regex)
}

///|
let locale_formats : @jsregex.Regex = regex(
  "(\\[[^\\]]+])|(LTS?|l{1,4}|L{1,4})",
)

///|
let format_pieces : @jsregex.Regex = regex(
  "(\\[[^[]*\\])|([-_:/.,()\\s]+)|(A|a|Q|YYYY|YY?|ww?|MM?M?M?|Do|DD?|hh?|HH?|mm?|ss?|S{1,3}|z|ZZ?)",
)

///|
let match_1 : @jsregex.Regex = regex("\\d")

///|
let match_2 : @jsregex.Regex = regex("\\d\\d")

///|
let match_3 : @jsregex.Regex = regex("\\d{3}")

///|
let match_4 : @jsregex.Regex = regex("\\d{4}")

///|
let match_1_to_2 : @jsregex.Regex = regex("\\d\\d?")

///|
let match_signed : @jsregex.Regex = regex("[+-]?\\d+")

///|
let match_word : @jsregex.Regex = regex("\\d*[^-_:/,()\\s\\d]+")

///|
let match_offset : @jsregex.Regex = regex("[+-]\\d\\d:?(\\d\\d)?|Z")

///|
let digits : @jsregex.Regex = regex("\\d+")

///|
/// The pattern that finds a token's value, if the token is one the plugin
/// parses.
fn token_pattern(token : String) -> @jsregex.Regex? {
  match token {
    "A" | "a" | "Do" | "MMM" | "MMMM" => Some(match_word)
    "Q" | "S" => Some(match_1)
    "SS" | "DD" | "ww" | "MM" | "YY" => Some(match_2)
    "SSS" => Some(match_3)
    "s" | "ss" | "m" | "mm" | "H" | "h" | "HH" | "hh" | "D" | "w" | "M" =>
      Some(match_1_to_2)
    "Y" => Some(match_signed)
    "YYYY" => Some(match_4)
    "Z" | "ZZ" => Some(match_offset)
    _ => None
  }
}

///|
/// Parse a pre-validated string of digits (with an optional sign) as a number.
fn to_number(text : StringView) -> Double {
  @string.parse_double(text) catch {
    _ => @double.not_a_number
  }
}

///|
/// Parse a `[+-]\d\d:?(\d\d)?|Z` UTC offset into sign-reversed minutes.
fn parse_zone_offset(found : StringView) -> Double {
  match found {
    "Z" => 0.0
    [sign, .. rest] if rest.length() >= 2 => {
      let hours = to_number(rest[:2])
      let mins_part = rest[2:].strip_prefix(":").unwrap_or(rest[2:])
      let mins = if mins_part.length() == 2 {
        to_number(mins_part)
      } else {
        0.0
      }
      let minutes = 60.0 * hours + mins
      if minutes == 0.0 {
        0.0
      } else if sign == '+' {
        -minutes
      } else {
        minutes
      }
    }
    _ => 0.0
  }
}

///|
/// Store the value a token's pattern found. `None` stands for the
/// exception upstream throws on an unknown month name.
fn Parts::store(self : Parts, token : String, found : String) -> Unit? {
  match token {
    "A" => self.afternoon = Some(found == "PM")
    "a" => self.afternoon = Some(found == "pm")
    "Q" => self.month = Some(3.0 * (to_number(found) - 1.0) + 1.0)
    "S" => self.milliseconds = Some(100.0 * to_number(found))
    "SS" => self.milliseconds = Some(10.0 * to_number(found))
    "SSS" => self.milliseconds = Some(to_number(found))
    "s" | "ss" => self.seconds = Some(to_number(found))
    "m" | "mm" => self.minutes = Some(to_number(found))
    "H" | "h" | "HH" | "hh" => self.hours = Some(to_number(found))
    "D" | "DD" => {
      let day = to_number(found)
      self.day = Some((day, day != 0.0))
    }
    "Do" => {
      // `match_word` captures leading digits before non-digit text, so the
      // leading digits already match any valid ordinal (`1st`..`31st`) as well
      // as fallback ordinals, and any parsed ordinal is truthy.
      guard digits.exec(found) is Some(number) else { return None }
      self.day = Some((to_number(number.text()), true))
    }
    "w" | "ww" => self.week = Some(to_number(found))
    "M" | "MM" => self.month = Some(to_number(found))
    "MMM" => {
      guard months.search_by(name => name[:3] == found) is Some(index) else {
        return None
      }
      self.month = Some((index + 1).to_double())
    }
    "MMMM" => {
      guard months.search(found) is Some(index) else { return None }
      self.month = Some((index + 1).to_double())
    }
    "Y" | "YYYY" => self.year = Some(to_number(found))
    "YY" => {
      let year = to_number(found)
      self.year = Some(year + (if year > 68.0 { 1900.0 } else { 2000.0 }))
    }
    _ =>
      // "Z" and "ZZ".
      self.zone_offset = Some(parse_zone_offset(found))
  }
  Some(())
}

///|
/// Split a format into literal runs and tokens. `None` where upstream
/// throws: a locale-dependent token (`L`, `LT`, ...), for which the
/// English locale has no definition, or a format with nothing in it.
fn compile_format(format : String) -> Array[Piece]? {
  let mut from = 0
  while locale_formats.exec(format, from~) is Some(found) {
    if found.group(1) is None {
      return None
    }
    from = found.end
  }
  let pieces = []
  let mut from = 0
  while format_pieces.exec(format, from~) is Some(found) {
    let text = found.text()
    pieces.push(
      match token_pattern(text) {
        Some(pattern) => Token(text, pattern)
        None => {
          // The brackets around literal text do not count.
          let inner = match text {
            ['[', .. inner, ']'] => inner
            ['[', .. inner] => inner
            [.. inner, ']'] => inner
            _ => text[:]
          }
          Literal(inner.length())
        }
      },
    )
    from = found.end
  }
  if pieces.is_empty() {
    None
  } else {
    Some(pieces)
  }
}

///|
/// `text.replace(part, "")`: drop the first occurrence.
fn remove_first(text : String, part : String) -> String {
  match text.split_once(part) {
    Some((head, rest)) => "\{head}\{rest}"
    None => text
  }
}

///|
/// The plugin's lenient parse: the time value, NaN where upstream ends up
/// with an invalid date.
fn parse_lenient(
  zone : @jsdate.Zone,
  text : String,
  format : String,
  now : Double,
) -> Double {
  let nan = @double.not_a_number
  guard compile_format(format) is Some(pieces) else { return nan }
  let parts : Parts = {
    year: None,
    month: None,
    day: None,
    hours: None,
    minutes: None,
    seconds: None,
    milliseconds: None,
    zone_offset: None,
    week: None,
    afternoon: None,
  }
  let mut rest = text
  let mut start = 0
  for piece in pieces {
    match piece {
      Literal(length) => start += length
      Token(token, pattern) => {
        // The value is searched for from the current position on, then
        // cut out of the string wherever it first occurs.
        guard pattern.exec(rest, from=start) is Some(found) else { return nan }
        let matched = found.text()
        guard parts.store(token, matched) is Some(_) else { return nan }
        rest = remove_first(rest, matched)
      }
    }
  }
  if parts.afternoon is Some(afternoon) && parts.hours is Some(hours) {
    if afternoon {
      if hours < 12.0 {
        parts.hours = Some(hours + 12.0)
      }
    } else if hours == 12.0 {
      parts.hours = Some(0.0)
    }
  }
  // Zero counts as missing (JavaScript's `||`).
  let truthy = (value : Double?) => value.filter(v => v != 0.0)
  let year = truthy(parts.year)
  let month = truthy(parts.month)
  // What the string does not say comes from today's date.
  let day = match parts.day {
    Some((day, true)) => day
    _ => if year is Some(_) || month is Some(_) { 1.0 } else { zone.date(now) }
  }
  let full_year = year.unwrap_or(zone.full_year(now))
  let month_index = if year is Some(_) && month is None {
    0.0
  } else {
    match parts.month {
      Some(m) if m > 0.0 => m - 1.0
      _ => zone.month(now)
    }
  }
  let hours = truthy(parts.hours).unwrap_or(0.0)
  let minutes = truthy(parts.minutes).unwrap_or(0.0)
  let seconds = truthy(parts.seconds).unwrap_or(0.0)
  let ms = truthy(parts.milliseconds).unwrap_or(0.0)
  if parts.zone_offset is Some(offset) {
    return @jsdate.utc(
      full_year,
      month_index,
      date=day,
      hours~,
      minutes~,
      seconds~,
      ms=ms + 60.0 * offset * 1000.0,
    )
  }
  // A week number needs the weekOfYear plugin, which is not loaded: the
  // call fails and the date is invalid.
  if truthy(parts.week) is Some(_) {
    return nan
  }
  zone.make(full_year, month_index, date=day, hours~, minutes~, seconds~, ms~)
}

///|
/// Whether `text` is a canonical decimal integer, as `String(number)` prints one.
fn is_canonical_integer(text : StringView) -> Bool {
  match text {
    "0" => true
    ['-', '1'..<='9', .. rest] | ['1'..<='9', .. rest] =>
      rest.all(c => c is ('0'..<='9'))
    _ => false
  }
}

///|
/// `dayjs(text, format, true)`: parse `text` strictly according to
/// `format`. The result is invalid unless formatting it gives `text`
/// back. `now` supplies the date parts the format leaves out.
pub fn Dayjs::parse(
  zone : @jsdate.Zone,
  text : String,
  format : String,
  now~ : Double,
) -> Dayjs raise DayjsError {
  let invalid : Dayjs = { zone, time: @double.not_a_number, }
  if format == "x" || format == "X" {
    // A Unix timestamp; strictness leaves only the canonical spelling.
    if !is_canonical_integer(text) || text.length() > 17 {
      return invalid
    }
    let scale = if format == "X" { 1000.0 } else { 1.0 }
    return Dayjs::new(zone, to_number(text) * scale)
  }
  let parsed = Dayjs::new(zone, parse_lenient(zone, text, format, now))
  if parsed.format(format) != text {
    return invalid
  }
  parsed
}
