///|
/// Property-based QuickCheck tests (run on `wasm-gc`, `native`, AND `js`).
///
/// Tests the real production functions in `@preprocess`, `@sanitizeurl`,
/// `@dayjs`, `@d3`, and `@journeycommon` directly with `@quickcheck` and
/// independent reference oracles so regressions in the shipped code are caught
/// across all three compilation targets.

///|
let qc_js_ws : Array[Char] = [
  '\t', '\n', '\u{0b}', '\u{0c}', '\r', ' ', '\u{a0}', '\u{1680}', '\u{2000}', '\u{2001}',
  '\u{2002}', '\u{2003}', '\u{2004}', '\u{2005}', '\u{2006}', '\u{2007}', '\u{2008}',
  '\u{2009}', '\u{200a}', '\u{2028}', '\u{2029}', '\u{202f}', '\u{205f}', '\u{3000}',
  '\u{feff}',
]

///|
fn is_qc_js_ws(c : Char) -> Bool {
  qc_js_ws.contains(c)
}

///|
fn gen_from_tokens(
  tokens : Array[String],
  max_len : Int32,
) -> @quickcheck.Generator[String] {
  @quickcheck.int_range(0, max_len, inclusive=true).flat_map(n => {
    @quickcheck.elements(tokens).array_with_size(n).map(parts => parts.join(""))
  })
}

///|
fn qc_replace_all(
  re : @string.Regex,
  input : String,
  f : (StringView) -> String,
) -> String {
  let buf = StringBuilder(capacity=input.length())
  let mut from = 0
  while re.execute(input[from:]) is Some(found) {
    buf.write_stringview(found.before())
    buf.write_string(f(found.content()))
    let step = found.before().length() + found.content().length()
    if step == 0 {
      break
    }
    from += step
  }
  buf.write_stringview(input[from:])
  buf.to_string()
}

///|
test "quickcheck: journeycommon.js_trim matches JS String.prototype.trim" {
  let tokens = [
    "a", "b", " ", "\t", "\n", "\r", "\u{0b}", "\u{0c}", "\u{a0}", "\u{1680}", "\u{2000}",
    "\u{200a}", "\u{2028}", "\u{2029}", "\u{202f}", "\u{205f}", "\u{3000}", "\u{feff}",
    "\u{85}", "\u{180e}", "😀",
  ]
  for s in gen_from_tokens(tokens, 14).samples(count=300, size=18, seed=201UL) {
    let trimmed = @journeycommon.js_trim(s)
    let chars = s.to_array()
    let mut lo = 0
    let mut hi = chars.length()
    while lo < hi && is_qc_js_ws(chars[lo]) {
      lo += 1
    }
    while hi > lo && is_qc_js_ws(chars[hi - 1]) {
      hi -= 1
    }
    let want = String::from_array(chars[lo:hi])
    assert_eq(trimmed, want)
    assert_eq(@journeycommon.js_trim(trimmed), trimmed)
    assert_true(s.contains(trimmed))
    if trimmed is [first, ..] {
      assert_false(is_qc_js_ws(first))
    }
    if trimmed is [.., last] {
      assert_false(is_qc_js_ws(last))
    }
  }
  for ws in qc_js_ws {
    assert_eq(@journeycommon.js_trim("\{ws}abc\{ws}"), "abc")
  }
  assert_eq(@journeycommon.js_trim("\u{85}abc\u{85}"), "\u{85}abc\u{85}")
  assert_eq(
    @journeycommon.js_trim("\u{180e}abc\u{180e}"),
    "\u{180e}abc\u{180e}",
  )
}

///|
test "quickcheck: preprocess.encode_entities matches reference regexes" {
  let style_re = re"style[^\n\r\u{2028}\u{2029}]*:[^ \t\n\r\u{0b}\u{0c}\u{a0}\u{1680}\u{2000}-\u{200a}\u{2028}\u{2029}\u{202f}\u{205f}\u{3000}\u{feff}]*#[^\n\r\u{2028}\u{2029}]*;"
  let class_def_re = re"classDef[^\n\r\u{2028}\u{2029}]*:[^ \t\n\r\u{0b}\u{0c}\u{a0}\u{1680}\u{2000}-\u{200a}\u{2028}\u{2029}\u{202f}\u{205f}\u{3000}\u{feff}]*#[^\n\r\u{2028}\u{2029}]*;"
  let entity_re = re"#[0-9A-Za-z_]+;"
  let drop_semi = (text : StringView) => {
    match text {
      [.. prefix, ';'] => prefix.to_owned()
      other => other.to_owned()
    }
  }
  let tokens = [
    "style", "classDef", " a", " fill:", "#f9f;", "#123;", "#amp;", "#_x1;", "#a-b;",
    ";", " ", "\u{a0}", "\n", "\r", "\u{2028}", "\u{2029}", "foo", "#",
  ]
  for s in gen_from_tokens(tokens, 12).samples(count=300, size=16, seed=202UL) {
    let got = @preprocess.encode_entities(s)
    let want = if !s.contains("#") {
      s
    } else {
      let t = qc_replace_all(style_re, s, drop_semi)
      let t = qc_replace_all(class_def_re, t, drop_semi)
      qc_replace_all(entity_re, t, text => {
        guard text is ['#', .. inner, ';'] else { return text.to_owned() }
        if !inner.is_empty() && inner.all(c => c is ('0'..<='9')) {
          "ﬂ°°\{inner}¶ß"
        } else {
          "ﬂ°\{inner}¶ß"
        }
      })
    }
    assert_eq(got, want)
  }
  @quickcheck.check(
    (s : String) => {
      let out = @preprocess.encode_entities(s)
      if !s.contains("#") {
        out == s
      } else {
        true
      }
    },
    count=200U,
    seed=203UL,
  )
}

///|
test "quickcheck: sanitizeurl blocks obfuscated schemes (including mid-scheme)" {
  let edge_tokens = [
    "", " ", "\t", "\n", "\r", "\u{00}", "\u{1f}", "\u{7f}", "\u{200b}", "\u{feff}",
    "&NewLine;", "&Tab;", "%5Cn", "%5Cr", "%5Ct", "%255Cn",
  ]
  let mid_tokens = [
    "", "\t", "\n", "\r", "\u{00}", "\u{1f}", "\u{7f}", "\u{200b}", "\u{feff}", "&NewLine;",
    "&Tab;", "%5Cn", "%5Cr", "%5Ct", "%255Cn", "&#x09;",
  ]
  let edge_samples = gen_from_tokens(edge_tokens, 3).samples(
    count=200,
    size=8,
    seed=204UL,
  )
  let mid_samples = gen_from_tokens(mid_tokens, 2).samples(
    count=200,
    size=8,
    seed=214UL,
  )
  let colons = [":", "&colon;", "&COLON;"]
  for i in 0..<edge_samples.length() {
    let pad = edge_samples[i]
    let mid = mid_samples[i]
    let colon = colons[i % colons.length()]
    // Obfuscation before and inside the scheme must ALL yield about:blank
    // without raising an error.
    let urls = [
      "\{pad}java\{mid}script\{colon}alert(1)",
      "\{pad}JaVa\{mid}ScRiPt\{colon}alert(1)",
      "\{pad}da\{mid}ta\{colon}text/html,x",
      "\{pad}vb\{mid}script\{colon}msgbox(1)",
      "foo\u{2028}\{pad}java\{mid}script\{colon}alert(1)",
      "foo\u{2029}\{pad}da\{mid}ta\{colon}x",
    ]
    for url in urls {
      assert_eq(@sanitizeurl.sanitize_url(url), "about:blank")
    }
  }
  // Safe U+2028 URL without scripting scheme is preserved.
  assert_eq(
    @sanitizeurl.sanitize_url("foo\u{2028}bar:baz"),
    "foo\u{2028}bar:baz",
  )
  // Arbitrary strings: never panic, only documented Unsupported error allowed,
  // and any returned URL must never start with a scripting scheme.
  @quickcheck.check(
    (s : String) => {
      try @sanitizeurl.sanitize_url(s) catch {
        @sanitizeurl.Unsupported(_) => true
      } noraise {
        out => {
          let cleaned = out.trim().to_owned().to_lower()
          !(cleaned.has_prefix("javascript:") ||
          cleaned.has_prefix("vbscript:") ||
          cleaned.has_prefix("data:"))
        }
      }
    },
    count=250U,
    seed=205UL,
  )
}

///|
test "quickcheck: dayjs format/parse roundtrip and canonical_integer parity" {
  let zone = @jsdate.Zone::reference()
  let fmts = [
    "YYYY-MM-DD", "DD.MM.YYYY", "MM/DD/YYYY", "YYYY-MM-DD HH:mm:ss.SSS", "h:mm A",
    "hh:mm a", "MMMM Do YYYY", "Q/YYYY", "YYYY-MM-DD Z", "YYYY-MM-DDTHH:mm:ssZZ",
    "[Day] D [of] MMMM", "DD MMM YY", "x", "X",
  ]
  let ts_gen = @quickcheck.int_range(-1000000000, 1900000000, inclusive=true)
  for i, sec in ts_gen.samples(count=140, size=16, seed=206UL) {
    let ts = sec.to_double() * 1000.0
    let fmt = fmts[i % fmts.length()]
    let d = @dayjs.Dayjs::new(zone, ts)
    let formatted = d.format(fmt)
    let parsed = @dayjs.Dayjs::parse(zone, formatted, fmt, now=ts)
    assert_true(parsed.is_valid())
    assert_eq(parsed.format(fmt), formatted)
    if fmt is ("x" | "YYYY-MM-DD HH:mm:ss.SSS") {
      assert_eq(parsed.value_of(), ts)
    }
  }
  // Direct parity test of production `Dayjs::parse(..., "x")` against
  // `^(?:0|-?[1-9][0-9]*)$` with length <= 17.
  let canon_re = re"^(?:0|-?[1-9][0-9]*)$"
  let int_tokens = ["0", "1", "9", "-", "+", "a", "\n", " ", "123456"]
  for
    s in gen_from_tokens(int_tokens, 6).samples(count=300, size=12, seed=207UL) {
    let got = @dayjs.Dayjs::parse(zone, s, "x", now=0.0).is_valid()
    let want = (match canon_re.execute(s) {
        Some(found) => found.before().is_empty() && found.after().is_empty()
        None => false
      }) &&
      s.length() <= 17
    assert_eq(got, want)
  }
  // Locale tokens rejected when unbracketed, accepted when bracketed.
  for loc in ["L", "LL", "LT", "LTS", "l", "llll"] {
    assert_false(@dayjs.Dayjs::parse(zone, "2024", loc, now=0.0).is_valid())
  }
  assert_true(
    @dayjs.Dayjs::parse(zone, "LT2024", "[LT]YYYY", now=0.0).is_valid(),
  )
  // Arbitrary unicode/garbage inputs with literal offsets never panic.
  let garbage_tokens = [
    "😀", "2024", "a", "-", ":", " ", "\u{a0}", "+", "Z", "",
  ]
  for
    s in gen_from_tokens(garbage_tokens, 8).samples(
      count=200,
      size=12,
      seed=208UL,
    ) {
    let _ = @dayjs.Dayjs::parse(zone, s, "YYYY-MM-DD", now=0.0)
    let _ = @dayjs.Dayjs::parse(zone, s, "[a]YYYY", now=0.0)
  }
}

///|
test "quickcheck: d3.format specifier invariants" {
  let f_fixed = @d3.format("+.2f")
  let f_pad = @d3.format("08.1f")
  let f_group = @d3.format(",.0f")
  let f_hex = @d3.format("#x")
  for
    n in @quickcheck.int_range(-100000, 100000, inclusive=true).samples(
      count=80,
      size=16,
      seed=209UL,
    ) {
    let x = n.to_double() / 4.0
    let s_fixed = f_fixed.apply(x)
    assert_true(
      s_fixed.has_prefix("+") ||
      s_fixed.has_prefix("-") ||
      s_fixed.has_prefix("\u{2212}"),
    )
    assert_true(s_fixed.contains("."))
    let s_pad = f_pad.apply(x)
    assert_true(s_pad.length() >= 8)
    let s_group = f_group.apply(n.to_double() * 100.0)
    if n.abs() >= 10 {
      assert_true(s_group.contains(","))
    }
    if n >= 0 {
      assert_true(f_hex.apply(n.to_double()).has_prefix("0x"))
    }
  }
}
