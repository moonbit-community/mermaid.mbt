// Differential tests verifying every hand-written simple block and list
// matcher in `marked_block_rules.mbt` matches the original `@jsregex` rules
// byte-for-byte on edge cases and randomized inputs.

///|
let ref_block_newline : @jsregex.Regex = md_rule(
  (
    #|^(?:[ \t]*(?:\n|$))+
  ),
)

///|
let ref_block_code : @jsregex.Regex = md_rule(
  (
    #|^((?: {4}| {0,3}\t)[^\n]+(?:\n(?:[ \t]*(?:\n|$))*)?)+
  ),
)

///|
let ref_block_fences : @jsregex.Regex = md_rule(
  (
    #|^ {0,3}(`{3,}(?=[^`\n]*(?:\n|$))|~{3,})([^\n]*)(?:\n|$)(?:|([\s\S]*?)(?:\n|$))(?: {0,3}\1[~`]* *(?=\n|$)|$)
  ),
)

///|
let ref_block_heading : @jsregex.Regex = md_rule(
  (
    #|^ {0,3}(#{1,6})(?=\s|$)(.*)(?:\n+|$)
  ),
)

///|
let ref_block_hr : @jsregex.Regex = md_rule(
  (
    #|^ {0,3}((?:-[\t ]*){3,}|(?:_[ \t]*){3,}|(?:\*[ \t]*){3,})(?:\n+|$)
  ),
)

///|
let ref_block_list : @jsregex.Regex = md_rule(
  (
    #|^( {0,3}(?:[*+-]|\d{1,9}[.)]))([ \t][^\n]+?)?(?:\n|$)
  ),
)

///|
let ref_code_remove_indent : @jsregex.Regex = md_rule(
  (
    #|^(?: {1,4}| {0,3}\t)
  ),
  flags="m",
)

///|
let ref_blockquote_start : @jsregex.Regex = md_rule("^ {0,3}>")

///|
let ref_blockquote_setext_replace : @jsregex.Regex = md_rule(
  (
    #|\n {0,3}((?:=+|-+) *)(?=\n|$)
  ),
)

///|
let ref_blockquote_setext_replace2 : @jsregex.Regex = md_rule(
  (
    #|^ {0,3}>[ \t]?
  ),
  flags="m",
)

///|
let ref_table_align_chars : @jsregex.Regex = md_rule(
  (
    #|^\||\| *$
  ),
)

///|
let ref_list_tabs : @jsregex.Regex = md_rule("^\\t+")

///|
let ref_blank_line : @jsregex.Regex = md_rule("^[ \\t]*$")

///|
test "differential: block_newline, block_code, remove_code_indent, block_fences, block_heading, block_hr" {
  let state : Ref[UInt32] = { val: 0x56789abcU, }
  let fixed = [
    "", " ", "\t", "\n", "  \n\t\n  ", "  \n  a", "    a", "    a\n  ", "    a\n  b",
    "    a\n    \n    b", "    \n", "     \n", "\t\n", "\ta\n", "   \ta\n  \n\tb\n",
    " \tx", "   \tx", "    \tx", "\tx\n   \ty\n  z", "```", "```\n", "```\n```",
    "```a\nb\n```", "```a\nb\n```  \nc", "```a`b\nc\n```", "````\n```\n````\n", "~~~\n~~~foo\n~~~",
    "   ```a\n   ```~~~  \nnext", "~~~~a`b\nc\n~~~~", "    ```\nc\n```", "#", "# ",
    "# a\n\nb", "######\u{a0}x", "####### x", "   ### hi\u{2028}\n", "---", "   - \t -  - \n\nx",
    "___\n", "* * *", "--", "- - - x", "    ---", "|", "|a|b| ", "||   ", "a|b",
    "| ", "> a", "   >a", "    >a", "a\n===\n---  \nb", "a\n   ===\n", "> a\n >\tb\n   >c\n    >d",
  ]
  for s in fixed {
    let want_nl = match ref_block_newline.match_prefix(s, from=0) {
      Some(f) if f.end > f.start => Some(f.end)
      _ => None
    }
    assert_eq(match_block_newline(s, 0), want_nl)
    assert_eq(
      match_block_code(s, 0),
      ref_block_code.match_prefix(s, from=0).map(f => f.end),
    )
    assert_eq(
      remove_code_indent(s),
      ref_code_remove_indent.replace_all(s, _ => ""),
    )
    assert_eq(
      match_block_fences(s, 0),
      ref_block_fences.match_prefix(s, from=0).map(f => f.end),
    )
    assert_eq(
      match_block_heading(s, 0),
      ref_block_heading.match_prefix(s, from=0).map(f => f.end),
    )
    assert_eq(
      match_block_hr(s, 0),
      ref_block_hr.match_prefix(s, from=0).map(f => f.end),
    )
    assert_eq(
      strip_table_align_chars(s),
      ref_table_align_chars.replace_all(s, _ => ""),
    )
    assert_eq(
      is_blockquote_start(s),
      ref_blockquote_start.match_prefix(s) is Some(_),
    )
    assert_eq(
      replace_blockquote_setext(s),
      ref_blockquote_setext_replace.replace_all(s, f => {
        "\n    " + f.group(1).unwrap_or("")
      }),
    )
    assert_eq(
      strip_blockquote_markers(s),
      ref_blockquote_setext_replace2.replace_all(s, _ => ""),
    )
  }
  let tokens = [
    " ", "  ", "    ", "\t", "\n", "\r", "a", "`", "```", "~", "~~~", "#", "-", "_",
    "*", "=", ">", "|", "\u{a0}", "\u{2028}", "\u{2029}", "\u{feff}",
  ]
  for _ in 0..<800 {
    let s = gen_from_tokens(state, tokens, 10)
    let want_nl = match ref_block_newline.match_prefix(s, from=0) {
      Some(f) if f.end > f.start => Some(f.end)
      _ => None
    }
    assert_eq(match_block_newline(s, 0), want_nl)
    assert_eq(
      match_block_code(s, 0),
      ref_block_code.match_prefix(s, from=0).map(f => f.end),
    )
    assert_eq(
      remove_code_indent(s),
      ref_code_remove_indent.replace_all(s, _ => ""),
    )
    assert_eq(
      match_block_fences(s, 0),
      ref_block_fences.match_prefix(s, from=0).map(f => f.end),
    )
    assert_eq(
      match_block_heading(s, 0),
      ref_block_heading.match_prefix(s, from=0).map(f => f.end),
    )
    assert_eq(
      match_block_hr(s, 0),
      ref_block_hr.match_prefix(s, from=0).map(f => f.end),
    )
    assert_eq(
      strip_table_align_chars(s),
      ref_table_align_chars.replace_all(s, _ => ""),
    )
    assert_eq(
      replace_blockquote_setext(s),
      ref_blockquote_setext_replace.replace_all(s, f => {
        "\n    " + f.group(1).unwrap_or("")
      }),
    )
    assert_eq(
      strip_blockquote_markers(s),
      ref_blockquote_setext_replace2.replace_all(s, _ => ""),
    )
  }
}

///|
test "differential: list helpers and dynamic list rules" {
  let state : Ref[UInt32] = { val: 0x6789abcdU, }
  let list_fixed = [
    "-", "-\n", "- ", "- \n", "- a\n", "   1. a", "123456789. a", "1234567890. a",
    "1) a", "1) ", "1)\n", "*\ta\n", "+ a", "    - a", "\t\ta", "  \t  ", "   ```",
    "  ~~~", " # h", " <div >", " <A>", " <!--", " <1>", " <a\u{2028}>", " - - -",
    " -\t-\t-", " ***\n",
  ]
  for s in list_fixed {
    let want_bl = ref_block_list
      .match_prefix(s, from=0)
      .map(f => js_trim_text(f.group(1).unwrap_or("")))
    assert_eq(match_block_list_bullet(s, 0), want_bl)
    assert_eq(
      expand_list_leading_tabs(s),
      ref_list_tabs.replace_all(s, tabs => " ".repeat(3 * tabs.text().length())),
    )
    assert_eq(is_ascii_blank_line(s), ref_blank_line.match_prefix(s) is Some(_))
  }
  // Check dynamic list rules for every `up_to` in 0..=3.
  let tokens = [
    " ", "  ", "   ", "\t", "\n", "-", "*", "+", "1.", "123)", "0", "#", "```", "~~~",
    "<", ">", "!--", "a", "A", "_", "\u{2028}",
  ]
  for up_to in 0..<=3 {
    let u = up_to.to_string()
    let r_nb = md_rule(
      "^ {0,\{u}}(?:[*+-]|\\d{1,9}[.)])((?:[ \t][^\\n]*)?(?:\\n|$))",
    )
    let r_hr = md_rule(
      "^ {0,\{u}}((?:- *){3,}|(?:_ *){3,}|(?:\\* *){3,})(?:\\n+|$)",
    )
    let r_fences = md_rule("^ {0,\{u}}(?:```|~~~)")
    let r_head = md_rule("^ {0,\{u}}#")
    let r_html = md_rule("^ {0,\{u}}<(?:[a-z].*>|!--)", flags="i")
    let r_item_dash = md_rule("^( {0,3}\\-)((?:[\t ][^\\n]*)?(?:\\n|$))")
    let r_item_ord = md_rule("^( {0,3}\\d{1,9}\\.)((?:[\t ][^\\n]*)?(?:\\n|$))")
    for s in list_fixed {
      assert_eq(
        list_starts_next_bullet(s, up_to),
        r_nb.match_prefix(s) is Some(_),
      )
      assert_eq(list_starts_hr(s, up_to), r_hr.match_prefix(s) is Some(_))
      assert_eq(
        list_starts_fences(s, up_to),
        r_fences.match_prefix(s) is Some(_),
      )
      assert_eq(
        list_starts_heading(s, up_to),
        r_head.match_prefix(s) is Some(_),
      )
      assert_eq(list_starts_html(s, up_to), r_html.match_prefix(s) is Some(_))
    }
    for _ in 0..<250 {
      let s = gen_from_tokens(state, tokens, 8)
      assert_eq(
        match_block_list_bullet(s, 0),
        ref_block_list
        .match_prefix(s, from=0)
        .map(f => js_trim_text(f.group(1).unwrap_or(""))),
      )
      assert_eq(
        match_list_item(s, false, '-'.to_int()),
        r_item_dash
        .match_prefix(s, from=0)
        .map(f => (f.end, f.group(1).unwrap_or("").length())),
      )
      assert_eq(
        match_list_item(s, true, '.'.to_int()),
        r_item_ord
        .match_prefix(s, from=0)
        .map(f => (f.end, f.group(1).unwrap_or("").length())),
      )
      assert_eq(
        list_starts_next_bullet(s, up_to),
        r_nb.match_prefix(s) is Some(_),
      )
      assert_eq(list_starts_hr(s, up_to), r_hr.match_prefix(s) is Some(_))
      assert_eq(
        list_starts_fences(s, up_to),
        r_fences.match_prefix(s) is Some(_),
      )
      assert_eq(
        list_starts_heading(s, up_to),
        r_head.match_prefix(s) is Some(_),
      )
      assert_eq(list_starts_html(s, up_to), r_html.match_prefix(s) is Some(_))
    }
  }
}
