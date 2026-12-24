# justjavac/varint examples

```mbt check
///|
test "single UInt64 canonical encode and offset decode" {
  assert_eq(@varint.encode_u64(300UL), b"\xAC\x02")
  assert_eq(@varint.encode_u64(0xFFFFFFFFFFFFFFFFUL).length(), 10)
  let wire = b"\x00\xAC\x02"
  assert_eq(try! @varint.decode_u64(wire, at=1), (300UL, 2))
  assert_eq(try! @varint.decode_u64(wire, at=1, simd=false), (300UL, 2))
}
```

```mbt check
///|
test "bulk UInt64 sequence round trip and overlong read" {
  let values = [0UL, 127UL, 128UL, 300UL, 0x8000000000000000UL]
  let stream = @varint.encode_u64s(values)
  assert_eq(try! @varint.decode_u64s(stream, values.length()), values)
  assert_eq(try! @varint.decode_u64s(stream, 2, simd=false), [0UL, 127UL])
  assert_eq(try! @varint.decode_u64(b"\x80\x00", simd=false), (0UL, 2))
}
```
