# justjavac/csv checked examples

```mbt check
///|
test "find unquoted separator byte positions" {
  let data = b",\"foo\"\"bar,\","
  assert_eq(@csv.find_separators(data), [0, 12])
  assert_eq(@csv.find_separators(data, simd=false), [0, 12])
}
```

```mbt check
///|
test "parse RFC 4180 fields with escapes and CRLF" {
  let rows = @csv.parse(b"\"a,b\",\"c\"\"d\"\r\nx,y\n")
  assert_eq(rows, [["a,b", "c\"d"], ["x", "y"]])
  assert_eq(@csv.parse(b""), [])
}
```
