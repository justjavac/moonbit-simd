///|
/// Maps simple escape code bytes to their decoded byte value; `0` marks every
/// byte that is not a simple JSON escape (including `'u'`, which starts a
/// `\uXXXX` escape and is handled before this table is consulted).
///
/// Exact 256-entry port of `escape_map` in upstream
/// `src/generic/stage2/stringparsing.h` (lines 23-43). Every valid simple escape
/// (`\"`, `\\`, `\/`, `\b`, `\f`, `\n`, `\r`, `\t`) maps to a nonzero byte, so
/// `0` unambiguously identifies an invalid simple escape code.
let escape_map : FixedArray[Byte] = [
  0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, // 0x00..0x0F
   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, // 0x10..0x1F
   0, 0, 0x22, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0x2F, // 0x20..0x2F
   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, // 0x30..0x3F
   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, // 0x40..0x4F
   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0x5C, 0, 0, 0, // 0x50..0x5F
   0, 0, 0x08, 0, 0, 0, 0x0C, 0, 0, 0, 0, 0, 0, 0, 0x0A, 0, // 0x60..0x6F
   0, 0, 0x0D, 0, 0x09, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, // 0x70..0x7F
   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, // 0x80..0x8F
   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, // 0x90..0x9F
   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, // 0xA0..0xAF
   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, // 0xB0..0xBF
   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, // 0xC0..0xCF
   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, // 0xD0..0xDF
   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, // 0xE0..0xEF
   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, // 0xF0..0xFF
]

///|
/// Builds the 256-entry hex nibble value table: values `0..15` for ASCII
/// `0-9`, `A-F`, `a-f`, and `0xFFFFFFFF` for all other byte values.
///
/// Equivalent to the non-negative nibble values of `digit_to_val32` in upstream
/// `src/internal/jsoncharutils_tables.cpp` (declared in
/// `include/simdjson/internal/jsoncharutils_tables.h`) and used by
/// `hex_to_u32_nocheck` in `include/simdjson/generic/jsoncharutils.h`. Upstream
/// stores four overlapping stride-210 tables shifted by 0, 4, 8, and 12 bits;
/// this port stores one 256-entry nibble table and applies the shifts when
/// combining four digits in `hex4_bits` (safe on unpadded views for all 256
/// possible byte values at every hex position).
fn make_hex_val32() -> FixedArray[UInt32] {
  FixedArray::makei(256, i => {
    let c = i.to_byte()
    if c >= b'0' && c <= b'9' {
      (c - b'0').to_uint()
    } else if c >= b'A' && c <= b'F' {
      (c - b'A').to_uint() + 10U
    } else if c >= b'a' && c <= b'f' {
      (c - b'a').to_uint() + 10U
    } else {
      0xFFFFFFFFU
    }
  })
}

///|
/// Shared hex digit lookup table (`0..15` for hex digits, `0xFFFFFFFF` otherwise).
let hex_val32 : FixedArray[UInt32] = make_hex_val32()

///|
/// Returns `true` iff `b` is one of the four JSON whitespace bytes:
/// space (`0x20`), tab (`0x09`), line feed (`0x0A`), or carriage return (`0x0D`).
#inline
fn is_json_ws_byte(b : Byte) -> Bool {
  b == b' ' || b == b'\t' || b == b'\n' || b == b'\r'
}

///|
/// Returns `true` iff `b` is one of the six JSON structural characters
/// `{`, `}`, `[`, `]`, `:`, `,`. Exact on all 256 byte values.
#inline
fn is_structural_byte(b : Byte) -> Bool {
  b == b'{' || b == b'}' || b == b'[' || b == b']' || b == b':' || b == b','
}
