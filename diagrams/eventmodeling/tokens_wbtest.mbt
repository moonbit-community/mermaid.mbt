///|
test "match_data_block preserves JS greedy-optional closing brace order" {
  assert_eq(match_data_block("{\n}\n"), Some(4))
  assert_eq(match_data_block("{\n}\n}\n"), Some(6))
  assert_eq(match_data_block("{\n}\n}"), Some(5))
  assert_eq(match_data_block("{\n}foo\n}\n"), Some(9))
  assert_eq(match_data_block("{\r\nkey: 1\r\n}\r\nx"), Some(14))
  assert_eq(match_data_block("{inline}"), None)
}
