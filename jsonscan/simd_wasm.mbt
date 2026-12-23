///|
/// Wasm 16-byte lane bitmask of the six JSON structural characters
/// `{`, `}`, `[`, `]`, `:`, `,`.
///
/// Linear-memory Wasm compiles `i8x16_swizzle` to native Wasm `i8x16.swizzle`
/// (unlike native SSE2 fallback loops). Adapts upstream `op_table` nibble lookup
/// from `json_character_block::classify` (`src/generic/json_character_block.h`,
/// `src/westmere.cpp` / `src/haswell.cpp`): `op_table` entry `0xB = '{'` matches
/// both `[` (`0x5B`) and `{` (`0x7B`) after `v | 0x20` ("curlify"), and `0xD = '}'`
/// matches both `]` and `}`. Unlike x86 `pshufb` (which indexes the low nibble
/// directly when bit 7 is clear), Wasm `i8x16.swizzle` returns `0` for any index
/// byte `>= 16`, so indices are explicitly masked with `0x0F`. Upstream's
/// deliberate `| 0x20` pseudo-structural aliases `0x0C` (like `,`) and `0x1A`
/// (like `:`) are removed by an exact `v > 0x1F` unsigned byte guard (native
/// Wasm `i8x16.gt_u`), making the mask exact on all 256 byte values (bytes
/// `>= 0x80` also fail `curlified == swizzled` since all table entries are `< 0x80`).
#cfg(target="wasm")
#inline
fn structural_mask16(v : V128) -> Int32 {
  let op_table : V128 = @simd.i8x16_const(
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, b':', b'{', b',', b'}', 0, 0,
  )
  let idx = @simd.v128_and_(v, @simd.i8x16_splat(b'\x0F'))
  let sw = @simd.i8x16_swizzle(op_table, idx)
  let curlified = @simd.v128_or_(v, @simd.i8x16_splat(b'\x20'))
  let matched = @simd.i8x16_eq(curlified, sw)
  let non_ctrl = @simd.i8x16_gt_u(v, @simd.i8x16_splat(b'\x1F'))
  @simd.i8x16_bitmask(@simd.v128_and_(matched, non_ctrl))
}

///|
/// Wasm 16-byte lane bitmask of the four JSON whitespace bytes
/// (`0x20`, `0x09`, `0x0A`, `0x0D`).
///
/// Uses the exact `whitespace_table` from upstream `json_character_block::classify`
/// (`src/westmere.cpp` / `src/haswell.cpp`) indexed by `v & 0x0F` (explicit low
/// nibble mask for Wasm `i8x16.swizzle`). Filler values (`100`, `17`, `113`, `2`,
/// `112`) have different low nibbles from their table slots, so `v == swizzled`
/// holds iff `v` is one of `0x20`, `0x09`, `0x0A`, `0x0D` (for `v >= 0x80`, table
/// bytes are all `< 0x80` so `v != swizzled`). Exact on all 256 byte values.
#cfg(target="wasm")
#inline
fn ws_mask16(v : V128) -> Int32 {
  let ws_table : V128 = @simd.i8x16_const(
    b' ', 100, 100, 100, 17, 100, 113, 2, 100, b'\t', b'\n', 112, 100, b'\r', 100,
    100,
  )
  let idx = @simd.v128_and_(v, @simd.i8x16_splat(b'\x0F'))
  @simd.i8x16_bitmask(@simd.i8x16_eq(v, @simd.i8x16_swizzle(ws_table, idx)))
}

///|
/// Wasm 16-byte lane bitmask of string-unescape special bytes: `"`, `\`, or any
/// byte `< 0x20`. Uses native Wasm `i8x16.lt_u` (`i8x16_lt_u` is a single Wasm
/// SIMD instruction on linear-memory Wasm) plus two `i8x16.eq` compares and one
/// `i8x16.bitmask`. Exact on all 256 byte values.
#cfg(target="wasm")
#inline
fn special_mask16(v : V128) -> Int32 {
  let q = @simd.i8x16_eq(v, @simd.i8x16_splat(b'"'))
  let b = @simd.i8x16_eq(v, @simd.i8x16_splat(b'\\'))
  let ctrl = @simd.i8x16_lt_u(v, @simd.i8x16_splat(b'\x20'))
  @simd.i8x16_bitmask(@simd.v128_or_(@simd.v128_or_(q, b), ctrl))
}
