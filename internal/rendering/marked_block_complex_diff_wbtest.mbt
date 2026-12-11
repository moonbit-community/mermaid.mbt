// Differential tests for the 6 multi-line block matchers in
// `marked_block_complex.mbt` against the original `@jsregex` rules.

///|
let ref_block_blockquote : @jsregex.Regex = md_rule(
  (
    #|^( {0,3}> ?(([^\n]+(?:\n(?! {0,3}((?:-[\t ]*){3,}|(?:_[ \t]*){3,}|(?:\*[ \t]*){3,})(?:\n+|$)| {0,3}#{1,6}(?:\s|$)| {0,3}>| {0,3}(?:`{3,}(?=[^`\n]*\n)|~{3,})[^\n]*\n| {0,3}(?:[*+-]|1[.)]) |<\/?(?:address|article|aside|base|basefont|blockquote|body|caption|center|col|colgroup|dd|details|dialog|dir|div|dl|dt|fieldset|figcaption|figure|footer|form|frame|frameset|h[1-6]|head|header|hr|html|iframe|legend|li|link|main|menu|menuitem|meta|nav|noframes|ol|optgroup|option|p|param|search|section|summary|table|tbody|td|tfoot|th|thead|title|tr|track|ul)(?: +|\n|\/?>)|<(?:script|pre|style|textarea|!--)| +\n)[^\n]+)*)|[^\n]*)(?:\n|$))+
  ),
)

///|
let ref_block_html : @jsregex.Regex = md_rule(
  (
    #|^ {0,3}(?:<(script|pre|style|textarea)[\s>][\s\S]*?(?:<\/\1>[^\n]*\n+|$)|<!--(?:-?>|[\s\S]*?(?:-->|$))[^\n]*(\n+|$)|<\?[\s\S]*?(?:\?>\n*|$)|<![A-Z][\s\S]*?(?:>\n*|$)|<!\[CDATA\[[\s\S]*?(?:\]\]>\n*|$)|<\/?(address|article|aside|base|basefont|blockquote|body|caption|center|col|colgroup|dd|details|dialog|dir|div|dl|dt|fieldset|figcaption|figure|footer|form|frame|frameset|h[1-6]|head|header|hr|html|iframe|legend|li|link|main|menu|menuitem|meta|nav|noframes|ol|optgroup|option|p|param|search|section|summary|table|tbody|td|tfoot|th|thead|title|tr|track|ul)(?: +|\n|\/?>)[\s\S]*?(?:(?:\n[ \t]*)+\n|$)|<(?!script|pre|style|textarea)([a-z][\w-]*)(?: +[a-zA-Z:_][\w.:-]*(?: *= *"[^"\n]*"| *= *'[^'\n]*'| *= *[^\s"'=<>`]+)?)*? *\/?>(?=[ \t]*(?:\n|$))[\s\S]*?(?:(?:\n[ \t]*)+\n|$)|<\/(?!script|pre|style|textarea)[a-z][\w-]*\s*>(?=[ \t]*(?:\n|$))[\s\S]*?(?:(?:\n[ \t]*)+\n|$))
  ),
  flags="i",
)

///|
let ref_block_def : @jsregex.Regex = md_rule(
  (
    #|^ {0,3}\[((?!\s*\])(?:\\[\s\S]|[^\[\]\\])+)\]: *(?:\n[ \t]*)?([^<\s][^\s]*|<.*?>)(?:(?: +(?:\n[ \t]*)?| *\n[ \t]*)((?:"(?:\\"?|[^"\\])*"|'[^'\n]*(?:\n[^'\n]+)*\n?'|\([^()]*\))))? *(?:\n+|$)
  ),
)

///|
let ref_block_table : @jsregex.Regex = md_rule(
  (
    #|^ *([^\n ].*)\n {0,3}((?:\| *)?:?-+:? *(?:\| *:?-+:? *)*(?:\| *)?)(?:\n((?:(?! *\n| {0,3}((?:-[\t ]*){3,}|(?:_[ \t]*){3,}|(?:\*[ \t]*){3,})(?:\n+|$)| {0,3}#{1,6}(?:\s|$)| {0,3}>|(?: {4}| {0,3}\t)[^\n]| {0,3}(?:`{3,}(?=[^`\n]*\n)|~{3,})[^\n]*\n| {0,3}(?:[*+-]|1[.)]) |<\/?(?:address|article|aside|base|basefont|blockquote|body|caption|center|col|colgroup|dd|details|dialog|dir|div|dl|dt|fieldset|figcaption|figure|footer|form|frame|frameset|h[1-6]|head|header|hr|html|iframe|legend|li|link|main|menu|menuitem|meta|nav|noframes|ol|optgroup|option|p|param|search|section|summary|table|tbody|td|tfoot|th|thead|title|tr|track|ul)(?: +|\n|\/?>)|<(?:script|pre|style|textarea|!--)).*(?:\n|$))*)\n*|$)
  ),
)

///|
let ref_block_lheading : @jsregex.Regex = md_rule(
  (
    #|^(?!(?:[*+-]|\d{1,9}[.)]) |(?: {4}| {0,3}\t)| {0,3}(?:`{3,}|~{3,})| {0,3}>| {0,3}#{1,6}| {0,3}<[^\n>]+>\n| {0,3}\|?(?:[:\- ]*\|)+[\:\- ]*\n)((?:.|\n(?!\s*?\n|(?:[*+-]|\d{1,9}[.)]) |(?: {4}| {0,3}\t)| {0,3}(?:`{3,}|~{3,})| {0,3}>| {0,3}#{1,6}| {0,3}<[^\n>]+>\n| {0,3}\|?(?:[:\- ]*\|)+[\:\- ]*\n))+?)\n {0,3}(=+|-+) *(?:\n+|$)
  ),
)

///|
let ref_block_paragraph : @jsregex.Regex = md_rule(
  (
    #|^([^\n]+(?:\n(?! {0,3}((?:-[\t ]*){3,}|(?:_[ \t]*){3,}|(?:\*[ \t]*){3,})(?:\n+|$)| {0,3}#{1,6}(?:\s|$)| {0,3}>| {0,3}(?:`{3,}(?=[^`\n]*\n)|~{3,})[^\n]*\n| {0,3}(?:[*+-]|1[.)]) |<\/?(?:address|article|aside|base|basefont|blockquote|body|caption|center|col|colgroup|dd|details|dialog|dir|div|dl|dt|fieldset|figcaption|figure|footer|form|frame|frameset|h[1-6]|head|header|hr|html|iframe|legend|li|link|main|menu|menuitem|meta|nav|noframes|ol|optgroup|option|p|param|search|section|summary|table|tbody|td|tfoot|th|thead|title|tr|track|ul)(?: +|\n|\/?>)|<(?:script|pre|style|textarea|!--)| *([^\n ].*)\n {0,3}((?:\| *)?:?-+:? *(?:\| *:?-+:? *)*(?:\| *)?)(?:\n((?:(?! *\n| {0,3}((?:-[\t ]*){3,}|(?:_[ \t]*){3,}|(?:\*[ \t]*){3,})(?:\n+|$)| {0,3}#{1,6}(?:\s|$)| {0,3}>|(?: {4}| {0,3}\t)[^\n]| {0,3}(?:`{3,}(?=[^`\n]*\n)|~{3,})[^\n]*\n| {0,3}(?:[*+-]|1[.)]) |<\/?(?:address|article|aside|base|basefont|blockquote|body|caption|center|col|colgroup|dd|details|dialog|dir|div|dl|dt|fieldset|figcaption|figure|footer|form|frame|frameset|h[1-6]|head|header|hr|html|iframe|legend|li|link|main|menu|menuitem|meta|nav|noframes|ol|optgroup|option|p|param|search|section|summary|table|tbody|td|tfoot|th|thead|title|tr|track|ul)(?: +|\n|\/?>)|<(?:script|pre|style|textarea|!--)).*(?:\n|$))*)\n*|$)| +\n)[^\n]+)*)
  ),
)

///|
test "differential: block_html and block_def" {
  let state : Ref[UInt32] = { val: 0x789abcdeU, }
  let html_fixed = [
    "<script>a</script>\n\nb", "<SCRIPT>\na</ScRiPt>foo\nbar", "<script>a</script>tail",
    "<script>unclosed", "<scripts>x\n\ny", "<pre\u{a0}x></pre>\ny", "<!-->a\n\nb",
    "<!--->a\nb", "<!-- a -->b\n\nc", "<!-- unclosed", "<?xml a?>\n\nb", "<?unclosed",
    "<!DOCTYPE html>\n\nb", "<!a b>\nc", "<![CDATA[x]]>\n\ny", "<![cdata[x]]>\ny",
    "<div>\na\n \n\t\nb", "<DIV>\na\n\nb", "</div/>\na\n\nb", "<span a=b c=\"d\" e='f'> \t\nx\n\ny",
    "<span a=\"b\nc\">\nx", "</span> \n\ny", "</script>\nx", "</scripts>\nx", "<x a=b/> trailing\n\ny",
  ]
  for s in html_fixed {
    assert_eq(
      match_block_html(s, 0),
      ref_block_html.match_prefix(s, from=0).map(f => f.end),
    )
  }
  let def_fixed = [
    "[a]: /u", "[a]: /u \"title\"", "[a]: /u \"t\\\"\"", "[a]: /u \"t\\\"", "[a]: /u 't1\nt2'\n",
    "[a]: /u 't1\n\nt2'\n", "[a]: /u 't1\n'\n", "[a]: /u (t)\n\nx", "[a]: /u (t(x))\n",
    "[a]: <x>y>", "[a]: <x>y> \"t\"", "[a]:\n  /u\n  \"t\" extra\nnext", "[a]: /u  \n  (ok)  \n\nnext",
    "[ ]: /u", "[a\\]b]: /u", "    [a]: /u",
  ]
  for s in def_fixed {
    assert_eq(
      match_block_def(s, 0),
      ref_block_def
      .match_prefix(s, from=0)
      .map(f => (f.end, f.group(1).unwrap_or(""))),
    )
  }
  let html_tokens = [
    " ", "   ", "<", ">", "/", "!", "-", "?", "script", "PRE", "div", "DIV", "span",
    "scripts", "a", "=", "\"", "'", "\n", "\t", "-->", "?>", "]]>", "<![cdata[",
  ]
  let def_tokens = [
    " ", "   ", "[", "]", ":", "<", ">", "\"", "'", "(", ")", "\\", "\\\"", "\n",
    "\t", "a", "u",
  ]
  for _ in 0..<600 {
    let sh = gen_from_tokens(state, html_tokens, 8)
    assert_eq(
      match_block_html(sh, 0),
      ref_block_html.match_prefix(sh, from=0).map(f => f.end),
    )
    let sd = "[" + gen_from_tokens(state, def_tokens, 10)
    assert_eq(
      match_block_def(sd, 0),
      ref_block_def
      .match_prefix(sd, from=0)
      .map(f => (f.end, f.group(1).unwrap_or(""))),
    )
  }
}

///|
test "differential: block_table, block_lheading, block_blockquote, block_paragraph" {
  let state : Ref[UInt32] = { val: 0x89abcdefU, }
  let fixed = [
    "a|b\n-|-\nc|d\n\ne", " a | b \n | :--: | --- | \nc|d\n   \ne", "a|b\n-|-\n    code\ne",
    "a|b\n-|-\n<div>\ne", "a|b\n-|-\n<DIV>\ne", "a|b\n-|-\nc\u{2028}d\ne", "a\n---",
    "a\nb\n===\n\nc", "a\n\n===", "\na\n===", "|\na\n===", "<a>\nb\n===", "- a\n===",
    "####### x\n===", "> a\nb\n> c\n\nd", "> a\n# h", "> a\n<div>\nb", "> a\n<DIV>\nb",
    "> a\n1. b", "> a\n2. b", "> a\n \nb", ">\n>", "a\nb\nc", "a\n  \nb", "a\nb|c\n-|-\nd",
    "a\n```x\nc", "a\n```x`y\nc", "a\n```x", "a\n---", "a\n<script>x", "a\n<SCRIPT>x",
    "1234567890. x\n===", "123456789. x\n===",
  ]
  for s in fixed {
    let got_tbl = match_block_table(s, 0)
    let want_tbl = ref_block_table
      .match_prefix(s, from=0)
      .map(f => (f.end, f.group(1).unwrap_or(""), f.group(2).unwrap_or("")))
    assert_eq(got_tbl, want_tbl)
    assert_eq(
      match_block_lheading(s, 0),
      ref_block_lheading.match_prefix(s, from=0).map(f => f.end),
    )
    assert_eq(
      match_block_blockquote(s, 0),
      ref_block_blockquote.match_prefix(s, from=0).map(f => f.end),
    )
    assert_eq(
      match_block_paragraph(s, 0),
      ref_block_paragraph.match_prefix(s, from=0).map(f => f.end),
    )
  }
  let block_tokens = [
    "a", "b", " ", "  ", "   ", "    ", "\t", "\n", ">", "> ", "#", "## ", "-", "---",
    "===", "|", ":", "1. ", "2. ", "- ", "```", "~~~", "`", "<div>", "<DIV>", "<script>",
    "<!--", "<a>", "\r", "\u{0b}", "\u{0c}", "\u{a0}", "\u{2028}",
  ]
  for _ in 0..<800 {
    let s = gen_from_tokens(state, block_tokens, 9)
    let got_tbl = match_block_table(s, 0)
    let want_tbl = ref_block_table
      .match_prefix(s, from=0)
      .map(f => (f.end, f.group(1).unwrap_or(""), f.group(2).unwrap_or("")))
    assert_eq(got_tbl, want_tbl)
    assert_eq(
      match_block_lheading(s, 0),
      ref_block_lheading.match_prefix(s, from=0).map(f => f.end),
    )
    assert_eq(
      match_block_blockquote(s, 0),
      ref_block_blockquote.match_prefix(s, from=0).map(f => f.end),
    )
    assert_eq(
      match_block_paragraph(s, 0),
      ref_block_paragraph.match_prefix(s, from=0).map(f => f.end),
    )
  }
}
