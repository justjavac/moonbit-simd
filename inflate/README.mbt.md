# justjavac/inflate examples

Bounded raw RFC 1951 DEFLATE decompression (`wbits=-15` format: no zlib header or
Adler-32 trailer, no gzip header) in pure MoonBit, with `V128` match-copy kernels
on `native` and `wasm`. Decoded output is identical for `simd=true` and
`simd=false`.

```mbt check
///|
test "raw inflate fixed stored and empty streams across simd flags" {
  // Python zlib.compressobj(6, zlib.DEFLATED, -15) of b"hello world".
  let fixed_hello = b"\xcb\x48\xcd\xc9\xc9\x57\x28\xcf\x2f\xca\x49\x01\x00"
  assert_eq(
    try! @inflate.inflate(fixed_hello[:], max_output=32),
    b"hello world",
  )
  assert_eq(
    try! @inflate.inflate(
      fixed_hello[:],
      max_output=11,
      expected_size=11,
      simd=false,
    ),
    b"hello world",
  )
  // Unaligned view at backing offset 1 with canary bytes around it.
  let padded = b"\xa5\xcb\x48\xcd\xc9\xc9\x57\x28\xcf\x2f\xca\x49\x01\x00\x5a"
  let view = padded[1:14]
  assert_eq(view.start_offset(), 1)
  assert_eq(
    try! @inflate.inflate(view, max_output=11, expected_size=11),
    b"hello world",
  )
  // Level 0 stored form and empty fixed block from Python C zlib.
  let stored = b"\x01\x0b\x00\xf4\xff\x68\x65\x6c\x6c\x6f\x20\x77\x6f\x72\x6c\x64"
  assert_eq(try! @inflate.inflate(stored[:], max_output=11), b"hello world")
  assert_eq(
    try! @inflate.inflate(b"\x03\x00"[:], max_output=0, expected_size=0),
    b"",
  )
}
```

`inflate` enforces `max_output` on every write, checks `expected_size` at clean
stream completion when `>= 0`, and raises typed `InflateError` values.

```mbt check
///|
test "inflate bounds lengths truncation and block type errors" {
  let fixed_hello = b"\xcb\x48\xcd\xc9\xc9\x57\x28\xcf\x2f\xca\x49\x01\x00"
  let over = try @inflate.inflate(fixed_hello[:], max_output=10) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(over, Some(@inflate.OutputOverflow(limit=10)))
  let mismatch = try
    @inflate.inflate(fixed_hello[:], max_output=32, expected_size=12)
  catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(mismatch, Some(@inflate.LengthMismatch(expected=12, actual=11)))
  let stored_err = try
    @inflate.inflate(b"\x01\x01\x00\x00\x00"[:], max_output=32)
  catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(stored_err, Some(@inflate.InvalidBlockType(offset=1)))
  let btype3 = try @inflate.inflate(b"\x07"[:], max_output=32) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(btype3, Some(@inflate.InvalidBlockType(offset=0)))
}
```
