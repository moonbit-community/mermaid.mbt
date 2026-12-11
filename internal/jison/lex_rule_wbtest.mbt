///|
test "LexRule variants match expected lengths across offsets and edge cases" {
  // Literal & LiteralCI
  assert_eq(Literal("").match_len("", 0), Some(0))
  assert_eq(Literal("").match_len("abc", 2), Some(0))
  assert_eq(Literal("foo").match_len("foo", 0), Some(3))
  assert_eq(Literal("foo").match_len("FOO", 0), None)
  assert_eq(Literal("foo").match_len("xfoo", 1), Some(3))
  assert_eq(LiteralCI("foo").match_len("FoO!", 0), Some(3))
  // JS non-/u `/i` does not fold Kelvin sign (U+212A) or long s (U+017F) to ASCII.
  assert_eq(LiteralCI("k").match_len("K", 0), Some(1))
  assert_eq(LiteralCI("k").match_len("\u{212a}", 0), None)
  assert_eq(LiteralCI("s").match_len("S", 0), Some(1))
  assert_eq(LiteralCI("s").match_len("\u{017f}", 0), None)

  // Word & WordCI (ECMAScript ASCII `\b`)
  assert_eq(Word("foo").match_len("foo", 0), Some(3))
  assert_eq(Word("foo").match_len("foo ", 0), Some(3))
  assert_eq(Word("foo").match_len("foo-bar", 0), Some(3))
  assert_eq(Word("foo").match_len("fooé", 0), Some(3))
  assert_eq(Word("foo").match_len("foo\u{1f600}", 0), Some(3))
  assert_eq(Word("foo").match_len("fooBar", 0), None)
  assert_eq(Word("foo").match_len("foo_1", 0), None)
  assert_eq(Word("foo").match_len("xfoo ", 1), Some(3))
  // After a non-word char, `\b` succeeds only before a word char.
  assert_eq(Word("-->").match_len("-->a", 0), Some(3))
  assert_eq(Word("-->").match_len("--> ", 0), None)
  assert_eq(Word("-->").match_len("-->", 0), None)
  assert_eq(WordCI("sankey-beta").match_len("SANKEY-BETA!", 0), Some(11))
  assert_eq(WordCI("sankey-beta").match_len("sankey-beta2", 0), None)

  // Regex & RegexWord (including non-zero offsets and mixed case)
  assert_eq(Regex(re"^[a-z]+").match_len("fooBar", 0), Some(3))
  assert_eq(Regex(re"^[a-z]+").match_len("FOO", 0), None)
  assert_eq(Regex(re"^[a-z]+").match_len("1foo", 1), Some(3))
  let rw = RegexWord(re"^[tT][iI][mM][eE][lL][iI][nN][eE][ \t]+[lL][rR]")
  assert_eq(rw.match_len("timeline  LR", 0), Some(12))
  assert_eq(rw.match_len("timeline  LR!", 0), Some(12))
  assert_eq(rw.match_len("xTIMELINE\tlr ", 1), Some(11))
  assert_eq(rw.match_len("timeline\tLRx", 0), None)

  // Mid-surrogate offset safety (emoji is 2 UTF-16 code units)
  assert_eq(Literal("a").match_len("\u{1f600}a", 1), None)
  assert_eq(Literal("a").match_len("\u{1f600}a", 2), Some(1))
  assert_eq(Regex(re"^a").match_len("\u{1f600}a", 1), None)
  assert_eq(Regex(re"^a").match_len("\u{1f600}a", 2), Some(1))

  // Matcher & Eof
  let comment = Matcher(rest => {
    if rest.has_prefix("%%") && !rest.has_prefix("%%{") {
      let mut i = 2
      while i < rest.length() && rest.code_unit_at(i).to_int() != '\n'.to_int() {
        i += 1
      }
      Some(i)
    } else {
      None
    }
  })
  assert_eq(comment.match_len("%% a\nb", 0), Some(4))
  assert_eq(comment.match_len("%%", 0), Some(2))
  assert_eq(comment.match_len("%% eof", 0), Some(6))
  assert_eq(comment.match_len("%%{init}", 0), None)
  assert_eq(Eof.match_len("", 0), Some(0))
  assert_eq(Eof.match_len("a", 0), None)
  assert_eq(Eof.match_len("a", 1), Some(0))

  // followed_by & not_followed_by (positive, negative, and EOF cases)
  let single_quote = Literal("\"").not_followed_by(Literal("\""))
  assert_eq(single_quote.match_len("\"a", 0), Some(1))
  assert_eq(single_quote.match_len("\"", 0), Some(1))
  assert_eq(single_quote.match_len("\"\"", 0), None)
  assert_eq(single_quote.match_len("a", 0), None)
  let one_rel = Literal("1").followed_by(Regex(re"^(?:--|\.\.|\.-|-\.)"))
  assert_eq(one_rel.match_len("1--", 0), Some(1))
  assert_eq(one_rel.match_len("1..", 0), Some(1))
  assert_eq(one_rel.match_len("1x", 0), None)
  assert_eq(one_rel.match_len("1", 0), None)
  assert_eq(one_rel.match_len("2--", 0), None)
}

///|
test "Grammar::from_rules respects non-flex first-match, flex longest-match, tie-breaking, and yylineno" {
  // Simple grammar: S -> TOK TOK
  let make_grammar = (
    rules : Array[LexRule],
    lex_ops : Array[Array[LexOp]],
    flex : Bool,
  ) => {
    let ids : Array[Int32] = []
    for i in 0..<rules.length() {
      ids.push(i)
    }
    Grammar::from_rules(
      symbols=["$accept", "$end", "error", "S", "TOK"],
      terminals=[2, 4],
      productions=[0, 0, 3, 2],
      table=[2, 3, 0, 1, 4, 1, 2, 1, 1, 3, 0, 1, 4, 1, 3, 1, 1, 2, 1],
      default_actions=[],
      rules~,
      conditions={ "INITIAL": ids },
      lex_ops~,
      flex~,
    )
  }
  let rules = [Literal("a"), Literal("ab"), Literal("b"), Eof]
  let ops = [
    [Return("TOK")],
    [Return("TOK")],
    [Return("TOK")],
    [Return("$end")],
  ]
  // Non-flex: first rule wins -> `"ab"` lexes as `"a"` then `"b"`.
  assert_eq(
    make_grammar(rules, ops, false).parse("ab", empty="", token=s => s, reduce=r => {
      Some(r.values[0] + "|" + r.values[1])
    }),
    "a|b",
  )
  // Flex: longest rule wins -> `"abb"` lexes as `"ab"` then `"b"`.
  assert_eq(
    make_grammar(rules, ops, true).parse("abb", empty="", token=s => s, reduce=r => {
      Some(r.values[0] + "|" + r.values[1])
    }),
    "ab|b",
  )
  // Flex tie-breaking & zero-length rule: earlier rule wins on equal length;
  // longer rule beats a zero-length rule.
  let tie_rules = [
    Eof,
    Matcher(_ => Some(0)),
    Literal("ab"),
    Regex(re"^ab"),
    Literal("\n\nb"),
  ]
  let tie_ops = [
    [Return("$end")],
    [Custom(0), Return("TOK")],
    [Custom(1), Return("TOK")],
    [Custom(2), Return("TOK")],
    [Return("TOK")],
  ]
  let mut line_at_reduce = 0
  let res = make_grammar(tie_rules, tie_ops, true).parse(
    "ab\n\nb",
    empty="",
    token=s => s,
    hook=(id, lex) => {
      lex.set_text("\{id}:\{lex.text()}")
      Continue
    },
    reduce=r => {
      line_at_reduce = r.line
      Some(r.values[0] + "|" + r.values[1])
    },
  )
  assert_eq(res, "1:ab|\n\nb")
  assert_eq(line_at_reduce, 3)

  // Surrogate pair split across two 1-code-unit Matcher tokens (exercises `unsafe_view`).
  let single_unit = Matcher(rest => if rest.is_empty() { None } else { Some(1) })
  let split_rules = [single_unit, Eof]
  let split_ops = [[Return("TOK")], [Return("$end")]]
  let emoji_res = make_grammar(split_rules, split_ops, false).parse(
    "\u{1f600}",
    empty="",
    token=s => s.length().to_string(),
    reduce=r => Some(r.values[0] + "+" + r.values[1]),
  )
  assert_eq(emoji_res, "1+1")
}
