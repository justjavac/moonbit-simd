// Linear-memory Wasm SIMD128 V128 helpers for BLAKE2s.

///|
/// Logical right rotation by 16 bits per lane using one Wasm `i8x16.shuffle`.
#inline
fn simd_rotr16(v : V128) -> V128 {
  @simd.i8x16_shuffle(
    v, v, 2, 3, 0, 1, 6, 7, 4, 5, 10, 11, 8, 9, 14, 15, 12, 13,
  )
}

///|
/// Logical right rotation by 12 bits per `i32x4` lane via Wasm shift and OR.
#inline
fn simd_rotr12(v : V128) -> V128 {
  @simd.v128_or_(@simd.i32x4_shr_u(v, 12), @simd.i32x4_shl(v, 20))
}

///|
/// Logical right rotation by 8 bits per lane using one Wasm `i8x16.shuffle`.
#inline
fn simd_rotr8(v : V128) -> V128 {
  @simd.i8x16_shuffle(
    v, v, 1, 2, 3, 0, 5, 6, 7, 4, 9, 10, 11, 8, 13, 14, 15, 12,
  )
}

///|
/// Logical right rotation by 7 bits per `i32x4` lane via Wasm shift and OR.
#inline
fn simd_rotr7(v : V128) -> V128 {
  @simd.v128_or_(@simd.i32x4_shr_u(v, 7), @simd.i32x4_shl(v, 25))
}

///|
/// Left lane rotation by one 32-bit word (`shuffle_left_1`) via `i8x16.shuffle`.
#inline
fn simd_row_left1(v : V128) -> V128 {
  @simd.i8x16_shuffle(
    v, v, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 0, 1, 2, 3,
  )
}

///|
/// Left lane rotation by two 32-bit words (`shuffle_left_2`) via `i8x16.shuffle`.
#inline
fn simd_row_left2(v : V128) -> V128 {
  @simd.i8x16_shuffle(
    v, v, 8, 9, 10, 11, 12, 13, 14, 15, 0, 1, 2, 3, 4, 5, 6, 7,
  )
}

///|
/// Left lane rotation by three 32-bit words (`shuffle_left_3`) via `i8x16.shuffle`.
#inline
fn simd_row_left3(v : V128) -> V128 {
  @simd.i8x16_shuffle(
    v, v, 12, 13, 14, 15, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11,
  )
}
