///|
test "match_radar_number matches JS backtracking on trailing dots" {
  // JS `(?:[0-9]+\.[0-9]+(?!\.))|(?:0|[1-9][0-9]*(?!\.))`
  let cases : Array[(String, Int32?)] = [
    ("0", Some(1)),
    ("0.", Some(1)),
    ("0.5", Some(3)),
    ("0.5.6", Some(1)),
    ("1.", None),
    ("1.2", Some(3)),
    ("1.2.3", None),
    ("12.", Some(1)),
    ("12.3.4", Some(1)),
    ("12.34.", Some(4)),
    ("12.34a", Some(5)),
    ("00.5", Some(4)),
    ("00", Some(1)),
    (".5", None),
  ]
  for c in cases {
    let (input, want) = c
    assert_eq(match_radar_number(input), want, msg="input=\{input}")
  }
}
