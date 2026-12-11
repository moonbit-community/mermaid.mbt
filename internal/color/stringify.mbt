///|
let hex_lower : Bytes = b"0123456789abcdef"

///|
/// Print a color in the most compact faithful format: the source text when
/// unchanged, `hsl()` for HSL colors, hex for opaque integral RGB colors and
/// `rgb()`/`rgba()` otherwise.
pub fn Channels::stringify(self : Channels) -> String {
  if !self.changed && self.source is Some(source) {
    return source
  }
  match self.space {
    Hsl(_, _, _) => self.to_hsl_string()
    Rgb(r, g, b) =>
      if self.alpha < 1.0 || r != r.floor() || g != g.floor() || b != b.floor() {
        self.to_rgb_string()
      } else {
        self.to_hex_string()
      }
  }
}

///|
fn Channels::to_hsl_string(self : Channels) -> String {
  let (h, s, l) = self.hsl_data()
  let h = number(round10(h))
  let s = number(round10(s))
  let l = number(round10(l))
  if self.alpha < 1.0 {
    "hsla(\{h}, \{s}%, \{l}%, \{number(self.alpha)})"
  } else {
    "hsl(\{h}, \{s}%, \{l}%)"
  }
}

///|
/// Print as `rgb()` or, when translucent, `rgba()`.
pub fn Channels::to_rgb_string(self : Channels) -> String {
  let (r, g, b) = self.rgb_data()
  let r = number(round10(r))
  let g = number(round10(g))
  let b = number(round10(b))
  if self.alpha < 1.0 {
    "rgba(\{r}, \{g}, \{b}, \{number(round10(self.alpha))})"
  } else {
    "rgb(\{r}, \{g}, \{b})"
  }
}

///|
fn write_hex_byte(out : StringBuilder, value : Double) -> Unit {
  let n = js_round(value).to_int().clamp(min=0, max=255)
  out.write_char(hex_lower[n >> 4].to_char())
  out.write_char(hex_lower[n & 0xF].to_char())
}

///|
fn Channels::to_hex_string(self : Channels) -> String {
  let (r, g, b) = self.rgb_data()
  let out = StringBuilder(capacity=if self.alpha < 1.0 { 9 } else { 7 })
  out.write_char('#')
  write_hex_byte(out, r)
  write_hex_byte(out, g)
  write_hex_byte(out, b)
  if self.alpha < 1.0 {
    write_hex_byte(out, self.alpha * 255.0)
  }
  out.to_string()
}

///|
/// The 8-bit sRGB channels a browser resolves this color to. An HSL color
/// is converted in 32-bit floats with the CSS Color 4 formula, as Blink
/// does (`gfx::HSLToSRGB`), and nudged up by a small epsilon before it is
/// scaled (`SerializeLegacyColorAsCSSColor`): together they decide the
/// rounding of channels that land on a half.
pub fn Channels::to_css_rgb(self : Channels) -> (Int32, Int32, Int32) {
  let round = (value : Float) => {
    let scaled = value * 255.0
    let rounded = if scaled < 0.0 {
      -((-scaled).to_double() + 0.5).floor()
    } else {
      (scaled.to_double() + 0.5).floor()
    }
    rounded.to_int().clamp(min=0, max=255)
  }
  let (h, s, l) = match self.space {
    Rgb(r, g, b) =>
      return (
        round(Float::from_double(r / 255.0)),
        round(Float::from_double(g / 255.0)),
        round(Float::from_double(b / 255.0)),
      )
    Hsl(h, s, l) => (h, s, l)
  }
  // The parser brings the hue into one turn and scales the percentages
  // down, all in doubles; the color then keeps floats.
  let turn = h % 360.0
  let h = Float::from_double(if turn < 0.0 { turn + 360.0 } else { turn })
  let s = Float::from_double(s / 100.0)
  let l = Float::from_double(l / 100.0)
  let epsilon : Float = 1.0e-7
  if s == 0.0 {
    let v = round(l + epsilon)
    return (v, v, v)
  }
  let a = s * l.min((1.0 : Float) - l)
  let channel = (n : Float) => {
    let k = Float::from_double((n + h / 30.0).to_double() % 12.0)
    let m = (k - (3.0 : Float)).min((9.0 : Float) - k).clamp(min=-1.0, max=1.0)
    l - a * m + epsilon
  }
  (round(channel(0.0)), round(channel(8.0)), round(channel(4.0)))
}
