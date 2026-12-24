///|
/// Packs two 64-bit values into an `i64x2` vector in lanes `(0, 1)` using
/// hardware splat and lane replacement (avoids `i64x2_const` fallback calls).
#cfg(any(target="native", target="wasm"))
#inline
fn pair_u64(lo : UInt64, hi : UInt64) -> V128 {
  @simd.i64x2_replace_lane(@simd.i64x2_splat(lo), hi, 1)
}

///|
/// Loads two little-endian 64-bit words at byte offsets `off_a` and `off_b`
/// of `block` into `i64x2` lanes 0 and 1 with unaligned-safe 64-bit loads.
#cfg(any(target="native", target="wasm"))
#inline
fn load_pair_u64(
  block : FixedArray[Byte],
  off_a : Int32,
  off_b : Int32,
) -> V128 {
  @simd.v128_load64_lane(block, off_b, @simd.v128_load64_zero(block, off_a), 1)
}

///|
/// Selects `[x_hi, y_lo]` from two `i64x2` vectors using native SSE2 lane
/// extract/splat/replace operations (pure XMM register instructions without
/// SSSE3 byte-shuffle scalarization or heap allocation).
#cfg(target="native")
#inline
fn align64x2(x : V128, y : V128) -> V128 {
  let hi = @simd.i64x2_extract_lane(x, 1)
  let lo = @simd.i64x2_extract_lane(y, 0)
  @simd.i64x2_replace_lane(@simd.i64x2_splat(hi), lo, 1)
}

///|
/// Selects `[x_hi, y_lo]` from two `i64x2` vectors with one Wasm byte shuffle.
#cfg(target="wasm")
#inline
fn align64x2(x : V128, y : V128) -> V128 {
  @simd.i8x16_shuffle(
    x, y, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23,
  )
}

///|
/// `Bytes` and `FixedArray[Byte]` share one backing layout on native and
/// linear-memory Wasm (same cast as core `sha512_simd`); never used on `wasm-gc`/`js`.
#cfg(any(target="native", target="wasm"))
fn bytes_as_fixedarray(data : Bytes) -> FixedArray[Byte] = "%identity"

///|
/// Compresses one 128-byte block with 12 straight-line BLAKE2b rounds on eight
/// local `V128` (`i64x2`) registers holding word pairs `[w0,w1]` ... `[w14,w15]`.
///
/// Two column G functions share lanes of each column mixing step; for diagonal
/// mixing, `align64x2` pairs the diagonal words into lanes and the inverse
/// permutation restores canonical pair order (only `c` register bindings swap).
/// `(t0, t1)` is the 128-bit byte counter and `last` sets `f0` (`f1` is always 0
/// because `last_node` is false in sequential mode). `h` is updated in place and
/// `block[off..off + 128]` is only read. Adapted from `portable.rs` round math and
/// `sse41.rs` two-lane mixing structure. No per-round heap allocation occurs.
#cfg(any(target="native", target="wasm"))
fn compress_block_simd(
  h : FixedArray[UInt64],
  block : FixedArray[Byte],
  off : Int32,
  t0 : UInt64,
  t1 : UInt64,
  last : Bool,
) -> Unit {
  let f0 = if last { 0xFFFFFFFFFFFFFFFFUL } else { 0UL }
  let p0_init = pair_u64(h.unsafe_get(0), h.unsafe_get(1))
  let p1_init = pair_u64(h.unsafe_get(2), h.unsafe_get(3))
  let q0_init = pair_u64(h.unsafe_get(4), h.unsafe_get(5))
  let q1_init = pair_u64(h.unsafe_get(6), h.unsafe_get(7))
  let r0_init = pair_u64(0x6A09E667F3BCC908UL, 0xBB67AE8584CAA73BUL)
  let r1_init = pair_u64(0x3C6EF372FE94F82BUL, 0xA54FF53A5F1D36F1UL)
  let iv45 = pair_u64(0x510E527FADE682D1UL, 0x9B05688C2B3E6C1FUL)
  let t01 = pair_u64(t0, t1)
  let s0_init = @simd.v128_xor(iv45, t01)
  let s1_init = pair_u64(0x1F83D9ABFB41BD6BUL ^ f0, 0x5BE0CD19137E2179UL)
  // Round 0 column mixing.
  let cmx0_0 = load_pair_u64(block, off, off + 16)
  let cmy0_0 = load_pair_u64(block, off + 8, off + 24)
  let cmx1_0 = load_pair_u64(block, off + 32, off + 48)
  let cmy1_0 = load_pair_u64(block, off + 40, off + 56)
  let c0_a1x = @simd.i64x2_add(@simd.i64x2_add(p0_init, q0_init), cmx0_0)
  let c0_b1x = @simd.i64x2_add(@simd.i64x2_add(p1_init, q1_init), cmx1_0)
  let c0_t2a = @simd.v128_xor(s0_init, c0_a1x)
  let c0_t2b = @simd.v128_xor(s1_init, c0_b1x)
  let c0_r2a = @simd.v128_or_(
    @simd.i64x2_shr_u(c0_t2a, 32),
    @simd.i64x2_shl(c0_t2a, 32),
  )
  let c0_r2b = @simd.v128_or_(
    @simd.i64x2_shr_u(c0_t2b, 32),
    @simd.i64x2_shl(c0_t2b, 32),
  )
  let c0_c3a = @simd.i64x2_add(r0_init, c0_r2a)
  let c0_c3b = @simd.i64x2_add(r1_init, c0_r2b)
  let c0_t4a = @simd.v128_xor(q0_init, c0_c3a)
  let c0_t4b = @simd.v128_xor(q1_init, c0_c3b)
  let c0_r4a = @simd.v128_or_(
    @simd.i64x2_shr_u(c0_t4a, 24),
    @simd.i64x2_shl(c0_t4a, 40),
  )
  let c0_r4b = @simd.v128_or_(
    @simd.i64x2_shr_u(c0_t4b, 24),
    @simd.i64x2_shl(c0_t4b, 40),
  )
  let c0_a5x = @simd.i64x2_add(@simd.i64x2_add(c0_a1x, c0_r4a), cmy0_0)
  let c0_b5x = @simd.i64x2_add(@simd.i64x2_add(c0_b1x, c0_r4b), cmy1_0)
  let c0_t6a = @simd.v128_xor(c0_r2a, c0_a5x)
  let c0_t6b = @simd.v128_xor(c0_r2b, c0_b5x)
  let c0_r6a = @simd.v128_or_(
    @simd.i64x2_shr_u(c0_t6a, 16),
    @simd.i64x2_shl(c0_t6a, 48),
  )
  let c0_r6b = @simd.v128_or_(
    @simd.i64x2_shr_u(c0_t6b, 16),
    @simd.i64x2_shl(c0_t6b, 48),
  )
  let c0_c7a = @simd.i64x2_add(c0_c3a, c0_r6a)
  let c0_c7b = @simd.i64x2_add(c0_c3b, c0_r6b)
  let c0_t8a = @simd.v128_xor(c0_r4a, c0_c7a)
  let c0_t8b = @simd.v128_xor(c0_r4b, c0_c7b)
  let c0_r8a = @simd.v128_or_(
    @simd.i64x2_shr_u(c0_t8a, 63),
    @simd.i64x2_shl(c0_t8a, 1),
  )
  let c0_r8b = @simd.v128_or_(
    @simd.i64x2_shr_u(c0_t8b, 63),
    @simd.i64x2_shl(c0_t8b, 1),
  )
  // Round 0 diagonal mixing.
  let dmx0_0 = load_pair_u64(block, off + 64, off + 80)
  let dmy0_0 = load_pair_u64(block, off + 72, off + 88)
  let dmx1_0 = load_pair_u64(block, off + 96, off + 112)
  let dmy1_0 = load_pair_u64(block, off + 104, off + 120)
  let bd0_0 = align64x2(c0_r8a, c0_r8b)
  let dd0_0 = align64x2(c0_r6b, c0_r6a)
  let bd1_0 = align64x2(c0_r8b, c0_r8a)
  let dd1_0 = align64x2(c0_r6a, c0_r6b)
  let d0_a1x = @simd.i64x2_add(@simd.i64x2_add(c0_a5x, bd0_0), dmx0_0)
  let d0_b1x = @simd.i64x2_add(@simd.i64x2_add(c0_b5x, bd1_0), dmx1_0)
  let d0_t2a = @simd.v128_xor(dd0_0, d0_a1x)
  let d0_t2b = @simd.v128_xor(dd1_0, d0_b1x)
  let d0_r2a = @simd.v128_or_(
    @simd.i64x2_shr_u(d0_t2a, 32),
    @simd.i64x2_shl(d0_t2a, 32),
  )
  let d0_r2b = @simd.v128_or_(
    @simd.i64x2_shr_u(d0_t2b, 32),
    @simd.i64x2_shl(d0_t2b, 32),
  )
  let d0_c3a = @simd.i64x2_add(c0_c7b, d0_r2a)
  let d0_c3b = @simd.i64x2_add(c0_c7a, d0_r2b)
  let d0_t4a = @simd.v128_xor(bd0_0, d0_c3a)
  let d0_t4b = @simd.v128_xor(bd1_0, d0_c3b)
  let d0_r4a = @simd.v128_or_(
    @simd.i64x2_shr_u(d0_t4a, 24),
    @simd.i64x2_shl(d0_t4a, 40),
  )
  let d0_r4b = @simd.v128_or_(
    @simd.i64x2_shr_u(d0_t4b, 24),
    @simd.i64x2_shl(d0_t4b, 40),
  )
  let d0_a5x = @simd.i64x2_add(@simd.i64x2_add(d0_a1x, d0_r4a), dmy0_0)
  let d0_b5x = @simd.i64x2_add(@simd.i64x2_add(d0_b1x, d0_r4b), dmy1_0)
  let d0_t6a = @simd.v128_xor(d0_r2a, d0_a5x)
  let d0_t6b = @simd.v128_xor(d0_r2b, d0_b5x)
  let d0_r6a = @simd.v128_or_(
    @simd.i64x2_shr_u(d0_t6a, 16),
    @simd.i64x2_shl(d0_t6a, 48),
  )
  let d0_r6b = @simd.v128_or_(
    @simd.i64x2_shr_u(d0_t6b, 16),
    @simd.i64x2_shl(d0_t6b, 48),
  )
  let d0_c7a = @simd.i64x2_add(d0_c3a, d0_r6a)
  let d0_c7b = @simd.i64x2_add(d0_c3b, d0_r6b)
  let d0_t8a = @simd.v128_xor(d0_r4a, d0_c7a)
  let d0_t8b = @simd.v128_xor(d0_r4b, d0_c7b)
  let d0_r8a = @simd.v128_or_(
    @simd.i64x2_shr_u(d0_t8a, 63),
    @simd.i64x2_shl(d0_t8a, 1),
  )
  let d0_r8b = @simd.v128_or_(
    @simd.i64x2_shr_u(d0_t8b, 63),
    @simd.i64x2_shl(d0_t8b, 1),
  )
  let q0_n_0 = align64x2(d0_r8b, d0_r8a)
  let q1_n_0 = align64x2(d0_r8a, d0_r8b)
  let s0_n_0 = align64x2(d0_r6a, d0_r6b)
  let s1_n_0 = align64x2(d0_r6b, d0_r6a)
  // Round 1 column mixing.
  let cmx0_1 = load_pair_u64(block, off + 112, off + 32)
  let cmy0_1 = load_pair_u64(block, off + 80, off + 64)
  let cmx1_1 = load_pair_u64(block, off + 72, off + 104)
  let cmy1_1 = load_pair_u64(block, off + 120, off + 48)
  let c1_a1x = @simd.i64x2_add(@simd.i64x2_add(d0_a5x, q0_n_0), cmx0_1)
  let c1_b1x = @simd.i64x2_add(@simd.i64x2_add(d0_b5x, q1_n_0), cmx1_1)
  let c1_t2a = @simd.v128_xor(s0_n_0, c1_a1x)
  let c1_t2b = @simd.v128_xor(s1_n_0, c1_b1x)
  let c1_r2a = @simd.v128_or_(
    @simd.i64x2_shr_u(c1_t2a, 32),
    @simd.i64x2_shl(c1_t2a, 32),
  )
  let c1_r2b = @simd.v128_or_(
    @simd.i64x2_shr_u(c1_t2b, 32),
    @simd.i64x2_shl(c1_t2b, 32),
  )
  let c1_c3a = @simd.i64x2_add(d0_c7b, c1_r2a)
  let c1_c3b = @simd.i64x2_add(d0_c7a, c1_r2b)
  let c1_t4a = @simd.v128_xor(q0_n_0, c1_c3a)
  let c1_t4b = @simd.v128_xor(q1_n_0, c1_c3b)
  let c1_r4a = @simd.v128_or_(
    @simd.i64x2_shr_u(c1_t4a, 24),
    @simd.i64x2_shl(c1_t4a, 40),
  )
  let c1_r4b = @simd.v128_or_(
    @simd.i64x2_shr_u(c1_t4b, 24),
    @simd.i64x2_shl(c1_t4b, 40),
  )
  let c1_a5x = @simd.i64x2_add(@simd.i64x2_add(c1_a1x, c1_r4a), cmy0_1)
  let c1_b5x = @simd.i64x2_add(@simd.i64x2_add(c1_b1x, c1_r4b), cmy1_1)
  let c1_t6a = @simd.v128_xor(c1_r2a, c1_a5x)
  let c1_t6b = @simd.v128_xor(c1_r2b, c1_b5x)
  let c1_r6a = @simd.v128_or_(
    @simd.i64x2_shr_u(c1_t6a, 16),
    @simd.i64x2_shl(c1_t6a, 48),
  )
  let c1_r6b = @simd.v128_or_(
    @simd.i64x2_shr_u(c1_t6b, 16),
    @simd.i64x2_shl(c1_t6b, 48),
  )
  let c1_c7a = @simd.i64x2_add(c1_c3a, c1_r6a)
  let c1_c7b = @simd.i64x2_add(c1_c3b, c1_r6b)
  let c1_t8a = @simd.v128_xor(c1_r4a, c1_c7a)
  let c1_t8b = @simd.v128_xor(c1_r4b, c1_c7b)
  let c1_r8a = @simd.v128_or_(
    @simd.i64x2_shr_u(c1_t8a, 63),
    @simd.i64x2_shl(c1_t8a, 1),
  )
  let c1_r8b = @simd.v128_or_(
    @simd.i64x2_shr_u(c1_t8b, 63),
    @simd.i64x2_shl(c1_t8b, 1),
  )
  // Round 1 diagonal mixing.
  let dmx0_1 = load_pair_u64(block, off + 8, off)
  let dmy0_1 = load_pair_u64(block, off + 96, off + 16)
  let dmx1_1 = load_pair_u64(block, off + 88, off + 40)
  let dmy1_1 = load_pair_u64(block, off + 56, off + 24)
  let bd0_1 = align64x2(c1_r8a, c1_r8b)
  let dd0_1 = align64x2(c1_r6b, c1_r6a)
  let bd1_1 = align64x2(c1_r8b, c1_r8a)
  let dd1_1 = align64x2(c1_r6a, c1_r6b)
  let d1_a1x = @simd.i64x2_add(@simd.i64x2_add(c1_a5x, bd0_1), dmx0_1)
  let d1_b1x = @simd.i64x2_add(@simd.i64x2_add(c1_b5x, bd1_1), dmx1_1)
  let d1_t2a = @simd.v128_xor(dd0_1, d1_a1x)
  let d1_t2b = @simd.v128_xor(dd1_1, d1_b1x)
  let d1_r2a = @simd.v128_or_(
    @simd.i64x2_shr_u(d1_t2a, 32),
    @simd.i64x2_shl(d1_t2a, 32),
  )
  let d1_r2b = @simd.v128_or_(
    @simd.i64x2_shr_u(d1_t2b, 32),
    @simd.i64x2_shl(d1_t2b, 32),
  )
  let d1_c3a = @simd.i64x2_add(c1_c7b, d1_r2a)
  let d1_c3b = @simd.i64x2_add(c1_c7a, d1_r2b)
  let d1_t4a = @simd.v128_xor(bd0_1, d1_c3a)
  let d1_t4b = @simd.v128_xor(bd1_1, d1_c3b)
  let d1_r4a = @simd.v128_or_(
    @simd.i64x2_shr_u(d1_t4a, 24),
    @simd.i64x2_shl(d1_t4a, 40),
  )
  let d1_r4b = @simd.v128_or_(
    @simd.i64x2_shr_u(d1_t4b, 24),
    @simd.i64x2_shl(d1_t4b, 40),
  )
  let d1_a5x = @simd.i64x2_add(@simd.i64x2_add(d1_a1x, d1_r4a), dmy0_1)
  let d1_b5x = @simd.i64x2_add(@simd.i64x2_add(d1_b1x, d1_r4b), dmy1_1)
  let d1_t6a = @simd.v128_xor(d1_r2a, d1_a5x)
  let d1_t6b = @simd.v128_xor(d1_r2b, d1_b5x)
  let d1_r6a = @simd.v128_or_(
    @simd.i64x2_shr_u(d1_t6a, 16),
    @simd.i64x2_shl(d1_t6a, 48),
  )
  let d1_r6b = @simd.v128_or_(
    @simd.i64x2_shr_u(d1_t6b, 16),
    @simd.i64x2_shl(d1_t6b, 48),
  )
  let d1_c7a = @simd.i64x2_add(d1_c3a, d1_r6a)
  let d1_c7b = @simd.i64x2_add(d1_c3b, d1_r6b)
  let d1_t8a = @simd.v128_xor(d1_r4a, d1_c7a)
  let d1_t8b = @simd.v128_xor(d1_r4b, d1_c7b)
  let d1_r8a = @simd.v128_or_(
    @simd.i64x2_shr_u(d1_t8a, 63),
    @simd.i64x2_shl(d1_t8a, 1),
  )
  let d1_r8b = @simd.v128_or_(
    @simd.i64x2_shr_u(d1_t8b, 63),
    @simd.i64x2_shl(d1_t8b, 1),
  )
  let q0_n_1 = align64x2(d1_r8b, d1_r8a)
  let q1_n_1 = align64x2(d1_r8a, d1_r8b)
  let s0_n_1 = align64x2(d1_r6a, d1_r6b)
  let s1_n_1 = align64x2(d1_r6b, d1_r6a)
  // Round 2 column mixing.
  let cmx0_2 = load_pair_u64(block, off + 88, off + 96)
  let cmy0_2 = load_pair_u64(block, off + 64, off)
  let cmx1_2 = load_pair_u64(block, off + 40, off + 120)
  let cmy1_2 = load_pair_u64(block, off + 16, off + 104)
  let c2_a1x = @simd.i64x2_add(@simd.i64x2_add(d1_a5x, q0_n_1), cmx0_2)
  let c2_b1x = @simd.i64x2_add(@simd.i64x2_add(d1_b5x, q1_n_1), cmx1_2)
  let c2_t2a = @simd.v128_xor(s0_n_1, c2_a1x)
  let c2_t2b = @simd.v128_xor(s1_n_1, c2_b1x)
  let c2_r2a = @simd.v128_or_(
    @simd.i64x2_shr_u(c2_t2a, 32),
    @simd.i64x2_shl(c2_t2a, 32),
  )
  let c2_r2b = @simd.v128_or_(
    @simd.i64x2_shr_u(c2_t2b, 32),
    @simd.i64x2_shl(c2_t2b, 32),
  )
  let c2_c3a = @simd.i64x2_add(d1_c7b, c2_r2a)
  let c2_c3b = @simd.i64x2_add(d1_c7a, c2_r2b)
  let c2_t4a = @simd.v128_xor(q0_n_1, c2_c3a)
  let c2_t4b = @simd.v128_xor(q1_n_1, c2_c3b)
  let c2_r4a = @simd.v128_or_(
    @simd.i64x2_shr_u(c2_t4a, 24),
    @simd.i64x2_shl(c2_t4a, 40),
  )
  let c2_r4b = @simd.v128_or_(
    @simd.i64x2_shr_u(c2_t4b, 24),
    @simd.i64x2_shl(c2_t4b, 40),
  )
  let c2_a5x = @simd.i64x2_add(@simd.i64x2_add(c2_a1x, c2_r4a), cmy0_2)
  let c2_b5x = @simd.i64x2_add(@simd.i64x2_add(c2_b1x, c2_r4b), cmy1_2)
  let c2_t6a = @simd.v128_xor(c2_r2a, c2_a5x)
  let c2_t6b = @simd.v128_xor(c2_r2b, c2_b5x)
  let c2_r6a = @simd.v128_or_(
    @simd.i64x2_shr_u(c2_t6a, 16),
    @simd.i64x2_shl(c2_t6a, 48),
  )
  let c2_r6b = @simd.v128_or_(
    @simd.i64x2_shr_u(c2_t6b, 16),
    @simd.i64x2_shl(c2_t6b, 48),
  )
  let c2_c7a = @simd.i64x2_add(c2_c3a, c2_r6a)
  let c2_c7b = @simd.i64x2_add(c2_c3b, c2_r6b)
  let c2_t8a = @simd.v128_xor(c2_r4a, c2_c7a)
  let c2_t8b = @simd.v128_xor(c2_r4b, c2_c7b)
  let c2_r8a = @simd.v128_or_(
    @simd.i64x2_shr_u(c2_t8a, 63),
    @simd.i64x2_shl(c2_t8a, 1),
  )
  let c2_r8b = @simd.v128_or_(
    @simd.i64x2_shr_u(c2_t8b, 63),
    @simd.i64x2_shl(c2_t8b, 1),
  )
  // Round 2 diagonal mixing.
  let dmx0_2 = load_pair_u64(block, off + 80, off + 24)
  let dmy0_2 = load_pair_u64(block, off + 112, off + 48)
  let dmx1_2 = load_pair_u64(block, off + 56, off + 72)
  let dmy1_2 = load_pair_u64(block, off + 8, off + 32)
  let bd0_2 = align64x2(c2_r8a, c2_r8b)
  let dd0_2 = align64x2(c2_r6b, c2_r6a)
  let bd1_2 = align64x2(c2_r8b, c2_r8a)
  let dd1_2 = align64x2(c2_r6a, c2_r6b)
  let d2_a1x = @simd.i64x2_add(@simd.i64x2_add(c2_a5x, bd0_2), dmx0_2)
  let d2_b1x = @simd.i64x2_add(@simd.i64x2_add(c2_b5x, bd1_2), dmx1_2)
  let d2_t2a = @simd.v128_xor(dd0_2, d2_a1x)
  let d2_t2b = @simd.v128_xor(dd1_2, d2_b1x)
  let d2_r2a = @simd.v128_or_(
    @simd.i64x2_shr_u(d2_t2a, 32),
    @simd.i64x2_shl(d2_t2a, 32),
  )
  let d2_r2b = @simd.v128_or_(
    @simd.i64x2_shr_u(d2_t2b, 32),
    @simd.i64x2_shl(d2_t2b, 32),
  )
  let d2_c3a = @simd.i64x2_add(c2_c7b, d2_r2a)
  let d2_c3b = @simd.i64x2_add(c2_c7a, d2_r2b)
  let d2_t4a = @simd.v128_xor(bd0_2, d2_c3a)
  let d2_t4b = @simd.v128_xor(bd1_2, d2_c3b)
  let d2_r4a = @simd.v128_or_(
    @simd.i64x2_shr_u(d2_t4a, 24),
    @simd.i64x2_shl(d2_t4a, 40),
  )
  let d2_r4b = @simd.v128_or_(
    @simd.i64x2_shr_u(d2_t4b, 24),
    @simd.i64x2_shl(d2_t4b, 40),
  )
  let d2_a5x = @simd.i64x2_add(@simd.i64x2_add(d2_a1x, d2_r4a), dmy0_2)
  let d2_b5x = @simd.i64x2_add(@simd.i64x2_add(d2_b1x, d2_r4b), dmy1_2)
  let d2_t6a = @simd.v128_xor(d2_r2a, d2_a5x)
  let d2_t6b = @simd.v128_xor(d2_r2b, d2_b5x)
  let d2_r6a = @simd.v128_or_(
    @simd.i64x2_shr_u(d2_t6a, 16),
    @simd.i64x2_shl(d2_t6a, 48),
  )
  let d2_r6b = @simd.v128_or_(
    @simd.i64x2_shr_u(d2_t6b, 16),
    @simd.i64x2_shl(d2_t6b, 48),
  )
  let d2_c7a = @simd.i64x2_add(d2_c3a, d2_r6a)
  let d2_c7b = @simd.i64x2_add(d2_c3b, d2_r6b)
  let d2_t8a = @simd.v128_xor(d2_r4a, d2_c7a)
  let d2_t8b = @simd.v128_xor(d2_r4b, d2_c7b)
  let d2_r8a = @simd.v128_or_(
    @simd.i64x2_shr_u(d2_t8a, 63),
    @simd.i64x2_shl(d2_t8a, 1),
  )
  let d2_r8b = @simd.v128_or_(
    @simd.i64x2_shr_u(d2_t8b, 63),
    @simd.i64x2_shl(d2_t8b, 1),
  )
  let q0_n_2 = align64x2(d2_r8b, d2_r8a)
  let q1_n_2 = align64x2(d2_r8a, d2_r8b)
  let s0_n_2 = align64x2(d2_r6a, d2_r6b)
  let s1_n_2 = align64x2(d2_r6b, d2_r6a)
  // Round 3 column mixing.
  let cmx0_3 = load_pair_u64(block, off + 56, off + 24)
  let cmy0_3 = load_pair_u64(block, off + 72, off + 8)
  let cmx1_3 = load_pair_u64(block, off + 104, off + 88)
  let cmy1_3 = load_pair_u64(block, off + 96, off + 112)
  let c3_a1x = @simd.i64x2_add(@simd.i64x2_add(d2_a5x, q0_n_2), cmx0_3)
  let c3_b1x = @simd.i64x2_add(@simd.i64x2_add(d2_b5x, q1_n_2), cmx1_3)
  let c3_t2a = @simd.v128_xor(s0_n_2, c3_a1x)
  let c3_t2b = @simd.v128_xor(s1_n_2, c3_b1x)
  let c3_r2a = @simd.v128_or_(
    @simd.i64x2_shr_u(c3_t2a, 32),
    @simd.i64x2_shl(c3_t2a, 32),
  )
  let c3_r2b = @simd.v128_or_(
    @simd.i64x2_shr_u(c3_t2b, 32),
    @simd.i64x2_shl(c3_t2b, 32),
  )
  let c3_c3a = @simd.i64x2_add(d2_c7b, c3_r2a)
  let c3_c3b = @simd.i64x2_add(d2_c7a, c3_r2b)
  let c3_t4a = @simd.v128_xor(q0_n_2, c3_c3a)
  let c3_t4b = @simd.v128_xor(q1_n_2, c3_c3b)
  let c3_r4a = @simd.v128_or_(
    @simd.i64x2_shr_u(c3_t4a, 24),
    @simd.i64x2_shl(c3_t4a, 40),
  )
  let c3_r4b = @simd.v128_or_(
    @simd.i64x2_shr_u(c3_t4b, 24),
    @simd.i64x2_shl(c3_t4b, 40),
  )
  let c3_a5x = @simd.i64x2_add(@simd.i64x2_add(c3_a1x, c3_r4a), cmy0_3)
  let c3_b5x = @simd.i64x2_add(@simd.i64x2_add(c3_b1x, c3_r4b), cmy1_3)
  let c3_t6a = @simd.v128_xor(c3_r2a, c3_a5x)
  let c3_t6b = @simd.v128_xor(c3_r2b, c3_b5x)
  let c3_r6a = @simd.v128_or_(
    @simd.i64x2_shr_u(c3_t6a, 16),
    @simd.i64x2_shl(c3_t6a, 48),
  )
  let c3_r6b = @simd.v128_or_(
    @simd.i64x2_shr_u(c3_t6b, 16),
    @simd.i64x2_shl(c3_t6b, 48),
  )
  let c3_c7a = @simd.i64x2_add(c3_c3a, c3_r6a)
  let c3_c7b = @simd.i64x2_add(c3_c3b, c3_r6b)
  let c3_t8a = @simd.v128_xor(c3_r4a, c3_c7a)
  let c3_t8b = @simd.v128_xor(c3_r4b, c3_c7b)
  let c3_r8a = @simd.v128_or_(
    @simd.i64x2_shr_u(c3_t8a, 63),
    @simd.i64x2_shl(c3_t8a, 1),
  )
  let c3_r8b = @simd.v128_or_(
    @simd.i64x2_shr_u(c3_t8b, 63),
    @simd.i64x2_shl(c3_t8b, 1),
  )
  // Round 3 diagonal mixing.
  let dmx0_3 = load_pair_u64(block, off + 16, off + 40)
  let dmy0_3 = load_pair_u64(block, off + 48, off + 80)
  let dmx1_3 = load_pair_u64(block, off + 32, off + 120)
  let dmy1_3 = load_pair_u64(block, off, off + 64)
  let bd0_3 = align64x2(c3_r8a, c3_r8b)
  let dd0_3 = align64x2(c3_r6b, c3_r6a)
  let bd1_3 = align64x2(c3_r8b, c3_r8a)
  let dd1_3 = align64x2(c3_r6a, c3_r6b)
  let d3_a1x = @simd.i64x2_add(@simd.i64x2_add(c3_a5x, bd0_3), dmx0_3)
  let d3_b1x = @simd.i64x2_add(@simd.i64x2_add(c3_b5x, bd1_3), dmx1_3)
  let d3_t2a = @simd.v128_xor(dd0_3, d3_a1x)
  let d3_t2b = @simd.v128_xor(dd1_3, d3_b1x)
  let d3_r2a = @simd.v128_or_(
    @simd.i64x2_shr_u(d3_t2a, 32),
    @simd.i64x2_shl(d3_t2a, 32),
  )
  let d3_r2b = @simd.v128_or_(
    @simd.i64x2_shr_u(d3_t2b, 32),
    @simd.i64x2_shl(d3_t2b, 32),
  )
  let d3_c3a = @simd.i64x2_add(c3_c7b, d3_r2a)
  let d3_c3b = @simd.i64x2_add(c3_c7a, d3_r2b)
  let d3_t4a = @simd.v128_xor(bd0_3, d3_c3a)
  let d3_t4b = @simd.v128_xor(bd1_3, d3_c3b)
  let d3_r4a = @simd.v128_or_(
    @simd.i64x2_shr_u(d3_t4a, 24),
    @simd.i64x2_shl(d3_t4a, 40),
  )
  let d3_r4b = @simd.v128_or_(
    @simd.i64x2_shr_u(d3_t4b, 24),
    @simd.i64x2_shl(d3_t4b, 40),
  )
  let d3_a5x = @simd.i64x2_add(@simd.i64x2_add(d3_a1x, d3_r4a), dmy0_3)
  let d3_b5x = @simd.i64x2_add(@simd.i64x2_add(d3_b1x, d3_r4b), dmy1_3)
  let d3_t6a = @simd.v128_xor(d3_r2a, d3_a5x)
  let d3_t6b = @simd.v128_xor(d3_r2b, d3_b5x)
  let d3_r6a = @simd.v128_or_(
    @simd.i64x2_shr_u(d3_t6a, 16),
    @simd.i64x2_shl(d3_t6a, 48),
  )
  let d3_r6b = @simd.v128_or_(
    @simd.i64x2_shr_u(d3_t6b, 16),
    @simd.i64x2_shl(d3_t6b, 48),
  )
  let d3_c7a = @simd.i64x2_add(d3_c3a, d3_r6a)
  let d3_c7b = @simd.i64x2_add(d3_c3b, d3_r6b)
  let d3_t8a = @simd.v128_xor(d3_r4a, d3_c7a)
  let d3_t8b = @simd.v128_xor(d3_r4b, d3_c7b)
  let d3_r8a = @simd.v128_or_(
    @simd.i64x2_shr_u(d3_t8a, 63),
    @simd.i64x2_shl(d3_t8a, 1),
  )
  let d3_r8b = @simd.v128_or_(
    @simd.i64x2_shr_u(d3_t8b, 63),
    @simd.i64x2_shl(d3_t8b, 1),
  )
  let q0_n_3 = align64x2(d3_r8b, d3_r8a)
  let q1_n_3 = align64x2(d3_r8a, d3_r8b)
  let s0_n_3 = align64x2(d3_r6a, d3_r6b)
  let s1_n_3 = align64x2(d3_r6b, d3_r6a)
  // Round 4 column mixing.
  let cmx0_4 = load_pair_u64(block, off + 72, off + 40)
  let cmy0_4 = load_pair_u64(block, off, off + 56)
  let cmx1_4 = load_pair_u64(block, off + 16, off + 80)
  let cmy1_4 = load_pair_u64(block, off + 32, off + 120)
  let c4_a1x = @simd.i64x2_add(@simd.i64x2_add(d3_a5x, q0_n_3), cmx0_4)
  let c4_b1x = @simd.i64x2_add(@simd.i64x2_add(d3_b5x, q1_n_3), cmx1_4)
  let c4_t2a = @simd.v128_xor(s0_n_3, c4_a1x)
  let c4_t2b = @simd.v128_xor(s1_n_3, c4_b1x)
  let c4_r2a = @simd.v128_or_(
    @simd.i64x2_shr_u(c4_t2a, 32),
    @simd.i64x2_shl(c4_t2a, 32),
  )
  let c4_r2b = @simd.v128_or_(
    @simd.i64x2_shr_u(c4_t2b, 32),
    @simd.i64x2_shl(c4_t2b, 32),
  )
  let c4_c3a = @simd.i64x2_add(d3_c7b, c4_r2a)
  let c4_c3b = @simd.i64x2_add(d3_c7a, c4_r2b)
  let c4_t4a = @simd.v128_xor(q0_n_3, c4_c3a)
  let c4_t4b = @simd.v128_xor(q1_n_3, c4_c3b)
  let c4_r4a = @simd.v128_or_(
    @simd.i64x2_shr_u(c4_t4a, 24),
    @simd.i64x2_shl(c4_t4a, 40),
  )
  let c4_r4b = @simd.v128_or_(
    @simd.i64x2_shr_u(c4_t4b, 24),
    @simd.i64x2_shl(c4_t4b, 40),
  )
  let c4_a5x = @simd.i64x2_add(@simd.i64x2_add(c4_a1x, c4_r4a), cmy0_4)
  let c4_b5x = @simd.i64x2_add(@simd.i64x2_add(c4_b1x, c4_r4b), cmy1_4)
  let c4_t6a = @simd.v128_xor(c4_r2a, c4_a5x)
  let c4_t6b = @simd.v128_xor(c4_r2b, c4_b5x)
  let c4_r6a = @simd.v128_or_(
    @simd.i64x2_shr_u(c4_t6a, 16),
    @simd.i64x2_shl(c4_t6a, 48),
  )
  let c4_r6b = @simd.v128_or_(
    @simd.i64x2_shr_u(c4_t6b, 16),
    @simd.i64x2_shl(c4_t6b, 48),
  )
  let c4_c7a = @simd.i64x2_add(c4_c3a, c4_r6a)
  let c4_c7b = @simd.i64x2_add(c4_c3b, c4_r6b)
  let c4_t8a = @simd.v128_xor(c4_r4a, c4_c7a)
  let c4_t8b = @simd.v128_xor(c4_r4b, c4_c7b)
  let c4_r8a = @simd.v128_or_(
    @simd.i64x2_shr_u(c4_t8a, 63),
    @simd.i64x2_shl(c4_t8a, 1),
  )
  let c4_r8b = @simd.v128_or_(
    @simd.i64x2_shr_u(c4_t8b, 63),
    @simd.i64x2_shl(c4_t8b, 1),
  )
  // Round 4 diagonal mixing.
  let dmx0_4 = load_pair_u64(block, off + 112, off + 88)
  let dmy0_4 = load_pair_u64(block, off + 8, off + 96)
  let dmx1_4 = load_pair_u64(block, off + 48, off + 24)
  let dmy1_4 = load_pair_u64(block, off + 64, off + 104)
  let bd0_4 = align64x2(c4_r8a, c4_r8b)
  let dd0_4 = align64x2(c4_r6b, c4_r6a)
  let bd1_4 = align64x2(c4_r8b, c4_r8a)
  let dd1_4 = align64x2(c4_r6a, c4_r6b)
  let d4_a1x = @simd.i64x2_add(@simd.i64x2_add(c4_a5x, bd0_4), dmx0_4)
  let d4_b1x = @simd.i64x2_add(@simd.i64x2_add(c4_b5x, bd1_4), dmx1_4)
  let d4_t2a = @simd.v128_xor(dd0_4, d4_a1x)
  let d4_t2b = @simd.v128_xor(dd1_4, d4_b1x)
  let d4_r2a = @simd.v128_or_(
    @simd.i64x2_shr_u(d4_t2a, 32),
    @simd.i64x2_shl(d4_t2a, 32),
  )
  let d4_r2b = @simd.v128_or_(
    @simd.i64x2_shr_u(d4_t2b, 32),
    @simd.i64x2_shl(d4_t2b, 32),
  )
  let d4_c3a = @simd.i64x2_add(c4_c7b, d4_r2a)
  let d4_c3b = @simd.i64x2_add(c4_c7a, d4_r2b)
  let d4_t4a = @simd.v128_xor(bd0_4, d4_c3a)
  let d4_t4b = @simd.v128_xor(bd1_4, d4_c3b)
  let d4_r4a = @simd.v128_or_(
    @simd.i64x2_shr_u(d4_t4a, 24),
    @simd.i64x2_shl(d4_t4a, 40),
  )
  let d4_r4b = @simd.v128_or_(
    @simd.i64x2_shr_u(d4_t4b, 24),
    @simd.i64x2_shl(d4_t4b, 40),
  )
  let d4_a5x = @simd.i64x2_add(@simd.i64x2_add(d4_a1x, d4_r4a), dmy0_4)
  let d4_b5x = @simd.i64x2_add(@simd.i64x2_add(d4_b1x, d4_r4b), dmy1_4)
  let d4_t6a = @simd.v128_xor(d4_r2a, d4_a5x)
  let d4_t6b = @simd.v128_xor(d4_r2b, d4_b5x)
  let d4_r6a = @simd.v128_or_(
    @simd.i64x2_shr_u(d4_t6a, 16),
    @simd.i64x2_shl(d4_t6a, 48),
  )
  let d4_r6b = @simd.v128_or_(
    @simd.i64x2_shr_u(d4_t6b, 16),
    @simd.i64x2_shl(d4_t6b, 48),
  )
  let d4_c7a = @simd.i64x2_add(d4_c3a, d4_r6a)
  let d4_c7b = @simd.i64x2_add(d4_c3b, d4_r6b)
  let d4_t8a = @simd.v128_xor(d4_r4a, d4_c7a)
  let d4_t8b = @simd.v128_xor(d4_r4b, d4_c7b)
  let d4_r8a = @simd.v128_or_(
    @simd.i64x2_shr_u(d4_t8a, 63),
    @simd.i64x2_shl(d4_t8a, 1),
  )
  let d4_r8b = @simd.v128_or_(
    @simd.i64x2_shr_u(d4_t8b, 63),
    @simd.i64x2_shl(d4_t8b, 1),
  )
  let q0_n_4 = align64x2(d4_r8b, d4_r8a)
  let q1_n_4 = align64x2(d4_r8a, d4_r8b)
  let s0_n_4 = align64x2(d4_r6a, d4_r6b)
  let s1_n_4 = align64x2(d4_r6b, d4_r6a)
  // Round 5 column mixing.
  let cmx0_5 = load_pair_u64(block, off + 16, off + 48)
  let cmy0_5 = load_pair_u64(block, off + 96, off + 80)
  let cmx1_5 = load_pair_u64(block, off, off + 64)
  let cmy1_5 = load_pair_u64(block, off + 88, off + 24)
  let c5_a1x = @simd.i64x2_add(@simd.i64x2_add(d4_a5x, q0_n_4), cmx0_5)
  let c5_b1x = @simd.i64x2_add(@simd.i64x2_add(d4_b5x, q1_n_4), cmx1_5)
  let c5_t2a = @simd.v128_xor(s0_n_4, c5_a1x)
  let c5_t2b = @simd.v128_xor(s1_n_4, c5_b1x)
  let c5_r2a = @simd.v128_or_(
    @simd.i64x2_shr_u(c5_t2a, 32),
    @simd.i64x2_shl(c5_t2a, 32),
  )
  let c5_r2b = @simd.v128_or_(
    @simd.i64x2_shr_u(c5_t2b, 32),
    @simd.i64x2_shl(c5_t2b, 32),
  )
  let c5_c3a = @simd.i64x2_add(d4_c7b, c5_r2a)
  let c5_c3b = @simd.i64x2_add(d4_c7a, c5_r2b)
  let c5_t4a = @simd.v128_xor(q0_n_4, c5_c3a)
  let c5_t4b = @simd.v128_xor(q1_n_4, c5_c3b)
  let c5_r4a = @simd.v128_or_(
    @simd.i64x2_shr_u(c5_t4a, 24),
    @simd.i64x2_shl(c5_t4a, 40),
  )
  let c5_r4b = @simd.v128_or_(
    @simd.i64x2_shr_u(c5_t4b, 24),
    @simd.i64x2_shl(c5_t4b, 40),
  )
  let c5_a5x = @simd.i64x2_add(@simd.i64x2_add(c5_a1x, c5_r4a), cmy0_5)
  let c5_b5x = @simd.i64x2_add(@simd.i64x2_add(c5_b1x, c5_r4b), cmy1_5)
  let c5_t6a = @simd.v128_xor(c5_r2a, c5_a5x)
  let c5_t6b = @simd.v128_xor(c5_r2b, c5_b5x)
  let c5_r6a = @simd.v128_or_(
    @simd.i64x2_shr_u(c5_t6a, 16),
    @simd.i64x2_shl(c5_t6a, 48),
  )
  let c5_r6b = @simd.v128_or_(
    @simd.i64x2_shr_u(c5_t6b, 16),
    @simd.i64x2_shl(c5_t6b, 48),
  )
  let c5_c7a = @simd.i64x2_add(c5_c3a, c5_r6a)
  let c5_c7b = @simd.i64x2_add(c5_c3b, c5_r6b)
  let c5_t8a = @simd.v128_xor(c5_r4a, c5_c7a)
  let c5_t8b = @simd.v128_xor(c5_r4b, c5_c7b)
  let c5_r8a = @simd.v128_or_(
    @simd.i64x2_shr_u(c5_t8a, 63),
    @simd.i64x2_shl(c5_t8a, 1),
  )
  let c5_r8b = @simd.v128_or_(
    @simd.i64x2_shr_u(c5_t8b, 63),
    @simd.i64x2_shl(c5_t8b, 1),
  )
  // Round 5 diagonal mixing.
  let dmx0_5 = load_pair_u64(block, off + 32, off + 56)
  let dmy0_5 = load_pair_u64(block, off + 104, off + 40)
  let dmx1_5 = load_pair_u64(block, off + 120, off + 8)
  let dmy1_5 = load_pair_u64(block, off + 112, off + 72)
  let bd0_5 = align64x2(c5_r8a, c5_r8b)
  let dd0_5 = align64x2(c5_r6b, c5_r6a)
  let bd1_5 = align64x2(c5_r8b, c5_r8a)
  let dd1_5 = align64x2(c5_r6a, c5_r6b)
  let d5_a1x = @simd.i64x2_add(@simd.i64x2_add(c5_a5x, bd0_5), dmx0_5)
  let d5_b1x = @simd.i64x2_add(@simd.i64x2_add(c5_b5x, bd1_5), dmx1_5)
  let d5_t2a = @simd.v128_xor(dd0_5, d5_a1x)
  let d5_t2b = @simd.v128_xor(dd1_5, d5_b1x)
  let d5_r2a = @simd.v128_or_(
    @simd.i64x2_shr_u(d5_t2a, 32),
    @simd.i64x2_shl(d5_t2a, 32),
  )
  let d5_r2b = @simd.v128_or_(
    @simd.i64x2_shr_u(d5_t2b, 32),
    @simd.i64x2_shl(d5_t2b, 32),
  )
  let d5_c3a = @simd.i64x2_add(c5_c7b, d5_r2a)
  let d5_c3b = @simd.i64x2_add(c5_c7a, d5_r2b)
  let d5_t4a = @simd.v128_xor(bd0_5, d5_c3a)
  let d5_t4b = @simd.v128_xor(bd1_5, d5_c3b)
  let d5_r4a = @simd.v128_or_(
    @simd.i64x2_shr_u(d5_t4a, 24),
    @simd.i64x2_shl(d5_t4a, 40),
  )
  let d5_r4b = @simd.v128_or_(
    @simd.i64x2_shr_u(d5_t4b, 24),
    @simd.i64x2_shl(d5_t4b, 40),
  )
  let d5_a5x = @simd.i64x2_add(@simd.i64x2_add(d5_a1x, d5_r4a), dmy0_5)
  let d5_b5x = @simd.i64x2_add(@simd.i64x2_add(d5_b1x, d5_r4b), dmy1_5)
  let d5_t6a = @simd.v128_xor(d5_r2a, d5_a5x)
  let d5_t6b = @simd.v128_xor(d5_r2b, d5_b5x)
  let d5_r6a = @simd.v128_or_(
    @simd.i64x2_shr_u(d5_t6a, 16),
    @simd.i64x2_shl(d5_t6a, 48),
  )
  let d5_r6b = @simd.v128_or_(
    @simd.i64x2_shr_u(d5_t6b, 16),
    @simd.i64x2_shl(d5_t6b, 48),
  )
  let d5_c7a = @simd.i64x2_add(d5_c3a, d5_r6a)
  let d5_c7b = @simd.i64x2_add(d5_c3b, d5_r6b)
  let d5_t8a = @simd.v128_xor(d5_r4a, d5_c7a)
  let d5_t8b = @simd.v128_xor(d5_r4b, d5_c7b)
  let d5_r8a = @simd.v128_or_(
    @simd.i64x2_shr_u(d5_t8a, 63),
    @simd.i64x2_shl(d5_t8a, 1),
  )
  let d5_r8b = @simd.v128_or_(
    @simd.i64x2_shr_u(d5_t8b, 63),
    @simd.i64x2_shl(d5_t8b, 1),
  )
  let q0_n_5 = align64x2(d5_r8b, d5_r8a)
  let q1_n_5 = align64x2(d5_r8a, d5_r8b)
  let s0_n_5 = align64x2(d5_r6a, d5_r6b)
  let s1_n_5 = align64x2(d5_r6b, d5_r6a)
  // Round 6 column mixing.
  let cmx0_6 = load_pair_u64(block, off + 96, off + 8)
  let cmy0_6 = load_pair_u64(block, off + 40, off + 120)
  let cmx1_6 = load_pair_u64(block, off + 112, off + 32)
  let cmy1_6 = load_pair_u64(block, off + 104, off + 80)
  let c6_a1x = @simd.i64x2_add(@simd.i64x2_add(d5_a5x, q0_n_5), cmx0_6)
  let c6_b1x = @simd.i64x2_add(@simd.i64x2_add(d5_b5x, q1_n_5), cmx1_6)
  let c6_t2a = @simd.v128_xor(s0_n_5, c6_a1x)
  let c6_t2b = @simd.v128_xor(s1_n_5, c6_b1x)
  let c6_r2a = @simd.v128_or_(
    @simd.i64x2_shr_u(c6_t2a, 32),
    @simd.i64x2_shl(c6_t2a, 32),
  )
  let c6_r2b = @simd.v128_or_(
    @simd.i64x2_shr_u(c6_t2b, 32),
    @simd.i64x2_shl(c6_t2b, 32),
  )
  let c6_c3a = @simd.i64x2_add(d5_c7b, c6_r2a)
  let c6_c3b = @simd.i64x2_add(d5_c7a, c6_r2b)
  let c6_t4a = @simd.v128_xor(q0_n_5, c6_c3a)
  let c6_t4b = @simd.v128_xor(q1_n_5, c6_c3b)
  let c6_r4a = @simd.v128_or_(
    @simd.i64x2_shr_u(c6_t4a, 24),
    @simd.i64x2_shl(c6_t4a, 40),
  )
  let c6_r4b = @simd.v128_or_(
    @simd.i64x2_shr_u(c6_t4b, 24),
    @simd.i64x2_shl(c6_t4b, 40),
  )
  let c6_a5x = @simd.i64x2_add(@simd.i64x2_add(c6_a1x, c6_r4a), cmy0_6)
  let c6_b5x = @simd.i64x2_add(@simd.i64x2_add(c6_b1x, c6_r4b), cmy1_6)
  let c6_t6a = @simd.v128_xor(c6_r2a, c6_a5x)
  let c6_t6b = @simd.v128_xor(c6_r2b, c6_b5x)
  let c6_r6a = @simd.v128_or_(
    @simd.i64x2_shr_u(c6_t6a, 16),
    @simd.i64x2_shl(c6_t6a, 48),
  )
  let c6_r6b = @simd.v128_or_(
    @simd.i64x2_shr_u(c6_t6b, 16),
    @simd.i64x2_shl(c6_t6b, 48),
  )
  let c6_c7a = @simd.i64x2_add(c6_c3a, c6_r6a)
  let c6_c7b = @simd.i64x2_add(c6_c3b, c6_r6b)
  let c6_t8a = @simd.v128_xor(c6_r4a, c6_c7a)
  let c6_t8b = @simd.v128_xor(c6_r4b, c6_c7b)
  let c6_r8a = @simd.v128_or_(
    @simd.i64x2_shr_u(c6_t8a, 63),
    @simd.i64x2_shl(c6_t8a, 1),
  )
  let c6_r8b = @simd.v128_or_(
    @simd.i64x2_shr_u(c6_t8b, 63),
    @simd.i64x2_shl(c6_t8b, 1),
  )
  // Round 6 diagonal mixing.
  let dmx0_6 = load_pair_u64(block, off, off + 48)
  let dmy0_6 = load_pair_u64(block, off + 56, off + 24)
  let dmx1_6 = load_pair_u64(block, off + 72, off + 64)
  let dmy1_6 = load_pair_u64(block, off + 16, off + 88)
  let bd0_6 = align64x2(c6_r8a, c6_r8b)
  let dd0_6 = align64x2(c6_r6b, c6_r6a)
  let bd1_6 = align64x2(c6_r8b, c6_r8a)
  let dd1_6 = align64x2(c6_r6a, c6_r6b)
  let d6_a1x = @simd.i64x2_add(@simd.i64x2_add(c6_a5x, bd0_6), dmx0_6)
  let d6_b1x = @simd.i64x2_add(@simd.i64x2_add(c6_b5x, bd1_6), dmx1_6)
  let d6_t2a = @simd.v128_xor(dd0_6, d6_a1x)
  let d6_t2b = @simd.v128_xor(dd1_6, d6_b1x)
  let d6_r2a = @simd.v128_or_(
    @simd.i64x2_shr_u(d6_t2a, 32),
    @simd.i64x2_shl(d6_t2a, 32),
  )
  let d6_r2b = @simd.v128_or_(
    @simd.i64x2_shr_u(d6_t2b, 32),
    @simd.i64x2_shl(d6_t2b, 32),
  )
  let d6_c3a = @simd.i64x2_add(c6_c7b, d6_r2a)
  let d6_c3b = @simd.i64x2_add(c6_c7a, d6_r2b)
  let d6_t4a = @simd.v128_xor(bd0_6, d6_c3a)
  let d6_t4b = @simd.v128_xor(bd1_6, d6_c3b)
  let d6_r4a = @simd.v128_or_(
    @simd.i64x2_shr_u(d6_t4a, 24),
    @simd.i64x2_shl(d6_t4a, 40),
  )
  let d6_r4b = @simd.v128_or_(
    @simd.i64x2_shr_u(d6_t4b, 24),
    @simd.i64x2_shl(d6_t4b, 40),
  )
  let d6_a5x = @simd.i64x2_add(@simd.i64x2_add(d6_a1x, d6_r4a), dmy0_6)
  let d6_b5x = @simd.i64x2_add(@simd.i64x2_add(d6_b1x, d6_r4b), dmy1_6)
  let d6_t6a = @simd.v128_xor(d6_r2a, d6_a5x)
  let d6_t6b = @simd.v128_xor(d6_r2b, d6_b5x)
  let d6_r6a = @simd.v128_or_(
    @simd.i64x2_shr_u(d6_t6a, 16),
    @simd.i64x2_shl(d6_t6a, 48),
  )
  let d6_r6b = @simd.v128_or_(
    @simd.i64x2_shr_u(d6_t6b, 16),
    @simd.i64x2_shl(d6_t6b, 48),
  )
  let d6_c7a = @simd.i64x2_add(d6_c3a, d6_r6a)
  let d6_c7b = @simd.i64x2_add(d6_c3b, d6_r6b)
  let d6_t8a = @simd.v128_xor(d6_r4a, d6_c7a)
  let d6_t8b = @simd.v128_xor(d6_r4b, d6_c7b)
  let d6_r8a = @simd.v128_or_(
    @simd.i64x2_shr_u(d6_t8a, 63),
    @simd.i64x2_shl(d6_t8a, 1),
  )
  let d6_r8b = @simd.v128_or_(
    @simd.i64x2_shr_u(d6_t8b, 63),
    @simd.i64x2_shl(d6_t8b, 1),
  )
  let q0_n_6 = align64x2(d6_r8b, d6_r8a)
  let q1_n_6 = align64x2(d6_r8a, d6_r8b)
  let s0_n_6 = align64x2(d6_r6a, d6_r6b)
  let s1_n_6 = align64x2(d6_r6b, d6_r6a)
  // Round 7 column mixing.
  let cmx0_7 = load_pair_u64(block, off + 104, off + 56)
  let cmy0_7 = load_pair_u64(block, off + 88, off + 112)
  let cmx1_7 = load_pair_u64(block, off + 96, off + 24)
  let cmy1_7 = load_pair_u64(block, off + 8, off + 72)
  let c7_a1x = @simd.i64x2_add(@simd.i64x2_add(d6_a5x, q0_n_6), cmx0_7)
  let c7_b1x = @simd.i64x2_add(@simd.i64x2_add(d6_b5x, q1_n_6), cmx1_7)
  let c7_t2a = @simd.v128_xor(s0_n_6, c7_a1x)
  let c7_t2b = @simd.v128_xor(s1_n_6, c7_b1x)
  let c7_r2a = @simd.v128_or_(
    @simd.i64x2_shr_u(c7_t2a, 32),
    @simd.i64x2_shl(c7_t2a, 32),
  )
  let c7_r2b = @simd.v128_or_(
    @simd.i64x2_shr_u(c7_t2b, 32),
    @simd.i64x2_shl(c7_t2b, 32),
  )
  let c7_c3a = @simd.i64x2_add(d6_c7b, c7_r2a)
  let c7_c3b = @simd.i64x2_add(d6_c7a, c7_r2b)
  let c7_t4a = @simd.v128_xor(q0_n_6, c7_c3a)
  let c7_t4b = @simd.v128_xor(q1_n_6, c7_c3b)
  let c7_r4a = @simd.v128_or_(
    @simd.i64x2_shr_u(c7_t4a, 24),
    @simd.i64x2_shl(c7_t4a, 40),
  )
  let c7_r4b = @simd.v128_or_(
    @simd.i64x2_shr_u(c7_t4b, 24),
    @simd.i64x2_shl(c7_t4b, 40),
  )
  let c7_a5x = @simd.i64x2_add(@simd.i64x2_add(c7_a1x, c7_r4a), cmy0_7)
  let c7_b5x = @simd.i64x2_add(@simd.i64x2_add(c7_b1x, c7_r4b), cmy1_7)
  let c7_t6a = @simd.v128_xor(c7_r2a, c7_a5x)
  let c7_t6b = @simd.v128_xor(c7_r2b, c7_b5x)
  let c7_r6a = @simd.v128_or_(
    @simd.i64x2_shr_u(c7_t6a, 16),
    @simd.i64x2_shl(c7_t6a, 48),
  )
  let c7_r6b = @simd.v128_or_(
    @simd.i64x2_shr_u(c7_t6b, 16),
    @simd.i64x2_shl(c7_t6b, 48),
  )
  let c7_c7a = @simd.i64x2_add(c7_c3a, c7_r6a)
  let c7_c7b = @simd.i64x2_add(c7_c3b, c7_r6b)
  let c7_t8a = @simd.v128_xor(c7_r4a, c7_c7a)
  let c7_t8b = @simd.v128_xor(c7_r4b, c7_c7b)
  let c7_r8a = @simd.v128_or_(
    @simd.i64x2_shr_u(c7_t8a, 63),
    @simd.i64x2_shl(c7_t8a, 1),
  )
  let c7_r8b = @simd.v128_or_(
    @simd.i64x2_shr_u(c7_t8b, 63),
    @simd.i64x2_shl(c7_t8b, 1),
  )
  // Round 7 diagonal mixing.
  let dmx0_7 = load_pair_u64(block, off + 40, off + 120)
  let dmy0_7 = load_pair_u64(block, off, off + 32)
  let dmx1_7 = load_pair_u64(block, off + 64, off + 16)
  let dmy1_7 = load_pair_u64(block, off + 48, off + 80)
  let bd0_7 = align64x2(c7_r8a, c7_r8b)
  let dd0_7 = align64x2(c7_r6b, c7_r6a)
  let bd1_7 = align64x2(c7_r8b, c7_r8a)
  let dd1_7 = align64x2(c7_r6a, c7_r6b)
  let d7_a1x = @simd.i64x2_add(@simd.i64x2_add(c7_a5x, bd0_7), dmx0_7)
  let d7_b1x = @simd.i64x2_add(@simd.i64x2_add(c7_b5x, bd1_7), dmx1_7)
  let d7_t2a = @simd.v128_xor(dd0_7, d7_a1x)
  let d7_t2b = @simd.v128_xor(dd1_7, d7_b1x)
  let d7_r2a = @simd.v128_or_(
    @simd.i64x2_shr_u(d7_t2a, 32),
    @simd.i64x2_shl(d7_t2a, 32),
  )
  let d7_r2b = @simd.v128_or_(
    @simd.i64x2_shr_u(d7_t2b, 32),
    @simd.i64x2_shl(d7_t2b, 32),
  )
  let d7_c3a = @simd.i64x2_add(c7_c7b, d7_r2a)
  let d7_c3b = @simd.i64x2_add(c7_c7a, d7_r2b)
  let d7_t4a = @simd.v128_xor(bd0_7, d7_c3a)
  let d7_t4b = @simd.v128_xor(bd1_7, d7_c3b)
  let d7_r4a = @simd.v128_or_(
    @simd.i64x2_shr_u(d7_t4a, 24),
    @simd.i64x2_shl(d7_t4a, 40),
  )
  let d7_r4b = @simd.v128_or_(
    @simd.i64x2_shr_u(d7_t4b, 24),
    @simd.i64x2_shl(d7_t4b, 40),
  )
  let d7_a5x = @simd.i64x2_add(@simd.i64x2_add(d7_a1x, d7_r4a), dmy0_7)
  let d7_b5x = @simd.i64x2_add(@simd.i64x2_add(d7_b1x, d7_r4b), dmy1_7)
  let d7_t6a = @simd.v128_xor(d7_r2a, d7_a5x)
  let d7_t6b = @simd.v128_xor(d7_r2b, d7_b5x)
  let d7_r6a = @simd.v128_or_(
    @simd.i64x2_shr_u(d7_t6a, 16),
    @simd.i64x2_shl(d7_t6a, 48),
  )
  let d7_r6b = @simd.v128_or_(
    @simd.i64x2_shr_u(d7_t6b, 16),
    @simd.i64x2_shl(d7_t6b, 48),
  )
  let d7_c7a = @simd.i64x2_add(d7_c3a, d7_r6a)
  let d7_c7b = @simd.i64x2_add(d7_c3b, d7_r6b)
  let d7_t8a = @simd.v128_xor(d7_r4a, d7_c7a)
  let d7_t8b = @simd.v128_xor(d7_r4b, d7_c7b)
  let d7_r8a = @simd.v128_or_(
    @simd.i64x2_shr_u(d7_t8a, 63),
    @simd.i64x2_shl(d7_t8a, 1),
  )
  let d7_r8b = @simd.v128_or_(
    @simd.i64x2_shr_u(d7_t8b, 63),
    @simd.i64x2_shl(d7_t8b, 1),
  )
  let q0_n_7 = align64x2(d7_r8b, d7_r8a)
  let q1_n_7 = align64x2(d7_r8a, d7_r8b)
  let s0_n_7 = align64x2(d7_r6a, d7_r6b)
  let s1_n_7 = align64x2(d7_r6b, d7_r6a)
  // Round 8 column mixing.
  let cmx0_8 = load_pair_u64(block, off + 48, off + 112)
  let cmy0_8 = load_pair_u64(block, off + 120, off + 72)
  let cmx1_8 = load_pair_u64(block, off + 88, off)
  let cmy1_8 = load_pair_u64(block, off + 24, off + 64)
  let c8_a1x = @simd.i64x2_add(@simd.i64x2_add(d7_a5x, q0_n_7), cmx0_8)
  let c8_b1x = @simd.i64x2_add(@simd.i64x2_add(d7_b5x, q1_n_7), cmx1_8)
  let c8_t2a = @simd.v128_xor(s0_n_7, c8_a1x)
  let c8_t2b = @simd.v128_xor(s1_n_7, c8_b1x)
  let c8_r2a = @simd.v128_or_(
    @simd.i64x2_shr_u(c8_t2a, 32),
    @simd.i64x2_shl(c8_t2a, 32),
  )
  let c8_r2b = @simd.v128_or_(
    @simd.i64x2_shr_u(c8_t2b, 32),
    @simd.i64x2_shl(c8_t2b, 32),
  )
  let c8_c3a = @simd.i64x2_add(d7_c7b, c8_r2a)
  let c8_c3b = @simd.i64x2_add(d7_c7a, c8_r2b)
  let c8_t4a = @simd.v128_xor(q0_n_7, c8_c3a)
  let c8_t4b = @simd.v128_xor(q1_n_7, c8_c3b)
  let c8_r4a = @simd.v128_or_(
    @simd.i64x2_shr_u(c8_t4a, 24),
    @simd.i64x2_shl(c8_t4a, 40),
  )
  let c8_r4b = @simd.v128_or_(
    @simd.i64x2_shr_u(c8_t4b, 24),
    @simd.i64x2_shl(c8_t4b, 40),
  )
  let c8_a5x = @simd.i64x2_add(@simd.i64x2_add(c8_a1x, c8_r4a), cmy0_8)
  let c8_b5x = @simd.i64x2_add(@simd.i64x2_add(c8_b1x, c8_r4b), cmy1_8)
  let c8_t6a = @simd.v128_xor(c8_r2a, c8_a5x)
  let c8_t6b = @simd.v128_xor(c8_r2b, c8_b5x)
  let c8_r6a = @simd.v128_or_(
    @simd.i64x2_shr_u(c8_t6a, 16),
    @simd.i64x2_shl(c8_t6a, 48),
  )
  let c8_r6b = @simd.v128_or_(
    @simd.i64x2_shr_u(c8_t6b, 16),
    @simd.i64x2_shl(c8_t6b, 48),
  )
  let c8_c7a = @simd.i64x2_add(c8_c3a, c8_r6a)
  let c8_c7b = @simd.i64x2_add(c8_c3b, c8_r6b)
  let c8_t8a = @simd.v128_xor(c8_r4a, c8_c7a)
  let c8_t8b = @simd.v128_xor(c8_r4b, c8_c7b)
  let c8_r8a = @simd.v128_or_(
    @simd.i64x2_shr_u(c8_t8a, 63),
    @simd.i64x2_shl(c8_t8a, 1),
  )
  let c8_r8b = @simd.v128_or_(
    @simd.i64x2_shr_u(c8_t8b, 63),
    @simd.i64x2_shl(c8_t8b, 1),
  )
  // Round 8 diagonal mixing.
  let dmx0_8 = load_pair_u64(block, off + 96, off + 104)
  let dmy0_8 = load_pair_u64(block, off + 16, off + 56)
  let dmx1_8 = load_pair_u64(block, off + 8, off + 80)
  let dmy1_8 = load_pair_u64(block, off + 32, off + 40)
  let bd0_8 = align64x2(c8_r8a, c8_r8b)
  let dd0_8 = align64x2(c8_r6b, c8_r6a)
  let bd1_8 = align64x2(c8_r8b, c8_r8a)
  let dd1_8 = align64x2(c8_r6a, c8_r6b)
  let d8_a1x = @simd.i64x2_add(@simd.i64x2_add(c8_a5x, bd0_8), dmx0_8)
  let d8_b1x = @simd.i64x2_add(@simd.i64x2_add(c8_b5x, bd1_8), dmx1_8)
  let d8_t2a = @simd.v128_xor(dd0_8, d8_a1x)
  let d8_t2b = @simd.v128_xor(dd1_8, d8_b1x)
  let d8_r2a = @simd.v128_or_(
    @simd.i64x2_shr_u(d8_t2a, 32),
    @simd.i64x2_shl(d8_t2a, 32),
  )
  let d8_r2b = @simd.v128_or_(
    @simd.i64x2_shr_u(d8_t2b, 32),
    @simd.i64x2_shl(d8_t2b, 32),
  )
  let d8_c3a = @simd.i64x2_add(c8_c7b, d8_r2a)
  let d8_c3b = @simd.i64x2_add(c8_c7a, d8_r2b)
  let d8_t4a = @simd.v128_xor(bd0_8, d8_c3a)
  let d8_t4b = @simd.v128_xor(bd1_8, d8_c3b)
  let d8_r4a = @simd.v128_or_(
    @simd.i64x2_shr_u(d8_t4a, 24),
    @simd.i64x2_shl(d8_t4a, 40),
  )
  let d8_r4b = @simd.v128_or_(
    @simd.i64x2_shr_u(d8_t4b, 24),
    @simd.i64x2_shl(d8_t4b, 40),
  )
  let d8_a5x = @simd.i64x2_add(@simd.i64x2_add(d8_a1x, d8_r4a), dmy0_8)
  let d8_b5x = @simd.i64x2_add(@simd.i64x2_add(d8_b1x, d8_r4b), dmy1_8)
  let d8_t6a = @simd.v128_xor(d8_r2a, d8_a5x)
  let d8_t6b = @simd.v128_xor(d8_r2b, d8_b5x)
  let d8_r6a = @simd.v128_or_(
    @simd.i64x2_shr_u(d8_t6a, 16),
    @simd.i64x2_shl(d8_t6a, 48),
  )
  let d8_r6b = @simd.v128_or_(
    @simd.i64x2_shr_u(d8_t6b, 16),
    @simd.i64x2_shl(d8_t6b, 48),
  )
  let d8_c7a = @simd.i64x2_add(d8_c3a, d8_r6a)
  let d8_c7b = @simd.i64x2_add(d8_c3b, d8_r6b)
  let d8_t8a = @simd.v128_xor(d8_r4a, d8_c7a)
  let d8_t8b = @simd.v128_xor(d8_r4b, d8_c7b)
  let d8_r8a = @simd.v128_or_(
    @simd.i64x2_shr_u(d8_t8a, 63),
    @simd.i64x2_shl(d8_t8a, 1),
  )
  let d8_r8b = @simd.v128_or_(
    @simd.i64x2_shr_u(d8_t8b, 63),
    @simd.i64x2_shl(d8_t8b, 1),
  )
  let q0_n_8 = align64x2(d8_r8b, d8_r8a)
  let q1_n_8 = align64x2(d8_r8a, d8_r8b)
  let s0_n_8 = align64x2(d8_r6a, d8_r6b)
  let s1_n_8 = align64x2(d8_r6b, d8_r6a)
  // Round 9 column mixing.
  let cmx0_9 = load_pair_u64(block, off + 80, off + 64)
  let cmy0_9 = load_pair_u64(block, off + 16, off + 32)
  let cmx1_9 = load_pair_u64(block, off + 56, off + 8)
  let cmy1_9 = load_pair_u64(block, off + 48, off + 40)
  let c9_a1x = @simd.i64x2_add(@simd.i64x2_add(d8_a5x, q0_n_8), cmx0_9)
  let c9_b1x = @simd.i64x2_add(@simd.i64x2_add(d8_b5x, q1_n_8), cmx1_9)
  let c9_t2a = @simd.v128_xor(s0_n_8, c9_a1x)
  let c9_t2b = @simd.v128_xor(s1_n_8, c9_b1x)
  let c9_r2a = @simd.v128_or_(
    @simd.i64x2_shr_u(c9_t2a, 32),
    @simd.i64x2_shl(c9_t2a, 32),
  )
  let c9_r2b = @simd.v128_or_(
    @simd.i64x2_shr_u(c9_t2b, 32),
    @simd.i64x2_shl(c9_t2b, 32),
  )
  let c9_c3a = @simd.i64x2_add(d8_c7b, c9_r2a)
  let c9_c3b = @simd.i64x2_add(d8_c7a, c9_r2b)
  let c9_t4a = @simd.v128_xor(q0_n_8, c9_c3a)
  let c9_t4b = @simd.v128_xor(q1_n_8, c9_c3b)
  let c9_r4a = @simd.v128_or_(
    @simd.i64x2_shr_u(c9_t4a, 24),
    @simd.i64x2_shl(c9_t4a, 40),
  )
  let c9_r4b = @simd.v128_or_(
    @simd.i64x2_shr_u(c9_t4b, 24),
    @simd.i64x2_shl(c9_t4b, 40),
  )
  let c9_a5x = @simd.i64x2_add(@simd.i64x2_add(c9_a1x, c9_r4a), cmy0_9)
  let c9_b5x = @simd.i64x2_add(@simd.i64x2_add(c9_b1x, c9_r4b), cmy1_9)
  let c9_t6a = @simd.v128_xor(c9_r2a, c9_a5x)
  let c9_t6b = @simd.v128_xor(c9_r2b, c9_b5x)
  let c9_r6a = @simd.v128_or_(
    @simd.i64x2_shr_u(c9_t6a, 16),
    @simd.i64x2_shl(c9_t6a, 48),
  )
  let c9_r6b = @simd.v128_or_(
    @simd.i64x2_shr_u(c9_t6b, 16),
    @simd.i64x2_shl(c9_t6b, 48),
  )
  let c9_c7a = @simd.i64x2_add(c9_c3a, c9_r6a)
  let c9_c7b = @simd.i64x2_add(c9_c3b, c9_r6b)
  let c9_t8a = @simd.v128_xor(c9_r4a, c9_c7a)
  let c9_t8b = @simd.v128_xor(c9_r4b, c9_c7b)
  let c9_r8a = @simd.v128_or_(
    @simd.i64x2_shr_u(c9_t8a, 63),
    @simd.i64x2_shl(c9_t8a, 1),
  )
  let c9_r8b = @simd.v128_or_(
    @simd.i64x2_shr_u(c9_t8b, 63),
    @simd.i64x2_shl(c9_t8b, 1),
  )
  // Round 9 diagonal mixing.
  let dmx0_9 = load_pair_u64(block, off + 120, off + 72)
  let dmy0_9 = load_pair_u64(block, off + 88, off + 112)
  let dmx1_9 = load_pair_u64(block, off + 24, off + 104)
  let dmy1_9 = load_pair_u64(block, off + 96, off)
  let bd0_9 = align64x2(c9_r8a, c9_r8b)
  let dd0_9 = align64x2(c9_r6b, c9_r6a)
  let bd1_9 = align64x2(c9_r8b, c9_r8a)
  let dd1_9 = align64x2(c9_r6a, c9_r6b)
  let d9_a1x = @simd.i64x2_add(@simd.i64x2_add(c9_a5x, bd0_9), dmx0_9)
  let d9_b1x = @simd.i64x2_add(@simd.i64x2_add(c9_b5x, bd1_9), dmx1_9)
  let d9_t2a = @simd.v128_xor(dd0_9, d9_a1x)
  let d9_t2b = @simd.v128_xor(dd1_9, d9_b1x)
  let d9_r2a = @simd.v128_or_(
    @simd.i64x2_shr_u(d9_t2a, 32),
    @simd.i64x2_shl(d9_t2a, 32),
  )
  let d9_r2b = @simd.v128_or_(
    @simd.i64x2_shr_u(d9_t2b, 32),
    @simd.i64x2_shl(d9_t2b, 32),
  )
  let d9_c3a = @simd.i64x2_add(c9_c7b, d9_r2a)
  let d9_c3b = @simd.i64x2_add(c9_c7a, d9_r2b)
  let d9_t4a = @simd.v128_xor(bd0_9, d9_c3a)
  let d9_t4b = @simd.v128_xor(bd1_9, d9_c3b)
  let d9_r4a = @simd.v128_or_(
    @simd.i64x2_shr_u(d9_t4a, 24),
    @simd.i64x2_shl(d9_t4a, 40),
  )
  let d9_r4b = @simd.v128_or_(
    @simd.i64x2_shr_u(d9_t4b, 24),
    @simd.i64x2_shl(d9_t4b, 40),
  )
  let d9_a5x = @simd.i64x2_add(@simd.i64x2_add(d9_a1x, d9_r4a), dmy0_9)
  let d9_b5x = @simd.i64x2_add(@simd.i64x2_add(d9_b1x, d9_r4b), dmy1_9)
  let d9_t6a = @simd.v128_xor(d9_r2a, d9_a5x)
  let d9_t6b = @simd.v128_xor(d9_r2b, d9_b5x)
  let d9_r6a = @simd.v128_or_(
    @simd.i64x2_shr_u(d9_t6a, 16),
    @simd.i64x2_shl(d9_t6a, 48),
  )
  let d9_r6b = @simd.v128_or_(
    @simd.i64x2_shr_u(d9_t6b, 16),
    @simd.i64x2_shl(d9_t6b, 48),
  )
  let d9_c7a = @simd.i64x2_add(d9_c3a, d9_r6a)
  let d9_c7b = @simd.i64x2_add(d9_c3b, d9_r6b)
  let d9_t8a = @simd.v128_xor(d9_r4a, d9_c7a)
  let d9_t8b = @simd.v128_xor(d9_r4b, d9_c7b)
  let d9_r8a = @simd.v128_or_(
    @simd.i64x2_shr_u(d9_t8a, 63),
    @simd.i64x2_shl(d9_t8a, 1),
  )
  let d9_r8b = @simd.v128_or_(
    @simd.i64x2_shr_u(d9_t8b, 63),
    @simd.i64x2_shl(d9_t8b, 1),
  )
  let q0_n_9 = align64x2(d9_r8b, d9_r8a)
  let q1_n_9 = align64x2(d9_r8a, d9_r8b)
  let s0_n_9 = align64x2(d9_r6a, d9_r6b)
  let s1_n_9 = align64x2(d9_r6b, d9_r6a)
  // Round 10 column mixing.
  let cmx0_10 = load_pair_u64(block, off, off + 16)
  let cmy0_10 = load_pair_u64(block, off + 8, off + 24)
  let cmx1_10 = load_pair_u64(block, off + 32, off + 48)
  let cmy1_10 = load_pair_u64(block, off + 40, off + 56)
  let c10_a1x = @simd.i64x2_add(@simd.i64x2_add(d9_a5x, q0_n_9), cmx0_10)
  let c10_b1x = @simd.i64x2_add(@simd.i64x2_add(d9_b5x, q1_n_9), cmx1_10)
  let c10_t2a = @simd.v128_xor(s0_n_9, c10_a1x)
  let c10_t2b = @simd.v128_xor(s1_n_9, c10_b1x)
  let c10_r2a = @simd.v128_or_(
    @simd.i64x2_shr_u(c10_t2a, 32),
    @simd.i64x2_shl(c10_t2a, 32),
  )
  let c10_r2b = @simd.v128_or_(
    @simd.i64x2_shr_u(c10_t2b, 32),
    @simd.i64x2_shl(c10_t2b, 32),
  )
  let c10_c3a = @simd.i64x2_add(d9_c7b, c10_r2a)
  let c10_c3b = @simd.i64x2_add(d9_c7a, c10_r2b)
  let c10_t4a = @simd.v128_xor(q0_n_9, c10_c3a)
  let c10_t4b = @simd.v128_xor(q1_n_9, c10_c3b)
  let c10_r4a = @simd.v128_or_(
    @simd.i64x2_shr_u(c10_t4a, 24),
    @simd.i64x2_shl(c10_t4a, 40),
  )
  let c10_r4b = @simd.v128_or_(
    @simd.i64x2_shr_u(c10_t4b, 24),
    @simd.i64x2_shl(c10_t4b, 40),
  )
  let c10_a5x = @simd.i64x2_add(@simd.i64x2_add(c10_a1x, c10_r4a), cmy0_10)
  let c10_b5x = @simd.i64x2_add(@simd.i64x2_add(c10_b1x, c10_r4b), cmy1_10)
  let c10_t6a = @simd.v128_xor(c10_r2a, c10_a5x)
  let c10_t6b = @simd.v128_xor(c10_r2b, c10_b5x)
  let c10_r6a = @simd.v128_or_(
    @simd.i64x2_shr_u(c10_t6a, 16),
    @simd.i64x2_shl(c10_t6a, 48),
  )
  let c10_r6b = @simd.v128_or_(
    @simd.i64x2_shr_u(c10_t6b, 16),
    @simd.i64x2_shl(c10_t6b, 48),
  )
  let c10_c7a = @simd.i64x2_add(c10_c3a, c10_r6a)
  let c10_c7b = @simd.i64x2_add(c10_c3b, c10_r6b)
  let c10_t8a = @simd.v128_xor(c10_r4a, c10_c7a)
  let c10_t8b = @simd.v128_xor(c10_r4b, c10_c7b)
  let c10_r8a = @simd.v128_or_(
    @simd.i64x2_shr_u(c10_t8a, 63),
    @simd.i64x2_shl(c10_t8a, 1),
  )
  let c10_r8b = @simd.v128_or_(
    @simd.i64x2_shr_u(c10_t8b, 63),
    @simd.i64x2_shl(c10_t8b, 1),
  )
  // Round 10 diagonal mixing.
  let dmx0_10 = load_pair_u64(block, off + 64, off + 80)
  let dmy0_10 = load_pair_u64(block, off + 72, off + 88)
  let dmx1_10 = load_pair_u64(block, off + 96, off + 112)
  let dmy1_10 = load_pair_u64(block, off + 104, off + 120)
  let bd0_10 = align64x2(c10_r8a, c10_r8b)
  let dd0_10 = align64x2(c10_r6b, c10_r6a)
  let bd1_10 = align64x2(c10_r8b, c10_r8a)
  let dd1_10 = align64x2(c10_r6a, c10_r6b)
  let d10_a1x = @simd.i64x2_add(@simd.i64x2_add(c10_a5x, bd0_10), dmx0_10)
  let d10_b1x = @simd.i64x2_add(@simd.i64x2_add(c10_b5x, bd1_10), dmx1_10)
  let d10_t2a = @simd.v128_xor(dd0_10, d10_a1x)
  let d10_t2b = @simd.v128_xor(dd1_10, d10_b1x)
  let d10_r2a = @simd.v128_or_(
    @simd.i64x2_shr_u(d10_t2a, 32),
    @simd.i64x2_shl(d10_t2a, 32),
  )
  let d10_r2b = @simd.v128_or_(
    @simd.i64x2_shr_u(d10_t2b, 32),
    @simd.i64x2_shl(d10_t2b, 32),
  )
  let d10_c3a = @simd.i64x2_add(c10_c7b, d10_r2a)
  let d10_c3b = @simd.i64x2_add(c10_c7a, d10_r2b)
  let d10_t4a = @simd.v128_xor(bd0_10, d10_c3a)
  let d10_t4b = @simd.v128_xor(bd1_10, d10_c3b)
  let d10_r4a = @simd.v128_or_(
    @simd.i64x2_shr_u(d10_t4a, 24),
    @simd.i64x2_shl(d10_t4a, 40),
  )
  let d10_r4b = @simd.v128_or_(
    @simd.i64x2_shr_u(d10_t4b, 24),
    @simd.i64x2_shl(d10_t4b, 40),
  )
  let d10_a5x = @simd.i64x2_add(@simd.i64x2_add(d10_a1x, d10_r4a), dmy0_10)
  let d10_b5x = @simd.i64x2_add(@simd.i64x2_add(d10_b1x, d10_r4b), dmy1_10)
  let d10_t6a = @simd.v128_xor(d10_r2a, d10_a5x)
  let d10_t6b = @simd.v128_xor(d10_r2b, d10_b5x)
  let d10_r6a = @simd.v128_or_(
    @simd.i64x2_shr_u(d10_t6a, 16),
    @simd.i64x2_shl(d10_t6a, 48),
  )
  let d10_r6b = @simd.v128_or_(
    @simd.i64x2_shr_u(d10_t6b, 16),
    @simd.i64x2_shl(d10_t6b, 48),
  )
  let d10_c7a = @simd.i64x2_add(d10_c3a, d10_r6a)
  let d10_c7b = @simd.i64x2_add(d10_c3b, d10_r6b)
  let d10_t8a = @simd.v128_xor(d10_r4a, d10_c7a)
  let d10_t8b = @simd.v128_xor(d10_r4b, d10_c7b)
  let d10_r8a = @simd.v128_or_(
    @simd.i64x2_shr_u(d10_t8a, 63),
    @simd.i64x2_shl(d10_t8a, 1),
  )
  let d10_r8b = @simd.v128_or_(
    @simd.i64x2_shr_u(d10_t8b, 63),
    @simd.i64x2_shl(d10_t8b, 1),
  )
  let q0_n_10 = align64x2(d10_r8b, d10_r8a)
  let q1_n_10 = align64x2(d10_r8a, d10_r8b)
  let s0_n_10 = align64x2(d10_r6a, d10_r6b)
  let s1_n_10 = align64x2(d10_r6b, d10_r6a)
  // Round 11 column mixing.
  let cmx0_11 = load_pair_u64(block, off + 112, off + 32)
  let cmy0_11 = load_pair_u64(block, off + 80, off + 64)
  let cmx1_11 = load_pair_u64(block, off + 72, off + 104)
  let cmy1_11 = load_pair_u64(block, off + 120, off + 48)
  let c11_a1x = @simd.i64x2_add(@simd.i64x2_add(d10_a5x, q0_n_10), cmx0_11)
  let c11_b1x = @simd.i64x2_add(@simd.i64x2_add(d10_b5x, q1_n_10), cmx1_11)
  let c11_t2a = @simd.v128_xor(s0_n_10, c11_a1x)
  let c11_t2b = @simd.v128_xor(s1_n_10, c11_b1x)
  let c11_r2a = @simd.v128_or_(
    @simd.i64x2_shr_u(c11_t2a, 32),
    @simd.i64x2_shl(c11_t2a, 32),
  )
  let c11_r2b = @simd.v128_or_(
    @simd.i64x2_shr_u(c11_t2b, 32),
    @simd.i64x2_shl(c11_t2b, 32),
  )
  let c11_c3a = @simd.i64x2_add(d10_c7b, c11_r2a)
  let c11_c3b = @simd.i64x2_add(d10_c7a, c11_r2b)
  let c11_t4a = @simd.v128_xor(q0_n_10, c11_c3a)
  let c11_t4b = @simd.v128_xor(q1_n_10, c11_c3b)
  let c11_r4a = @simd.v128_or_(
    @simd.i64x2_shr_u(c11_t4a, 24),
    @simd.i64x2_shl(c11_t4a, 40),
  )
  let c11_r4b = @simd.v128_or_(
    @simd.i64x2_shr_u(c11_t4b, 24),
    @simd.i64x2_shl(c11_t4b, 40),
  )
  let c11_a5x = @simd.i64x2_add(@simd.i64x2_add(c11_a1x, c11_r4a), cmy0_11)
  let c11_b5x = @simd.i64x2_add(@simd.i64x2_add(c11_b1x, c11_r4b), cmy1_11)
  let c11_t6a = @simd.v128_xor(c11_r2a, c11_a5x)
  let c11_t6b = @simd.v128_xor(c11_r2b, c11_b5x)
  let c11_r6a = @simd.v128_or_(
    @simd.i64x2_shr_u(c11_t6a, 16),
    @simd.i64x2_shl(c11_t6a, 48),
  )
  let c11_r6b = @simd.v128_or_(
    @simd.i64x2_shr_u(c11_t6b, 16),
    @simd.i64x2_shl(c11_t6b, 48),
  )
  let c11_c7a = @simd.i64x2_add(c11_c3a, c11_r6a)
  let c11_c7b = @simd.i64x2_add(c11_c3b, c11_r6b)
  let c11_t8a = @simd.v128_xor(c11_r4a, c11_c7a)
  let c11_t8b = @simd.v128_xor(c11_r4b, c11_c7b)
  let c11_r8a = @simd.v128_or_(
    @simd.i64x2_shr_u(c11_t8a, 63),
    @simd.i64x2_shl(c11_t8a, 1),
  )
  let c11_r8b = @simd.v128_or_(
    @simd.i64x2_shr_u(c11_t8b, 63),
    @simd.i64x2_shl(c11_t8b, 1),
  )
  // Round 11 diagonal mixing.
  let dmx0_11 = load_pair_u64(block, off + 8, off)
  let dmy0_11 = load_pair_u64(block, off + 96, off + 16)
  let dmx1_11 = load_pair_u64(block, off + 88, off + 40)
  let dmy1_11 = load_pair_u64(block, off + 56, off + 24)
  let bd0_11 = align64x2(c11_r8a, c11_r8b)
  let dd0_11 = align64x2(c11_r6b, c11_r6a)
  let bd1_11 = align64x2(c11_r8b, c11_r8a)
  let dd1_11 = align64x2(c11_r6a, c11_r6b)
  let d11_a1x = @simd.i64x2_add(@simd.i64x2_add(c11_a5x, bd0_11), dmx0_11)
  let d11_b1x = @simd.i64x2_add(@simd.i64x2_add(c11_b5x, bd1_11), dmx1_11)
  let d11_t2a = @simd.v128_xor(dd0_11, d11_a1x)
  let d11_t2b = @simd.v128_xor(dd1_11, d11_b1x)
  let d11_r2a = @simd.v128_or_(
    @simd.i64x2_shr_u(d11_t2a, 32),
    @simd.i64x2_shl(d11_t2a, 32),
  )
  let d11_r2b = @simd.v128_or_(
    @simd.i64x2_shr_u(d11_t2b, 32),
    @simd.i64x2_shl(d11_t2b, 32),
  )
  let d11_c3a = @simd.i64x2_add(c11_c7b, d11_r2a)
  let d11_c3b = @simd.i64x2_add(c11_c7a, d11_r2b)
  let d11_t4a = @simd.v128_xor(bd0_11, d11_c3a)
  let d11_t4b = @simd.v128_xor(bd1_11, d11_c3b)
  let d11_r4a = @simd.v128_or_(
    @simd.i64x2_shr_u(d11_t4a, 24),
    @simd.i64x2_shl(d11_t4a, 40),
  )
  let d11_r4b = @simd.v128_or_(
    @simd.i64x2_shr_u(d11_t4b, 24),
    @simd.i64x2_shl(d11_t4b, 40),
  )
  let d11_a5x = @simd.i64x2_add(@simd.i64x2_add(d11_a1x, d11_r4a), dmy0_11)
  let d11_b5x = @simd.i64x2_add(@simd.i64x2_add(d11_b1x, d11_r4b), dmy1_11)
  let d11_t6a = @simd.v128_xor(d11_r2a, d11_a5x)
  let d11_t6b = @simd.v128_xor(d11_r2b, d11_b5x)
  let d11_r6a = @simd.v128_or_(
    @simd.i64x2_shr_u(d11_t6a, 16),
    @simd.i64x2_shl(d11_t6a, 48),
  )
  let d11_r6b = @simd.v128_or_(
    @simd.i64x2_shr_u(d11_t6b, 16),
    @simd.i64x2_shl(d11_t6b, 48),
  )
  let d11_c7a = @simd.i64x2_add(d11_c3a, d11_r6a)
  let d11_c7b = @simd.i64x2_add(d11_c3b, d11_r6b)
  let d11_t8a = @simd.v128_xor(d11_r4a, d11_c7a)
  let d11_t8b = @simd.v128_xor(d11_r4b, d11_c7b)
  let d11_r8a = @simd.v128_or_(
    @simd.i64x2_shr_u(d11_t8a, 63),
    @simd.i64x2_shl(d11_t8a, 1),
  )
  let d11_r8b = @simd.v128_or_(
    @simd.i64x2_shr_u(d11_t8b, 63),
    @simd.i64x2_shl(d11_t8b, 1),
  )
  let q0_n_11 = align64x2(d11_r8b, d11_r8a)
  let q1_n_11 = align64x2(d11_r8a, d11_r8b)
  let s0_n_11 = align64x2(d11_r6a, d11_r6b)
  let s1_n_11 = align64x2(d11_r6b, d11_r6a)
  let ff_0 = @simd.v128_xor(d11_a5x, d11_c7b)
  h.unsafe_set(0, h.unsafe_get(0) ^ @simd.i64x2_extract_lane(ff_0, 0))
  h.unsafe_set(1, h.unsafe_get(1) ^ @simd.i64x2_extract_lane(ff_0, 1))
  let ff_2 = @simd.v128_xor(d11_b5x, d11_c7a)
  h.unsafe_set(2, h.unsafe_get(2) ^ @simd.i64x2_extract_lane(ff_2, 0))
  h.unsafe_set(3, h.unsafe_get(3) ^ @simd.i64x2_extract_lane(ff_2, 1))
  let ff_4 = @simd.v128_xor(q0_n_11, s0_n_11)
  h.unsafe_set(4, h.unsafe_get(4) ^ @simd.i64x2_extract_lane(ff_4, 0))
  h.unsafe_set(5, h.unsafe_get(5) ^ @simd.i64x2_extract_lane(ff_4, 1))
  let ff_6 = @simd.v128_xor(q1_n_11, s1_n_11)
  h.unsafe_set(6, h.unsafe_get(6) ^ @simd.i64x2_extract_lane(ff_6, 0))
  h.unsafe_set(7, h.unsafe_get(7) ^ @simd.i64x2_extract_lane(ff_6, 1))
}
