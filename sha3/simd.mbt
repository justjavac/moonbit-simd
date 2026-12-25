///|
/// Packs two 64-bit words into `V128` lanes `(0, 1)` (`lo` = instance 0, `hi` = instance 1)
/// using hardware splat and lane replacement (SSE2 register ops, zero heap allocation).
#cfg(any(target="native", target="wasm"))
#inline
fn pair_u64(lo : UInt64, hi : UInt64) -> V128 {
  @simd.i64x2_replace_lane(@simd.i64x2_splat(lo), hi, 1)
}

///|
/// Dual-instance Keccak-f[1600] on 25 `V128` words (`s[p]` lane 0 = instance A lane `p`, lane 1 = instance B).
#cfg(any(target="native", target="wasm"))
fn keccak_times2(s : FixedArray[V128]) -> Unit {
  let mut v0 = s.unsafe_get(0)
  let mut v1 = s.unsafe_get(1)
  let mut v2 = s.unsafe_get(2)
  let mut v3 = s.unsafe_get(3)
  let mut v4 = s.unsafe_get(4)
  let mut v5 = s.unsafe_get(5)
  let mut v6 = s.unsafe_get(6)
  let mut v7 = s.unsafe_get(7)
  let mut v8 = s.unsafe_get(8)
  let mut v9 = s.unsafe_get(9)
  let mut v10 = s.unsafe_get(10)
  let mut v11 = s.unsafe_get(11)
  let mut v12 = s.unsafe_get(12)
  let mut v13 = s.unsafe_get(13)
  let mut v14 = s.unsafe_get(14)
  let mut v15 = s.unsafe_get(15)
  let mut v16 = s.unsafe_get(16)
  let mut v17 = s.unsafe_get(17)
  let mut v18 = s.unsafe_get(18)
  let mut v19 = s.unsafe_get(19)
  let mut v20 = s.unsafe_get(20)
  let mut v21 = s.unsafe_get(21)
  let mut v22 = s.unsafe_get(22)
  let mut v23 = s.unsafe_get(23)
  let mut v24 = s.unsafe_get(24)
  for r in 0..<24 {
    let c0 = @simd.v128_xor(
      @simd.v128_xor(@simd.v128_xor(v0, v5), @simd.v128_xor(v10, v15)),
      v20,
    )
    let c1 = @simd.v128_xor(
      @simd.v128_xor(@simd.v128_xor(v1, v6), @simd.v128_xor(v11, v16)),
      v21,
    )
    let c2 = @simd.v128_xor(
      @simd.v128_xor(@simd.v128_xor(v2, v7), @simd.v128_xor(v12, v17)),
      v22,
    )
    let c3 = @simd.v128_xor(
      @simd.v128_xor(@simd.v128_xor(v3, v8), @simd.v128_xor(v13, v18)),
      v23,
    )
    let c4 = @simd.v128_xor(
      @simd.v128_xor(@simd.v128_xor(v4, v9), @simd.v128_xor(v14, v19)),
      v24,
    )
    let d0 = @simd.v128_xor(
      c4,
      @simd.v128_or_(@simd.i64x2_shl(c1, 1), @simd.i64x2_shr_u(c1, 63)),
    )
    let d1 = @simd.v128_xor(
      c0,
      @simd.v128_or_(@simd.i64x2_shl(c2, 1), @simd.i64x2_shr_u(c2, 63)),
    )
    let d2 = @simd.v128_xor(
      c1,
      @simd.v128_or_(@simd.i64x2_shl(c3, 1), @simd.i64x2_shr_u(c3, 63)),
    )
    let d3 = @simd.v128_xor(
      c2,
      @simd.v128_or_(@simd.i64x2_shl(c4, 1), @simd.i64x2_shr_u(c4, 63)),
    )
    let d4 = @simd.v128_xor(
      c3,
      @simd.v128_or_(@simd.i64x2_shl(c0, 1), @simd.i64x2_shr_u(c0, 63)),
    )
    let t0 = @simd.v128_xor(v0, d0)
    let t1 = @simd.v128_xor(v1, d1)
    let t2 = @simd.v128_xor(v2, d2)
    let t3 = @simd.v128_xor(v3, d3)
    let t4 = @simd.v128_xor(v4, d4)
    let t5 = @simd.v128_xor(v5, d0)
    let t6 = @simd.v128_xor(v6, d1)
    let t7 = @simd.v128_xor(v7, d2)
    let t8 = @simd.v128_xor(v8, d3)
    let t9 = @simd.v128_xor(v9, d4)
    let t10 = @simd.v128_xor(v10, d0)
    let t11 = @simd.v128_xor(v11, d1)
    let t12 = @simd.v128_xor(v12, d2)
    let t13 = @simd.v128_xor(v13, d3)
    let t14 = @simd.v128_xor(v14, d4)
    let t15 = @simd.v128_xor(v15, d0)
    let t16 = @simd.v128_xor(v16, d1)
    let t17 = @simd.v128_xor(v17, d2)
    let t18 = @simd.v128_xor(v18, d3)
    let t19 = @simd.v128_xor(v19, d4)
    let t20 = @simd.v128_xor(v20, d0)
    let t21 = @simd.v128_xor(v21, d1)
    let t22 = @simd.v128_xor(v22, d2)
    let t23 = @simd.v128_xor(v23, d3)
    let t24 = @simd.v128_xor(v24, d4)
    let b0 = t0
    let b1 = @simd.v128_or_(@simd.i64x2_shl(t6, 44), @simd.i64x2_shr_u(t6, 20))
    let b2 = @simd.v128_or_(
      @simd.i64x2_shl(t12, 43),
      @simd.i64x2_shr_u(t12, 21),
    )
    let b3 = @simd.v128_or_(
      @simd.i64x2_shl(t18, 21),
      @simd.i64x2_shr_u(t18, 43),
    )
    let b4 = @simd.v128_or_(
      @simd.i64x2_shl(t24, 14),
      @simd.i64x2_shr_u(t24, 50),
    )
    let b5 = @simd.v128_or_(@simd.i64x2_shl(t3, 28), @simd.i64x2_shr_u(t3, 36))
    let b6 = @simd.v128_or_(@simd.i64x2_shl(t9, 20), @simd.i64x2_shr_u(t9, 44))
    let b7 = @simd.v128_or_(@simd.i64x2_shl(t10, 3), @simd.i64x2_shr_u(t10, 61))
    let b8 = @simd.v128_or_(
      @simd.i64x2_shl(t16, 45),
      @simd.i64x2_shr_u(t16, 19),
    )
    let b9 = @simd.v128_or_(@simd.i64x2_shl(t22, 61), @simd.i64x2_shr_u(t22, 3))
    let b10 = @simd.v128_or_(@simd.i64x2_shl(t1, 1), @simd.i64x2_shr_u(t1, 63))
    let b11 = @simd.v128_or_(@simd.i64x2_shl(t7, 6), @simd.i64x2_shr_u(t7, 58))
    let b12 = @simd.v128_or_(
      @simd.i64x2_shl(t13, 25),
      @simd.i64x2_shr_u(t13, 39),
    )
    let b13 = @simd.v128_or_(
      @simd.i64x2_shl(t19, 8),
      @simd.i64x2_shr_u(t19, 56),
    )
    let b14 = @simd.v128_or_(
      @simd.i64x2_shl(t20, 18),
      @simd.i64x2_shr_u(t20, 46),
    )
    let b15 = @simd.v128_or_(@simd.i64x2_shl(t4, 27), @simd.i64x2_shr_u(t4, 37))
    let b16 = @simd.v128_or_(@simd.i64x2_shl(t5, 36), @simd.i64x2_shr_u(t5, 28))
    let b17 = @simd.v128_or_(
      @simd.i64x2_shl(t11, 10),
      @simd.i64x2_shr_u(t11, 54),
    )
    let b18 = @simd.v128_or_(
      @simd.i64x2_shl(t17, 15),
      @simd.i64x2_shr_u(t17, 49),
    )
    let b19 = @simd.v128_or_(
      @simd.i64x2_shl(t23, 56),
      @simd.i64x2_shr_u(t23, 8),
    )
    let b20 = @simd.v128_or_(@simd.i64x2_shl(t2, 62), @simd.i64x2_shr_u(t2, 2))
    let b21 = @simd.v128_or_(@simd.i64x2_shl(t8, 55), @simd.i64x2_shr_u(t8, 9))
    let b22 = @simd.v128_or_(
      @simd.i64x2_shl(t14, 39),
      @simd.i64x2_shr_u(t14, 25),
    )
    let b23 = @simd.v128_or_(
      @simd.i64x2_shl(t15, 41),
      @simd.i64x2_shr_u(t15, 23),
    )
    let b24 = @simd.v128_or_(
      @simd.i64x2_shl(t21, 2),
      @simd.i64x2_shr_u(t21, 62),
    )
    v0 = @simd.v128_xor(
      @simd.v128_xor(b0, @simd.v128_andnot(b2, b1)),
      @simd.i64x2_splat(keccak_rc.unsafe_get(r)),
    )
    v1 = @simd.v128_xor(b1, @simd.v128_andnot(b3, b2))
    v2 = @simd.v128_xor(b2, @simd.v128_andnot(b4, b3))
    v3 = @simd.v128_xor(b3, @simd.v128_andnot(b0, b4))
    v4 = @simd.v128_xor(b4, @simd.v128_andnot(b1, b0))
    v5 = @simd.v128_xor(b5, @simd.v128_andnot(b7, b6))
    v6 = @simd.v128_xor(b6, @simd.v128_andnot(b8, b7))
    v7 = @simd.v128_xor(b7, @simd.v128_andnot(b9, b8))
    v8 = @simd.v128_xor(b8, @simd.v128_andnot(b5, b9))
    v9 = @simd.v128_xor(b9, @simd.v128_andnot(b6, b5))
    v10 = @simd.v128_xor(b10, @simd.v128_andnot(b12, b11))
    v11 = @simd.v128_xor(b11, @simd.v128_andnot(b13, b12))
    v12 = @simd.v128_xor(b12, @simd.v128_andnot(b14, b13))
    v13 = @simd.v128_xor(b13, @simd.v128_andnot(b10, b14))
    v14 = @simd.v128_xor(b14, @simd.v128_andnot(b11, b10))
    v15 = @simd.v128_xor(b15, @simd.v128_andnot(b17, b16))
    v16 = @simd.v128_xor(b16, @simd.v128_andnot(b18, b17))
    v17 = @simd.v128_xor(b17, @simd.v128_andnot(b19, b18))
    v18 = @simd.v128_xor(b18, @simd.v128_andnot(b15, b19))
    v19 = @simd.v128_xor(b19, @simd.v128_andnot(b16, b15))
    v20 = @simd.v128_xor(b20, @simd.v128_andnot(b22, b21))
    v21 = @simd.v128_xor(b21, @simd.v128_andnot(b23, b22))
    v22 = @simd.v128_xor(b22, @simd.v128_andnot(b24, b23))
    v23 = @simd.v128_xor(b23, @simd.v128_andnot(b20, b24))
    v24 = @simd.v128_xor(b24, @simd.v128_andnot(b21, b20))
  }
  s.unsafe_set(0, v0)
  s.unsafe_set(1, v1)
  s.unsafe_set(2, v2)
  s.unsafe_set(3, v3)
  s.unsafe_set(4, v4)
  s.unsafe_set(5, v5)
  s.unsafe_set(6, v6)
  s.unsafe_set(7, v7)
  s.unsafe_set(8, v8)
  s.unsafe_set(9, v9)
  s.unsafe_set(10, v10)
  s.unsafe_set(11, v11)
  s.unsafe_set(12, v12)
  s.unsafe_set(13, v13)
  s.unsafe_set(14, v14)
  s.unsafe_set(15, v15)
  s.unsafe_set(16, v16)
  s.unsafe_set(17, v17)
  s.unsafe_set(18, v18)
  s.unsafe_set(19, v19)
  s.unsafe_set(20, v20)
  s.unsafe_set(21, v21)
  s.unsafe_set(22, v22)
  s.unsafe_set(23, v23)
  s.unsafe_set(24, v24)
}

///|
/// Finishes one scalar instance whose first `off` view bytes were already absorbed into
/// `st` and permuted: absorbs remaining full blocks and the padded final block with the
/// scalar permutation and writes the fresh 32-byte digest into `out[idx]`.
#cfg(any(target="native", target="wasm"))
fn finish_scalar_into(
  st : FixedArray[UInt64],
  view : BytesView,
  off : Int32,
  out : Array[Bytes],
  idx : Int32,
) -> Unit {
  let src = view.data()
  let mut p = view.start_offset() + off
  let end = view.start_offset() + view.length()
  while end - p >= RATE_BYTES {
    xor_rate_block(st, src, p)
    keccak_f_scalar(st)
    p += RATE_BYTES
  }
  xor_tail_and_pad(st, src, p, end - p)
  keccak_f_scalar(st)
  out[idx] = squeeze32(st)
}

///|
/// Processes a pair of messages with shared dual `times2` permutations over their common
/// full 136-byte blocks, then finishes each instance's remaining full blocks and padded
/// final block on its own scalar state. Scratch arrays `sv`, `st_a`, `st_b` are allocated
/// once per `hash_many` call by the caller and reused across all pairs without allocation.
#cfg(any(target="native", target="wasm"))
fn hash_pair_simd_into(
  a : BytesView,
  b : BytesView,
  sv : FixedArray[V128],
  st_a : FixedArray[UInt64],
  st_b : FixedArray[UInt64],
  out : Array[Bytes],
  idx : Int32,
) -> Unit {
  let zero = @simd.i64x2_splat(0UL)
  for i in 0..<25 {
    sv.unsafe_set(i, zero)
  }
  let fa = a.length() / RATE_BYTES
  let fb = b.length() / RATE_BYTES
  let common = if fa < fb { fa } else { fb }
  let mut blk = 0
  let mut off_a = 0
  let mut off_b = 0
  while blk < common {
    for j in 0..<17 {
      // SAFETY: `j < 17 < sv.length()` and `off_a/off_b` advance by full 136-byte blocks
      // within `fa`/`fb` so `off + j*8 + 8` stays strictly inside each view.
      let wa = read_u64_le(a.data(), a.start_offset() + off_a + j * 8)
      let wb = read_u64_le(b.data(), b.start_offset() + off_b + j * 8)
      sv.unsafe_set(j, @simd.v128_xor(sv.unsafe_get(j), pair_u64(wa, wb)))
    }
    keccak_times2(sv)
    off_a += RATE_BYTES
    off_b += RATE_BYTES
    blk += 1
  }
  for i in 0..<25 {
    st_a.unsafe_set(i, @simd.i64x2_extract_lane(sv.unsafe_get(i), 0))
    st_b.unsafe_set(i, @simd.i64x2_extract_lane(sv.unsafe_get(i), 1))
  }
  finish_scalar_into(st_a, a, off_a, out, idx)
  finish_scalar_into(st_b, b, off_b, out, idx + 1)
}
