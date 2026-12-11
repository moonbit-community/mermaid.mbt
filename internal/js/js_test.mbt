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

///|
test "min and max follow Math.min and Math.max" {
  let neg_zero = -0.0
  let sign = (x : Double) => x.reinterpret_as_int64() < 0L
  assert_true(sign(@js.min(0.0, neg_zero)))
  assert_true(sign(@js.min(neg_zero, 0.0)))
  assert_false(sign(@js.max(0.0, neg_zero)))
  assert_false(sign(@js.max(neg_zero, 0.0)))
  assert_true(@js.min(1.0, @double.not_a_number).is_nan())
  assert_true(@js.max(@double.not_a_number, 1.0).is_nan())
  inspect(@js.min(1.0, 2.0), content="1")
  inspect(@js.max(1.0, 2.0), content="2")
}
