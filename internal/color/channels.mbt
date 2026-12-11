///|
/// Errors raised while parsing or manipulating colors.
#derive(Eq, Debug)
pub(all) suberror ColorError {
  /// The string is not a hex, `rgb()`, `hsl()` or keyword color.
  Unsupported(String)
  /// RGB and HSL channels of one color were modified together.
  MixedChannels
}

///|
/// Which family of channels has been written since the color was parsed.
#derive(Eq)
priv enum Kind {
  All
  Rgb
  Hsl
}

///|
/// The currently stored channel family.
priv enum Space {
  Rgb(Double, Double, Double)
  Hsl(Double, Double, Double)
}

///|
/// A color whose RGB and HSL channels are converted lazily, mirroring
/// khroma's `Channels`: the channels the color was written in are kept
/// verbatim, and the other family is derived on demand.
pub struct Channels {
  priv mut space : Space
  priv mut alpha : Double
  priv mut kind : Kind
  priv mut changed : Bool
  /// The source text, returned verbatim while the color is unchanged.
  priv source : String?
}

///|
fn Channels::from_rgb(
  r : Double,
  g : Double,
  b : Double,
  a : Double,
  source? : String,
) -> Channels {
  { space: Rgb(r, g, b), alpha: a, kind: All, changed: false, source, }
}

///|
fn Channels::from_hsl(
  h : Double,
  s : Double,
  l : Double,
  a : Double,
  source? : String,
) -> Channels {
  { space: Hsl(h, s, l), alpha: a, kind: All, changed: false, source, }
}

///|
fn Channels::mark(self : Channels, kind : Kind) -> Unit raise ColorError {
  if self.kind != All && self.kind != kind {
    raise MixedChannels
  }
  self.kind = kind
  self.changed = true
}

///|
fn Channels::rgb_data(self : Channels) -> (Double, Double, Double) {
  match self.space {
    Rgb(r, g, b) => (r, g, b)
    Hsl(h, s, l) => hsl_to_rgb(h, s, l)
  }
}

///|
fn Channels::hsl_data(self : Channels) -> (Double, Double, Double) {
  match self.space {
    Hsl(h, s, l) => (h, s, l)
    Rgb(r, g, b) => rgb_to_hsl(r, g, b)
  }
}

///|
pub fn Channels::r(self : Channels) -> Double {
  self.rgb_data().0
}

///|
pub fn Channels::g(self : Channels) -> Double {
  self.rgb_data().1
}

///|
pub fn Channels::b(self : Channels) -> Double {
  self.rgb_data().2
}

///|
pub fn Channels::h(self : Channels) -> Double {
  self.hsl_data().0
}

///|
pub fn Channels::s(self : Channels) -> Double {
  self.hsl_data().1
}

///|
pub fn Channels::l(self : Channels) -> Double {
  self.hsl_data().2
}

///|
pub fn Channels::a(self : Channels) -> Double {
  self.alpha
}

///|
/// Overwrite the RGB channels. The HSL family is dropped so that later reads
/// derive it from the updated color.
fn Channels::set_rgb(
  self : Channels,
  r? : Double,
  g? : Double,
  b? : Double,
) -> Unit raise ColorError {
  let (r0, g0, b0) = self.rgb_data()
  self.mark(Rgb)
  self.space = Rgb(r.unwrap_or(r0), g.unwrap_or(g0), b.unwrap_or(b0))
}

///|
/// Overwrite the HSL channels. The RGB family is dropped so that later reads
/// derive it from the updated color.
fn Channels::set_hsl(
  self : Channels,
  h? : Double,
  s? : Double,
  l? : Double,
) -> Unit raise ColorError {
  let (h0, s0, l0) = self.hsl_data()
  self.mark(Hsl)
  self.space = Hsl(h.unwrap_or(h0), s.unwrap_or(s0), l.unwrap_or(l0))
}

///|
fn Channels::set_a(self : Channels, value : Double) -> Unit {
  self.changed = true
  self.alpha = value
}
