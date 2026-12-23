# justjavac/hex examples

`encode` and `encode_bytes` convert binary views to lowercase (or uppercase)
ASCII hex; `decode` and `is_valid` accept mixed-case hex of even byte length.

```mbt check
///|
test "encode and decode round-trip official vectors" {
  assert_eq(@hex.encode(b"foobar"), "666f6f626172")
  assert_eq(@hex.encode(b"foobar", uppercase=true), "666F6F626172")
  assert_eq(@hex.encode_bytes(b"\x00\xff"), b"00ff")
  assert_eq(@hex.decode(b"666F6f626172"), b"foobar")
  assert_true(@hex.is_valid(b"DeAdBeEf"))
  assert_true(!@hex.is_valid(b"abc"))
}
```

`decode_into` writes into caller-owned `FixedArray[Byte]` storage and leaves it
untouched on error; `HexError` reports exact view-relative byte offsets.

```mbt check
///|
test "decode_into bounds and exact error offsets" {
  let out = FixedArray::make(6, b'\xff')
  assert_eq(@hex.decode_into(b"beef", out, offset=1), 2)
  assert_eq(out[1], b'\xbe')
  assert_eq(out[2], b'\xef')
  assert_eq(out[0], b'\xff')
  assert_eq(out[3], b'\xff')
  let err = try @hex.decode(b"0g") catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(err, Some(@hex.InvalidByte(offset=1, byte=b'g')))
}
```
