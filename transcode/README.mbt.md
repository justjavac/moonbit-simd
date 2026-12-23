# `justjavac/transcode`

Pure MoonBit SIMD UTF-8 <-> UTF-16LE byte conversion (without BOM), UTF-16LE
surrogate validation, and UTF-8 byte-length sizing from `simdutf` v9.6.0.

```mbt check
///|
test "utf8 and utf16le round trip without bom" {
  let u16 = try! @transcode.utf8_to_utf16le(b"A\xC3\xA9\xF0\x90\x80\x80")
  assert_eq(u16, b"A\x00\xE9\x00\x00\xD8\x00\xDC")
  assert_eq(try! @transcode.utf16le_to_utf8(u16), b"A\xC3\xA9\xF0\x90\x80\x80")
  assert_eq(@transcode.utf8_length_from_utf16le(u16), 7)
}
```

```mbt check
///|
test "validation and bom preservation" {
  assert_eq(@transcode.is_valid_utf16le(b"\x00\xD8\x00\xDC"), true)
  assert_eq(@transcode.is_valid_utf16le(b"\x00\xD8"), false)
  assert_eq(try! @transcode.utf8_to_utf16le(b"\xEF\xBB\xBF"), b"\xFF\xFE")
}
```
