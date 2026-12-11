///|
test "match_bare_name stops before valid annotations and handles emoji" {
  assert_eq(match_bare_name(":::cls"), None)
  assert_eq(match_bare_name("icon(a)"), None)
  assert_eq(match_bare_name("## desc"), None)
  assert_eq(match_bare_name(" foo"), None)
  assert_eq(match_bare_name("\"q\""), None)
  // Stops right before valid annotation separator.
  let s1 = "foo 😀   :::cls"
  assert_eq(s1[:match_bare_name(s1).unwrap()].to_owned(), "foo 😀")
  // Non-identifier after `:::` does not start CLASS_ANNOTATION, so consumed.
  let s2 = "foo  :::123"
  assert_eq(s2[:match_bare_name(s2).unwrap()].to_owned(), "foo  :::123")
  let s3 = "node\ticon(fa:home)"
  assert_eq(s3[:match_bare_name(s3).unwrap()].to_owned(), "node")
  let s4 = "node ## note\nnext"
  assert_eq(s4[:match_bare_name(s4).unwrap()].to_owned(), "node")
}
