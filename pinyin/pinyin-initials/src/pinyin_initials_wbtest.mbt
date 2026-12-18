///|
test "b64_value: decodes the standard alphabet and rejects others" {
  assert_eq(b64_value('A'.to_int()), 0)
  assert_eq(b64_value('Z'.to_int()), 25)
  assert_eq(b64_value('a'.to_int()), 26)
  assert_eq(b64_value('z'.to_int()), 51)
  assert_eq(b64_value('0'.to_int()), 52)
  assert_eq(b64_value('9'.to_int()), 61)
  assert_eq(b64_value('+'.to_int()), 62)
  assert_eq(b64_value('/'.to_int()), 63)
  assert_eq(b64_value('='.to_int()), -1)
  assert_eq(b64_value(' '.to_int()), -1)
}

///|
test "letter_at: maps every index back to the 23-letter alphabet" {
  let expected = "abcdefghjklmnopqrstwxyz".to_array()
  assert_eq(expected.length(), 23)
  for i in 0..<23 {
    assert_eq(letter_at(i), expected[i])
  }
}
