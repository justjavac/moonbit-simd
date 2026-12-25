// Four-vector Salsa20/8 BlockMix kernel for `native` and linear-memory `wasm`.
// Ported from RustCrypto `scrypt` 0.12.0 `src/block_mix/sse2.rs` and
// `src/block_mix/simd128.rs` (MIT). Compiled only on `native` and `wasm` via
// `moon.pkg` `options.targets`.

///|
/// Lane-local 32-bit rotate-left of all four `i32x4` lanes using only SSE2/Wasm
/// integer shifts and bitwise OR (no byte shuffle, no SSSE3).
#inline
fn rol_v(x : V128, n : Int32) -> V128 {
  @simd.v128_or_(@simd.i32x4_shl(x, n), @simd.i32x4_shr_u(x, 32 - n))
}

///|
/// Lane permutation `(v1, v2, v3, v0)` (`_mm_shuffle_epi32(v, 0x39)`).
///
/// Uses two overlapping 16-byte stores at offsets 0 and 16 and one 16-byte load
/// at offset 4 in a caller-owned scratch buffer (`buf.length() >= 32`). This maps
/// to SSE2 `movdqu` stores/loads (or compiler-folded `pshufd`) and never uses
/// `@simd.i8x16_shuffle`/`swizzle` (which lack SSSE3 `pshufb` on baseline native).
#inline
fn perm_rotl1(v : V128, buf : FixedArray[Byte]) -> V128 {
  @simd.v128_store(buf, 0, v)
  @simd.v128_store(buf, 16, v)
  @simd.v128_load(buf, 4)
}

///|
/// Lane permutation `(v2, v3, v0, v1)` (`_mm_shuffle_epi32(v, 0x4E)`).
/// Same overlapping-store/load construction as `perm_rotl1` (`buf.length() >= 32`).
#inline
fn perm_rotl2(v : V128, buf : FixedArray[Byte]) -> V128 {
  @simd.v128_store(buf, 0, v)
  @simd.v128_store(buf, 16, v)
  @simd.v128_load(buf, 8)
}

///|
/// Lane permutation `(v3, v0, v1, v2)` (`_mm_shuffle_epi32(v, 0x93)`).
/// Same overlapping-store/load construction as `perm_rotl1` (`buf.length() >= 32`).
#inline
fn perm_rotr1(v : V128, buf : FixedArray[Byte]) -> V128 {
  @simd.v128_store(buf, 0, v)
  @simd.v128_store(buf, 16, v)
  @simd.v128_load(buf, 12)
}

///|
/// Packs the 16 little-endian words of a canonical 64-byte sub-block at
/// `src[src_off..src_off+64]` into `pack` in upstream `PIVOT_ABCD` order:
/// `pack_word[k] = canonical_word[PIVOT_ABCD[k]]`.
///
/// Preconditions: `src_off >= 0`, `src_off + 64 <= src.length()`, and
/// `pack.length() >= 64`. Every store writes 4 bytes at `k * 4` with `0 <= k < 16`,
/// and every load reads 4 bytes at `src_off + 4 * PIVOT_ABCD[k]` inside the
/// 64-byte chunk (`PIVOT_ABCD[k]` is in `0..16`). Zero allocations.
fn fill_pivoted_scratch(
  src : Bytes,
  src_off : Int32,
  pack : FixedArray[Byte],
) -> Unit {
  for k in 0..<16 {
    let canon_byte = pivot_abcd.unsafe_get(k) * 4
    pack.unsafe_write_uint32_le(
      k * 4,
      src.unsafe_read_uint32_le(src_off + canon_byte),
    )
  }
}

///|
/// Vectorized `BlockMix` on canonical RFC 7914 input/output bytes using four
/// `V128` (`i32x4`) vectors for the Salsa20/8 state.
///
/// Layout correspondence with RustCrypto `sse2.rs`/`simd128.rs`:
/// - In upstream SIMD `ROMix`, `shuffle_in` permutes each 64-byte sub-block into
///   `PIVOT_ABCD` diagonal order, then `a = [x0,x5,x10,x15]`, `b = [x4,x9,x14,x3]`,
///   `c = [x8,x13,x2,x7]`, `d = [x12,x1,x6,x11]` hold the four Salsa20 columns in
///   lanes `0..3`. Each of 8 iterations runs the 4 quarter-round steps
///   `b ^= rol(a+d,7); c ^= rol(b+a,9); d ^= rol(c+b,13); a ^= rol(d+c,18)`
///   followed by `d = shuf(d,0x39)`, `c = shuf(c,0x4E)`, `b = shuf(b,0x93)` and
///   `(b, d) = (d, b)` (which is `b_new = rotl1(d)`, `d_new = rotr1(b)`).
/// - Because that lane permutation is an involution every two double rounds, after
///   8 rounds `(a, b, c, d)` are back in the exact `PIVOT_ABCD` positions. Adding
///   saved initial vectors and unpacking with `PIVOT_ABCD` therefore produces the
///   exact canonical Salsa20/8 output words without whole-block `shuffle_in` or
///   `shuffle_out` passes (so `V` and `ROMix` stay in canonical layout, identical
///   to scalar ROMix). `Integerify` reads word 0 of the last sub-block, which is
///   `PIVOT_ABCD[0] = 0` and thus identical in both layouts too.
///
/// Preconditions: `input.length() >= 128 * r`, `output.length() >= 128 * r`,
/// `r >= 1`, `input` and `output` are disjoint arrays, `pack.length() >= 64`,
/// `perm.length() >= 32`, and `pack`/`perm` are scratch buffers disjoint from
/// `input` and `output`. Performs zero heap allocations.
fn block_mix_simd(
  input : FixedArray[Byte],
  output : FixedArray[Byte],
  r : Int32,
  pack : FixedArray[Byte],
  perm : FixedArray[Byte],
) -> Unit {
  let block_bytes = 128 * r
  let half_bytes = r * 64
  let in_bytes : Bytes = input.unsafe_reinterpret_as_bytes()
  fill_pivoted_scratch(in_bytes, block_bytes - 64, pack)
  let mut a = @simd.v128_load(pack, 0)
  let mut b = @simd.v128_load(pack, 16)
  let mut c = @simd.v128_load(pack, 32)
  let mut d = @simd.v128_load(pack, 48)
  for i in 0..<(2 * r) {
    fill_pivoted_scratch(in_bytes, i * 64, pack)
    a = @simd.v128_xor(a, @simd.v128_load(pack, 0))
    b = @simd.v128_xor(b, @simd.v128_load(pack, 16))
    c = @simd.v128_xor(c, @simd.v128_load(pack, 32))
    d = @simd.v128_xor(d, @simd.v128_load(pack, 48))
    let sa = a
    let sb = b
    let sc = c
    let sd = d
    for _ in 0..<8 {
      b = @simd.v128_xor(b, rol_v(@simd.i32x4_add(a, d), 7))
      c = @simd.v128_xor(c, rol_v(@simd.i32x4_add(b, a), 9))
      d = @simd.v128_xor(d, rol_v(@simd.i32x4_add(c, b), 13))
      a = @simd.v128_xor(a, rol_v(@simd.i32x4_add(d, c), 18))
      let nb = perm_rotl1(d, perm)
      let nd = perm_rotr1(b, perm)
      let nc = perm_rotl2(c, perm)
      b = nb
      d = nd
      c = nc
    }
    a = @simd.i32x4_add(a, sa)
    b = @simd.i32x4_add(b, sb)
    c = @simd.i32x4_add(c, sc)
    d = @simd.i32x4_add(d, sd)
    // Even chunks i = 2k -> first half chunk k; odd i = 2k+1 -> second half chunk k.
    let pos_byte = if i % 2 == 0 { i / 2 * 64 } else { i / 2 * 64 + half_bytes }
    // Unpack PIVOT_ABCD lanes directly into canonical output word positions.
    // Canonical byte offsets: a -> 0,20,40,60; b -> 16,36,56,12; c -> 32,52,8,28;
    // d -> 48,4,24,44. Max write end is pos_byte + 64 <= block_bytes.
    output.unsafe_write_uint32_le(pos_byte + 0, @simd.i32x4_extract_lane(a, 0))
    output.unsafe_write_uint32_le(pos_byte + 20, @simd.i32x4_extract_lane(a, 1))
    output.unsafe_write_uint32_le(pos_byte + 40, @simd.i32x4_extract_lane(a, 2))
    output.unsafe_write_uint32_le(pos_byte + 60, @simd.i32x4_extract_lane(a, 3))
    output.unsafe_write_uint32_le(pos_byte + 16, @simd.i32x4_extract_lane(b, 0))
    output.unsafe_write_uint32_le(pos_byte + 36, @simd.i32x4_extract_lane(b, 1))
    output.unsafe_write_uint32_le(pos_byte + 56, @simd.i32x4_extract_lane(b, 2))
    output.unsafe_write_uint32_le(pos_byte + 12, @simd.i32x4_extract_lane(b, 3))
    output.unsafe_write_uint32_le(pos_byte + 32, @simd.i32x4_extract_lane(c, 0))
    output.unsafe_write_uint32_le(pos_byte + 52, @simd.i32x4_extract_lane(c, 1))
    output.unsafe_write_uint32_le(pos_byte + 8, @simd.i32x4_extract_lane(c, 2))
    output.unsafe_write_uint32_le(pos_byte + 28, @simd.i32x4_extract_lane(c, 3))
    output.unsafe_write_uint32_le(pos_byte + 48, @simd.i32x4_extract_lane(d, 0))
    output.unsafe_write_uint32_le(pos_byte + 4, @simd.i32x4_extract_lane(d, 1))
    output.unsafe_write_uint32_le(pos_byte + 24, @simd.i32x4_extract_lane(d, 2))
    output.unsafe_write_uint32_le(pos_byte + 44, @simd.i32x4_extract_lane(d, 3))
  }
}
