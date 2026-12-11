// Regression and linear-time stress tests for the hand-written Marked.js
// inline and block scanners in `marked_inline_rules.mbt`,
// `marked_block_rules.mbt`, and `marked_block_complex.mbt`.

///|
test "marked inline scanner edge cases" {
  // Escapes, <a> tags, space collapsing
  assert_eq(match_inline_escape("\\*", 0), Some(('*', 2)))
  assert_eq(match_inline_escape("\\a", 0), None)
  assert_eq(is_a_tag_start("<A href>"), true)
  assert_eq(is_a_tag_start("<a>"), false)
  assert_eq(is_a_tag_end("</A>"), true)
  assert_eq(is_a_tag_end("</a >"), false)
  assert_eq(collapse_js_spaces("a  \t\n\u{a0}\u{3000}\u{feff}b"), "a b")

  // Code spans, line breaks, strikethroughs
  let c1 = InlineScanCache::new("`` ` ``")
  assert_eq(match_inline_code("`` ` ``", 0, c1), Some(7))
  let c2 = InlineScanCache::new("```a``")
  assert_eq(match_inline_code("```a``", 0, c2), None)
  let c3 = InlineScanCache::new("  \na")
  assert_eq(match_inline_br("  \na", 0, c3), Some(3))
  let c4 = InlineScanCache::new("  \n \t")
  assert_eq(match_inline_br("  \n \t", 0, c4), None)
  let c5 = InlineScanCache::new("~a\\~b~")
  assert_eq(match_inline_del("~a\\~b~", 0, c5), Some(6))
  let c6 = InlineScanCache::new("~a\\~~")
  assert_eq(match_inline_del("~a\\~~", 0, c6), Some(5))
  let c7 = InlineScanCache::new("~~~a~~~")
  assert_eq(match_inline_del("~~~a~~~", 0, c7), None)

  // Tags & autolinks
  let ct1 = InlineScanCache::new("<!-->")
  assert_eq(match_inline_tag("<!-->", 0, ct1), Some(5))
  let ct2 = InlineScanCache::new("<!--->")
  assert_eq(match_inline_tag("<!--->", 0, ct2), Some(6))
  let ct3 = InlineScanCache::new("<a b=c/d/>")
  assert_eq(match_inline_tag("<a b=c/d/>", 0, ct3), Some(10))
  let ct4 = InlineScanCache::new("<a b=>")
  assert_eq(match_inline_tag("<a b=>", 0, ct4), None)
  let ca1 = InlineScanCache::new("<https://example.com/a?b=1>")
  assert_eq(
    match_inline_autolink("<https://example.com/a?b=1>", 0, ca1),
    Some(27),
  )
  let ca2 = InlineScanCache::new("<user@example.com>")
  assert_eq(match_inline_autolink("<user@example.com>", 0, ca2), Some(18))
  let ca3 = InlineScanCache::new("<a@b-.c>")
  assert_eq(match_inline_autolink("<a@b-.c>", 0, ca3), None)

  // Bare URLs and backpedal fixed point
  let cu1 = InlineScanCache::new("a@b.cd-")
  assert_eq(match_inline_url("a@b.cd-", 0, cu1), Some((5, true)))
  let cu2 = InlineScanCache::new("a@b.c-.d")
  assert_eq(match_inline_url("a@b.c-.d", 0, cu2), None)
  assert_eq(backpedal_url("http://a.&amp;."), "http://a")
  assert_eq(backpedal_url("http://a&amp;&x;"), "http://a")
  assert_eq(backpedal_url("http://a((b))"), "http://a((b)")
  assert_eq(backpedal_url("&a;&b;"), "a")
  assert_eq(backpedal_url("(&a;)"), "(&a;)")

  // Links: escaped quote/paren backtracking and angle-bracket destinations
  let cl1 = InlineScanCache::new("[a](b \"c\\\")")
  assert_eq(match_inline_link("[a](b \"c\\\")", 0, cl1), Some((11, 1, "b")))
  let cl2 = InlineScanCache::new("[a](b (c\\))")
  assert_eq(match_inline_link("[a](b (c\\))", 0, cl2), Some((11, 1, "b")))
  let cl3 = InlineScanCache::new("[a](b 'C:\\')")
  assert_eq(match_inline_link("[a](b 'C:\\')", 0, cl3), Some((12, 1, "b")))
  let cl4 = InlineScanCache::new("[a](<b> 'c\\')")
  assert_eq(match_inline_link("[a](<b> 'c\\')", 0, cl4), Some((13, 1, "<b>")))
  let cl5 = InlineScanCache::new("[a](b \"c\\\" ) x\"")
  assert_eq(
    match_inline_link("[a](b \"c\\\" ) x\"", 0, cl5),
    Some((12, 1, "b")),
  )
  let cl5b = InlineScanCache::new("[a](b \"c\\\" ) x\")")
  assert_eq(
    match_inline_link("[a](b \"c\\\" ) x\")", 0, cl5b),
    Some((16, 1, "b")),
  )
  let cl6 = InlineScanCache::new("[a](b\"c\" \" )")
  assert_eq(match_inline_link("[a](b\"c\" \" )", 0, cl6), Some((12, 1, "b\"c")))
  let cl7 = InlineScanCache::new("[a](<u\\\u{2028}r>)")
  assert_eq(
    match_inline_link("[a](<u\\\u{2028}r>)", 0, cl7),
    Some((11, 1, "<u\\\u{2028}r>")),
  )

  // Reflink search optional `[]` backtracking on `[foo][](x)`
  let rs = "[foo][](x)"
  let rc = build_ref_close_table(rs)
  let lc = build_link_close_table(rs, rc)
  let nw = build_next_non_ws_table(rs)
  assert_eq(
    find_inline_reflink_search_with_tables(rs, 0, rc, lc, nw),
    Some((0, 5)),
  )
  assert_eq(
    markdown_to_html("[foo]: /u\n\n*[foo][](x)*", true),
    "[foo]: /u\n\n<p><em>[foo][](x)</em></p>",
  )

  // Astral symbol after `\` mirrors marked's `lastIndex` skew in `masked`
  let lexer : MdLexer = {
    links: Map([]),
    in_link: false,
    depth: 0,
    too_deep: false,
  }
  assert_eq(lexer.masked("\\\u{1f600}\\*"), "++\\*")
  assert_eq(lexer.masked("\\\u{1f600}\\\u{1f600}\\*"), "++\\\u{1f600}++")

  // inline_text stop boundaries
  let cx1 = InlineScanCache::new("a   \nb")
  assert_eq(match_inline_text("a   \nb", 0, cx1), Some(1))
  let cx2 = InlineScanCache::new("a x@b")
  assert_eq(match_inline_text("a x@b", 0, cx2), Some(2))
  let cx3 = InlineScanCache::new("plain http://x")
  assert_eq(match_inline_text("plain http://x", 0, cx3), Some(6))
}

///|
test "marked block scanner edge cases" {
  // Code indent alternative order and JS multiline terminators (\r, \u2028, \u2029)
  assert_eq(remove_code_indent("   \tx\n\ty\u{2028}\tz"), "\tx\ny\u{2028}z")
  assert_eq(strip_blockquote_markers("> a\u{2028} >\tb"), "a\u{2028}b")
  assert_eq(
    replace_blockquote_setext("a\n===\n---  \nb"),
    "a\n    ===\n    ---  \nb",
  )

  // Fences: mixed closer [~`]* * and lookahead (?=\n|$)
  assert_eq(match_block_fences("   ```a\n   ```~~~  \nnext", 0), Some(19))
  assert_eq(match_block_fences("```a`b\nc\n```", 0), None)
  assert_eq(match_block_fences("~~~~a`b\nc\n~~~~", 0), Some(14))

  // Headings: JS dot excludes \u2028; 7 `#` fails
  assert_eq(match_block_heading("   ### hi\u{2028}\n", 0), None)
  assert_eq(match_block_heading("####### x", 0), None)
  assert_eq(match_block_heading("######\u{a0}x\n\ny", 0), Some(10))

  // Lists: block_list vs list_item on `- \n`, 9- vs 10-digit markers
  assert_eq(match_block_list_bullet("- \n", 0), None)
  assert_eq(match_block_list_bullet("-\n", 0), Some("-"))
  assert_eq(match_block_list_bullet("123456789. a", 0), Some("123456789."))
  assert_eq(match_block_list_bullet("1234567890. a", 0), None)
  assert_eq(match_list_item("- \nnext", false, '-'.to_int()), Some((3, 1)))
  // `up_to` is `min(3, indent - 1)`: max leading spaces allowed before HR.
  assert_eq(list_starts_hr(" -\t-\t-", 1), false)
  assert_eq(list_starts_hr(" - - -", 1), true)

  // Block HTML: case-insensitive /i, last-line </script>, type-6 vs type-7
  assert_eq(match_block_html("<SCRIPT>\na</ScRiPt>foo\nbar", 0), Some(23))
  assert_eq(match_block_html("<script>a</script>tail", 0), Some(22))
  assert_eq(match_block_html("<scripts>x\n\ny", 0), None)
  assert_eq(match_block_html("<div>\na\n \n\t\nb", 0), Some(12))
  assert_eq(match_block_html("<span a=b> \t\nx\n\ny", 0), Some(16))
  assert_eq(match_block_html("<span a=b> x\n\ny", 0), None)

  // Block def: lazy <.*?>, escaped quote backtracking, fallback to no-title
  assert_eq(match_block_def("[a]: <x>y> \"t\"", 0), Some((14, "a")))
  assert_eq(match_block_def("[a]: /u \"t\\\"", 0), Some((12, "a")))
  assert_eq(match_block_def("[a]: /u \"a\\\" b\" junk\n", 0), None)
  assert_eq(
    match_block_def("[a]:\n  /u\n  \"t\" extra\nnext", 0),
    Some((10, "a")),
  )

  // Table, lheading, blockquote, paragraph interruption boundaries
  assert_eq(
    match_block_table("a|b\n-|-\nc\u{2028}d\ne", 0),
    Some((8, "a|b", "-|-")),
  )
  assert_eq(match_block_lheading("1234567890. x\n===", 0), Some(17))
  assert_eq(match_block_lheading("123456789. x\n===", 0), None)
  assert_eq(match_block_lheading("|\na\n===", 0), None)
  assert_eq(match_block_blockquote("> a\n<div>\nb", 0), Some(4))
  assert_eq(match_block_blockquote("> a\n<DIV>\nb", 0), Some(11))
  assert_eq(match_block_paragraph("a\nb|c\n-|-\nd", 0), Some(1))
  assert_eq(match_block_paragraph("a\n<script>x", 0), Some(1))
  assert_eq(match_block_paragraph("a\n<SCRIPT>x", 0), Some(11))
}

///|
test "pathological inline and block inputs stay linear-time" {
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
  // Block-level stress inputs: unclosed fence, large HTML block, long
  // multi-line paragraph without setext underline, and long table.
  let long_fence = "```\n" + "a\n".repeat(10000)
  assert_eq(markdown_to_html(long_fence, true), long_fence)
  let long_html = "<div>\n" + "a \n".repeat(10000)
  assert_eq(markdown_to_html(long_html, true), long_html)
  let long_table = "|a|b|\n|-|-|\n" + "|1|2|\n".repeat(5000)
  assert_eq(markdown_to_html(long_table, true), long_table)
}
