///|
/// Reinterprets immutable `Bytes` as `FixedArray[Byte]` (zero-copy `%identity`) for
/// read-only `@simd` 32-bit lane loads on `native` and linear-memory `wasm` (same cast
/// as core `sha512_simd` and sibling `blake2`/`poly1305` SIMD loaders). Never written.
fn bytes_as_fixedarray(data : Bytes) -> FixedArray[Byte] = "%identity"

///|
/// Gathers four little-endian 32-bit message words at backing byte offsets
/// `(o0, o1, o2, o3)` into `V128` lanes `0..3` using bounded 32-bit lane loads.
/// Each `[ok, ok + 4)` read lies inside the caller's 64-byte block (`off + 4*k`),
/// never reads partial or out-of-range bytes, and is unaligned-safe on both
/// `native` (`READ_UINT32_LE` + SSE2 lane insert) and `wasm` (`v128.load32_lane`).
#inline
fn simd_gather4(
  fa : FixedArray[Byte],
  o0 : Int32,
  o1 : Int32,
  o2 : Int32,
  o3 : Int32,
) -> V128 {
  @simd.v128_load32_lane(
    fa,
    o3,
    @simd.v128_load32_lane(
      fa,
      o2,
      @simd.v128_load32_lane(fa, o1, @simd.v128_load32_zero(fa, o0), 1),
      2,
    ),
    3,
  )
}

///|
/// Compresses one 64-byte BLAKE2s block into `h` with the `u32x4` row SIMD kernel.
///
/// Follows RustCrypto `macros.rs` `blake2_impl` four-vector row layout: `v0` holds
/// `h[0..4]`, `v1` holds `h[4..8]`, `v2` holds `IV[0..4]`, and `v3` holds
/// `IV[4..8]` XORed with `(t0, t1, f0, 0)`. Each round runs two column half-G
/// steps, diagonalizes rows with left lane rotations `1, 2, 3`, runs two diagonal
/// half-G steps, and unshuffles with the inverse right rotations `1, 2, 3`
/// (`right1 = left3`, `right2 = left2`, `right3 = left1`). Feed-forward updates
/// `h[0..4] ^= v0 ^ v2` and `h[4..8] ^= v1 ^ v3` in place.
///
/// Caller guarantees `off >= 0` and `off + 64 <= b.length()`; `b` is only read.
/// All state and message vectors are local `V128` values (no tuples, no heap
/// allocation, no runtime SIGMA table loads). Rotation and row-permute helpers
/// resolve per backend: SSE2 shift/or and `i64x2` lane operations on `native`
/// (never `i8x16_shuffle`/`i8x16_swizzle`) and Wasm SIMD128 `i8x16.shuffle` plus
/// shifts on `wasm`.
fn compress_block_simd(
  h : FixedArray[UInt32],
  b : Bytes,
  off : Int32,
  t0 : UInt32,
  t1 : UInt32,
  last : Bool,
) -> Unit {
  let fa = bytes_as_fixedarray(b)
  let v0 = @simd.i32x4_const(
    h.unsafe_get(0),
    h.unsafe_get(1),
    h.unsafe_get(2),
    h.unsafe_get(3),
  )
  let v1 = @simd.i32x4_const(
    h.unsafe_get(4),
    h.unsafe_get(5),
    h.unsafe_get(6),
    h.unsafe_get(7),
  )
  let v2 = @simd.i32x4_const(0x6A09E667U, 0xBB67AE85U, 0x3C6EF372U, 0xA54FF53AU)
  let f0 = if last { 0xFFFFFFFFU } else { 0x00000000U }
  let v3 = @simd.i32x4_const(
    0x510E527FU ^ t0,
    0x9B05688CU ^ t1,
    0x1F83D9ABU ^ f0,
    0x5BE0CD19U,
  )
  // Round 0 column half-G pair (SIGMA row 0).
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 0, off + 8, off + 16, off + 24),
  )
  let v3 = simd_rotr16(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr12(@simd.v128_xor(v1, v2))
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 4, off + 12, off + 20, off + 28),
  )
  let v3 = simd_rotr8(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr7(@simd.v128_xor(v1, v2))
  // Diagonalize rows (`shuffle_left_1/2/3`).
  let v1 = simd_row_left1(v1)
  let v2 = simd_row_left2(v2)
  let v3 = simd_row_left3(v3)
  // Round 0 diagonal half-G pair.
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 32, off + 40, off + 48, off + 56),
  )
  let v3 = simd_rotr16(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr12(@simd.v128_xor(v1, v2))
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 36, off + 44, off + 52, off + 60),
  )
  let v3 = simd_rotr8(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr7(@simd.v128_xor(v1, v2))
  // Restore canonical rows (`unshuffle` = right rotations 1, 2, 3).
  let v1 = simd_row_left3(v1)
  let v2 = simd_row_left2(v2)
  let v3 = simd_row_left1(v3)
  // Round 1 column half-G pair (SIGMA row 1).
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 56, off + 16, off + 36, off + 52),
  )
  let v3 = simd_rotr16(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr12(@simd.v128_xor(v1, v2))
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 40, off + 32, off + 60, off + 24),
  )
  let v3 = simd_rotr8(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr7(@simd.v128_xor(v1, v2))
  // Diagonalize rows (`shuffle_left_1/2/3`).
  let v1 = simd_row_left1(v1)
  let v2 = simd_row_left2(v2)
  let v3 = simd_row_left3(v3)
  // Round 1 diagonal half-G pair.
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 4, off + 0, off + 44, off + 20),
  )
  let v3 = simd_rotr16(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr12(@simd.v128_xor(v1, v2))
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 48, off + 8, off + 28, off + 12),
  )
  let v3 = simd_rotr8(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr7(@simd.v128_xor(v1, v2))
  // Restore canonical rows (`unshuffle` = right rotations 1, 2, 3).
  let v1 = simd_row_left3(v1)
  let v2 = simd_row_left2(v2)
  let v3 = simd_row_left1(v3)
  // Round 2 column half-G pair (SIGMA row 2).
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 44, off + 48, off + 20, off + 60),
  )
  let v3 = simd_rotr16(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr12(@simd.v128_xor(v1, v2))
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 32, off + 0, off + 8, off + 52),
  )
  let v3 = simd_rotr8(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr7(@simd.v128_xor(v1, v2))
  // Diagonalize rows (`shuffle_left_1/2/3`).
  let v1 = simd_row_left1(v1)
  let v2 = simd_row_left2(v2)
  let v3 = simd_row_left3(v3)
  // Round 2 diagonal half-G pair.
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 40, off + 12, off + 28, off + 36),
  )
  let v3 = simd_rotr16(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr12(@simd.v128_xor(v1, v2))
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 56, off + 24, off + 4, off + 16),
  )
  let v3 = simd_rotr8(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr7(@simd.v128_xor(v1, v2))
  // Restore canonical rows (`unshuffle` = right rotations 1, 2, 3).
  let v1 = simd_row_left3(v1)
  let v2 = simd_row_left2(v2)
  let v3 = simd_row_left1(v3)
  // Round 3 column half-G pair (SIGMA row 3).
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 28, off + 12, off + 52, off + 44),
  )
  let v3 = simd_rotr16(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr12(@simd.v128_xor(v1, v2))
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 36, off + 4, off + 48, off + 56),
  )
  let v3 = simd_rotr8(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr7(@simd.v128_xor(v1, v2))
  // Diagonalize rows (`shuffle_left_1/2/3`).
  let v1 = simd_row_left1(v1)
  let v2 = simd_row_left2(v2)
  let v3 = simd_row_left3(v3)
  // Round 3 diagonal half-G pair.
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 8, off + 20, off + 16, off + 60),
  )
  let v3 = simd_rotr16(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr12(@simd.v128_xor(v1, v2))
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 24, off + 40, off + 0, off + 32),
  )
  let v3 = simd_rotr8(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr7(@simd.v128_xor(v1, v2))
  // Restore canonical rows (`unshuffle` = right rotations 1, 2, 3).
  let v1 = simd_row_left3(v1)
  let v2 = simd_row_left2(v2)
  let v3 = simd_row_left1(v3)
  // Round 4 column half-G pair (SIGMA row 4).
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 36, off + 20, off + 8, off + 40),
  )
  let v3 = simd_rotr16(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr12(@simd.v128_xor(v1, v2))
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 0, off + 28, off + 16, off + 60),
  )
  let v3 = simd_rotr8(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr7(@simd.v128_xor(v1, v2))
  // Diagonalize rows (`shuffle_left_1/2/3`).
  let v1 = simd_row_left1(v1)
  let v2 = simd_row_left2(v2)
  let v3 = simd_row_left3(v3)
  // Round 4 diagonal half-G pair.
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 56, off + 44, off + 24, off + 12),
  )
  let v3 = simd_rotr16(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr12(@simd.v128_xor(v1, v2))
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 4, off + 48, off + 32, off + 52),
  )
  let v3 = simd_rotr8(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr7(@simd.v128_xor(v1, v2))
  // Restore canonical rows (`unshuffle` = right rotations 1, 2, 3).
  let v1 = simd_row_left3(v1)
  let v2 = simd_row_left2(v2)
  let v3 = simd_row_left1(v3)
  // Round 5 column half-G pair (SIGMA row 5).
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 8, off + 24, off + 0, off + 32),
  )
  let v3 = simd_rotr16(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr12(@simd.v128_xor(v1, v2))
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 48, off + 40, off + 44, off + 12),
  )
  let v3 = simd_rotr8(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr7(@simd.v128_xor(v1, v2))
  // Diagonalize rows (`shuffle_left_1/2/3`).
  let v1 = simd_row_left1(v1)
  let v2 = simd_row_left2(v2)
  let v3 = simd_row_left3(v3)
  // Round 5 diagonal half-G pair.
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 16, off + 28, off + 60, off + 4),
  )
  let v3 = simd_rotr16(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr12(@simd.v128_xor(v1, v2))
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 52, off + 20, off + 56, off + 36),
  )
  let v3 = simd_rotr8(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr7(@simd.v128_xor(v1, v2))
  // Restore canonical rows (`unshuffle` = right rotations 1, 2, 3).
  let v1 = simd_row_left3(v1)
  let v2 = simd_row_left2(v2)
  let v3 = simd_row_left1(v3)
  // Round 6 column half-G pair (SIGMA row 6).
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 48, off + 4, off + 56, off + 16),
  )
  let v3 = simd_rotr16(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr12(@simd.v128_xor(v1, v2))
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 20, off + 60, off + 52, off + 40),
  )
  let v3 = simd_rotr8(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr7(@simd.v128_xor(v1, v2))
  // Diagonalize rows (`shuffle_left_1/2/3`).
  let v1 = simd_row_left1(v1)
  let v2 = simd_row_left2(v2)
  let v3 = simd_row_left3(v3)
  // Round 6 diagonal half-G pair.
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 0, off + 24, off + 36, off + 32),
  )
  let v3 = simd_rotr16(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr12(@simd.v128_xor(v1, v2))
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 28, off + 12, off + 8, off + 44),
  )
  let v3 = simd_rotr8(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr7(@simd.v128_xor(v1, v2))
  // Restore canonical rows (`unshuffle` = right rotations 1, 2, 3).
  let v1 = simd_row_left3(v1)
  let v2 = simd_row_left2(v2)
  let v3 = simd_row_left1(v3)
  // Round 7 column half-G pair (SIGMA row 7).
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 52, off + 28, off + 48, off + 12),
  )
  let v3 = simd_rotr16(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr12(@simd.v128_xor(v1, v2))
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 44, off + 56, off + 4, off + 36),
  )
  let v3 = simd_rotr8(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr7(@simd.v128_xor(v1, v2))
  // Diagonalize rows (`shuffle_left_1/2/3`).
  let v1 = simd_row_left1(v1)
  let v2 = simd_row_left2(v2)
  let v3 = simd_row_left3(v3)
  // Round 7 diagonal half-G pair.
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 20, off + 60, off + 32, off + 8),
  )
  let v3 = simd_rotr16(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr12(@simd.v128_xor(v1, v2))
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 0, off + 16, off + 24, off + 40),
  )
  let v3 = simd_rotr8(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr7(@simd.v128_xor(v1, v2))
  // Restore canonical rows (`unshuffle` = right rotations 1, 2, 3).
  let v1 = simd_row_left3(v1)
  let v2 = simd_row_left2(v2)
  let v3 = simd_row_left1(v3)
  // Round 8 column half-G pair (SIGMA row 8).
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 24, off + 56, off + 44, off + 0),
  )
  let v3 = simd_rotr16(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr12(@simd.v128_xor(v1, v2))
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 60, off + 36, off + 12, off + 32),
  )
  let v3 = simd_rotr8(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr7(@simd.v128_xor(v1, v2))
  // Diagonalize rows (`shuffle_left_1/2/3`).
  let v1 = simd_row_left1(v1)
  let v2 = simd_row_left2(v2)
  let v3 = simd_row_left3(v3)
  // Round 8 diagonal half-G pair.
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 48, off + 52, off + 4, off + 40),
  )
  let v3 = simd_rotr16(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr12(@simd.v128_xor(v1, v2))
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 8, off + 28, off + 16, off + 20),
  )
  let v3 = simd_rotr8(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr7(@simd.v128_xor(v1, v2))
  // Restore canonical rows (`unshuffle` = right rotations 1, 2, 3).
  let v1 = simd_row_left3(v1)
  let v2 = simd_row_left2(v2)
  let v3 = simd_row_left1(v3)
  // Round 9 column half-G pair (SIGMA row 9).
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 40, off + 32, off + 28, off + 4),
  )
  let v3 = simd_rotr16(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr12(@simd.v128_xor(v1, v2))
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 8, off + 16, off + 24, off + 20),
  )
  let v3 = simd_rotr8(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr7(@simd.v128_xor(v1, v2))
  // Diagonalize rows (`shuffle_left_1/2/3`).
  let v1 = simd_row_left1(v1)
  let v2 = simd_row_left2(v2)
  let v3 = simd_row_left3(v3)
  // Round 9 diagonal half-G pair.
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 60, off + 36, off + 12, off + 52),
  )
  let v3 = simd_rotr16(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr12(@simd.v128_xor(v1, v2))
  let v0 = @simd.i32x4_add(
    @simd.i32x4_add(v0, v1),
    simd_gather4(fa, off + 44, off + 56, off + 48, off + 0),
  )
  let v3 = simd_rotr8(@simd.v128_xor(v3, v0))
  let v2 = @simd.i32x4_add(v2, v3)
  let v1 = simd_rotr7(@simd.v128_xor(v1, v2))
  // Restore canonical rows (`unshuffle` = right rotations 1, 2, 3).
  let v1 = simd_row_left3(v1)
  let v2 = simd_row_left2(v2)
  let v3 = simd_row_left1(v3)
  let ff0 = @simd.v128_xor(v0, v2)
  let ff1 = @simd.v128_xor(v1, v3)
  h.unsafe_set(0, h.unsafe_get(0) ^ @simd.i32x4_extract_lane(ff0, 0))
  h.unsafe_set(1, h.unsafe_get(1) ^ @simd.i32x4_extract_lane(ff0, 1))
  h.unsafe_set(2, h.unsafe_get(2) ^ @simd.i32x4_extract_lane(ff0, 2))
  h.unsafe_set(3, h.unsafe_get(3) ^ @simd.i32x4_extract_lane(ff0, 3))
  h.unsafe_set(4, h.unsafe_get(4) ^ @simd.i32x4_extract_lane(ff1, 0))
  h.unsafe_set(5, h.unsafe_get(5) ^ @simd.i32x4_extract_lane(ff1, 1))
  h.unsafe_set(6, h.unsafe_get(6) ^ @simd.i32x4_extract_lane(ff1, 2))
  h.unsafe_set(7, h.unsafe_get(7) ^ @simd.i32x4_extract_lane(ff1, 3))
}
