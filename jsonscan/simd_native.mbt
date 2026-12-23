///|
/// Native 16-byte lane bitmask of the six JSON structural characters
/// `{`, `}`, `[`, `]`, `:`, `,` (`bitmask` bit `k` = lane `k`).
///
/// Uses six `i8x16_eq` comparisons (`pcmpeqb` on SSE2) and OR reduction plus one
/// `i8x16_bitmask` (`pmovmskb` on SSE2). Avoids `i8x16_swizzle` and `i8x16_shuffle`
/// (which fall back to scalar per-lane loops on native MSVC SSE2 without SSSE3),
/// and unlike upstream `json_character_block::classify` (`src/westmere.cpp`
/// `curlified` trick) never produces false positives on control bytes `0x0C` or
/// `0x1A` or non-ASCII bytes `>= 0x80`. Exact on all 256 byte values.
#cfg(target="native")
#inline
fn structural_mask16(v : V128) -> Int32 {
  let a = @simd.v128_or_(
    @simd.i8x16_eq(v, @simd.i8x16_splat(b'{')),
    @simd.i8x16_eq(v, @simd.i8x16_splat(b'}')),
  )
  let b = @simd.v128_or_(
    @simd.i8x16_eq(v, @simd.i8x16_splat(b'[')),
    @simd.i8x16_eq(v, @simd.i8x16_splat(b']')),
  )
  let c = @simd.v128_or_(
    @simd.i8x16_eq(v, @simd.i8x16_splat(b':')),
    @simd.i8x16_eq(v, @simd.i8x16_splat(b',')),
  )
  @simd.i8x16_bitmask(@simd.v128_or_(@simd.v128_or_(a, b), c))
}

///|
/// Native 16-byte lane bitmask of the four JSON whitespace bytes
/// (`0x20`, `0x09`, `0x0A`, `0x0D`) using four SSE2 `pcmpeqb` compares and ORs.
/// Exact on all 256 byte values.
#cfg(target="native")
#inline
fn ws_mask16(v : V128) -> Int32 {
  let a = @simd.v128_or_(
    @simd.i8x16_eq(v, @simd.i8x16_splat(b' ')),
    @simd.i8x16_eq(v, @simd.i8x16_splat(b'\t')),
  )
  let b = @simd.v128_or_(
    @simd.i8x16_eq(v, @simd.i8x16_splat(b'\n')),
    @simd.i8x16_eq(v, @simd.i8x16_splat(b'\r')),
  )
  @simd.i8x16_bitmask(@simd.v128_or_(a, b))
}

///|
/// Native 16-byte lane bitmask of string-unescape special bytes: `"`, `\`, or
/// any byte `< 0x20` (`0x00..=0x1F`).
///
/// Control-byte detection uses unsigned saturating subtraction
/// `i8x16_sub_sat_u(v, 0x1F)` (`psubusb` on SSE2): the result is `0` iff
/// `v <= 0x1F` (for all bytes `0x00..0xFF`, including `>= 0x80`), then one
/// `i8x16_eq` against zero (`pcmpeqb`) converts zero lanes to `0xFF`. Combined
/// with `"` and `\` equality masks into one `i8x16_bitmask` (`pmovmskb`). Pure
/// SSE2 without swizzle or unsigned byte compares. Exact on all 256 byte values.
#cfg(target="native")
#inline
fn special_mask16(v : V128) -> Int32 {
  let q = @simd.i8x16_eq(v, @simd.i8x16_splat(b'"'))
  let b = @simd.i8x16_eq(v, @simd.i8x16_splat(b'\\'))
  let ctrl = @simd.i8x16_eq(
    @simd.i8x16_sub_sat_u(v, @simd.i8x16_splat(b'\x1F')),
    @simd.i8x16_splat(b'\x00'),
  )
  @simd.i8x16_bitmask(@simd.v128_or_(@simd.v128_or_(q, b), ctrl))
}
