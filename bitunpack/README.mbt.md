# justjavac/bitunpack examples

LSB-first contiguous packed integer unpacking (widths `0..=32`, no group-of-8 padding) in pure MoonBit with portable `V128` lanes.

```mbt check
///|
test "width 12 LSB-first unpack matches known packed bytes" {
  let backing = b"\x00\xBC\x3A\x12\xFF\x0F\x00"
  let view = backing[1:7]
  let want = [2748L, 291L, 4095L, 0L]
  assert_eq(try! @bitunpack.unpack(view, 12, 4), want)
  assert_eq(try! @bitunpack.unpack(view, 12, 4, simd=false), want)
  assert_eq(try! @bitunpack.unpack(b"\xDD\x03\x03", 3, 6, simd=true), [
    5L, 3L, 7L, 1L, 0L, 6L,
  ])
}
```

```mbt check
///|
test "width 32 unsigned values and invalid width error" {
  let packed = b"\x00\x00\x00\x00\xFF\xFF\xFF\xFF\x00\x00\x00\x80"
  assert_eq(try! @bitunpack.unpack(packed, 32, 3), [
    0L, 4294967295L, 2147483648L,
  ])
  assert_eq(try! @bitunpack.unpack(b"", 0, 3), [0L, 0L, 0L])
  let res : Result[Array[Int64], @bitunpack.BitUnpackError] = try
    @bitunpack.unpack(packed, 33, 3)
  catch {
    e => Err(e)
  } noraise {
    r => Ok(r)
  }
  assert_eq(res, Err(@bitunpack.BitUnpackError::InvalidBitWidth(width=33)))
}
```
