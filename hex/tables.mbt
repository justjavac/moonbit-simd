///|
/// Lowercase ASCII hexadecimal alphabet used to derive scalar tables.
let lower_digits : Bytes = b"0123456789abcdef"

///|
/// Uppercase ASCII hexadecimal alphabet used to derive scalar tables.
let upper_digits : Bytes = b"0123456789ABCDEF"

///|
/// Maps an ASCII byte to its hex nibble `0..15`, or `0xff` when not a hex digit.
/// Port of `vsimd::hex::parse_hex` from `vsimd` 0.8.0 `src/hex.rs`.
#inline
fn parse_hex_byte(code : Byte) -> Byte {
  match code {
    b'0'..<=b'9' => code - b'0'
    b'a'..<=b'f' => code - b'a' + 10
    b'A'..<=b'F' => code - b'A' + 10
    _ => 0xff
  }
}

///|
/// Builds the 256-entry `unhex` table (`0..15` for digits, `0xff` otherwise),
/// equivalent to `vsimd::hex::unhex` in `vsimd` 0.8.0 `src/hex.rs`.
fn make_unhex_table() -> FixedArray[Byte] {
  FixedArray::makei(256, i => parse_hex_byte(i.to_byte()))
}

///|
/// Byte-indexed hex nibble lookup (`0xff` marks non-hex bytes), shared by
/// scalar decoding and exact error-offset recovery after vector rejections.
let unhex_table : FixedArray[Byte] = make_unhex_table()

///|
/// Derives a 256-entry little-endian pair table for `encode_bytes` so each byte
/// becomes one unaligned 16-bit store `[high_digit, low_digit]`. Each entry is
/// `hi.to_uint16() | (lo.to_uint16() << 8)`, independent of host endianness.
fn make_pair_table(alphabet : Bytes) -> FixedArray[UInt16] {
  FixedArray::makei(256, i => {
    let hi = alphabet[(i >> 4) & 15].to_uint16()
    let lo = alphabet[i & 15].to_uint16()
    hi | (lo << 8)
  })
}

///|
/// Lowercase pair table for scalar ASCII byte encoding.
let lower_pairs : FixedArray[UInt16] = make_pair_table(lower_digits)

///|
/// Uppercase pair table for scalar ASCII byte encoding.
let upper_pairs : FixedArray[UInt16] = make_pair_table(upper_digits)

///|
/// Derives a 256-entry `UInt32` table of two UTF-16LE code units `[hi, 0, lo, 0]`
/// for `encode`: entry value is `hi | (lo << 16)`, so one little-endian 32-bit
/// store writes both hex characters without touching adjacent code units.
fn make_utf16_word_table(alphabet : Bytes) -> FixedArray[UInt32] {
  FixedArray::makei(256, i => {
    let hi = alphabet[(i >> 4) & 15].to_uint()
    let lo = alphabet[i & 15].to_uint()
    hi | (lo << 16)
  })
}

///|
/// Lowercase UTF-16LE pair-word table for scalar `String` encoding.
let lower_utf16_words : FixedArray[UInt32] = make_utf16_word_table(lower_digits)

///|
/// Uppercase UTF-16LE pair-word table for scalar `String` encoding.
let upper_utf16_words : FixedArray[UInt32] = make_utf16_word_table(upper_digits)
