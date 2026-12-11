///|
test "LexRule variants match equivalent JS regexes across offsets and edge cases" {
  let check = (
    rule : LexRule,
    pattern : String,
    flags : String,
    inputs : Array[String],
  ) => {
    let legacy = Legacy(try! @jsregex.Regex::compile(pattern, flags~))
    for s in inputs {
      for at in 0..<=s.length() {
        assert_eq(rule.match_len(s, at), legacy.match_len(s, at))
      }
    }
  }
  let samples = [
    "", "foo", "FOO", "fooBar", "foo-bar", "foo_1", "foo ", "xfoo ", "fooé", "foo\u{1f600}",
    "-->a", "--> ", "sankey-beta", "SANKEY-BETA!", "sankey-beta2", "timeline  LR",
    "timeline\tTDx", "\"\"", "\"a", "1--", "1..", "1x", "%%{a}", "%% a\n", "\u{1f600}a",
  ]
  check(Literal(""), "^(?:)", "", samples)
  check(Literal("foo"), "^(?:foo)", "", samples)
  check(LiteralCI("foo"), "^(?:foo)", "i", samples)
  check(Word("foo"), "^(?:foo\\b)", "", samples)
  check(Word("-->"), "^(?:-->\\b)", "", samples)
  check(WordCI("sankey-beta"), "^(?:sankey-beta\\b)", "i", samples)
  check(Regex(re"^[a-z]+"), "^(?:[a-z]+)", "", samples)
  check(
    RegexWord(re"^[tT][iI][mM][eE][lL][iI][nN][eE][ \t]+[lL][rR]"),
    "^(?:timeline[ \\t]+LR\\b)",
    "i",
    samples,
  )
  check(
    Matcher(rest => {
      if rest.has_prefix("%%") && !rest.has_prefix("%%{") {
        let mut i = 2
        while i < rest.length() && rest.code_unit_at(i) != '\n' {
          i += 1
        }
        Some(i)
      } else {
        None
      }
    }),
    "^(?:%%(?!\\{)[^\\n]*)",
    "",
    samples,
  )
  check(Eof, "^(?:$)", "", samples)
  check(
    Literal("\"").not_followed_by(Literal("\"")),
    "^(?:(\\u0022)(?!(\\u0022)))",
    "i",
    samples,
  )
  check(
    Literal("1").followed_by(Regex(re"^(?:--|\.\.|\.-|-\.)")),
    "^(?:1(?=(--|\\.\\.|\\.-|-\\.)))",
    "i",
    samples,
  )
  // Non-ASCII case-folding edge case: JS `/i` without `/u` does not fold
  // Kelvin sign (U+212A) or long s (U+017F) to ASCII `k`/`s`.
  check(LiteralCI("k"), "^(?:k)", "i", ["k", "K", "\u{212a}"])
  check(LiteralCI("s"), "^(?:s)", "i", ["s", "S", "\u{017f}"])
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

  // Mixed Legacy + typed rules with a surrogate pair split across two `.` matches.
  let legacy_dot = Legacy(try! @jsregex.Regex::compile("^(?:.)"))
  let mixed_rules = [legacy_dot, Eof]
  let mixed_ops = [[Return("TOK")], [Return("$end")]]
  let emoji_res = make_grammar(mixed_rules, mixed_ops, false).parse(
    "\u{1f600}",
    empty="",
    token=s => s.length().to_string(),
    reduce=r => Some(r.values[0] + "+" + r.values[1]),
  )
  assert_eq(emoji_res, "1+1")
}
