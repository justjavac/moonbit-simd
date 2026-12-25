// Native SSE2-baseline V128 helpers for BLAKE2s (no SSSE3 byte shuffles).

///|
/// Swaps the two 64-bit halves of `v` (`[w0, w1, w2, w3]` -> `[w2, w3, w0, w1]`) using
/// SSE2 64-bit lane extract, splat, and replace (`_mm_unpackhi_epi64` / `_mm_unpacklo_epi64`
/// class instructions, never SSSE3 `i8x16_shuffle`).
#inline
fn swap_u64_lanes(v : V128) -> V128 {
  @simd.i64x2_replace_lane(
    @simd.i64x2_splat(@simd.i64x2_extract_lane(v, 1)),
    @simd.i64x2_extract_lane(v, 0),
    1,
  )
}

///|
/// Logical right rotation by 16 bits per `i32x4` lane via SSE2 shift and OR.
#inline
fn simd_rotr16(v : V128) -> V128 {
  @simd.v128_or_(@simd.i32x4_shr_u(v, 16), @simd.i32x4_shl(v, 16))
}

///|
/// Logical right rotation by 12 bits per `i32x4` lane via SSE2 shift and OR.
#inline
fn simd_rotr12(v : V128) -> V128 {
  @simd.v128_or_(@simd.i32x4_shr_u(v, 12), @simd.i32x4_shl(v, 20))
}

///|
/// Logical right rotation by 8 bits per `i32x4` lane via SSE2 shift and OR.
#inline
fn simd_rotr8(v : V128) -> V128 {
  @simd.v128_or_(@simd.i32x4_shr_u(v, 8), @simd.i32x4_shl(v, 24))
}

///|
/// Logical right rotation by 7 bits per `i32x4` lane via SSE2 shift and OR.
#inline
fn simd_rotr7(v : V128) -> V128 {
  @simd.v128_or_(@simd.i32x4_shr_u(v, 7), @simd.i32x4_shl(v, 25))
}

///|
/// Left lane rotation by one 32-bit word (`[w0, w1, w2, w3]` -> `[w1, w2, w3, w0]`).
///
/// Pure SSE2: `t = [V1, V0]` swaps 64-bit halves, then `(v >> 32) | (t << 32)` per
/// `i64x2` lane forms `(w2 << 32) | w1` in lane 0 and `(w0 << 32) | w3` in lane 1.
/// Uses only `i64x2` shift/OR and SSE2 lane ops (no byte shuffle, no GPR spill).
#inline
fn simd_row_left1(v : V128) -> V128 {
  let t = swap_u64_lanes(v)
  @simd.v128_or_(@simd.i64x2_shr_u(v, 32), @simd.i64x2_shl(t, 32))
}

///|
/// Left lane rotation by two 32-bit words (`[w0, w1, w2, w3]` -> `[w2, w3, w0, w1]`).
#inline
fn simd_row_left2(v : V128) -> V128 {
  swap_u64_lanes(v)
}

///|
/// Left lane rotation by three 32-bit words (`[w0, w1, w2, w3]` -> `[w3, w0, w1, w2]`).
///
/// Pure SSE2: with `t = [V1, V0]`, `(v << 32) | (t >> 32)` per `i64x2` lane forms
/// `(w0 << 32) | w3` in lane 0 and `(w2 << 32) | w1` in lane 1. Also serves as the
/// inverse `right1` unshuffle for `simd_row_left1`.
#inline
fn simd_row_left3(v : V128) -> V128 {
  let t = swap_u64_lanes(v)
  @simd.v128_or_(@simd.i64x2_shl(v, 32), @simd.i64x2_shr_u(t, 32))
}
