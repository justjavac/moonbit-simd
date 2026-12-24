# `justjavac/lz4` examples

`compress` and `decompress` encode and decode raw LZ4 blocks (no frame header).
Compressed output is byte-identical for `simd=true` and `simd=false`.

```mbt check
///|
test "lz4 block round trip and simd parity" {
  let src = b"the quick brown fox jumps over the lazy dog; the quick brown fox!"
  let c = @lz4.compress(src[:])
  assert_eq(c, @lz4.compress(src[:], simd=false))
  assert_eq(
    try! @lz4.decompress(c, max_output=src.length(), expected_size=src.length()),
    src,
  )
  assert_eq(try! @lz4.decompress(b"\x00", max_output=0), b"")
}
```

`decompress` raises `Lz4Error` on malformed or truncated blocks and enforces
output limits and `expected_size` checks.

```mbt check
///|
test "lz4 limits and exact errors" {
  assert_eq(@lz4.compress_bound(1000), 1019)
  assert_eq(try! @lz4.decompress(b"\x50hello", max_output=100), b"hello")
  let err = try @lz4.decompress(b"\x50hello", max_output=4) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(err, Some(@lz4.OutputOverflow(limit=4)))
}
```
