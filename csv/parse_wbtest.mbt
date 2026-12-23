///|
/// Asserts `decode_field` on `data[start:end]` raises exactly `expected`.
fn expect_field_error(
  data : BytesView,
  start : Int32,
  end : Int32,
  expected : CsvError,
) -> Unit raise {
  try decode_field(data, start, end) catch {
    err => assert_eq(err, expected)
  } noraise {
    _ => fail("expected decode_field to raise")
  }
}

///|
test "decode_field unquoted, empty, and UTF-8 branches" {
  assert_eq(decode_field(b"", 0, 0), "")
  assert_eq(decode_field(b"abc", 0, 3), "abc")
  assert_eq(decode_field(b"xxhelloyy", 2, 7), "hello")
  assert_eq(decode_field(b"\xC3\xA9", 0, 2), "é")
  expect_field_error(b"ab\"cd", 0, 5, InvalidQuote(2))
  expect_field_error(b"xxab\"cdyy", 2, 7, InvalidQuote(4))
  expect_field_error(b"a\"", 0, 2, InvalidQuote(1))
  expect_field_error(b"\xFFab", 0, 3, InvalidUtf8(0))
  expect_field_error(b"a\xE4\xB8\x80b\xFF", 0, 6, InvalidUtf8(5))
  expect_field_error(b"xa\xc3", 1, 3, InvalidUtf8(2))
}

///|
test "decode_field quoted closing, escape, unclosed, and invalid quote branches" {
  assert_eq(decode_field(b"\"\"", 0, 2), "")
  assert_eq(decode_field(b"\"abc\"", 0, 5), "abc")
  assert_eq(decode_field(b"\"a\"\"b\"", 0, 6), "a\"b")
  assert_eq(decode_field(b"\"\"\"\"", 0, 4), "\"")
  assert_eq(decode_field(b"x\"a,b\"y", 1, 6), "a,b")
  assert_eq(decode_field(b"\"\r\n\"", 0, 4), "\r\n")
  // Single quote only, plain unclosed, and trailing escaped-pair unclosed.
  expect_field_error(b"\"", 0, 1, UnclosedQuote(0))
  expect_field_error(b"\"abcdef", 0, 7, UnclosedQuote(0))
  expect_field_error(b"\"\"\"", 0, 3, UnclosedQuote(0))
  expect_field_error(b"\"a\"\"", 0, 4, UnclosedQuote(0))
  expect_field_error(b"xx\"abc", 2, 6, UnclosedQuote(2))
  // Bytes after a closing quote inside the field span are rejected.
  expect_field_error(b"\"a\"x", 0, 4, InvalidQuote(3))
  expect_field_error(b"\"a\"\"b\"x", 0, 7, InvalidQuote(6))
  expect_field_error(b"\"a\"\r", 0, 4, InvalidQuote(3))
  expect_field_error(b"\"\" ", 0, 3, InvalidQuote(2))
  // UTF-8 errors without escapes and with escapes (including offset mapping).
  expect_field_error(b"\"\xFF\"", 0, 3, InvalidUtf8(1))
  expect_field_error(b"\"a\"\"\xff\"", 0, 6, InvalidUtf8(4))
  // Unescaped bytes are `"` then `a` then invalid byte at input index 4.
  expect_field_error(b"\"\"\"a\xff\"", 0, 6, InvalidUtf8(4))
  // Unescaped bytes start with the invalid byte before any escape pair.
  expect_field_error(b"\"\xff\"\"\"", 0, 5, InvalidUtf8(1))
}

///|
test "decode_field invalid UTF-8 inside multibyte sequence after escapes" {
  // Unescaped content is `"` (from `""` at input 1..2), `é` (input 3..4),
  // `é` (input 5..6), then invalid stray `\x80` at input 7 and closing quote 8.
  // Unescaped invalid byte is at unescaped index 5, mapping back to input 7.
  let raw = b"\"\"\"\xc3\xa9\xc3\xa9\x80\""
  expect_field_error(raw, 0, 9, InvalidUtf8(7))
  // Bad byte is second byte of a multibyte sequence; offset is sequence start.
  let raw2 = b"\"\"\"\xc3\x28\""
  expect_field_error(raw2, 0, 6, InvalidUtf8(3))
}

///|
test "separators_select scalar and requested paths agree on all lengths" {
  let data = b"a,\"b,c\"\nd,e\r\n\"f\"\"g\",h"
  let expected = find_separators_scalar(data, b',')
  assert_eq(separators_select(data, b',', false), expected)
  assert_eq(separators_select(data, b',', true), expected)
  assert_eq(separators_select(b"", b',', true), [])
}
