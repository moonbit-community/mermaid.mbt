///|
test "match_name_with_spaces and match_wardley_int parity" {
  // Rejects title\s, accTitle, accDescr; allows titlebar.
  assert_eq(match_name_with_spaces("title foo"), None)
  assert_eq(match_name_with_spaces("title\u{a0}foo"), None)
  assert_eq(match_name_with_spaces("accTitle: x"), None)
  assert_eq(match_name_with_spaces("accDescr: x"), None)
  assert_eq(match_name_with_spaces("titlebar"), Some(8))
  // Stops before `->`, allows `-` not followed by `>`, handles multi-word names.
  let s1 = "Web App-1 (v2) -> DB"
  assert_eq(
    s1[:match_name_with_spaces(s1).unwrap()].to_owned(),
    "Web App-1 (v2)",
  )
  let s2 = "foo-bar->baz"
  assert_eq(s2[:match_name_with_spaces(s2).unwrap()].to_owned(), "foo-bar")
  let s3 = "foo- bar"
  assert_eq(s3[:match_name_with_spaces(s3).unwrap()].to_owned(), "foo- bar")
  // INT backtracking on trailing dot.
  assert_eq(match_wardley_int("0"), Some(1))
  assert_eq(match_wardley_int("0."), Some(1))
  assert_eq(match_wardley_int("1."), None)
  assert_eq(match_wardley_int("12."), Some(1))
  assert_eq(match_wardley_int("123"), Some(3))
}
