///|
test "trim" {
  inspect(@js.trim("\u{feff}\u{3000} a b\u{2028}\t"), content="a b")
  inspect(@js.trim("\u{200b}x"), content="\u{200b}x")
  inspect(@js.trim(""), content="")
}

///|
test "is_space" {
  for c in @js.WHITESPACE {
    assert_true(@js.is_space(c))
  }
  assert_false(@js.is_space('\u{200b}'))
  assert_false(@js.is_space('\u{85}'))
}
