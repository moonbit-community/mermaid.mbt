///|
test "element ids keep word characters and dashes" {
  inspect(safe_id("Check out!"), content="Check_out")
  inspect(safe_id("__a--b__"), content="a--b")
  inspect(safe_id("!!"), content="element")
}

///|
test "JSON tables list one row per leaf" {
  let value = parse_json_object(
    "{\"b\": 1, \"a\": [1, {\"c\": null}], \"e\": {}, \"s\": [\"x\", true], \"b\": 2.50}",
  ) catch {
    _ => abort("valid JSON")
  }
  inspect(
    flatten_json_rows(value)
    .map(row => "\{row.key}|\{row.accessible_key}|\{row.value}")
    .join("; "),
    content="b|b|2.5; a[0]|a[0]|1; a[1].c|a[1].c|null; e|e|{}; s|s|x; |s|true",
  )
}

///|
test "usecase lexer regex edge cases (backslash, case-folding, numbers, emoji)" {
  let tokens = usecase_grammar.tokenize(
    "usecase-beta\nA ..> :Include B\nA ..> :EXTEND C\n1.px 1.5px .5em \\, \\ 😀",
  )
  let kinds = tokens.map(t => "\{t.name}:\{t.image}")
  assert_true(kinds.contains("INCLUDE:Include"))
  assert_true(kinds.contains("EXTEND:EXTEND"))
  assert_true(kinds.contains("IDENTIFIER:1"))
  assert_true(kinds.contains("DOT:."))
  assert_true(kinds.contains("IDENTIFIER:px"))
  assert_true(kinds.contains("NUMBER:1.5px"))
  assert_true(kinds.contains("NUMBER:.5em"))
  assert_true(kinds.contains("CSS_ESCAPED_COMMA:\\,"))
  assert_true(kinds.contains("LABEL_PUNCTUATION:\\"))
  assert_true(kinds.contains("LABEL_SYMBOL:😀"))
}
