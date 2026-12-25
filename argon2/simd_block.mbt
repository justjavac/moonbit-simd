///|
/// Number of `V128` (`i64x2`) vectors in one 1024-byte Argon2 memory block.
const VECS_PER_BLOCK : Int32 = 64

///|
/// Packs two 64-bit words into an `i64x2` vector in lanes `(0, 1)` via splat and
/// lane replacement (pure SSE2 `movq`/`punpcklqdq`/`shufpd` on native, native
/// `i64x2` ops on Wasm; no heap allocation and no byte shuffle).
#cfg(any(target="native", target="wasm"))
#inline
fn pair_u64_v(lo : UInt64, hi : UInt64) -> V128 {
  @simd.i64x2_replace_lane(@simd.i64x2_splat(lo), hi, 1)
}

///|
/// Selects `[x_hi, y_lo]` on native with SSE2 baseline lane extract/splat/
/// replace register moves only (never `i8x16_shuffle`, so SSSE3 `pshufb` and
/// scalar byte-shuffle fallback are never involved).
#cfg(target="native")
#inline
fn align64x2_simd(x : V128, y : V128) -> V128 {
  let hi = @simd.i64x2_extract_lane(x, 1)
  let lo = @simd.i64x2_extract_lane(y, 0)
  @simd.i64x2_replace_lane(@simd.i64x2_splat(hi), lo, 1)
}

///|
/// Selects `[x_hi, y_lo]` on linear-memory Wasm with one `i8x16.shuffle`.
#cfg(target="wasm")
#inline
fn align64x2_simd(x : V128, y : V128) -> V128 {
  @simd.i8x16_shuffle(
    x, y, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23,
  )
}

///|
/// Vectorized BlaMka `fBlaMka(x, y) = x + y + 2 * low32(x) * low32(y)` mod `2^64`
/// on two `i64x2` lanes.
///
/// Masking each lane with `0xFFFFFFFF` puts `low32` values `< 2^32` into the two
/// 64-bit lanes; their exact 64-bit product (`< 2^64`) is computed by
/// `@simd.i64x2_mul` (native Wasm `i64x2.mul`; on SSE2 built from `pmuludq` where
/// cross terms vanish because the shifted high halves are zero, no `i32x4_mul`
/// and no SSSE3/SSSE4 instructions). `z + z` doubles modulo `2^64`.
#cfg(any(target="native", target="wasm"))
#inline
fn blamka_v(x : V128, y : V128) -> V128 {
  let mask = @simd.i64x2_splat(0xFFFFFFFFUL)
  let z = @simd.i64x2_mul(@simd.v128_and_(x, mask), @simd.v128_and_(y, mask))
  @simd.i64x2_add(@simd.i64x2_add(x, y), @simd.i64x2_add(z, z))
}

///|
/// Lane-wise `i64x2` rotate-right by 32 via `psrlq`/`psllq`/`por` (SSE2/Wasm).
#cfg(any(target="native", target="wasm"))
#inline
fn rotr32_v(x : V128) -> V128 {
  @simd.v128_or_(@simd.i64x2_shr_u(x, 32), @simd.i64x2_shl(x, 32))
}

///|
/// Lane-wise `i64x2` rotate-right by 24 via shifts and or (SSE2/Wasm).
#cfg(any(target="native", target="wasm"))
#inline
fn rotr24_v(x : V128) -> V128 {
  @simd.v128_or_(@simd.i64x2_shr_u(x, 24), @simd.i64x2_shl(x, 40))
}

///|
/// Lane-wise `i64x2` rotate-right by 16 via shifts and or (SSE2/Wasm).
#cfg(any(target="native", target="wasm"))
#inline
fn rotr16_v(x : V128) -> V128 {
  @simd.v128_or_(@simd.i64x2_shr_u(x, 16), @simd.i64x2_shl(x, 48))
}

///|
/// Lane-wise `i64x2` rotate-right by 63 via shifts and or (SSE2/Wasm).
#cfg(any(target="native", target="wasm"))
#inline
fn rotr63_v(x : V128) -> V128 {
  @simd.v128_or_(@simd.i64x2_shr_u(x, 63), @simd.i64x2_shl(x, 1))
}

///|
/// Applies the 16-word BlaMka permutation `P` to eight `V128` slots of `s`
/// starting at slot `base` with slot step `stride` (`base + 7*stride < s.length()`).
///
/// Slot `k` holds words `(2k, 2k+1)` of the 16-word group (`s[k] = [w_{2k}, w_{2k+1}]`),
/// so passing `stride=1, base=8*r` permutes row `r` and `stride=8, base=c`
/// permutes column pair `c` of the 8x16 word matrix (exact `opt.c` SSE2 layout).
///
/// Two independent `G` columns share lanes of local `V128` variables throughout
/// column mixing; diagonal mixing pairs diagonal words with `align64x2_simd`
/// (`DIAGONALIZE` of `blamka-round-opt.h`) and the inverse pairing restores
/// canonical `(2k, 2k+1)` slots at the end. All values live in local `V128`
/// variables; `unsafe_get`/`unsafe_set` indices are proven `0 <= index < s.length()`
/// by the caller's `base + 7*stride < s.length()` precondition (call sites use
/// `base` in `0..56` with `stride=1` and `base` in `0..7` with `stride=8` on a
/// 64- or 128-element array, or `base` in `0..56` on `work[0..64]`). Allocates
/// zero heap memory.
#cfg(any(target="native", target="wasm"))
fn permute16_simd(s : FixedArray[V128], base : Int32, stride : Int32) -> Unit {
  let mut a_a = s.unsafe_get(base)
  let mut a_b = s.unsafe_get(base + stride)
  let mut b_a = s.unsafe_get(base + 2 * stride)
  let mut b_b = s.unsafe_get(base + 3 * stride)
  let mut c_a = s.unsafe_get(base + 4 * stride)
  let mut c_b = s.unsafe_get(base + 5 * stride)
  let mut d_a = s.unsafe_get(base + 6 * stride)
  let mut d_b = s.unsafe_get(base + 7 * stride)
  for half in 0..<2 {
    // G1: BlaMka additions, rotations 32 and 24.
    a_a = blamka_v(a_a, b_a)
    a_b = blamka_v(a_b, b_b)
    d_a = rotr32_v(@simd.v128_xor(d_a, a_a))
    d_b = rotr32_v(@simd.v128_xor(d_b, a_b))
    c_a = blamka_v(c_a, d_a)
    c_b = blamka_v(c_b, d_b)
    b_a = rotr24_v(@simd.v128_xor(b_a, c_a))
    b_b = rotr24_v(@simd.v128_xor(b_b, c_b))
    // G2: BlaMka additions, rotations 16 and 63.
    a_a = blamka_v(a_a, b_a)
    a_b = blamka_v(a_b, b_b)
    d_a = rotr16_v(@simd.v128_xor(d_a, a_a))
    d_b = rotr16_v(@simd.v128_xor(d_b, a_b))
    c_a = blamka_v(c_a, d_a)
    c_b = blamka_v(c_b, d_b)
    b_a = rotr63_v(@simd.v128_xor(b_a, c_a))
    b_b = rotr63_v(@simd.v128_xor(b_b, c_b))
    if half == 0 {
      // DIAGONALIZE (SSE2 equivalent of blamka-round-opt.h):
      // track A runs G(w0,w5,w10,w15) & G(w1,w6,w11,w12),
      // track B runs G(w2,w7,w8,w13)  & G(w3,w4,w9,w14).
      let nb_a = align64x2_simd(b_a, b_b)
      let nc_a = c_b
      let nd_a = align64x2_simd(d_b, d_a)
      let nb_b = align64x2_simd(b_b, b_a)
      let nc_b = c_a
      let nd_b = align64x2_simd(d_a, d_b)
      b_a = nb_a
      c_a = nc_a
      d_a = nd_a
      b_b = nb_b
      c_b = nc_b
      d_b = nd_b
    }
  }
  // UNDIAGONALIZE: restore canonical [w0,w1] .. [w14,w15] pair slots.
  s.unsafe_set(base, a_a)
  s.unsafe_set(base + stride, a_b)
  s.unsafe_set(base + 2 * stride, align64x2_simd(b_b, b_a))
  s.unsafe_set(base + 3 * stride, align64x2_simd(b_a, b_b))
  s.unsafe_set(base + 4 * stride, c_b)
  s.unsafe_set(base + 5 * stride, c_a)
  s.unsafe_set(base + 6 * stride, align64x2_simd(d_a, d_b))
  s.unsafe_set(base + 7 * stride, align64x2_simd(d_b, d_a))
}

///|
/// Vectorized Argon2 block compression `G(prev, ref)` using `V128` BlaMka.
///
/// `prev_w`, `ref_w`, and `target_w` are `V128` base offsets into `mem` (each
/// block is 64 vectors; caller guarantees each base is non-negative and
/// `base + 64 <= mem.length()`). `work` is a preallocated 128-vector scratch
/// array (`work[0..64]` = permuted `R`, `work[64..128]` = `held`). All reads of
/// `prev`, `ref`, and `target` complete before `target` is written, so
/// `ref_w == target_w` (used by `next_addresses`) is safe. Zero heap allocations
/// occur inside this function.
#cfg(any(target="native", target="wasm"))
fn compress_simd(
  mem : FixedArray[V128],
  prev_w : Int32,
  ref_w : Int32,
  target_w : Int32,
  with_xor : Bool,
  work : FixedArray[V128],
) -> Unit {
  for i in 0..<64 {
    let r = @simd.v128_xor(
      mem.unsafe_get(prev_w + i),
      mem.unsafe_get(ref_w + i),
    )
    work.unsafe_set(i, r)
    if with_xor {
      work.unsafe_set(64 + i, @simd.v128_xor(r, mem.unsafe_get(target_w + i)))
    } else {
      work.unsafe_set(64 + i, r)
    }
  }
  for i in 0..<8 {
    permute16_simd(work, 8 * i, 1)
  }
  for i in 0..<8 {
    permute16_simd(work, i, 8)
  }
  for i in 0..<64 {
    mem.unsafe_set(
      target_w + i,
      @simd.v128_xor(work.unsafe_get(i), work.unsafe_get(64 + i)),
    )
  }
}
