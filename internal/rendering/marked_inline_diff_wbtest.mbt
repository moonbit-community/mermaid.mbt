// Differential tests verifying every hand-written inline matcher in
// `marked_inline_rules.mbt` matches the original `@jsregex` rules
// byte-for-byte on edge cases, multi-char backtracking traps, randomized
// inputs, and pathological linear-time stress cases.

///|
fn md_rule(source : String, flags~ : String = "") -> @jsregex.Regex {
  try! @jsregex.Regex::compile(source, flags~)
}

///|
let ref_inline_escape : @jsregex.Regex = md_rule(
  (
    #|^\\([!"#$%&'()*+,\-./:;<=>?@\[\]\\^_`{|}~])
  ),
)

///|
let ref_inline_tag : @jsregex.Regex = md_rule(
  (
    #|^<!--(?:-?>|[\s\S]*?-->)|^<\/[a-zA-Z][\w:-]*\s*>|^<[a-zA-Z][\w-]*(?:\s+[a-zA-Z:_][\w.:-]*(?:\s*=\s*"[^"]*"|\s*=\s*'[^']*'|\s*=\s*[^\s"'=<>`]+)?)*?\s*\/?>|^<\?[\s\S]*?\?>|^<![a-zA-Z]+\s[\s\S]*?>|^<!\[CDATA\[[\s\S]*?\]\]>
  ),
)

///|
let ref_inline_link : @jsregex.Regex = md_rule(
  (
    #|^!?\[((?:\[(?:\\[\s\S]|[^\[\]\\])*\]|\\[\s\S]|`[^`]*`|[^\[\]\\`])*?)\]\(\s*(<(?:\\.|[^\n<>\\])+>|[^ \t\n\x00-\x1f]*)(?:(?:[ \t]*(?:\n[ \t]*)?)("(?:\\"?|[^"\\])*"|'(?:\\'?|[^'\\])*'|\((?:\\\)?|[^)\\])*\)))?\s*\)
  ),
)

///|
let ref_inline_reflink : @jsregex.Regex = md_rule(
  (
    #|^!?\[((?:\[(?:\\[\s\S]|[^\[\]\\])*\]|\\[\s\S]|`[^`]*`|[^\[\]\\`])*?)\]\[((?!\s*\])(?:\\[\s\S]|[^\[\]\\])+)\]
  ),
)

///|
let ref_inline_nolink : @jsregex.Regex = md_rule(
  (
    #|^!?\[((?!\s*\])(?:\\[\s\S]|[^\[\]\\])+)\](?:\[\])?
  ),
)

///|
let ref_inline_code : @jsregex.Regex = md_rule(
  (
    #|^(`+)([^`]|[^`][\s\S]*?[^`])\1(?!`)
  ),
)

///|
let ref_inline_br : @jsregex.Regex = md_rule(
  (
    #|^( {2,}|\\)\n(?!\s*$)
  ),
)

///|
let ref_inline_del : @jsregex.Regex = md_rule(
  (
    #|^(~~?)(?=[^\s~])((?:\\[\s\S]|[^\\])*?(?:\\[\s\S]|[^\s~\\]))\1(?=[^~]|$)
  ),
)

///|
let ref_inline_autolink : @jsregex.Regex = md_rule(
  (
    #|^<([a-zA-Z][a-zA-Z0-9+.-]{1,31}:[^\s\x00-\x1f<>]*|[a-zA-Z0-9.!#$%&'*+/=?_`{|}~-]+(@)[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+(?![-_]))>
  ),
)

///|
let ref_inline_url : @jsregex.Regex = md_rule(
  (
    #|^((?:ftp|https?):\/\/|www\.)(?:[a-zA-Z0-9\-]+\.?)+[^\s<]*|^[A-Za-z0-9._+-]+(@)[a-zA-Z0-9-_]+(?:\.[a-zA-Z0-9-_]*[a-zA-Z0-9])+(?![-_])
  ),
  flags="i",
)

///|
let ref_inline_backpedal : @jsregex.Regex = md_rule(
  (
    #|(?:[^?!.,:;*_'"~()&]+|\([^)]*\)|&(?![a-zA-Z0-9]+;$)|[?!.,:;*_'"~)]+(?!$))+
  ),
)

///|
let ref_inline_text : @jsregex.Regex = md_rule(
  (
    #|^([`~]+|[^`~])(?:(?= {2,}\n)|(?=[a-zA-Z0-9.!#$%&'*+\/=?_`{\|}~-]+@)|[\s\S]*?(?:(?=[\\<!\[`*~_]|\b_|https?:\/\/|ftp:\/\/|www\.|$)|[^ ](?= {2,}\n)|[^a-zA-Z0-9.!#$%&'*+\/=?_`{\|}~-](?=[a-zA-Z0-9.!#$%&'*+\/=?_`{\|}~-]+@)))
  ),
)

///|
let ref_inline_block_skip : @jsregex.Regex = md_rule(
  (
    #|\[[^\[\]]*?\]\((?:\\[\s\S]|[^\\\(\)]|\((?:\\[\s\S]|[^\\\(\)])*\))*\)|`[^`]*?`|<(?! )[^<>]*?>
  ),
)

///|
let ref_inline_reflink_search : @jsregex.Regex = md_rule(
  (
    #|!?\[((?:\[(?:\\[\s\S]|[^\[\]\\])*\]|\\[\s\S]|`[^`]*`|[^\[\]\\`])*?)\]\[((?!\s*\])(?:\\[\s\S]|[^\[\]\\])+)\]|!?\[((?!\s*\])(?:\\[\s\S]|[^\[\]\\])+)\](?:\[\])?(?!\()
  ),
)

///|
let ref_a_tag_start : @jsregex.Regex = md_rule("^<a ", flags="i")

///|
let ref_a_tag_end : @jsregex.Regex = md_rule(
  (
    #|^<\/a>
  ),
  flags="i",
)

///|
fn ref_backpedal_fixed_point(raw : String) -> String {
  let mut cur = raw
  while true {
    let before = cur
    cur = match ref_inline_backpedal.exec(cur) {
      Some(f) => f.text()
      None => ""
    }
    if cur == before {
      break
    }
  }
  cur
}

///|
fn prng_next(state : Ref[UInt32]) -> UInt32 {
  let mut x = state.val
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  state.val = x
  x
}

///|
fn gen_from_tokens(
  state : Ref[UInt32],
  tokens : Array[String],
  max_len : Int32,
) -> String {
  let count = prng_next(state).reinterpret_as_int().abs() % max_len + 1
  let buf = StringBuilder()
  for _ in 0..<count {
    let idx = prng_next(state).reinterpret_as_int().abs() % tokens.length()
    buf.write_string(tokens[idx])
  }
  buf.to_string()
}

///|
test "differential: inline_escape, a_tag_start, a_tag_end, collapse_js_spaces" {
  let samples = [
    "", "\\", "\\a", "\\*", "\\\\", "\\~", "\\`", "\\-", "\\!", "\\ ", "\\\n", "<a ",
    "<A href>", "<ab>", "<a>", "</a>", "</A>", "</a >", "a  \t\n\u{a0}b", "\u{3000}\u{feff}x\u{2028}y",
    "plain",
  ]
  let ref_js_space_runs : @jsregex.Regex = md_rule("\\s+")
  for s in samples {
    assert_eq(is_a_tag_start(s), ref_a_tag_start.match_prefix(s) is Some(_))
    assert_eq(is_a_tag_end(s), ref_a_tag_end.match_prefix(s) is Some(_))
    assert_eq(collapse_js_spaces(s), ref_js_space_runs.replace_all(s, _ => " "))
    let got = match_inline_escape(s, 0)
    let want = ref_inline_escape
      .match_prefix(s, from=0)
      .map(f => (f.group(1).unwrap_or("").get_char(0).unwrap_or('\\'), f.end))
    assert_eq(got, want)
  }
  for code in 0..<128 {
    let s = "\\" + code.unsafe_to_char().to_string() + "x"
    let got = match_inline_escape(s, 0)
    let want = ref_inline_escape
      .match_prefix(s, from=0)
      .map(f => (f.group(1).unwrap_or("").get_char(0).unwrap_or('\\'), f.end))
    assert_eq(got, want)
  }
}

///|
test "differential: inline_code, inline_br, inline_del" {
  let state : Ref[UInt32] = { val: 0x12345678U, }
  let code_tokens = ["`", "``", "```", "a", " ", "\n", "\\"]
  let br_tokens = [" ", "  ", "\\", "\n", "\t", "\u{a0}", "a", ""]
  let del_tokens = ["~", "~~", "~~~", "\\", " ", "\n", "\u{a0}", "a", "b"]
  let fixed = [
    "`a`", "``a``", "```a``", "``a```", "`` ` ``", "`a\nb`", "`", "``", "  \na",
    "   \n ", "  \n\t\n", "\\\na", "\\\n  ", " \na", "~a~", "~~a~~", "~~~a~~~", "~a~~",
    "~~a~", "~a\\~b~", "~a\\~~", "~a\\\\~", "~ a~", "~a ~", "~~a ~~", "~\\ ~", "~a\\ ~",
    "~a\\", "~~a\\~~",
  ]
  for s in fixed {
    let cache = InlineScanCache::new(s)
    assert_eq(
      match_inline_code(s, 0, cache),
      ref_inline_code.match_prefix(s, from=0).map(f => f.end),
    )
    assert_eq(
      match_inline_br(s, 0, cache),
      ref_inline_br.match_prefix(s, from=0).map(f => f.end),
    )
    assert_eq(
      match_inline_del(s, 0, cache),
      ref_inline_del.match_prefix(s, from=0).map(f => f.end),
    )
  }
  for _ in 0..<600 {
    let sc = "`" + gen_from_tokens(state, code_tokens, 10)
    let cc = InlineScanCache::new(sc)
    assert_eq(
      match_inline_code(sc, 0, cc),
      ref_inline_code.match_prefix(sc, from=0).map(f => f.end),
    )
    let sb = gen_from_tokens(state, br_tokens, 8)
    let cb = InlineScanCache::new(sb)
    assert_eq(
      match_inline_br(sb, 0, cb),
      ref_inline_br.match_prefix(sb, from=0).map(f => f.end),
    )
    let sd = "~" + gen_from_tokens(state, del_tokens, 10)
    let cd = InlineScanCache::new(sd)
    for pos in 0..<sd.length() {
      assert_eq(
        match_inline_del(sd, pos, cd),
        ref_inline_del.match_prefix(sd, from=pos).map(f => f.end),
      )
    }
  }
}

///|
test "differential: inline_tag and inline_autolink" {
  let state : Ref[UInt32] = { val: 0x23456789U, }
  let tag_fixed = [
    "<!-->",
    "<!--->",
    "<!---->",
    "<!-- a -- b -->",
    "<!-- unclosed",
    "</a>",
    "</a:b-c \t\n>",
    "</1a>",
    "<a>",
    "<a/>",
    "<a />",
    "<a b=c>",
    "<a b=c/>",
    "<a b=/>",
    "<a b=\"c\" d='e' f=g>",
    "<a b=\"c\"d>",
    "<a b=>",
    "<a b = 'x' />",
    "<a\u{a0}b=c>",
    "<?xml a?>",
    "<?unclosed",
    "<!DOCTYPE html>",
    "<!A >",
    "<!A>",
    "<![CDATA[a]]>",
    "<![CDATA[a]",
    "<https://example.com/a?b=1>",
    "<a+b-c.1:foo>",
    "<a:foo>",
    "<a1:>",
    "<" + "a".repeat(32) + ":x>",
    "<" + "a".repeat(33) + ":x>",
    "<user@example.com>",
    "<u.s+e_r@a-b.c-d.com>",
    "<a@b>",
    "<a@b-.c>",
    "<a@-b.c>",
    "<a@" + "b".repeat(63) + ".c>",
    "<a@" + "b".repeat(64) + ".c>",
    "<http://a b>",
    "<http://a\u{01}>",
    "<a b=c/ >",
    "<a b=c/d/>",
    "<a b=\"\" c=''>",
  ]
  for s in tag_fixed {
    let cache = InlineScanCache::new(s)
    assert_eq(
      match_inline_tag(s, 0, cache),
      ref_inline_tag.match_prefix(s, from=0).map(f => f.end),
    )
    assert_eq(
      match_inline_autolink(s, 0, cache),
      ref_inline_autolink.match_prefix(s, from=0).map(f => f.end),
    )
  }
  let tag_tokens = [
    "<", ">", "/", "!", "-", "?", "a", "A", "1", ":", "_", ".", " ", "\n", "=", "\"",
    "'", "`", "CDATA[", "]]>", "-->", "?>",
  ]
  let auto_tokens = [
    "<", ">", ":", "@", ".", "-", "+", "_", "a", "Z", "0", " ", "\t", "\u{05}",
  ]
  for _ in 0..<600 {
    let st = "<" + gen_from_tokens(state, tag_tokens, 10)
    let ct = InlineScanCache::new(st)
    for pos in 0..<st.length() {
      assert_eq(
        match_inline_tag(st, pos, ct),
        ref_inline_tag.match_prefix(st, from=pos).map(f => f.end),
      )
    }
    let sa = "<" + gen_from_tokens(state, auto_tokens, 12) + ">"
    let ca = InlineScanCache::new(sa)
    assert_eq(
      match_inline_autolink(sa, 0, ca),
      ref_inline_autolink.match_prefix(sa, from=0).map(f => f.end),
    )
  }
}

///|
test "differential: inline_url and backpedal_url" {
  let state : Ref[UInt32] = { val: 0x3456789aU, }
  let url_fixed = [
    "http://example.com/a(b).", "HTTPS://EXAMPLE.COM/x?y=1&amp;", "ftp://a-b.c/d",
    "www.example.com", "WWW.-a", "www..a", "http://", "a@b.c", "a@b.cd-", "a@b.c_d-",
    "a@b.c-.d", "a@b.c.d-", "a@b.c_", "a.b+c_d-e@f_g.h-i.j", "a@b_c.d-e", "http://a..",
    "http://a((b)", "http://a((b))", "http://a.&amp;.", "http://a&amp;&x;", "http://a&foo;",
    "http://a&foo;x", "http://a(b)!!", "!!!", "(((", "&a;", "&a;&b;", "(&a;", "(&a;)",
  ]
  for s in url_fixed {
    let cache = InlineScanCache::new(s)
    let got = match_inline_url(s, 0, cache)
    let want = ref_inline_url
      .match_prefix(s, from=0)
      .map(f => (f.end, f.group(2) == Some("@")))
    assert_eq(got, want)
    assert_eq(backpedal_url(s), ref_backpedal_fixed_point(s))
  }
  let url_tokens = [
    "http://", "https://", "FTP://", "www.", "a", "B", "0", ".", "-", "_", "@", "/",
    "<", " ", "!", "?", "(", ")", "&", ";", "'", "\"", "~",
  ]
  for _ in 0..<800 {
    let s = gen_from_tokens(state, url_tokens, 8)
    let cache = InlineScanCache::new(s)
    let got = match_inline_url(s, 0, cache)
    let want = ref_inline_url
      .match_prefix(s, from=0)
      .map(f => (f.end, f.group(2) == Some("@")))
    assert_eq(got, want)
    assert_eq(backpedal_url(s), ref_backpedal_fixed_point(s))
  }
}

///|
test "differential: inline_link, reflink, nolink, reflink_search, block_skip, inline_text" {
  let state : Ref[UInt32] = { val: 0x456789abU, }
  let link_fixed = [
    "[a](url)", "![a](url \"title\")", "[a](url 't\\'x')", "[a](url (t\\)x))",
    // Escaped quote/paren backtracking cases:
     "[a](b \"c\\\")", "[a](b (c\\))", "[a](b 'C:\\')", "[a](<b> 'c\\')", "[a](b \"c\\\" ) x\")",
    "[a](b \"c\\\\\")", "[a](b\"c\" \" )", "[a](b\"c\" \"d\"x)", "[a](b\"c\"\u{a0})",
    // Reflink search optional `[]` backtracking case:
     "[foo][](x)", "![foo][](x)", "x [foo][](x) y",
    // Angle-bracket and nested-bracket edge cases:
     "[a](<u\\>r>)", "[a](<u\nr>)", "[a](<u\\\nr>)", "[a](<u\\\rr>)", "[a](<u\\\u{2028}r>)",
    "[a](<>)", "[a](<x>y)", "[a](foo\"bar\")", "[a](u) \"t\")", "[a]()", "[a]( )",
    "[a [b]](u)", "[a `]` b](u)", "[a][b]", "![a][b]", "[a][]", "[a]", "[ ]", "[a](b)[c]",
    "x [a](b(c)) y `code` <tag> < notag>", "[a](b(c)d(e))", "[a](b((c)))", "<>",
    "<a<b>>", "hello  \nworld", "a   \nb", "  \nb", "a x@b", "ax@b", "```a", "~~~  \nb",
    "plain http://x", "plain www.x", "plain ftp://x", "plain_x", "a_b", "_b", "``~x",
  ]
  for s in link_fixed {
    let cache = InlineScanCache::new(s)
    let got_link = match_inline_link(s, 0, cache)
    let want_link = ref_inline_link
      .match_prefix(s, from=0)
      .map(f => {
        (f.end, f.group(1).unwrap_or("").length(), f.group(2).unwrap_or(""))
      })
    assert_eq(got_link, want_link)
    let got_ref = match_inline_reflink(s, 0)
    let want_ref = ref_inline_reflink
      .match_prefix(s, from=0)
      .map(f => (f.end, f.group(1).unwrap_or(""), f.group(2).unwrap_or("")))
    assert_eq(got_ref, want_ref)
    let got_no = match_inline_nolink(s, 0)
    let want_no = ref_inline_nolink
      .match_prefix(s, from=0)
      .map(f => (f.end, f.group(1).unwrap_or("")))
    assert_eq(got_no, want_no)
    let ref_close = build_ref_close_table(s)
    let link_close = build_link_close_table(s, ref_close)
    let next_non_ws = build_next_non_ws_table(s)
    let got_rs_tab = find_inline_reflink_search_with_tables(
      s, 0, ref_close, link_close, next_non_ws,
    )
    let want_rs = ref_inline_reflink_search
      .exec(s, from=0)
      .map(f => (f.start, f.end))
    assert_eq(got_rs_tab, want_rs)
    let got_bs = find_inline_block_skip(s, 0)
    let want_bs = ref_inline_block_skip
      .exec(s, from=0)
      .map(f => (f.start, f.end))
    assert_eq(got_bs, want_bs)
    assert_eq(
      match_inline_text(s, 0, cache),
      ref_inline_text.match_prefix(s, from=0).map(f => f.end),
    )
  }
  // Multi-char tokens weighted toward escaped title closers and `][](`.
  let link_tokens = [
    "[", "]", "(", ")", "!", "`", "\\", "\\\"", "\\'", "\\)", "][](", " )", " ",
    "\t", "\n", "\u{a0}", "<", ">", "\"", "'", "a", "1",
  ]
  let text_tokens = [
    "a", " ", "  ", "\n", "`", "~", "*", "_", "\\", "<", "!", "[", "@", ".", "http://",
    "https://", "ftp://", "www.", "x",
  ]
  for _ in 0..<800 {
    let sl = gen_from_tokens(state, link_tokens, 10)
    let cl = InlineScanCache::new(sl)
    let ref_close = build_ref_close_table(sl)
    let link_close = build_link_close_table(sl, ref_close)
    let next_non_ws = build_next_non_ws_table(sl)
    for pos in 0..<sl.length() {
      let got_link = match_inline_link(sl, pos, cl)
      let want_link = ref_inline_link
        .match_prefix(sl, from=pos)
        .map(f => {
          (f.end, f.group(1).unwrap_or("").length(), f.group(2).unwrap_or(""))
        })
      assert_eq(got_link, want_link)
      let got_rs_tab = find_inline_reflink_search_with_tables(
        sl, pos, ref_close, link_close, next_non_ws,
      )
      let want_rs = ref_inline_reflink_search
        .exec(sl, from=pos)
        .map(f => (f.start, f.end))
      assert_eq(got_rs_tab, want_rs)
    }
    let got_ref = match_inline_reflink(sl, 0)
    let want_ref = ref_inline_reflink
      .match_prefix(sl, from=0)
      .map(f => (f.end, f.group(1).unwrap_or(""), f.group(2).unwrap_or("")))
    assert_eq(got_ref, want_ref)
    let got_no = match_inline_nolink(sl, 0)
    let want_no = ref_inline_nolink
      .match_prefix(sl, from=0)
      .map(f => (f.end, f.group(1).unwrap_or("")))
    assert_eq(got_no, want_no)
    let got_bs = find_inline_block_skip(sl, 0)
    let want_bs = ref_inline_block_skip
      .exec(sl, from=0)
      .map(f => (f.start, f.end))
    assert_eq(got_bs, want_bs)

    let st = gen_from_tokens(state, text_tokens, 10)
    let ct = InlineScanCache::new(st)
    for pos in 0..<st.length() {
      assert_eq(
        match_inline_text(st, pos, ct),
        ref_inline_text.match_prefix(st, from=pos).map(f => f.end),
      )
    }
  }
}

///|
test "pathological inline inputs stay linear-time" {
  // Each of these was previously O(N^2) or O(N^3).
  assert_eq(
    markdown_to_html("[](".repeat(10000), true),
    "<p>" + "[](".repeat(10000) + "</p>",
  )
  assert_eq(
    markdown_to_html("[](".repeat(5000) + " " + "x".repeat(5000) + ")", true),
    "<p>" + "[](".repeat(5000) + " " + "x".repeat(5000) + ")</p>",
  )
  assert_eq(
    markdown_to_html("a " + "<!--".repeat(20000), true),
    "<p>a " + "<!--".repeat(20000) + "</p>",
  )
  assert_eq(
    markdown_to_html("a_".repeat(50000), true),
    "<p>" + "a_".repeat(50000) + "</p>",
  )
  assert_eq(
    markdown_to_html("www.a" + ".".repeat(50000), true),
    "<p>www.a" + ".".repeat(50000) + "</p>",
  )
  assert_eq(
    markdown_to_html("www.a" + "&a;".repeat(20000), true),
    "<p>www.a" + "&a;".repeat(20000) + "</p>",
  )
  assert_eq(
    markdown_to_html("~a ".repeat(30000) + "\\x", true),
    "<p>" + "~a ".repeat(30000) + "\\x</p>",
  )
  assert_eq(
    markdown_to_html("~a ".repeat(30000) + "\\", true),
    "<p>" + "~a ".repeat(30000) + "\\</p>",
  )
  assert_eq(
    markdown_to_html("~~a ".repeat(30000) + "\\", true),
    "<p>" + "~~a ".repeat(30000) + "\\</p>",
  )
  assert_eq(
    markdown_to_html(
      "[x]: /u\n\n" + "\\[".repeat(5000) + "[x]][" + " ".repeat(5000) + "]",
      true,
    ),
    "[x]: /u\n\n<p>" + "[".repeat(5000) + "[x]][" + " ".repeat(5000) + "]</p>",
  )
  assert_eq(
    markdown_to_html("[x]: /u\n\n[" + "\\[".repeat(50000), true),
    "[x]: /u\n\n<p>[" + "[".repeat(50000) + "</p>",
  )
  assert_eq(
    markdown_to_html("a " + "``".repeat(10000), true),
    "<p>a " + "``".repeat(10000) + "</p>",
  )
  // Reflink masking with `foo` defined and `[foo][](x)` (backtracks `[]`).
  assert_eq(
    markdown_to_html("[foo]: /u\n\n*[foo][](x)*", true),
    "[foo]: /u\n\n<p><em>[foo][](x)</em></p>",
  )
  // Astral symbol after `\` mirrors marked's `lastIndex` skew in `masked`.
  let lexer : MdLexer = {
    links: Map([]),
    in_link: false,
    depth: 0,
    too_deep: false,
  }
  assert_eq(lexer.masked("\\\u{1f600}\\*"), "++\\*")
  assert_eq(lexer.masked("\\\u{1f600}\\\u{1f600}\\*"), "++\\\u{1f600}++")
}
