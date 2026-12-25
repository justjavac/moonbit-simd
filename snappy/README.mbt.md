# justjavac/snappy examples

Snappy raw block compression and bounded decompression in pure MoonBit with scalar and `V128` SIMD paths.
Compressed output is byte-identical for `simd=true` and `simd=false`.

```mbt check
///|
test "snappy raw round trip and simd byte identity" {
  let src = b"snappy raw block: snappy raw block: snappy raw block!"
  let c = @snappy.compress(src[:])
  assert_eq(c, @snappy.compress(src[:], simd=false))
  assert_eq(
    try! @snappy.decompress(
      c[:],
      max_output=src.length(),
      expected_size=src.length(),
    ),
    src,
  )
  assert_eq(try! @snappy.decompress(b"\x00", max_output=0), b"")
}
```

`decompress` raises `SnappyError` before allocating when declared length exceeds `max_output` and never accepts trailing bytes after the declared uncompressed length.

```mbt check
///|
test "snappy limits and exact errors" {
  assert_eq(@snappy.compress_bound(1000), 32 + 1000 + 166)
  assert_eq(@snappy.compress_bound(-1), 0)
  let err = try @snappy.decompress(b"\x05\x00a", max_output=4) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(err, Some(@snappy.OutputOverflow(limit=4)))
}
```
