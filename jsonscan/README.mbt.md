# justjavac/jsonscan examples

```mbt check
///|
test "structural positions and whitespace skipping" {
  assert_eq(@jsonscan.structural_positions(b"{\"a\":[1, 2]}"), [
    0, 4, 5, 7, 10, 11,
  ])
  assert_eq(@jsonscan.skip_whitespace(b" \t\n{\"a\":1}"), 3)
}
```

```mbt check
///|
test "JSON string unescape with escapes and surrogate pair" {
  assert_eq(@jsonscan.unescape(b"\"hello\\nworld\""), "hello\nworld")
  assert_eq(@jsonscan.unescape(b" \"\\uD83D\\uDE00\" \t"), "\u{1F600}")
}
```
