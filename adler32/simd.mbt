///|
/// Maximum 16-byte vectors accumulated in one `i16x8` lane group (256 bytes).
///
/// Per-lane bounds at `G <= 16` vectors with bytes `b <= 255`:
/// - `vs1` lane (`sum` of `G` bytes at one position): `255*G <= 4080 < 65535`.
/// - `vs1_lo + vs1_hi` lane: `510*G <= 8160 < 65535`.
/// - `vs2` lane (`sum` of running `vs1` over `G` vectors, i.e. `sum_t (G-t)*b_t`):
///   `255*G*(G+1)/2 <= 255*16*17/2 = 34680 < 65535`.
/// - weighted `vs1_hi` lane (`j+8` weight up to `15`): `15*255*G = 61200 < 65535`.
/// - weighted `vs1_lo` lane (`j` weight up to `7`): `7*255*G = 28560 < 65535`.
/// Every lane therefore stays below `65536` without wrapping unsigned `i16`.
#cfg(any(target="native", target="wasm"))
const SIMD_GROUP_VECTORS : Int32 = 16

///|
/// Horizontally sums the eight unsigned `u16` lanes of `v` into `UInt64`.
///
/// Zero-extends low and high halves to `i32x4` before adding, so lane values up
/// to `65535` (here at most `34680`, or `8160` for pairwise `s1` sums) never wrap
/// signed `i32`; the four `UInt32` lane extracts sum below `277440`.
#cfg(any(target="native", target="wasm"))
#inline
fn sum_u16x8(v : V128) -> UInt64 {
  let lo = @simd.i32x4_extend_low_i16x8_u(v)
  let hi = @simd.i32x4_extend_high_i16x8_u(v)
  let s = @simd.i32x4_add(lo, hi)
  (@simd.i32x4_extract_lane(s, 0) +
  @simd.i32x4_extract_lane(s, 1) +
  @simd.i32x4_extract_lane(s, 2) +
  @simd.i32x4_extract_lane(s, 3)).to_uint64()
}

///|
/// Computes Adler-32 from packed `initial` using portable `V128` `i16x8` lanes.
///
/// Within a group of `G <= SIMD_GROUP_VECTORS` vectors (positions `t` from `0`
/// to `G-1`, byte offsets `j = 0..7` in `lo` and `k = 8 + j` in `hi`):
/// - `vs1` accumulates per-position byte sums across vectors, so at flush its
///   lanes hold `S1_j = sum_t b_{t, position(j)}` (unweighted over `t`).
/// - `vs2` accumulates `vs1` after each vector, so at flush its lanes hold
///   `S2_j = sum_t (G - t) * b_{t, position(j)}` (one `(G - t)` per byte position).
/// For batch-relative byte position `p = 16*t + k`, the scalar `s2` byte-weight
/// is `N - p` with `N = 16*G`, and `N - p = 16*(G - t) - k` (`>= 16 - 15 = 1 > 0`).
/// Summing over all positions `p` in the group gives the exact identity:
/// `sum_p (N - p)*b_p = 16*sum(vs2 lanes) - sum_j j*S1_{lo,j} - sum_j (8+j)*S1_{hi,j}`.
/// Including incoming `s1_acc` and old `s2_acc`, the group update is therefore
/// `s2_acc += N*s1_acc + W_group` and `s1_acc += sum_bytes`, with zero cross-vector
/// cross terms inside the vector loop and only five horizontal sums per group.
///
/// Scalar batches are bounded by `NMAX` (5552) bytes and use `UInt64` `s1_acc` and
/// `s2_acc`, proving `s2_acc < 2^32` before `% 65521` (see `NMAX`). Scalar tail
/// bytes `< 16` inside the batch share the same `s1_acc`/`s2_acc` locals, so they
/// are covered by the same `n <= NMAX` bound. Uses only SSE2/SIMD128 lane widen,
/// `i16x8` add/mul, `i32x4` add/extend, and lane extracts: no byte shuffles
/// (`pshufb`/`i8x16_swizzle`), no `pmaddwd`, and no allocations in loops.
#cfg(any(target="native", target="wasm"))
fn adler32_simd(initial : UInt32, data : BytesView) -> UInt32 {
  let init = normalize_initial(initial)
  let mut s1 = init & 0xFFFFU
  let mut s2 = init >> 16
  let len = data.length()
  if len == 0 {
    return init
  }
  let buffer = data.data()
  let base = data.start_offset()
  let zero = @simd.i16x8_const(0, 0, 0, 0, 0, 0, 0, 0)
  let w_lo = @simd.i16x8_const(0, 1, 2, 3, 4, 5, 6, 7)
  let w_hi = @simd.i16x8_const(8, 9, 10, 11, 12, 13, 14, 15)
  let mut pos = 0
  while pos < len {
    let rem = len - pos
    let n = if rem < NMAX { rem } else { NMAX }
    let batch_end = pos + n
    let mut s1_acc = s1.to_uint64()
    let mut s2_acc = s2.to_uint64()
    while batch_end - pos >= 16 {
      let full_vecs = (batch_end - pos) / 16
      let group_vecs = if full_vecs < SIMD_GROUP_VECTORS {
        full_vecs
      } else {
        SIMD_GROUP_VECTORS
      }
      let group_end = pos + group_vecs * 16
      let mut vs1_lo = zero
      let mut vs1_hi = zero
      let mut vs2_lo = zero
      let mut vs2_hi = zero
      while pos < group_end {
        // Guard `pos < group_end <= pos_start + len - pos_start` keeps all 16
        // loaded bytes inside `[base, base + len)`, for any view offset.
        let v = buffer.unsafe_extract_v128_aligned(base + pos)
        let lo = @simd.i16x8_extend_low_i8x16_u(v)
        let hi = @simd.i16x8_extend_high_i8x16_u(v)
        vs1_lo = @simd.i16x8_add(vs1_lo, lo)
        vs1_hi = @simd.i16x8_add(vs1_hi, hi)
        vs2_lo = @simd.i16x8_add(vs2_lo, vs1_lo)
        vs2_hi = @simd.i16x8_add(vs2_hi, vs1_hi)
        pos += 16
      }
      let sum_bytes = sum_u16x8(@simd.i16x8_add(vs1_lo, vs1_hi))
      let wsum_lo = sum_u16x8(@simd.i16x8_mul(vs1_lo, w_lo))
      let wsum_hi = sum_u16x8(@simd.i16x8_mul(vs1_hi, w_hi))
      let s2_lanes = sum_u16x8(vs2_lo) + sum_u16x8(vs2_hi)
      let w_group = 16UL * s2_lanes - (wsum_lo + wsum_hi)
      let group_bytes = (group_vecs * 16).to_uint64()
      s2_acc += group_bytes * s1_acc + w_group
      s1_acc += sum_bytes
    }
    while pos < batch_end {
      s1_acc += buffer.unsafe_get(base + pos).to_uint64()
      s2_acc += s1_acc
      pos += 1
    }
    s1 = (s1_acc % MOD_ADLER64).to_uint()
    s2 = (s2_acc % MOD_ADLER64).to_uint()
  }
  (s2 << 16) | s1
}
