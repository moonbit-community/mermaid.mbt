///|
/// A style statement the chart cannot use, or one naming a style that
/// does not exist.
#derive(Eq, Debug)
pub(all) suberror QuadrantError {
  QuadrantError(String)
}

///|
/// A chart whose rendering depends on something that is not ported.
#derive(Eq, Debug)
pub(all) suberror Unsupported {
  Unsupported(String)
}

///|
/// How a point is drawn where it departs from the configuration: the
/// styles written after a point, or those of a `classDef`.
priv struct Styles {
  mut radius : Double?
  mut color : String?
  mut stroke_color : String?
  mut stroke_width : String?
}

///|
/// These styles, and those of `other` where these say nothing.
fn Styles::or(self : Styles, other : Styles) -> Styles {
  let pick = (own : String?, theirs : String?) => {
    if own is Some(_) {
      own
    } else {
      theirs
    }
  }
  {
    radius: if self.radius is Some(_) {
      self.radius
    } else {
      other.radius
    },
    color: pick(self.color, other.color),
    stroke_color: pick(self.stroke_color, other.stroke_color),
    stroke_width: pick(self.stroke_width, other.stroke_width),
  }
}

///|
/// A point as written: its position still text, the way the grammar
/// hands it over.
priv struct Point {
  text : String
  class_name : String
  x : String
  y : String
  styles : Styles
}

///|
/// A parsed quadrant chart.
pub struct Quadrant {
  mut title : String
  mut acc_title : String
  mut acc_description : String
  /// The texts of the quadrants, the first being the top right one and
  /// the others following counterclockwise.
  priv quadrant_texts : FixedArray[String]
  priv mut x_axis_left : String
  priv mut x_axis_right : String
  priv mut y_axis_bottom : String
  priv mut y_axis_top : String
  /// Points in the order they are drawn, the last one written first.
  priv points : Array[Point]
  priv classes : Map[String, Styles]
}

///|
fn Quadrant::new() -> Quadrant {
  {
    title: "",
    acc_title: "",
    acc_description: "",
    quadrant_texts: FixedArray::make(4, ""),
    x_axis_left: "",
    x_axis_right: "",
    y_axis_bottom: "",
    y_axis_top: "",
    points: [],
    classes: Map([]),
  }
}

///|
/// The title of the frontmatter, which a `title` statement replaces.
pub fn Quadrant::set_title(
  self : Quadrant,
  title : String,
) -> Unit raise @journeycommon.SanitizeError {
  self.title = @journeycommon.sanitize_text(title)
}

///|
/// Text of the chart as the database stores it: trimmed and sanitized.
fn text_sanitizer(text : String) -> String raise @journeycommon.SanitizeError {
  @journeycommon.sanitize_text(@journeycommon.js_trim(text))
}

///|
fn is_whole_number(s : StringView) -> Bool {
  !s.is_empty() && s.all(c => c is ('0'..<='9'))
}

///|
fn is_hex_code(s : StringView) -> Bool {
  let hex = match s {
    ['#', .. rest] => rest
    _ => s
  }
  hex.length() is (3 | 6) &&
  hex.all(c => c is ('0'..<='9' | 'a'..<='f' | 'A'..<='F'))
}

///|
fn is_size_in_pixels(s : StringView) -> Bool {
  s is [.. digits, 'p', 'x'] && is_whole_number(digits)
}

///|
/// The database's `parseStyles`: `name: value` pairs into the styles of a
/// point or class, each value checked for its kind.
fn parse_styles(styles : Array[String]) -> Styles raise QuadrantError {
  let result = {
    radius: None,
    color: None,
    stroke_color: None,
    stroke_width: None,
  }
  for style in styles {
    let parts = @journeycommon.js_trim(style).split(":").collect()
    let key = @journeycommon.js_trim(parts[0].to_owned())
    // A style without a colon has no value, which JavaScript tests and
    // prints as the text `undefined`.
    let value = if parts.length() > 1 {
      @journeycommon.js_trim(parts[1].to_owned())
    } else {
      "undefined"
    }
    let invalid = (kind : String) => {
      QuadrantError(
        "value for \{key} \{value} is invalid, please use a valid \{kind}",
      )
    }
    match key {
      "radius" => {
        guard is_whole_number(value) else { raise invalid("number") }
        result.radius = Some(@journeycommon.js_number(value))
      }
      "color" => {
        guard is_hex_code(value) else { raise invalid("hex code") }
        result.color = Some(value)
      }
      "stroke-color" => {
        guard is_hex_code(value) else { raise invalid("hex code") }
        result.stroke_color = Some(value)
      }
      "stroke-width" => {
        guard is_size_in_pixels(value) else {
          raise invalid("number of pixels (eg. 10px)")
        }
        result.stroke_width = Some(value)
      }
      _ => raise QuadrantError("style named \{key} is not supported.")
    }
  }
  result
}

///|
fn Quadrant::add_point(
  self : Quadrant,
  text : String,
  class_name : String,
  x : String,
  y : String,
  styles : Array[String],
) -> Unit raise {
  let styles = parse_styles(styles)
  // Each point goes in front of the ones before it.
  self.points.insert(0, {
    text: text_sanitizer(text),
    class_name,
    x,
    y,
    styles,
  })
}
