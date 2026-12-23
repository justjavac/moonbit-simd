// Straight-line 128-bit sorting networks adapted from x86-simd-sort v8.0
// (src/xss-network-qsort.hpp, src/xss-optimal-networks.hpp,
// src/xss-reg-networks.hpp, src/avx2-32bit-half.hpp). BSD-3-Clause,
// Copyright (c) 2022, Intel. All rights reserved. See NOTICE and LICENSE-BSD.

///|
/// Extracts low 64 bits of a `V128` (compiler intrinsic).
fn v128_low_u64(v : V128) -> UInt64 = "%v128.lo"

///|
/// Extracts high 64 bits of a `V128` (compiler intrinsic).
fn v128_high_u64(v : V128) -> UInt64 = "%v128.hi"

///|
/// Builds a `V128` from low and high 64-bit halves (compiler intrinsic).
fn v128_from_u64(lo : UInt64, hi : UInt64) -> V128 = "%v128.make"

///|
/// Sorts `16` contiguous elements in `Int32` ascending order starting at
/// index `off` in place using a straight-line `16`-element network adapted
/// from upstream `sort_vectors` (`numVecs = 4`, `numlanes = 4`: initial
/// column schedule from `optimal_sort_4` followed by `merge_n_vec` from
/// `xss-network-qsort.hpp`). Caller guarantees `0 <= off` and
/// `off + 16 <= data.length()`.
fn net_i32_b16(data : Array[Int32], off : Int32) -> Unit {
  let mask_merge2 = @simd.i32x4_const(0xFFFFFFFFU, 0U, 0xFFFFFFFFU, 0U)
  let mask_merge4 = @simd.i32x4_const(0xFFFFFFFFU, 0xFFFFFFFFU, 0U, 0U)
  let mut v0 : V128 = v128_from_u64(
    data.unsafe_get(off + 0).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 1).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 2).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 3).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v1 : V128 = v128_from_u64(
    data.unsafe_get(off + 4).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 5).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 6).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 7).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v2 : V128 = v128_from_u64(
    data.unsafe_get(off + 8).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 9).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 10).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 11).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v3 : V128 = v128_from_u64(
    data.unsafe_get(off + 12).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 13).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 14).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 15).reinterpret_as_uint().to_uint64() << 32),
  )
  let lo_1 = @simd.i32x4_min_s(v0, v2)
  let hi_2 = @simd.i32x4_max_s(v0, v2)
  v0 = lo_1
  v2 = hi_2
  let lo_3 = @simd.i32x4_min_s(v1, v3)
  let hi_4 = @simd.i32x4_max_s(v1, v3)
  v1 = lo_3
  v3 = hi_4
  let lo_5 = @simd.i32x4_min_s(v0, v1)
  let hi_6 = @simd.i32x4_max_s(v0, v1)
  v0 = lo_5
  v1 = hi_6
  let lo_7 = @simd.i32x4_min_s(v2, v3)
  let hi_8 = @simd.i32x4_max_s(v2, v3)
  v2 = lo_7
  v3 = hi_8
  let lo_9 = @simd.i32x4_min_s(v1, v2)
  let hi_10 = @simd.i32x4_max_s(v1, v2)
  v1 = lo_9
  v2 = hi_10
  let p_2 = @simd.v128_or_(@simd.i64x2_shl(v2, 32), @simd.i64x2_shr_u(v2, 32))
  v2 = p_2
  let p_3 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  v3 = p_3
  let lo_11 = @simd.i32x4_min_s(v0, v3)
  let hi_12 = @simd.i32x4_max_s(v0, v3)
  v0 = lo_11
  v3 = hi_12
  let lo_13 = @simd.i32x4_min_s(v1, v2)
  let hi_14 = @simd.i32x4_max_s(v1, v2)
  v1 = lo_13
  v2 = hi_14
  let p_1 = @simd.v128_or_(@simd.i64x2_shl(v1, 32), @simd.i64x2_shr_u(v1, 32))
  v1 = p_1
  let lo_15 = @simd.i32x4_min_s(v0, v1)
  let hi_16 = @simd.i32x4_max_s(v0, v1)
  v0 = lo_15
  v1 = hi_16
  let p_3 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  v3 = p_3
  let lo_17 = @simd.i32x4_min_s(v2, v3)
  let hi_18 = @simd.i32x4_max_s(v2, v3)
  v2 = lo_17
  v3 = hi_18
  let p_19 = @simd.v128_or_(@simd.i64x2_shl(v0, 32), @simd.i64x2_shr_u(v0, 32))
  let mn_20 = @simd.i32x4_min_s(p_19, v0)
  let mx_21 = @simd.i32x4_max_s(p_19, v0)
  v0 = @simd.v128_bitselect(mn_20, mx_21, mask_merge2)
  let p_22 = @simd.v128_or_(@simd.i64x2_shl(v1, 32), @simd.i64x2_shr_u(v1, 32))
  let mn_23 = @simd.i32x4_min_s(p_22, v1)
  let mx_24 = @simd.i32x4_max_s(p_22, v1)
  v1 = @simd.v128_bitselect(mn_23, mx_24, mask_merge2)
  let p_25 = @simd.v128_or_(@simd.i64x2_shl(v2, 32), @simd.i64x2_shr_u(v2, 32))
  let mn_26 = @simd.i32x4_min_s(p_25, v2)
  let mx_27 = @simd.i32x4_max_s(p_25, v2)
  v2 = @simd.v128_bitselect(mn_26, mx_27, mask_merge2)
  let p_28 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  let mn_29 = @simd.i32x4_min_s(p_28, v3)
  let mx_30 = @simd.i32x4_max_s(p_28, v3)
  v3 = @simd.v128_bitselect(mn_29, mx_30, mask_merge2)
  let p_2 = v128_from_u64(
    (v128_high_u64(v2) >> 32) | (v128_high_u64(v2) << 32),
    (v128_low_u64(v2) >> 32) | (v128_low_u64(v2) << 32),
  )
  v2 = p_2
  let p_3 = v128_from_u64(
    (v128_high_u64(v3) >> 32) | (v128_high_u64(v3) << 32),
    (v128_low_u64(v3) >> 32) | (v128_low_u64(v3) << 32),
  )
  v3 = p_3
  let lo_31 = @simd.i32x4_min_s(v0, v3)
  let hi_32 = @simd.i32x4_max_s(v0, v3)
  v0 = lo_31
  v3 = hi_32
  let lo_33 = @simd.i32x4_min_s(v1, v2)
  let hi_34 = @simd.i32x4_max_s(v1, v2)
  v1 = lo_33
  v2 = hi_34
  let p_1 = v128_from_u64(
    (v128_high_u64(v1) >> 32) | (v128_high_u64(v1) << 32),
    (v128_low_u64(v1) >> 32) | (v128_low_u64(v1) << 32),
  )
  v1 = p_1
  let lo_35 = @simd.i32x4_min_s(v0, v1)
  let hi_36 = @simd.i32x4_max_s(v0, v1)
  v0 = lo_35
  v1 = hi_36
  let p_3 = v128_from_u64(
    (v128_high_u64(v3) >> 32) | (v128_high_u64(v3) << 32),
    (v128_low_u64(v3) >> 32) | (v128_low_u64(v3) << 32),
  )
  v3 = p_3
  let lo_37 = @simd.i32x4_min_s(v2, v3)
  let hi_38 = @simd.i32x4_max_s(v2, v3)
  v2 = lo_37
  v3 = hi_38
  let p_39 = v128_from_u64(
    (v128_high_u64(v0) >> 32) | (v128_high_u64(v0) << 32),
    (v128_low_u64(v0) >> 32) | (v128_low_u64(v0) << 32),
  )
  let mn_40 = @simd.i32x4_min_s(p_39, v0)
  let mx_41 = @simd.i32x4_max_s(p_39, v0)
  v0 = @simd.v128_bitselect(mn_40, mx_41, mask_merge4)
  let p_42 = v128_from_u64(
    (v128_high_u64(v1) >> 32) | (v128_high_u64(v1) << 32),
    (v128_low_u64(v1) >> 32) | (v128_low_u64(v1) << 32),
  )
  let mn_43 = @simd.i32x4_min_s(p_42, v1)
  let mx_44 = @simd.i32x4_max_s(p_42, v1)
  v1 = @simd.v128_bitselect(mn_43, mx_44, mask_merge4)
  let p_45 = v128_from_u64(
    (v128_high_u64(v2) >> 32) | (v128_high_u64(v2) << 32),
    (v128_low_u64(v2) >> 32) | (v128_low_u64(v2) << 32),
  )
  let mn_46 = @simd.i32x4_min_s(p_45, v2)
  let mx_47 = @simd.i32x4_max_s(p_45, v2)
  v2 = @simd.v128_bitselect(mn_46, mx_47, mask_merge4)
  let p_48 = v128_from_u64(
    (v128_high_u64(v3) >> 32) | (v128_high_u64(v3) << 32),
    (v128_low_u64(v3) >> 32) | (v128_low_u64(v3) << 32),
  )
  let mn_49 = @simd.i32x4_min_s(p_48, v3)
  let mx_50 = @simd.i32x4_max_s(p_48, v3)
  v3 = @simd.v128_bitselect(mn_49, mx_50, mask_merge4)
  let p_51 = @simd.v128_or_(@simd.i64x2_shl(v0, 32), @simd.i64x2_shr_u(v0, 32))
  let mn_52 = @simd.i32x4_min_s(p_51, v0)
  let mx_53 = @simd.i32x4_max_s(p_51, v0)
  v0 = @simd.v128_bitselect(mn_52, mx_53, mask_merge2)
  let p_54 = @simd.v128_or_(@simd.i64x2_shl(v1, 32), @simd.i64x2_shr_u(v1, 32))
  let mn_55 = @simd.i32x4_min_s(p_54, v1)
  let mx_56 = @simd.i32x4_max_s(p_54, v1)
  v1 = @simd.v128_bitselect(mn_55, mx_56, mask_merge2)
  let p_57 = @simd.v128_or_(@simd.i64x2_shl(v2, 32), @simd.i64x2_shr_u(v2, 32))
  let mn_58 = @simd.i32x4_min_s(p_57, v2)
  let mx_59 = @simd.i32x4_max_s(p_57, v2)
  v2 = @simd.v128_bitselect(mn_58, mx_59, mask_merge2)
  let p_60 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  let mn_61 = @simd.i32x4_min_s(p_60, v3)
  let mx_62 = @simd.i32x4_max_s(p_60, v3)
  v3 = @simd.v128_bitselect(mn_61, mx_62, mask_merge2)
  data.unsafe_set(off + 0, v128_low_u64(v0).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 1,
    (v128_low_u64(v0) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 2, v128_high_u64(v0).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 3,
    (v128_high_u64(v0) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 4, v128_low_u64(v1).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 5,
    (v128_low_u64(v1) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 6, v128_high_u64(v1).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 7,
    (v128_high_u64(v1) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 8, v128_low_u64(v2).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 9,
    (v128_low_u64(v2) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 10, v128_high_u64(v2).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 11,
    (v128_high_u64(v2) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 12, v128_low_u64(v3).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 13,
    (v128_low_u64(v3) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 14, v128_high_u64(v3).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 15,
    (v128_high_u64(v3) >> 32).to_uint().reinterpret_as_int(),
  )
}

///|
/// Sorts `16` contiguous elements in `UInt32` ascending order starting at
/// index `off` in place using a straight-line `16`-element network adapted
/// from upstream `sort_vectors` (`numVecs = 4`, `numlanes = 4`: initial
/// column schedule from `optimal_sort_4` followed by `merge_n_vec` from
/// `xss-network-qsort.hpp`). Caller guarantees `0 <= off` and
/// `off + 16 <= data.length()`.
/// XORs sign bit `0x80000000` on vector load and store so signed `i32x4`
/// comparisons order unsigned `UInt32` magnitudes exactly.
fn net_u32_b16(data : Array[UInt32], off : Int32) -> Unit {
  let mask_merge2 = @simd.i32x4_const(0xFFFFFFFFU, 0U, 0xFFFFFFFFU, 0U)
  let mask_merge4 = @simd.i32x4_const(0xFFFFFFFFU, 0xFFFFFFFFU, 0U, 0U)
  let sign_flip = @simd.i32x4_splat(0x80000000U)
  let mut v0 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 0).to_uint64() |
      (data.unsafe_get(off + 1).to_uint64() << 32),
      data.unsafe_get(off + 2).to_uint64() |
      (data.unsafe_get(off + 3).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v1 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 4).to_uint64() |
      (data.unsafe_get(off + 5).to_uint64() << 32),
      data.unsafe_get(off + 6).to_uint64() |
      (data.unsafe_get(off + 7).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v2 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 8).to_uint64() |
      (data.unsafe_get(off + 9).to_uint64() << 32),
      data.unsafe_get(off + 10).to_uint64() |
      (data.unsafe_get(off + 11).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v3 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 12).to_uint64() |
      (data.unsafe_get(off + 13).to_uint64() << 32),
      data.unsafe_get(off + 14).to_uint64() |
      (data.unsafe_get(off + 15).to_uint64() << 32),
    ),
    sign_flip,
  )
  let lo_1 = @simd.i32x4_min_s(v0, v2)
  let hi_2 = @simd.i32x4_max_s(v0, v2)
  v0 = lo_1
  v2 = hi_2
  let lo_3 = @simd.i32x4_min_s(v1, v3)
  let hi_4 = @simd.i32x4_max_s(v1, v3)
  v1 = lo_3
  v3 = hi_4
  let lo_5 = @simd.i32x4_min_s(v0, v1)
  let hi_6 = @simd.i32x4_max_s(v0, v1)
  v0 = lo_5
  v1 = hi_6
  let lo_7 = @simd.i32x4_min_s(v2, v3)
  let hi_8 = @simd.i32x4_max_s(v2, v3)
  v2 = lo_7
  v3 = hi_8
  let lo_9 = @simd.i32x4_min_s(v1, v2)
  let hi_10 = @simd.i32x4_max_s(v1, v2)
  v1 = lo_9
  v2 = hi_10
  let p_2 = @simd.v128_or_(@simd.i64x2_shl(v2, 32), @simd.i64x2_shr_u(v2, 32))
  v2 = p_2
  let p_3 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  v3 = p_3
  let lo_11 = @simd.i32x4_min_s(v0, v3)
  let hi_12 = @simd.i32x4_max_s(v0, v3)
  v0 = lo_11
  v3 = hi_12
  let lo_13 = @simd.i32x4_min_s(v1, v2)
  let hi_14 = @simd.i32x4_max_s(v1, v2)
  v1 = lo_13
  v2 = hi_14
  let p_1 = @simd.v128_or_(@simd.i64x2_shl(v1, 32), @simd.i64x2_shr_u(v1, 32))
  v1 = p_1
  let lo_15 = @simd.i32x4_min_s(v0, v1)
  let hi_16 = @simd.i32x4_max_s(v0, v1)
  v0 = lo_15
  v1 = hi_16
  let p_3 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  v3 = p_3
  let lo_17 = @simd.i32x4_min_s(v2, v3)
  let hi_18 = @simd.i32x4_max_s(v2, v3)
  v2 = lo_17
  v3 = hi_18
  let p_19 = @simd.v128_or_(@simd.i64x2_shl(v0, 32), @simd.i64x2_shr_u(v0, 32))
  let mn_20 = @simd.i32x4_min_s(p_19, v0)
  let mx_21 = @simd.i32x4_max_s(p_19, v0)
  v0 = @simd.v128_bitselect(mn_20, mx_21, mask_merge2)
  let p_22 = @simd.v128_or_(@simd.i64x2_shl(v1, 32), @simd.i64x2_shr_u(v1, 32))
  let mn_23 = @simd.i32x4_min_s(p_22, v1)
  let mx_24 = @simd.i32x4_max_s(p_22, v1)
  v1 = @simd.v128_bitselect(mn_23, mx_24, mask_merge2)
  let p_25 = @simd.v128_or_(@simd.i64x2_shl(v2, 32), @simd.i64x2_shr_u(v2, 32))
  let mn_26 = @simd.i32x4_min_s(p_25, v2)
  let mx_27 = @simd.i32x4_max_s(p_25, v2)
  v2 = @simd.v128_bitselect(mn_26, mx_27, mask_merge2)
  let p_28 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  let mn_29 = @simd.i32x4_min_s(p_28, v3)
  let mx_30 = @simd.i32x4_max_s(p_28, v3)
  v3 = @simd.v128_bitselect(mn_29, mx_30, mask_merge2)
  let p_2 = v128_from_u64(
    (v128_high_u64(v2) >> 32) | (v128_high_u64(v2) << 32),
    (v128_low_u64(v2) >> 32) | (v128_low_u64(v2) << 32),
  )
  v2 = p_2
  let p_3 = v128_from_u64(
    (v128_high_u64(v3) >> 32) | (v128_high_u64(v3) << 32),
    (v128_low_u64(v3) >> 32) | (v128_low_u64(v3) << 32),
  )
  v3 = p_3
  let lo_31 = @simd.i32x4_min_s(v0, v3)
  let hi_32 = @simd.i32x4_max_s(v0, v3)
  v0 = lo_31
  v3 = hi_32
  let lo_33 = @simd.i32x4_min_s(v1, v2)
  let hi_34 = @simd.i32x4_max_s(v1, v2)
  v1 = lo_33
  v2 = hi_34
  let p_1 = v128_from_u64(
    (v128_high_u64(v1) >> 32) | (v128_high_u64(v1) << 32),
    (v128_low_u64(v1) >> 32) | (v128_low_u64(v1) << 32),
  )
  v1 = p_1
  let lo_35 = @simd.i32x4_min_s(v0, v1)
  let hi_36 = @simd.i32x4_max_s(v0, v1)
  v0 = lo_35
  v1 = hi_36
  let p_3 = v128_from_u64(
    (v128_high_u64(v3) >> 32) | (v128_high_u64(v3) << 32),
    (v128_low_u64(v3) >> 32) | (v128_low_u64(v3) << 32),
  )
  v3 = p_3
  let lo_37 = @simd.i32x4_min_s(v2, v3)
  let hi_38 = @simd.i32x4_max_s(v2, v3)
  v2 = lo_37
  v3 = hi_38
  let p_39 = v128_from_u64(
    (v128_high_u64(v0) >> 32) | (v128_high_u64(v0) << 32),
    (v128_low_u64(v0) >> 32) | (v128_low_u64(v0) << 32),
  )
  let mn_40 = @simd.i32x4_min_s(p_39, v0)
  let mx_41 = @simd.i32x4_max_s(p_39, v0)
  v0 = @simd.v128_bitselect(mn_40, mx_41, mask_merge4)
  let p_42 = v128_from_u64(
    (v128_high_u64(v1) >> 32) | (v128_high_u64(v1) << 32),
    (v128_low_u64(v1) >> 32) | (v128_low_u64(v1) << 32),
  )
  let mn_43 = @simd.i32x4_min_s(p_42, v1)
  let mx_44 = @simd.i32x4_max_s(p_42, v1)
  v1 = @simd.v128_bitselect(mn_43, mx_44, mask_merge4)
  let p_45 = v128_from_u64(
    (v128_high_u64(v2) >> 32) | (v128_high_u64(v2) << 32),
    (v128_low_u64(v2) >> 32) | (v128_low_u64(v2) << 32),
  )
  let mn_46 = @simd.i32x4_min_s(p_45, v2)
  let mx_47 = @simd.i32x4_max_s(p_45, v2)
  v2 = @simd.v128_bitselect(mn_46, mx_47, mask_merge4)
  let p_48 = v128_from_u64(
    (v128_high_u64(v3) >> 32) | (v128_high_u64(v3) << 32),
    (v128_low_u64(v3) >> 32) | (v128_low_u64(v3) << 32),
  )
  let mn_49 = @simd.i32x4_min_s(p_48, v3)
  let mx_50 = @simd.i32x4_max_s(p_48, v3)
  v3 = @simd.v128_bitselect(mn_49, mx_50, mask_merge4)
  let p_51 = @simd.v128_or_(@simd.i64x2_shl(v0, 32), @simd.i64x2_shr_u(v0, 32))
  let mn_52 = @simd.i32x4_min_s(p_51, v0)
  let mx_53 = @simd.i32x4_max_s(p_51, v0)
  v0 = @simd.v128_bitselect(mn_52, mx_53, mask_merge2)
  let p_54 = @simd.v128_or_(@simd.i64x2_shl(v1, 32), @simd.i64x2_shr_u(v1, 32))
  let mn_55 = @simd.i32x4_min_s(p_54, v1)
  let mx_56 = @simd.i32x4_max_s(p_54, v1)
  v1 = @simd.v128_bitselect(mn_55, mx_56, mask_merge2)
  let p_57 = @simd.v128_or_(@simd.i64x2_shl(v2, 32), @simd.i64x2_shr_u(v2, 32))
  let mn_58 = @simd.i32x4_min_s(p_57, v2)
  let mx_59 = @simd.i32x4_max_s(p_57, v2)
  v2 = @simd.v128_bitselect(mn_58, mx_59, mask_merge2)
  let p_60 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  let mn_61 = @simd.i32x4_min_s(p_60, v3)
  let mx_62 = @simd.i32x4_max_s(p_60, v3)
  v3 = @simd.v128_bitselect(mn_61, mx_62, mask_merge2)
  let s0 = @simd.v128_xor(v0, sign_flip)
  data.unsafe_set(off + 0, v128_low_u64(s0).to_uint())
  data.unsafe_set(off + 1, (v128_low_u64(s0) >> 32).to_uint())
  data.unsafe_set(off + 2, v128_high_u64(s0).to_uint())
  data.unsafe_set(off + 3, (v128_high_u64(s0) >> 32).to_uint())
  let s1 = @simd.v128_xor(v1, sign_flip)
  data.unsafe_set(off + 4, v128_low_u64(s1).to_uint())
  data.unsafe_set(off + 5, (v128_low_u64(s1) >> 32).to_uint())
  data.unsafe_set(off + 6, v128_high_u64(s1).to_uint())
  data.unsafe_set(off + 7, (v128_high_u64(s1) >> 32).to_uint())
  let s2 = @simd.v128_xor(v2, sign_flip)
  data.unsafe_set(off + 8, v128_low_u64(s2).to_uint())
  data.unsafe_set(off + 9, (v128_low_u64(s2) >> 32).to_uint())
  data.unsafe_set(off + 10, v128_high_u64(s2).to_uint())
  data.unsafe_set(off + 11, (v128_high_u64(s2) >> 32).to_uint())
  let s3 = @simd.v128_xor(v3, sign_flip)
  data.unsafe_set(off + 12, v128_low_u64(s3).to_uint())
  data.unsafe_set(off + 13, (v128_low_u64(s3) >> 32).to_uint())
  data.unsafe_set(off + 14, v128_high_u64(s3).to_uint())
  data.unsafe_set(off + 15, (v128_high_u64(s3) >> 32).to_uint())
}

///|
/// Sorts `32` contiguous elements in `Int32` ascending order starting at
/// index `off` in place using a straight-line `32`-element network adapted
/// from upstream `sort_vectors` (`numVecs = 8`, `numlanes = 4`: initial
/// column schedule from `optimal_sort_8` followed by `merge_n_vec` from
/// `xss-network-qsort.hpp`). Caller guarantees `0 <= off` and
/// `off + 32 <= data.length()`.
fn net_i32_b32(data : Array[Int32], off : Int32) -> Unit {
  let mask_merge2 = @simd.i32x4_const(0xFFFFFFFFU, 0U, 0xFFFFFFFFU, 0U)
  let mask_merge4 = @simd.i32x4_const(0xFFFFFFFFU, 0xFFFFFFFFU, 0U, 0U)
  let mut v0 : V128 = v128_from_u64(
    data.unsafe_get(off + 0).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 1).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 2).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 3).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v1 : V128 = v128_from_u64(
    data.unsafe_get(off + 4).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 5).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 6).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 7).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v2 : V128 = v128_from_u64(
    data.unsafe_get(off + 8).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 9).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 10).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 11).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v3 : V128 = v128_from_u64(
    data.unsafe_get(off + 12).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 13).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 14).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 15).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v4 : V128 = v128_from_u64(
    data.unsafe_get(off + 16).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 17).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 18).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 19).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v5 : V128 = v128_from_u64(
    data.unsafe_get(off + 20).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 21).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 22).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 23).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v6 : V128 = v128_from_u64(
    data.unsafe_get(off + 24).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 25).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 26).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 27).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v7 : V128 = v128_from_u64(
    data.unsafe_get(off + 28).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 29).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 30).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 31).reinterpret_as_uint().to_uint64() << 32),
  )
  let lo_1 = @simd.i32x4_min_s(v0, v2)
  let hi_2 = @simd.i32x4_max_s(v0, v2)
  v0 = lo_1
  v2 = hi_2
  let lo_3 = @simd.i32x4_min_s(v1, v3)
  let hi_4 = @simd.i32x4_max_s(v1, v3)
  v1 = lo_3
  v3 = hi_4
  let lo_5 = @simd.i32x4_min_s(v4, v6)
  let hi_6 = @simd.i32x4_max_s(v4, v6)
  v4 = lo_5
  v6 = hi_6
  let lo_7 = @simd.i32x4_min_s(v5, v7)
  let hi_8 = @simd.i32x4_max_s(v5, v7)
  v5 = lo_7
  v7 = hi_8
  let lo_9 = @simd.i32x4_min_s(v0, v4)
  let hi_10 = @simd.i32x4_max_s(v0, v4)
  v0 = lo_9
  v4 = hi_10
  let lo_11 = @simd.i32x4_min_s(v1, v5)
  let hi_12 = @simd.i32x4_max_s(v1, v5)
  v1 = lo_11
  v5 = hi_12
  let lo_13 = @simd.i32x4_min_s(v2, v6)
  let hi_14 = @simd.i32x4_max_s(v2, v6)
  v2 = lo_13
  v6 = hi_14
  let lo_15 = @simd.i32x4_min_s(v3, v7)
  let hi_16 = @simd.i32x4_max_s(v3, v7)
  v3 = lo_15
  v7 = hi_16
  let lo_17 = @simd.i32x4_min_s(v0, v1)
  let hi_18 = @simd.i32x4_max_s(v0, v1)
  v0 = lo_17
  v1 = hi_18
  let lo_19 = @simd.i32x4_min_s(v2, v3)
  let hi_20 = @simd.i32x4_max_s(v2, v3)
  v2 = lo_19
  v3 = hi_20
  let lo_21 = @simd.i32x4_min_s(v4, v5)
  let hi_22 = @simd.i32x4_max_s(v4, v5)
  v4 = lo_21
  v5 = hi_22
  let lo_23 = @simd.i32x4_min_s(v6, v7)
  let hi_24 = @simd.i32x4_max_s(v6, v7)
  v6 = lo_23
  v7 = hi_24
  let lo_25 = @simd.i32x4_min_s(v2, v4)
  let hi_26 = @simd.i32x4_max_s(v2, v4)
  v2 = lo_25
  v4 = hi_26
  let lo_27 = @simd.i32x4_min_s(v3, v5)
  let hi_28 = @simd.i32x4_max_s(v3, v5)
  v3 = lo_27
  v5 = hi_28
  let lo_29 = @simd.i32x4_min_s(v1, v4)
  let hi_30 = @simd.i32x4_max_s(v1, v4)
  v1 = lo_29
  v4 = hi_30
  let lo_31 = @simd.i32x4_min_s(v3, v6)
  let hi_32 = @simd.i32x4_max_s(v3, v6)
  v3 = lo_31
  v6 = hi_32
  let lo_33 = @simd.i32x4_min_s(v1, v2)
  let hi_34 = @simd.i32x4_max_s(v1, v2)
  v1 = lo_33
  v2 = hi_34
  let lo_35 = @simd.i32x4_min_s(v3, v4)
  let hi_36 = @simd.i32x4_max_s(v3, v4)
  v3 = lo_35
  v4 = hi_36
  let lo_37 = @simd.i32x4_min_s(v5, v6)
  let hi_38 = @simd.i32x4_max_s(v5, v6)
  v5 = lo_37
  v6 = hi_38
  let p_4 = @simd.v128_or_(@simd.i64x2_shl(v4, 32), @simd.i64x2_shr_u(v4, 32))
  v4 = p_4
  let p_5 = @simd.v128_or_(@simd.i64x2_shl(v5, 32), @simd.i64x2_shr_u(v5, 32))
  v5 = p_5
  let p_6 = @simd.v128_or_(@simd.i64x2_shl(v6, 32), @simd.i64x2_shr_u(v6, 32))
  v6 = p_6
  let p_7 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  v7 = p_7
  let lo_39 = @simd.i32x4_min_s(v0, v7)
  let hi_40 = @simd.i32x4_max_s(v0, v7)
  v0 = lo_39
  v7 = hi_40
  let lo_41 = @simd.i32x4_min_s(v1, v6)
  let hi_42 = @simd.i32x4_max_s(v1, v6)
  v1 = lo_41
  v6 = hi_42
  let lo_43 = @simd.i32x4_min_s(v2, v5)
  let hi_44 = @simd.i32x4_max_s(v2, v5)
  v2 = lo_43
  v5 = hi_44
  let lo_45 = @simd.i32x4_min_s(v3, v4)
  let hi_46 = @simd.i32x4_max_s(v3, v4)
  v3 = lo_45
  v4 = hi_46
  let p_2 = @simd.v128_or_(@simd.i64x2_shl(v2, 32), @simd.i64x2_shr_u(v2, 32))
  v2 = p_2
  let p_3 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  v3 = p_3
  let lo_47 = @simd.i32x4_min_s(v0, v3)
  let hi_48 = @simd.i32x4_max_s(v0, v3)
  v0 = lo_47
  v3 = hi_48
  let lo_49 = @simd.i32x4_min_s(v1, v2)
  let hi_50 = @simd.i32x4_max_s(v1, v2)
  v1 = lo_49
  v2 = hi_50
  let p_1 = @simd.v128_or_(@simd.i64x2_shl(v1, 32), @simd.i64x2_shr_u(v1, 32))
  v1 = p_1
  let lo_51 = @simd.i32x4_min_s(v0, v1)
  let hi_52 = @simd.i32x4_max_s(v0, v1)
  v0 = lo_51
  v1 = hi_52
  let p_3 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  v3 = p_3
  let lo_53 = @simd.i32x4_min_s(v2, v3)
  let hi_54 = @simd.i32x4_max_s(v2, v3)
  v2 = lo_53
  v3 = hi_54
  let p_6 = @simd.v128_or_(@simd.i64x2_shl(v6, 32), @simd.i64x2_shr_u(v6, 32))
  v6 = p_6
  let p_7 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  v7 = p_7
  let lo_55 = @simd.i32x4_min_s(v4, v7)
  let hi_56 = @simd.i32x4_max_s(v4, v7)
  v4 = lo_55
  v7 = hi_56
  let lo_57 = @simd.i32x4_min_s(v5, v6)
  let hi_58 = @simd.i32x4_max_s(v5, v6)
  v5 = lo_57
  v6 = hi_58
  let p_5 = @simd.v128_or_(@simd.i64x2_shl(v5, 32), @simd.i64x2_shr_u(v5, 32))
  v5 = p_5
  let lo_59 = @simd.i32x4_min_s(v4, v5)
  let hi_60 = @simd.i32x4_max_s(v4, v5)
  v4 = lo_59
  v5 = hi_60
  let p_7 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  v7 = p_7
  let lo_61 = @simd.i32x4_min_s(v6, v7)
  let hi_62 = @simd.i32x4_max_s(v6, v7)
  v6 = lo_61
  v7 = hi_62
  let p_63 = @simd.v128_or_(@simd.i64x2_shl(v0, 32), @simd.i64x2_shr_u(v0, 32))
  let mn_64 = @simd.i32x4_min_s(p_63, v0)
  let mx_65 = @simd.i32x4_max_s(p_63, v0)
  v0 = @simd.v128_bitselect(mn_64, mx_65, mask_merge2)
  let p_66 = @simd.v128_or_(@simd.i64x2_shl(v1, 32), @simd.i64x2_shr_u(v1, 32))
  let mn_67 = @simd.i32x4_min_s(p_66, v1)
  let mx_68 = @simd.i32x4_max_s(p_66, v1)
  v1 = @simd.v128_bitselect(mn_67, mx_68, mask_merge2)
  let p_69 = @simd.v128_or_(@simd.i64x2_shl(v2, 32), @simd.i64x2_shr_u(v2, 32))
  let mn_70 = @simd.i32x4_min_s(p_69, v2)
  let mx_71 = @simd.i32x4_max_s(p_69, v2)
  v2 = @simd.v128_bitselect(mn_70, mx_71, mask_merge2)
  let p_72 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  let mn_73 = @simd.i32x4_min_s(p_72, v3)
  let mx_74 = @simd.i32x4_max_s(p_72, v3)
  v3 = @simd.v128_bitselect(mn_73, mx_74, mask_merge2)
  let p_75 = @simd.v128_or_(@simd.i64x2_shl(v4, 32), @simd.i64x2_shr_u(v4, 32))
  let mn_76 = @simd.i32x4_min_s(p_75, v4)
  let mx_77 = @simd.i32x4_max_s(p_75, v4)
  v4 = @simd.v128_bitselect(mn_76, mx_77, mask_merge2)
  let p_78 = @simd.v128_or_(@simd.i64x2_shl(v5, 32), @simd.i64x2_shr_u(v5, 32))
  let mn_79 = @simd.i32x4_min_s(p_78, v5)
  let mx_80 = @simd.i32x4_max_s(p_78, v5)
  v5 = @simd.v128_bitselect(mn_79, mx_80, mask_merge2)
  let p_81 = @simd.v128_or_(@simd.i64x2_shl(v6, 32), @simd.i64x2_shr_u(v6, 32))
  let mn_82 = @simd.i32x4_min_s(p_81, v6)
  let mx_83 = @simd.i32x4_max_s(p_81, v6)
  v6 = @simd.v128_bitselect(mn_82, mx_83, mask_merge2)
  let p_84 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  let mn_85 = @simd.i32x4_min_s(p_84, v7)
  let mx_86 = @simd.i32x4_max_s(p_84, v7)
  v7 = @simd.v128_bitselect(mn_85, mx_86, mask_merge2)
  let p_4 = v128_from_u64(
    (v128_high_u64(v4) >> 32) | (v128_high_u64(v4) << 32),
    (v128_low_u64(v4) >> 32) | (v128_low_u64(v4) << 32),
  )
  v4 = p_4
  let p_5 = v128_from_u64(
    (v128_high_u64(v5) >> 32) | (v128_high_u64(v5) << 32),
    (v128_low_u64(v5) >> 32) | (v128_low_u64(v5) << 32),
  )
  v5 = p_5
  let p_6 = v128_from_u64(
    (v128_high_u64(v6) >> 32) | (v128_high_u64(v6) << 32),
    (v128_low_u64(v6) >> 32) | (v128_low_u64(v6) << 32),
  )
  v6 = p_6
  let p_7 = v128_from_u64(
    (v128_high_u64(v7) >> 32) | (v128_high_u64(v7) << 32),
    (v128_low_u64(v7) >> 32) | (v128_low_u64(v7) << 32),
  )
  v7 = p_7
  let lo_87 = @simd.i32x4_min_s(v0, v7)
  let hi_88 = @simd.i32x4_max_s(v0, v7)
  v0 = lo_87
  v7 = hi_88
  let lo_89 = @simd.i32x4_min_s(v1, v6)
  let hi_90 = @simd.i32x4_max_s(v1, v6)
  v1 = lo_89
  v6 = hi_90
  let lo_91 = @simd.i32x4_min_s(v2, v5)
  let hi_92 = @simd.i32x4_max_s(v2, v5)
  v2 = lo_91
  v5 = hi_92
  let lo_93 = @simd.i32x4_min_s(v3, v4)
  let hi_94 = @simd.i32x4_max_s(v3, v4)
  v3 = lo_93
  v4 = hi_94
  let p_2 = v128_from_u64(
    (v128_high_u64(v2) >> 32) | (v128_high_u64(v2) << 32),
    (v128_low_u64(v2) >> 32) | (v128_low_u64(v2) << 32),
  )
  v2 = p_2
  let p_3 = v128_from_u64(
    (v128_high_u64(v3) >> 32) | (v128_high_u64(v3) << 32),
    (v128_low_u64(v3) >> 32) | (v128_low_u64(v3) << 32),
  )
  v3 = p_3
  let lo_95 = @simd.i32x4_min_s(v0, v3)
  let hi_96 = @simd.i32x4_max_s(v0, v3)
  v0 = lo_95
  v3 = hi_96
  let lo_97 = @simd.i32x4_min_s(v1, v2)
  let hi_98 = @simd.i32x4_max_s(v1, v2)
  v1 = lo_97
  v2 = hi_98
  let p_1 = v128_from_u64(
    (v128_high_u64(v1) >> 32) | (v128_high_u64(v1) << 32),
    (v128_low_u64(v1) >> 32) | (v128_low_u64(v1) << 32),
  )
  v1 = p_1
  let lo_99 = @simd.i32x4_min_s(v0, v1)
  let hi_100 = @simd.i32x4_max_s(v0, v1)
  v0 = lo_99
  v1 = hi_100
  let p_3 = v128_from_u64(
    (v128_high_u64(v3) >> 32) | (v128_high_u64(v3) << 32),
    (v128_low_u64(v3) >> 32) | (v128_low_u64(v3) << 32),
  )
  v3 = p_3
  let lo_101 = @simd.i32x4_min_s(v2, v3)
  let hi_102 = @simd.i32x4_max_s(v2, v3)
  v2 = lo_101
  v3 = hi_102
  let p_6 = v128_from_u64(
    (v128_high_u64(v6) >> 32) | (v128_high_u64(v6) << 32),
    (v128_low_u64(v6) >> 32) | (v128_low_u64(v6) << 32),
  )
  v6 = p_6
  let p_7 = v128_from_u64(
    (v128_high_u64(v7) >> 32) | (v128_high_u64(v7) << 32),
    (v128_low_u64(v7) >> 32) | (v128_low_u64(v7) << 32),
  )
  v7 = p_7
  let lo_103 = @simd.i32x4_min_s(v4, v7)
  let hi_104 = @simd.i32x4_max_s(v4, v7)
  v4 = lo_103
  v7 = hi_104
  let lo_105 = @simd.i32x4_min_s(v5, v6)
  let hi_106 = @simd.i32x4_max_s(v5, v6)
  v5 = lo_105
  v6 = hi_106
  let p_5 = v128_from_u64(
    (v128_high_u64(v5) >> 32) | (v128_high_u64(v5) << 32),
    (v128_low_u64(v5) >> 32) | (v128_low_u64(v5) << 32),
  )
  v5 = p_5
  let lo_107 = @simd.i32x4_min_s(v4, v5)
  let hi_108 = @simd.i32x4_max_s(v4, v5)
  v4 = lo_107
  v5 = hi_108
  let p_7 = v128_from_u64(
    (v128_high_u64(v7) >> 32) | (v128_high_u64(v7) << 32),
    (v128_low_u64(v7) >> 32) | (v128_low_u64(v7) << 32),
  )
  v7 = p_7
  let lo_109 = @simd.i32x4_min_s(v6, v7)
  let hi_110 = @simd.i32x4_max_s(v6, v7)
  v6 = lo_109
  v7 = hi_110
  let p_111 = v128_from_u64(
    (v128_high_u64(v0) >> 32) | (v128_high_u64(v0) << 32),
    (v128_low_u64(v0) >> 32) | (v128_low_u64(v0) << 32),
  )
  let mn_112 = @simd.i32x4_min_s(p_111, v0)
  let mx_113 = @simd.i32x4_max_s(p_111, v0)
  v0 = @simd.v128_bitselect(mn_112, mx_113, mask_merge4)
  let p_114 = v128_from_u64(
    (v128_high_u64(v1) >> 32) | (v128_high_u64(v1) << 32),
    (v128_low_u64(v1) >> 32) | (v128_low_u64(v1) << 32),
  )
  let mn_115 = @simd.i32x4_min_s(p_114, v1)
  let mx_116 = @simd.i32x4_max_s(p_114, v1)
  v1 = @simd.v128_bitselect(mn_115, mx_116, mask_merge4)
  let p_117 = v128_from_u64(
    (v128_high_u64(v2) >> 32) | (v128_high_u64(v2) << 32),
    (v128_low_u64(v2) >> 32) | (v128_low_u64(v2) << 32),
  )
  let mn_118 = @simd.i32x4_min_s(p_117, v2)
  let mx_119 = @simd.i32x4_max_s(p_117, v2)
  v2 = @simd.v128_bitselect(mn_118, mx_119, mask_merge4)
  let p_120 = v128_from_u64(
    (v128_high_u64(v3) >> 32) | (v128_high_u64(v3) << 32),
    (v128_low_u64(v3) >> 32) | (v128_low_u64(v3) << 32),
  )
  let mn_121 = @simd.i32x4_min_s(p_120, v3)
  let mx_122 = @simd.i32x4_max_s(p_120, v3)
  v3 = @simd.v128_bitselect(mn_121, mx_122, mask_merge4)
  let p_123 = v128_from_u64(
    (v128_high_u64(v4) >> 32) | (v128_high_u64(v4) << 32),
    (v128_low_u64(v4) >> 32) | (v128_low_u64(v4) << 32),
  )
  let mn_124 = @simd.i32x4_min_s(p_123, v4)
  let mx_125 = @simd.i32x4_max_s(p_123, v4)
  v4 = @simd.v128_bitselect(mn_124, mx_125, mask_merge4)
  let p_126 = v128_from_u64(
    (v128_high_u64(v5) >> 32) | (v128_high_u64(v5) << 32),
    (v128_low_u64(v5) >> 32) | (v128_low_u64(v5) << 32),
  )
  let mn_127 = @simd.i32x4_min_s(p_126, v5)
  let mx_128 = @simd.i32x4_max_s(p_126, v5)
  v5 = @simd.v128_bitselect(mn_127, mx_128, mask_merge4)
  let p_129 = v128_from_u64(
    (v128_high_u64(v6) >> 32) | (v128_high_u64(v6) << 32),
    (v128_low_u64(v6) >> 32) | (v128_low_u64(v6) << 32),
  )
  let mn_130 = @simd.i32x4_min_s(p_129, v6)
  let mx_131 = @simd.i32x4_max_s(p_129, v6)
  v6 = @simd.v128_bitselect(mn_130, mx_131, mask_merge4)
  let p_132 = v128_from_u64(
    (v128_high_u64(v7) >> 32) | (v128_high_u64(v7) << 32),
    (v128_low_u64(v7) >> 32) | (v128_low_u64(v7) << 32),
  )
  let mn_133 = @simd.i32x4_min_s(p_132, v7)
  let mx_134 = @simd.i32x4_max_s(p_132, v7)
  v7 = @simd.v128_bitselect(mn_133, mx_134, mask_merge4)
  let p_135 = @simd.v128_or_(@simd.i64x2_shl(v0, 32), @simd.i64x2_shr_u(v0, 32))
  let mn_136 = @simd.i32x4_min_s(p_135, v0)
  let mx_137 = @simd.i32x4_max_s(p_135, v0)
  v0 = @simd.v128_bitselect(mn_136, mx_137, mask_merge2)
  let p_138 = @simd.v128_or_(@simd.i64x2_shl(v1, 32), @simd.i64x2_shr_u(v1, 32))
  let mn_139 = @simd.i32x4_min_s(p_138, v1)
  let mx_140 = @simd.i32x4_max_s(p_138, v1)
  v1 = @simd.v128_bitselect(mn_139, mx_140, mask_merge2)
  let p_141 = @simd.v128_or_(@simd.i64x2_shl(v2, 32), @simd.i64x2_shr_u(v2, 32))
  let mn_142 = @simd.i32x4_min_s(p_141, v2)
  let mx_143 = @simd.i32x4_max_s(p_141, v2)
  v2 = @simd.v128_bitselect(mn_142, mx_143, mask_merge2)
  let p_144 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  let mn_145 = @simd.i32x4_min_s(p_144, v3)
  let mx_146 = @simd.i32x4_max_s(p_144, v3)
  v3 = @simd.v128_bitselect(mn_145, mx_146, mask_merge2)
  let p_147 = @simd.v128_or_(@simd.i64x2_shl(v4, 32), @simd.i64x2_shr_u(v4, 32))
  let mn_148 = @simd.i32x4_min_s(p_147, v4)
  let mx_149 = @simd.i32x4_max_s(p_147, v4)
  v4 = @simd.v128_bitselect(mn_148, mx_149, mask_merge2)
  let p_150 = @simd.v128_or_(@simd.i64x2_shl(v5, 32), @simd.i64x2_shr_u(v5, 32))
  let mn_151 = @simd.i32x4_min_s(p_150, v5)
  let mx_152 = @simd.i32x4_max_s(p_150, v5)
  v5 = @simd.v128_bitselect(mn_151, mx_152, mask_merge2)
  let p_153 = @simd.v128_or_(@simd.i64x2_shl(v6, 32), @simd.i64x2_shr_u(v6, 32))
  let mn_154 = @simd.i32x4_min_s(p_153, v6)
  let mx_155 = @simd.i32x4_max_s(p_153, v6)
  v6 = @simd.v128_bitselect(mn_154, mx_155, mask_merge2)
  let p_156 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  let mn_157 = @simd.i32x4_min_s(p_156, v7)
  let mx_158 = @simd.i32x4_max_s(p_156, v7)
  v7 = @simd.v128_bitselect(mn_157, mx_158, mask_merge2)
  data.unsafe_set(off + 0, v128_low_u64(v0).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 1,
    (v128_low_u64(v0) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 2, v128_high_u64(v0).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 3,
    (v128_high_u64(v0) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 4, v128_low_u64(v1).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 5,
    (v128_low_u64(v1) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 6, v128_high_u64(v1).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 7,
    (v128_high_u64(v1) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 8, v128_low_u64(v2).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 9,
    (v128_low_u64(v2) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 10, v128_high_u64(v2).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 11,
    (v128_high_u64(v2) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 12, v128_low_u64(v3).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 13,
    (v128_low_u64(v3) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 14, v128_high_u64(v3).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 15,
    (v128_high_u64(v3) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 16, v128_low_u64(v4).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 17,
    (v128_low_u64(v4) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 18, v128_high_u64(v4).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 19,
    (v128_high_u64(v4) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 20, v128_low_u64(v5).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 21,
    (v128_low_u64(v5) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 22, v128_high_u64(v5).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 23,
    (v128_high_u64(v5) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 24, v128_low_u64(v6).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 25,
    (v128_low_u64(v6) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 26, v128_high_u64(v6).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 27,
    (v128_high_u64(v6) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 28, v128_low_u64(v7).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 29,
    (v128_low_u64(v7) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 30, v128_high_u64(v7).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 31,
    (v128_high_u64(v7) >> 32).to_uint().reinterpret_as_int(),
  )
}

///|
/// Sorts `32` contiguous elements in `UInt32` ascending order starting at
/// index `off` in place using a straight-line `32`-element network adapted
/// from upstream `sort_vectors` (`numVecs = 8`, `numlanes = 4`: initial
/// column schedule from `optimal_sort_8` followed by `merge_n_vec` from
/// `xss-network-qsort.hpp`). Caller guarantees `0 <= off` and
/// `off + 32 <= data.length()`.
/// XORs sign bit `0x80000000` on vector load and store so signed `i32x4`
/// comparisons order unsigned `UInt32` magnitudes exactly.
fn net_u32_b32(data : Array[UInt32], off : Int32) -> Unit {
  let mask_merge2 = @simd.i32x4_const(0xFFFFFFFFU, 0U, 0xFFFFFFFFU, 0U)
  let mask_merge4 = @simd.i32x4_const(0xFFFFFFFFU, 0xFFFFFFFFU, 0U, 0U)
  let sign_flip = @simd.i32x4_splat(0x80000000U)
  let mut v0 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 0).to_uint64() |
      (data.unsafe_get(off + 1).to_uint64() << 32),
      data.unsafe_get(off + 2).to_uint64() |
      (data.unsafe_get(off + 3).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v1 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 4).to_uint64() |
      (data.unsafe_get(off + 5).to_uint64() << 32),
      data.unsafe_get(off + 6).to_uint64() |
      (data.unsafe_get(off + 7).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v2 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 8).to_uint64() |
      (data.unsafe_get(off + 9).to_uint64() << 32),
      data.unsafe_get(off + 10).to_uint64() |
      (data.unsafe_get(off + 11).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v3 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 12).to_uint64() |
      (data.unsafe_get(off + 13).to_uint64() << 32),
      data.unsafe_get(off + 14).to_uint64() |
      (data.unsafe_get(off + 15).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v4 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 16).to_uint64() |
      (data.unsafe_get(off + 17).to_uint64() << 32),
      data.unsafe_get(off + 18).to_uint64() |
      (data.unsafe_get(off + 19).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v5 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 20).to_uint64() |
      (data.unsafe_get(off + 21).to_uint64() << 32),
      data.unsafe_get(off + 22).to_uint64() |
      (data.unsafe_get(off + 23).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v6 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 24).to_uint64() |
      (data.unsafe_get(off + 25).to_uint64() << 32),
      data.unsafe_get(off + 26).to_uint64() |
      (data.unsafe_get(off + 27).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v7 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 28).to_uint64() |
      (data.unsafe_get(off + 29).to_uint64() << 32),
      data.unsafe_get(off + 30).to_uint64() |
      (data.unsafe_get(off + 31).to_uint64() << 32),
    ),
    sign_flip,
  )
  let lo_1 = @simd.i32x4_min_s(v0, v2)
  let hi_2 = @simd.i32x4_max_s(v0, v2)
  v0 = lo_1
  v2 = hi_2
  let lo_3 = @simd.i32x4_min_s(v1, v3)
  let hi_4 = @simd.i32x4_max_s(v1, v3)
  v1 = lo_3
  v3 = hi_4
  let lo_5 = @simd.i32x4_min_s(v4, v6)
  let hi_6 = @simd.i32x4_max_s(v4, v6)
  v4 = lo_5
  v6 = hi_6
  let lo_7 = @simd.i32x4_min_s(v5, v7)
  let hi_8 = @simd.i32x4_max_s(v5, v7)
  v5 = lo_7
  v7 = hi_8
  let lo_9 = @simd.i32x4_min_s(v0, v4)
  let hi_10 = @simd.i32x4_max_s(v0, v4)
  v0 = lo_9
  v4 = hi_10
  let lo_11 = @simd.i32x4_min_s(v1, v5)
  let hi_12 = @simd.i32x4_max_s(v1, v5)
  v1 = lo_11
  v5 = hi_12
  let lo_13 = @simd.i32x4_min_s(v2, v6)
  let hi_14 = @simd.i32x4_max_s(v2, v6)
  v2 = lo_13
  v6 = hi_14
  let lo_15 = @simd.i32x4_min_s(v3, v7)
  let hi_16 = @simd.i32x4_max_s(v3, v7)
  v3 = lo_15
  v7 = hi_16
  let lo_17 = @simd.i32x4_min_s(v0, v1)
  let hi_18 = @simd.i32x4_max_s(v0, v1)
  v0 = lo_17
  v1 = hi_18
  let lo_19 = @simd.i32x4_min_s(v2, v3)
  let hi_20 = @simd.i32x4_max_s(v2, v3)
  v2 = lo_19
  v3 = hi_20
  let lo_21 = @simd.i32x4_min_s(v4, v5)
  let hi_22 = @simd.i32x4_max_s(v4, v5)
  v4 = lo_21
  v5 = hi_22
  let lo_23 = @simd.i32x4_min_s(v6, v7)
  let hi_24 = @simd.i32x4_max_s(v6, v7)
  v6 = lo_23
  v7 = hi_24
  let lo_25 = @simd.i32x4_min_s(v2, v4)
  let hi_26 = @simd.i32x4_max_s(v2, v4)
  v2 = lo_25
  v4 = hi_26
  let lo_27 = @simd.i32x4_min_s(v3, v5)
  let hi_28 = @simd.i32x4_max_s(v3, v5)
  v3 = lo_27
  v5 = hi_28
  let lo_29 = @simd.i32x4_min_s(v1, v4)
  let hi_30 = @simd.i32x4_max_s(v1, v4)
  v1 = lo_29
  v4 = hi_30
  let lo_31 = @simd.i32x4_min_s(v3, v6)
  let hi_32 = @simd.i32x4_max_s(v3, v6)
  v3 = lo_31
  v6 = hi_32
  let lo_33 = @simd.i32x4_min_s(v1, v2)
  let hi_34 = @simd.i32x4_max_s(v1, v2)
  v1 = lo_33
  v2 = hi_34
  let lo_35 = @simd.i32x4_min_s(v3, v4)
  let hi_36 = @simd.i32x4_max_s(v3, v4)
  v3 = lo_35
  v4 = hi_36
  let lo_37 = @simd.i32x4_min_s(v5, v6)
  let hi_38 = @simd.i32x4_max_s(v5, v6)
  v5 = lo_37
  v6 = hi_38
  let p_4 = @simd.v128_or_(@simd.i64x2_shl(v4, 32), @simd.i64x2_shr_u(v4, 32))
  v4 = p_4
  let p_5 = @simd.v128_or_(@simd.i64x2_shl(v5, 32), @simd.i64x2_shr_u(v5, 32))
  v5 = p_5
  let p_6 = @simd.v128_or_(@simd.i64x2_shl(v6, 32), @simd.i64x2_shr_u(v6, 32))
  v6 = p_6
  let p_7 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  v7 = p_7
  let lo_39 = @simd.i32x4_min_s(v0, v7)
  let hi_40 = @simd.i32x4_max_s(v0, v7)
  v0 = lo_39
  v7 = hi_40
  let lo_41 = @simd.i32x4_min_s(v1, v6)
  let hi_42 = @simd.i32x4_max_s(v1, v6)
  v1 = lo_41
  v6 = hi_42
  let lo_43 = @simd.i32x4_min_s(v2, v5)
  let hi_44 = @simd.i32x4_max_s(v2, v5)
  v2 = lo_43
  v5 = hi_44
  let lo_45 = @simd.i32x4_min_s(v3, v4)
  let hi_46 = @simd.i32x4_max_s(v3, v4)
  v3 = lo_45
  v4 = hi_46
  let p_2 = @simd.v128_or_(@simd.i64x2_shl(v2, 32), @simd.i64x2_shr_u(v2, 32))
  v2 = p_2
  let p_3 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  v3 = p_3
  let lo_47 = @simd.i32x4_min_s(v0, v3)
  let hi_48 = @simd.i32x4_max_s(v0, v3)
  v0 = lo_47
  v3 = hi_48
  let lo_49 = @simd.i32x4_min_s(v1, v2)
  let hi_50 = @simd.i32x4_max_s(v1, v2)
  v1 = lo_49
  v2 = hi_50
  let p_1 = @simd.v128_or_(@simd.i64x2_shl(v1, 32), @simd.i64x2_shr_u(v1, 32))
  v1 = p_1
  let lo_51 = @simd.i32x4_min_s(v0, v1)
  let hi_52 = @simd.i32x4_max_s(v0, v1)
  v0 = lo_51
  v1 = hi_52
  let p_3 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  v3 = p_3
  let lo_53 = @simd.i32x4_min_s(v2, v3)
  let hi_54 = @simd.i32x4_max_s(v2, v3)
  v2 = lo_53
  v3 = hi_54
  let p_6 = @simd.v128_or_(@simd.i64x2_shl(v6, 32), @simd.i64x2_shr_u(v6, 32))
  v6 = p_6
  let p_7 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  v7 = p_7
  let lo_55 = @simd.i32x4_min_s(v4, v7)
  let hi_56 = @simd.i32x4_max_s(v4, v7)
  v4 = lo_55
  v7 = hi_56
  let lo_57 = @simd.i32x4_min_s(v5, v6)
  let hi_58 = @simd.i32x4_max_s(v5, v6)
  v5 = lo_57
  v6 = hi_58
  let p_5 = @simd.v128_or_(@simd.i64x2_shl(v5, 32), @simd.i64x2_shr_u(v5, 32))
  v5 = p_5
  let lo_59 = @simd.i32x4_min_s(v4, v5)
  let hi_60 = @simd.i32x4_max_s(v4, v5)
  v4 = lo_59
  v5 = hi_60
  let p_7 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  v7 = p_7
  let lo_61 = @simd.i32x4_min_s(v6, v7)
  let hi_62 = @simd.i32x4_max_s(v6, v7)
  v6 = lo_61
  v7 = hi_62
  let p_63 = @simd.v128_or_(@simd.i64x2_shl(v0, 32), @simd.i64x2_shr_u(v0, 32))
  let mn_64 = @simd.i32x4_min_s(p_63, v0)
  let mx_65 = @simd.i32x4_max_s(p_63, v0)
  v0 = @simd.v128_bitselect(mn_64, mx_65, mask_merge2)
  let p_66 = @simd.v128_or_(@simd.i64x2_shl(v1, 32), @simd.i64x2_shr_u(v1, 32))
  let mn_67 = @simd.i32x4_min_s(p_66, v1)
  let mx_68 = @simd.i32x4_max_s(p_66, v1)
  v1 = @simd.v128_bitselect(mn_67, mx_68, mask_merge2)
  let p_69 = @simd.v128_or_(@simd.i64x2_shl(v2, 32), @simd.i64x2_shr_u(v2, 32))
  let mn_70 = @simd.i32x4_min_s(p_69, v2)
  let mx_71 = @simd.i32x4_max_s(p_69, v2)
  v2 = @simd.v128_bitselect(mn_70, mx_71, mask_merge2)
  let p_72 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  let mn_73 = @simd.i32x4_min_s(p_72, v3)
  let mx_74 = @simd.i32x4_max_s(p_72, v3)
  v3 = @simd.v128_bitselect(mn_73, mx_74, mask_merge2)
  let p_75 = @simd.v128_or_(@simd.i64x2_shl(v4, 32), @simd.i64x2_shr_u(v4, 32))
  let mn_76 = @simd.i32x4_min_s(p_75, v4)
  let mx_77 = @simd.i32x4_max_s(p_75, v4)
  v4 = @simd.v128_bitselect(mn_76, mx_77, mask_merge2)
  let p_78 = @simd.v128_or_(@simd.i64x2_shl(v5, 32), @simd.i64x2_shr_u(v5, 32))
  let mn_79 = @simd.i32x4_min_s(p_78, v5)
  let mx_80 = @simd.i32x4_max_s(p_78, v5)
  v5 = @simd.v128_bitselect(mn_79, mx_80, mask_merge2)
  let p_81 = @simd.v128_or_(@simd.i64x2_shl(v6, 32), @simd.i64x2_shr_u(v6, 32))
  let mn_82 = @simd.i32x4_min_s(p_81, v6)
  let mx_83 = @simd.i32x4_max_s(p_81, v6)
  v6 = @simd.v128_bitselect(mn_82, mx_83, mask_merge2)
  let p_84 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  let mn_85 = @simd.i32x4_min_s(p_84, v7)
  let mx_86 = @simd.i32x4_max_s(p_84, v7)
  v7 = @simd.v128_bitselect(mn_85, mx_86, mask_merge2)
  let p_4 = v128_from_u64(
    (v128_high_u64(v4) >> 32) | (v128_high_u64(v4) << 32),
    (v128_low_u64(v4) >> 32) | (v128_low_u64(v4) << 32),
  )
  v4 = p_4
  let p_5 = v128_from_u64(
    (v128_high_u64(v5) >> 32) | (v128_high_u64(v5) << 32),
    (v128_low_u64(v5) >> 32) | (v128_low_u64(v5) << 32),
  )
  v5 = p_5
  let p_6 = v128_from_u64(
    (v128_high_u64(v6) >> 32) | (v128_high_u64(v6) << 32),
    (v128_low_u64(v6) >> 32) | (v128_low_u64(v6) << 32),
  )
  v6 = p_6
  let p_7 = v128_from_u64(
    (v128_high_u64(v7) >> 32) | (v128_high_u64(v7) << 32),
    (v128_low_u64(v7) >> 32) | (v128_low_u64(v7) << 32),
  )
  v7 = p_7
  let lo_87 = @simd.i32x4_min_s(v0, v7)
  let hi_88 = @simd.i32x4_max_s(v0, v7)
  v0 = lo_87
  v7 = hi_88
  let lo_89 = @simd.i32x4_min_s(v1, v6)
  let hi_90 = @simd.i32x4_max_s(v1, v6)
  v1 = lo_89
  v6 = hi_90
  let lo_91 = @simd.i32x4_min_s(v2, v5)
  let hi_92 = @simd.i32x4_max_s(v2, v5)
  v2 = lo_91
  v5 = hi_92
  let lo_93 = @simd.i32x4_min_s(v3, v4)
  let hi_94 = @simd.i32x4_max_s(v3, v4)
  v3 = lo_93
  v4 = hi_94
  let p_2 = v128_from_u64(
    (v128_high_u64(v2) >> 32) | (v128_high_u64(v2) << 32),
    (v128_low_u64(v2) >> 32) | (v128_low_u64(v2) << 32),
  )
  v2 = p_2
  let p_3 = v128_from_u64(
    (v128_high_u64(v3) >> 32) | (v128_high_u64(v3) << 32),
    (v128_low_u64(v3) >> 32) | (v128_low_u64(v3) << 32),
  )
  v3 = p_3
  let lo_95 = @simd.i32x4_min_s(v0, v3)
  let hi_96 = @simd.i32x4_max_s(v0, v3)
  v0 = lo_95
  v3 = hi_96
  let lo_97 = @simd.i32x4_min_s(v1, v2)
  let hi_98 = @simd.i32x4_max_s(v1, v2)
  v1 = lo_97
  v2 = hi_98
  let p_1 = v128_from_u64(
    (v128_high_u64(v1) >> 32) | (v128_high_u64(v1) << 32),
    (v128_low_u64(v1) >> 32) | (v128_low_u64(v1) << 32),
  )
  v1 = p_1
  let lo_99 = @simd.i32x4_min_s(v0, v1)
  let hi_100 = @simd.i32x4_max_s(v0, v1)
  v0 = lo_99
  v1 = hi_100
  let p_3 = v128_from_u64(
    (v128_high_u64(v3) >> 32) | (v128_high_u64(v3) << 32),
    (v128_low_u64(v3) >> 32) | (v128_low_u64(v3) << 32),
  )
  v3 = p_3
  let lo_101 = @simd.i32x4_min_s(v2, v3)
  let hi_102 = @simd.i32x4_max_s(v2, v3)
  v2 = lo_101
  v3 = hi_102
  let p_6 = v128_from_u64(
    (v128_high_u64(v6) >> 32) | (v128_high_u64(v6) << 32),
    (v128_low_u64(v6) >> 32) | (v128_low_u64(v6) << 32),
  )
  v6 = p_6
  let p_7 = v128_from_u64(
    (v128_high_u64(v7) >> 32) | (v128_high_u64(v7) << 32),
    (v128_low_u64(v7) >> 32) | (v128_low_u64(v7) << 32),
  )
  v7 = p_7
  let lo_103 = @simd.i32x4_min_s(v4, v7)
  let hi_104 = @simd.i32x4_max_s(v4, v7)
  v4 = lo_103
  v7 = hi_104
  let lo_105 = @simd.i32x4_min_s(v5, v6)
  let hi_106 = @simd.i32x4_max_s(v5, v6)
  v5 = lo_105
  v6 = hi_106
  let p_5 = v128_from_u64(
    (v128_high_u64(v5) >> 32) | (v128_high_u64(v5) << 32),
    (v128_low_u64(v5) >> 32) | (v128_low_u64(v5) << 32),
  )
  v5 = p_5
  let lo_107 = @simd.i32x4_min_s(v4, v5)
  let hi_108 = @simd.i32x4_max_s(v4, v5)
  v4 = lo_107
  v5 = hi_108
  let p_7 = v128_from_u64(
    (v128_high_u64(v7) >> 32) | (v128_high_u64(v7) << 32),
    (v128_low_u64(v7) >> 32) | (v128_low_u64(v7) << 32),
  )
  v7 = p_7
  let lo_109 = @simd.i32x4_min_s(v6, v7)
  let hi_110 = @simd.i32x4_max_s(v6, v7)
  v6 = lo_109
  v7 = hi_110
  let p_111 = v128_from_u64(
    (v128_high_u64(v0) >> 32) | (v128_high_u64(v0) << 32),
    (v128_low_u64(v0) >> 32) | (v128_low_u64(v0) << 32),
  )
  let mn_112 = @simd.i32x4_min_s(p_111, v0)
  let mx_113 = @simd.i32x4_max_s(p_111, v0)
  v0 = @simd.v128_bitselect(mn_112, mx_113, mask_merge4)
  let p_114 = v128_from_u64(
    (v128_high_u64(v1) >> 32) | (v128_high_u64(v1) << 32),
    (v128_low_u64(v1) >> 32) | (v128_low_u64(v1) << 32),
  )
  let mn_115 = @simd.i32x4_min_s(p_114, v1)
  let mx_116 = @simd.i32x4_max_s(p_114, v1)
  v1 = @simd.v128_bitselect(mn_115, mx_116, mask_merge4)
  let p_117 = v128_from_u64(
    (v128_high_u64(v2) >> 32) | (v128_high_u64(v2) << 32),
    (v128_low_u64(v2) >> 32) | (v128_low_u64(v2) << 32),
  )
  let mn_118 = @simd.i32x4_min_s(p_117, v2)
  let mx_119 = @simd.i32x4_max_s(p_117, v2)
  v2 = @simd.v128_bitselect(mn_118, mx_119, mask_merge4)
  let p_120 = v128_from_u64(
    (v128_high_u64(v3) >> 32) | (v128_high_u64(v3) << 32),
    (v128_low_u64(v3) >> 32) | (v128_low_u64(v3) << 32),
  )
  let mn_121 = @simd.i32x4_min_s(p_120, v3)
  let mx_122 = @simd.i32x4_max_s(p_120, v3)
  v3 = @simd.v128_bitselect(mn_121, mx_122, mask_merge4)
  let p_123 = v128_from_u64(
    (v128_high_u64(v4) >> 32) | (v128_high_u64(v4) << 32),
    (v128_low_u64(v4) >> 32) | (v128_low_u64(v4) << 32),
  )
  let mn_124 = @simd.i32x4_min_s(p_123, v4)
  let mx_125 = @simd.i32x4_max_s(p_123, v4)
  v4 = @simd.v128_bitselect(mn_124, mx_125, mask_merge4)
  let p_126 = v128_from_u64(
    (v128_high_u64(v5) >> 32) | (v128_high_u64(v5) << 32),
    (v128_low_u64(v5) >> 32) | (v128_low_u64(v5) << 32),
  )
  let mn_127 = @simd.i32x4_min_s(p_126, v5)
  let mx_128 = @simd.i32x4_max_s(p_126, v5)
  v5 = @simd.v128_bitselect(mn_127, mx_128, mask_merge4)
  let p_129 = v128_from_u64(
    (v128_high_u64(v6) >> 32) | (v128_high_u64(v6) << 32),
    (v128_low_u64(v6) >> 32) | (v128_low_u64(v6) << 32),
  )
  let mn_130 = @simd.i32x4_min_s(p_129, v6)
  let mx_131 = @simd.i32x4_max_s(p_129, v6)
  v6 = @simd.v128_bitselect(mn_130, mx_131, mask_merge4)
  let p_132 = v128_from_u64(
    (v128_high_u64(v7) >> 32) | (v128_high_u64(v7) << 32),
    (v128_low_u64(v7) >> 32) | (v128_low_u64(v7) << 32),
  )
  let mn_133 = @simd.i32x4_min_s(p_132, v7)
  let mx_134 = @simd.i32x4_max_s(p_132, v7)
  v7 = @simd.v128_bitselect(mn_133, mx_134, mask_merge4)
  let p_135 = @simd.v128_or_(@simd.i64x2_shl(v0, 32), @simd.i64x2_shr_u(v0, 32))
  let mn_136 = @simd.i32x4_min_s(p_135, v0)
  let mx_137 = @simd.i32x4_max_s(p_135, v0)
  v0 = @simd.v128_bitselect(mn_136, mx_137, mask_merge2)
  let p_138 = @simd.v128_or_(@simd.i64x2_shl(v1, 32), @simd.i64x2_shr_u(v1, 32))
  let mn_139 = @simd.i32x4_min_s(p_138, v1)
  let mx_140 = @simd.i32x4_max_s(p_138, v1)
  v1 = @simd.v128_bitselect(mn_139, mx_140, mask_merge2)
  let p_141 = @simd.v128_or_(@simd.i64x2_shl(v2, 32), @simd.i64x2_shr_u(v2, 32))
  let mn_142 = @simd.i32x4_min_s(p_141, v2)
  let mx_143 = @simd.i32x4_max_s(p_141, v2)
  v2 = @simd.v128_bitselect(mn_142, mx_143, mask_merge2)
  let p_144 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  let mn_145 = @simd.i32x4_min_s(p_144, v3)
  let mx_146 = @simd.i32x4_max_s(p_144, v3)
  v3 = @simd.v128_bitselect(mn_145, mx_146, mask_merge2)
  let p_147 = @simd.v128_or_(@simd.i64x2_shl(v4, 32), @simd.i64x2_shr_u(v4, 32))
  let mn_148 = @simd.i32x4_min_s(p_147, v4)
  let mx_149 = @simd.i32x4_max_s(p_147, v4)
  v4 = @simd.v128_bitselect(mn_148, mx_149, mask_merge2)
  let p_150 = @simd.v128_or_(@simd.i64x2_shl(v5, 32), @simd.i64x2_shr_u(v5, 32))
  let mn_151 = @simd.i32x4_min_s(p_150, v5)
  let mx_152 = @simd.i32x4_max_s(p_150, v5)
  v5 = @simd.v128_bitselect(mn_151, mx_152, mask_merge2)
  let p_153 = @simd.v128_or_(@simd.i64x2_shl(v6, 32), @simd.i64x2_shr_u(v6, 32))
  let mn_154 = @simd.i32x4_min_s(p_153, v6)
  let mx_155 = @simd.i32x4_max_s(p_153, v6)
  v6 = @simd.v128_bitselect(mn_154, mx_155, mask_merge2)
  let p_156 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  let mn_157 = @simd.i32x4_min_s(p_156, v7)
  let mx_158 = @simd.i32x4_max_s(p_156, v7)
  v7 = @simd.v128_bitselect(mn_157, mx_158, mask_merge2)
  let s0 = @simd.v128_xor(v0, sign_flip)
  data.unsafe_set(off + 0, v128_low_u64(s0).to_uint())
  data.unsafe_set(off + 1, (v128_low_u64(s0) >> 32).to_uint())
  data.unsafe_set(off + 2, v128_high_u64(s0).to_uint())
  data.unsafe_set(off + 3, (v128_high_u64(s0) >> 32).to_uint())
  let s1 = @simd.v128_xor(v1, sign_flip)
  data.unsafe_set(off + 4, v128_low_u64(s1).to_uint())
  data.unsafe_set(off + 5, (v128_low_u64(s1) >> 32).to_uint())
  data.unsafe_set(off + 6, v128_high_u64(s1).to_uint())
  data.unsafe_set(off + 7, (v128_high_u64(s1) >> 32).to_uint())
  let s2 = @simd.v128_xor(v2, sign_flip)
  data.unsafe_set(off + 8, v128_low_u64(s2).to_uint())
  data.unsafe_set(off + 9, (v128_low_u64(s2) >> 32).to_uint())
  data.unsafe_set(off + 10, v128_high_u64(s2).to_uint())
  data.unsafe_set(off + 11, (v128_high_u64(s2) >> 32).to_uint())
  let s3 = @simd.v128_xor(v3, sign_flip)
  data.unsafe_set(off + 12, v128_low_u64(s3).to_uint())
  data.unsafe_set(off + 13, (v128_low_u64(s3) >> 32).to_uint())
  data.unsafe_set(off + 14, v128_high_u64(s3).to_uint())
  data.unsafe_set(off + 15, (v128_high_u64(s3) >> 32).to_uint())
  let s4 = @simd.v128_xor(v4, sign_flip)
  data.unsafe_set(off + 16, v128_low_u64(s4).to_uint())
  data.unsafe_set(off + 17, (v128_low_u64(s4) >> 32).to_uint())
  data.unsafe_set(off + 18, v128_high_u64(s4).to_uint())
  data.unsafe_set(off + 19, (v128_high_u64(s4) >> 32).to_uint())
  let s5 = @simd.v128_xor(v5, sign_flip)
  data.unsafe_set(off + 20, v128_low_u64(s5).to_uint())
  data.unsafe_set(off + 21, (v128_low_u64(s5) >> 32).to_uint())
  data.unsafe_set(off + 22, v128_high_u64(s5).to_uint())
  data.unsafe_set(off + 23, (v128_high_u64(s5) >> 32).to_uint())
  let s6 = @simd.v128_xor(v6, sign_flip)
  data.unsafe_set(off + 24, v128_low_u64(s6).to_uint())
  data.unsafe_set(off + 25, (v128_low_u64(s6) >> 32).to_uint())
  data.unsafe_set(off + 26, v128_high_u64(s6).to_uint())
  data.unsafe_set(off + 27, (v128_high_u64(s6) >> 32).to_uint())
  let s7 = @simd.v128_xor(v7, sign_flip)
  data.unsafe_set(off + 28, v128_low_u64(s7).to_uint())
  data.unsafe_set(off + 29, (v128_low_u64(s7) >> 32).to_uint())
  data.unsafe_set(off + 30, v128_high_u64(s7).to_uint())
  data.unsafe_set(off + 31, (v128_high_u64(s7) >> 32).to_uint())
}

///|
/// Sorts `64` contiguous elements in `Int32` ascending order starting at
/// index `off` in place using a straight-line `64`-element network adapted
/// from upstream `sort_vectors` (`numVecs = 16`, `numlanes = 4`: initial
/// column schedule from `optimal_sort_16` followed by `merge_n_vec` from
/// `xss-network-qsort.hpp`). Caller guarantees `0 <= off` and
/// `off + 64 <= data.length()`.
fn net_i32_b64(data : Array[Int32], off : Int32) -> Unit {
  let mask_merge2 = @simd.i32x4_const(0xFFFFFFFFU, 0U, 0xFFFFFFFFU, 0U)
  let mask_merge4 = @simd.i32x4_const(0xFFFFFFFFU, 0xFFFFFFFFU, 0U, 0U)
  let mut v0 : V128 = v128_from_u64(
    data.unsafe_get(off + 0).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 1).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 2).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 3).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v1 : V128 = v128_from_u64(
    data.unsafe_get(off + 4).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 5).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 6).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 7).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v2 : V128 = v128_from_u64(
    data.unsafe_get(off + 8).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 9).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 10).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 11).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v3 : V128 = v128_from_u64(
    data.unsafe_get(off + 12).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 13).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 14).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 15).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v4 : V128 = v128_from_u64(
    data.unsafe_get(off + 16).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 17).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 18).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 19).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v5 : V128 = v128_from_u64(
    data.unsafe_get(off + 20).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 21).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 22).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 23).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v6 : V128 = v128_from_u64(
    data.unsafe_get(off + 24).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 25).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 26).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 27).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v7 : V128 = v128_from_u64(
    data.unsafe_get(off + 28).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 29).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 30).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 31).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v8 : V128 = v128_from_u64(
    data.unsafe_get(off + 32).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 33).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 34).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 35).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v9 : V128 = v128_from_u64(
    data.unsafe_get(off + 36).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 37).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 38).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 39).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v10 : V128 = v128_from_u64(
    data.unsafe_get(off + 40).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 41).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 42).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 43).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v11 : V128 = v128_from_u64(
    data.unsafe_get(off + 44).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 45).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 46).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 47).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v12 : V128 = v128_from_u64(
    data.unsafe_get(off + 48).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 49).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 50).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 51).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v13 : V128 = v128_from_u64(
    data.unsafe_get(off + 52).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 53).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 54).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 55).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v14 : V128 = v128_from_u64(
    data.unsafe_get(off + 56).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 57).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 58).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 59).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v15 : V128 = v128_from_u64(
    data.unsafe_get(off + 60).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 61).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 62).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 63).reinterpret_as_uint().to_uint64() << 32),
  )
  let lo_1 = @simd.i32x4_min_s(v0, v13)
  let hi_2 = @simd.i32x4_max_s(v0, v13)
  v0 = lo_1
  v13 = hi_2
  let lo_3 = @simd.i32x4_min_s(v1, v12)
  let hi_4 = @simd.i32x4_max_s(v1, v12)
  v1 = lo_3
  v12 = hi_4
  let lo_5 = @simd.i32x4_min_s(v2, v15)
  let hi_6 = @simd.i32x4_max_s(v2, v15)
  v2 = lo_5
  v15 = hi_6
  let lo_7 = @simd.i32x4_min_s(v3, v14)
  let hi_8 = @simd.i32x4_max_s(v3, v14)
  v3 = lo_7
  v14 = hi_8
  let lo_9 = @simd.i32x4_min_s(v4, v8)
  let hi_10 = @simd.i32x4_max_s(v4, v8)
  v4 = lo_9
  v8 = hi_10
  let lo_11 = @simd.i32x4_min_s(v5, v6)
  let hi_12 = @simd.i32x4_max_s(v5, v6)
  v5 = lo_11
  v6 = hi_12
  let lo_13 = @simd.i32x4_min_s(v7, v11)
  let hi_14 = @simd.i32x4_max_s(v7, v11)
  v7 = lo_13
  v11 = hi_14
  let lo_15 = @simd.i32x4_min_s(v9, v10)
  let hi_16 = @simd.i32x4_max_s(v9, v10)
  v9 = lo_15
  v10 = hi_16
  let lo_17 = @simd.i32x4_min_s(v0, v5)
  let hi_18 = @simd.i32x4_max_s(v0, v5)
  v0 = lo_17
  v5 = hi_18
  let lo_19 = @simd.i32x4_min_s(v1, v7)
  let hi_20 = @simd.i32x4_max_s(v1, v7)
  v1 = lo_19
  v7 = hi_20
  let lo_21 = @simd.i32x4_min_s(v2, v9)
  let hi_22 = @simd.i32x4_max_s(v2, v9)
  v2 = lo_21
  v9 = hi_22
  let lo_23 = @simd.i32x4_min_s(v3, v4)
  let hi_24 = @simd.i32x4_max_s(v3, v4)
  v3 = lo_23
  v4 = hi_24
  let lo_25 = @simd.i32x4_min_s(v6, v13)
  let hi_26 = @simd.i32x4_max_s(v6, v13)
  v6 = lo_25
  v13 = hi_26
  let lo_27 = @simd.i32x4_min_s(v8, v14)
  let hi_28 = @simd.i32x4_max_s(v8, v14)
  v8 = lo_27
  v14 = hi_28
  let lo_29 = @simd.i32x4_min_s(v10, v15)
  let hi_30 = @simd.i32x4_max_s(v10, v15)
  v10 = lo_29
  v15 = hi_30
  let lo_31 = @simd.i32x4_min_s(v11, v12)
  let hi_32 = @simd.i32x4_max_s(v11, v12)
  v11 = lo_31
  v12 = hi_32
  let lo_33 = @simd.i32x4_min_s(v0, v1)
  let hi_34 = @simd.i32x4_max_s(v0, v1)
  v0 = lo_33
  v1 = hi_34
  let lo_35 = @simd.i32x4_min_s(v2, v3)
  let hi_36 = @simd.i32x4_max_s(v2, v3)
  v2 = lo_35
  v3 = hi_36
  let lo_37 = @simd.i32x4_min_s(v4, v5)
  let hi_38 = @simd.i32x4_max_s(v4, v5)
  v4 = lo_37
  v5 = hi_38
  let lo_39 = @simd.i32x4_min_s(v6, v8)
  let hi_40 = @simd.i32x4_max_s(v6, v8)
  v6 = lo_39
  v8 = hi_40
  let lo_41 = @simd.i32x4_min_s(v7, v9)
  let hi_42 = @simd.i32x4_max_s(v7, v9)
  v7 = lo_41
  v9 = hi_42
  let lo_43 = @simd.i32x4_min_s(v10, v11)
  let hi_44 = @simd.i32x4_max_s(v10, v11)
  v10 = lo_43
  v11 = hi_44
  let lo_45 = @simd.i32x4_min_s(v12, v13)
  let hi_46 = @simd.i32x4_max_s(v12, v13)
  v12 = lo_45
  v13 = hi_46
  let lo_47 = @simd.i32x4_min_s(v14, v15)
  let hi_48 = @simd.i32x4_max_s(v14, v15)
  v14 = lo_47
  v15 = hi_48
  let lo_49 = @simd.i32x4_min_s(v0, v2)
  let hi_50 = @simd.i32x4_max_s(v0, v2)
  v0 = lo_49
  v2 = hi_50
  let lo_51 = @simd.i32x4_min_s(v1, v3)
  let hi_52 = @simd.i32x4_max_s(v1, v3)
  v1 = lo_51
  v3 = hi_52
  let lo_53 = @simd.i32x4_min_s(v4, v10)
  let hi_54 = @simd.i32x4_max_s(v4, v10)
  v4 = lo_53
  v10 = hi_54
  let lo_55 = @simd.i32x4_min_s(v5, v11)
  let hi_56 = @simd.i32x4_max_s(v5, v11)
  v5 = lo_55
  v11 = hi_56
  let lo_57 = @simd.i32x4_min_s(v6, v7)
  let hi_58 = @simd.i32x4_max_s(v6, v7)
  v6 = lo_57
  v7 = hi_58
  let lo_59 = @simd.i32x4_min_s(v8, v9)
  let hi_60 = @simd.i32x4_max_s(v8, v9)
  v8 = lo_59
  v9 = hi_60
  let lo_61 = @simd.i32x4_min_s(v12, v14)
  let hi_62 = @simd.i32x4_max_s(v12, v14)
  v12 = lo_61
  v14 = hi_62
  let lo_63 = @simd.i32x4_min_s(v13, v15)
  let hi_64 = @simd.i32x4_max_s(v13, v15)
  v13 = lo_63
  v15 = hi_64
  let lo_65 = @simd.i32x4_min_s(v1, v2)
  let hi_66 = @simd.i32x4_max_s(v1, v2)
  v1 = lo_65
  v2 = hi_66
  let lo_67 = @simd.i32x4_min_s(v3, v12)
  let hi_68 = @simd.i32x4_max_s(v3, v12)
  v3 = lo_67
  v12 = hi_68
  let lo_69 = @simd.i32x4_min_s(v4, v6)
  let hi_70 = @simd.i32x4_max_s(v4, v6)
  v4 = lo_69
  v6 = hi_70
  let lo_71 = @simd.i32x4_min_s(v5, v7)
  let hi_72 = @simd.i32x4_max_s(v5, v7)
  v5 = lo_71
  v7 = hi_72
  let lo_73 = @simd.i32x4_min_s(v8, v10)
  let hi_74 = @simd.i32x4_max_s(v8, v10)
  v8 = lo_73
  v10 = hi_74
  let lo_75 = @simd.i32x4_min_s(v9, v11)
  let hi_76 = @simd.i32x4_max_s(v9, v11)
  v9 = lo_75
  v11 = hi_76
  let lo_77 = @simd.i32x4_min_s(v13, v14)
  let hi_78 = @simd.i32x4_max_s(v13, v14)
  v13 = lo_77
  v14 = hi_78
  let lo_79 = @simd.i32x4_min_s(v1, v4)
  let hi_80 = @simd.i32x4_max_s(v1, v4)
  v1 = lo_79
  v4 = hi_80
  let lo_81 = @simd.i32x4_min_s(v2, v6)
  let hi_82 = @simd.i32x4_max_s(v2, v6)
  v2 = lo_81
  v6 = hi_82
  let lo_83 = @simd.i32x4_min_s(v5, v8)
  let hi_84 = @simd.i32x4_max_s(v5, v8)
  v5 = lo_83
  v8 = hi_84
  let lo_85 = @simd.i32x4_min_s(v7, v10)
  let hi_86 = @simd.i32x4_max_s(v7, v10)
  v7 = lo_85
  v10 = hi_86
  let lo_87 = @simd.i32x4_min_s(v9, v13)
  let hi_88 = @simd.i32x4_max_s(v9, v13)
  v9 = lo_87
  v13 = hi_88
  let lo_89 = @simd.i32x4_min_s(v11, v14)
  let hi_90 = @simd.i32x4_max_s(v11, v14)
  v11 = lo_89
  v14 = hi_90
  let lo_91 = @simd.i32x4_min_s(v2, v4)
  let hi_92 = @simd.i32x4_max_s(v2, v4)
  v2 = lo_91
  v4 = hi_92
  let lo_93 = @simd.i32x4_min_s(v3, v6)
  let hi_94 = @simd.i32x4_max_s(v3, v6)
  v3 = lo_93
  v6 = hi_94
  let lo_95 = @simd.i32x4_min_s(v9, v12)
  let hi_96 = @simd.i32x4_max_s(v9, v12)
  v9 = lo_95
  v12 = hi_96
  let lo_97 = @simd.i32x4_min_s(v11, v13)
  let hi_98 = @simd.i32x4_max_s(v11, v13)
  v11 = lo_97
  v13 = hi_98
  let lo_99 = @simd.i32x4_min_s(v3, v5)
  let hi_100 = @simd.i32x4_max_s(v3, v5)
  v3 = lo_99
  v5 = hi_100
  let lo_101 = @simd.i32x4_min_s(v6, v8)
  let hi_102 = @simd.i32x4_max_s(v6, v8)
  v6 = lo_101
  v8 = hi_102
  let lo_103 = @simd.i32x4_min_s(v7, v9)
  let hi_104 = @simd.i32x4_max_s(v7, v9)
  v7 = lo_103
  v9 = hi_104
  let lo_105 = @simd.i32x4_min_s(v10, v12)
  let hi_106 = @simd.i32x4_max_s(v10, v12)
  v10 = lo_105
  v12 = hi_106
  let lo_107 = @simd.i32x4_min_s(v3, v4)
  let hi_108 = @simd.i32x4_max_s(v3, v4)
  v3 = lo_107
  v4 = hi_108
  let lo_109 = @simd.i32x4_min_s(v5, v6)
  let hi_110 = @simd.i32x4_max_s(v5, v6)
  v5 = lo_109
  v6 = hi_110
  let lo_111 = @simd.i32x4_min_s(v7, v8)
  let hi_112 = @simd.i32x4_max_s(v7, v8)
  v7 = lo_111
  v8 = hi_112
  let lo_113 = @simd.i32x4_min_s(v9, v10)
  let hi_114 = @simd.i32x4_max_s(v9, v10)
  v9 = lo_113
  v10 = hi_114
  let lo_115 = @simd.i32x4_min_s(v11, v12)
  let hi_116 = @simd.i32x4_max_s(v11, v12)
  v11 = lo_115
  v12 = hi_116
  let lo_117 = @simd.i32x4_min_s(v6, v7)
  let hi_118 = @simd.i32x4_max_s(v6, v7)
  v6 = lo_117
  v7 = hi_118
  let lo_119 = @simd.i32x4_min_s(v8, v9)
  let hi_120 = @simd.i32x4_max_s(v8, v9)
  v8 = lo_119
  v9 = hi_120
  let p_8 = @simd.v128_or_(@simd.i64x2_shl(v8, 32), @simd.i64x2_shr_u(v8, 32))
  v8 = p_8
  let p_9 = @simd.v128_or_(@simd.i64x2_shl(v9, 32), @simd.i64x2_shr_u(v9, 32))
  v9 = p_9
  let p_10 = @simd.v128_or_(
    @simd.i64x2_shl(v10, 32),
    @simd.i64x2_shr_u(v10, 32),
  )
  v10 = p_10
  let p_11 = @simd.v128_or_(
    @simd.i64x2_shl(v11, 32),
    @simd.i64x2_shr_u(v11, 32),
  )
  v11 = p_11
  let p_12 = @simd.v128_or_(
    @simd.i64x2_shl(v12, 32),
    @simd.i64x2_shr_u(v12, 32),
  )
  v12 = p_12
  let p_13 = @simd.v128_or_(
    @simd.i64x2_shl(v13, 32),
    @simd.i64x2_shr_u(v13, 32),
  )
  v13 = p_13
  let p_14 = @simd.v128_or_(
    @simd.i64x2_shl(v14, 32),
    @simd.i64x2_shr_u(v14, 32),
  )
  v14 = p_14
  let p_15 = @simd.v128_or_(
    @simd.i64x2_shl(v15, 32),
    @simd.i64x2_shr_u(v15, 32),
  )
  v15 = p_15
  let lo_121 = @simd.i32x4_min_s(v0, v15)
  let hi_122 = @simd.i32x4_max_s(v0, v15)
  v0 = lo_121
  v15 = hi_122
  let lo_123 = @simd.i32x4_min_s(v1, v14)
  let hi_124 = @simd.i32x4_max_s(v1, v14)
  v1 = lo_123
  v14 = hi_124
  let lo_125 = @simd.i32x4_min_s(v2, v13)
  let hi_126 = @simd.i32x4_max_s(v2, v13)
  v2 = lo_125
  v13 = hi_126
  let lo_127 = @simd.i32x4_min_s(v3, v12)
  let hi_128 = @simd.i32x4_max_s(v3, v12)
  v3 = lo_127
  v12 = hi_128
  let lo_129 = @simd.i32x4_min_s(v4, v11)
  let hi_130 = @simd.i32x4_max_s(v4, v11)
  v4 = lo_129
  v11 = hi_130
  let lo_131 = @simd.i32x4_min_s(v5, v10)
  let hi_132 = @simd.i32x4_max_s(v5, v10)
  v5 = lo_131
  v10 = hi_132
  let lo_133 = @simd.i32x4_min_s(v6, v9)
  let hi_134 = @simd.i32x4_max_s(v6, v9)
  v6 = lo_133
  v9 = hi_134
  let lo_135 = @simd.i32x4_min_s(v7, v8)
  let hi_136 = @simd.i32x4_max_s(v7, v8)
  v7 = lo_135
  v8 = hi_136
  let p_4 = @simd.v128_or_(@simd.i64x2_shl(v4, 32), @simd.i64x2_shr_u(v4, 32))
  v4 = p_4
  let p_5 = @simd.v128_or_(@simd.i64x2_shl(v5, 32), @simd.i64x2_shr_u(v5, 32))
  v5 = p_5
  let p_6 = @simd.v128_or_(@simd.i64x2_shl(v6, 32), @simd.i64x2_shr_u(v6, 32))
  v6 = p_6
  let p_7 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  v7 = p_7
  let lo_137 = @simd.i32x4_min_s(v0, v7)
  let hi_138 = @simd.i32x4_max_s(v0, v7)
  v0 = lo_137
  v7 = hi_138
  let lo_139 = @simd.i32x4_min_s(v1, v6)
  let hi_140 = @simd.i32x4_max_s(v1, v6)
  v1 = lo_139
  v6 = hi_140
  let lo_141 = @simd.i32x4_min_s(v2, v5)
  let hi_142 = @simd.i32x4_max_s(v2, v5)
  v2 = lo_141
  v5 = hi_142
  let lo_143 = @simd.i32x4_min_s(v3, v4)
  let hi_144 = @simd.i32x4_max_s(v3, v4)
  v3 = lo_143
  v4 = hi_144
  let p_2 = @simd.v128_or_(@simd.i64x2_shl(v2, 32), @simd.i64x2_shr_u(v2, 32))
  v2 = p_2
  let p_3 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  v3 = p_3
  let lo_145 = @simd.i32x4_min_s(v0, v3)
  let hi_146 = @simd.i32x4_max_s(v0, v3)
  v0 = lo_145
  v3 = hi_146
  let lo_147 = @simd.i32x4_min_s(v1, v2)
  let hi_148 = @simd.i32x4_max_s(v1, v2)
  v1 = lo_147
  v2 = hi_148
  let p_1 = @simd.v128_or_(@simd.i64x2_shl(v1, 32), @simd.i64x2_shr_u(v1, 32))
  v1 = p_1
  let lo_149 = @simd.i32x4_min_s(v0, v1)
  let hi_150 = @simd.i32x4_max_s(v0, v1)
  v0 = lo_149
  v1 = hi_150
  let p_3 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  v3 = p_3
  let lo_151 = @simd.i32x4_min_s(v2, v3)
  let hi_152 = @simd.i32x4_max_s(v2, v3)
  v2 = lo_151
  v3 = hi_152
  let p_6 = @simd.v128_or_(@simd.i64x2_shl(v6, 32), @simd.i64x2_shr_u(v6, 32))
  v6 = p_6
  let p_7 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  v7 = p_7
  let lo_153 = @simd.i32x4_min_s(v4, v7)
  let hi_154 = @simd.i32x4_max_s(v4, v7)
  v4 = lo_153
  v7 = hi_154
  let lo_155 = @simd.i32x4_min_s(v5, v6)
  let hi_156 = @simd.i32x4_max_s(v5, v6)
  v5 = lo_155
  v6 = hi_156
  let p_5 = @simd.v128_or_(@simd.i64x2_shl(v5, 32), @simd.i64x2_shr_u(v5, 32))
  v5 = p_5
  let lo_157 = @simd.i32x4_min_s(v4, v5)
  let hi_158 = @simd.i32x4_max_s(v4, v5)
  v4 = lo_157
  v5 = hi_158
  let p_7 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  v7 = p_7
  let lo_159 = @simd.i32x4_min_s(v6, v7)
  let hi_160 = @simd.i32x4_max_s(v6, v7)
  v6 = lo_159
  v7 = hi_160
  let p_12 = @simd.v128_or_(
    @simd.i64x2_shl(v12, 32),
    @simd.i64x2_shr_u(v12, 32),
  )
  v12 = p_12
  let p_13 = @simd.v128_or_(
    @simd.i64x2_shl(v13, 32),
    @simd.i64x2_shr_u(v13, 32),
  )
  v13 = p_13
  let p_14 = @simd.v128_or_(
    @simd.i64x2_shl(v14, 32),
    @simd.i64x2_shr_u(v14, 32),
  )
  v14 = p_14
  let p_15 = @simd.v128_or_(
    @simd.i64x2_shl(v15, 32),
    @simd.i64x2_shr_u(v15, 32),
  )
  v15 = p_15
  let lo_161 = @simd.i32x4_min_s(v8, v15)
  let hi_162 = @simd.i32x4_max_s(v8, v15)
  v8 = lo_161
  v15 = hi_162
  let lo_163 = @simd.i32x4_min_s(v9, v14)
  let hi_164 = @simd.i32x4_max_s(v9, v14)
  v9 = lo_163
  v14 = hi_164
  let lo_165 = @simd.i32x4_min_s(v10, v13)
  let hi_166 = @simd.i32x4_max_s(v10, v13)
  v10 = lo_165
  v13 = hi_166
  let lo_167 = @simd.i32x4_min_s(v11, v12)
  let hi_168 = @simd.i32x4_max_s(v11, v12)
  v11 = lo_167
  v12 = hi_168
  let p_10 = @simd.v128_or_(
    @simd.i64x2_shl(v10, 32),
    @simd.i64x2_shr_u(v10, 32),
  )
  v10 = p_10
  let p_11 = @simd.v128_or_(
    @simd.i64x2_shl(v11, 32),
    @simd.i64x2_shr_u(v11, 32),
  )
  v11 = p_11
  let lo_169 = @simd.i32x4_min_s(v8, v11)
  let hi_170 = @simd.i32x4_max_s(v8, v11)
  v8 = lo_169
  v11 = hi_170
  let lo_171 = @simd.i32x4_min_s(v9, v10)
  let hi_172 = @simd.i32x4_max_s(v9, v10)
  v9 = lo_171
  v10 = hi_172
  let p_9 = @simd.v128_or_(@simd.i64x2_shl(v9, 32), @simd.i64x2_shr_u(v9, 32))
  v9 = p_9
  let lo_173 = @simd.i32x4_min_s(v8, v9)
  let hi_174 = @simd.i32x4_max_s(v8, v9)
  v8 = lo_173
  v9 = hi_174
  let p_11 = @simd.v128_or_(
    @simd.i64x2_shl(v11, 32),
    @simd.i64x2_shr_u(v11, 32),
  )
  v11 = p_11
  let lo_175 = @simd.i32x4_min_s(v10, v11)
  let hi_176 = @simd.i32x4_max_s(v10, v11)
  v10 = lo_175
  v11 = hi_176
  let p_14 = @simd.v128_or_(
    @simd.i64x2_shl(v14, 32),
    @simd.i64x2_shr_u(v14, 32),
  )
  v14 = p_14
  let p_15 = @simd.v128_or_(
    @simd.i64x2_shl(v15, 32),
    @simd.i64x2_shr_u(v15, 32),
  )
  v15 = p_15
  let lo_177 = @simd.i32x4_min_s(v12, v15)
  let hi_178 = @simd.i32x4_max_s(v12, v15)
  v12 = lo_177
  v15 = hi_178
  let lo_179 = @simd.i32x4_min_s(v13, v14)
  let hi_180 = @simd.i32x4_max_s(v13, v14)
  v13 = lo_179
  v14 = hi_180
  let p_13 = @simd.v128_or_(
    @simd.i64x2_shl(v13, 32),
    @simd.i64x2_shr_u(v13, 32),
  )
  v13 = p_13
  let lo_181 = @simd.i32x4_min_s(v12, v13)
  let hi_182 = @simd.i32x4_max_s(v12, v13)
  v12 = lo_181
  v13 = hi_182
  let p_15 = @simd.v128_or_(
    @simd.i64x2_shl(v15, 32),
    @simd.i64x2_shr_u(v15, 32),
  )
  v15 = p_15
  let lo_183 = @simd.i32x4_min_s(v14, v15)
  let hi_184 = @simd.i32x4_max_s(v14, v15)
  v14 = lo_183
  v15 = hi_184
  let p_185 = @simd.v128_or_(@simd.i64x2_shl(v0, 32), @simd.i64x2_shr_u(v0, 32))
  let mn_186 = @simd.i32x4_min_s(p_185, v0)
  let mx_187 = @simd.i32x4_max_s(p_185, v0)
  v0 = @simd.v128_bitselect(mn_186, mx_187, mask_merge2)
  let p_188 = @simd.v128_or_(@simd.i64x2_shl(v1, 32), @simd.i64x2_shr_u(v1, 32))
  let mn_189 = @simd.i32x4_min_s(p_188, v1)
  let mx_190 = @simd.i32x4_max_s(p_188, v1)
  v1 = @simd.v128_bitselect(mn_189, mx_190, mask_merge2)
  let p_191 = @simd.v128_or_(@simd.i64x2_shl(v2, 32), @simd.i64x2_shr_u(v2, 32))
  let mn_192 = @simd.i32x4_min_s(p_191, v2)
  let mx_193 = @simd.i32x4_max_s(p_191, v2)
  v2 = @simd.v128_bitselect(mn_192, mx_193, mask_merge2)
  let p_194 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  let mn_195 = @simd.i32x4_min_s(p_194, v3)
  let mx_196 = @simd.i32x4_max_s(p_194, v3)
  v3 = @simd.v128_bitselect(mn_195, mx_196, mask_merge2)
  let p_197 = @simd.v128_or_(@simd.i64x2_shl(v4, 32), @simd.i64x2_shr_u(v4, 32))
  let mn_198 = @simd.i32x4_min_s(p_197, v4)
  let mx_199 = @simd.i32x4_max_s(p_197, v4)
  v4 = @simd.v128_bitselect(mn_198, mx_199, mask_merge2)
  let p_200 = @simd.v128_or_(@simd.i64x2_shl(v5, 32), @simd.i64x2_shr_u(v5, 32))
  let mn_201 = @simd.i32x4_min_s(p_200, v5)
  let mx_202 = @simd.i32x4_max_s(p_200, v5)
  v5 = @simd.v128_bitselect(mn_201, mx_202, mask_merge2)
  let p_203 = @simd.v128_or_(@simd.i64x2_shl(v6, 32), @simd.i64x2_shr_u(v6, 32))
  let mn_204 = @simd.i32x4_min_s(p_203, v6)
  let mx_205 = @simd.i32x4_max_s(p_203, v6)
  v6 = @simd.v128_bitselect(mn_204, mx_205, mask_merge2)
  let p_206 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  let mn_207 = @simd.i32x4_min_s(p_206, v7)
  let mx_208 = @simd.i32x4_max_s(p_206, v7)
  v7 = @simd.v128_bitselect(mn_207, mx_208, mask_merge2)
  let p_209 = @simd.v128_or_(@simd.i64x2_shl(v8, 32), @simd.i64x2_shr_u(v8, 32))
  let mn_210 = @simd.i32x4_min_s(p_209, v8)
  let mx_211 = @simd.i32x4_max_s(p_209, v8)
  v8 = @simd.v128_bitselect(mn_210, mx_211, mask_merge2)
  let p_212 = @simd.v128_or_(@simd.i64x2_shl(v9, 32), @simd.i64x2_shr_u(v9, 32))
  let mn_213 = @simd.i32x4_min_s(p_212, v9)
  let mx_214 = @simd.i32x4_max_s(p_212, v9)
  v9 = @simd.v128_bitselect(mn_213, mx_214, mask_merge2)
  let p_215 = @simd.v128_or_(
    @simd.i64x2_shl(v10, 32),
    @simd.i64x2_shr_u(v10, 32),
  )
  let mn_216 = @simd.i32x4_min_s(p_215, v10)
  let mx_217 = @simd.i32x4_max_s(p_215, v10)
  v10 = @simd.v128_bitselect(mn_216, mx_217, mask_merge2)
  let p_218 = @simd.v128_or_(
    @simd.i64x2_shl(v11, 32),
    @simd.i64x2_shr_u(v11, 32),
  )
  let mn_219 = @simd.i32x4_min_s(p_218, v11)
  let mx_220 = @simd.i32x4_max_s(p_218, v11)
  v11 = @simd.v128_bitselect(mn_219, mx_220, mask_merge2)
  let p_221 = @simd.v128_or_(
    @simd.i64x2_shl(v12, 32),
    @simd.i64x2_shr_u(v12, 32),
  )
  let mn_222 = @simd.i32x4_min_s(p_221, v12)
  let mx_223 = @simd.i32x4_max_s(p_221, v12)
  v12 = @simd.v128_bitselect(mn_222, mx_223, mask_merge2)
  let p_224 = @simd.v128_or_(
    @simd.i64x2_shl(v13, 32),
    @simd.i64x2_shr_u(v13, 32),
  )
  let mn_225 = @simd.i32x4_min_s(p_224, v13)
  let mx_226 = @simd.i32x4_max_s(p_224, v13)
  v13 = @simd.v128_bitselect(mn_225, mx_226, mask_merge2)
  let p_227 = @simd.v128_or_(
    @simd.i64x2_shl(v14, 32),
    @simd.i64x2_shr_u(v14, 32),
  )
  let mn_228 = @simd.i32x4_min_s(p_227, v14)
  let mx_229 = @simd.i32x4_max_s(p_227, v14)
  v14 = @simd.v128_bitselect(mn_228, mx_229, mask_merge2)
  let p_230 = @simd.v128_or_(
    @simd.i64x2_shl(v15, 32),
    @simd.i64x2_shr_u(v15, 32),
  )
  let mn_231 = @simd.i32x4_min_s(p_230, v15)
  let mx_232 = @simd.i32x4_max_s(p_230, v15)
  v15 = @simd.v128_bitselect(mn_231, mx_232, mask_merge2)
  let p_8 = v128_from_u64(
    (v128_high_u64(v8) >> 32) | (v128_high_u64(v8) << 32),
    (v128_low_u64(v8) >> 32) | (v128_low_u64(v8) << 32),
  )
  v8 = p_8
  let p_9 = v128_from_u64(
    (v128_high_u64(v9) >> 32) | (v128_high_u64(v9) << 32),
    (v128_low_u64(v9) >> 32) | (v128_low_u64(v9) << 32),
  )
  v9 = p_9
  let p_10 = v128_from_u64(
    (v128_high_u64(v10) >> 32) | (v128_high_u64(v10) << 32),
    (v128_low_u64(v10) >> 32) | (v128_low_u64(v10) << 32),
  )
  v10 = p_10
  let p_11 = v128_from_u64(
    (v128_high_u64(v11) >> 32) | (v128_high_u64(v11) << 32),
    (v128_low_u64(v11) >> 32) | (v128_low_u64(v11) << 32),
  )
  v11 = p_11
  let p_12 = v128_from_u64(
    (v128_high_u64(v12) >> 32) | (v128_high_u64(v12) << 32),
    (v128_low_u64(v12) >> 32) | (v128_low_u64(v12) << 32),
  )
  v12 = p_12
  let p_13 = v128_from_u64(
    (v128_high_u64(v13) >> 32) | (v128_high_u64(v13) << 32),
    (v128_low_u64(v13) >> 32) | (v128_low_u64(v13) << 32),
  )
  v13 = p_13
  let p_14 = v128_from_u64(
    (v128_high_u64(v14) >> 32) | (v128_high_u64(v14) << 32),
    (v128_low_u64(v14) >> 32) | (v128_low_u64(v14) << 32),
  )
  v14 = p_14
  let p_15 = v128_from_u64(
    (v128_high_u64(v15) >> 32) | (v128_high_u64(v15) << 32),
    (v128_low_u64(v15) >> 32) | (v128_low_u64(v15) << 32),
  )
  v15 = p_15
  let lo_233 = @simd.i32x4_min_s(v0, v15)
  let hi_234 = @simd.i32x4_max_s(v0, v15)
  v0 = lo_233
  v15 = hi_234
  let lo_235 = @simd.i32x4_min_s(v1, v14)
  let hi_236 = @simd.i32x4_max_s(v1, v14)
  v1 = lo_235
  v14 = hi_236
  let lo_237 = @simd.i32x4_min_s(v2, v13)
  let hi_238 = @simd.i32x4_max_s(v2, v13)
  v2 = lo_237
  v13 = hi_238
  let lo_239 = @simd.i32x4_min_s(v3, v12)
  let hi_240 = @simd.i32x4_max_s(v3, v12)
  v3 = lo_239
  v12 = hi_240
  let lo_241 = @simd.i32x4_min_s(v4, v11)
  let hi_242 = @simd.i32x4_max_s(v4, v11)
  v4 = lo_241
  v11 = hi_242
  let lo_243 = @simd.i32x4_min_s(v5, v10)
  let hi_244 = @simd.i32x4_max_s(v5, v10)
  v5 = lo_243
  v10 = hi_244
  let lo_245 = @simd.i32x4_min_s(v6, v9)
  let hi_246 = @simd.i32x4_max_s(v6, v9)
  v6 = lo_245
  v9 = hi_246
  let lo_247 = @simd.i32x4_min_s(v7, v8)
  let hi_248 = @simd.i32x4_max_s(v7, v8)
  v7 = lo_247
  v8 = hi_248
  let p_4 = v128_from_u64(
    (v128_high_u64(v4) >> 32) | (v128_high_u64(v4) << 32),
    (v128_low_u64(v4) >> 32) | (v128_low_u64(v4) << 32),
  )
  v4 = p_4
  let p_5 = v128_from_u64(
    (v128_high_u64(v5) >> 32) | (v128_high_u64(v5) << 32),
    (v128_low_u64(v5) >> 32) | (v128_low_u64(v5) << 32),
  )
  v5 = p_5
  let p_6 = v128_from_u64(
    (v128_high_u64(v6) >> 32) | (v128_high_u64(v6) << 32),
    (v128_low_u64(v6) >> 32) | (v128_low_u64(v6) << 32),
  )
  v6 = p_6
  let p_7 = v128_from_u64(
    (v128_high_u64(v7) >> 32) | (v128_high_u64(v7) << 32),
    (v128_low_u64(v7) >> 32) | (v128_low_u64(v7) << 32),
  )
  v7 = p_7
  let lo_249 = @simd.i32x4_min_s(v0, v7)
  let hi_250 = @simd.i32x4_max_s(v0, v7)
  v0 = lo_249
  v7 = hi_250
  let lo_251 = @simd.i32x4_min_s(v1, v6)
  let hi_252 = @simd.i32x4_max_s(v1, v6)
  v1 = lo_251
  v6 = hi_252
  let lo_253 = @simd.i32x4_min_s(v2, v5)
  let hi_254 = @simd.i32x4_max_s(v2, v5)
  v2 = lo_253
  v5 = hi_254
  let lo_255 = @simd.i32x4_min_s(v3, v4)
  let hi_256 = @simd.i32x4_max_s(v3, v4)
  v3 = lo_255
  v4 = hi_256
  let p_2 = v128_from_u64(
    (v128_high_u64(v2) >> 32) | (v128_high_u64(v2) << 32),
    (v128_low_u64(v2) >> 32) | (v128_low_u64(v2) << 32),
  )
  v2 = p_2
  let p_3 = v128_from_u64(
    (v128_high_u64(v3) >> 32) | (v128_high_u64(v3) << 32),
    (v128_low_u64(v3) >> 32) | (v128_low_u64(v3) << 32),
  )
  v3 = p_3
  let lo_257 = @simd.i32x4_min_s(v0, v3)
  let hi_258 = @simd.i32x4_max_s(v0, v3)
  v0 = lo_257
  v3 = hi_258
  let lo_259 = @simd.i32x4_min_s(v1, v2)
  let hi_260 = @simd.i32x4_max_s(v1, v2)
  v1 = lo_259
  v2 = hi_260
  let p_1 = v128_from_u64(
    (v128_high_u64(v1) >> 32) | (v128_high_u64(v1) << 32),
    (v128_low_u64(v1) >> 32) | (v128_low_u64(v1) << 32),
  )
  v1 = p_1
  let lo_261 = @simd.i32x4_min_s(v0, v1)
  let hi_262 = @simd.i32x4_max_s(v0, v1)
  v0 = lo_261
  v1 = hi_262
  let p_3 = v128_from_u64(
    (v128_high_u64(v3) >> 32) | (v128_high_u64(v3) << 32),
    (v128_low_u64(v3) >> 32) | (v128_low_u64(v3) << 32),
  )
  v3 = p_3
  let lo_263 = @simd.i32x4_min_s(v2, v3)
  let hi_264 = @simd.i32x4_max_s(v2, v3)
  v2 = lo_263
  v3 = hi_264
  let p_6 = v128_from_u64(
    (v128_high_u64(v6) >> 32) | (v128_high_u64(v6) << 32),
    (v128_low_u64(v6) >> 32) | (v128_low_u64(v6) << 32),
  )
  v6 = p_6
  let p_7 = v128_from_u64(
    (v128_high_u64(v7) >> 32) | (v128_high_u64(v7) << 32),
    (v128_low_u64(v7) >> 32) | (v128_low_u64(v7) << 32),
  )
  v7 = p_7
  let lo_265 = @simd.i32x4_min_s(v4, v7)
  let hi_266 = @simd.i32x4_max_s(v4, v7)
  v4 = lo_265
  v7 = hi_266
  let lo_267 = @simd.i32x4_min_s(v5, v6)
  let hi_268 = @simd.i32x4_max_s(v5, v6)
  v5 = lo_267
  v6 = hi_268
  let p_5 = v128_from_u64(
    (v128_high_u64(v5) >> 32) | (v128_high_u64(v5) << 32),
    (v128_low_u64(v5) >> 32) | (v128_low_u64(v5) << 32),
  )
  v5 = p_5
  let lo_269 = @simd.i32x4_min_s(v4, v5)
  let hi_270 = @simd.i32x4_max_s(v4, v5)
  v4 = lo_269
  v5 = hi_270
  let p_7 = v128_from_u64(
    (v128_high_u64(v7) >> 32) | (v128_high_u64(v7) << 32),
    (v128_low_u64(v7) >> 32) | (v128_low_u64(v7) << 32),
  )
  v7 = p_7
  let lo_271 = @simd.i32x4_min_s(v6, v7)
  let hi_272 = @simd.i32x4_max_s(v6, v7)
  v6 = lo_271
  v7 = hi_272
  let p_12 = v128_from_u64(
    (v128_high_u64(v12) >> 32) | (v128_high_u64(v12) << 32),
    (v128_low_u64(v12) >> 32) | (v128_low_u64(v12) << 32),
  )
  v12 = p_12
  let p_13 = v128_from_u64(
    (v128_high_u64(v13) >> 32) | (v128_high_u64(v13) << 32),
    (v128_low_u64(v13) >> 32) | (v128_low_u64(v13) << 32),
  )
  v13 = p_13
  let p_14 = v128_from_u64(
    (v128_high_u64(v14) >> 32) | (v128_high_u64(v14) << 32),
    (v128_low_u64(v14) >> 32) | (v128_low_u64(v14) << 32),
  )
  v14 = p_14
  let p_15 = v128_from_u64(
    (v128_high_u64(v15) >> 32) | (v128_high_u64(v15) << 32),
    (v128_low_u64(v15) >> 32) | (v128_low_u64(v15) << 32),
  )
  v15 = p_15
  let lo_273 = @simd.i32x4_min_s(v8, v15)
  let hi_274 = @simd.i32x4_max_s(v8, v15)
  v8 = lo_273
  v15 = hi_274
  let lo_275 = @simd.i32x4_min_s(v9, v14)
  let hi_276 = @simd.i32x4_max_s(v9, v14)
  v9 = lo_275
  v14 = hi_276
  let lo_277 = @simd.i32x4_min_s(v10, v13)
  let hi_278 = @simd.i32x4_max_s(v10, v13)
  v10 = lo_277
  v13 = hi_278
  let lo_279 = @simd.i32x4_min_s(v11, v12)
  let hi_280 = @simd.i32x4_max_s(v11, v12)
  v11 = lo_279
  v12 = hi_280
  let p_10 = v128_from_u64(
    (v128_high_u64(v10) >> 32) | (v128_high_u64(v10) << 32),
    (v128_low_u64(v10) >> 32) | (v128_low_u64(v10) << 32),
  )
  v10 = p_10
  let p_11 = v128_from_u64(
    (v128_high_u64(v11) >> 32) | (v128_high_u64(v11) << 32),
    (v128_low_u64(v11) >> 32) | (v128_low_u64(v11) << 32),
  )
  v11 = p_11
  let lo_281 = @simd.i32x4_min_s(v8, v11)
  let hi_282 = @simd.i32x4_max_s(v8, v11)
  v8 = lo_281
  v11 = hi_282
  let lo_283 = @simd.i32x4_min_s(v9, v10)
  let hi_284 = @simd.i32x4_max_s(v9, v10)
  v9 = lo_283
  v10 = hi_284
  let p_9 = v128_from_u64(
    (v128_high_u64(v9) >> 32) | (v128_high_u64(v9) << 32),
    (v128_low_u64(v9) >> 32) | (v128_low_u64(v9) << 32),
  )
  v9 = p_9
  let lo_285 = @simd.i32x4_min_s(v8, v9)
  let hi_286 = @simd.i32x4_max_s(v8, v9)
  v8 = lo_285
  v9 = hi_286
  let p_11 = v128_from_u64(
    (v128_high_u64(v11) >> 32) | (v128_high_u64(v11) << 32),
    (v128_low_u64(v11) >> 32) | (v128_low_u64(v11) << 32),
  )
  v11 = p_11
  let lo_287 = @simd.i32x4_min_s(v10, v11)
  let hi_288 = @simd.i32x4_max_s(v10, v11)
  v10 = lo_287
  v11 = hi_288
  let p_14 = v128_from_u64(
    (v128_high_u64(v14) >> 32) | (v128_high_u64(v14) << 32),
    (v128_low_u64(v14) >> 32) | (v128_low_u64(v14) << 32),
  )
  v14 = p_14
  let p_15 = v128_from_u64(
    (v128_high_u64(v15) >> 32) | (v128_high_u64(v15) << 32),
    (v128_low_u64(v15) >> 32) | (v128_low_u64(v15) << 32),
  )
  v15 = p_15
  let lo_289 = @simd.i32x4_min_s(v12, v15)
  let hi_290 = @simd.i32x4_max_s(v12, v15)
  v12 = lo_289
  v15 = hi_290
  let lo_291 = @simd.i32x4_min_s(v13, v14)
  let hi_292 = @simd.i32x4_max_s(v13, v14)
  v13 = lo_291
  v14 = hi_292
  let p_13 = v128_from_u64(
    (v128_high_u64(v13) >> 32) | (v128_high_u64(v13) << 32),
    (v128_low_u64(v13) >> 32) | (v128_low_u64(v13) << 32),
  )
  v13 = p_13
  let lo_293 = @simd.i32x4_min_s(v12, v13)
  let hi_294 = @simd.i32x4_max_s(v12, v13)
  v12 = lo_293
  v13 = hi_294
  let p_15 = v128_from_u64(
    (v128_high_u64(v15) >> 32) | (v128_high_u64(v15) << 32),
    (v128_low_u64(v15) >> 32) | (v128_low_u64(v15) << 32),
  )
  v15 = p_15
  let lo_295 = @simd.i32x4_min_s(v14, v15)
  let hi_296 = @simd.i32x4_max_s(v14, v15)
  v14 = lo_295
  v15 = hi_296
  let p_297 = v128_from_u64(
    (v128_high_u64(v0) >> 32) | (v128_high_u64(v0) << 32),
    (v128_low_u64(v0) >> 32) | (v128_low_u64(v0) << 32),
  )
  let mn_298 = @simd.i32x4_min_s(p_297, v0)
  let mx_299 = @simd.i32x4_max_s(p_297, v0)
  v0 = @simd.v128_bitselect(mn_298, mx_299, mask_merge4)
  let p_300 = v128_from_u64(
    (v128_high_u64(v1) >> 32) | (v128_high_u64(v1) << 32),
    (v128_low_u64(v1) >> 32) | (v128_low_u64(v1) << 32),
  )
  let mn_301 = @simd.i32x4_min_s(p_300, v1)
  let mx_302 = @simd.i32x4_max_s(p_300, v1)
  v1 = @simd.v128_bitselect(mn_301, mx_302, mask_merge4)
  let p_303 = v128_from_u64(
    (v128_high_u64(v2) >> 32) | (v128_high_u64(v2) << 32),
    (v128_low_u64(v2) >> 32) | (v128_low_u64(v2) << 32),
  )
  let mn_304 = @simd.i32x4_min_s(p_303, v2)
  let mx_305 = @simd.i32x4_max_s(p_303, v2)
  v2 = @simd.v128_bitselect(mn_304, mx_305, mask_merge4)
  let p_306 = v128_from_u64(
    (v128_high_u64(v3) >> 32) | (v128_high_u64(v3) << 32),
    (v128_low_u64(v3) >> 32) | (v128_low_u64(v3) << 32),
  )
  let mn_307 = @simd.i32x4_min_s(p_306, v3)
  let mx_308 = @simd.i32x4_max_s(p_306, v3)
  v3 = @simd.v128_bitselect(mn_307, mx_308, mask_merge4)
  let p_309 = v128_from_u64(
    (v128_high_u64(v4) >> 32) | (v128_high_u64(v4) << 32),
    (v128_low_u64(v4) >> 32) | (v128_low_u64(v4) << 32),
  )
  let mn_310 = @simd.i32x4_min_s(p_309, v4)
  let mx_311 = @simd.i32x4_max_s(p_309, v4)
  v4 = @simd.v128_bitselect(mn_310, mx_311, mask_merge4)
  let p_312 = v128_from_u64(
    (v128_high_u64(v5) >> 32) | (v128_high_u64(v5) << 32),
    (v128_low_u64(v5) >> 32) | (v128_low_u64(v5) << 32),
  )
  let mn_313 = @simd.i32x4_min_s(p_312, v5)
  let mx_314 = @simd.i32x4_max_s(p_312, v5)
  v5 = @simd.v128_bitselect(mn_313, mx_314, mask_merge4)
  let p_315 = v128_from_u64(
    (v128_high_u64(v6) >> 32) | (v128_high_u64(v6) << 32),
    (v128_low_u64(v6) >> 32) | (v128_low_u64(v6) << 32),
  )
  let mn_316 = @simd.i32x4_min_s(p_315, v6)
  let mx_317 = @simd.i32x4_max_s(p_315, v6)
  v6 = @simd.v128_bitselect(mn_316, mx_317, mask_merge4)
  let p_318 = v128_from_u64(
    (v128_high_u64(v7) >> 32) | (v128_high_u64(v7) << 32),
    (v128_low_u64(v7) >> 32) | (v128_low_u64(v7) << 32),
  )
  let mn_319 = @simd.i32x4_min_s(p_318, v7)
  let mx_320 = @simd.i32x4_max_s(p_318, v7)
  v7 = @simd.v128_bitselect(mn_319, mx_320, mask_merge4)
  let p_321 = v128_from_u64(
    (v128_high_u64(v8) >> 32) | (v128_high_u64(v8) << 32),
    (v128_low_u64(v8) >> 32) | (v128_low_u64(v8) << 32),
  )
  let mn_322 = @simd.i32x4_min_s(p_321, v8)
  let mx_323 = @simd.i32x4_max_s(p_321, v8)
  v8 = @simd.v128_bitselect(mn_322, mx_323, mask_merge4)
  let p_324 = v128_from_u64(
    (v128_high_u64(v9) >> 32) | (v128_high_u64(v9) << 32),
    (v128_low_u64(v9) >> 32) | (v128_low_u64(v9) << 32),
  )
  let mn_325 = @simd.i32x4_min_s(p_324, v9)
  let mx_326 = @simd.i32x4_max_s(p_324, v9)
  v9 = @simd.v128_bitselect(mn_325, mx_326, mask_merge4)
  let p_327 = v128_from_u64(
    (v128_high_u64(v10) >> 32) | (v128_high_u64(v10) << 32),
    (v128_low_u64(v10) >> 32) | (v128_low_u64(v10) << 32),
  )
  let mn_328 = @simd.i32x4_min_s(p_327, v10)
  let mx_329 = @simd.i32x4_max_s(p_327, v10)
  v10 = @simd.v128_bitselect(mn_328, mx_329, mask_merge4)
  let p_330 = v128_from_u64(
    (v128_high_u64(v11) >> 32) | (v128_high_u64(v11) << 32),
    (v128_low_u64(v11) >> 32) | (v128_low_u64(v11) << 32),
  )
  let mn_331 = @simd.i32x4_min_s(p_330, v11)
  let mx_332 = @simd.i32x4_max_s(p_330, v11)
  v11 = @simd.v128_bitselect(mn_331, mx_332, mask_merge4)
  let p_333 = v128_from_u64(
    (v128_high_u64(v12) >> 32) | (v128_high_u64(v12) << 32),
    (v128_low_u64(v12) >> 32) | (v128_low_u64(v12) << 32),
  )
  let mn_334 = @simd.i32x4_min_s(p_333, v12)
  let mx_335 = @simd.i32x4_max_s(p_333, v12)
  v12 = @simd.v128_bitselect(mn_334, mx_335, mask_merge4)
  let p_336 = v128_from_u64(
    (v128_high_u64(v13) >> 32) | (v128_high_u64(v13) << 32),
    (v128_low_u64(v13) >> 32) | (v128_low_u64(v13) << 32),
  )
  let mn_337 = @simd.i32x4_min_s(p_336, v13)
  let mx_338 = @simd.i32x4_max_s(p_336, v13)
  v13 = @simd.v128_bitselect(mn_337, mx_338, mask_merge4)
  let p_339 = v128_from_u64(
    (v128_high_u64(v14) >> 32) | (v128_high_u64(v14) << 32),
    (v128_low_u64(v14) >> 32) | (v128_low_u64(v14) << 32),
  )
  let mn_340 = @simd.i32x4_min_s(p_339, v14)
  let mx_341 = @simd.i32x4_max_s(p_339, v14)
  v14 = @simd.v128_bitselect(mn_340, mx_341, mask_merge4)
  let p_342 = v128_from_u64(
    (v128_high_u64(v15) >> 32) | (v128_high_u64(v15) << 32),
    (v128_low_u64(v15) >> 32) | (v128_low_u64(v15) << 32),
  )
  let mn_343 = @simd.i32x4_min_s(p_342, v15)
  let mx_344 = @simd.i32x4_max_s(p_342, v15)
  v15 = @simd.v128_bitselect(mn_343, mx_344, mask_merge4)
  let p_345 = @simd.v128_or_(@simd.i64x2_shl(v0, 32), @simd.i64x2_shr_u(v0, 32))
  let mn_346 = @simd.i32x4_min_s(p_345, v0)
  let mx_347 = @simd.i32x4_max_s(p_345, v0)
  v0 = @simd.v128_bitselect(mn_346, mx_347, mask_merge2)
  let p_348 = @simd.v128_or_(@simd.i64x2_shl(v1, 32), @simd.i64x2_shr_u(v1, 32))
  let mn_349 = @simd.i32x4_min_s(p_348, v1)
  let mx_350 = @simd.i32x4_max_s(p_348, v1)
  v1 = @simd.v128_bitselect(mn_349, mx_350, mask_merge2)
  let p_351 = @simd.v128_or_(@simd.i64x2_shl(v2, 32), @simd.i64x2_shr_u(v2, 32))
  let mn_352 = @simd.i32x4_min_s(p_351, v2)
  let mx_353 = @simd.i32x4_max_s(p_351, v2)
  v2 = @simd.v128_bitselect(mn_352, mx_353, mask_merge2)
  let p_354 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  let mn_355 = @simd.i32x4_min_s(p_354, v3)
  let mx_356 = @simd.i32x4_max_s(p_354, v3)
  v3 = @simd.v128_bitselect(mn_355, mx_356, mask_merge2)
  let p_357 = @simd.v128_or_(@simd.i64x2_shl(v4, 32), @simd.i64x2_shr_u(v4, 32))
  let mn_358 = @simd.i32x4_min_s(p_357, v4)
  let mx_359 = @simd.i32x4_max_s(p_357, v4)
  v4 = @simd.v128_bitselect(mn_358, mx_359, mask_merge2)
  let p_360 = @simd.v128_or_(@simd.i64x2_shl(v5, 32), @simd.i64x2_shr_u(v5, 32))
  let mn_361 = @simd.i32x4_min_s(p_360, v5)
  let mx_362 = @simd.i32x4_max_s(p_360, v5)
  v5 = @simd.v128_bitselect(mn_361, mx_362, mask_merge2)
  let p_363 = @simd.v128_or_(@simd.i64x2_shl(v6, 32), @simd.i64x2_shr_u(v6, 32))
  let mn_364 = @simd.i32x4_min_s(p_363, v6)
  let mx_365 = @simd.i32x4_max_s(p_363, v6)
  v6 = @simd.v128_bitselect(mn_364, mx_365, mask_merge2)
  let p_366 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  let mn_367 = @simd.i32x4_min_s(p_366, v7)
  let mx_368 = @simd.i32x4_max_s(p_366, v7)
  v7 = @simd.v128_bitselect(mn_367, mx_368, mask_merge2)
  let p_369 = @simd.v128_or_(@simd.i64x2_shl(v8, 32), @simd.i64x2_shr_u(v8, 32))
  let mn_370 = @simd.i32x4_min_s(p_369, v8)
  let mx_371 = @simd.i32x4_max_s(p_369, v8)
  v8 = @simd.v128_bitselect(mn_370, mx_371, mask_merge2)
  let p_372 = @simd.v128_or_(@simd.i64x2_shl(v9, 32), @simd.i64x2_shr_u(v9, 32))
  let mn_373 = @simd.i32x4_min_s(p_372, v9)
  let mx_374 = @simd.i32x4_max_s(p_372, v9)
  v9 = @simd.v128_bitselect(mn_373, mx_374, mask_merge2)
  let p_375 = @simd.v128_or_(
    @simd.i64x2_shl(v10, 32),
    @simd.i64x2_shr_u(v10, 32),
  )
  let mn_376 = @simd.i32x4_min_s(p_375, v10)
  let mx_377 = @simd.i32x4_max_s(p_375, v10)
  v10 = @simd.v128_bitselect(mn_376, mx_377, mask_merge2)
  let p_378 = @simd.v128_or_(
    @simd.i64x2_shl(v11, 32),
    @simd.i64x2_shr_u(v11, 32),
  )
  let mn_379 = @simd.i32x4_min_s(p_378, v11)
  let mx_380 = @simd.i32x4_max_s(p_378, v11)
  v11 = @simd.v128_bitselect(mn_379, mx_380, mask_merge2)
  let p_381 = @simd.v128_or_(
    @simd.i64x2_shl(v12, 32),
    @simd.i64x2_shr_u(v12, 32),
  )
  let mn_382 = @simd.i32x4_min_s(p_381, v12)
  let mx_383 = @simd.i32x4_max_s(p_381, v12)
  v12 = @simd.v128_bitselect(mn_382, mx_383, mask_merge2)
  let p_384 = @simd.v128_or_(
    @simd.i64x2_shl(v13, 32),
    @simd.i64x2_shr_u(v13, 32),
  )
  let mn_385 = @simd.i32x4_min_s(p_384, v13)
  let mx_386 = @simd.i32x4_max_s(p_384, v13)
  v13 = @simd.v128_bitselect(mn_385, mx_386, mask_merge2)
  let p_387 = @simd.v128_or_(
    @simd.i64x2_shl(v14, 32),
    @simd.i64x2_shr_u(v14, 32),
  )
  let mn_388 = @simd.i32x4_min_s(p_387, v14)
  let mx_389 = @simd.i32x4_max_s(p_387, v14)
  v14 = @simd.v128_bitselect(mn_388, mx_389, mask_merge2)
  let p_390 = @simd.v128_or_(
    @simd.i64x2_shl(v15, 32),
    @simd.i64x2_shr_u(v15, 32),
  )
  let mn_391 = @simd.i32x4_min_s(p_390, v15)
  let mx_392 = @simd.i32x4_max_s(p_390, v15)
  v15 = @simd.v128_bitselect(mn_391, mx_392, mask_merge2)
  data.unsafe_set(off + 0, v128_low_u64(v0).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 1,
    (v128_low_u64(v0) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 2, v128_high_u64(v0).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 3,
    (v128_high_u64(v0) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 4, v128_low_u64(v1).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 5,
    (v128_low_u64(v1) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 6, v128_high_u64(v1).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 7,
    (v128_high_u64(v1) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 8, v128_low_u64(v2).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 9,
    (v128_low_u64(v2) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 10, v128_high_u64(v2).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 11,
    (v128_high_u64(v2) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 12, v128_low_u64(v3).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 13,
    (v128_low_u64(v3) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 14, v128_high_u64(v3).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 15,
    (v128_high_u64(v3) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 16, v128_low_u64(v4).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 17,
    (v128_low_u64(v4) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 18, v128_high_u64(v4).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 19,
    (v128_high_u64(v4) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 20, v128_low_u64(v5).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 21,
    (v128_low_u64(v5) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 22, v128_high_u64(v5).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 23,
    (v128_high_u64(v5) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 24, v128_low_u64(v6).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 25,
    (v128_low_u64(v6) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 26, v128_high_u64(v6).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 27,
    (v128_high_u64(v6) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 28, v128_low_u64(v7).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 29,
    (v128_low_u64(v7) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 30, v128_high_u64(v7).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 31,
    (v128_high_u64(v7) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 32, v128_low_u64(v8).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 33,
    (v128_low_u64(v8) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 34, v128_high_u64(v8).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 35,
    (v128_high_u64(v8) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 36, v128_low_u64(v9).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 37,
    (v128_low_u64(v9) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 38, v128_high_u64(v9).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 39,
    (v128_high_u64(v9) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 40, v128_low_u64(v10).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 41,
    (v128_low_u64(v10) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 42, v128_high_u64(v10).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 43,
    (v128_high_u64(v10) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 44, v128_low_u64(v11).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 45,
    (v128_low_u64(v11) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 46, v128_high_u64(v11).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 47,
    (v128_high_u64(v11) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 48, v128_low_u64(v12).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 49,
    (v128_low_u64(v12) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 50, v128_high_u64(v12).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 51,
    (v128_high_u64(v12) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 52, v128_low_u64(v13).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 53,
    (v128_low_u64(v13) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 54, v128_high_u64(v13).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 55,
    (v128_high_u64(v13) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 56, v128_low_u64(v14).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 57,
    (v128_low_u64(v14) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 58, v128_high_u64(v14).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 59,
    (v128_high_u64(v14) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 60, v128_low_u64(v15).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 61,
    (v128_low_u64(v15) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 62, v128_high_u64(v15).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 63,
    (v128_high_u64(v15) >> 32).to_uint().reinterpret_as_int(),
  )
}

///|
/// Sorts `64` contiguous elements in `UInt32` ascending order starting at
/// index `off` in place using a straight-line `64`-element network adapted
/// from upstream `sort_vectors` (`numVecs = 16`, `numlanes = 4`: initial
/// column schedule from `optimal_sort_16` followed by `merge_n_vec` from
/// `xss-network-qsort.hpp`). Caller guarantees `0 <= off` and
/// `off + 64 <= data.length()`.
/// XORs sign bit `0x80000000` on vector load and store so signed `i32x4`
/// comparisons order unsigned `UInt32` magnitudes exactly.
fn net_u32_b64(data : Array[UInt32], off : Int32) -> Unit {
  let mask_merge2 = @simd.i32x4_const(0xFFFFFFFFU, 0U, 0xFFFFFFFFU, 0U)
  let mask_merge4 = @simd.i32x4_const(0xFFFFFFFFU, 0xFFFFFFFFU, 0U, 0U)
  let sign_flip = @simd.i32x4_splat(0x80000000U)
  let mut v0 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 0).to_uint64() |
      (data.unsafe_get(off + 1).to_uint64() << 32),
      data.unsafe_get(off + 2).to_uint64() |
      (data.unsafe_get(off + 3).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v1 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 4).to_uint64() |
      (data.unsafe_get(off + 5).to_uint64() << 32),
      data.unsafe_get(off + 6).to_uint64() |
      (data.unsafe_get(off + 7).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v2 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 8).to_uint64() |
      (data.unsafe_get(off + 9).to_uint64() << 32),
      data.unsafe_get(off + 10).to_uint64() |
      (data.unsafe_get(off + 11).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v3 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 12).to_uint64() |
      (data.unsafe_get(off + 13).to_uint64() << 32),
      data.unsafe_get(off + 14).to_uint64() |
      (data.unsafe_get(off + 15).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v4 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 16).to_uint64() |
      (data.unsafe_get(off + 17).to_uint64() << 32),
      data.unsafe_get(off + 18).to_uint64() |
      (data.unsafe_get(off + 19).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v5 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 20).to_uint64() |
      (data.unsafe_get(off + 21).to_uint64() << 32),
      data.unsafe_get(off + 22).to_uint64() |
      (data.unsafe_get(off + 23).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v6 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 24).to_uint64() |
      (data.unsafe_get(off + 25).to_uint64() << 32),
      data.unsafe_get(off + 26).to_uint64() |
      (data.unsafe_get(off + 27).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v7 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 28).to_uint64() |
      (data.unsafe_get(off + 29).to_uint64() << 32),
      data.unsafe_get(off + 30).to_uint64() |
      (data.unsafe_get(off + 31).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v8 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 32).to_uint64() |
      (data.unsafe_get(off + 33).to_uint64() << 32),
      data.unsafe_get(off + 34).to_uint64() |
      (data.unsafe_get(off + 35).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v9 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 36).to_uint64() |
      (data.unsafe_get(off + 37).to_uint64() << 32),
      data.unsafe_get(off + 38).to_uint64() |
      (data.unsafe_get(off + 39).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v10 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 40).to_uint64() |
      (data.unsafe_get(off + 41).to_uint64() << 32),
      data.unsafe_get(off + 42).to_uint64() |
      (data.unsafe_get(off + 43).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v11 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 44).to_uint64() |
      (data.unsafe_get(off + 45).to_uint64() << 32),
      data.unsafe_get(off + 46).to_uint64() |
      (data.unsafe_get(off + 47).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v12 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 48).to_uint64() |
      (data.unsafe_get(off + 49).to_uint64() << 32),
      data.unsafe_get(off + 50).to_uint64() |
      (data.unsafe_get(off + 51).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v13 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 52).to_uint64() |
      (data.unsafe_get(off + 53).to_uint64() << 32),
      data.unsafe_get(off + 54).to_uint64() |
      (data.unsafe_get(off + 55).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v14 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 56).to_uint64() |
      (data.unsafe_get(off + 57).to_uint64() << 32),
      data.unsafe_get(off + 58).to_uint64() |
      (data.unsafe_get(off + 59).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v15 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 60).to_uint64() |
      (data.unsafe_get(off + 61).to_uint64() << 32),
      data.unsafe_get(off + 62).to_uint64() |
      (data.unsafe_get(off + 63).to_uint64() << 32),
    ),
    sign_flip,
  )
  let lo_1 = @simd.i32x4_min_s(v0, v13)
  let hi_2 = @simd.i32x4_max_s(v0, v13)
  v0 = lo_1
  v13 = hi_2
  let lo_3 = @simd.i32x4_min_s(v1, v12)
  let hi_4 = @simd.i32x4_max_s(v1, v12)
  v1 = lo_3
  v12 = hi_4
  let lo_5 = @simd.i32x4_min_s(v2, v15)
  let hi_6 = @simd.i32x4_max_s(v2, v15)
  v2 = lo_5
  v15 = hi_6
  let lo_7 = @simd.i32x4_min_s(v3, v14)
  let hi_8 = @simd.i32x4_max_s(v3, v14)
  v3 = lo_7
  v14 = hi_8
  let lo_9 = @simd.i32x4_min_s(v4, v8)
  let hi_10 = @simd.i32x4_max_s(v4, v8)
  v4 = lo_9
  v8 = hi_10
  let lo_11 = @simd.i32x4_min_s(v5, v6)
  let hi_12 = @simd.i32x4_max_s(v5, v6)
  v5 = lo_11
  v6 = hi_12
  let lo_13 = @simd.i32x4_min_s(v7, v11)
  let hi_14 = @simd.i32x4_max_s(v7, v11)
  v7 = lo_13
  v11 = hi_14
  let lo_15 = @simd.i32x4_min_s(v9, v10)
  let hi_16 = @simd.i32x4_max_s(v9, v10)
  v9 = lo_15
  v10 = hi_16
  let lo_17 = @simd.i32x4_min_s(v0, v5)
  let hi_18 = @simd.i32x4_max_s(v0, v5)
  v0 = lo_17
  v5 = hi_18
  let lo_19 = @simd.i32x4_min_s(v1, v7)
  let hi_20 = @simd.i32x4_max_s(v1, v7)
  v1 = lo_19
  v7 = hi_20
  let lo_21 = @simd.i32x4_min_s(v2, v9)
  let hi_22 = @simd.i32x4_max_s(v2, v9)
  v2 = lo_21
  v9 = hi_22
  let lo_23 = @simd.i32x4_min_s(v3, v4)
  let hi_24 = @simd.i32x4_max_s(v3, v4)
  v3 = lo_23
  v4 = hi_24
  let lo_25 = @simd.i32x4_min_s(v6, v13)
  let hi_26 = @simd.i32x4_max_s(v6, v13)
  v6 = lo_25
  v13 = hi_26
  let lo_27 = @simd.i32x4_min_s(v8, v14)
  let hi_28 = @simd.i32x4_max_s(v8, v14)
  v8 = lo_27
  v14 = hi_28
  let lo_29 = @simd.i32x4_min_s(v10, v15)
  let hi_30 = @simd.i32x4_max_s(v10, v15)
  v10 = lo_29
  v15 = hi_30
  let lo_31 = @simd.i32x4_min_s(v11, v12)
  let hi_32 = @simd.i32x4_max_s(v11, v12)
  v11 = lo_31
  v12 = hi_32
  let lo_33 = @simd.i32x4_min_s(v0, v1)
  let hi_34 = @simd.i32x4_max_s(v0, v1)
  v0 = lo_33
  v1 = hi_34
  let lo_35 = @simd.i32x4_min_s(v2, v3)
  let hi_36 = @simd.i32x4_max_s(v2, v3)
  v2 = lo_35
  v3 = hi_36
  let lo_37 = @simd.i32x4_min_s(v4, v5)
  let hi_38 = @simd.i32x4_max_s(v4, v5)
  v4 = lo_37
  v5 = hi_38
  let lo_39 = @simd.i32x4_min_s(v6, v8)
  let hi_40 = @simd.i32x4_max_s(v6, v8)
  v6 = lo_39
  v8 = hi_40
  let lo_41 = @simd.i32x4_min_s(v7, v9)
  let hi_42 = @simd.i32x4_max_s(v7, v9)
  v7 = lo_41
  v9 = hi_42
  let lo_43 = @simd.i32x4_min_s(v10, v11)
  let hi_44 = @simd.i32x4_max_s(v10, v11)
  v10 = lo_43
  v11 = hi_44
  let lo_45 = @simd.i32x4_min_s(v12, v13)
  let hi_46 = @simd.i32x4_max_s(v12, v13)
  v12 = lo_45
  v13 = hi_46
  let lo_47 = @simd.i32x4_min_s(v14, v15)
  let hi_48 = @simd.i32x4_max_s(v14, v15)
  v14 = lo_47
  v15 = hi_48
  let lo_49 = @simd.i32x4_min_s(v0, v2)
  let hi_50 = @simd.i32x4_max_s(v0, v2)
  v0 = lo_49
  v2 = hi_50
  let lo_51 = @simd.i32x4_min_s(v1, v3)
  let hi_52 = @simd.i32x4_max_s(v1, v3)
  v1 = lo_51
  v3 = hi_52
  let lo_53 = @simd.i32x4_min_s(v4, v10)
  let hi_54 = @simd.i32x4_max_s(v4, v10)
  v4 = lo_53
  v10 = hi_54
  let lo_55 = @simd.i32x4_min_s(v5, v11)
  let hi_56 = @simd.i32x4_max_s(v5, v11)
  v5 = lo_55
  v11 = hi_56
  let lo_57 = @simd.i32x4_min_s(v6, v7)
  let hi_58 = @simd.i32x4_max_s(v6, v7)
  v6 = lo_57
  v7 = hi_58
  let lo_59 = @simd.i32x4_min_s(v8, v9)
  let hi_60 = @simd.i32x4_max_s(v8, v9)
  v8 = lo_59
  v9 = hi_60
  let lo_61 = @simd.i32x4_min_s(v12, v14)
  let hi_62 = @simd.i32x4_max_s(v12, v14)
  v12 = lo_61
  v14 = hi_62
  let lo_63 = @simd.i32x4_min_s(v13, v15)
  let hi_64 = @simd.i32x4_max_s(v13, v15)
  v13 = lo_63
  v15 = hi_64
  let lo_65 = @simd.i32x4_min_s(v1, v2)
  let hi_66 = @simd.i32x4_max_s(v1, v2)
  v1 = lo_65
  v2 = hi_66
  let lo_67 = @simd.i32x4_min_s(v3, v12)
  let hi_68 = @simd.i32x4_max_s(v3, v12)
  v3 = lo_67
  v12 = hi_68
  let lo_69 = @simd.i32x4_min_s(v4, v6)
  let hi_70 = @simd.i32x4_max_s(v4, v6)
  v4 = lo_69
  v6 = hi_70
  let lo_71 = @simd.i32x4_min_s(v5, v7)
  let hi_72 = @simd.i32x4_max_s(v5, v7)
  v5 = lo_71
  v7 = hi_72
  let lo_73 = @simd.i32x4_min_s(v8, v10)
  let hi_74 = @simd.i32x4_max_s(v8, v10)
  v8 = lo_73
  v10 = hi_74
  let lo_75 = @simd.i32x4_min_s(v9, v11)
  let hi_76 = @simd.i32x4_max_s(v9, v11)
  v9 = lo_75
  v11 = hi_76
  let lo_77 = @simd.i32x4_min_s(v13, v14)
  let hi_78 = @simd.i32x4_max_s(v13, v14)
  v13 = lo_77
  v14 = hi_78
  let lo_79 = @simd.i32x4_min_s(v1, v4)
  let hi_80 = @simd.i32x4_max_s(v1, v4)
  v1 = lo_79
  v4 = hi_80
  let lo_81 = @simd.i32x4_min_s(v2, v6)
  let hi_82 = @simd.i32x4_max_s(v2, v6)
  v2 = lo_81
  v6 = hi_82
  let lo_83 = @simd.i32x4_min_s(v5, v8)
  let hi_84 = @simd.i32x4_max_s(v5, v8)
  v5 = lo_83
  v8 = hi_84
  let lo_85 = @simd.i32x4_min_s(v7, v10)
  let hi_86 = @simd.i32x4_max_s(v7, v10)
  v7 = lo_85
  v10 = hi_86
  let lo_87 = @simd.i32x4_min_s(v9, v13)
  let hi_88 = @simd.i32x4_max_s(v9, v13)
  v9 = lo_87
  v13 = hi_88
  let lo_89 = @simd.i32x4_min_s(v11, v14)
  let hi_90 = @simd.i32x4_max_s(v11, v14)
  v11 = lo_89
  v14 = hi_90
  let lo_91 = @simd.i32x4_min_s(v2, v4)
  let hi_92 = @simd.i32x4_max_s(v2, v4)
  v2 = lo_91
  v4 = hi_92
  let lo_93 = @simd.i32x4_min_s(v3, v6)
  let hi_94 = @simd.i32x4_max_s(v3, v6)
  v3 = lo_93
  v6 = hi_94
  let lo_95 = @simd.i32x4_min_s(v9, v12)
  let hi_96 = @simd.i32x4_max_s(v9, v12)
  v9 = lo_95
  v12 = hi_96
  let lo_97 = @simd.i32x4_min_s(v11, v13)
  let hi_98 = @simd.i32x4_max_s(v11, v13)
  v11 = lo_97
  v13 = hi_98
  let lo_99 = @simd.i32x4_min_s(v3, v5)
  let hi_100 = @simd.i32x4_max_s(v3, v5)
  v3 = lo_99
  v5 = hi_100
  let lo_101 = @simd.i32x4_min_s(v6, v8)
  let hi_102 = @simd.i32x4_max_s(v6, v8)
  v6 = lo_101
  v8 = hi_102
  let lo_103 = @simd.i32x4_min_s(v7, v9)
  let hi_104 = @simd.i32x4_max_s(v7, v9)
  v7 = lo_103
  v9 = hi_104
  let lo_105 = @simd.i32x4_min_s(v10, v12)
  let hi_106 = @simd.i32x4_max_s(v10, v12)
  v10 = lo_105
  v12 = hi_106
  let lo_107 = @simd.i32x4_min_s(v3, v4)
  let hi_108 = @simd.i32x4_max_s(v3, v4)
  v3 = lo_107
  v4 = hi_108
  let lo_109 = @simd.i32x4_min_s(v5, v6)
  let hi_110 = @simd.i32x4_max_s(v5, v6)
  v5 = lo_109
  v6 = hi_110
  let lo_111 = @simd.i32x4_min_s(v7, v8)
  let hi_112 = @simd.i32x4_max_s(v7, v8)
  v7 = lo_111
  v8 = hi_112
  let lo_113 = @simd.i32x4_min_s(v9, v10)
  let hi_114 = @simd.i32x4_max_s(v9, v10)
  v9 = lo_113
  v10 = hi_114
  let lo_115 = @simd.i32x4_min_s(v11, v12)
  let hi_116 = @simd.i32x4_max_s(v11, v12)
  v11 = lo_115
  v12 = hi_116
  let lo_117 = @simd.i32x4_min_s(v6, v7)
  let hi_118 = @simd.i32x4_max_s(v6, v7)
  v6 = lo_117
  v7 = hi_118
  let lo_119 = @simd.i32x4_min_s(v8, v9)
  let hi_120 = @simd.i32x4_max_s(v8, v9)
  v8 = lo_119
  v9 = hi_120
  let p_8 = @simd.v128_or_(@simd.i64x2_shl(v8, 32), @simd.i64x2_shr_u(v8, 32))
  v8 = p_8
  let p_9 = @simd.v128_or_(@simd.i64x2_shl(v9, 32), @simd.i64x2_shr_u(v9, 32))
  v9 = p_9
  let p_10 = @simd.v128_or_(
    @simd.i64x2_shl(v10, 32),
    @simd.i64x2_shr_u(v10, 32),
  )
  v10 = p_10
  let p_11 = @simd.v128_or_(
    @simd.i64x2_shl(v11, 32),
    @simd.i64x2_shr_u(v11, 32),
  )
  v11 = p_11
  let p_12 = @simd.v128_or_(
    @simd.i64x2_shl(v12, 32),
    @simd.i64x2_shr_u(v12, 32),
  )
  v12 = p_12
  let p_13 = @simd.v128_or_(
    @simd.i64x2_shl(v13, 32),
    @simd.i64x2_shr_u(v13, 32),
  )
  v13 = p_13
  let p_14 = @simd.v128_or_(
    @simd.i64x2_shl(v14, 32),
    @simd.i64x2_shr_u(v14, 32),
  )
  v14 = p_14
  let p_15 = @simd.v128_or_(
    @simd.i64x2_shl(v15, 32),
    @simd.i64x2_shr_u(v15, 32),
  )
  v15 = p_15
  let lo_121 = @simd.i32x4_min_s(v0, v15)
  let hi_122 = @simd.i32x4_max_s(v0, v15)
  v0 = lo_121
  v15 = hi_122
  let lo_123 = @simd.i32x4_min_s(v1, v14)
  let hi_124 = @simd.i32x4_max_s(v1, v14)
  v1 = lo_123
  v14 = hi_124
  let lo_125 = @simd.i32x4_min_s(v2, v13)
  let hi_126 = @simd.i32x4_max_s(v2, v13)
  v2 = lo_125
  v13 = hi_126
  let lo_127 = @simd.i32x4_min_s(v3, v12)
  let hi_128 = @simd.i32x4_max_s(v3, v12)
  v3 = lo_127
  v12 = hi_128
  let lo_129 = @simd.i32x4_min_s(v4, v11)
  let hi_130 = @simd.i32x4_max_s(v4, v11)
  v4 = lo_129
  v11 = hi_130
  let lo_131 = @simd.i32x4_min_s(v5, v10)
  let hi_132 = @simd.i32x4_max_s(v5, v10)
  v5 = lo_131
  v10 = hi_132
  let lo_133 = @simd.i32x4_min_s(v6, v9)
  let hi_134 = @simd.i32x4_max_s(v6, v9)
  v6 = lo_133
  v9 = hi_134
  let lo_135 = @simd.i32x4_min_s(v7, v8)
  let hi_136 = @simd.i32x4_max_s(v7, v8)
  v7 = lo_135
  v8 = hi_136
  let p_4 = @simd.v128_or_(@simd.i64x2_shl(v4, 32), @simd.i64x2_shr_u(v4, 32))
  v4 = p_4
  let p_5 = @simd.v128_or_(@simd.i64x2_shl(v5, 32), @simd.i64x2_shr_u(v5, 32))
  v5 = p_5
  let p_6 = @simd.v128_or_(@simd.i64x2_shl(v6, 32), @simd.i64x2_shr_u(v6, 32))
  v6 = p_6
  let p_7 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  v7 = p_7
  let lo_137 = @simd.i32x4_min_s(v0, v7)
  let hi_138 = @simd.i32x4_max_s(v0, v7)
  v0 = lo_137
  v7 = hi_138
  let lo_139 = @simd.i32x4_min_s(v1, v6)
  let hi_140 = @simd.i32x4_max_s(v1, v6)
  v1 = lo_139
  v6 = hi_140
  let lo_141 = @simd.i32x4_min_s(v2, v5)
  let hi_142 = @simd.i32x4_max_s(v2, v5)
  v2 = lo_141
  v5 = hi_142
  let lo_143 = @simd.i32x4_min_s(v3, v4)
  let hi_144 = @simd.i32x4_max_s(v3, v4)
  v3 = lo_143
  v4 = hi_144
  let p_2 = @simd.v128_or_(@simd.i64x2_shl(v2, 32), @simd.i64x2_shr_u(v2, 32))
  v2 = p_2
  let p_3 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  v3 = p_3
  let lo_145 = @simd.i32x4_min_s(v0, v3)
  let hi_146 = @simd.i32x4_max_s(v0, v3)
  v0 = lo_145
  v3 = hi_146
  let lo_147 = @simd.i32x4_min_s(v1, v2)
  let hi_148 = @simd.i32x4_max_s(v1, v2)
  v1 = lo_147
  v2 = hi_148
  let p_1 = @simd.v128_or_(@simd.i64x2_shl(v1, 32), @simd.i64x2_shr_u(v1, 32))
  v1 = p_1
  let lo_149 = @simd.i32x4_min_s(v0, v1)
  let hi_150 = @simd.i32x4_max_s(v0, v1)
  v0 = lo_149
  v1 = hi_150
  let p_3 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  v3 = p_3
  let lo_151 = @simd.i32x4_min_s(v2, v3)
  let hi_152 = @simd.i32x4_max_s(v2, v3)
  v2 = lo_151
  v3 = hi_152
  let p_6 = @simd.v128_or_(@simd.i64x2_shl(v6, 32), @simd.i64x2_shr_u(v6, 32))
  v6 = p_6
  let p_7 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  v7 = p_7
  let lo_153 = @simd.i32x4_min_s(v4, v7)
  let hi_154 = @simd.i32x4_max_s(v4, v7)
  v4 = lo_153
  v7 = hi_154
  let lo_155 = @simd.i32x4_min_s(v5, v6)
  let hi_156 = @simd.i32x4_max_s(v5, v6)
  v5 = lo_155
  v6 = hi_156
  let p_5 = @simd.v128_or_(@simd.i64x2_shl(v5, 32), @simd.i64x2_shr_u(v5, 32))
  v5 = p_5
  let lo_157 = @simd.i32x4_min_s(v4, v5)
  let hi_158 = @simd.i32x4_max_s(v4, v5)
  v4 = lo_157
  v5 = hi_158
  let p_7 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  v7 = p_7
  let lo_159 = @simd.i32x4_min_s(v6, v7)
  let hi_160 = @simd.i32x4_max_s(v6, v7)
  v6 = lo_159
  v7 = hi_160
  let p_12 = @simd.v128_or_(
    @simd.i64x2_shl(v12, 32),
    @simd.i64x2_shr_u(v12, 32),
  )
  v12 = p_12
  let p_13 = @simd.v128_or_(
    @simd.i64x2_shl(v13, 32),
    @simd.i64x2_shr_u(v13, 32),
  )
  v13 = p_13
  let p_14 = @simd.v128_or_(
    @simd.i64x2_shl(v14, 32),
    @simd.i64x2_shr_u(v14, 32),
  )
  v14 = p_14
  let p_15 = @simd.v128_or_(
    @simd.i64x2_shl(v15, 32),
    @simd.i64x2_shr_u(v15, 32),
  )
  v15 = p_15
  let lo_161 = @simd.i32x4_min_s(v8, v15)
  let hi_162 = @simd.i32x4_max_s(v8, v15)
  v8 = lo_161
  v15 = hi_162
  let lo_163 = @simd.i32x4_min_s(v9, v14)
  let hi_164 = @simd.i32x4_max_s(v9, v14)
  v9 = lo_163
  v14 = hi_164
  let lo_165 = @simd.i32x4_min_s(v10, v13)
  let hi_166 = @simd.i32x4_max_s(v10, v13)
  v10 = lo_165
  v13 = hi_166
  let lo_167 = @simd.i32x4_min_s(v11, v12)
  let hi_168 = @simd.i32x4_max_s(v11, v12)
  v11 = lo_167
  v12 = hi_168
  let p_10 = @simd.v128_or_(
    @simd.i64x2_shl(v10, 32),
    @simd.i64x2_shr_u(v10, 32),
  )
  v10 = p_10
  let p_11 = @simd.v128_or_(
    @simd.i64x2_shl(v11, 32),
    @simd.i64x2_shr_u(v11, 32),
  )
  v11 = p_11
  let lo_169 = @simd.i32x4_min_s(v8, v11)
  let hi_170 = @simd.i32x4_max_s(v8, v11)
  v8 = lo_169
  v11 = hi_170
  let lo_171 = @simd.i32x4_min_s(v9, v10)
  let hi_172 = @simd.i32x4_max_s(v9, v10)
  v9 = lo_171
  v10 = hi_172
  let p_9 = @simd.v128_or_(@simd.i64x2_shl(v9, 32), @simd.i64x2_shr_u(v9, 32))
  v9 = p_9
  let lo_173 = @simd.i32x4_min_s(v8, v9)
  let hi_174 = @simd.i32x4_max_s(v8, v9)
  v8 = lo_173
  v9 = hi_174
  let p_11 = @simd.v128_or_(
    @simd.i64x2_shl(v11, 32),
    @simd.i64x2_shr_u(v11, 32),
  )
  v11 = p_11
  let lo_175 = @simd.i32x4_min_s(v10, v11)
  let hi_176 = @simd.i32x4_max_s(v10, v11)
  v10 = lo_175
  v11 = hi_176
  let p_14 = @simd.v128_or_(
    @simd.i64x2_shl(v14, 32),
    @simd.i64x2_shr_u(v14, 32),
  )
  v14 = p_14
  let p_15 = @simd.v128_or_(
    @simd.i64x2_shl(v15, 32),
    @simd.i64x2_shr_u(v15, 32),
  )
  v15 = p_15
  let lo_177 = @simd.i32x4_min_s(v12, v15)
  let hi_178 = @simd.i32x4_max_s(v12, v15)
  v12 = lo_177
  v15 = hi_178
  let lo_179 = @simd.i32x4_min_s(v13, v14)
  let hi_180 = @simd.i32x4_max_s(v13, v14)
  v13 = lo_179
  v14 = hi_180
  let p_13 = @simd.v128_or_(
    @simd.i64x2_shl(v13, 32),
    @simd.i64x2_shr_u(v13, 32),
  )
  v13 = p_13
  let lo_181 = @simd.i32x4_min_s(v12, v13)
  let hi_182 = @simd.i32x4_max_s(v12, v13)
  v12 = lo_181
  v13 = hi_182
  let p_15 = @simd.v128_or_(
    @simd.i64x2_shl(v15, 32),
    @simd.i64x2_shr_u(v15, 32),
  )
  v15 = p_15
  let lo_183 = @simd.i32x4_min_s(v14, v15)
  let hi_184 = @simd.i32x4_max_s(v14, v15)
  v14 = lo_183
  v15 = hi_184
  let p_185 = @simd.v128_or_(@simd.i64x2_shl(v0, 32), @simd.i64x2_shr_u(v0, 32))
  let mn_186 = @simd.i32x4_min_s(p_185, v0)
  let mx_187 = @simd.i32x4_max_s(p_185, v0)
  v0 = @simd.v128_bitselect(mn_186, mx_187, mask_merge2)
  let p_188 = @simd.v128_or_(@simd.i64x2_shl(v1, 32), @simd.i64x2_shr_u(v1, 32))
  let mn_189 = @simd.i32x4_min_s(p_188, v1)
  let mx_190 = @simd.i32x4_max_s(p_188, v1)
  v1 = @simd.v128_bitselect(mn_189, mx_190, mask_merge2)
  let p_191 = @simd.v128_or_(@simd.i64x2_shl(v2, 32), @simd.i64x2_shr_u(v2, 32))
  let mn_192 = @simd.i32x4_min_s(p_191, v2)
  let mx_193 = @simd.i32x4_max_s(p_191, v2)
  v2 = @simd.v128_bitselect(mn_192, mx_193, mask_merge2)
  let p_194 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  let mn_195 = @simd.i32x4_min_s(p_194, v3)
  let mx_196 = @simd.i32x4_max_s(p_194, v3)
  v3 = @simd.v128_bitselect(mn_195, mx_196, mask_merge2)
  let p_197 = @simd.v128_or_(@simd.i64x2_shl(v4, 32), @simd.i64x2_shr_u(v4, 32))
  let mn_198 = @simd.i32x4_min_s(p_197, v4)
  let mx_199 = @simd.i32x4_max_s(p_197, v4)
  v4 = @simd.v128_bitselect(mn_198, mx_199, mask_merge2)
  let p_200 = @simd.v128_or_(@simd.i64x2_shl(v5, 32), @simd.i64x2_shr_u(v5, 32))
  let mn_201 = @simd.i32x4_min_s(p_200, v5)
  let mx_202 = @simd.i32x4_max_s(p_200, v5)
  v5 = @simd.v128_bitselect(mn_201, mx_202, mask_merge2)
  let p_203 = @simd.v128_or_(@simd.i64x2_shl(v6, 32), @simd.i64x2_shr_u(v6, 32))
  let mn_204 = @simd.i32x4_min_s(p_203, v6)
  let mx_205 = @simd.i32x4_max_s(p_203, v6)
  v6 = @simd.v128_bitselect(mn_204, mx_205, mask_merge2)
  let p_206 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  let mn_207 = @simd.i32x4_min_s(p_206, v7)
  let mx_208 = @simd.i32x4_max_s(p_206, v7)
  v7 = @simd.v128_bitselect(mn_207, mx_208, mask_merge2)
  let p_209 = @simd.v128_or_(@simd.i64x2_shl(v8, 32), @simd.i64x2_shr_u(v8, 32))
  let mn_210 = @simd.i32x4_min_s(p_209, v8)
  let mx_211 = @simd.i32x4_max_s(p_209, v8)
  v8 = @simd.v128_bitselect(mn_210, mx_211, mask_merge2)
  let p_212 = @simd.v128_or_(@simd.i64x2_shl(v9, 32), @simd.i64x2_shr_u(v9, 32))
  let mn_213 = @simd.i32x4_min_s(p_212, v9)
  let mx_214 = @simd.i32x4_max_s(p_212, v9)
  v9 = @simd.v128_bitselect(mn_213, mx_214, mask_merge2)
  let p_215 = @simd.v128_or_(
    @simd.i64x2_shl(v10, 32),
    @simd.i64x2_shr_u(v10, 32),
  )
  let mn_216 = @simd.i32x4_min_s(p_215, v10)
  let mx_217 = @simd.i32x4_max_s(p_215, v10)
  v10 = @simd.v128_bitselect(mn_216, mx_217, mask_merge2)
  let p_218 = @simd.v128_or_(
    @simd.i64x2_shl(v11, 32),
    @simd.i64x2_shr_u(v11, 32),
  )
  let mn_219 = @simd.i32x4_min_s(p_218, v11)
  let mx_220 = @simd.i32x4_max_s(p_218, v11)
  v11 = @simd.v128_bitselect(mn_219, mx_220, mask_merge2)
  let p_221 = @simd.v128_or_(
    @simd.i64x2_shl(v12, 32),
    @simd.i64x2_shr_u(v12, 32),
  )
  let mn_222 = @simd.i32x4_min_s(p_221, v12)
  let mx_223 = @simd.i32x4_max_s(p_221, v12)
  v12 = @simd.v128_bitselect(mn_222, mx_223, mask_merge2)
  let p_224 = @simd.v128_or_(
    @simd.i64x2_shl(v13, 32),
    @simd.i64x2_shr_u(v13, 32),
  )
  let mn_225 = @simd.i32x4_min_s(p_224, v13)
  let mx_226 = @simd.i32x4_max_s(p_224, v13)
  v13 = @simd.v128_bitselect(mn_225, mx_226, mask_merge2)
  let p_227 = @simd.v128_or_(
    @simd.i64x2_shl(v14, 32),
    @simd.i64x2_shr_u(v14, 32),
  )
  let mn_228 = @simd.i32x4_min_s(p_227, v14)
  let mx_229 = @simd.i32x4_max_s(p_227, v14)
  v14 = @simd.v128_bitselect(mn_228, mx_229, mask_merge2)
  let p_230 = @simd.v128_or_(
    @simd.i64x2_shl(v15, 32),
    @simd.i64x2_shr_u(v15, 32),
  )
  let mn_231 = @simd.i32x4_min_s(p_230, v15)
  let mx_232 = @simd.i32x4_max_s(p_230, v15)
  v15 = @simd.v128_bitselect(mn_231, mx_232, mask_merge2)
  let p_8 = v128_from_u64(
    (v128_high_u64(v8) >> 32) | (v128_high_u64(v8) << 32),
    (v128_low_u64(v8) >> 32) | (v128_low_u64(v8) << 32),
  )
  v8 = p_8
  let p_9 = v128_from_u64(
    (v128_high_u64(v9) >> 32) | (v128_high_u64(v9) << 32),
    (v128_low_u64(v9) >> 32) | (v128_low_u64(v9) << 32),
  )
  v9 = p_9
  let p_10 = v128_from_u64(
    (v128_high_u64(v10) >> 32) | (v128_high_u64(v10) << 32),
    (v128_low_u64(v10) >> 32) | (v128_low_u64(v10) << 32),
  )
  v10 = p_10
  let p_11 = v128_from_u64(
    (v128_high_u64(v11) >> 32) | (v128_high_u64(v11) << 32),
    (v128_low_u64(v11) >> 32) | (v128_low_u64(v11) << 32),
  )
  v11 = p_11
  let p_12 = v128_from_u64(
    (v128_high_u64(v12) >> 32) | (v128_high_u64(v12) << 32),
    (v128_low_u64(v12) >> 32) | (v128_low_u64(v12) << 32),
  )
  v12 = p_12
  let p_13 = v128_from_u64(
    (v128_high_u64(v13) >> 32) | (v128_high_u64(v13) << 32),
    (v128_low_u64(v13) >> 32) | (v128_low_u64(v13) << 32),
  )
  v13 = p_13
  let p_14 = v128_from_u64(
    (v128_high_u64(v14) >> 32) | (v128_high_u64(v14) << 32),
    (v128_low_u64(v14) >> 32) | (v128_low_u64(v14) << 32),
  )
  v14 = p_14
  let p_15 = v128_from_u64(
    (v128_high_u64(v15) >> 32) | (v128_high_u64(v15) << 32),
    (v128_low_u64(v15) >> 32) | (v128_low_u64(v15) << 32),
  )
  v15 = p_15
  let lo_233 = @simd.i32x4_min_s(v0, v15)
  let hi_234 = @simd.i32x4_max_s(v0, v15)
  v0 = lo_233
  v15 = hi_234
  let lo_235 = @simd.i32x4_min_s(v1, v14)
  let hi_236 = @simd.i32x4_max_s(v1, v14)
  v1 = lo_235
  v14 = hi_236
  let lo_237 = @simd.i32x4_min_s(v2, v13)
  let hi_238 = @simd.i32x4_max_s(v2, v13)
  v2 = lo_237
  v13 = hi_238
  let lo_239 = @simd.i32x4_min_s(v3, v12)
  let hi_240 = @simd.i32x4_max_s(v3, v12)
  v3 = lo_239
  v12 = hi_240
  let lo_241 = @simd.i32x4_min_s(v4, v11)
  let hi_242 = @simd.i32x4_max_s(v4, v11)
  v4 = lo_241
  v11 = hi_242
  let lo_243 = @simd.i32x4_min_s(v5, v10)
  let hi_244 = @simd.i32x4_max_s(v5, v10)
  v5 = lo_243
  v10 = hi_244
  let lo_245 = @simd.i32x4_min_s(v6, v9)
  let hi_246 = @simd.i32x4_max_s(v6, v9)
  v6 = lo_245
  v9 = hi_246
  let lo_247 = @simd.i32x4_min_s(v7, v8)
  let hi_248 = @simd.i32x4_max_s(v7, v8)
  v7 = lo_247
  v8 = hi_248
  let p_4 = v128_from_u64(
    (v128_high_u64(v4) >> 32) | (v128_high_u64(v4) << 32),
    (v128_low_u64(v4) >> 32) | (v128_low_u64(v4) << 32),
  )
  v4 = p_4
  let p_5 = v128_from_u64(
    (v128_high_u64(v5) >> 32) | (v128_high_u64(v5) << 32),
    (v128_low_u64(v5) >> 32) | (v128_low_u64(v5) << 32),
  )
  v5 = p_5
  let p_6 = v128_from_u64(
    (v128_high_u64(v6) >> 32) | (v128_high_u64(v6) << 32),
    (v128_low_u64(v6) >> 32) | (v128_low_u64(v6) << 32),
  )
  v6 = p_6
  let p_7 = v128_from_u64(
    (v128_high_u64(v7) >> 32) | (v128_high_u64(v7) << 32),
    (v128_low_u64(v7) >> 32) | (v128_low_u64(v7) << 32),
  )
  v7 = p_7
  let lo_249 = @simd.i32x4_min_s(v0, v7)
  let hi_250 = @simd.i32x4_max_s(v0, v7)
  v0 = lo_249
  v7 = hi_250
  let lo_251 = @simd.i32x4_min_s(v1, v6)
  let hi_252 = @simd.i32x4_max_s(v1, v6)
  v1 = lo_251
  v6 = hi_252
  let lo_253 = @simd.i32x4_min_s(v2, v5)
  let hi_254 = @simd.i32x4_max_s(v2, v5)
  v2 = lo_253
  v5 = hi_254
  let lo_255 = @simd.i32x4_min_s(v3, v4)
  let hi_256 = @simd.i32x4_max_s(v3, v4)
  v3 = lo_255
  v4 = hi_256
  let p_2 = v128_from_u64(
    (v128_high_u64(v2) >> 32) | (v128_high_u64(v2) << 32),
    (v128_low_u64(v2) >> 32) | (v128_low_u64(v2) << 32),
  )
  v2 = p_2
  let p_3 = v128_from_u64(
    (v128_high_u64(v3) >> 32) | (v128_high_u64(v3) << 32),
    (v128_low_u64(v3) >> 32) | (v128_low_u64(v3) << 32),
  )
  v3 = p_3
  let lo_257 = @simd.i32x4_min_s(v0, v3)
  let hi_258 = @simd.i32x4_max_s(v0, v3)
  v0 = lo_257
  v3 = hi_258
  let lo_259 = @simd.i32x4_min_s(v1, v2)
  let hi_260 = @simd.i32x4_max_s(v1, v2)
  v1 = lo_259
  v2 = hi_260
  let p_1 = v128_from_u64(
    (v128_high_u64(v1) >> 32) | (v128_high_u64(v1) << 32),
    (v128_low_u64(v1) >> 32) | (v128_low_u64(v1) << 32),
  )
  v1 = p_1
  let lo_261 = @simd.i32x4_min_s(v0, v1)
  let hi_262 = @simd.i32x4_max_s(v0, v1)
  v0 = lo_261
  v1 = hi_262
  let p_3 = v128_from_u64(
    (v128_high_u64(v3) >> 32) | (v128_high_u64(v3) << 32),
    (v128_low_u64(v3) >> 32) | (v128_low_u64(v3) << 32),
  )
  v3 = p_3
  let lo_263 = @simd.i32x4_min_s(v2, v3)
  let hi_264 = @simd.i32x4_max_s(v2, v3)
  v2 = lo_263
  v3 = hi_264
  let p_6 = v128_from_u64(
    (v128_high_u64(v6) >> 32) | (v128_high_u64(v6) << 32),
    (v128_low_u64(v6) >> 32) | (v128_low_u64(v6) << 32),
  )
  v6 = p_6
  let p_7 = v128_from_u64(
    (v128_high_u64(v7) >> 32) | (v128_high_u64(v7) << 32),
    (v128_low_u64(v7) >> 32) | (v128_low_u64(v7) << 32),
  )
  v7 = p_7
  let lo_265 = @simd.i32x4_min_s(v4, v7)
  let hi_266 = @simd.i32x4_max_s(v4, v7)
  v4 = lo_265
  v7 = hi_266
  let lo_267 = @simd.i32x4_min_s(v5, v6)
  let hi_268 = @simd.i32x4_max_s(v5, v6)
  v5 = lo_267
  v6 = hi_268
  let p_5 = v128_from_u64(
    (v128_high_u64(v5) >> 32) | (v128_high_u64(v5) << 32),
    (v128_low_u64(v5) >> 32) | (v128_low_u64(v5) << 32),
  )
  v5 = p_5
  let lo_269 = @simd.i32x4_min_s(v4, v5)
  let hi_270 = @simd.i32x4_max_s(v4, v5)
  v4 = lo_269
  v5 = hi_270
  let p_7 = v128_from_u64(
    (v128_high_u64(v7) >> 32) | (v128_high_u64(v7) << 32),
    (v128_low_u64(v7) >> 32) | (v128_low_u64(v7) << 32),
  )
  v7 = p_7
  let lo_271 = @simd.i32x4_min_s(v6, v7)
  let hi_272 = @simd.i32x4_max_s(v6, v7)
  v6 = lo_271
  v7 = hi_272
  let p_12 = v128_from_u64(
    (v128_high_u64(v12) >> 32) | (v128_high_u64(v12) << 32),
    (v128_low_u64(v12) >> 32) | (v128_low_u64(v12) << 32),
  )
  v12 = p_12
  let p_13 = v128_from_u64(
    (v128_high_u64(v13) >> 32) | (v128_high_u64(v13) << 32),
    (v128_low_u64(v13) >> 32) | (v128_low_u64(v13) << 32),
  )
  v13 = p_13
  let p_14 = v128_from_u64(
    (v128_high_u64(v14) >> 32) | (v128_high_u64(v14) << 32),
    (v128_low_u64(v14) >> 32) | (v128_low_u64(v14) << 32),
  )
  v14 = p_14
  let p_15 = v128_from_u64(
    (v128_high_u64(v15) >> 32) | (v128_high_u64(v15) << 32),
    (v128_low_u64(v15) >> 32) | (v128_low_u64(v15) << 32),
  )
  v15 = p_15
  let lo_273 = @simd.i32x4_min_s(v8, v15)
  let hi_274 = @simd.i32x4_max_s(v8, v15)
  v8 = lo_273
  v15 = hi_274
  let lo_275 = @simd.i32x4_min_s(v9, v14)
  let hi_276 = @simd.i32x4_max_s(v9, v14)
  v9 = lo_275
  v14 = hi_276
  let lo_277 = @simd.i32x4_min_s(v10, v13)
  let hi_278 = @simd.i32x4_max_s(v10, v13)
  v10 = lo_277
  v13 = hi_278
  let lo_279 = @simd.i32x4_min_s(v11, v12)
  let hi_280 = @simd.i32x4_max_s(v11, v12)
  v11 = lo_279
  v12 = hi_280
  let p_10 = v128_from_u64(
    (v128_high_u64(v10) >> 32) | (v128_high_u64(v10) << 32),
    (v128_low_u64(v10) >> 32) | (v128_low_u64(v10) << 32),
  )
  v10 = p_10
  let p_11 = v128_from_u64(
    (v128_high_u64(v11) >> 32) | (v128_high_u64(v11) << 32),
    (v128_low_u64(v11) >> 32) | (v128_low_u64(v11) << 32),
  )
  v11 = p_11
  let lo_281 = @simd.i32x4_min_s(v8, v11)
  let hi_282 = @simd.i32x4_max_s(v8, v11)
  v8 = lo_281
  v11 = hi_282
  let lo_283 = @simd.i32x4_min_s(v9, v10)
  let hi_284 = @simd.i32x4_max_s(v9, v10)
  v9 = lo_283
  v10 = hi_284
  let p_9 = v128_from_u64(
    (v128_high_u64(v9) >> 32) | (v128_high_u64(v9) << 32),
    (v128_low_u64(v9) >> 32) | (v128_low_u64(v9) << 32),
  )
  v9 = p_9
  let lo_285 = @simd.i32x4_min_s(v8, v9)
  let hi_286 = @simd.i32x4_max_s(v8, v9)
  v8 = lo_285
  v9 = hi_286
  let p_11 = v128_from_u64(
    (v128_high_u64(v11) >> 32) | (v128_high_u64(v11) << 32),
    (v128_low_u64(v11) >> 32) | (v128_low_u64(v11) << 32),
  )
  v11 = p_11
  let lo_287 = @simd.i32x4_min_s(v10, v11)
  let hi_288 = @simd.i32x4_max_s(v10, v11)
  v10 = lo_287
  v11 = hi_288
  let p_14 = v128_from_u64(
    (v128_high_u64(v14) >> 32) | (v128_high_u64(v14) << 32),
    (v128_low_u64(v14) >> 32) | (v128_low_u64(v14) << 32),
  )
  v14 = p_14
  let p_15 = v128_from_u64(
    (v128_high_u64(v15) >> 32) | (v128_high_u64(v15) << 32),
    (v128_low_u64(v15) >> 32) | (v128_low_u64(v15) << 32),
  )
  v15 = p_15
  let lo_289 = @simd.i32x4_min_s(v12, v15)
  let hi_290 = @simd.i32x4_max_s(v12, v15)
  v12 = lo_289
  v15 = hi_290
  let lo_291 = @simd.i32x4_min_s(v13, v14)
  let hi_292 = @simd.i32x4_max_s(v13, v14)
  v13 = lo_291
  v14 = hi_292
  let p_13 = v128_from_u64(
    (v128_high_u64(v13) >> 32) | (v128_high_u64(v13) << 32),
    (v128_low_u64(v13) >> 32) | (v128_low_u64(v13) << 32),
  )
  v13 = p_13
  let lo_293 = @simd.i32x4_min_s(v12, v13)
  let hi_294 = @simd.i32x4_max_s(v12, v13)
  v12 = lo_293
  v13 = hi_294
  let p_15 = v128_from_u64(
    (v128_high_u64(v15) >> 32) | (v128_high_u64(v15) << 32),
    (v128_low_u64(v15) >> 32) | (v128_low_u64(v15) << 32),
  )
  v15 = p_15
  let lo_295 = @simd.i32x4_min_s(v14, v15)
  let hi_296 = @simd.i32x4_max_s(v14, v15)
  v14 = lo_295
  v15 = hi_296
  let p_297 = v128_from_u64(
    (v128_high_u64(v0) >> 32) | (v128_high_u64(v0) << 32),
    (v128_low_u64(v0) >> 32) | (v128_low_u64(v0) << 32),
  )
  let mn_298 = @simd.i32x4_min_s(p_297, v0)
  let mx_299 = @simd.i32x4_max_s(p_297, v0)
  v0 = @simd.v128_bitselect(mn_298, mx_299, mask_merge4)
  let p_300 = v128_from_u64(
    (v128_high_u64(v1) >> 32) | (v128_high_u64(v1) << 32),
    (v128_low_u64(v1) >> 32) | (v128_low_u64(v1) << 32),
  )
  let mn_301 = @simd.i32x4_min_s(p_300, v1)
  let mx_302 = @simd.i32x4_max_s(p_300, v1)
  v1 = @simd.v128_bitselect(mn_301, mx_302, mask_merge4)
  let p_303 = v128_from_u64(
    (v128_high_u64(v2) >> 32) | (v128_high_u64(v2) << 32),
    (v128_low_u64(v2) >> 32) | (v128_low_u64(v2) << 32),
  )
  let mn_304 = @simd.i32x4_min_s(p_303, v2)
  let mx_305 = @simd.i32x4_max_s(p_303, v2)
  v2 = @simd.v128_bitselect(mn_304, mx_305, mask_merge4)
  let p_306 = v128_from_u64(
    (v128_high_u64(v3) >> 32) | (v128_high_u64(v3) << 32),
    (v128_low_u64(v3) >> 32) | (v128_low_u64(v3) << 32),
  )
  let mn_307 = @simd.i32x4_min_s(p_306, v3)
  let mx_308 = @simd.i32x4_max_s(p_306, v3)
  v3 = @simd.v128_bitselect(mn_307, mx_308, mask_merge4)
  let p_309 = v128_from_u64(
    (v128_high_u64(v4) >> 32) | (v128_high_u64(v4) << 32),
    (v128_low_u64(v4) >> 32) | (v128_low_u64(v4) << 32),
  )
  let mn_310 = @simd.i32x4_min_s(p_309, v4)
  let mx_311 = @simd.i32x4_max_s(p_309, v4)
  v4 = @simd.v128_bitselect(mn_310, mx_311, mask_merge4)
  let p_312 = v128_from_u64(
    (v128_high_u64(v5) >> 32) | (v128_high_u64(v5) << 32),
    (v128_low_u64(v5) >> 32) | (v128_low_u64(v5) << 32),
  )
  let mn_313 = @simd.i32x4_min_s(p_312, v5)
  let mx_314 = @simd.i32x4_max_s(p_312, v5)
  v5 = @simd.v128_bitselect(mn_313, mx_314, mask_merge4)
  let p_315 = v128_from_u64(
    (v128_high_u64(v6) >> 32) | (v128_high_u64(v6) << 32),
    (v128_low_u64(v6) >> 32) | (v128_low_u64(v6) << 32),
  )
  let mn_316 = @simd.i32x4_min_s(p_315, v6)
  let mx_317 = @simd.i32x4_max_s(p_315, v6)
  v6 = @simd.v128_bitselect(mn_316, mx_317, mask_merge4)
  let p_318 = v128_from_u64(
    (v128_high_u64(v7) >> 32) | (v128_high_u64(v7) << 32),
    (v128_low_u64(v7) >> 32) | (v128_low_u64(v7) << 32),
  )
  let mn_319 = @simd.i32x4_min_s(p_318, v7)
  let mx_320 = @simd.i32x4_max_s(p_318, v7)
  v7 = @simd.v128_bitselect(mn_319, mx_320, mask_merge4)
  let p_321 = v128_from_u64(
    (v128_high_u64(v8) >> 32) | (v128_high_u64(v8) << 32),
    (v128_low_u64(v8) >> 32) | (v128_low_u64(v8) << 32),
  )
  let mn_322 = @simd.i32x4_min_s(p_321, v8)
  let mx_323 = @simd.i32x4_max_s(p_321, v8)
  v8 = @simd.v128_bitselect(mn_322, mx_323, mask_merge4)
  let p_324 = v128_from_u64(
    (v128_high_u64(v9) >> 32) | (v128_high_u64(v9) << 32),
    (v128_low_u64(v9) >> 32) | (v128_low_u64(v9) << 32),
  )
  let mn_325 = @simd.i32x4_min_s(p_324, v9)
  let mx_326 = @simd.i32x4_max_s(p_324, v9)
  v9 = @simd.v128_bitselect(mn_325, mx_326, mask_merge4)
  let p_327 = v128_from_u64(
    (v128_high_u64(v10) >> 32) | (v128_high_u64(v10) << 32),
    (v128_low_u64(v10) >> 32) | (v128_low_u64(v10) << 32),
  )
  let mn_328 = @simd.i32x4_min_s(p_327, v10)
  let mx_329 = @simd.i32x4_max_s(p_327, v10)
  v10 = @simd.v128_bitselect(mn_328, mx_329, mask_merge4)
  let p_330 = v128_from_u64(
    (v128_high_u64(v11) >> 32) | (v128_high_u64(v11) << 32),
    (v128_low_u64(v11) >> 32) | (v128_low_u64(v11) << 32),
  )
  let mn_331 = @simd.i32x4_min_s(p_330, v11)
  let mx_332 = @simd.i32x4_max_s(p_330, v11)
  v11 = @simd.v128_bitselect(mn_331, mx_332, mask_merge4)
  let p_333 = v128_from_u64(
    (v128_high_u64(v12) >> 32) | (v128_high_u64(v12) << 32),
    (v128_low_u64(v12) >> 32) | (v128_low_u64(v12) << 32),
  )
  let mn_334 = @simd.i32x4_min_s(p_333, v12)
  let mx_335 = @simd.i32x4_max_s(p_333, v12)
  v12 = @simd.v128_bitselect(mn_334, mx_335, mask_merge4)
  let p_336 = v128_from_u64(
    (v128_high_u64(v13) >> 32) | (v128_high_u64(v13) << 32),
    (v128_low_u64(v13) >> 32) | (v128_low_u64(v13) << 32),
  )
  let mn_337 = @simd.i32x4_min_s(p_336, v13)
  let mx_338 = @simd.i32x4_max_s(p_336, v13)
  v13 = @simd.v128_bitselect(mn_337, mx_338, mask_merge4)
  let p_339 = v128_from_u64(
    (v128_high_u64(v14) >> 32) | (v128_high_u64(v14) << 32),
    (v128_low_u64(v14) >> 32) | (v128_low_u64(v14) << 32),
  )
  let mn_340 = @simd.i32x4_min_s(p_339, v14)
  let mx_341 = @simd.i32x4_max_s(p_339, v14)
  v14 = @simd.v128_bitselect(mn_340, mx_341, mask_merge4)
  let p_342 = v128_from_u64(
    (v128_high_u64(v15) >> 32) | (v128_high_u64(v15) << 32),
    (v128_low_u64(v15) >> 32) | (v128_low_u64(v15) << 32),
  )
  let mn_343 = @simd.i32x4_min_s(p_342, v15)
  let mx_344 = @simd.i32x4_max_s(p_342, v15)
  v15 = @simd.v128_bitselect(mn_343, mx_344, mask_merge4)
  let p_345 = @simd.v128_or_(@simd.i64x2_shl(v0, 32), @simd.i64x2_shr_u(v0, 32))
  let mn_346 = @simd.i32x4_min_s(p_345, v0)
  let mx_347 = @simd.i32x4_max_s(p_345, v0)
  v0 = @simd.v128_bitselect(mn_346, mx_347, mask_merge2)
  let p_348 = @simd.v128_or_(@simd.i64x2_shl(v1, 32), @simd.i64x2_shr_u(v1, 32))
  let mn_349 = @simd.i32x4_min_s(p_348, v1)
  let mx_350 = @simd.i32x4_max_s(p_348, v1)
  v1 = @simd.v128_bitselect(mn_349, mx_350, mask_merge2)
  let p_351 = @simd.v128_or_(@simd.i64x2_shl(v2, 32), @simd.i64x2_shr_u(v2, 32))
  let mn_352 = @simd.i32x4_min_s(p_351, v2)
  let mx_353 = @simd.i32x4_max_s(p_351, v2)
  v2 = @simd.v128_bitselect(mn_352, mx_353, mask_merge2)
  let p_354 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  let mn_355 = @simd.i32x4_min_s(p_354, v3)
  let mx_356 = @simd.i32x4_max_s(p_354, v3)
  v3 = @simd.v128_bitselect(mn_355, mx_356, mask_merge2)
  let p_357 = @simd.v128_or_(@simd.i64x2_shl(v4, 32), @simd.i64x2_shr_u(v4, 32))
  let mn_358 = @simd.i32x4_min_s(p_357, v4)
  let mx_359 = @simd.i32x4_max_s(p_357, v4)
  v4 = @simd.v128_bitselect(mn_358, mx_359, mask_merge2)
  let p_360 = @simd.v128_or_(@simd.i64x2_shl(v5, 32), @simd.i64x2_shr_u(v5, 32))
  let mn_361 = @simd.i32x4_min_s(p_360, v5)
  let mx_362 = @simd.i32x4_max_s(p_360, v5)
  v5 = @simd.v128_bitselect(mn_361, mx_362, mask_merge2)
  let p_363 = @simd.v128_or_(@simd.i64x2_shl(v6, 32), @simd.i64x2_shr_u(v6, 32))
  let mn_364 = @simd.i32x4_min_s(p_363, v6)
  let mx_365 = @simd.i32x4_max_s(p_363, v6)
  v6 = @simd.v128_bitselect(mn_364, mx_365, mask_merge2)
  let p_366 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  let mn_367 = @simd.i32x4_min_s(p_366, v7)
  let mx_368 = @simd.i32x4_max_s(p_366, v7)
  v7 = @simd.v128_bitselect(mn_367, mx_368, mask_merge2)
  let p_369 = @simd.v128_or_(@simd.i64x2_shl(v8, 32), @simd.i64x2_shr_u(v8, 32))
  let mn_370 = @simd.i32x4_min_s(p_369, v8)
  let mx_371 = @simd.i32x4_max_s(p_369, v8)
  v8 = @simd.v128_bitselect(mn_370, mx_371, mask_merge2)
  let p_372 = @simd.v128_or_(@simd.i64x2_shl(v9, 32), @simd.i64x2_shr_u(v9, 32))
  let mn_373 = @simd.i32x4_min_s(p_372, v9)
  let mx_374 = @simd.i32x4_max_s(p_372, v9)
  v9 = @simd.v128_bitselect(mn_373, mx_374, mask_merge2)
  let p_375 = @simd.v128_or_(
    @simd.i64x2_shl(v10, 32),
    @simd.i64x2_shr_u(v10, 32),
  )
  let mn_376 = @simd.i32x4_min_s(p_375, v10)
  let mx_377 = @simd.i32x4_max_s(p_375, v10)
  v10 = @simd.v128_bitselect(mn_376, mx_377, mask_merge2)
  let p_378 = @simd.v128_or_(
    @simd.i64x2_shl(v11, 32),
    @simd.i64x2_shr_u(v11, 32),
  )
  let mn_379 = @simd.i32x4_min_s(p_378, v11)
  let mx_380 = @simd.i32x4_max_s(p_378, v11)
  v11 = @simd.v128_bitselect(mn_379, mx_380, mask_merge2)
  let p_381 = @simd.v128_or_(
    @simd.i64x2_shl(v12, 32),
    @simd.i64x2_shr_u(v12, 32),
  )
  let mn_382 = @simd.i32x4_min_s(p_381, v12)
  let mx_383 = @simd.i32x4_max_s(p_381, v12)
  v12 = @simd.v128_bitselect(mn_382, mx_383, mask_merge2)
  let p_384 = @simd.v128_or_(
    @simd.i64x2_shl(v13, 32),
    @simd.i64x2_shr_u(v13, 32),
  )
  let mn_385 = @simd.i32x4_min_s(p_384, v13)
  let mx_386 = @simd.i32x4_max_s(p_384, v13)
  v13 = @simd.v128_bitselect(mn_385, mx_386, mask_merge2)
  let p_387 = @simd.v128_or_(
    @simd.i64x2_shl(v14, 32),
    @simd.i64x2_shr_u(v14, 32),
  )
  let mn_388 = @simd.i32x4_min_s(p_387, v14)
  let mx_389 = @simd.i32x4_max_s(p_387, v14)
  v14 = @simd.v128_bitselect(mn_388, mx_389, mask_merge2)
  let p_390 = @simd.v128_or_(
    @simd.i64x2_shl(v15, 32),
    @simd.i64x2_shr_u(v15, 32),
  )
  let mn_391 = @simd.i32x4_min_s(p_390, v15)
  let mx_392 = @simd.i32x4_max_s(p_390, v15)
  v15 = @simd.v128_bitselect(mn_391, mx_392, mask_merge2)
  let s0 = @simd.v128_xor(v0, sign_flip)
  data.unsafe_set(off + 0, v128_low_u64(s0).to_uint())
  data.unsafe_set(off + 1, (v128_low_u64(s0) >> 32).to_uint())
  data.unsafe_set(off + 2, v128_high_u64(s0).to_uint())
  data.unsafe_set(off + 3, (v128_high_u64(s0) >> 32).to_uint())
  let s1 = @simd.v128_xor(v1, sign_flip)
  data.unsafe_set(off + 4, v128_low_u64(s1).to_uint())
  data.unsafe_set(off + 5, (v128_low_u64(s1) >> 32).to_uint())
  data.unsafe_set(off + 6, v128_high_u64(s1).to_uint())
  data.unsafe_set(off + 7, (v128_high_u64(s1) >> 32).to_uint())
  let s2 = @simd.v128_xor(v2, sign_flip)
  data.unsafe_set(off + 8, v128_low_u64(s2).to_uint())
  data.unsafe_set(off + 9, (v128_low_u64(s2) >> 32).to_uint())
  data.unsafe_set(off + 10, v128_high_u64(s2).to_uint())
  data.unsafe_set(off + 11, (v128_high_u64(s2) >> 32).to_uint())
  let s3 = @simd.v128_xor(v3, sign_flip)
  data.unsafe_set(off + 12, v128_low_u64(s3).to_uint())
  data.unsafe_set(off + 13, (v128_low_u64(s3) >> 32).to_uint())
  data.unsafe_set(off + 14, v128_high_u64(s3).to_uint())
  data.unsafe_set(off + 15, (v128_high_u64(s3) >> 32).to_uint())
  let s4 = @simd.v128_xor(v4, sign_flip)
  data.unsafe_set(off + 16, v128_low_u64(s4).to_uint())
  data.unsafe_set(off + 17, (v128_low_u64(s4) >> 32).to_uint())
  data.unsafe_set(off + 18, v128_high_u64(s4).to_uint())
  data.unsafe_set(off + 19, (v128_high_u64(s4) >> 32).to_uint())
  let s5 = @simd.v128_xor(v5, sign_flip)
  data.unsafe_set(off + 20, v128_low_u64(s5).to_uint())
  data.unsafe_set(off + 21, (v128_low_u64(s5) >> 32).to_uint())
  data.unsafe_set(off + 22, v128_high_u64(s5).to_uint())
  data.unsafe_set(off + 23, (v128_high_u64(s5) >> 32).to_uint())
  let s6 = @simd.v128_xor(v6, sign_flip)
  data.unsafe_set(off + 24, v128_low_u64(s6).to_uint())
  data.unsafe_set(off + 25, (v128_low_u64(s6) >> 32).to_uint())
  data.unsafe_set(off + 26, v128_high_u64(s6).to_uint())
  data.unsafe_set(off + 27, (v128_high_u64(s6) >> 32).to_uint())
  let s7 = @simd.v128_xor(v7, sign_flip)
  data.unsafe_set(off + 28, v128_low_u64(s7).to_uint())
  data.unsafe_set(off + 29, (v128_low_u64(s7) >> 32).to_uint())
  data.unsafe_set(off + 30, v128_high_u64(s7).to_uint())
  data.unsafe_set(off + 31, (v128_high_u64(s7) >> 32).to_uint())
  let s8 = @simd.v128_xor(v8, sign_flip)
  data.unsafe_set(off + 32, v128_low_u64(s8).to_uint())
  data.unsafe_set(off + 33, (v128_low_u64(s8) >> 32).to_uint())
  data.unsafe_set(off + 34, v128_high_u64(s8).to_uint())
  data.unsafe_set(off + 35, (v128_high_u64(s8) >> 32).to_uint())
  let s9 = @simd.v128_xor(v9, sign_flip)
  data.unsafe_set(off + 36, v128_low_u64(s9).to_uint())
  data.unsafe_set(off + 37, (v128_low_u64(s9) >> 32).to_uint())
  data.unsafe_set(off + 38, v128_high_u64(s9).to_uint())
  data.unsafe_set(off + 39, (v128_high_u64(s9) >> 32).to_uint())
  let s10 = @simd.v128_xor(v10, sign_flip)
  data.unsafe_set(off + 40, v128_low_u64(s10).to_uint())
  data.unsafe_set(off + 41, (v128_low_u64(s10) >> 32).to_uint())
  data.unsafe_set(off + 42, v128_high_u64(s10).to_uint())
  data.unsafe_set(off + 43, (v128_high_u64(s10) >> 32).to_uint())
  let s11 = @simd.v128_xor(v11, sign_flip)
  data.unsafe_set(off + 44, v128_low_u64(s11).to_uint())
  data.unsafe_set(off + 45, (v128_low_u64(s11) >> 32).to_uint())
  data.unsafe_set(off + 46, v128_high_u64(s11).to_uint())
  data.unsafe_set(off + 47, (v128_high_u64(s11) >> 32).to_uint())
  let s12 = @simd.v128_xor(v12, sign_flip)
  data.unsafe_set(off + 48, v128_low_u64(s12).to_uint())
  data.unsafe_set(off + 49, (v128_low_u64(s12) >> 32).to_uint())
  data.unsafe_set(off + 50, v128_high_u64(s12).to_uint())
  data.unsafe_set(off + 51, (v128_high_u64(s12) >> 32).to_uint())
  let s13 = @simd.v128_xor(v13, sign_flip)
  data.unsafe_set(off + 52, v128_low_u64(s13).to_uint())
  data.unsafe_set(off + 53, (v128_low_u64(s13) >> 32).to_uint())
  data.unsafe_set(off + 54, v128_high_u64(s13).to_uint())
  data.unsafe_set(off + 55, (v128_high_u64(s13) >> 32).to_uint())
  let s14 = @simd.v128_xor(v14, sign_flip)
  data.unsafe_set(off + 56, v128_low_u64(s14).to_uint())
  data.unsafe_set(off + 57, (v128_low_u64(s14) >> 32).to_uint())
  data.unsafe_set(off + 58, v128_high_u64(s14).to_uint())
  data.unsafe_set(off + 59, (v128_high_u64(s14) >> 32).to_uint())
  let s15 = @simd.v128_xor(v15, sign_flip)
  data.unsafe_set(off + 60, v128_low_u64(s15).to_uint())
  data.unsafe_set(off + 61, (v128_low_u64(s15) >> 32).to_uint())
  data.unsafe_set(off + 62, v128_high_u64(s15).to_uint())
  data.unsafe_set(off + 63, (v128_high_u64(s15) >> 32).to_uint())
}

///|
/// Sorts `128` contiguous elements in `Int32` ascending order starting at
/// index `off` in place using a straight-line `128`-element network adapted
/// from upstream `sort_vectors` (`numVecs = 32`, `numlanes = 4`: initial
/// column schedule from `optimal_sort_32` followed by `merge_n_vec` from
/// `xss-network-qsort.hpp`). Caller guarantees `0 <= off` and
/// `off + 128 <= data.length()`.
fn net_i32_b128(data : Array[Int32], off : Int32) -> Unit {
  let mask_merge2 = @simd.i32x4_const(0xFFFFFFFFU, 0U, 0xFFFFFFFFU, 0U)
  let mask_merge4 = @simd.i32x4_const(0xFFFFFFFFU, 0xFFFFFFFFU, 0U, 0U)
  let mut v0 : V128 = v128_from_u64(
    data.unsafe_get(off + 0).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 1).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 2).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 3).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v1 : V128 = v128_from_u64(
    data.unsafe_get(off + 4).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 5).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 6).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 7).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v2 : V128 = v128_from_u64(
    data.unsafe_get(off + 8).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 9).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 10).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 11).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v3 : V128 = v128_from_u64(
    data.unsafe_get(off + 12).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 13).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 14).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 15).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v4 : V128 = v128_from_u64(
    data.unsafe_get(off + 16).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 17).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 18).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 19).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v5 : V128 = v128_from_u64(
    data.unsafe_get(off + 20).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 21).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 22).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 23).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v6 : V128 = v128_from_u64(
    data.unsafe_get(off + 24).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 25).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 26).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 27).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v7 : V128 = v128_from_u64(
    data.unsafe_get(off + 28).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 29).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 30).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 31).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v8 : V128 = v128_from_u64(
    data.unsafe_get(off + 32).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 33).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 34).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 35).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v9 : V128 = v128_from_u64(
    data.unsafe_get(off + 36).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 37).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 38).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 39).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v10 : V128 = v128_from_u64(
    data.unsafe_get(off + 40).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 41).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 42).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 43).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v11 : V128 = v128_from_u64(
    data.unsafe_get(off + 44).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 45).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 46).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 47).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v12 : V128 = v128_from_u64(
    data.unsafe_get(off + 48).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 49).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 50).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 51).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v13 : V128 = v128_from_u64(
    data.unsafe_get(off + 52).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 53).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 54).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 55).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v14 : V128 = v128_from_u64(
    data.unsafe_get(off + 56).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 57).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 58).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 59).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v15 : V128 = v128_from_u64(
    data.unsafe_get(off + 60).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 61).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 62).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 63).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v16 : V128 = v128_from_u64(
    data.unsafe_get(off + 64).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 65).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 66).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 67).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v17 : V128 = v128_from_u64(
    data.unsafe_get(off + 68).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 69).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 70).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 71).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v18 : V128 = v128_from_u64(
    data.unsafe_get(off + 72).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 73).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 74).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 75).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v19 : V128 = v128_from_u64(
    data.unsafe_get(off + 76).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 77).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 78).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 79).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v20 : V128 = v128_from_u64(
    data.unsafe_get(off + 80).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 81).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 82).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 83).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v21 : V128 = v128_from_u64(
    data.unsafe_get(off + 84).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 85).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 86).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 87).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v22 : V128 = v128_from_u64(
    data.unsafe_get(off + 88).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 89).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 90).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 91).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v23 : V128 = v128_from_u64(
    data.unsafe_get(off + 92).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 93).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 94).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 95).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v24 : V128 = v128_from_u64(
    data.unsafe_get(off + 96).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 97).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 98).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 99).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v25 : V128 = v128_from_u64(
    data.unsafe_get(off + 100).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 101).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 102).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 103).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v26 : V128 = v128_from_u64(
    data.unsafe_get(off + 104).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 105).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 106).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 107).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v27 : V128 = v128_from_u64(
    data.unsafe_get(off + 108).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 109).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 110).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 111).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v28 : V128 = v128_from_u64(
    data.unsafe_get(off + 112).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 113).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 114).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 115).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v29 : V128 = v128_from_u64(
    data.unsafe_get(off + 116).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 117).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 118).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 119).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v30 : V128 = v128_from_u64(
    data.unsafe_get(off + 120).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 121).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 122).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 123).reinterpret_as_uint().to_uint64() << 32),
  )
  let mut v31 : V128 = v128_from_u64(
    data.unsafe_get(off + 124).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 125).reinterpret_as_uint().to_uint64() << 32),
    data.unsafe_get(off + 126).reinterpret_as_uint().to_uint64() |
    (data.unsafe_get(off + 127).reinterpret_as_uint().to_uint64() << 32),
  )
  let lo_1 = @simd.i32x4_min_s(v0, v1)
  let hi_2 = @simd.i32x4_max_s(v0, v1)
  v0 = lo_1
  v1 = hi_2
  let lo_3 = @simd.i32x4_min_s(v2, v3)
  let hi_4 = @simd.i32x4_max_s(v2, v3)
  v2 = lo_3
  v3 = hi_4
  let lo_5 = @simd.i32x4_min_s(v4, v5)
  let hi_6 = @simd.i32x4_max_s(v4, v5)
  v4 = lo_5
  v5 = hi_6
  let lo_7 = @simd.i32x4_min_s(v6, v7)
  let hi_8 = @simd.i32x4_max_s(v6, v7)
  v6 = lo_7
  v7 = hi_8
  let lo_9 = @simd.i32x4_min_s(v8, v9)
  let hi_10 = @simd.i32x4_max_s(v8, v9)
  v8 = lo_9
  v9 = hi_10
  let lo_11 = @simd.i32x4_min_s(v10, v11)
  let hi_12 = @simd.i32x4_max_s(v10, v11)
  v10 = lo_11
  v11 = hi_12
  let lo_13 = @simd.i32x4_min_s(v12, v13)
  let hi_14 = @simd.i32x4_max_s(v12, v13)
  v12 = lo_13
  v13 = hi_14
  let lo_15 = @simd.i32x4_min_s(v14, v15)
  let hi_16 = @simd.i32x4_max_s(v14, v15)
  v14 = lo_15
  v15 = hi_16
  let lo_17 = @simd.i32x4_min_s(v16, v17)
  let hi_18 = @simd.i32x4_max_s(v16, v17)
  v16 = lo_17
  v17 = hi_18
  let lo_19 = @simd.i32x4_min_s(v18, v19)
  let hi_20 = @simd.i32x4_max_s(v18, v19)
  v18 = lo_19
  v19 = hi_20
  let lo_21 = @simd.i32x4_min_s(v20, v21)
  let hi_22 = @simd.i32x4_max_s(v20, v21)
  v20 = lo_21
  v21 = hi_22
  let lo_23 = @simd.i32x4_min_s(v22, v23)
  let hi_24 = @simd.i32x4_max_s(v22, v23)
  v22 = lo_23
  v23 = hi_24
  let lo_25 = @simd.i32x4_min_s(v24, v25)
  let hi_26 = @simd.i32x4_max_s(v24, v25)
  v24 = lo_25
  v25 = hi_26
  let lo_27 = @simd.i32x4_min_s(v26, v27)
  let hi_28 = @simd.i32x4_max_s(v26, v27)
  v26 = lo_27
  v27 = hi_28
  let lo_29 = @simd.i32x4_min_s(v28, v29)
  let hi_30 = @simd.i32x4_max_s(v28, v29)
  v28 = lo_29
  v29 = hi_30
  let lo_31 = @simd.i32x4_min_s(v30, v31)
  let hi_32 = @simd.i32x4_max_s(v30, v31)
  v30 = lo_31
  v31 = hi_32
  let lo_33 = @simd.i32x4_min_s(v0, v2)
  let hi_34 = @simd.i32x4_max_s(v0, v2)
  v0 = lo_33
  v2 = hi_34
  let lo_35 = @simd.i32x4_min_s(v1, v3)
  let hi_36 = @simd.i32x4_max_s(v1, v3)
  v1 = lo_35
  v3 = hi_36
  let lo_37 = @simd.i32x4_min_s(v4, v6)
  let hi_38 = @simd.i32x4_max_s(v4, v6)
  v4 = lo_37
  v6 = hi_38
  let lo_39 = @simd.i32x4_min_s(v5, v7)
  let hi_40 = @simd.i32x4_max_s(v5, v7)
  v5 = lo_39
  v7 = hi_40
  let lo_41 = @simd.i32x4_min_s(v8, v10)
  let hi_42 = @simd.i32x4_max_s(v8, v10)
  v8 = lo_41
  v10 = hi_42
  let lo_43 = @simd.i32x4_min_s(v9, v11)
  let hi_44 = @simd.i32x4_max_s(v9, v11)
  v9 = lo_43
  v11 = hi_44
  let lo_45 = @simd.i32x4_min_s(v12, v14)
  let hi_46 = @simd.i32x4_max_s(v12, v14)
  v12 = lo_45
  v14 = hi_46
  let lo_47 = @simd.i32x4_min_s(v13, v15)
  let hi_48 = @simd.i32x4_max_s(v13, v15)
  v13 = lo_47
  v15 = hi_48
  let lo_49 = @simd.i32x4_min_s(v16, v18)
  let hi_50 = @simd.i32x4_max_s(v16, v18)
  v16 = lo_49
  v18 = hi_50
  let lo_51 = @simd.i32x4_min_s(v17, v19)
  let hi_52 = @simd.i32x4_max_s(v17, v19)
  v17 = lo_51
  v19 = hi_52
  let lo_53 = @simd.i32x4_min_s(v20, v22)
  let hi_54 = @simd.i32x4_max_s(v20, v22)
  v20 = lo_53
  v22 = hi_54
  let lo_55 = @simd.i32x4_min_s(v21, v23)
  let hi_56 = @simd.i32x4_max_s(v21, v23)
  v21 = lo_55
  v23 = hi_56
  let lo_57 = @simd.i32x4_min_s(v24, v26)
  let hi_58 = @simd.i32x4_max_s(v24, v26)
  v24 = lo_57
  v26 = hi_58
  let lo_59 = @simd.i32x4_min_s(v25, v27)
  let hi_60 = @simd.i32x4_max_s(v25, v27)
  v25 = lo_59
  v27 = hi_60
  let lo_61 = @simd.i32x4_min_s(v28, v30)
  let hi_62 = @simd.i32x4_max_s(v28, v30)
  v28 = lo_61
  v30 = hi_62
  let lo_63 = @simd.i32x4_min_s(v29, v31)
  let hi_64 = @simd.i32x4_max_s(v29, v31)
  v29 = lo_63
  v31 = hi_64
  let lo_65 = @simd.i32x4_min_s(v0, v4)
  let hi_66 = @simd.i32x4_max_s(v0, v4)
  v0 = lo_65
  v4 = hi_66
  let lo_67 = @simd.i32x4_min_s(v1, v5)
  let hi_68 = @simd.i32x4_max_s(v1, v5)
  v1 = lo_67
  v5 = hi_68
  let lo_69 = @simd.i32x4_min_s(v2, v6)
  let hi_70 = @simd.i32x4_max_s(v2, v6)
  v2 = lo_69
  v6 = hi_70
  let lo_71 = @simd.i32x4_min_s(v3, v7)
  let hi_72 = @simd.i32x4_max_s(v3, v7)
  v3 = lo_71
  v7 = hi_72
  let lo_73 = @simd.i32x4_min_s(v8, v12)
  let hi_74 = @simd.i32x4_max_s(v8, v12)
  v8 = lo_73
  v12 = hi_74
  let lo_75 = @simd.i32x4_min_s(v9, v13)
  let hi_76 = @simd.i32x4_max_s(v9, v13)
  v9 = lo_75
  v13 = hi_76
  let lo_77 = @simd.i32x4_min_s(v10, v14)
  let hi_78 = @simd.i32x4_max_s(v10, v14)
  v10 = lo_77
  v14 = hi_78
  let lo_79 = @simd.i32x4_min_s(v11, v15)
  let hi_80 = @simd.i32x4_max_s(v11, v15)
  v11 = lo_79
  v15 = hi_80
  let lo_81 = @simd.i32x4_min_s(v16, v20)
  let hi_82 = @simd.i32x4_max_s(v16, v20)
  v16 = lo_81
  v20 = hi_82
  let lo_83 = @simd.i32x4_min_s(v17, v21)
  let hi_84 = @simd.i32x4_max_s(v17, v21)
  v17 = lo_83
  v21 = hi_84
  let lo_85 = @simd.i32x4_min_s(v18, v22)
  let hi_86 = @simd.i32x4_max_s(v18, v22)
  v18 = lo_85
  v22 = hi_86
  let lo_87 = @simd.i32x4_min_s(v19, v23)
  let hi_88 = @simd.i32x4_max_s(v19, v23)
  v19 = lo_87
  v23 = hi_88
  let lo_89 = @simd.i32x4_min_s(v24, v28)
  let hi_90 = @simd.i32x4_max_s(v24, v28)
  v24 = lo_89
  v28 = hi_90
  let lo_91 = @simd.i32x4_min_s(v25, v29)
  let hi_92 = @simd.i32x4_max_s(v25, v29)
  v25 = lo_91
  v29 = hi_92
  let lo_93 = @simd.i32x4_min_s(v26, v30)
  let hi_94 = @simd.i32x4_max_s(v26, v30)
  v26 = lo_93
  v30 = hi_94
  let lo_95 = @simd.i32x4_min_s(v27, v31)
  let hi_96 = @simd.i32x4_max_s(v27, v31)
  v27 = lo_95
  v31 = hi_96
  let lo_97 = @simd.i32x4_min_s(v0, v8)
  let hi_98 = @simd.i32x4_max_s(v0, v8)
  v0 = lo_97
  v8 = hi_98
  let lo_99 = @simd.i32x4_min_s(v1, v9)
  let hi_100 = @simd.i32x4_max_s(v1, v9)
  v1 = lo_99
  v9 = hi_100
  let lo_101 = @simd.i32x4_min_s(v2, v10)
  let hi_102 = @simd.i32x4_max_s(v2, v10)
  v2 = lo_101
  v10 = hi_102
  let lo_103 = @simd.i32x4_min_s(v3, v11)
  let hi_104 = @simd.i32x4_max_s(v3, v11)
  v3 = lo_103
  v11 = hi_104
  let lo_105 = @simd.i32x4_min_s(v4, v12)
  let hi_106 = @simd.i32x4_max_s(v4, v12)
  v4 = lo_105
  v12 = hi_106
  let lo_107 = @simd.i32x4_min_s(v5, v13)
  let hi_108 = @simd.i32x4_max_s(v5, v13)
  v5 = lo_107
  v13 = hi_108
  let lo_109 = @simd.i32x4_min_s(v6, v14)
  let hi_110 = @simd.i32x4_max_s(v6, v14)
  v6 = lo_109
  v14 = hi_110
  let lo_111 = @simd.i32x4_min_s(v7, v15)
  let hi_112 = @simd.i32x4_max_s(v7, v15)
  v7 = lo_111
  v15 = hi_112
  let lo_113 = @simd.i32x4_min_s(v16, v24)
  let hi_114 = @simd.i32x4_max_s(v16, v24)
  v16 = lo_113
  v24 = hi_114
  let lo_115 = @simd.i32x4_min_s(v17, v25)
  let hi_116 = @simd.i32x4_max_s(v17, v25)
  v17 = lo_115
  v25 = hi_116
  let lo_117 = @simd.i32x4_min_s(v18, v26)
  let hi_118 = @simd.i32x4_max_s(v18, v26)
  v18 = lo_117
  v26 = hi_118
  let lo_119 = @simd.i32x4_min_s(v19, v27)
  let hi_120 = @simd.i32x4_max_s(v19, v27)
  v19 = lo_119
  v27 = hi_120
  let lo_121 = @simd.i32x4_min_s(v20, v28)
  let hi_122 = @simd.i32x4_max_s(v20, v28)
  v20 = lo_121
  v28 = hi_122
  let lo_123 = @simd.i32x4_min_s(v21, v29)
  let hi_124 = @simd.i32x4_max_s(v21, v29)
  v21 = lo_123
  v29 = hi_124
  let lo_125 = @simd.i32x4_min_s(v22, v30)
  let hi_126 = @simd.i32x4_max_s(v22, v30)
  v22 = lo_125
  v30 = hi_126
  let lo_127 = @simd.i32x4_min_s(v23, v31)
  let hi_128 = @simd.i32x4_max_s(v23, v31)
  v23 = lo_127
  v31 = hi_128
  let lo_129 = @simd.i32x4_min_s(v0, v16)
  let hi_130 = @simd.i32x4_max_s(v0, v16)
  v0 = lo_129
  v16 = hi_130
  let lo_131 = @simd.i32x4_min_s(v1, v8)
  let hi_132 = @simd.i32x4_max_s(v1, v8)
  v1 = lo_131
  v8 = hi_132
  let lo_133 = @simd.i32x4_min_s(v2, v4)
  let hi_134 = @simd.i32x4_max_s(v2, v4)
  v2 = lo_133
  v4 = hi_134
  let lo_135 = @simd.i32x4_min_s(v3, v12)
  let hi_136 = @simd.i32x4_max_s(v3, v12)
  v3 = lo_135
  v12 = hi_136
  let lo_137 = @simd.i32x4_min_s(v5, v10)
  let hi_138 = @simd.i32x4_max_s(v5, v10)
  v5 = lo_137
  v10 = hi_138
  let lo_139 = @simd.i32x4_min_s(v6, v9)
  let hi_140 = @simd.i32x4_max_s(v6, v9)
  v6 = lo_139
  v9 = hi_140
  let lo_141 = @simd.i32x4_min_s(v7, v14)
  let hi_142 = @simd.i32x4_max_s(v7, v14)
  v7 = lo_141
  v14 = hi_142
  let lo_143 = @simd.i32x4_min_s(v11, v13)
  let hi_144 = @simd.i32x4_max_s(v11, v13)
  v11 = lo_143
  v13 = hi_144
  let lo_145 = @simd.i32x4_min_s(v15, v31)
  let hi_146 = @simd.i32x4_max_s(v15, v31)
  v15 = lo_145
  v31 = hi_146
  let lo_147 = @simd.i32x4_min_s(v17, v24)
  let hi_148 = @simd.i32x4_max_s(v17, v24)
  v17 = lo_147
  v24 = hi_148
  let lo_149 = @simd.i32x4_min_s(v18, v20)
  let hi_150 = @simd.i32x4_max_s(v18, v20)
  v18 = lo_149
  v20 = hi_150
  let lo_151 = @simd.i32x4_min_s(v19, v28)
  let hi_152 = @simd.i32x4_max_s(v19, v28)
  v19 = lo_151
  v28 = hi_152
  let lo_153 = @simd.i32x4_min_s(v21, v26)
  let hi_154 = @simd.i32x4_max_s(v21, v26)
  v21 = lo_153
  v26 = hi_154
  let lo_155 = @simd.i32x4_min_s(v22, v25)
  let hi_156 = @simd.i32x4_max_s(v22, v25)
  v22 = lo_155
  v25 = hi_156
  let lo_157 = @simd.i32x4_min_s(v23, v30)
  let hi_158 = @simd.i32x4_max_s(v23, v30)
  v23 = lo_157
  v30 = hi_158
  let lo_159 = @simd.i32x4_min_s(v27, v29)
  let hi_160 = @simd.i32x4_max_s(v27, v29)
  v27 = lo_159
  v29 = hi_160
  let lo_161 = @simd.i32x4_min_s(v1, v2)
  let hi_162 = @simd.i32x4_max_s(v1, v2)
  v1 = lo_161
  v2 = hi_162
  let lo_163 = @simd.i32x4_min_s(v3, v5)
  let hi_164 = @simd.i32x4_max_s(v3, v5)
  v3 = lo_163
  v5 = hi_164
  let lo_165 = @simd.i32x4_min_s(v4, v8)
  let hi_166 = @simd.i32x4_max_s(v4, v8)
  v4 = lo_165
  v8 = hi_166
  let lo_167 = @simd.i32x4_min_s(v6, v22)
  let hi_168 = @simd.i32x4_max_s(v6, v22)
  v6 = lo_167
  v22 = hi_168
  let lo_169 = @simd.i32x4_min_s(v7, v11)
  let hi_170 = @simd.i32x4_max_s(v7, v11)
  v7 = lo_169
  v11 = hi_170
  let lo_171 = @simd.i32x4_min_s(v9, v25)
  let hi_172 = @simd.i32x4_max_s(v9, v25)
  v9 = lo_171
  v25 = hi_172
  let lo_173 = @simd.i32x4_min_s(v10, v12)
  let hi_174 = @simd.i32x4_max_s(v10, v12)
  v10 = lo_173
  v12 = hi_174
  let lo_175 = @simd.i32x4_min_s(v13, v14)
  let hi_176 = @simd.i32x4_max_s(v13, v14)
  v13 = lo_175
  v14 = hi_176
  let lo_177 = @simd.i32x4_min_s(v17, v18)
  let hi_178 = @simd.i32x4_max_s(v17, v18)
  v17 = lo_177
  v18 = hi_178
  let lo_179 = @simd.i32x4_min_s(v19, v21)
  let hi_180 = @simd.i32x4_max_s(v19, v21)
  v19 = lo_179
  v21 = hi_180
  let lo_181 = @simd.i32x4_min_s(v20, v24)
  let hi_182 = @simd.i32x4_max_s(v20, v24)
  v20 = lo_181
  v24 = hi_182
  let lo_183 = @simd.i32x4_min_s(v23, v27)
  let hi_184 = @simd.i32x4_max_s(v23, v27)
  v23 = lo_183
  v27 = hi_184
  let lo_185 = @simd.i32x4_min_s(v26, v28)
  let hi_186 = @simd.i32x4_max_s(v26, v28)
  v26 = lo_185
  v28 = hi_186
  let lo_187 = @simd.i32x4_min_s(v29, v30)
  let hi_188 = @simd.i32x4_max_s(v29, v30)
  v29 = lo_187
  v30 = hi_188
  let lo_189 = @simd.i32x4_min_s(v1, v17)
  let hi_190 = @simd.i32x4_max_s(v1, v17)
  v1 = lo_189
  v17 = hi_190
  let lo_191 = @simd.i32x4_min_s(v2, v18)
  let hi_192 = @simd.i32x4_max_s(v2, v18)
  v2 = lo_191
  v18 = hi_192
  let lo_193 = @simd.i32x4_min_s(v3, v19)
  let hi_194 = @simd.i32x4_max_s(v3, v19)
  v3 = lo_193
  v19 = hi_194
  let lo_195 = @simd.i32x4_min_s(v4, v20)
  let hi_196 = @simd.i32x4_max_s(v4, v20)
  v4 = lo_195
  v20 = hi_196
  let lo_197 = @simd.i32x4_min_s(v5, v10)
  let hi_198 = @simd.i32x4_max_s(v5, v10)
  v5 = lo_197
  v10 = hi_198
  let lo_199 = @simd.i32x4_min_s(v7, v23)
  let hi_200 = @simd.i32x4_max_s(v7, v23)
  v7 = lo_199
  v23 = hi_200
  let lo_201 = @simd.i32x4_min_s(v8, v24)
  let hi_202 = @simd.i32x4_max_s(v8, v24)
  v8 = lo_201
  v24 = hi_202
  let lo_203 = @simd.i32x4_min_s(v11, v27)
  let hi_204 = @simd.i32x4_max_s(v11, v27)
  v11 = lo_203
  v27 = hi_204
  let lo_205 = @simd.i32x4_min_s(v12, v28)
  let hi_206 = @simd.i32x4_max_s(v12, v28)
  v12 = lo_205
  v28 = hi_206
  let lo_207 = @simd.i32x4_min_s(v13, v29)
  let hi_208 = @simd.i32x4_max_s(v13, v29)
  v13 = lo_207
  v29 = hi_208
  let lo_209 = @simd.i32x4_min_s(v14, v30)
  let hi_210 = @simd.i32x4_max_s(v14, v30)
  v14 = lo_209
  v30 = hi_210
  let lo_211 = @simd.i32x4_min_s(v21, v26)
  let hi_212 = @simd.i32x4_max_s(v21, v26)
  v21 = lo_211
  v26 = hi_212
  let lo_213 = @simd.i32x4_min_s(v3, v17)
  let hi_214 = @simd.i32x4_max_s(v3, v17)
  v3 = lo_213
  v17 = hi_214
  let lo_215 = @simd.i32x4_min_s(v4, v16)
  let hi_216 = @simd.i32x4_max_s(v4, v16)
  v4 = lo_215
  v16 = hi_216
  let lo_217 = @simd.i32x4_min_s(v5, v21)
  let hi_218 = @simd.i32x4_max_s(v5, v21)
  v5 = lo_217
  v21 = hi_218
  let lo_219 = @simd.i32x4_min_s(v6, v18)
  let hi_220 = @simd.i32x4_max_s(v6, v18)
  v6 = lo_219
  v18 = hi_220
  let lo_221 = @simd.i32x4_min_s(v7, v9)
  let hi_222 = @simd.i32x4_max_s(v7, v9)
  v7 = lo_221
  v9 = hi_222
  let lo_223 = @simd.i32x4_min_s(v8, v20)
  let hi_224 = @simd.i32x4_max_s(v8, v20)
  v8 = lo_223
  v20 = hi_224
  let lo_225 = @simd.i32x4_min_s(v10, v26)
  let hi_226 = @simd.i32x4_max_s(v10, v26)
  v10 = lo_225
  v26 = hi_226
  let lo_227 = @simd.i32x4_min_s(v11, v23)
  let hi_228 = @simd.i32x4_max_s(v11, v23)
  v11 = lo_227
  v23 = hi_228
  let lo_229 = @simd.i32x4_min_s(v13, v25)
  let hi_230 = @simd.i32x4_max_s(v13, v25)
  v13 = lo_229
  v25 = hi_230
  let lo_231 = @simd.i32x4_min_s(v14, v28)
  let hi_232 = @simd.i32x4_max_s(v14, v28)
  v14 = lo_231
  v28 = hi_232
  let lo_233 = @simd.i32x4_min_s(v15, v27)
  let hi_234 = @simd.i32x4_max_s(v15, v27)
  v15 = lo_233
  v27 = hi_234
  let lo_235 = @simd.i32x4_min_s(v22, v24)
  let hi_236 = @simd.i32x4_max_s(v22, v24)
  v22 = lo_235
  v24 = hi_236
  let lo_237 = @simd.i32x4_min_s(v1, v4)
  let hi_238 = @simd.i32x4_max_s(v1, v4)
  v1 = lo_237
  v4 = hi_238
  let lo_239 = @simd.i32x4_min_s(v3, v8)
  let hi_240 = @simd.i32x4_max_s(v3, v8)
  v3 = lo_239
  v8 = hi_240
  let lo_241 = @simd.i32x4_min_s(v5, v16)
  let hi_242 = @simd.i32x4_max_s(v5, v16)
  v5 = lo_241
  v16 = hi_242
  let lo_243 = @simd.i32x4_min_s(v7, v17)
  let hi_244 = @simd.i32x4_max_s(v7, v17)
  v7 = lo_243
  v17 = hi_244
  let lo_245 = @simd.i32x4_min_s(v9, v21)
  let hi_246 = @simd.i32x4_max_s(v9, v21)
  v9 = lo_245
  v21 = hi_246
  let lo_247 = @simd.i32x4_min_s(v10, v22)
  let hi_248 = @simd.i32x4_max_s(v10, v22)
  v10 = lo_247
  v22 = hi_248
  let lo_249 = @simd.i32x4_min_s(v11, v19)
  let hi_250 = @simd.i32x4_max_s(v11, v19)
  v11 = lo_249
  v19 = hi_250
  let lo_251 = @simd.i32x4_min_s(v12, v20)
  let hi_252 = @simd.i32x4_max_s(v12, v20)
  v12 = lo_251
  v20 = hi_252
  let lo_253 = @simd.i32x4_min_s(v14, v24)
  let hi_254 = @simd.i32x4_max_s(v14, v24)
  v14 = lo_253
  v24 = hi_254
  let lo_255 = @simd.i32x4_min_s(v15, v26)
  let hi_256 = @simd.i32x4_max_s(v15, v26)
  v15 = lo_255
  v26 = hi_256
  let lo_257 = @simd.i32x4_min_s(v23, v28)
  let hi_258 = @simd.i32x4_max_s(v23, v28)
  v23 = lo_257
  v28 = hi_258
  let lo_259 = @simd.i32x4_min_s(v27, v30)
  let hi_260 = @simd.i32x4_max_s(v27, v30)
  v27 = lo_259
  v30 = hi_260
  let lo_261 = @simd.i32x4_min_s(v2, v5)
  let hi_262 = @simd.i32x4_max_s(v2, v5)
  v2 = lo_261
  v5 = hi_262
  let lo_263 = @simd.i32x4_min_s(v7, v8)
  let hi_264 = @simd.i32x4_max_s(v7, v8)
  v7 = lo_263
  v8 = hi_264
  let lo_265 = @simd.i32x4_min_s(v9, v18)
  let hi_266 = @simd.i32x4_max_s(v9, v18)
  v9 = lo_265
  v18 = hi_266
  let lo_267 = @simd.i32x4_min_s(v11, v17)
  let hi_268 = @simd.i32x4_max_s(v11, v17)
  v11 = lo_267
  v17 = hi_268
  let lo_269 = @simd.i32x4_min_s(v12, v16)
  let hi_270 = @simd.i32x4_max_s(v12, v16)
  v12 = lo_269
  v16 = hi_270
  let lo_271 = @simd.i32x4_min_s(v13, v22)
  let hi_272 = @simd.i32x4_max_s(v13, v22)
  v13 = lo_271
  v22 = hi_272
  let lo_273 = @simd.i32x4_min_s(v14, v20)
  let hi_274 = @simd.i32x4_max_s(v14, v20)
  v14 = lo_273
  v20 = hi_274
  let lo_275 = @simd.i32x4_min_s(v15, v19)
  let hi_276 = @simd.i32x4_max_s(v15, v19)
  v15 = lo_275
  v19 = hi_276
  let lo_277 = @simd.i32x4_min_s(v23, v24)
  let hi_278 = @simd.i32x4_max_s(v23, v24)
  v23 = lo_277
  v24 = hi_278
  let lo_279 = @simd.i32x4_min_s(v26, v29)
  let hi_280 = @simd.i32x4_max_s(v26, v29)
  v26 = lo_279
  v29 = hi_280
  let lo_281 = @simd.i32x4_min_s(v2, v4)
  let hi_282 = @simd.i32x4_max_s(v2, v4)
  v2 = lo_281
  v4 = hi_282
  let lo_283 = @simd.i32x4_min_s(v6, v12)
  let hi_284 = @simd.i32x4_max_s(v6, v12)
  v6 = lo_283
  v12 = hi_284
  let lo_285 = @simd.i32x4_min_s(v9, v16)
  let hi_286 = @simd.i32x4_max_s(v9, v16)
  v9 = lo_285
  v16 = hi_286
  let lo_287 = @simd.i32x4_min_s(v10, v11)
  let hi_288 = @simd.i32x4_max_s(v10, v11)
  v10 = lo_287
  v11 = hi_288
  let lo_289 = @simd.i32x4_min_s(v13, v17)
  let hi_290 = @simd.i32x4_max_s(v13, v17)
  v13 = lo_289
  v17 = hi_290
  let lo_291 = @simd.i32x4_min_s(v14, v18)
  let hi_292 = @simd.i32x4_max_s(v14, v18)
  v14 = lo_291
  v18 = hi_292
  let lo_293 = @simd.i32x4_min_s(v15, v22)
  let hi_294 = @simd.i32x4_max_s(v15, v22)
  v15 = lo_293
  v22 = hi_294
  let lo_295 = @simd.i32x4_min_s(v19, v25)
  let hi_296 = @simd.i32x4_max_s(v19, v25)
  v19 = lo_295
  v25 = hi_296
  let lo_297 = @simd.i32x4_min_s(v20, v21)
  let hi_298 = @simd.i32x4_max_s(v20, v21)
  v20 = lo_297
  v21 = hi_298
  let lo_299 = @simd.i32x4_min_s(v27, v29)
  let hi_300 = @simd.i32x4_max_s(v27, v29)
  v27 = lo_299
  v29 = hi_300
  let lo_301 = @simd.i32x4_min_s(v5, v6)
  let hi_302 = @simd.i32x4_max_s(v5, v6)
  v5 = lo_301
  v6 = hi_302
  let lo_303 = @simd.i32x4_min_s(v8, v12)
  let hi_304 = @simd.i32x4_max_s(v8, v12)
  v8 = lo_303
  v12 = hi_304
  let lo_305 = @simd.i32x4_min_s(v9, v10)
  let hi_306 = @simd.i32x4_max_s(v9, v10)
  v9 = lo_305
  v10 = hi_306
  let lo_307 = @simd.i32x4_min_s(v11, v13)
  let hi_308 = @simd.i32x4_max_s(v11, v13)
  v11 = lo_307
  v13 = hi_308
  let lo_309 = @simd.i32x4_min_s(v14, v16)
  let hi_310 = @simd.i32x4_max_s(v14, v16)
  v14 = lo_309
  v16 = hi_310
  let lo_311 = @simd.i32x4_min_s(v15, v17)
  let hi_312 = @simd.i32x4_max_s(v15, v17)
  v15 = lo_311
  v17 = hi_312
  let lo_313 = @simd.i32x4_min_s(v18, v20)
  let hi_314 = @simd.i32x4_max_s(v18, v20)
  v18 = lo_313
  v20 = hi_314
  let lo_315 = @simd.i32x4_min_s(v19, v23)
  let hi_316 = @simd.i32x4_max_s(v19, v23)
  v19 = lo_315
  v23 = hi_316
  let lo_317 = @simd.i32x4_min_s(v21, v22)
  let hi_318 = @simd.i32x4_max_s(v21, v22)
  v21 = lo_317
  v22 = hi_318
  let lo_319 = @simd.i32x4_min_s(v25, v26)
  let hi_320 = @simd.i32x4_max_s(v25, v26)
  v25 = lo_319
  v26 = hi_320
  let lo_321 = @simd.i32x4_min_s(v3, v5)
  let hi_322 = @simd.i32x4_max_s(v3, v5)
  v3 = lo_321
  v5 = hi_322
  let lo_323 = @simd.i32x4_min_s(v6, v7)
  let hi_324 = @simd.i32x4_max_s(v6, v7)
  v6 = lo_323
  v7 = hi_324
  let lo_325 = @simd.i32x4_min_s(v8, v9)
  let hi_326 = @simd.i32x4_max_s(v8, v9)
  v8 = lo_325
  v9 = hi_326
  let lo_327 = @simd.i32x4_min_s(v10, v12)
  let hi_328 = @simd.i32x4_max_s(v10, v12)
  v10 = lo_327
  v12 = hi_328
  let lo_329 = @simd.i32x4_min_s(v11, v14)
  let hi_330 = @simd.i32x4_max_s(v11, v14)
  v11 = lo_329
  v14 = hi_330
  let lo_331 = @simd.i32x4_min_s(v13, v16)
  let hi_332 = @simd.i32x4_max_s(v13, v16)
  v13 = lo_331
  v16 = hi_332
  let lo_333 = @simd.i32x4_min_s(v15, v18)
  let hi_334 = @simd.i32x4_max_s(v15, v18)
  v15 = lo_333
  v18 = hi_334
  let lo_335 = @simd.i32x4_min_s(v17, v20)
  let hi_336 = @simd.i32x4_max_s(v17, v20)
  v17 = lo_335
  v20 = hi_336
  let lo_337 = @simd.i32x4_min_s(v19, v21)
  let hi_338 = @simd.i32x4_max_s(v19, v21)
  v19 = lo_337
  v21 = hi_338
  let lo_339 = @simd.i32x4_min_s(v22, v23)
  let hi_340 = @simd.i32x4_max_s(v22, v23)
  v22 = lo_339
  v23 = hi_340
  let lo_341 = @simd.i32x4_min_s(v24, v25)
  let hi_342 = @simd.i32x4_max_s(v24, v25)
  v24 = lo_341
  v25 = hi_342
  let lo_343 = @simd.i32x4_min_s(v26, v28)
  let hi_344 = @simd.i32x4_max_s(v26, v28)
  v26 = lo_343
  v28 = hi_344
  let lo_345 = @simd.i32x4_min_s(v3, v4)
  let hi_346 = @simd.i32x4_max_s(v3, v4)
  v3 = lo_345
  v4 = hi_346
  let lo_347 = @simd.i32x4_min_s(v5, v6)
  let hi_348 = @simd.i32x4_max_s(v5, v6)
  v5 = lo_347
  v6 = hi_348
  let lo_349 = @simd.i32x4_min_s(v7, v8)
  let hi_350 = @simd.i32x4_max_s(v7, v8)
  v7 = lo_349
  v8 = hi_350
  let lo_351 = @simd.i32x4_min_s(v9, v10)
  let hi_352 = @simd.i32x4_max_s(v9, v10)
  v9 = lo_351
  v10 = hi_352
  let lo_353 = @simd.i32x4_min_s(v11, v12)
  let hi_354 = @simd.i32x4_max_s(v11, v12)
  v11 = lo_353
  v12 = hi_354
  let lo_355 = @simd.i32x4_min_s(v13, v14)
  let hi_356 = @simd.i32x4_max_s(v13, v14)
  v13 = lo_355
  v14 = hi_356
  let lo_357 = @simd.i32x4_min_s(v15, v16)
  let hi_358 = @simd.i32x4_max_s(v15, v16)
  v15 = lo_357
  v16 = hi_358
  let lo_359 = @simd.i32x4_min_s(v17, v18)
  let hi_360 = @simd.i32x4_max_s(v17, v18)
  v17 = lo_359
  v18 = hi_360
  let lo_361 = @simd.i32x4_min_s(v19, v20)
  let hi_362 = @simd.i32x4_max_s(v19, v20)
  v19 = lo_361
  v20 = hi_362
  let lo_363 = @simd.i32x4_min_s(v21, v22)
  let hi_364 = @simd.i32x4_max_s(v21, v22)
  v21 = lo_363
  v22 = hi_364
  let lo_365 = @simd.i32x4_min_s(v23, v24)
  let hi_366 = @simd.i32x4_max_s(v23, v24)
  v23 = lo_365
  v24 = hi_366
  let lo_367 = @simd.i32x4_min_s(v25, v26)
  let hi_368 = @simd.i32x4_max_s(v25, v26)
  v25 = lo_367
  v26 = hi_368
  let lo_369 = @simd.i32x4_min_s(v27, v28)
  let hi_370 = @simd.i32x4_max_s(v27, v28)
  v27 = lo_369
  v28 = hi_370
  let p_16 = @simd.v128_or_(
    @simd.i64x2_shl(v16, 32),
    @simd.i64x2_shr_u(v16, 32),
  )
  v16 = p_16
  let p_17 = @simd.v128_or_(
    @simd.i64x2_shl(v17, 32),
    @simd.i64x2_shr_u(v17, 32),
  )
  v17 = p_17
  let p_18 = @simd.v128_or_(
    @simd.i64x2_shl(v18, 32),
    @simd.i64x2_shr_u(v18, 32),
  )
  v18 = p_18
  let p_19 = @simd.v128_or_(
    @simd.i64x2_shl(v19, 32),
    @simd.i64x2_shr_u(v19, 32),
  )
  v19 = p_19
  let p_20 = @simd.v128_or_(
    @simd.i64x2_shl(v20, 32),
    @simd.i64x2_shr_u(v20, 32),
  )
  v20 = p_20
  let p_21 = @simd.v128_or_(
    @simd.i64x2_shl(v21, 32),
    @simd.i64x2_shr_u(v21, 32),
  )
  v21 = p_21
  let p_22 = @simd.v128_or_(
    @simd.i64x2_shl(v22, 32),
    @simd.i64x2_shr_u(v22, 32),
  )
  v22 = p_22
  let p_23 = @simd.v128_or_(
    @simd.i64x2_shl(v23, 32),
    @simd.i64x2_shr_u(v23, 32),
  )
  v23 = p_23
  let p_24 = @simd.v128_or_(
    @simd.i64x2_shl(v24, 32),
    @simd.i64x2_shr_u(v24, 32),
  )
  v24 = p_24
  let p_25 = @simd.v128_or_(
    @simd.i64x2_shl(v25, 32),
    @simd.i64x2_shr_u(v25, 32),
  )
  v25 = p_25
  let p_26 = @simd.v128_or_(
    @simd.i64x2_shl(v26, 32),
    @simd.i64x2_shr_u(v26, 32),
  )
  v26 = p_26
  let p_27 = @simd.v128_or_(
    @simd.i64x2_shl(v27, 32),
    @simd.i64x2_shr_u(v27, 32),
  )
  v27 = p_27
  let p_28 = @simd.v128_or_(
    @simd.i64x2_shl(v28, 32),
    @simd.i64x2_shr_u(v28, 32),
  )
  v28 = p_28
  let p_29 = @simd.v128_or_(
    @simd.i64x2_shl(v29, 32),
    @simd.i64x2_shr_u(v29, 32),
  )
  v29 = p_29
  let p_30 = @simd.v128_or_(
    @simd.i64x2_shl(v30, 32),
    @simd.i64x2_shr_u(v30, 32),
  )
  v30 = p_30
  let p_31 = @simd.v128_or_(
    @simd.i64x2_shl(v31, 32),
    @simd.i64x2_shr_u(v31, 32),
  )
  v31 = p_31
  let lo_371 = @simd.i32x4_min_s(v0, v31)
  let hi_372 = @simd.i32x4_max_s(v0, v31)
  v0 = lo_371
  v31 = hi_372
  let lo_373 = @simd.i32x4_min_s(v1, v30)
  let hi_374 = @simd.i32x4_max_s(v1, v30)
  v1 = lo_373
  v30 = hi_374
  let lo_375 = @simd.i32x4_min_s(v2, v29)
  let hi_376 = @simd.i32x4_max_s(v2, v29)
  v2 = lo_375
  v29 = hi_376
  let lo_377 = @simd.i32x4_min_s(v3, v28)
  let hi_378 = @simd.i32x4_max_s(v3, v28)
  v3 = lo_377
  v28 = hi_378
  let lo_379 = @simd.i32x4_min_s(v4, v27)
  let hi_380 = @simd.i32x4_max_s(v4, v27)
  v4 = lo_379
  v27 = hi_380
  let lo_381 = @simd.i32x4_min_s(v5, v26)
  let hi_382 = @simd.i32x4_max_s(v5, v26)
  v5 = lo_381
  v26 = hi_382
  let lo_383 = @simd.i32x4_min_s(v6, v25)
  let hi_384 = @simd.i32x4_max_s(v6, v25)
  v6 = lo_383
  v25 = hi_384
  let lo_385 = @simd.i32x4_min_s(v7, v24)
  let hi_386 = @simd.i32x4_max_s(v7, v24)
  v7 = lo_385
  v24 = hi_386
  let lo_387 = @simd.i32x4_min_s(v8, v23)
  let hi_388 = @simd.i32x4_max_s(v8, v23)
  v8 = lo_387
  v23 = hi_388
  let lo_389 = @simd.i32x4_min_s(v9, v22)
  let hi_390 = @simd.i32x4_max_s(v9, v22)
  v9 = lo_389
  v22 = hi_390
  let lo_391 = @simd.i32x4_min_s(v10, v21)
  let hi_392 = @simd.i32x4_max_s(v10, v21)
  v10 = lo_391
  v21 = hi_392
  let lo_393 = @simd.i32x4_min_s(v11, v20)
  let hi_394 = @simd.i32x4_max_s(v11, v20)
  v11 = lo_393
  v20 = hi_394
  let lo_395 = @simd.i32x4_min_s(v12, v19)
  let hi_396 = @simd.i32x4_max_s(v12, v19)
  v12 = lo_395
  v19 = hi_396
  let lo_397 = @simd.i32x4_min_s(v13, v18)
  let hi_398 = @simd.i32x4_max_s(v13, v18)
  v13 = lo_397
  v18 = hi_398
  let lo_399 = @simd.i32x4_min_s(v14, v17)
  let hi_400 = @simd.i32x4_max_s(v14, v17)
  v14 = lo_399
  v17 = hi_400
  let lo_401 = @simd.i32x4_min_s(v15, v16)
  let hi_402 = @simd.i32x4_max_s(v15, v16)
  v15 = lo_401
  v16 = hi_402
  let p_8 = @simd.v128_or_(@simd.i64x2_shl(v8, 32), @simd.i64x2_shr_u(v8, 32))
  v8 = p_8
  let p_9 = @simd.v128_or_(@simd.i64x2_shl(v9, 32), @simd.i64x2_shr_u(v9, 32))
  v9 = p_9
  let p_10 = @simd.v128_or_(
    @simd.i64x2_shl(v10, 32),
    @simd.i64x2_shr_u(v10, 32),
  )
  v10 = p_10
  let p_11 = @simd.v128_or_(
    @simd.i64x2_shl(v11, 32),
    @simd.i64x2_shr_u(v11, 32),
  )
  v11 = p_11
  let p_12 = @simd.v128_or_(
    @simd.i64x2_shl(v12, 32),
    @simd.i64x2_shr_u(v12, 32),
  )
  v12 = p_12
  let p_13 = @simd.v128_or_(
    @simd.i64x2_shl(v13, 32),
    @simd.i64x2_shr_u(v13, 32),
  )
  v13 = p_13
  let p_14 = @simd.v128_or_(
    @simd.i64x2_shl(v14, 32),
    @simd.i64x2_shr_u(v14, 32),
  )
  v14 = p_14
  let p_15 = @simd.v128_or_(
    @simd.i64x2_shl(v15, 32),
    @simd.i64x2_shr_u(v15, 32),
  )
  v15 = p_15
  let lo_403 = @simd.i32x4_min_s(v0, v15)
  let hi_404 = @simd.i32x4_max_s(v0, v15)
  v0 = lo_403
  v15 = hi_404
  let lo_405 = @simd.i32x4_min_s(v1, v14)
  let hi_406 = @simd.i32x4_max_s(v1, v14)
  v1 = lo_405
  v14 = hi_406
  let lo_407 = @simd.i32x4_min_s(v2, v13)
  let hi_408 = @simd.i32x4_max_s(v2, v13)
  v2 = lo_407
  v13 = hi_408
  let lo_409 = @simd.i32x4_min_s(v3, v12)
  let hi_410 = @simd.i32x4_max_s(v3, v12)
  v3 = lo_409
  v12 = hi_410
  let lo_411 = @simd.i32x4_min_s(v4, v11)
  let hi_412 = @simd.i32x4_max_s(v4, v11)
  v4 = lo_411
  v11 = hi_412
  let lo_413 = @simd.i32x4_min_s(v5, v10)
  let hi_414 = @simd.i32x4_max_s(v5, v10)
  v5 = lo_413
  v10 = hi_414
  let lo_415 = @simd.i32x4_min_s(v6, v9)
  let hi_416 = @simd.i32x4_max_s(v6, v9)
  v6 = lo_415
  v9 = hi_416
  let lo_417 = @simd.i32x4_min_s(v7, v8)
  let hi_418 = @simd.i32x4_max_s(v7, v8)
  v7 = lo_417
  v8 = hi_418
  let p_4 = @simd.v128_or_(@simd.i64x2_shl(v4, 32), @simd.i64x2_shr_u(v4, 32))
  v4 = p_4
  let p_5 = @simd.v128_or_(@simd.i64x2_shl(v5, 32), @simd.i64x2_shr_u(v5, 32))
  v5 = p_5
  let p_6 = @simd.v128_or_(@simd.i64x2_shl(v6, 32), @simd.i64x2_shr_u(v6, 32))
  v6 = p_6
  let p_7 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  v7 = p_7
  let lo_419 = @simd.i32x4_min_s(v0, v7)
  let hi_420 = @simd.i32x4_max_s(v0, v7)
  v0 = lo_419
  v7 = hi_420
  let lo_421 = @simd.i32x4_min_s(v1, v6)
  let hi_422 = @simd.i32x4_max_s(v1, v6)
  v1 = lo_421
  v6 = hi_422
  let lo_423 = @simd.i32x4_min_s(v2, v5)
  let hi_424 = @simd.i32x4_max_s(v2, v5)
  v2 = lo_423
  v5 = hi_424
  let lo_425 = @simd.i32x4_min_s(v3, v4)
  let hi_426 = @simd.i32x4_max_s(v3, v4)
  v3 = lo_425
  v4 = hi_426
  let p_2 = @simd.v128_or_(@simd.i64x2_shl(v2, 32), @simd.i64x2_shr_u(v2, 32))
  v2 = p_2
  let p_3 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  v3 = p_3
  let lo_427 = @simd.i32x4_min_s(v0, v3)
  let hi_428 = @simd.i32x4_max_s(v0, v3)
  v0 = lo_427
  v3 = hi_428
  let lo_429 = @simd.i32x4_min_s(v1, v2)
  let hi_430 = @simd.i32x4_max_s(v1, v2)
  v1 = lo_429
  v2 = hi_430
  let p_1 = @simd.v128_or_(@simd.i64x2_shl(v1, 32), @simd.i64x2_shr_u(v1, 32))
  v1 = p_1
  let lo_431 = @simd.i32x4_min_s(v0, v1)
  let hi_432 = @simd.i32x4_max_s(v0, v1)
  v0 = lo_431
  v1 = hi_432
  let p_3 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  v3 = p_3
  let lo_433 = @simd.i32x4_min_s(v2, v3)
  let hi_434 = @simd.i32x4_max_s(v2, v3)
  v2 = lo_433
  v3 = hi_434
  let p_6 = @simd.v128_or_(@simd.i64x2_shl(v6, 32), @simd.i64x2_shr_u(v6, 32))
  v6 = p_6
  let p_7 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  v7 = p_7
  let lo_435 = @simd.i32x4_min_s(v4, v7)
  let hi_436 = @simd.i32x4_max_s(v4, v7)
  v4 = lo_435
  v7 = hi_436
  let lo_437 = @simd.i32x4_min_s(v5, v6)
  let hi_438 = @simd.i32x4_max_s(v5, v6)
  v5 = lo_437
  v6 = hi_438
  let p_5 = @simd.v128_or_(@simd.i64x2_shl(v5, 32), @simd.i64x2_shr_u(v5, 32))
  v5 = p_5
  let lo_439 = @simd.i32x4_min_s(v4, v5)
  let hi_440 = @simd.i32x4_max_s(v4, v5)
  v4 = lo_439
  v5 = hi_440
  let p_7 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  v7 = p_7
  let lo_441 = @simd.i32x4_min_s(v6, v7)
  let hi_442 = @simd.i32x4_max_s(v6, v7)
  v6 = lo_441
  v7 = hi_442
  let p_12 = @simd.v128_or_(
    @simd.i64x2_shl(v12, 32),
    @simd.i64x2_shr_u(v12, 32),
  )
  v12 = p_12
  let p_13 = @simd.v128_or_(
    @simd.i64x2_shl(v13, 32),
    @simd.i64x2_shr_u(v13, 32),
  )
  v13 = p_13
  let p_14 = @simd.v128_or_(
    @simd.i64x2_shl(v14, 32),
    @simd.i64x2_shr_u(v14, 32),
  )
  v14 = p_14
  let p_15 = @simd.v128_or_(
    @simd.i64x2_shl(v15, 32),
    @simd.i64x2_shr_u(v15, 32),
  )
  v15 = p_15
  let lo_443 = @simd.i32x4_min_s(v8, v15)
  let hi_444 = @simd.i32x4_max_s(v8, v15)
  v8 = lo_443
  v15 = hi_444
  let lo_445 = @simd.i32x4_min_s(v9, v14)
  let hi_446 = @simd.i32x4_max_s(v9, v14)
  v9 = lo_445
  v14 = hi_446
  let lo_447 = @simd.i32x4_min_s(v10, v13)
  let hi_448 = @simd.i32x4_max_s(v10, v13)
  v10 = lo_447
  v13 = hi_448
  let lo_449 = @simd.i32x4_min_s(v11, v12)
  let hi_450 = @simd.i32x4_max_s(v11, v12)
  v11 = lo_449
  v12 = hi_450
  let p_10 = @simd.v128_or_(
    @simd.i64x2_shl(v10, 32),
    @simd.i64x2_shr_u(v10, 32),
  )
  v10 = p_10
  let p_11 = @simd.v128_or_(
    @simd.i64x2_shl(v11, 32),
    @simd.i64x2_shr_u(v11, 32),
  )
  v11 = p_11
  let lo_451 = @simd.i32x4_min_s(v8, v11)
  let hi_452 = @simd.i32x4_max_s(v8, v11)
  v8 = lo_451
  v11 = hi_452
  let lo_453 = @simd.i32x4_min_s(v9, v10)
  let hi_454 = @simd.i32x4_max_s(v9, v10)
  v9 = lo_453
  v10 = hi_454
  let p_9 = @simd.v128_or_(@simd.i64x2_shl(v9, 32), @simd.i64x2_shr_u(v9, 32))
  v9 = p_9
  let lo_455 = @simd.i32x4_min_s(v8, v9)
  let hi_456 = @simd.i32x4_max_s(v8, v9)
  v8 = lo_455
  v9 = hi_456
  let p_11 = @simd.v128_or_(
    @simd.i64x2_shl(v11, 32),
    @simd.i64x2_shr_u(v11, 32),
  )
  v11 = p_11
  let lo_457 = @simd.i32x4_min_s(v10, v11)
  let hi_458 = @simd.i32x4_max_s(v10, v11)
  v10 = lo_457
  v11 = hi_458
  let p_14 = @simd.v128_or_(
    @simd.i64x2_shl(v14, 32),
    @simd.i64x2_shr_u(v14, 32),
  )
  v14 = p_14
  let p_15 = @simd.v128_or_(
    @simd.i64x2_shl(v15, 32),
    @simd.i64x2_shr_u(v15, 32),
  )
  v15 = p_15
  let lo_459 = @simd.i32x4_min_s(v12, v15)
  let hi_460 = @simd.i32x4_max_s(v12, v15)
  v12 = lo_459
  v15 = hi_460
  let lo_461 = @simd.i32x4_min_s(v13, v14)
  let hi_462 = @simd.i32x4_max_s(v13, v14)
  v13 = lo_461
  v14 = hi_462
  let p_13 = @simd.v128_or_(
    @simd.i64x2_shl(v13, 32),
    @simd.i64x2_shr_u(v13, 32),
  )
  v13 = p_13
  let lo_463 = @simd.i32x4_min_s(v12, v13)
  let hi_464 = @simd.i32x4_max_s(v12, v13)
  v12 = lo_463
  v13 = hi_464
  let p_15 = @simd.v128_or_(
    @simd.i64x2_shl(v15, 32),
    @simd.i64x2_shr_u(v15, 32),
  )
  v15 = p_15
  let lo_465 = @simd.i32x4_min_s(v14, v15)
  let hi_466 = @simd.i32x4_max_s(v14, v15)
  v14 = lo_465
  v15 = hi_466
  let p_24 = @simd.v128_or_(
    @simd.i64x2_shl(v24, 32),
    @simd.i64x2_shr_u(v24, 32),
  )
  v24 = p_24
  let p_25 = @simd.v128_or_(
    @simd.i64x2_shl(v25, 32),
    @simd.i64x2_shr_u(v25, 32),
  )
  v25 = p_25
  let p_26 = @simd.v128_or_(
    @simd.i64x2_shl(v26, 32),
    @simd.i64x2_shr_u(v26, 32),
  )
  v26 = p_26
  let p_27 = @simd.v128_or_(
    @simd.i64x2_shl(v27, 32),
    @simd.i64x2_shr_u(v27, 32),
  )
  v27 = p_27
  let p_28 = @simd.v128_or_(
    @simd.i64x2_shl(v28, 32),
    @simd.i64x2_shr_u(v28, 32),
  )
  v28 = p_28
  let p_29 = @simd.v128_or_(
    @simd.i64x2_shl(v29, 32),
    @simd.i64x2_shr_u(v29, 32),
  )
  v29 = p_29
  let p_30 = @simd.v128_or_(
    @simd.i64x2_shl(v30, 32),
    @simd.i64x2_shr_u(v30, 32),
  )
  v30 = p_30
  let p_31 = @simd.v128_or_(
    @simd.i64x2_shl(v31, 32),
    @simd.i64x2_shr_u(v31, 32),
  )
  v31 = p_31
  let lo_467 = @simd.i32x4_min_s(v16, v31)
  let hi_468 = @simd.i32x4_max_s(v16, v31)
  v16 = lo_467
  v31 = hi_468
  let lo_469 = @simd.i32x4_min_s(v17, v30)
  let hi_470 = @simd.i32x4_max_s(v17, v30)
  v17 = lo_469
  v30 = hi_470
  let lo_471 = @simd.i32x4_min_s(v18, v29)
  let hi_472 = @simd.i32x4_max_s(v18, v29)
  v18 = lo_471
  v29 = hi_472
  let lo_473 = @simd.i32x4_min_s(v19, v28)
  let hi_474 = @simd.i32x4_max_s(v19, v28)
  v19 = lo_473
  v28 = hi_474
  let lo_475 = @simd.i32x4_min_s(v20, v27)
  let hi_476 = @simd.i32x4_max_s(v20, v27)
  v20 = lo_475
  v27 = hi_476
  let lo_477 = @simd.i32x4_min_s(v21, v26)
  let hi_478 = @simd.i32x4_max_s(v21, v26)
  v21 = lo_477
  v26 = hi_478
  let lo_479 = @simd.i32x4_min_s(v22, v25)
  let hi_480 = @simd.i32x4_max_s(v22, v25)
  v22 = lo_479
  v25 = hi_480
  let lo_481 = @simd.i32x4_min_s(v23, v24)
  let hi_482 = @simd.i32x4_max_s(v23, v24)
  v23 = lo_481
  v24 = hi_482
  let p_20 = @simd.v128_or_(
    @simd.i64x2_shl(v20, 32),
    @simd.i64x2_shr_u(v20, 32),
  )
  v20 = p_20
  let p_21 = @simd.v128_or_(
    @simd.i64x2_shl(v21, 32),
    @simd.i64x2_shr_u(v21, 32),
  )
  v21 = p_21
  let p_22 = @simd.v128_or_(
    @simd.i64x2_shl(v22, 32),
    @simd.i64x2_shr_u(v22, 32),
  )
  v22 = p_22
  let p_23 = @simd.v128_or_(
    @simd.i64x2_shl(v23, 32),
    @simd.i64x2_shr_u(v23, 32),
  )
  v23 = p_23
  let lo_483 = @simd.i32x4_min_s(v16, v23)
  let hi_484 = @simd.i32x4_max_s(v16, v23)
  v16 = lo_483
  v23 = hi_484
  let lo_485 = @simd.i32x4_min_s(v17, v22)
  let hi_486 = @simd.i32x4_max_s(v17, v22)
  v17 = lo_485
  v22 = hi_486
  let lo_487 = @simd.i32x4_min_s(v18, v21)
  let hi_488 = @simd.i32x4_max_s(v18, v21)
  v18 = lo_487
  v21 = hi_488
  let lo_489 = @simd.i32x4_min_s(v19, v20)
  let hi_490 = @simd.i32x4_max_s(v19, v20)
  v19 = lo_489
  v20 = hi_490
  let p_18 = @simd.v128_or_(
    @simd.i64x2_shl(v18, 32),
    @simd.i64x2_shr_u(v18, 32),
  )
  v18 = p_18
  let p_19 = @simd.v128_or_(
    @simd.i64x2_shl(v19, 32),
    @simd.i64x2_shr_u(v19, 32),
  )
  v19 = p_19
  let lo_491 = @simd.i32x4_min_s(v16, v19)
  let hi_492 = @simd.i32x4_max_s(v16, v19)
  v16 = lo_491
  v19 = hi_492
  let lo_493 = @simd.i32x4_min_s(v17, v18)
  let hi_494 = @simd.i32x4_max_s(v17, v18)
  v17 = lo_493
  v18 = hi_494
  let p_17 = @simd.v128_or_(
    @simd.i64x2_shl(v17, 32),
    @simd.i64x2_shr_u(v17, 32),
  )
  v17 = p_17
  let lo_495 = @simd.i32x4_min_s(v16, v17)
  let hi_496 = @simd.i32x4_max_s(v16, v17)
  v16 = lo_495
  v17 = hi_496
  let p_19 = @simd.v128_or_(
    @simd.i64x2_shl(v19, 32),
    @simd.i64x2_shr_u(v19, 32),
  )
  v19 = p_19
  let lo_497 = @simd.i32x4_min_s(v18, v19)
  let hi_498 = @simd.i32x4_max_s(v18, v19)
  v18 = lo_497
  v19 = hi_498
  let p_22 = @simd.v128_or_(
    @simd.i64x2_shl(v22, 32),
    @simd.i64x2_shr_u(v22, 32),
  )
  v22 = p_22
  let p_23 = @simd.v128_or_(
    @simd.i64x2_shl(v23, 32),
    @simd.i64x2_shr_u(v23, 32),
  )
  v23 = p_23
  let lo_499 = @simd.i32x4_min_s(v20, v23)
  let hi_500 = @simd.i32x4_max_s(v20, v23)
  v20 = lo_499
  v23 = hi_500
  let lo_501 = @simd.i32x4_min_s(v21, v22)
  let hi_502 = @simd.i32x4_max_s(v21, v22)
  v21 = lo_501
  v22 = hi_502
  let p_21 = @simd.v128_or_(
    @simd.i64x2_shl(v21, 32),
    @simd.i64x2_shr_u(v21, 32),
  )
  v21 = p_21
  let lo_503 = @simd.i32x4_min_s(v20, v21)
  let hi_504 = @simd.i32x4_max_s(v20, v21)
  v20 = lo_503
  v21 = hi_504
  let p_23 = @simd.v128_or_(
    @simd.i64x2_shl(v23, 32),
    @simd.i64x2_shr_u(v23, 32),
  )
  v23 = p_23
  let lo_505 = @simd.i32x4_min_s(v22, v23)
  let hi_506 = @simd.i32x4_max_s(v22, v23)
  v22 = lo_505
  v23 = hi_506
  let p_28 = @simd.v128_or_(
    @simd.i64x2_shl(v28, 32),
    @simd.i64x2_shr_u(v28, 32),
  )
  v28 = p_28
  let p_29 = @simd.v128_or_(
    @simd.i64x2_shl(v29, 32),
    @simd.i64x2_shr_u(v29, 32),
  )
  v29 = p_29
  let p_30 = @simd.v128_or_(
    @simd.i64x2_shl(v30, 32),
    @simd.i64x2_shr_u(v30, 32),
  )
  v30 = p_30
  let p_31 = @simd.v128_or_(
    @simd.i64x2_shl(v31, 32),
    @simd.i64x2_shr_u(v31, 32),
  )
  v31 = p_31
  let lo_507 = @simd.i32x4_min_s(v24, v31)
  let hi_508 = @simd.i32x4_max_s(v24, v31)
  v24 = lo_507
  v31 = hi_508
  let lo_509 = @simd.i32x4_min_s(v25, v30)
  let hi_510 = @simd.i32x4_max_s(v25, v30)
  v25 = lo_509
  v30 = hi_510
  let lo_511 = @simd.i32x4_min_s(v26, v29)
  let hi_512 = @simd.i32x4_max_s(v26, v29)
  v26 = lo_511
  v29 = hi_512
  let lo_513 = @simd.i32x4_min_s(v27, v28)
  let hi_514 = @simd.i32x4_max_s(v27, v28)
  v27 = lo_513
  v28 = hi_514
  let p_26 = @simd.v128_or_(
    @simd.i64x2_shl(v26, 32),
    @simd.i64x2_shr_u(v26, 32),
  )
  v26 = p_26
  let p_27 = @simd.v128_or_(
    @simd.i64x2_shl(v27, 32),
    @simd.i64x2_shr_u(v27, 32),
  )
  v27 = p_27
  let lo_515 = @simd.i32x4_min_s(v24, v27)
  let hi_516 = @simd.i32x4_max_s(v24, v27)
  v24 = lo_515
  v27 = hi_516
  let lo_517 = @simd.i32x4_min_s(v25, v26)
  let hi_518 = @simd.i32x4_max_s(v25, v26)
  v25 = lo_517
  v26 = hi_518
  let p_25 = @simd.v128_or_(
    @simd.i64x2_shl(v25, 32),
    @simd.i64x2_shr_u(v25, 32),
  )
  v25 = p_25
  let lo_519 = @simd.i32x4_min_s(v24, v25)
  let hi_520 = @simd.i32x4_max_s(v24, v25)
  v24 = lo_519
  v25 = hi_520
  let p_27 = @simd.v128_or_(
    @simd.i64x2_shl(v27, 32),
    @simd.i64x2_shr_u(v27, 32),
  )
  v27 = p_27
  let lo_521 = @simd.i32x4_min_s(v26, v27)
  let hi_522 = @simd.i32x4_max_s(v26, v27)
  v26 = lo_521
  v27 = hi_522
  let p_30 = @simd.v128_or_(
    @simd.i64x2_shl(v30, 32),
    @simd.i64x2_shr_u(v30, 32),
  )
  v30 = p_30
  let p_31 = @simd.v128_or_(
    @simd.i64x2_shl(v31, 32),
    @simd.i64x2_shr_u(v31, 32),
  )
  v31 = p_31
  let lo_523 = @simd.i32x4_min_s(v28, v31)
  let hi_524 = @simd.i32x4_max_s(v28, v31)
  v28 = lo_523
  v31 = hi_524
  let lo_525 = @simd.i32x4_min_s(v29, v30)
  let hi_526 = @simd.i32x4_max_s(v29, v30)
  v29 = lo_525
  v30 = hi_526
  let p_29 = @simd.v128_or_(
    @simd.i64x2_shl(v29, 32),
    @simd.i64x2_shr_u(v29, 32),
  )
  v29 = p_29
  let lo_527 = @simd.i32x4_min_s(v28, v29)
  let hi_528 = @simd.i32x4_max_s(v28, v29)
  v28 = lo_527
  v29 = hi_528
  let p_31 = @simd.v128_or_(
    @simd.i64x2_shl(v31, 32),
    @simd.i64x2_shr_u(v31, 32),
  )
  v31 = p_31
  let lo_529 = @simd.i32x4_min_s(v30, v31)
  let hi_530 = @simd.i32x4_max_s(v30, v31)
  v30 = lo_529
  v31 = hi_530
  let p_531 = @simd.v128_or_(@simd.i64x2_shl(v0, 32), @simd.i64x2_shr_u(v0, 32))
  let mn_532 = @simd.i32x4_min_s(p_531, v0)
  let mx_533 = @simd.i32x4_max_s(p_531, v0)
  v0 = @simd.v128_bitselect(mn_532, mx_533, mask_merge2)
  let p_534 = @simd.v128_or_(@simd.i64x2_shl(v1, 32), @simd.i64x2_shr_u(v1, 32))
  let mn_535 = @simd.i32x4_min_s(p_534, v1)
  let mx_536 = @simd.i32x4_max_s(p_534, v1)
  v1 = @simd.v128_bitselect(mn_535, mx_536, mask_merge2)
  let p_537 = @simd.v128_or_(@simd.i64x2_shl(v2, 32), @simd.i64x2_shr_u(v2, 32))
  let mn_538 = @simd.i32x4_min_s(p_537, v2)
  let mx_539 = @simd.i32x4_max_s(p_537, v2)
  v2 = @simd.v128_bitselect(mn_538, mx_539, mask_merge2)
  let p_540 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  let mn_541 = @simd.i32x4_min_s(p_540, v3)
  let mx_542 = @simd.i32x4_max_s(p_540, v3)
  v3 = @simd.v128_bitselect(mn_541, mx_542, mask_merge2)
  let p_543 = @simd.v128_or_(@simd.i64x2_shl(v4, 32), @simd.i64x2_shr_u(v4, 32))
  let mn_544 = @simd.i32x4_min_s(p_543, v4)
  let mx_545 = @simd.i32x4_max_s(p_543, v4)
  v4 = @simd.v128_bitselect(mn_544, mx_545, mask_merge2)
  let p_546 = @simd.v128_or_(@simd.i64x2_shl(v5, 32), @simd.i64x2_shr_u(v5, 32))
  let mn_547 = @simd.i32x4_min_s(p_546, v5)
  let mx_548 = @simd.i32x4_max_s(p_546, v5)
  v5 = @simd.v128_bitselect(mn_547, mx_548, mask_merge2)
  let p_549 = @simd.v128_or_(@simd.i64x2_shl(v6, 32), @simd.i64x2_shr_u(v6, 32))
  let mn_550 = @simd.i32x4_min_s(p_549, v6)
  let mx_551 = @simd.i32x4_max_s(p_549, v6)
  v6 = @simd.v128_bitselect(mn_550, mx_551, mask_merge2)
  let p_552 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  let mn_553 = @simd.i32x4_min_s(p_552, v7)
  let mx_554 = @simd.i32x4_max_s(p_552, v7)
  v7 = @simd.v128_bitselect(mn_553, mx_554, mask_merge2)
  let p_555 = @simd.v128_or_(@simd.i64x2_shl(v8, 32), @simd.i64x2_shr_u(v8, 32))
  let mn_556 = @simd.i32x4_min_s(p_555, v8)
  let mx_557 = @simd.i32x4_max_s(p_555, v8)
  v8 = @simd.v128_bitselect(mn_556, mx_557, mask_merge2)
  let p_558 = @simd.v128_or_(@simd.i64x2_shl(v9, 32), @simd.i64x2_shr_u(v9, 32))
  let mn_559 = @simd.i32x4_min_s(p_558, v9)
  let mx_560 = @simd.i32x4_max_s(p_558, v9)
  v9 = @simd.v128_bitselect(mn_559, mx_560, mask_merge2)
  let p_561 = @simd.v128_or_(
    @simd.i64x2_shl(v10, 32),
    @simd.i64x2_shr_u(v10, 32),
  )
  let mn_562 = @simd.i32x4_min_s(p_561, v10)
  let mx_563 = @simd.i32x4_max_s(p_561, v10)
  v10 = @simd.v128_bitselect(mn_562, mx_563, mask_merge2)
  let p_564 = @simd.v128_or_(
    @simd.i64x2_shl(v11, 32),
    @simd.i64x2_shr_u(v11, 32),
  )
  let mn_565 = @simd.i32x4_min_s(p_564, v11)
  let mx_566 = @simd.i32x4_max_s(p_564, v11)
  v11 = @simd.v128_bitselect(mn_565, mx_566, mask_merge2)
  let p_567 = @simd.v128_or_(
    @simd.i64x2_shl(v12, 32),
    @simd.i64x2_shr_u(v12, 32),
  )
  let mn_568 = @simd.i32x4_min_s(p_567, v12)
  let mx_569 = @simd.i32x4_max_s(p_567, v12)
  v12 = @simd.v128_bitselect(mn_568, mx_569, mask_merge2)
  let p_570 = @simd.v128_or_(
    @simd.i64x2_shl(v13, 32),
    @simd.i64x2_shr_u(v13, 32),
  )
  let mn_571 = @simd.i32x4_min_s(p_570, v13)
  let mx_572 = @simd.i32x4_max_s(p_570, v13)
  v13 = @simd.v128_bitselect(mn_571, mx_572, mask_merge2)
  let p_573 = @simd.v128_or_(
    @simd.i64x2_shl(v14, 32),
    @simd.i64x2_shr_u(v14, 32),
  )
  let mn_574 = @simd.i32x4_min_s(p_573, v14)
  let mx_575 = @simd.i32x4_max_s(p_573, v14)
  v14 = @simd.v128_bitselect(mn_574, mx_575, mask_merge2)
  let p_576 = @simd.v128_or_(
    @simd.i64x2_shl(v15, 32),
    @simd.i64x2_shr_u(v15, 32),
  )
  let mn_577 = @simd.i32x4_min_s(p_576, v15)
  let mx_578 = @simd.i32x4_max_s(p_576, v15)
  v15 = @simd.v128_bitselect(mn_577, mx_578, mask_merge2)
  let p_579 = @simd.v128_or_(
    @simd.i64x2_shl(v16, 32),
    @simd.i64x2_shr_u(v16, 32),
  )
  let mn_580 = @simd.i32x4_min_s(p_579, v16)
  let mx_581 = @simd.i32x4_max_s(p_579, v16)
  v16 = @simd.v128_bitselect(mn_580, mx_581, mask_merge2)
  let p_582 = @simd.v128_or_(
    @simd.i64x2_shl(v17, 32),
    @simd.i64x2_shr_u(v17, 32),
  )
  let mn_583 = @simd.i32x4_min_s(p_582, v17)
  let mx_584 = @simd.i32x4_max_s(p_582, v17)
  v17 = @simd.v128_bitselect(mn_583, mx_584, mask_merge2)
  let p_585 = @simd.v128_or_(
    @simd.i64x2_shl(v18, 32),
    @simd.i64x2_shr_u(v18, 32),
  )
  let mn_586 = @simd.i32x4_min_s(p_585, v18)
  let mx_587 = @simd.i32x4_max_s(p_585, v18)
  v18 = @simd.v128_bitselect(mn_586, mx_587, mask_merge2)
  let p_588 = @simd.v128_or_(
    @simd.i64x2_shl(v19, 32),
    @simd.i64x2_shr_u(v19, 32),
  )
  let mn_589 = @simd.i32x4_min_s(p_588, v19)
  let mx_590 = @simd.i32x4_max_s(p_588, v19)
  v19 = @simd.v128_bitselect(mn_589, mx_590, mask_merge2)
  let p_591 = @simd.v128_or_(
    @simd.i64x2_shl(v20, 32),
    @simd.i64x2_shr_u(v20, 32),
  )
  let mn_592 = @simd.i32x4_min_s(p_591, v20)
  let mx_593 = @simd.i32x4_max_s(p_591, v20)
  v20 = @simd.v128_bitselect(mn_592, mx_593, mask_merge2)
  let p_594 = @simd.v128_or_(
    @simd.i64x2_shl(v21, 32),
    @simd.i64x2_shr_u(v21, 32),
  )
  let mn_595 = @simd.i32x4_min_s(p_594, v21)
  let mx_596 = @simd.i32x4_max_s(p_594, v21)
  v21 = @simd.v128_bitselect(mn_595, mx_596, mask_merge2)
  let p_597 = @simd.v128_or_(
    @simd.i64x2_shl(v22, 32),
    @simd.i64x2_shr_u(v22, 32),
  )
  let mn_598 = @simd.i32x4_min_s(p_597, v22)
  let mx_599 = @simd.i32x4_max_s(p_597, v22)
  v22 = @simd.v128_bitselect(mn_598, mx_599, mask_merge2)
  let p_600 = @simd.v128_or_(
    @simd.i64x2_shl(v23, 32),
    @simd.i64x2_shr_u(v23, 32),
  )
  let mn_601 = @simd.i32x4_min_s(p_600, v23)
  let mx_602 = @simd.i32x4_max_s(p_600, v23)
  v23 = @simd.v128_bitselect(mn_601, mx_602, mask_merge2)
  let p_603 = @simd.v128_or_(
    @simd.i64x2_shl(v24, 32),
    @simd.i64x2_shr_u(v24, 32),
  )
  let mn_604 = @simd.i32x4_min_s(p_603, v24)
  let mx_605 = @simd.i32x4_max_s(p_603, v24)
  v24 = @simd.v128_bitselect(mn_604, mx_605, mask_merge2)
  let p_606 = @simd.v128_or_(
    @simd.i64x2_shl(v25, 32),
    @simd.i64x2_shr_u(v25, 32),
  )
  let mn_607 = @simd.i32x4_min_s(p_606, v25)
  let mx_608 = @simd.i32x4_max_s(p_606, v25)
  v25 = @simd.v128_bitselect(mn_607, mx_608, mask_merge2)
  let p_609 = @simd.v128_or_(
    @simd.i64x2_shl(v26, 32),
    @simd.i64x2_shr_u(v26, 32),
  )
  let mn_610 = @simd.i32x4_min_s(p_609, v26)
  let mx_611 = @simd.i32x4_max_s(p_609, v26)
  v26 = @simd.v128_bitselect(mn_610, mx_611, mask_merge2)
  let p_612 = @simd.v128_or_(
    @simd.i64x2_shl(v27, 32),
    @simd.i64x2_shr_u(v27, 32),
  )
  let mn_613 = @simd.i32x4_min_s(p_612, v27)
  let mx_614 = @simd.i32x4_max_s(p_612, v27)
  v27 = @simd.v128_bitselect(mn_613, mx_614, mask_merge2)
  let p_615 = @simd.v128_or_(
    @simd.i64x2_shl(v28, 32),
    @simd.i64x2_shr_u(v28, 32),
  )
  let mn_616 = @simd.i32x4_min_s(p_615, v28)
  let mx_617 = @simd.i32x4_max_s(p_615, v28)
  v28 = @simd.v128_bitselect(mn_616, mx_617, mask_merge2)
  let p_618 = @simd.v128_or_(
    @simd.i64x2_shl(v29, 32),
    @simd.i64x2_shr_u(v29, 32),
  )
  let mn_619 = @simd.i32x4_min_s(p_618, v29)
  let mx_620 = @simd.i32x4_max_s(p_618, v29)
  v29 = @simd.v128_bitselect(mn_619, mx_620, mask_merge2)
  let p_621 = @simd.v128_or_(
    @simd.i64x2_shl(v30, 32),
    @simd.i64x2_shr_u(v30, 32),
  )
  let mn_622 = @simd.i32x4_min_s(p_621, v30)
  let mx_623 = @simd.i32x4_max_s(p_621, v30)
  v30 = @simd.v128_bitselect(mn_622, mx_623, mask_merge2)
  let p_624 = @simd.v128_or_(
    @simd.i64x2_shl(v31, 32),
    @simd.i64x2_shr_u(v31, 32),
  )
  let mn_625 = @simd.i32x4_min_s(p_624, v31)
  let mx_626 = @simd.i32x4_max_s(p_624, v31)
  v31 = @simd.v128_bitselect(mn_625, mx_626, mask_merge2)
  let p_16 = v128_from_u64(
    (v128_high_u64(v16) >> 32) | (v128_high_u64(v16) << 32),
    (v128_low_u64(v16) >> 32) | (v128_low_u64(v16) << 32),
  )
  v16 = p_16
  let p_17 = v128_from_u64(
    (v128_high_u64(v17) >> 32) | (v128_high_u64(v17) << 32),
    (v128_low_u64(v17) >> 32) | (v128_low_u64(v17) << 32),
  )
  v17 = p_17
  let p_18 = v128_from_u64(
    (v128_high_u64(v18) >> 32) | (v128_high_u64(v18) << 32),
    (v128_low_u64(v18) >> 32) | (v128_low_u64(v18) << 32),
  )
  v18 = p_18
  let p_19 = v128_from_u64(
    (v128_high_u64(v19) >> 32) | (v128_high_u64(v19) << 32),
    (v128_low_u64(v19) >> 32) | (v128_low_u64(v19) << 32),
  )
  v19 = p_19
  let p_20 = v128_from_u64(
    (v128_high_u64(v20) >> 32) | (v128_high_u64(v20) << 32),
    (v128_low_u64(v20) >> 32) | (v128_low_u64(v20) << 32),
  )
  v20 = p_20
  let p_21 = v128_from_u64(
    (v128_high_u64(v21) >> 32) | (v128_high_u64(v21) << 32),
    (v128_low_u64(v21) >> 32) | (v128_low_u64(v21) << 32),
  )
  v21 = p_21
  let p_22 = v128_from_u64(
    (v128_high_u64(v22) >> 32) | (v128_high_u64(v22) << 32),
    (v128_low_u64(v22) >> 32) | (v128_low_u64(v22) << 32),
  )
  v22 = p_22
  let p_23 = v128_from_u64(
    (v128_high_u64(v23) >> 32) | (v128_high_u64(v23) << 32),
    (v128_low_u64(v23) >> 32) | (v128_low_u64(v23) << 32),
  )
  v23 = p_23
  let p_24 = v128_from_u64(
    (v128_high_u64(v24) >> 32) | (v128_high_u64(v24) << 32),
    (v128_low_u64(v24) >> 32) | (v128_low_u64(v24) << 32),
  )
  v24 = p_24
  let p_25 = v128_from_u64(
    (v128_high_u64(v25) >> 32) | (v128_high_u64(v25) << 32),
    (v128_low_u64(v25) >> 32) | (v128_low_u64(v25) << 32),
  )
  v25 = p_25
  let p_26 = v128_from_u64(
    (v128_high_u64(v26) >> 32) | (v128_high_u64(v26) << 32),
    (v128_low_u64(v26) >> 32) | (v128_low_u64(v26) << 32),
  )
  v26 = p_26
  let p_27 = v128_from_u64(
    (v128_high_u64(v27) >> 32) | (v128_high_u64(v27) << 32),
    (v128_low_u64(v27) >> 32) | (v128_low_u64(v27) << 32),
  )
  v27 = p_27
  let p_28 = v128_from_u64(
    (v128_high_u64(v28) >> 32) | (v128_high_u64(v28) << 32),
    (v128_low_u64(v28) >> 32) | (v128_low_u64(v28) << 32),
  )
  v28 = p_28
  let p_29 = v128_from_u64(
    (v128_high_u64(v29) >> 32) | (v128_high_u64(v29) << 32),
    (v128_low_u64(v29) >> 32) | (v128_low_u64(v29) << 32),
  )
  v29 = p_29
  let p_30 = v128_from_u64(
    (v128_high_u64(v30) >> 32) | (v128_high_u64(v30) << 32),
    (v128_low_u64(v30) >> 32) | (v128_low_u64(v30) << 32),
  )
  v30 = p_30
  let p_31 = v128_from_u64(
    (v128_high_u64(v31) >> 32) | (v128_high_u64(v31) << 32),
    (v128_low_u64(v31) >> 32) | (v128_low_u64(v31) << 32),
  )
  v31 = p_31
  let lo_627 = @simd.i32x4_min_s(v0, v31)
  let hi_628 = @simd.i32x4_max_s(v0, v31)
  v0 = lo_627
  v31 = hi_628
  let lo_629 = @simd.i32x4_min_s(v1, v30)
  let hi_630 = @simd.i32x4_max_s(v1, v30)
  v1 = lo_629
  v30 = hi_630
  let lo_631 = @simd.i32x4_min_s(v2, v29)
  let hi_632 = @simd.i32x4_max_s(v2, v29)
  v2 = lo_631
  v29 = hi_632
  let lo_633 = @simd.i32x4_min_s(v3, v28)
  let hi_634 = @simd.i32x4_max_s(v3, v28)
  v3 = lo_633
  v28 = hi_634
  let lo_635 = @simd.i32x4_min_s(v4, v27)
  let hi_636 = @simd.i32x4_max_s(v4, v27)
  v4 = lo_635
  v27 = hi_636
  let lo_637 = @simd.i32x4_min_s(v5, v26)
  let hi_638 = @simd.i32x4_max_s(v5, v26)
  v5 = lo_637
  v26 = hi_638
  let lo_639 = @simd.i32x4_min_s(v6, v25)
  let hi_640 = @simd.i32x4_max_s(v6, v25)
  v6 = lo_639
  v25 = hi_640
  let lo_641 = @simd.i32x4_min_s(v7, v24)
  let hi_642 = @simd.i32x4_max_s(v7, v24)
  v7 = lo_641
  v24 = hi_642
  let lo_643 = @simd.i32x4_min_s(v8, v23)
  let hi_644 = @simd.i32x4_max_s(v8, v23)
  v8 = lo_643
  v23 = hi_644
  let lo_645 = @simd.i32x4_min_s(v9, v22)
  let hi_646 = @simd.i32x4_max_s(v9, v22)
  v9 = lo_645
  v22 = hi_646
  let lo_647 = @simd.i32x4_min_s(v10, v21)
  let hi_648 = @simd.i32x4_max_s(v10, v21)
  v10 = lo_647
  v21 = hi_648
  let lo_649 = @simd.i32x4_min_s(v11, v20)
  let hi_650 = @simd.i32x4_max_s(v11, v20)
  v11 = lo_649
  v20 = hi_650
  let lo_651 = @simd.i32x4_min_s(v12, v19)
  let hi_652 = @simd.i32x4_max_s(v12, v19)
  v12 = lo_651
  v19 = hi_652
  let lo_653 = @simd.i32x4_min_s(v13, v18)
  let hi_654 = @simd.i32x4_max_s(v13, v18)
  v13 = lo_653
  v18 = hi_654
  let lo_655 = @simd.i32x4_min_s(v14, v17)
  let hi_656 = @simd.i32x4_max_s(v14, v17)
  v14 = lo_655
  v17 = hi_656
  let lo_657 = @simd.i32x4_min_s(v15, v16)
  let hi_658 = @simd.i32x4_max_s(v15, v16)
  v15 = lo_657
  v16 = hi_658
  let p_8 = v128_from_u64(
    (v128_high_u64(v8) >> 32) | (v128_high_u64(v8) << 32),
    (v128_low_u64(v8) >> 32) | (v128_low_u64(v8) << 32),
  )
  v8 = p_8
  let p_9 = v128_from_u64(
    (v128_high_u64(v9) >> 32) | (v128_high_u64(v9) << 32),
    (v128_low_u64(v9) >> 32) | (v128_low_u64(v9) << 32),
  )
  v9 = p_9
  let p_10 = v128_from_u64(
    (v128_high_u64(v10) >> 32) | (v128_high_u64(v10) << 32),
    (v128_low_u64(v10) >> 32) | (v128_low_u64(v10) << 32),
  )
  v10 = p_10
  let p_11 = v128_from_u64(
    (v128_high_u64(v11) >> 32) | (v128_high_u64(v11) << 32),
    (v128_low_u64(v11) >> 32) | (v128_low_u64(v11) << 32),
  )
  v11 = p_11
  let p_12 = v128_from_u64(
    (v128_high_u64(v12) >> 32) | (v128_high_u64(v12) << 32),
    (v128_low_u64(v12) >> 32) | (v128_low_u64(v12) << 32),
  )
  v12 = p_12
  let p_13 = v128_from_u64(
    (v128_high_u64(v13) >> 32) | (v128_high_u64(v13) << 32),
    (v128_low_u64(v13) >> 32) | (v128_low_u64(v13) << 32),
  )
  v13 = p_13
  let p_14 = v128_from_u64(
    (v128_high_u64(v14) >> 32) | (v128_high_u64(v14) << 32),
    (v128_low_u64(v14) >> 32) | (v128_low_u64(v14) << 32),
  )
  v14 = p_14
  let p_15 = v128_from_u64(
    (v128_high_u64(v15) >> 32) | (v128_high_u64(v15) << 32),
    (v128_low_u64(v15) >> 32) | (v128_low_u64(v15) << 32),
  )
  v15 = p_15
  let lo_659 = @simd.i32x4_min_s(v0, v15)
  let hi_660 = @simd.i32x4_max_s(v0, v15)
  v0 = lo_659
  v15 = hi_660
  let lo_661 = @simd.i32x4_min_s(v1, v14)
  let hi_662 = @simd.i32x4_max_s(v1, v14)
  v1 = lo_661
  v14 = hi_662
  let lo_663 = @simd.i32x4_min_s(v2, v13)
  let hi_664 = @simd.i32x4_max_s(v2, v13)
  v2 = lo_663
  v13 = hi_664
  let lo_665 = @simd.i32x4_min_s(v3, v12)
  let hi_666 = @simd.i32x4_max_s(v3, v12)
  v3 = lo_665
  v12 = hi_666
  let lo_667 = @simd.i32x4_min_s(v4, v11)
  let hi_668 = @simd.i32x4_max_s(v4, v11)
  v4 = lo_667
  v11 = hi_668
  let lo_669 = @simd.i32x4_min_s(v5, v10)
  let hi_670 = @simd.i32x4_max_s(v5, v10)
  v5 = lo_669
  v10 = hi_670
  let lo_671 = @simd.i32x4_min_s(v6, v9)
  let hi_672 = @simd.i32x4_max_s(v6, v9)
  v6 = lo_671
  v9 = hi_672
  let lo_673 = @simd.i32x4_min_s(v7, v8)
  let hi_674 = @simd.i32x4_max_s(v7, v8)
  v7 = lo_673
  v8 = hi_674
  let p_4 = v128_from_u64(
    (v128_high_u64(v4) >> 32) | (v128_high_u64(v4) << 32),
    (v128_low_u64(v4) >> 32) | (v128_low_u64(v4) << 32),
  )
  v4 = p_4
  let p_5 = v128_from_u64(
    (v128_high_u64(v5) >> 32) | (v128_high_u64(v5) << 32),
    (v128_low_u64(v5) >> 32) | (v128_low_u64(v5) << 32),
  )
  v5 = p_5
  let p_6 = v128_from_u64(
    (v128_high_u64(v6) >> 32) | (v128_high_u64(v6) << 32),
    (v128_low_u64(v6) >> 32) | (v128_low_u64(v6) << 32),
  )
  v6 = p_6
  let p_7 = v128_from_u64(
    (v128_high_u64(v7) >> 32) | (v128_high_u64(v7) << 32),
    (v128_low_u64(v7) >> 32) | (v128_low_u64(v7) << 32),
  )
  v7 = p_7
  let lo_675 = @simd.i32x4_min_s(v0, v7)
  let hi_676 = @simd.i32x4_max_s(v0, v7)
  v0 = lo_675
  v7 = hi_676
  let lo_677 = @simd.i32x4_min_s(v1, v6)
  let hi_678 = @simd.i32x4_max_s(v1, v6)
  v1 = lo_677
  v6 = hi_678
  let lo_679 = @simd.i32x4_min_s(v2, v5)
  let hi_680 = @simd.i32x4_max_s(v2, v5)
  v2 = lo_679
  v5 = hi_680
  let lo_681 = @simd.i32x4_min_s(v3, v4)
  let hi_682 = @simd.i32x4_max_s(v3, v4)
  v3 = lo_681
  v4 = hi_682
  let p_2 = v128_from_u64(
    (v128_high_u64(v2) >> 32) | (v128_high_u64(v2) << 32),
    (v128_low_u64(v2) >> 32) | (v128_low_u64(v2) << 32),
  )
  v2 = p_2
  let p_3 = v128_from_u64(
    (v128_high_u64(v3) >> 32) | (v128_high_u64(v3) << 32),
    (v128_low_u64(v3) >> 32) | (v128_low_u64(v3) << 32),
  )
  v3 = p_3
  let lo_683 = @simd.i32x4_min_s(v0, v3)
  let hi_684 = @simd.i32x4_max_s(v0, v3)
  v0 = lo_683
  v3 = hi_684
  let lo_685 = @simd.i32x4_min_s(v1, v2)
  let hi_686 = @simd.i32x4_max_s(v1, v2)
  v1 = lo_685
  v2 = hi_686
  let p_1 = v128_from_u64(
    (v128_high_u64(v1) >> 32) | (v128_high_u64(v1) << 32),
    (v128_low_u64(v1) >> 32) | (v128_low_u64(v1) << 32),
  )
  v1 = p_1
  let lo_687 = @simd.i32x4_min_s(v0, v1)
  let hi_688 = @simd.i32x4_max_s(v0, v1)
  v0 = lo_687
  v1 = hi_688
  let p_3 = v128_from_u64(
    (v128_high_u64(v3) >> 32) | (v128_high_u64(v3) << 32),
    (v128_low_u64(v3) >> 32) | (v128_low_u64(v3) << 32),
  )
  v3 = p_3
  let lo_689 = @simd.i32x4_min_s(v2, v3)
  let hi_690 = @simd.i32x4_max_s(v2, v3)
  v2 = lo_689
  v3 = hi_690
  let p_6 = v128_from_u64(
    (v128_high_u64(v6) >> 32) | (v128_high_u64(v6) << 32),
    (v128_low_u64(v6) >> 32) | (v128_low_u64(v6) << 32),
  )
  v6 = p_6
  let p_7 = v128_from_u64(
    (v128_high_u64(v7) >> 32) | (v128_high_u64(v7) << 32),
    (v128_low_u64(v7) >> 32) | (v128_low_u64(v7) << 32),
  )
  v7 = p_7
  let lo_691 = @simd.i32x4_min_s(v4, v7)
  let hi_692 = @simd.i32x4_max_s(v4, v7)
  v4 = lo_691
  v7 = hi_692
  let lo_693 = @simd.i32x4_min_s(v5, v6)
  let hi_694 = @simd.i32x4_max_s(v5, v6)
  v5 = lo_693
  v6 = hi_694
  let p_5 = v128_from_u64(
    (v128_high_u64(v5) >> 32) | (v128_high_u64(v5) << 32),
    (v128_low_u64(v5) >> 32) | (v128_low_u64(v5) << 32),
  )
  v5 = p_5
  let lo_695 = @simd.i32x4_min_s(v4, v5)
  let hi_696 = @simd.i32x4_max_s(v4, v5)
  v4 = lo_695
  v5 = hi_696
  let p_7 = v128_from_u64(
    (v128_high_u64(v7) >> 32) | (v128_high_u64(v7) << 32),
    (v128_low_u64(v7) >> 32) | (v128_low_u64(v7) << 32),
  )
  v7 = p_7
  let lo_697 = @simd.i32x4_min_s(v6, v7)
  let hi_698 = @simd.i32x4_max_s(v6, v7)
  v6 = lo_697
  v7 = hi_698
  let p_12 = v128_from_u64(
    (v128_high_u64(v12) >> 32) | (v128_high_u64(v12) << 32),
    (v128_low_u64(v12) >> 32) | (v128_low_u64(v12) << 32),
  )
  v12 = p_12
  let p_13 = v128_from_u64(
    (v128_high_u64(v13) >> 32) | (v128_high_u64(v13) << 32),
    (v128_low_u64(v13) >> 32) | (v128_low_u64(v13) << 32),
  )
  v13 = p_13
  let p_14 = v128_from_u64(
    (v128_high_u64(v14) >> 32) | (v128_high_u64(v14) << 32),
    (v128_low_u64(v14) >> 32) | (v128_low_u64(v14) << 32),
  )
  v14 = p_14
  let p_15 = v128_from_u64(
    (v128_high_u64(v15) >> 32) | (v128_high_u64(v15) << 32),
    (v128_low_u64(v15) >> 32) | (v128_low_u64(v15) << 32),
  )
  v15 = p_15
  let lo_699 = @simd.i32x4_min_s(v8, v15)
  let hi_700 = @simd.i32x4_max_s(v8, v15)
  v8 = lo_699
  v15 = hi_700
  let lo_701 = @simd.i32x4_min_s(v9, v14)
  let hi_702 = @simd.i32x4_max_s(v9, v14)
  v9 = lo_701
  v14 = hi_702
  let lo_703 = @simd.i32x4_min_s(v10, v13)
  let hi_704 = @simd.i32x4_max_s(v10, v13)
  v10 = lo_703
  v13 = hi_704
  let lo_705 = @simd.i32x4_min_s(v11, v12)
  let hi_706 = @simd.i32x4_max_s(v11, v12)
  v11 = lo_705
  v12 = hi_706
  let p_10 = v128_from_u64(
    (v128_high_u64(v10) >> 32) | (v128_high_u64(v10) << 32),
    (v128_low_u64(v10) >> 32) | (v128_low_u64(v10) << 32),
  )
  v10 = p_10
  let p_11 = v128_from_u64(
    (v128_high_u64(v11) >> 32) | (v128_high_u64(v11) << 32),
    (v128_low_u64(v11) >> 32) | (v128_low_u64(v11) << 32),
  )
  v11 = p_11
  let lo_707 = @simd.i32x4_min_s(v8, v11)
  let hi_708 = @simd.i32x4_max_s(v8, v11)
  v8 = lo_707
  v11 = hi_708
  let lo_709 = @simd.i32x4_min_s(v9, v10)
  let hi_710 = @simd.i32x4_max_s(v9, v10)
  v9 = lo_709
  v10 = hi_710
  let p_9 = v128_from_u64(
    (v128_high_u64(v9) >> 32) | (v128_high_u64(v9) << 32),
    (v128_low_u64(v9) >> 32) | (v128_low_u64(v9) << 32),
  )
  v9 = p_9
  let lo_711 = @simd.i32x4_min_s(v8, v9)
  let hi_712 = @simd.i32x4_max_s(v8, v9)
  v8 = lo_711
  v9 = hi_712
  let p_11 = v128_from_u64(
    (v128_high_u64(v11) >> 32) | (v128_high_u64(v11) << 32),
    (v128_low_u64(v11) >> 32) | (v128_low_u64(v11) << 32),
  )
  v11 = p_11
  let lo_713 = @simd.i32x4_min_s(v10, v11)
  let hi_714 = @simd.i32x4_max_s(v10, v11)
  v10 = lo_713
  v11 = hi_714
  let p_14 = v128_from_u64(
    (v128_high_u64(v14) >> 32) | (v128_high_u64(v14) << 32),
    (v128_low_u64(v14) >> 32) | (v128_low_u64(v14) << 32),
  )
  v14 = p_14
  let p_15 = v128_from_u64(
    (v128_high_u64(v15) >> 32) | (v128_high_u64(v15) << 32),
    (v128_low_u64(v15) >> 32) | (v128_low_u64(v15) << 32),
  )
  v15 = p_15
  let lo_715 = @simd.i32x4_min_s(v12, v15)
  let hi_716 = @simd.i32x4_max_s(v12, v15)
  v12 = lo_715
  v15 = hi_716
  let lo_717 = @simd.i32x4_min_s(v13, v14)
  let hi_718 = @simd.i32x4_max_s(v13, v14)
  v13 = lo_717
  v14 = hi_718
  let p_13 = v128_from_u64(
    (v128_high_u64(v13) >> 32) | (v128_high_u64(v13) << 32),
    (v128_low_u64(v13) >> 32) | (v128_low_u64(v13) << 32),
  )
  v13 = p_13
  let lo_719 = @simd.i32x4_min_s(v12, v13)
  let hi_720 = @simd.i32x4_max_s(v12, v13)
  v12 = lo_719
  v13 = hi_720
  let p_15 = v128_from_u64(
    (v128_high_u64(v15) >> 32) | (v128_high_u64(v15) << 32),
    (v128_low_u64(v15) >> 32) | (v128_low_u64(v15) << 32),
  )
  v15 = p_15
  let lo_721 = @simd.i32x4_min_s(v14, v15)
  let hi_722 = @simd.i32x4_max_s(v14, v15)
  v14 = lo_721
  v15 = hi_722
  let p_24 = v128_from_u64(
    (v128_high_u64(v24) >> 32) | (v128_high_u64(v24) << 32),
    (v128_low_u64(v24) >> 32) | (v128_low_u64(v24) << 32),
  )
  v24 = p_24
  let p_25 = v128_from_u64(
    (v128_high_u64(v25) >> 32) | (v128_high_u64(v25) << 32),
    (v128_low_u64(v25) >> 32) | (v128_low_u64(v25) << 32),
  )
  v25 = p_25
  let p_26 = v128_from_u64(
    (v128_high_u64(v26) >> 32) | (v128_high_u64(v26) << 32),
    (v128_low_u64(v26) >> 32) | (v128_low_u64(v26) << 32),
  )
  v26 = p_26
  let p_27 = v128_from_u64(
    (v128_high_u64(v27) >> 32) | (v128_high_u64(v27) << 32),
    (v128_low_u64(v27) >> 32) | (v128_low_u64(v27) << 32),
  )
  v27 = p_27
  let p_28 = v128_from_u64(
    (v128_high_u64(v28) >> 32) | (v128_high_u64(v28) << 32),
    (v128_low_u64(v28) >> 32) | (v128_low_u64(v28) << 32),
  )
  v28 = p_28
  let p_29 = v128_from_u64(
    (v128_high_u64(v29) >> 32) | (v128_high_u64(v29) << 32),
    (v128_low_u64(v29) >> 32) | (v128_low_u64(v29) << 32),
  )
  v29 = p_29
  let p_30 = v128_from_u64(
    (v128_high_u64(v30) >> 32) | (v128_high_u64(v30) << 32),
    (v128_low_u64(v30) >> 32) | (v128_low_u64(v30) << 32),
  )
  v30 = p_30
  let p_31 = v128_from_u64(
    (v128_high_u64(v31) >> 32) | (v128_high_u64(v31) << 32),
    (v128_low_u64(v31) >> 32) | (v128_low_u64(v31) << 32),
  )
  v31 = p_31
  let lo_723 = @simd.i32x4_min_s(v16, v31)
  let hi_724 = @simd.i32x4_max_s(v16, v31)
  v16 = lo_723
  v31 = hi_724
  let lo_725 = @simd.i32x4_min_s(v17, v30)
  let hi_726 = @simd.i32x4_max_s(v17, v30)
  v17 = lo_725
  v30 = hi_726
  let lo_727 = @simd.i32x4_min_s(v18, v29)
  let hi_728 = @simd.i32x4_max_s(v18, v29)
  v18 = lo_727
  v29 = hi_728
  let lo_729 = @simd.i32x4_min_s(v19, v28)
  let hi_730 = @simd.i32x4_max_s(v19, v28)
  v19 = lo_729
  v28 = hi_730
  let lo_731 = @simd.i32x4_min_s(v20, v27)
  let hi_732 = @simd.i32x4_max_s(v20, v27)
  v20 = lo_731
  v27 = hi_732
  let lo_733 = @simd.i32x4_min_s(v21, v26)
  let hi_734 = @simd.i32x4_max_s(v21, v26)
  v21 = lo_733
  v26 = hi_734
  let lo_735 = @simd.i32x4_min_s(v22, v25)
  let hi_736 = @simd.i32x4_max_s(v22, v25)
  v22 = lo_735
  v25 = hi_736
  let lo_737 = @simd.i32x4_min_s(v23, v24)
  let hi_738 = @simd.i32x4_max_s(v23, v24)
  v23 = lo_737
  v24 = hi_738
  let p_20 = v128_from_u64(
    (v128_high_u64(v20) >> 32) | (v128_high_u64(v20) << 32),
    (v128_low_u64(v20) >> 32) | (v128_low_u64(v20) << 32),
  )
  v20 = p_20
  let p_21 = v128_from_u64(
    (v128_high_u64(v21) >> 32) | (v128_high_u64(v21) << 32),
    (v128_low_u64(v21) >> 32) | (v128_low_u64(v21) << 32),
  )
  v21 = p_21
  let p_22 = v128_from_u64(
    (v128_high_u64(v22) >> 32) | (v128_high_u64(v22) << 32),
    (v128_low_u64(v22) >> 32) | (v128_low_u64(v22) << 32),
  )
  v22 = p_22
  let p_23 = v128_from_u64(
    (v128_high_u64(v23) >> 32) | (v128_high_u64(v23) << 32),
    (v128_low_u64(v23) >> 32) | (v128_low_u64(v23) << 32),
  )
  v23 = p_23
  let lo_739 = @simd.i32x4_min_s(v16, v23)
  let hi_740 = @simd.i32x4_max_s(v16, v23)
  v16 = lo_739
  v23 = hi_740
  let lo_741 = @simd.i32x4_min_s(v17, v22)
  let hi_742 = @simd.i32x4_max_s(v17, v22)
  v17 = lo_741
  v22 = hi_742
  let lo_743 = @simd.i32x4_min_s(v18, v21)
  let hi_744 = @simd.i32x4_max_s(v18, v21)
  v18 = lo_743
  v21 = hi_744
  let lo_745 = @simd.i32x4_min_s(v19, v20)
  let hi_746 = @simd.i32x4_max_s(v19, v20)
  v19 = lo_745
  v20 = hi_746
  let p_18 = v128_from_u64(
    (v128_high_u64(v18) >> 32) | (v128_high_u64(v18) << 32),
    (v128_low_u64(v18) >> 32) | (v128_low_u64(v18) << 32),
  )
  v18 = p_18
  let p_19 = v128_from_u64(
    (v128_high_u64(v19) >> 32) | (v128_high_u64(v19) << 32),
    (v128_low_u64(v19) >> 32) | (v128_low_u64(v19) << 32),
  )
  v19 = p_19
  let lo_747 = @simd.i32x4_min_s(v16, v19)
  let hi_748 = @simd.i32x4_max_s(v16, v19)
  v16 = lo_747
  v19 = hi_748
  let lo_749 = @simd.i32x4_min_s(v17, v18)
  let hi_750 = @simd.i32x4_max_s(v17, v18)
  v17 = lo_749
  v18 = hi_750
  let p_17 = v128_from_u64(
    (v128_high_u64(v17) >> 32) | (v128_high_u64(v17) << 32),
    (v128_low_u64(v17) >> 32) | (v128_low_u64(v17) << 32),
  )
  v17 = p_17
  let lo_751 = @simd.i32x4_min_s(v16, v17)
  let hi_752 = @simd.i32x4_max_s(v16, v17)
  v16 = lo_751
  v17 = hi_752
  let p_19 = v128_from_u64(
    (v128_high_u64(v19) >> 32) | (v128_high_u64(v19) << 32),
    (v128_low_u64(v19) >> 32) | (v128_low_u64(v19) << 32),
  )
  v19 = p_19
  let lo_753 = @simd.i32x4_min_s(v18, v19)
  let hi_754 = @simd.i32x4_max_s(v18, v19)
  v18 = lo_753
  v19 = hi_754
  let p_22 = v128_from_u64(
    (v128_high_u64(v22) >> 32) | (v128_high_u64(v22) << 32),
    (v128_low_u64(v22) >> 32) | (v128_low_u64(v22) << 32),
  )
  v22 = p_22
  let p_23 = v128_from_u64(
    (v128_high_u64(v23) >> 32) | (v128_high_u64(v23) << 32),
    (v128_low_u64(v23) >> 32) | (v128_low_u64(v23) << 32),
  )
  v23 = p_23
  let lo_755 = @simd.i32x4_min_s(v20, v23)
  let hi_756 = @simd.i32x4_max_s(v20, v23)
  v20 = lo_755
  v23 = hi_756
  let lo_757 = @simd.i32x4_min_s(v21, v22)
  let hi_758 = @simd.i32x4_max_s(v21, v22)
  v21 = lo_757
  v22 = hi_758
  let p_21 = v128_from_u64(
    (v128_high_u64(v21) >> 32) | (v128_high_u64(v21) << 32),
    (v128_low_u64(v21) >> 32) | (v128_low_u64(v21) << 32),
  )
  v21 = p_21
  let lo_759 = @simd.i32x4_min_s(v20, v21)
  let hi_760 = @simd.i32x4_max_s(v20, v21)
  v20 = lo_759
  v21 = hi_760
  let p_23 = v128_from_u64(
    (v128_high_u64(v23) >> 32) | (v128_high_u64(v23) << 32),
    (v128_low_u64(v23) >> 32) | (v128_low_u64(v23) << 32),
  )
  v23 = p_23
  let lo_761 = @simd.i32x4_min_s(v22, v23)
  let hi_762 = @simd.i32x4_max_s(v22, v23)
  v22 = lo_761
  v23 = hi_762
  let p_28 = v128_from_u64(
    (v128_high_u64(v28) >> 32) | (v128_high_u64(v28) << 32),
    (v128_low_u64(v28) >> 32) | (v128_low_u64(v28) << 32),
  )
  v28 = p_28
  let p_29 = v128_from_u64(
    (v128_high_u64(v29) >> 32) | (v128_high_u64(v29) << 32),
    (v128_low_u64(v29) >> 32) | (v128_low_u64(v29) << 32),
  )
  v29 = p_29
  let p_30 = v128_from_u64(
    (v128_high_u64(v30) >> 32) | (v128_high_u64(v30) << 32),
    (v128_low_u64(v30) >> 32) | (v128_low_u64(v30) << 32),
  )
  v30 = p_30
  let p_31 = v128_from_u64(
    (v128_high_u64(v31) >> 32) | (v128_high_u64(v31) << 32),
    (v128_low_u64(v31) >> 32) | (v128_low_u64(v31) << 32),
  )
  v31 = p_31
  let lo_763 = @simd.i32x4_min_s(v24, v31)
  let hi_764 = @simd.i32x4_max_s(v24, v31)
  v24 = lo_763
  v31 = hi_764
  let lo_765 = @simd.i32x4_min_s(v25, v30)
  let hi_766 = @simd.i32x4_max_s(v25, v30)
  v25 = lo_765
  v30 = hi_766
  let lo_767 = @simd.i32x4_min_s(v26, v29)
  let hi_768 = @simd.i32x4_max_s(v26, v29)
  v26 = lo_767
  v29 = hi_768
  let lo_769 = @simd.i32x4_min_s(v27, v28)
  let hi_770 = @simd.i32x4_max_s(v27, v28)
  v27 = lo_769
  v28 = hi_770
  let p_26 = v128_from_u64(
    (v128_high_u64(v26) >> 32) | (v128_high_u64(v26) << 32),
    (v128_low_u64(v26) >> 32) | (v128_low_u64(v26) << 32),
  )
  v26 = p_26
  let p_27 = v128_from_u64(
    (v128_high_u64(v27) >> 32) | (v128_high_u64(v27) << 32),
    (v128_low_u64(v27) >> 32) | (v128_low_u64(v27) << 32),
  )
  v27 = p_27
  let lo_771 = @simd.i32x4_min_s(v24, v27)
  let hi_772 = @simd.i32x4_max_s(v24, v27)
  v24 = lo_771
  v27 = hi_772
  let lo_773 = @simd.i32x4_min_s(v25, v26)
  let hi_774 = @simd.i32x4_max_s(v25, v26)
  v25 = lo_773
  v26 = hi_774
  let p_25 = v128_from_u64(
    (v128_high_u64(v25) >> 32) | (v128_high_u64(v25) << 32),
    (v128_low_u64(v25) >> 32) | (v128_low_u64(v25) << 32),
  )
  v25 = p_25
  let lo_775 = @simd.i32x4_min_s(v24, v25)
  let hi_776 = @simd.i32x4_max_s(v24, v25)
  v24 = lo_775
  v25 = hi_776
  let p_27 = v128_from_u64(
    (v128_high_u64(v27) >> 32) | (v128_high_u64(v27) << 32),
    (v128_low_u64(v27) >> 32) | (v128_low_u64(v27) << 32),
  )
  v27 = p_27
  let lo_777 = @simd.i32x4_min_s(v26, v27)
  let hi_778 = @simd.i32x4_max_s(v26, v27)
  v26 = lo_777
  v27 = hi_778
  let p_30 = v128_from_u64(
    (v128_high_u64(v30) >> 32) | (v128_high_u64(v30) << 32),
    (v128_low_u64(v30) >> 32) | (v128_low_u64(v30) << 32),
  )
  v30 = p_30
  let p_31 = v128_from_u64(
    (v128_high_u64(v31) >> 32) | (v128_high_u64(v31) << 32),
    (v128_low_u64(v31) >> 32) | (v128_low_u64(v31) << 32),
  )
  v31 = p_31
  let lo_779 = @simd.i32x4_min_s(v28, v31)
  let hi_780 = @simd.i32x4_max_s(v28, v31)
  v28 = lo_779
  v31 = hi_780
  let lo_781 = @simd.i32x4_min_s(v29, v30)
  let hi_782 = @simd.i32x4_max_s(v29, v30)
  v29 = lo_781
  v30 = hi_782
  let p_29 = v128_from_u64(
    (v128_high_u64(v29) >> 32) | (v128_high_u64(v29) << 32),
    (v128_low_u64(v29) >> 32) | (v128_low_u64(v29) << 32),
  )
  v29 = p_29
  let lo_783 = @simd.i32x4_min_s(v28, v29)
  let hi_784 = @simd.i32x4_max_s(v28, v29)
  v28 = lo_783
  v29 = hi_784
  let p_31 = v128_from_u64(
    (v128_high_u64(v31) >> 32) | (v128_high_u64(v31) << 32),
    (v128_low_u64(v31) >> 32) | (v128_low_u64(v31) << 32),
  )
  v31 = p_31
  let lo_785 = @simd.i32x4_min_s(v30, v31)
  let hi_786 = @simd.i32x4_max_s(v30, v31)
  v30 = lo_785
  v31 = hi_786
  let p_787 = v128_from_u64(
    (v128_high_u64(v0) >> 32) | (v128_high_u64(v0) << 32),
    (v128_low_u64(v0) >> 32) | (v128_low_u64(v0) << 32),
  )
  let mn_788 = @simd.i32x4_min_s(p_787, v0)
  let mx_789 = @simd.i32x4_max_s(p_787, v0)
  v0 = @simd.v128_bitselect(mn_788, mx_789, mask_merge4)
  let p_790 = v128_from_u64(
    (v128_high_u64(v1) >> 32) | (v128_high_u64(v1) << 32),
    (v128_low_u64(v1) >> 32) | (v128_low_u64(v1) << 32),
  )
  let mn_791 = @simd.i32x4_min_s(p_790, v1)
  let mx_792 = @simd.i32x4_max_s(p_790, v1)
  v1 = @simd.v128_bitselect(mn_791, mx_792, mask_merge4)
  let p_793 = v128_from_u64(
    (v128_high_u64(v2) >> 32) | (v128_high_u64(v2) << 32),
    (v128_low_u64(v2) >> 32) | (v128_low_u64(v2) << 32),
  )
  let mn_794 = @simd.i32x4_min_s(p_793, v2)
  let mx_795 = @simd.i32x4_max_s(p_793, v2)
  v2 = @simd.v128_bitselect(mn_794, mx_795, mask_merge4)
  let p_796 = v128_from_u64(
    (v128_high_u64(v3) >> 32) | (v128_high_u64(v3) << 32),
    (v128_low_u64(v3) >> 32) | (v128_low_u64(v3) << 32),
  )
  let mn_797 = @simd.i32x4_min_s(p_796, v3)
  let mx_798 = @simd.i32x4_max_s(p_796, v3)
  v3 = @simd.v128_bitselect(mn_797, mx_798, mask_merge4)
  let p_799 = v128_from_u64(
    (v128_high_u64(v4) >> 32) | (v128_high_u64(v4) << 32),
    (v128_low_u64(v4) >> 32) | (v128_low_u64(v4) << 32),
  )
  let mn_800 = @simd.i32x4_min_s(p_799, v4)
  let mx_801 = @simd.i32x4_max_s(p_799, v4)
  v4 = @simd.v128_bitselect(mn_800, mx_801, mask_merge4)
  let p_802 = v128_from_u64(
    (v128_high_u64(v5) >> 32) | (v128_high_u64(v5) << 32),
    (v128_low_u64(v5) >> 32) | (v128_low_u64(v5) << 32),
  )
  let mn_803 = @simd.i32x4_min_s(p_802, v5)
  let mx_804 = @simd.i32x4_max_s(p_802, v5)
  v5 = @simd.v128_bitselect(mn_803, mx_804, mask_merge4)
  let p_805 = v128_from_u64(
    (v128_high_u64(v6) >> 32) | (v128_high_u64(v6) << 32),
    (v128_low_u64(v6) >> 32) | (v128_low_u64(v6) << 32),
  )
  let mn_806 = @simd.i32x4_min_s(p_805, v6)
  let mx_807 = @simd.i32x4_max_s(p_805, v6)
  v6 = @simd.v128_bitselect(mn_806, mx_807, mask_merge4)
  let p_808 = v128_from_u64(
    (v128_high_u64(v7) >> 32) | (v128_high_u64(v7) << 32),
    (v128_low_u64(v7) >> 32) | (v128_low_u64(v7) << 32),
  )
  let mn_809 = @simd.i32x4_min_s(p_808, v7)
  let mx_810 = @simd.i32x4_max_s(p_808, v7)
  v7 = @simd.v128_bitselect(mn_809, mx_810, mask_merge4)
  let p_811 = v128_from_u64(
    (v128_high_u64(v8) >> 32) | (v128_high_u64(v8) << 32),
    (v128_low_u64(v8) >> 32) | (v128_low_u64(v8) << 32),
  )
  let mn_812 = @simd.i32x4_min_s(p_811, v8)
  let mx_813 = @simd.i32x4_max_s(p_811, v8)
  v8 = @simd.v128_bitselect(mn_812, mx_813, mask_merge4)
  let p_814 = v128_from_u64(
    (v128_high_u64(v9) >> 32) | (v128_high_u64(v9) << 32),
    (v128_low_u64(v9) >> 32) | (v128_low_u64(v9) << 32),
  )
  let mn_815 = @simd.i32x4_min_s(p_814, v9)
  let mx_816 = @simd.i32x4_max_s(p_814, v9)
  v9 = @simd.v128_bitselect(mn_815, mx_816, mask_merge4)
  let p_817 = v128_from_u64(
    (v128_high_u64(v10) >> 32) | (v128_high_u64(v10) << 32),
    (v128_low_u64(v10) >> 32) | (v128_low_u64(v10) << 32),
  )
  let mn_818 = @simd.i32x4_min_s(p_817, v10)
  let mx_819 = @simd.i32x4_max_s(p_817, v10)
  v10 = @simd.v128_bitselect(mn_818, mx_819, mask_merge4)
  let p_820 = v128_from_u64(
    (v128_high_u64(v11) >> 32) | (v128_high_u64(v11) << 32),
    (v128_low_u64(v11) >> 32) | (v128_low_u64(v11) << 32),
  )
  let mn_821 = @simd.i32x4_min_s(p_820, v11)
  let mx_822 = @simd.i32x4_max_s(p_820, v11)
  v11 = @simd.v128_bitselect(mn_821, mx_822, mask_merge4)
  let p_823 = v128_from_u64(
    (v128_high_u64(v12) >> 32) | (v128_high_u64(v12) << 32),
    (v128_low_u64(v12) >> 32) | (v128_low_u64(v12) << 32),
  )
  let mn_824 = @simd.i32x4_min_s(p_823, v12)
  let mx_825 = @simd.i32x4_max_s(p_823, v12)
  v12 = @simd.v128_bitselect(mn_824, mx_825, mask_merge4)
  let p_826 = v128_from_u64(
    (v128_high_u64(v13) >> 32) | (v128_high_u64(v13) << 32),
    (v128_low_u64(v13) >> 32) | (v128_low_u64(v13) << 32),
  )
  let mn_827 = @simd.i32x4_min_s(p_826, v13)
  let mx_828 = @simd.i32x4_max_s(p_826, v13)
  v13 = @simd.v128_bitselect(mn_827, mx_828, mask_merge4)
  let p_829 = v128_from_u64(
    (v128_high_u64(v14) >> 32) | (v128_high_u64(v14) << 32),
    (v128_low_u64(v14) >> 32) | (v128_low_u64(v14) << 32),
  )
  let mn_830 = @simd.i32x4_min_s(p_829, v14)
  let mx_831 = @simd.i32x4_max_s(p_829, v14)
  v14 = @simd.v128_bitselect(mn_830, mx_831, mask_merge4)
  let p_832 = v128_from_u64(
    (v128_high_u64(v15) >> 32) | (v128_high_u64(v15) << 32),
    (v128_low_u64(v15) >> 32) | (v128_low_u64(v15) << 32),
  )
  let mn_833 = @simd.i32x4_min_s(p_832, v15)
  let mx_834 = @simd.i32x4_max_s(p_832, v15)
  v15 = @simd.v128_bitselect(mn_833, mx_834, mask_merge4)
  let p_835 = v128_from_u64(
    (v128_high_u64(v16) >> 32) | (v128_high_u64(v16) << 32),
    (v128_low_u64(v16) >> 32) | (v128_low_u64(v16) << 32),
  )
  let mn_836 = @simd.i32x4_min_s(p_835, v16)
  let mx_837 = @simd.i32x4_max_s(p_835, v16)
  v16 = @simd.v128_bitselect(mn_836, mx_837, mask_merge4)
  let p_838 = v128_from_u64(
    (v128_high_u64(v17) >> 32) | (v128_high_u64(v17) << 32),
    (v128_low_u64(v17) >> 32) | (v128_low_u64(v17) << 32),
  )
  let mn_839 = @simd.i32x4_min_s(p_838, v17)
  let mx_840 = @simd.i32x4_max_s(p_838, v17)
  v17 = @simd.v128_bitselect(mn_839, mx_840, mask_merge4)
  let p_841 = v128_from_u64(
    (v128_high_u64(v18) >> 32) | (v128_high_u64(v18) << 32),
    (v128_low_u64(v18) >> 32) | (v128_low_u64(v18) << 32),
  )
  let mn_842 = @simd.i32x4_min_s(p_841, v18)
  let mx_843 = @simd.i32x4_max_s(p_841, v18)
  v18 = @simd.v128_bitselect(mn_842, mx_843, mask_merge4)
  let p_844 = v128_from_u64(
    (v128_high_u64(v19) >> 32) | (v128_high_u64(v19) << 32),
    (v128_low_u64(v19) >> 32) | (v128_low_u64(v19) << 32),
  )
  let mn_845 = @simd.i32x4_min_s(p_844, v19)
  let mx_846 = @simd.i32x4_max_s(p_844, v19)
  v19 = @simd.v128_bitselect(mn_845, mx_846, mask_merge4)
  let p_847 = v128_from_u64(
    (v128_high_u64(v20) >> 32) | (v128_high_u64(v20) << 32),
    (v128_low_u64(v20) >> 32) | (v128_low_u64(v20) << 32),
  )
  let mn_848 = @simd.i32x4_min_s(p_847, v20)
  let mx_849 = @simd.i32x4_max_s(p_847, v20)
  v20 = @simd.v128_bitselect(mn_848, mx_849, mask_merge4)
  let p_850 = v128_from_u64(
    (v128_high_u64(v21) >> 32) | (v128_high_u64(v21) << 32),
    (v128_low_u64(v21) >> 32) | (v128_low_u64(v21) << 32),
  )
  let mn_851 = @simd.i32x4_min_s(p_850, v21)
  let mx_852 = @simd.i32x4_max_s(p_850, v21)
  v21 = @simd.v128_bitselect(mn_851, mx_852, mask_merge4)
  let p_853 = v128_from_u64(
    (v128_high_u64(v22) >> 32) | (v128_high_u64(v22) << 32),
    (v128_low_u64(v22) >> 32) | (v128_low_u64(v22) << 32),
  )
  let mn_854 = @simd.i32x4_min_s(p_853, v22)
  let mx_855 = @simd.i32x4_max_s(p_853, v22)
  v22 = @simd.v128_bitselect(mn_854, mx_855, mask_merge4)
  let p_856 = v128_from_u64(
    (v128_high_u64(v23) >> 32) | (v128_high_u64(v23) << 32),
    (v128_low_u64(v23) >> 32) | (v128_low_u64(v23) << 32),
  )
  let mn_857 = @simd.i32x4_min_s(p_856, v23)
  let mx_858 = @simd.i32x4_max_s(p_856, v23)
  v23 = @simd.v128_bitselect(mn_857, mx_858, mask_merge4)
  let p_859 = v128_from_u64(
    (v128_high_u64(v24) >> 32) | (v128_high_u64(v24) << 32),
    (v128_low_u64(v24) >> 32) | (v128_low_u64(v24) << 32),
  )
  let mn_860 = @simd.i32x4_min_s(p_859, v24)
  let mx_861 = @simd.i32x4_max_s(p_859, v24)
  v24 = @simd.v128_bitselect(mn_860, mx_861, mask_merge4)
  let p_862 = v128_from_u64(
    (v128_high_u64(v25) >> 32) | (v128_high_u64(v25) << 32),
    (v128_low_u64(v25) >> 32) | (v128_low_u64(v25) << 32),
  )
  let mn_863 = @simd.i32x4_min_s(p_862, v25)
  let mx_864 = @simd.i32x4_max_s(p_862, v25)
  v25 = @simd.v128_bitselect(mn_863, mx_864, mask_merge4)
  let p_865 = v128_from_u64(
    (v128_high_u64(v26) >> 32) | (v128_high_u64(v26) << 32),
    (v128_low_u64(v26) >> 32) | (v128_low_u64(v26) << 32),
  )
  let mn_866 = @simd.i32x4_min_s(p_865, v26)
  let mx_867 = @simd.i32x4_max_s(p_865, v26)
  v26 = @simd.v128_bitselect(mn_866, mx_867, mask_merge4)
  let p_868 = v128_from_u64(
    (v128_high_u64(v27) >> 32) | (v128_high_u64(v27) << 32),
    (v128_low_u64(v27) >> 32) | (v128_low_u64(v27) << 32),
  )
  let mn_869 = @simd.i32x4_min_s(p_868, v27)
  let mx_870 = @simd.i32x4_max_s(p_868, v27)
  v27 = @simd.v128_bitselect(mn_869, mx_870, mask_merge4)
  let p_871 = v128_from_u64(
    (v128_high_u64(v28) >> 32) | (v128_high_u64(v28) << 32),
    (v128_low_u64(v28) >> 32) | (v128_low_u64(v28) << 32),
  )
  let mn_872 = @simd.i32x4_min_s(p_871, v28)
  let mx_873 = @simd.i32x4_max_s(p_871, v28)
  v28 = @simd.v128_bitselect(mn_872, mx_873, mask_merge4)
  let p_874 = v128_from_u64(
    (v128_high_u64(v29) >> 32) | (v128_high_u64(v29) << 32),
    (v128_low_u64(v29) >> 32) | (v128_low_u64(v29) << 32),
  )
  let mn_875 = @simd.i32x4_min_s(p_874, v29)
  let mx_876 = @simd.i32x4_max_s(p_874, v29)
  v29 = @simd.v128_bitselect(mn_875, mx_876, mask_merge4)
  let p_877 = v128_from_u64(
    (v128_high_u64(v30) >> 32) | (v128_high_u64(v30) << 32),
    (v128_low_u64(v30) >> 32) | (v128_low_u64(v30) << 32),
  )
  let mn_878 = @simd.i32x4_min_s(p_877, v30)
  let mx_879 = @simd.i32x4_max_s(p_877, v30)
  v30 = @simd.v128_bitselect(mn_878, mx_879, mask_merge4)
  let p_880 = v128_from_u64(
    (v128_high_u64(v31) >> 32) | (v128_high_u64(v31) << 32),
    (v128_low_u64(v31) >> 32) | (v128_low_u64(v31) << 32),
  )
  let mn_881 = @simd.i32x4_min_s(p_880, v31)
  let mx_882 = @simd.i32x4_max_s(p_880, v31)
  v31 = @simd.v128_bitselect(mn_881, mx_882, mask_merge4)
  let p_883 = @simd.v128_or_(@simd.i64x2_shl(v0, 32), @simd.i64x2_shr_u(v0, 32))
  let mn_884 = @simd.i32x4_min_s(p_883, v0)
  let mx_885 = @simd.i32x4_max_s(p_883, v0)
  v0 = @simd.v128_bitselect(mn_884, mx_885, mask_merge2)
  let p_886 = @simd.v128_or_(@simd.i64x2_shl(v1, 32), @simd.i64x2_shr_u(v1, 32))
  let mn_887 = @simd.i32x4_min_s(p_886, v1)
  let mx_888 = @simd.i32x4_max_s(p_886, v1)
  v1 = @simd.v128_bitselect(mn_887, mx_888, mask_merge2)
  let p_889 = @simd.v128_or_(@simd.i64x2_shl(v2, 32), @simd.i64x2_shr_u(v2, 32))
  let mn_890 = @simd.i32x4_min_s(p_889, v2)
  let mx_891 = @simd.i32x4_max_s(p_889, v2)
  v2 = @simd.v128_bitselect(mn_890, mx_891, mask_merge2)
  let p_892 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  let mn_893 = @simd.i32x4_min_s(p_892, v3)
  let mx_894 = @simd.i32x4_max_s(p_892, v3)
  v3 = @simd.v128_bitselect(mn_893, mx_894, mask_merge2)
  let p_895 = @simd.v128_or_(@simd.i64x2_shl(v4, 32), @simd.i64x2_shr_u(v4, 32))
  let mn_896 = @simd.i32x4_min_s(p_895, v4)
  let mx_897 = @simd.i32x4_max_s(p_895, v4)
  v4 = @simd.v128_bitselect(mn_896, mx_897, mask_merge2)
  let p_898 = @simd.v128_or_(@simd.i64x2_shl(v5, 32), @simd.i64x2_shr_u(v5, 32))
  let mn_899 = @simd.i32x4_min_s(p_898, v5)
  let mx_900 = @simd.i32x4_max_s(p_898, v5)
  v5 = @simd.v128_bitselect(mn_899, mx_900, mask_merge2)
  let p_901 = @simd.v128_or_(@simd.i64x2_shl(v6, 32), @simd.i64x2_shr_u(v6, 32))
  let mn_902 = @simd.i32x4_min_s(p_901, v6)
  let mx_903 = @simd.i32x4_max_s(p_901, v6)
  v6 = @simd.v128_bitselect(mn_902, mx_903, mask_merge2)
  let p_904 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  let mn_905 = @simd.i32x4_min_s(p_904, v7)
  let mx_906 = @simd.i32x4_max_s(p_904, v7)
  v7 = @simd.v128_bitselect(mn_905, mx_906, mask_merge2)
  let p_907 = @simd.v128_or_(@simd.i64x2_shl(v8, 32), @simd.i64x2_shr_u(v8, 32))
  let mn_908 = @simd.i32x4_min_s(p_907, v8)
  let mx_909 = @simd.i32x4_max_s(p_907, v8)
  v8 = @simd.v128_bitselect(mn_908, mx_909, mask_merge2)
  let p_910 = @simd.v128_or_(@simd.i64x2_shl(v9, 32), @simd.i64x2_shr_u(v9, 32))
  let mn_911 = @simd.i32x4_min_s(p_910, v9)
  let mx_912 = @simd.i32x4_max_s(p_910, v9)
  v9 = @simd.v128_bitselect(mn_911, mx_912, mask_merge2)
  let p_913 = @simd.v128_or_(
    @simd.i64x2_shl(v10, 32),
    @simd.i64x2_shr_u(v10, 32),
  )
  let mn_914 = @simd.i32x4_min_s(p_913, v10)
  let mx_915 = @simd.i32x4_max_s(p_913, v10)
  v10 = @simd.v128_bitselect(mn_914, mx_915, mask_merge2)
  let p_916 = @simd.v128_or_(
    @simd.i64x2_shl(v11, 32),
    @simd.i64x2_shr_u(v11, 32),
  )
  let mn_917 = @simd.i32x4_min_s(p_916, v11)
  let mx_918 = @simd.i32x4_max_s(p_916, v11)
  v11 = @simd.v128_bitselect(mn_917, mx_918, mask_merge2)
  let p_919 = @simd.v128_or_(
    @simd.i64x2_shl(v12, 32),
    @simd.i64x2_shr_u(v12, 32),
  )
  let mn_920 = @simd.i32x4_min_s(p_919, v12)
  let mx_921 = @simd.i32x4_max_s(p_919, v12)
  v12 = @simd.v128_bitselect(mn_920, mx_921, mask_merge2)
  let p_922 = @simd.v128_or_(
    @simd.i64x2_shl(v13, 32),
    @simd.i64x2_shr_u(v13, 32),
  )
  let mn_923 = @simd.i32x4_min_s(p_922, v13)
  let mx_924 = @simd.i32x4_max_s(p_922, v13)
  v13 = @simd.v128_bitselect(mn_923, mx_924, mask_merge2)
  let p_925 = @simd.v128_or_(
    @simd.i64x2_shl(v14, 32),
    @simd.i64x2_shr_u(v14, 32),
  )
  let mn_926 = @simd.i32x4_min_s(p_925, v14)
  let mx_927 = @simd.i32x4_max_s(p_925, v14)
  v14 = @simd.v128_bitselect(mn_926, mx_927, mask_merge2)
  let p_928 = @simd.v128_or_(
    @simd.i64x2_shl(v15, 32),
    @simd.i64x2_shr_u(v15, 32),
  )
  let mn_929 = @simd.i32x4_min_s(p_928, v15)
  let mx_930 = @simd.i32x4_max_s(p_928, v15)
  v15 = @simd.v128_bitselect(mn_929, mx_930, mask_merge2)
  let p_931 = @simd.v128_or_(
    @simd.i64x2_shl(v16, 32),
    @simd.i64x2_shr_u(v16, 32),
  )
  let mn_932 = @simd.i32x4_min_s(p_931, v16)
  let mx_933 = @simd.i32x4_max_s(p_931, v16)
  v16 = @simd.v128_bitselect(mn_932, mx_933, mask_merge2)
  let p_934 = @simd.v128_or_(
    @simd.i64x2_shl(v17, 32),
    @simd.i64x2_shr_u(v17, 32),
  )
  let mn_935 = @simd.i32x4_min_s(p_934, v17)
  let mx_936 = @simd.i32x4_max_s(p_934, v17)
  v17 = @simd.v128_bitselect(mn_935, mx_936, mask_merge2)
  let p_937 = @simd.v128_or_(
    @simd.i64x2_shl(v18, 32),
    @simd.i64x2_shr_u(v18, 32),
  )
  let mn_938 = @simd.i32x4_min_s(p_937, v18)
  let mx_939 = @simd.i32x4_max_s(p_937, v18)
  v18 = @simd.v128_bitselect(mn_938, mx_939, mask_merge2)
  let p_940 = @simd.v128_or_(
    @simd.i64x2_shl(v19, 32),
    @simd.i64x2_shr_u(v19, 32),
  )
  let mn_941 = @simd.i32x4_min_s(p_940, v19)
  let mx_942 = @simd.i32x4_max_s(p_940, v19)
  v19 = @simd.v128_bitselect(mn_941, mx_942, mask_merge2)
  let p_943 = @simd.v128_or_(
    @simd.i64x2_shl(v20, 32),
    @simd.i64x2_shr_u(v20, 32),
  )
  let mn_944 = @simd.i32x4_min_s(p_943, v20)
  let mx_945 = @simd.i32x4_max_s(p_943, v20)
  v20 = @simd.v128_bitselect(mn_944, mx_945, mask_merge2)
  let p_946 = @simd.v128_or_(
    @simd.i64x2_shl(v21, 32),
    @simd.i64x2_shr_u(v21, 32),
  )
  let mn_947 = @simd.i32x4_min_s(p_946, v21)
  let mx_948 = @simd.i32x4_max_s(p_946, v21)
  v21 = @simd.v128_bitselect(mn_947, mx_948, mask_merge2)
  let p_949 = @simd.v128_or_(
    @simd.i64x2_shl(v22, 32),
    @simd.i64x2_shr_u(v22, 32),
  )
  let mn_950 = @simd.i32x4_min_s(p_949, v22)
  let mx_951 = @simd.i32x4_max_s(p_949, v22)
  v22 = @simd.v128_bitselect(mn_950, mx_951, mask_merge2)
  let p_952 = @simd.v128_or_(
    @simd.i64x2_shl(v23, 32),
    @simd.i64x2_shr_u(v23, 32),
  )
  let mn_953 = @simd.i32x4_min_s(p_952, v23)
  let mx_954 = @simd.i32x4_max_s(p_952, v23)
  v23 = @simd.v128_bitselect(mn_953, mx_954, mask_merge2)
  let p_955 = @simd.v128_or_(
    @simd.i64x2_shl(v24, 32),
    @simd.i64x2_shr_u(v24, 32),
  )
  let mn_956 = @simd.i32x4_min_s(p_955, v24)
  let mx_957 = @simd.i32x4_max_s(p_955, v24)
  v24 = @simd.v128_bitselect(mn_956, mx_957, mask_merge2)
  let p_958 = @simd.v128_or_(
    @simd.i64x2_shl(v25, 32),
    @simd.i64x2_shr_u(v25, 32),
  )
  let mn_959 = @simd.i32x4_min_s(p_958, v25)
  let mx_960 = @simd.i32x4_max_s(p_958, v25)
  v25 = @simd.v128_bitselect(mn_959, mx_960, mask_merge2)
  let p_961 = @simd.v128_or_(
    @simd.i64x2_shl(v26, 32),
    @simd.i64x2_shr_u(v26, 32),
  )
  let mn_962 = @simd.i32x4_min_s(p_961, v26)
  let mx_963 = @simd.i32x4_max_s(p_961, v26)
  v26 = @simd.v128_bitselect(mn_962, mx_963, mask_merge2)
  let p_964 = @simd.v128_or_(
    @simd.i64x2_shl(v27, 32),
    @simd.i64x2_shr_u(v27, 32),
  )
  let mn_965 = @simd.i32x4_min_s(p_964, v27)
  let mx_966 = @simd.i32x4_max_s(p_964, v27)
  v27 = @simd.v128_bitselect(mn_965, mx_966, mask_merge2)
  let p_967 = @simd.v128_or_(
    @simd.i64x2_shl(v28, 32),
    @simd.i64x2_shr_u(v28, 32),
  )
  let mn_968 = @simd.i32x4_min_s(p_967, v28)
  let mx_969 = @simd.i32x4_max_s(p_967, v28)
  v28 = @simd.v128_bitselect(mn_968, mx_969, mask_merge2)
  let p_970 = @simd.v128_or_(
    @simd.i64x2_shl(v29, 32),
    @simd.i64x2_shr_u(v29, 32),
  )
  let mn_971 = @simd.i32x4_min_s(p_970, v29)
  let mx_972 = @simd.i32x4_max_s(p_970, v29)
  v29 = @simd.v128_bitselect(mn_971, mx_972, mask_merge2)
  let p_973 = @simd.v128_or_(
    @simd.i64x2_shl(v30, 32),
    @simd.i64x2_shr_u(v30, 32),
  )
  let mn_974 = @simd.i32x4_min_s(p_973, v30)
  let mx_975 = @simd.i32x4_max_s(p_973, v30)
  v30 = @simd.v128_bitselect(mn_974, mx_975, mask_merge2)
  let p_976 = @simd.v128_or_(
    @simd.i64x2_shl(v31, 32),
    @simd.i64x2_shr_u(v31, 32),
  )
  let mn_977 = @simd.i32x4_min_s(p_976, v31)
  let mx_978 = @simd.i32x4_max_s(p_976, v31)
  v31 = @simd.v128_bitselect(mn_977, mx_978, mask_merge2)
  data.unsafe_set(off + 0, v128_low_u64(v0).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 1,
    (v128_low_u64(v0) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 2, v128_high_u64(v0).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 3,
    (v128_high_u64(v0) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 4, v128_low_u64(v1).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 5,
    (v128_low_u64(v1) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 6, v128_high_u64(v1).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 7,
    (v128_high_u64(v1) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 8, v128_low_u64(v2).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 9,
    (v128_low_u64(v2) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 10, v128_high_u64(v2).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 11,
    (v128_high_u64(v2) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 12, v128_low_u64(v3).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 13,
    (v128_low_u64(v3) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 14, v128_high_u64(v3).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 15,
    (v128_high_u64(v3) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 16, v128_low_u64(v4).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 17,
    (v128_low_u64(v4) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 18, v128_high_u64(v4).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 19,
    (v128_high_u64(v4) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 20, v128_low_u64(v5).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 21,
    (v128_low_u64(v5) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 22, v128_high_u64(v5).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 23,
    (v128_high_u64(v5) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 24, v128_low_u64(v6).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 25,
    (v128_low_u64(v6) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 26, v128_high_u64(v6).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 27,
    (v128_high_u64(v6) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 28, v128_low_u64(v7).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 29,
    (v128_low_u64(v7) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 30, v128_high_u64(v7).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 31,
    (v128_high_u64(v7) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 32, v128_low_u64(v8).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 33,
    (v128_low_u64(v8) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 34, v128_high_u64(v8).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 35,
    (v128_high_u64(v8) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 36, v128_low_u64(v9).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 37,
    (v128_low_u64(v9) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 38, v128_high_u64(v9).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 39,
    (v128_high_u64(v9) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 40, v128_low_u64(v10).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 41,
    (v128_low_u64(v10) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 42, v128_high_u64(v10).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 43,
    (v128_high_u64(v10) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 44, v128_low_u64(v11).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 45,
    (v128_low_u64(v11) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 46, v128_high_u64(v11).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 47,
    (v128_high_u64(v11) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 48, v128_low_u64(v12).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 49,
    (v128_low_u64(v12) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 50, v128_high_u64(v12).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 51,
    (v128_high_u64(v12) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 52, v128_low_u64(v13).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 53,
    (v128_low_u64(v13) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 54, v128_high_u64(v13).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 55,
    (v128_high_u64(v13) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 56, v128_low_u64(v14).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 57,
    (v128_low_u64(v14) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 58, v128_high_u64(v14).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 59,
    (v128_high_u64(v14) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 60, v128_low_u64(v15).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 61,
    (v128_low_u64(v15) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 62, v128_high_u64(v15).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 63,
    (v128_high_u64(v15) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 64, v128_low_u64(v16).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 65,
    (v128_low_u64(v16) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 66, v128_high_u64(v16).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 67,
    (v128_high_u64(v16) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 68, v128_low_u64(v17).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 69,
    (v128_low_u64(v17) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 70, v128_high_u64(v17).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 71,
    (v128_high_u64(v17) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 72, v128_low_u64(v18).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 73,
    (v128_low_u64(v18) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 74, v128_high_u64(v18).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 75,
    (v128_high_u64(v18) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 76, v128_low_u64(v19).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 77,
    (v128_low_u64(v19) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 78, v128_high_u64(v19).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 79,
    (v128_high_u64(v19) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 80, v128_low_u64(v20).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 81,
    (v128_low_u64(v20) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 82, v128_high_u64(v20).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 83,
    (v128_high_u64(v20) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 84, v128_low_u64(v21).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 85,
    (v128_low_u64(v21) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 86, v128_high_u64(v21).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 87,
    (v128_high_u64(v21) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 88, v128_low_u64(v22).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 89,
    (v128_low_u64(v22) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 90, v128_high_u64(v22).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 91,
    (v128_high_u64(v22) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 92, v128_low_u64(v23).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 93,
    (v128_low_u64(v23) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 94, v128_high_u64(v23).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 95,
    (v128_high_u64(v23) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 96, v128_low_u64(v24).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 97,
    (v128_low_u64(v24) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 98, v128_high_u64(v24).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 99,
    (v128_high_u64(v24) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 100, v128_low_u64(v25).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 101,
    (v128_low_u64(v25) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 102, v128_high_u64(v25).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 103,
    (v128_high_u64(v25) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 104, v128_low_u64(v26).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 105,
    (v128_low_u64(v26) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 106, v128_high_u64(v26).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 107,
    (v128_high_u64(v26) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 108, v128_low_u64(v27).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 109,
    (v128_low_u64(v27) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 110, v128_high_u64(v27).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 111,
    (v128_high_u64(v27) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 112, v128_low_u64(v28).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 113,
    (v128_low_u64(v28) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 114, v128_high_u64(v28).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 115,
    (v128_high_u64(v28) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 116, v128_low_u64(v29).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 117,
    (v128_low_u64(v29) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 118, v128_high_u64(v29).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 119,
    (v128_high_u64(v29) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 120, v128_low_u64(v30).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 121,
    (v128_low_u64(v30) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 122, v128_high_u64(v30).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 123,
    (v128_high_u64(v30) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 124, v128_low_u64(v31).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 125,
    (v128_low_u64(v31) >> 32).to_uint().reinterpret_as_int(),
  )
  data.unsafe_set(off + 126, v128_high_u64(v31).to_uint().reinterpret_as_int())
  data.unsafe_set(
    off + 127,
    (v128_high_u64(v31) >> 32).to_uint().reinterpret_as_int(),
  )
}

///|
/// Sorts `128` contiguous elements in `UInt32` ascending order starting at
/// index `off` in place using a straight-line `128`-element network adapted
/// from upstream `sort_vectors` (`numVecs = 32`, `numlanes = 4`: initial
/// column schedule from `optimal_sort_32` followed by `merge_n_vec` from
/// `xss-network-qsort.hpp`). Caller guarantees `0 <= off` and
/// `off + 128 <= data.length()`.
/// XORs sign bit `0x80000000` on vector load and store so signed `i32x4`
/// comparisons order unsigned `UInt32` magnitudes exactly.
fn net_u32_b128(data : Array[UInt32], off : Int32) -> Unit {
  let mask_merge2 = @simd.i32x4_const(0xFFFFFFFFU, 0U, 0xFFFFFFFFU, 0U)
  let mask_merge4 = @simd.i32x4_const(0xFFFFFFFFU, 0xFFFFFFFFU, 0U, 0U)
  let sign_flip = @simd.i32x4_splat(0x80000000U)
  let mut v0 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 0).to_uint64() |
      (data.unsafe_get(off + 1).to_uint64() << 32),
      data.unsafe_get(off + 2).to_uint64() |
      (data.unsafe_get(off + 3).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v1 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 4).to_uint64() |
      (data.unsafe_get(off + 5).to_uint64() << 32),
      data.unsafe_get(off + 6).to_uint64() |
      (data.unsafe_get(off + 7).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v2 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 8).to_uint64() |
      (data.unsafe_get(off + 9).to_uint64() << 32),
      data.unsafe_get(off + 10).to_uint64() |
      (data.unsafe_get(off + 11).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v3 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 12).to_uint64() |
      (data.unsafe_get(off + 13).to_uint64() << 32),
      data.unsafe_get(off + 14).to_uint64() |
      (data.unsafe_get(off + 15).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v4 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 16).to_uint64() |
      (data.unsafe_get(off + 17).to_uint64() << 32),
      data.unsafe_get(off + 18).to_uint64() |
      (data.unsafe_get(off + 19).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v5 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 20).to_uint64() |
      (data.unsafe_get(off + 21).to_uint64() << 32),
      data.unsafe_get(off + 22).to_uint64() |
      (data.unsafe_get(off + 23).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v6 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 24).to_uint64() |
      (data.unsafe_get(off + 25).to_uint64() << 32),
      data.unsafe_get(off + 26).to_uint64() |
      (data.unsafe_get(off + 27).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v7 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 28).to_uint64() |
      (data.unsafe_get(off + 29).to_uint64() << 32),
      data.unsafe_get(off + 30).to_uint64() |
      (data.unsafe_get(off + 31).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v8 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 32).to_uint64() |
      (data.unsafe_get(off + 33).to_uint64() << 32),
      data.unsafe_get(off + 34).to_uint64() |
      (data.unsafe_get(off + 35).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v9 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 36).to_uint64() |
      (data.unsafe_get(off + 37).to_uint64() << 32),
      data.unsafe_get(off + 38).to_uint64() |
      (data.unsafe_get(off + 39).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v10 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 40).to_uint64() |
      (data.unsafe_get(off + 41).to_uint64() << 32),
      data.unsafe_get(off + 42).to_uint64() |
      (data.unsafe_get(off + 43).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v11 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 44).to_uint64() |
      (data.unsafe_get(off + 45).to_uint64() << 32),
      data.unsafe_get(off + 46).to_uint64() |
      (data.unsafe_get(off + 47).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v12 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 48).to_uint64() |
      (data.unsafe_get(off + 49).to_uint64() << 32),
      data.unsafe_get(off + 50).to_uint64() |
      (data.unsafe_get(off + 51).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v13 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 52).to_uint64() |
      (data.unsafe_get(off + 53).to_uint64() << 32),
      data.unsafe_get(off + 54).to_uint64() |
      (data.unsafe_get(off + 55).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v14 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 56).to_uint64() |
      (data.unsafe_get(off + 57).to_uint64() << 32),
      data.unsafe_get(off + 58).to_uint64() |
      (data.unsafe_get(off + 59).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v15 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 60).to_uint64() |
      (data.unsafe_get(off + 61).to_uint64() << 32),
      data.unsafe_get(off + 62).to_uint64() |
      (data.unsafe_get(off + 63).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v16 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 64).to_uint64() |
      (data.unsafe_get(off + 65).to_uint64() << 32),
      data.unsafe_get(off + 66).to_uint64() |
      (data.unsafe_get(off + 67).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v17 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 68).to_uint64() |
      (data.unsafe_get(off + 69).to_uint64() << 32),
      data.unsafe_get(off + 70).to_uint64() |
      (data.unsafe_get(off + 71).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v18 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 72).to_uint64() |
      (data.unsafe_get(off + 73).to_uint64() << 32),
      data.unsafe_get(off + 74).to_uint64() |
      (data.unsafe_get(off + 75).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v19 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 76).to_uint64() |
      (data.unsafe_get(off + 77).to_uint64() << 32),
      data.unsafe_get(off + 78).to_uint64() |
      (data.unsafe_get(off + 79).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v20 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 80).to_uint64() |
      (data.unsafe_get(off + 81).to_uint64() << 32),
      data.unsafe_get(off + 82).to_uint64() |
      (data.unsafe_get(off + 83).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v21 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 84).to_uint64() |
      (data.unsafe_get(off + 85).to_uint64() << 32),
      data.unsafe_get(off + 86).to_uint64() |
      (data.unsafe_get(off + 87).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v22 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 88).to_uint64() |
      (data.unsafe_get(off + 89).to_uint64() << 32),
      data.unsafe_get(off + 90).to_uint64() |
      (data.unsafe_get(off + 91).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v23 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 92).to_uint64() |
      (data.unsafe_get(off + 93).to_uint64() << 32),
      data.unsafe_get(off + 94).to_uint64() |
      (data.unsafe_get(off + 95).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v24 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 96).to_uint64() |
      (data.unsafe_get(off + 97).to_uint64() << 32),
      data.unsafe_get(off + 98).to_uint64() |
      (data.unsafe_get(off + 99).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v25 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 100).to_uint64() |
      (data.unsafe_get(off + 101).to_uint64() << 32),
      data.unsafe_get(off + 102).to_uint64() |
      (data.unsafe_get(off + 103).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v26 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 104).to_uint64() |
      (data.unsafe_get(off + 105).to_uint64() << 32),
      data.unsafe_get(off + 106).to_uint64() |
      (data.unsafe_get(off + 107).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v27 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 108).to_uint64() |
      (data.unsafe_get(off + 109).to_uint64() << 32),
      data.unsafe_get(off + 110).to_uint64() |
      (data.unsafe_get(off + 111).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v28 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 112).to_uint64() |
      (data.unsafe_get(off + 113).to_uint64() << 32),
      data.unsafe_get(off + 114).to_uint64() |
      (data.unsafe_get(off + 115).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v29 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 116).to_uint64() |
      (data.unsafe_get(off + 117).to_uint64() << 32),
      data.unsafe_get(off + 118).to_uint64() |
      (data.unsafe_get(off + 119).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v30 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 120).to_uint64() |
      (data.unsafe_get(off + 121).to_uint64() << 32),
      data.unsafe_get(off + 122).to_uint64() |
      (data.unsafe_get(off + 123).to_uint64() << 32),
    ),
    sign_flip,
  )
  let mut v31 : V128 = @simd.v128_xor(
    v128_from_u64(
      data.unsafe_get(off + 124).to_uint64() |
      (data.unsafe_get(off + 125).to_uint64() << 32),
      data.unsafe_get(off + 126).to_uint64() |
      (data.unsafe_get(off + 127).to_uint64() << 32),
    ),
    sign_flip,
  )
  let lo_1 = @simd.i32x4_min_s(v0, v1)
  let hi_2 = @simd.i32x4_max_s(v0, v1)
  v0 = lo_1
  v1 = hi_2
  let lo_3 = @simd.i32x4_min_s(v2, v3)
  let hi_4 = @simd.i32x4_max_s(v2, v3)
  v2 = lo_3
  v3 = hi_4
  let lo_5 = @simd.i32x4_min_s(v4, v5)
  let hi_6 = @simd.i32x4_max_s(v4, v5)
  v4 = lo_5
  v5 = hi_6
  let lo_7 = @simd.i32x4_min_s(v6, v7)
  let hi_8 = @simd.i32x4_max_s(v6, v7)
  v6 = lo_7
  v7 = hi_8
  let lo_9 = @simd.i32x4_min_s(v8, v9)
  let hi_10 = @simd.i32x4_max_s(v8, v9)
  v8 = lo_9
  v9 = hi_10
  let lo_11 = @simd.i32x4_min_s(v10, v11)
  let hi_12 = @simd.i32x4_max_s(v10, v11)
  v10 = lo_11
  v11 = hi_12
  let lo_13 = @simd.i32x4_min_s(v12, v13)
  let hi_14 = @simd.i32x4_max_s(v12, v13)
  v12 = lo_13
  v13 = hi_14
  let lo_15 = @simd.i32x4_min_s(v14, v15)
  let hi_16 = @simd.i32x4_max_s(v14, v15)
  v14 = lo_15
  v15 = hi_16
  let lo_17 = @simd.i32x4_min_s(v16, v17)
  let hi_18 = @simd.i32x4_max_s(v16, v17)
  v16 = lo_17
  v17 = hi_18
  let lo_19 = @simd.i32x4_min_s(v18, v19)
  let hi_20 = @simd.i32x4_max_s(v18, v19)
  v18 = lo_19
  v19 = hi_20
  let lo_21 = @simd.i32x4_min_s(v20, v21)
  let hi_22 = @simd.i32x4_max_s(v20, v21)
  v20 = lo_21
  v21 = hi_22
  let lo_23 = @simd.i32x4_min_s(v22, v23)
  let hi_24 = @simd.i32x4_max_s(v22, v23)
  v22 = lo_23
  v23 = hi_24
  let lo_25 = @simd.i32x4_min_s(v24, v25)
  let hi_26 = @simd.i32x4_max_s(v24, v25)
  v24 = lo_25
  v25 = hi_26
  let lo_27 = @simd.i32x4_min_s(v26, v27)
  let hi_28 = @simd.i32x4_max_s(v26, v27)
  v26 = lo_27
  v27 = hi_28
  let lo_29 = @simd.i32x4_min_s(v28, v29)
  let hi_30 = @simd.i32x4_max_s(v28, v29)
  v28 = lo_29
  v29 = hi_30
  let lo_31 = @simd.i32x4_min_s(v30, v31)
  let hi_32 = @simd.i32x4_max_s(v30, v31)
  v30 = lo_31
  v31 = hi_32
  let lo_33 = @simd.i32x4_min_s(v0, v2)
  let hi_34 = @simd.i32x4_max_s(v0, v2)
  v0 = lo_33
  v2 = hi_34
  let lo_35 = @simd.i32x4_min_s(v1, v3)
  let hi_36 = @simd.i32x4_max_s(v1, v3)
  v1 = lo_35
  v3 = hi_36
  let lo_37 = @simd.i32x4_min_s(v4, v6)
  let hi_38 = @simd.i32x4_max_s(v4, v6)
  v4 = lo_37
  v6 = hi_38
  let lo_39 = @simd.i32x4_min_s(v5, v7)
  let hi_40 = @simd.i32x4_max_s(v5, v7)
  v5 = lo_39
  v7 = hi_40
  let lo_41 = @simd.i32x4_min_s(v8, v10)
  let hi_42 = @simd.i32x4_max_s(v8, v10)
  v8 = lo_41
  v10 = hi_42
  let lo_43 = @simd.i32x4_min_s(v9, v11)
  let hi_44 = @simd.i32x4_max_s(v9, v11)
  v9 = lo_43
  v11 = hi_44
  let lo_45 = @simd.i32x4_min_s(v12, v14)
  let hi_46 = @simd.i32x4_max_s(v12, v14)
  v12 = lo_45
  v14 = hi_46
  let lo_47 = @simd.i32x4_min_s(v13, v15)
  let hi_48 = @simd.i32x4_max_s(v13, v15)
  v13 = lo_47
  v15 = hi_48
  let lo_49 = @simd.i32x4_min_s(v16, v18)
  let hi_50 = @simd.i32x4_max_s(v16, v18)
  v16 = lo_49
  v18 = hi_50
  let lo_51 = @simd.i32x4_min_s(v17, v19)
  let hi_52 = @simd.i32x4_max_s(v17, v19)
  v17 = lo_51
  v19 = hi_52
  let lo_53 = @simd.i32x4_min_s(v20, v22)
  let hi_54 = @simd.i32x4_max_s(v20, v22)
  v20 = lo_53
  v22 = hi_54
  let lo_55 = @simd.i32x4_min_s(v21, v23)
  let hi_56 = @simd.i32x4_max_s(v21, v23)
  v21 = lo_55
  v23 = hi_56
  let lo_57 = @simd.i32x4_min_s(v24, v26)
  let hi_58 = @simd.i32x4_max_s(v24, v26)
  v24 = lo_57
  v26 = hi_58
  let lo_59 = @simd.i32x4_min_s(v25, v27)
  let hi_60 = @simd.i32x4_max_s(v25, v27)
  v25 = lo_59
  v27 = hi_60
  let lo_61 = @simd.i32x4_min_s(v28, v30)
  let hi_62 = @simd.i32x4_max_s(v28, v30)
  v28 = lo_61
  v30 = hi_62
  let lo_63 = @simd.i32x4_min_s(v29, v31)
  let hi_64 = @simd.i32x4_max_s(v29, v31)
  v29 = lo_63
  v31 = hi_64
  let lo_65 = @simd.i32x4_min_s(v0, v4)
  let hi_66 = @simd.i32x4_max_s(v0, v4)
  v0 = lo_65
  v4 = hi_66
  let lo_67 = @simd.i32x4_min_s(v1, v5)
  let hi_68 = @simd.i32x4_max_s(v1, v5)
  v1 = lo_67
  v5 = hi_68
  let lo_69 = @simd.i32x4_min_s(v2, v6)
  let hi_70 = @simd.i32x4_max_s(v2, v6)
  v2 = lo_69
  v6 = hi_70
  let lo_71 = @simd.i32x4_min_s(v3, v7)
  let hi_72 = @simd.i32x4_max_s(v3, v7)
  v3 = lo_71
  v7 = hi_72
  let lo_73 = @simd.i32x4_min_s(v8, v12)
  let hi_74 = @simd.i32x4_max_s(v8, v12)
  v8 = lo_73
  v12 = hi_74
  let lo_75 = @simd.i32x4_min_s(v9, v13)
  let hi_76 = @simd.i32x4_max_s(v9, v13)
  v9 = lo_75
  v13 = hi_76
  let lo_77 = @simd.i32x4_min_s(v10, v14)
  let hi_78 = @simd.i32x4_max_s(v10, v14)
  v10 = lo_77
  v14 = hi_78
  let lo_79 = @simd.i32x4_min_s(v11, v15)
  let hi_80 = @simd.i32x4_max_s(v11, v15)
  v11 = lo_79
  v15 = hi_80
  let lo_81 = @simd.i32x4_min_s(v16, v20)
  let hi_82 = @simd.i32x4_max_s(v16, v20)
  v16 = lo_81
  v20 = hi_82
  let lo_83 = @simd.i32x4_min_s(v17, v21)
  let hi_84 = @simd.i32x4_max_s(v17, v21)
  v17 = lo_83
  v21 = hi_84
  let lo_85 = @simd.i32x4_min_s(v18, v22)
  let hi_86 = @simd.i32x4_max_s(v18, v22)
  v18 = lo_85
  v22 = hi_86
  let lo_87 = @simd.i32x4_min_s(v19, v23)
  let hi_88 = @simd.i32x4_max_s(v19, v23)
  v19 = lo_87
  v23 = hi_88
  let lo_89 = @simd.i32x4_min_s(v24, v28)
  let hi_90 = @simd.i32x4_max_s(v24, v28)
  v24 = lo_89
  v28 = hi_90
  let lo_91 = @simd.i32x4_min_s(v25, v29)
  let hi_92 = @simd.i32x4_max_s(v25, v29)
  v25 = lo_91
  v29 = hi_92
  let lo_93 = @simd.i32x4_min_s(v26, v30)
  let hi_94 = @simd.i32x4_max_s(v26, v30)
  v26 = lo_93
  v30 = hi_94
  let lo_95 = @simd.i32x4_min_s(v27, v31)
  let hi_96 = @simd.i32x4_max_s(v27, v31)
  v27 = lo_95
  v31 = hi_96
  let lo_97 = @simd.i32x4_min_s(v0, v8)
  let hi_98 = @simd.i32x4_max_s(v0, v8)
  v0 = lo_97
  v8 = hi_98
  let lo_99 = @simd.i32x4_min_s(v1, v9)
  let hi_100 = @simd.i32x4_max_s(v1, v9)
  v1 = lo_99
  v9 = hi_100
  let lo_101 = @simd.i32x4_min_s(v2, v10)
  let hi_102 = @simd.i32x4_max_s(v2, v10)
  v2 = lo_101
  v10 = hi_102
  let lo_103 = @simd.i32x4_min_s(v3, v11)
  let hi_104 = @simd.i32x4_max_s(v3, v11)
  v3 = lo_103
  v11 = hi_104
  let lo_105 = @simd.i32x4_min_s(v4, v12)
  let hi_106 = @simd.i32x4_max_s(v4, v12)
  v4 = lo_105
  v12 = hi_106
  let lo_107 = @simd.i32x4_min_s(v5, v13)
  let hi_108 = @simd.i32x4_max_s(v5, v13)
  v5 = lo_107
  v13 = hi_108
  let lo_109 = @simd.i32x4_min_s(v6, v14)
  let hi_110 = @simd.i32x4_max_s(v6, v14)
  v6 = lo_109
  v14 = hi_110
  let lo_111 = @simd.i32x4_min_s(v7, v15)
  let hi_112 = @simd.i32x4_max_s(v7, v15)
  v7 = lo_111
  v15 = hi_112
  let lo_113 = @simd.i32x4_min_s(v16, v24)
  let hi_114 = @simd.i32x4_max_s(v16, v24)
  v16 = lo_113
  v24 = hi_114
  let lo_115 = @simd.i32x4_min_s(v17, v25)
  let hi_116 = @simd.i32x4_max_s(v17, v25)
  v17 = lo_115
  v25 = hi_116
  let lo_117 = @simd.i32x4_min_s(v18, v26)
  let hi_118 = @simd.i32x4_max_s(v18, v26)
  v18 = lo_117
  v26 = hi_118
  let lo_119 = @simd.i32x4_min_s(v19, v27)
  let hi_120 = @simd.i32x4_max_s(v19, v27)
  v19 = lo_119
  v27 = hi_120
  let lo_121 = @simd.i32x4_min_s(v20, v28)
  let hi_122 = @simd.i32x4_max_s(v20, v28)
  v20 = lo_121
  v28 = hi_122
  let lo_123 = @simd.i32x4_min_s(v21, v29)
  let hi_124 = @simd.i32x4_max_s(v21, v29)
  v21 = lo_123
  v29 = hi_124
  let lo_125 = @simd.i32x4_min_s(v22, v30)
  let hi_126 = @simd.i32x4_max_s(v22, v30)
  v22 = lo_125
  v30 = hi_126
  let lo_127 = @simd.i32x4_min_s(v23, v31)
  let hi_128 = @simd.i32x4_max_s(v23, v31)
  v23 = lo_127
  v31 = hi_128
  let lo_129 = @simd.i32x4_min_s(v0, v16)
  let hi_130 = @simd.i32x4_max_s(v0, v16)
  v0 = lo_129
  v16 = hi_130
  let lo_131 = @simd.i32x4_min_s(v1, v8)
  let hi_132 = @simd.i32x4_max_s(v1, v8)
  v1 = lo_131
  v8 = hi_132
  let lo_133 = @simd.i32x4_min_s(v2, v4)
  let hi_134 = @simd.i32x4_max_s(v2, v4)
  v2 = lo_133
  v4 = hi_134
  let lo_135 = @simd.i32x4_min_s(v3, v12)
  let hi_136 = @simd.i32x4_max_s(v3, v12)
  v3 = lo_135
  v12 = hi_136
  let lo_137 = @simd.i32x4_min_s(v5, v10)
  let hi_138 = @simd.i32x4_max_s(v5, v10)
  v5 = lo_137
  v10 = hi_138
  let lo_139 = @simd.i32x4_min_s(v6, v9)
  let hi_140 = @simd.i32x4_max_s(v6, v9)
  v6 = lo_139
  v9 = hi_140
  let lo_141 = @simd.i32x4_min_s(v7, v14)
  let hi_142 = @simd.i32x4_max_s(v7, v14)
  v7 = lo_141
  v14 = hi_142
  let lo_143 = @simd.i32x4_min_s(v11, v13)
  let hi_144 = @simd.i32x4_max_s(v11, v13)
  v11 = lo_143
  v13 = hi_144
  let lo_145 = @simd.i32x4_min_s(v15, v31)
  let hi_146 = @simd.i32x4_max_s(v15, v31)
  v15 = lo_145
  v31 = hi_146
  let lo_147 = @simd.i32x4_min_s(v17, v24)
  let hi_148 = @simd.i32x4_max_s(v17, v24)
  v17 = lo_147
  v24 = hi_148
  let lo_149 = @simd.i32x4_min_s(v18, v20)
  let hi_150 = @simd.i32x4_max_s(v18, v20)
  v18 = lo_149
  v20 = hi_150
  let lo_151 = @simd.i32x4_min_s(v19, v28)
  let hi_152 = @simd.i32x4_max_s(v19, v28)
  v19 = lo_151
  v28 = hi_152
  let lo_153 = @simd.i32x4_min_s(v21, v26)
  let hi_154 = @simd.i32x4_max_s(v21, v26)
  v21 = lo_153
  v26 = hi_154
  let lo_155 = @simd.i32x4_min_s(v22, v25)
  let hi_156 = @simd.i32x4_max_s(v22, v25)
  v22 = lo_155
  v25 = hi_156
  let lo_157 = @simd.i32x4_min_s(v23, v30)
  let hi_158 = @simd.i32x4_max_s(v23, v30)
  v23 = lo_157
  v30 = hi_158
  let lo_159 = @simd.i32x4_min_s(v27, v29)
  let hi_160 = @simd.i32x4_max_s(v27, v29)
  v27 = lo_159
  v29 = hi_160
  let lo_161 = @simd.i32x4_min_s(v1, v2)
  let hi_162 = @simd.i32x4_max_s(v1, v2)
  v1 = lo_161
  v2 = hi_162
  let lo_163 = @simd.i32x4_min_s(v3, v5)
  let hi_164 = @simd.i32x4_max_s(v3, v5)
  v3 = lo_163
  v5 = hi_164
  let lo_165 = @simd.i32x4_min_s(v4, v8)
  let hi_166 = @simd.i32x4_max_s(v4, v8)
  v4 = lo_165
  v8 = hi_166
  let lo_167 = @simd.i32x4_min_s(v6, v22)
  let hi_168 = @simd.i32x4_max_s(v6, v22)
  v6 = lo_167
  v22 = hi_168
  let lo_169 = @simd.i32x4_min_s(v7, v11)
  let hi_170 = @simd.i32x4_max_s(v7, v11)
  v7 = lo_169
  v11 = hi_170
  let lo_171 = @simd.i32x4_min_s(v9, v25)
  let hi_172 = @simd.i32x4_max_s(v9, v25)
  v9 = lo_171
  v25 = hi_172
  let lo_173 = @simd.i32x4_min_s(v10, v12)
  let hi_174 = @simd.i32x4_max_s(v10, v12)
  v10 = lo_173
  v12 = hi_174
  let lo_175 = @simd.i32x4_min_s(v13, v14)
  let hi_176 = @simd.i32x4_max_s(v13, v14)
  v13 = lo_175
  v14 = hi_176
  let lo_177 = @simd.i32x4_min_s(v17, v18)
  let hi_178 = @simd.i32x4_max_s(v17, v18)
  v17 = lo_177
  v18 = hi_178
  let lo_179 = @simd.i32x4_min_s(v19, v21)
  let hi_180 = @simd.i32x4_max_s(v19, v21)
  v19 = lo_179
  v21 = hi_180
  let lo_181 = @simd.i32x4_min_s(v20, v24)
  let hi_182 = @simd.i32x4_max_s(v20, v24)
  v20 = lo_181
  v24 = hi_182
  let lo_183 = @simd.i32x4_min_s(v23, v27)
  let hi_184 = @simd.i32x4_max_s(v23, v27)
  v23 = lo_183
  v27 = hi_184
  let lo_185 = @simd.i32x4_min_s(v26, v28)
  let hi_186 = @simd.i32x4_max_s(v26, v28)
  v26 = lo_185
  v28 = hi_186
  let lo_187 = @simd.i32x4_min_s(v29, v30)
  let hi_188 = @simd.i32x4_max_s(v29, v30)
  v29 = lo_187
  v30 = hi_188
  let lo_189 = @simd.i32x4_min_s(v1, v17)
  let hi_190 = @simd.i32x4_max_s(v1, v17)
  v1 = lo_189
  v17 = hi_190
  let lo_191 = @simd.i32x4_min_s(v2, v18)
  let hi_192 = @simd.i32x4_max_s(v2, v18)
  v2 = lo_191
  v18 = hi_192
  let lo_193 = @simd.i32x4_min_s(v3, v19)
  let hi_194 = @simd.i32x4_max_s(v3, v19)
  v3 = lo_193
  v19 = hi_194
  let lo_195 = @simd.i32x4_min_s(v4, v20)
  let hi_196 = @simd.i32x4_max_s(v4, v20)
  v4 = lo_195
  v20 = hi_196
  let lo_197 = @simd.i32x4_min_s(v5, v10)
  let hi_198 = @simd.i32x4_max_s(v5, v10)
  v5 = lo_197
  v10 = hi_198
  let lo_199 = @simd.i32x4_min_s(v7, v23)
  let hi_200 = @simd.i32x4_max_s(v7, v23)
  v7 = lo_199
  v23 = hi_200
  let lo_201 = @simd.i32x4_min_s(v8, v24)
  let hi_202 = @simd.i32x4_max_s(v8, v24)
  v8 = lo_201
  v24 = hi_202
  let lo_203 = @simd.i32x4_min_s(v11, v27)
  let hi_204 = @simd.i32x4_max_s(v11, v27)
  v11 = lo_203
  v27 = hi_204
  let lo_205 = @simd.i32x4_min_s(v12, v28)
  let hi_206 = @simd.i32x4_max_s(v12, v28)
  v12 = lo_205
  v28 = hi_206
  let lo_207 = @simd.i32x4_min_s(v13, v29)
  let hi_208 = @simd.i32x4_max_s(v13, v29)
  v13 = lo_207
  v29 = hi_208
  let lo_209 = @simd.i32x4_min_s(v14, v30)
  let hi_210 = @simd.i32x4_max_s(v14, v30)
  v14 = lo_209
  v30 = hi_210
  let lo_211 = @simd.i32x4_min_s(v21, v26)
  let hi_212 = @simd.i32x4_max_s(v21, v26)
  v21 = lo_211
  v26 = hi_212
  let lo_213 = @simd.i32x4_min_s(v3, v17)
  let hi_214 = @simd.i32x4_max_s(v3, v17)
  v3 = lo_213
  v17 = hi_214
  let lo_215 = @simd.i32x4_min_s(v4, v16)
  let hi_216 = @simd.i32x4_max_s(v4, v16)
  v4 = lo_215
  v16 = hi_216
  let lo_217 = @simd.i32x4_min_s(v5, v21)
  let hi_218 = @simd.i32x4_max_s(v5, v21)
  v5 = lo_217
  v21 = hi_218
  let lo_219 = @simd.i32x4_min_s(v6, v18)
  let hi_220 = @simd.i32x4_max_s(v6, v18)
  v6 = lo_219
  v18 = hi_220
  let lo_221 = @simd.i32x4_min_s(v7, v9)
  let hi_222 = @simd.i32x4_max_s(v7, v9)
  v7 = lo_221
  v9 = hi_222
  let lo_223 = @simd.i32x4_min_s(v8, v20)
  let hi_224 = @simd.i32x4_max_s(v8, v20)
  v8 = lo_223
  v20 = hi_224
  let lo_225 = @simd.i32x4_min_s(v10, v26)
  let hi_226 = @simd.i32x4_max_s(v10, v26)
  v10 = lo_225
  v26 = hi_226
  let lo_227 = @simd.i32x4_min_s(v11, v23)
  let hi_228 = @simd.i32x4_max_s(v11, v23)
  v11 = lo_227
  v23 = hi_228
  let lo_229 = @simd.i32x4_min_s(v13, v25)
  let hi_230 = @simd.i32x4_max_s(v13, v25)
  v13 = lo_229
  v25 = hi_230
  let lo_231 = @simd.i32x4_min_s(v14, v28)
  let hi_232 = @simd.i32x4_max_s(v14, v28)
  v14 = lo_231
  v28 = hi_232
  let lo_233 = @simd.i32x4_min_s(v15, v27)
  let hi_234 = @simd.i32x4_max_s(v15, v27)
  v15 = lo_233
  v27 = hi_234
  let lo_235 = @simd.i32x4_min_s(v22, v24)
  let hi_236 = @simd.i32x4_max_s(v22, v24)
  v22 = lo_235
  v24 = hi_236
  let lo_237 = @simd.i32x4_min_s(v1, v4)
  let hi_238 = @simd.i32x4_max_s(v1, v4)
  v1 = lo_237
  v4 = hi_238
  let lo_239 = @simd.i32x4_min_s(v3, v8)
  let hi_240 = @simd.i32x4_max_s(v3, v8)
  v3 = lo_239
  v8 = hi_240
  let lo_241 = @simd.i32x4_min_s(v5, v16)
  let hi_242 = @simd.i32x4_max_s(v5, v16)
  v5 = lo_241
  v16 = hi_242
  let lo_243 = @simd.i32x4_min_s(v7, v17)
  let hi_244 = @simd.i32x4_max_s(v7, v17)
  v7 = lo_243
  v17 = hi_244
  let lo_245 = @simd.i32x4_min_s(v9, v21)
  let hi_246 = @simd.i32x4_max_s(v9, v21)
  v9 = lo_245
  v21 = hi_246
  let lo_247 = @simd.i32x4_min_s(v10, v22)
  let hi_248 = @simd.i32x4_max_s(v10, v22)
  v10 = lo_247
  v22 = hi_248
  let lo_249 = @simd.i32x4_min_s(v11, v19)
  let hi_250 = @simd.i32x4_max_s(v11, v19)
  v11 = lo_249
  v19 = hi_250
  let lo_251 = @simd.i32x4_min_s(v12, v20)
  let hi_252 = @simd.i32x4_max_s(v12, v20)
  v12 = lo_251
  v20 = hi_252
  let lo_253 = @simd.i32x4_min_s(v14, v24)
  let hi_254 = @simd.i32x4_max_s(v14, v24)
  v14 = lo_253
  v24 = hi_254
  let lo_255 = @simd.i32x4_min_s(v15, v26)
  let hi_256 = @simd.i32x4_max_s(v15, v26)
  v15 = lo_255
  v26 = hi_256
  let lo_257 = @simd.i32x4_min_s(v23, v28)
  let hi_258 = @simd.i32x4_max_s(v23, v28)
  v23 = lo_257
  v28 = hi_258
  let lo_259 = @simd.i32x4_min_s(v27, v30)
  let hi_260 = @simd.i32x4_max_s(v27, v30)
  v27 = lo_259
  v30 = hi_260
  let lo_261 = @simd.i32x4_min_s(v2, v5)
  let hi_262 = @simd.i32x4_max_s(v2, v5)
  v2 = lo_261
  v5 = hi_262
  let lo_263 = @simd.i32x4_min_s(v7, v8)
  let hi_264 = @simd.i32x4_max_s(v7, v8)
  v7 = lo_263
  v8 = hi_264
  let lo_265 = @simd.i32x4_min_s(v9, v18)
  let hi_266 = @simd.i32x4_max_s(v9, v18)
  v9 = lo_265
  v18 = hi_266
  let lo_267 = @simd.i32x4_min_s(v11, v17)
  let hi_268 = @simd.i32x4_max_s(v11, v17)
  v11 = lo_267
  v17 = hi_268
  let lo_269 = @simd.i32x4_min_s(v12, v16)
  let hi_270 = @simd.i32x4_max_s(v12, v16)
  v12 = lo_269
  v16 = hi_270
  let lo_271 = @simd.i32x4_min_s(v13, v22)
  let hi_272 = @simd.i32x4_max_s(v13, v22)
  v13 = lo_271
  v22 = hi_272
  let lo_273 = @simd.i32x4_min_s(v14, v20)
  let hi_274 = @simd.i32x4_max_s(v14, v20)
  v14 = lo_273
  v20 = hi_274
  let lo_275 = @simd.i32x4_min_s(v15, v19)
  let hi_276 = @simd.i32x4_max_s(v15, v19)
  v15 = lo_275
  v19 = hi_276
  let lo_277 = @simd.i32x4_min_s(v23, v24)
  let hi_278 = @simd.i32x4_max_s(v23, v24)
  v23 = lo_277
  v24 = hi_278
  let lo_279 = @simd.i32x4_min_s(v26, v29)
  let hi_280 = @simd.i32x4_max_s(v26, v29)
  v26 = lo_279
  v29 = hi_280
  let lo_281 = @simd.i32x4_min_s(v2, v4)
  let hi_282 = @simd.i32x4_max_s(v2, v4)
  v2 = lo_281
  v4 = hi_282
  let lo_283 = @simd.i32x4_min_s(v6, v12)
  let hi_284 = @simd.i32x4_max_s(v6, v12)
  v6 = lo_283
  v12 = hi_284
  let lo_285 = @simd.i32x4_min_s(v9, v16)
  let hi_286 = @simd.i32x4_max_s(v9, v16)
  v9 = lo_285
  v16 = hi_286
  let lo_287 = @simd.i32x4_min_s(v10, v11)
  let hi_288 = @simd.i32x4_max_s(v10, v11)
  v10 = lo_287
  v11 = hi_288
  let lo_289 = @simd.i32x4_min_s(v13, v17)
  let hi_290 = @simd.i32x4_max_s(v13, v17)
  v13 = lo_289
  v17 = hi_290
  let lo_291 = @simd.i32x4_min_s(v14, v18)
  let hi_292 = @simd.i32x4_max_s(v14, v18)
  v14 = lo_291
  v18 = hi_292
  let lo_293 = @simd.i32x4_min_s(v15, v22)
  let hi_294 = @simd.i32x4_max_s(v15, v22)
  v15 = lo_293
  v22 = hi_294
  let lo_295 = @simd.i32x4_min_s(v19, v25)
  let hi_296 = @simd.i32x4_max_s(v19, v25)
  v19 = lo_295
  v25 = hi_296
  let lo_297 = @simd.i32x4_min_s(v20, v21)
  let hi_298 = @simd.i32x4_max_s(v20, v21)
  v20 = lo_297
  v21 = hi_298
  let lo_299 = @simd.i32x4_min_s(v27, v29)
  let hi_300 = @simd.i32x4_max_s(v27, v29)
  v27 = lo_299
  v29 = hi_300
  let lo_301 = @simd.i32x4_min_s(v5, v6)
  let hi_302 = @simd.i32x4_max_s(v5, v6)
  v5 = lo_301
  v6 = hi_302
  let lo_303 = @simd.i32x4_min_s(v8, v12)
  let hi_304 = @simd.i32x4_max_s(v8, v12)
  v8 = lo_303
  v12 = hi_304
  let lo_305 = @simd.i32x4_min_s(v9, v10)
  let hi_306 = @simd.i32x4_max_s(v9, v10)
  v9 = lo_305
  v10 = hi_306
  let lo_307 = @simd.i32x4_min_s(v11, v13)
  let hi_308 = @simd.i32x4_max_s(v11, v13)
  v11 = lo_307
  v13 = hi_308
  let lo_309 = @simd.i32x4_min_s(v14, v16)
  let hi_310 = @simd.i32x4_max_s(v14, v16)
  v14 = lo_309
  v16 = hi_310
  let lo_311 = @simd.i32x4_min_s(v15, v17)
  let hi_312 = @simd.i32x4_max_s(v15, v17)
  v15 = lo_311
  v17 = hi_312
  let lo_313 = @simd.i32x4_min_s(v18, v20)
  let hi_314 = @simd.i32x4_max_s(v18, v20)
  v18 = lo_313
  v20 = hi_314
  let lo_315 = @simd.i32x4_min_s(v19, v23)
  let hi_316 = @simd.i32x4_max_s(v19, v23)
  v19 = lo_315
  v23 = hi_316
  let lo_317 = @simd.i32x4_min_s(v21, v22)
  let hi_318 = @simd.i32x4_max_s(v21, v22)
  v21 = lo_317
  v22 = hi_318
  let lo_319 = @simd.i32x4_min_s(v25, v26)
  let hi_320 = @simd.i32x4_max_s(v25, v26)
  v25 = lo_319
  v26 = hi_320
  let lo_321 = @simd.i32x4_min_s(v3, v5)
  let hi_322 = @simd.i32x4_max_s(v3, v5)
  v3 = lo_321
  v5 = hi_322
  let lo_323 = @simd.i32x4_min_s(v6, v7)
  let hi_324 = @simd.i32x4_max_s(v6, v7)
  v6 = lo_323
  v7 = hi_324
  let lo_325 = @simd.i32x4_min_s(v8, v9)
  let hi_326 = @simd.i32x4_max_s(v8, v9)
  v8 = lo_325
  v9 = hi_326
  let lo_327 = @simd.i32x4_min_s(v10, v12)
  let hi_328 = @simd.i32x4_max_s(v10, v12)
  v10 = lo_327
  v12 = hi_328
  let lo_329 = @simd.i32x4_min_s(v11, v14)
  let hi_330 = @simd.i32x4_max_s(v11, v14)
  v11 = lo_329
  v14 = hi_330
  let lo_331 = @simd.i32x4_min_s(v13, v16)
  let hi_332 = @simd.i32x4_max_s(v13, v16)
  v13 = lo_331
  v16 = hi_332
  let lo_333 = @simd.i32x4_min_s(v15, v18)
  let hi_334 = @simd.i32x4_max_s(v15, v18)
  v15 = lo_333
  v18 = hi_334
  let lo_335 = @simd.i32x4_min_s(v17, v20)
  let hi_336 = @simd.i32x4_max_s(v17, v20)
  v17 = lo_335
  v20 = hi_336
  let lo_337 = @simd.i32x4_min_s(v19, v21)
  let hi_338 = @simd.i32x4_max_s(v19, v21)
  v19 = lo_337
  v21 = hi_338
  let lo_339 = @simd.i32x4_min_s(v22, v23)
  let hi_340 = @simd.i32x4_max_s(v22, v23)
  v22 = lo_339
  v23 = hi_340
  let lo_341 = @simd.i32x4_min_s(v24, v25)
  let hi_342 = @simd.i32x4_max_s(v24, v25)
  v24 = lo_341
  v25 = hi_342
  let lo_343 = @simd.i32x4_min_s(v26, v28)
  let hi_344 = @simd.i32x4_max_s(v26, v28)
  v26 = lo_343
  v28 = hi_344
  let lo_345 = @simd.i32x4_min_s(v3, v4)
  let hi_346 = @simd.i32x4_max_s(v3, v4)
  v3 = lo_345
  v4 = hi_346
  let lo_347 = @simd.i32x4_min_s(v5, v6)
  let hi_348 = @simd.i32x4_max_s(v5, v6)
  v5 = lo_347
  v6 = hi_348
  let lo_349 = @simd.i32x4_min_s(v7, v8)
  let hi_350 = @simd.i32x4_max_s(v7, v8)
  v7 = lo_349
  v8 = hi_350
  let lo_351 = @simd.i32x4_min_s(v9, v10)
  let hi_352 = @simd.i32x4_max_s(v9, v10)
  v9 = lo_351
  v10 = hi_352
  let lo_353 = @simd.i32x4_min_s(v11, v12)
  let hi_354 = @simd.i32x4_max_s(v11, v12)
  v11 = lo_353
  v12 = hi_354
  let lo_355 = @simd.i32x4_min_s(v13, v14)
  let hi_356 = @simd.i32x4_max_s(v13, v14)
  v13 = lo_355
  v14 = hi_356
  let lo_357 = @simd.i32x4_min_s(v15, v16)
  let hi_358 = @simd.i32x4_max_s(v15, v16)
  v15 = lo_357
  v16 = hi_358
  let lo_359 = @simd.i32x4_min_s(v17, v18)
  let hi_360 = @simd.i32x4_max_s(v17, v18)
  v17 = lo_359
  v18 = hi_360
  let lo_361 = @simd.i32x4_min_s(v19, v20)
  let hi_362 = @simd.i32x4_max_s(v19, v20)
  v19 = lo_361
  v20 = hi_362
  let lo_363 = @simd.i32x4_min_s(v21, v22)
  let hi_364 = @simd.i32x4_max_s(v21, v22)
  v21 = lo_363
  v22 = hi_364
  let lo_365 = @simd.i32x4_min_s(v23, v24)
  let hi_366 = @simd.i32x4_max_s(v23, v24)
  v23 = lo_365
  v24 = hi_366
  let lo_367 = @simd.i32x4_min_s(v25, v26)
  let hi_368 = @simd.i32x4_max_s(v25, v26)
  v25 = lo_367
  v26 = hi_368
  let lo_369 = @simd.i32x4_min_s(v27, v28)
  let hi_370 = @simd.i32x4_max_s(v27, v28)
  v27 = lo_369
  v28 = hi_370
  let p_16 = @simd.v128_or_(
    @simd.i64x2_shl(v16, 32),
    @simd.i64x2_shr_u(v16, 32),
  )
  v16 = p_16
  let p_17 = @simd.v128_or_(
    @simd.i64x2_shl(v17, 32),
    @simd.i64x2_shr_u(v17, 32),
  )
  v17 = p_17
  let p_18 = @simd.v128_or_(
    @simd.i64x2_shl(v18, 32),
    @simd.i64x2_shr_u(v18, 32),
  )
  v18 = p_18
  let p_19 = @simd.v128_or_(
    @simd.i64x2_shl(v19, 32),
    @simd.i64x2_shr_u(v19, 32),
  )
  v19 = p_19
  let p_20 = @simd.v128_or_(
    @simd.i64x2_shl(v20, 32),
    @simd.i64x2_shr_u(v20, 32),
  )
  v20 = p_20
  let p_21 = @simd.v128_or_(
    @simd.i64x2_shl(v21, 32),
    @simd.i64x2_shr_u(v21, 32),
  )
  v21 = p_21
  let p_22 = @simd.v128_or_(
    @simd.i64x2_shl(v22, 32),
    @simd.i64x2_shr_u(v22, 32),
  )
  v22 = p_22
  let p_23 = @simd.v128_or_(
    @simd.i64x2_shl(v23, 32),
    @simd.i64x2_shr_u(v23, 32),
  )
  v23 = p_23
  let p_24 = @simd.v128_or_(
    @simd.i64x2_shl(v24, 32),
    @simd.i64x2_shr_u(v24, 32),
  )
  v24 = p_24
  let p_25 = @simd.v128_or_(
    @simd.i64x2_shl(v25, 32),
    @simd.i64x2_shr_u(v25, 32),
  )
  v25 = p_25
  let p_26 = @simd.v128_or_(
    @simd.i64x2_shl(v26, 32),
    @simd.i64x2_shr_u(v26, 32),
  )
  v26 = p_26
  let p_27 = @simd.v128_or_(
    @simd.i64x2_shl(v27, 32),
    @simd.i64x2_shr_u(v27, 32),
  )
  v27 = p_27
  let p_28 = @simd.v128_or_(
    @simd.i64x2_shl(v28, 32),
    @simd.i64x2_shr_u(v28, 32),
  )
  v28 = p_28
  let p_29 = @simd.v128_or_(
    @simd.i64x2_shl(v29, 32),
    @simd.i64x2_shr_u(v29, 32),
  )
  v29 = p_29
  let p_30 = @simd.v128_or_(
    @simd.i64x2_shl(v30, 32),
    @simd.i64x2_shr_u(v30, 32),
  )
  v30 = p_30
  let p_31 = @simd.v128_or_(
    @simd.i64x2_shl(v31, 32),
    @simd.i64x2_shr_u(v31, 32),
  )
  v31 = p_31
  let lo_371 = @simd.i32x4_min_s(v0, v31)
  let hi_372 = @simd.i32x4_max_s(v0, v31)
  v0 = lo_371
  v31 = hi_372
  let lo_373 = @simd.i32x4_min_s(v1, v30)
  let hi_374 = @simd.i32x4_max_s(v1, v30)
  v1 = lo_373
  v30 = hi_374
  let lo_375 = @simd.i32x4_min_s(v2, v29)
  let hi_376 = @simd.i32x4_max_s(v2, v29)
  v2 = lo_375
  v29 = hi_376
  let lo_377 = @simd.i32x4_min_s(v3, v28)
  let hi_378 = @simd.i32x4_max_s(v3, v28)
  v3 = lo_377
  v28 = hi_378
  let lo_379 = @simd.i32x4_min_s(v4, v27)
  let hi_380 = @simd.i32x4_max_s(v4, v27)
  v4 = lo_379
  v27 = hi_380
  let lo_381 = @simd.i32x4_min_s(v5, v26)
  let hi_382 = @simd.i32x4_max_s(v5, v26)
  v5 = lo_381
  v26 = hi_382
  let lo_383 = @simd.i32x4_min_s(v6, v25)
  let hi_384 = @simd.i32x4_max_s(v6, v25)
  v6 = lo_383
  v25 = hi_384
  let lo_385 = @simd.i32x4_min_s(v7, v24)
  let hi_386 = @simd.i32x4_max_s(v7, v24)
  v7 = lo_385
  v24 = hi_386
  let lo_387 = @simd.i32x4_min_s(v8, v23)
  let hi_388 = @simd.i32x4_max_s(v8, v23)
  v8 = lo_387
  v23 = hi_388
  let lo_389 = @simd.i32x4_min_s(v9, v22)
  let hi_390 = @simd.i32x4_max_s(v9, v22)
  v9 = lo_389
  v22 = hi_390
  let lo_391 = @simd.i32x4_min_s(v10, v21)
  let hi_392 = @simd.i32x4_max_s(v10, v21)
  v10 = lo_391
  v21 = hi_392
  let lo_393 = @simd.i32x4_min_s(v11, v20)
  let hi_394 = @simd.i32x4_max_s(v11, v20)
  v11 = lo_393
  v20 = hi_394
  let lo_395 = @simd.i32x4_min_s(v12, v19)
  let hi_396 = @simd.i32x4_max_s(v12, v19)
  v12 = lo_395
  v19 = hi_396
  let lo_397 = @simd.i32x4_min_s(v13, v18)
  let hi_398 = @simd.i32x4_max_s(v13, v18)
  v13 = lo_397
  v18 = hi_398
  let lo_399 = @simd.i32x4_min_s(v14, v17)
  let hi_400 = @simd.i32x4_max_s(v14, v17)
  v14 = lo_399
  v17 = hi_400
  let lo_401 = @simd.i32x4_min_s(v15, v16)
  let hi_402 = @simd.i32x4_max_s(v15, v16)
  v15 = lo_401
  v16 = hi_402
  let p_8 = @simd.v128_or_(@simd.i64x2_shl(v8, 32), @simd.i64x2_shr_u(v8, 32))
  v8 = p_8
  let p_9 = @simd.v128_or_(@simd.i64x2_shl(v9, 32), @simd.i64x2_shr_u(v9, 32))
  v9 = p_9
  let p_10 = @simd.v128_or_(
    @simd.i64x2_shl(v10, 32),
    @simd.i64x2_shr_u(v10, 32),
  )
  v10 = p_10
  let p_11 = @simd.v128_or_(
    @simd.i64x2_shl(v11, 32),
    @simd.i64x2_shr_u(v11, 32),
  )
  v11 = p_11
  let p_12 = @simd.v128_or_(
    @simd.i64x2_shl(v12, 32),
    @simd.i64x2_shr_u(v12, 32),
  )
  v12 = p_12
  let p_13 = @simd.v128_or_(
    @simd.i64x2_shl(v13, 32),
    @simd.i64x2_shr_u(v13, 32),
  )
  v13 = p_13
  let p_14 = @simd.v128_or_(
    @simd.i64x2_shl(v14, 32),
    @simd.i64x2_shr_u(v14, 32),
  )
  v14 = p_14
  let p_15 = @simd.v128_or_(
    @simd.i64x2_shl(v15, 32),
    @simd.i64x2_shr_u(v15, 32),
  )
  v15 = p_15
  let lo_403 = @simd.i32x4_min_s(v0, v15)
  let hi_404 = @simd.i32x4_max_s(v0, v15)
  v0 = lo_403
  v15 = hi_404
  let lo_405 = @simd.i32x4_min_s(v1, v14)
  let hi_406 = @simd.i32x4_max_s(v1, v14)
  v1 = lo_405
  v14 = hi_406
  let lo_407 = @simd.i32x4_min_s(v2, v13)
  let hi_408 = @simd.i32x4_max_s(v2, v13)
  v2 = lo_407
  v13 = hi_408
  let lo_409 = @simd.i32x4_min_s(v3, v12)
  let hi_410 = @simd.i32x4_max_s(v3, v12)
  v3 = lo_409
  v12 = hi_410
  let lo_411 = @simd.i32x4_min_s(v4, v11)
  let hi_412 = @simd.i32x4_max_s(v4, v11)
  v4 = lo_411
  v11 = hi_412
  let lo_413 = @simd.i32x4_min_s(v5, v10)
  let hi_414 = @simd.i32x4_max_s(v5, v10)
  v5 = lo_413
  v10 = hi_414
  let lo_415 = @simd.i32x4_min_s(v6, v9)
  let hi_416 = @simd.i32x4_max_s(v6, v9)
  v6 = lo_415
  v9 = hi_416
  let lo_417 = @simd.i32x4_min_s(v7, v8)
  let hi_418 = @simd.i32x4_max_s(v7, v8)
  v7 = lo_417
  v8 = hi_418
  let p_4 = @simd.v128_or_(@simd.i64x2_shl(v4, 32), @simd.i64x2_shr_u(v4, 32))
  v4 = p_4
  let p_5 = @simd.v128_or_(@simd.i64x2_shl(v5, 32), @simd.i64x2_shr_u(v5, 32))
  v5 = p_5
  let p_6 = @simd.v128_or_(@simd.i64x2_shl(v6, 32), @simd.i64x2_shr_u(v6, 32))
  v6 = p_6
  let p_7 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  v7 = p_7
  let lo_419 = @simd.i32x4_min_s(v0, v7)
  let hi_420 = @simd.i32x4_max_s(v0, v7)
  v0 = lo_419
  v7 = hi_420
  let lo_421 = @simd.i32x4_min_s(v1, v6)
  let hi_422 = @simd.i32x4_max_s(v1, v6)
  v1 = lo_421
  v6 = hi_422
  let lo_423 = @simd.i32x4_min_s(v2, v5)
  let hi_424 = @simd.i32x4_max_s(v2, v5)
  v2 = lo_423
  v5 = hi_424
  let lo_425 = @simd.i32x4_min_s(v3, v4)
  let hi_426 = @simd.i32x4_max_s(v3, v4)
  v3 = lo_425
  v4 = hi_426
  let p_2 = @simd.v128_or_(@simd.i64x2_shl(v2, 32), @simd.i64x2_shr_u(v2, 32))
  v2 = p_2
  let p_3 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  v3 = p_3
  let lo_427 = @simd.i32x4_min_s(v0, v3)
  let hi_428 = @simd.i32x4_max_s(v0, v3)
  v0 = lo_427
  v3 = hi_428
  let lo_429 = @simd.i32x4_min_s(v1, v2)
  let hi_430 = @simd.i32x4_max_s(v1, v2)
  v1 = lo_429
  v2 = hi_430
  let p_1 = @simd.v128_or_(@simd.i64x2_shl(v1, 32), @simd.i64x2_shr_u(v1, 32))
  v1 = p_1
  let lo_431 = @simd.i32x4_min_s(v0, v1)
  let hi_432 = @simd.i32x4_max_s(v0, v1)
  v0 = lo_431
  v1 = hi_432
  let p_3 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  v3 = p_3
  let lo_433 = @simd.i32x4_min_s(v2, v3)
  let hi_434 = @simd.i32x4_max_s(v2, v3)
  v2 = lo_433
  v3 = hi_434
  let p_6 = @simd.v128_or_(@simd.i64x2_shl(v6, 32), @simd.i64x2_shr_u(v6, 32))
  v6 = p_6
  let p_7 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  v7 = p_7
  let lo_435 = @simd.i32x4_min_s(v4, v7)
  let hi_436 = @simd.i32x4_max_s(v4, v7)
  v4 = lo_435
  v7 = hi_436
  let lo_437 = @simd.i32x4_min_s(v5, v6)
  let hi_438 = @simd.i32x4_max_s(v5, v6)
  v5 = lo_437
  v6 = hi_438
  let p_5 = @simd.v128_or_(@simd.i64x2_shl(v5, 32), @simd.i64x2_shr_u(v5, 32))
  v5 = p_5
  let lo_439 = @simd.i32x4_min_s(v4, v5)
  let hi_440 = @simd.i32x4_max_s(v4, v5)
  v4 = lo_439
  v5 = hi_440
  let p_7 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  v7 = p_7
  let lo_441 = @simd.i32x4_min_s(v6, v7)
  let hi_442 = @simd.i32x4_max_s(v6, v7)
  v6 = lo_441
  v7 = hi_442
  let p_12 = @simd.v128_or_(
    @simd.i64x2_shl(v12, 32),
    @simd.i64x2_shr_u(v12, 32),
  )
  v12 = p_12
  let p_13 = @simd.v128_or_(
    @simd.i64x2_shl(v13, 32),
    @simd.i64x2_shr_u(v13, 32),
  )
  v13 = p_13
  let p_14 = @simd.v128_or_(
    @simd.i64x2_shl(v14, 32),
    @simd.i64x2_shr_u(v14, 32),
  )
  v14 = p_14
  let p_15 = @simd.v128_or_(
    @simd.i64x2_shl(v15, 32),
    @simd.i64x2_shr_u(v15, 32),
  )
  v15 = p_15
  let lo_443 = @simd.i32x4_min_s(v8, v15)
  let hi_444 = @simd.i32x4_max_s(v8, v15)
  v8 = lo_443
  v15 = hi_444
  let lo_445 = @simd.i32x4_min_s(v9, v14)
  let hi_446 = @simd.i32x4_max_s(v9, v14)
  v9 = lo_445
  v14 = hi_446
  let lo_447 = @simd.i32x4_min_s(v10, v13)
  let hi_448 = @simd.i32x4_max_s(v10, v13)
  v10 = lo_447
  v13 = hi_448
  let lo_449 = @simd.i32x4_min_s(v11, v12)
  let hi_450 = @simd.i32x4_max_s(v11, v12)
  v11 = lo_449
  v12 = hi_450
  let p_10 = @simd.v128_or_(
    @simd.i64x2_shl(v10, 32),
    @simd.i64x2_shr_u(v10, 32),
  )
  v10 = p_10
  let p_11 = @simd.v128_or_(
    @simd.i64x2_shl(v11, 32),
    @simd.i64x2_shr_u(v11, 32),
  )
  v11 = p_11
  let lo_451 = @simd.i32x4_min_s(v8, v11)
  let hi_452 = @simd.i32x4_max_s(v8, v11)
  v8 = lo_451
  v11 = hi_452
  let lo_453 = @simd.i32x4_min_s(v9, v10)
  let hi_454 = @simd.i32x4_max_s(v9, v10)
  v9 = lo_453
  v10 = hi_454
  let p_9 = @simd.v128_or_(@simd.i64x2_shl(v9, 32), @simd.i64x2_shr_u(v9, 32))
  v9 = p_9
  let lo_455 = @simd.i32x4_min_s(v8, v9)
  let hi_456 = @simd.i32x4_max_s(v8, v9)
  v8 = lo_455
  v9 = hi_456
  let p_11 = @simd.v128_or_(
    @simd.i64x2_shl(v11, 32),
    @simd.i64x2_shr_u(v11, 32),
  )
  v11 = p_11
  let lo_457 = @simd.i32x4_min_s(v10, v11)
  let hi_458 = @simd.i32x4_max_s(v10, v11)
  v10 = lo_457
  v11 = hi_458
  let p_14 = @simd.v128_or_(
    @simd.i64x2_shl(v14, 32),
    @simd.i64x2_shr_u(v14, 32),
  )
  v14 = p_14
  let p_15 = @simd.v128_or_(
    @simd.i64x2_shl(v15, 32),
    @simd.i64x2_shr_u(v15, 32),
  )
  v15 = p_15
  let lo_459 = @simd.i32x4_min_s(v12, v15)
  let hi_460 = @simd.i32x4_max_s(v12, v15)
  v12 = lo_459
  v15 = hi_460
  let lo_461 = @simd.i32x4_min_s(v13, v14)
  let hi_462 = @simd.i32x4_max_s(v13, v14)
  v13 = lo_461
  v14 = hi_462
  let p_13 = @simd.v128_or_(
    @simd.i64x2_shl(v13, 32),
    @simd.i64x2_shr_u(v13, 32),
  )
  v13 = p_13
  let lo_463 = @simd.i32x4_min_s(v12, v13)
  let hi_464 = @simd.i32x4_max_s(v12, v13)
  v12 = lo_463
  v13 = hi_464
  let p_15 = @simd.v128_or_(
    @simd.i64x2_shl(v15, 32),
    @simd.i64x2_shr_u(v15, 32),
  )
  v15 = p_15
  let lo_465 = @simd.i32x4_min_s(v14, v15)
  let hi_466 = @simd.i32x4_max_s(v14, v15)
  v14 = lo_465
  v15 = hi_466
  let p_24 = @simd.v128_or_(
    @simd.i64x2_shl(v24, 32),
    @simd.i64x2_shr_u(v24, 32),
  )
  v24 = p_24
  let p_25 = @simd.v128_or_(
    @simd.i64x2_shl(v25, 32),
    @simd.i64x2_shr_u(v25, 32),
  )
  v25 = p_25
  let p_26 = @simd.v128_or_(
    @simd.i64x2_shl(v26, 32),
    @simd.i64x2_shr_u(v26, 32),
  )
  v26 = p_26
  let p_27 = @simd.v128_or_(
    @simd.i64x2_shl(v27, 32),
    @simd.i64x2_shr_u(v27, 32),
  )
  v27 = p_27
  let p_28 = @simd.v128_or_(
    @simd.i64x2_shl(v28, 32),
    @simd.i64x2_shr_u(v28, 32),
  )
  v28 = p_28
  let p_29 = @simd.v128_or_(
    @simd.i64x2_shl(v29, 32),
    @simd.i64x2_shr_u(v29, 32),
  )
  v29 = p_29
  let p_30 = @simd.v128_or_(
    @simd.i64x2_shl(v30, 32),
    @simd.i64x2_shr_u(v30, 32),
  )
  v30 = p_30
  let p_31 = @simd.v128_or_(
    @simd.i64x2_shl(v31, 32),
    @simd.i64x2_shr_u(v31, 32),
  )
  v31 = p_31
  let lo_467 = @simd.i32x4_min_s(v16, v31)
  let hi_468 = @simd.i32x4_max_s(v16, v31)
  v16 = lo_467
  v31 = hi_468
  let lo_469 = @simd.i32x4_min_s(v17, v30)
  let hi_470 = @simd.i32x4_max_s(v17, v30)
  v17 = lo_469
  v30 = hi_470
  let lo_471 = @simd.i32x4_min_s(v18, v29)
  let hi_472 = @simd.i32x4_max_s(v18, v29)
  v18 = lo_471
  v29 = hi_472
  let lo_473 = @simd.i32x4_min_s(v19, v28)
  let hi_474 = @simd.i32x4_max_s(v19, v28)
  v19 = lo_473
  v28 = hi_474
  let lo_475 = @simd.i32x4_min_s(v20, v27)
  let hi_476 = @simd.i32x4_max_s(v20, v27)
  v20 = lo_475
  v27 = hi_476
  let lo_477 = @simd.i32x4_min_s(v21, v26)
  let hi_478 = @simd.i32x4_max_s(v21, v26)
  v21 = lo_477
  v26 = hi_478
  let lo_479 = @simd.i32x4_min_s(v22, v25)
  let hi_480 = @simd.i32x4_max_s(v22, v25)
  v22 = lo_479
  v25 = hi_480
  let lo_481 = @simd.i32x4_min_s(v23, v24)
  let hi_482 = @simd.i32x4_max_s(v23, v24)
  v23 = lo_481
  v24 = hi_482
  let p_20 = @simd.v128_or_(
    @simd.i64x2_shl(v20, 32),
    @simd.i64x2_shr_u(v20, 32),
  )
  v20 = p_20
  let p_21 = @simd.v128_or_(
    @simd.i64x2_shl(v21, 32),
    @simd.i64x2_shr_u(v21, 32),
  )
  v21 = p_21
  let p_22 = @simd.v128_or_(
    @simd.i64x2_shl(v22, 32),
    @simd.i64x2_shr_u(v22, 32),
  )
  v22 = p_22
  let p_23 = @simd.v128_or_(
    @simd.i64x2_shl(v23, 32),
    @simd.i64x2_shr_u(v23, 32),
  )
  v23 = p_23
  let lo_483 = @simd.i32x4_min_s(v16, v23)
  let hi_484 = @simd.i32x4_max_s(v16, v23)
  v16 = lo_483
  v23 = hi_484
  let lo_485 = @simd.i32x4_min_s(v17, v22)
  let hi_486 = @simd.i32x4_max_s(v17, v22)
  v17 = lo_485
  v22 = hi_486
  let lo_487 = @simd.i32x4_min_s(v18, v21)
  let hi_488 = @simd.i32x4_max_s(v18, v21)
  v18 = lo_487
  v21 = hi_488
  let lo_489 = @simd.i32x4_min_s(v19, v20)
  let hi_490 = @simd.i32x4_max_s(v19, v20)
  v19 = lo_489
  v20 = hi_490
  let p_18 = @simd.v128_or_(
    @simd.i64x2_shl(v18, 32),
    @simd.i64x2_shr_u(v18, 32),
  )
  v18 = p_18
  let p_19 = @simd.v128_or_(
    @simd.i64x2_shl(v19, 32),
    @simd.i64x2_shr_u(v19, 32),
  )
  v19 = p_19
  let lo_491 = @simd.i32x4_min_s(v16, v19)
  let hi_492 = @simd.i32x4_max_s(v16, v19)
  v16 = lo_491
  v19 = hi_492
  let lo_493 = @simd.i32x4_min_s(v17, v18)
  let hi_494 = @simd.i32x4_max_s(v17, v18)
  v17 = lo_493
  v18 = hi_494
  let p_17 = @simd.v128_or_(
    @simd.i64x2_shl(v17, 32),
    @simd.i64x2_shr_u(v17, 32),
  )
  v17 = p_17
  let lo_495 = @simd.i32x4_min_s(v16, v17)
  let hi_496 = @simd.i32x4_max_s(v16, v17)
  v16 = lo_495
  v17 = hi_496
  let p_19 = @simd.v128_or_(
    @simd.i64x2_shl(v19, 32),
    @simd.i64x2_shr_u(v19, 32),
  )
  v19 = p_19
  let lo_497 = @simd.i32x4_min_s(v18, v19)
  let hi_498 = @simd.i32x4_max_s(v18, v19)
  v18 = lo_497
  v19 = hi_498
  let p_22 = @simd.v128_or_(
    @simd.i64x2_shl(v22, 32),
    @simd.i64x2_shr_u(v22, 32),
  )
  v22 = p_22
  let p_23 = @simd.v128_or_(
    @simd.i64x2_shl(v23, 32),
    @simd.i64x2_shr_u(v23, 32),
  )
  v23 = p_23
  let lo_499 = @simd.i32x4_min_s(v20, v23)
  let hi_500 = @simd.i32x4_max_s(v20, v23)
  v20 = lo_499
  v23 = hi_500
  let lo_501 = @simd.i32x4_min_s(v21, v22)
  let hi_502 = @simd.i32x4_max_s(v21, v22)
  v21 = lo_501
  v22 = hi_502
  let p_21 = @simd.v128_or_(
    @simd.i64x2_shl(v21, 32),
    @simd.i64x2_shr_u(v21, 32),
  )
  v21 = p_21
  let lo_503 = @simd.i32x4_min_s(v20, v21)
  let hi_504 = @simd.i32x4_max_s(v20, v21)
  v20 = lo_503
  v21 = hi_504
  let p_23 = @simd.v128_or_(
    @simd.i64x2_shl(v23, 32),
    @simd.i64x2_shr_u(v23, 32),
  )
  v23 = p_23
  let lo_505 = @simd.i32x4_min_s(v22, v23)
  let hi_506 = @simd.i32x4_max_s(v22, v23)
  v22 = lo_505
  v23 = hi_506
  let p_28 = @simd.v128_or_(
    @simd.i64x2_shl(v28, 32),
    @simd.i64x2_shr_u(v28, 32),
  )
  v28 = p_28
  let p_29 = @simd.v128_or_(
    @simd.i64x2_shl(v29, 32),
    @simd.i64x2_shr_u(v29, 32),
  )
  v29 = p_29
  let p_30 = @simd.v128_or_(
    @simd.i64x2_shl(v30, 32),
    @simd.i64x2_shr_u(v30, 32),
  )
  v30 = p_30
  let p_31 = @simd.v128_or_(
    @simd.i64x2_shl(v31, 32),
    @simd.i64x2_shr_u(v31, 32),
  )
  v31 = p_31
  let lo_507 = @simd.i32x4_min_s(v24, v31)
  let hi_508 = @simd.i32x4_max_s(v24, v31)
  v24 = lo_507
  v31 = hi_508
  let lo_509 = @simd.i32x4_min_s(v25, v30)
  let hi_510 = @simd.i32x4_max_s(v25, v30)
  v25 = lo_509
  v30 = hi_510
  let lo_511 = @simd.i32x4_min_s(v26, v29)
  let hi_512 = @simd.i32x4_max_s(v26, v29)
  v26 = lo_511
  v29 = hi_512
  let lo_513 = @simd.i32x4_min_s(v27, v28)
  let hi_514 = @simd.i32x4_max_s(v27, v28)
  v27 = lo_513
  v28 = hi_514
  let p_26 = @simd.v128_or_(
    @simd.i64x2_shl(v26, 32),
    @simd.i64x2_shr_u(v26, 32),
  )
  v26 = p_26
  let p_27 = @simd.v128_or_(
    @simd.i64x2_shl(v27, 32),
    @simd.i64x2_shr_u(v27, 32),
  )
  v27 = p_27
  let lo_515 = @simd.i32x4_min_s(v24, v27)
  let hi_516 = @simd.i32x4_max_s(v24, v27)
  v24 = lo_515
  v27 = hi_516
  let lo_517 = @simd.i32x4_min_s(v25, v26)
  let hi_518 = @simd.i32x4_max_s(v25, v26)
  v25 = lo_517
  v26 = hi_518
  let p_25 = @simd.v128_or_(
    @simd.i64x2_shl(v25, 32),
    @simd.i64x2_shr_u(v25, 32),
  )
  v25 = p_25
  let lo_519 = @simd.i32x4_min_s(v24, v25)
  let hi_520 = @simd.i32x4_max_s(v24, v25)
  v24 = lo_519
  v25 = hi_520
  let p_27 = @simd.v128_or_(
    @simd.i64x2_shl(v27, 32),
    @simd.i64x2_shr_u(v27, 32),
  )
  v27 = p_27
  let lo_521 = @simd.i32x4_min_s(v26, v27)
  let hi_522 = @simd.i32x4_max_s(v26, v27)
  v26 = lo_521
  v27 = hi_522
  let p_30 = @simd.v128_or_(
    @simd.i64x2_shl(v30, 32),
    @simd.i64x2_shr_u(v30, 32),
  )
  v30 = p_30
  let p_31 = @simd.v128_or_(
    @simd.i64x2_shl(v31, 32),
    @simd.i64x2_shr_u(v31, 32),
  )
  v31 = p_31
  let lo_523 = @simd.i32x4_min_s(v28, v31)
  let hi_524 = @simd.i32x4_max_s(v28, v31)
  v28 = lo_523
  v31 = hi_524
  let lo_525 = @simd.i32x4_min_s(v29, v30)
  let hi_526 = @simd.i32x4_max_s(v29, v30)
  v29 = lo_525
  v30 = hi_526
  let p_29 = @simd.v128_or_(
    @simd.i64x2_shl(v29, 32),
    @simd.i64x2_shr_u(v29, 32),
  )
  v29 = p_29
  let lo_527 = @simd.i32x4_min_s(v28, v29)
  let hi_528 = @simd.i32x4_max_s(v28, v29)
  v28 = lo_527
  v29 = hi_528
  let p_31 = @simd.v128_or_(
    @simd.i64x2_shl(v31, 32),
    @simd.i64x2_shr_u(v31, 32),
  )
  v31 = p_31
  let lo_529 = @simd.i32x4_min_s(v30, v31)
  let hi_530 = @simd.i32x4_max_s(v30, v31)
  v30 = lo_529
  v31 = hi_530
  let p_531 = @simd.v128_or_(@simd.i64x2_shl(v0, 32), @simd.i64x2_shr_u(v0, 32))
  let mn_532 = @simd.i32x4_min_s(p_531, v0)
  let mx_533 = @simd.i32x4_max_s(p_531, v0)
  v0 = @simd.v128_bitselect(mn_532, mx_533, mask_merge2)
  let p_534 = @simd.v128_or_(@simd.i64x2_shl(v1, 32), @simd.i64x2_shr_u(v1, 32))
  let mn_535 = @simd.i32x4_min_s(p_534, v1)
  let mx_536 = @simd.i32x4_max_s(p_534, v1)
  v1 = @simd.v128_bitselect(mn_535, mx_536, mask_merge2)
  let p_537 = @simd.v128_or_(@simd.i64x2_shl(v2, 32), @simd.i64x2_shr_u(v2, 32))
  let mn_538 = @simd.i32x4_min_s(p_537, v2)
  let mx_539 = @simd.i32x4_max_s(p_537, v2)
  v2 = @simd.v128_bitselect(mn_538, mx_539, mask_merge2)
  let p_540 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  let mn_541 = @simd.i32x4_min_s(p_540, v3)
  let mx_542 = @simd.i32x4_max_s(p_540, v3)
  v3 = @simd.v128_bitselect(mn_541, mx_542, mask_merge2)
  let p_543 = @simd.v128_or_(@simd.i64x2_shl(v4, 32), @simd.i64x2_shr_u(v4, 32))
  let mn_544 = @simd.i32x4_min_s(p_543, v4)
  let mx_545 = @simd.i32x4_max_s(p_543, v4)
  v4 = @simd.v128_bitselect(mn_544, mx_545, mask_merge2)
  let p_546 = @simd.v128_or_(@simd.i64x2_shl(v5, 32), @simd.i64x2_shr_u(v5, 32))
  let mn_547 = @simd.i32x4_min_s(p_546, v5)
  let mx_548 = @simd.i32x4_max_s(p_546, v5)
  v5 = @simd.v128_bitselect(mn_547, mx_548, mask_merge2)
  let p_549 = @simd.v128_or_(@simd.i64x2_shl(v6, 32), @simd.i64x2_shr_u(v6, 32))
  let mn_550 = @simd.i32x4_min_s(p_549, v6)
  let mx_551 = @simd.i32x4_max_s(p_549, v6)
  v6 = @simd.v128_bitselect(mn_550, mx_551, mask_merge2)
  let p_552 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  let mn_553 = @simd.i32x4_min_s(p_552, v7)
  let mx_554 = @simd.i32x4_max_s(p_552, v7)
  v7 = @simd.v128_bitselect(mn_553, mx_554, mask_merge2)
  let p_555 = @simd.v128_or_(@simd.i64x2_shl(v8, 32), @simd.i64x2_shr_u(v8, 32))
  let mn_556 = @simd.i32x4_min_s(p_555, v8)
  let mx_557 = @simd.i32x4_max_s(p_555, v8)
  v8 = @simd.v128_bitselect(mn_556, mx_557, mask_merge2)
  let p_558 = @simd.v128_or_(@simd.i64x2_shl(v9, 32), @simd.i64x2_shr_u(v9, 32))
  let mn_559 = @simd.i32x4_min_s(p_558, v9)
  let mx_560 = @simd.i32x4_max_s(p_558, v9)
  v9 = @simd.v128_bitselect(mn_559, mx_560, mask_merge2)
  let p_561 = @simd.v128_or_(
    @simd.i64x2_shl(v10, 32),
    @simd.i64x2_shr_u(v10, 32),
  )
  let mn_562 = @simd.i32x4_min_s(p_561, v10)
  let mx_563 = @simd.i32x4_max_s(p_561, v10)
  v10 = @simd.v128_bitselect(mn_562, mx_563, mask_merge2)
  let p_564 = @simd.v128_or_(
    @simd.i64x2_shl(v11, 32),
    @simd.i64x2_shr_u(v11, 32),
  )
  let mn_565 = @simd.i32x4_min_s(p_564, v11)
  let mx_566 = @simd.i32x4_max_s(p_564, v11)
  v11 = @simd.v128_bitselect(mn_565, mx_566, mask_merge2)
  let p_567 = @simd.v128_or_(
    @simd.i64x2_shl(v12, 32),
    @simd.i64x2_shr_u(v12, 32),
  )
  let mn_568 = @simd.i32x4_min_s(p_567, v12)
  let mx_569 = @simd.i32x4_max_s(p_567, v12)
  v12 = @simd.v128_bitselect(mn_568, mx_569, mask_merge2)
  let p_570 = @simd.v128_or_(
    @simd.i64x2_shl(v13, 32),
    @simd.i64x2_shr_u(v13, 32),
  )
  let mn_571 = @simd.i32x4_min_s(p_570, v13)
  let mx_572 = @simd.i32x4_max_s(p_570, v13)
  v13 = @simd.v128_bitselect(mn_571, mx_572, mask_merge2)
  let p_573 = @simd.v128_or_(
    @simd.i64x2_shl(v14, 32),
    @simd.i64x2_shr_u(v14, 32),
  )
  let mn_574 = @simd.i32x4_min_s(p_573, v14)
  let mx_575 = @simd.i32x4_max_s(p_573, v14)
  v14 = @simd.v128_bitselect(mn_574, mx_575, mask_merge2)
  let p_576 = @simd.v128_or_(
    @simd.i64x2_shl(v15, 32),
    @simd.i64x2_shr_u(v15, 32),
  )
  let mn_577 = @simd.i32x4_min_s(p_576, v15)
  let mx_578 = @simd.i32x4_max_s(p_576, v15)
  v15 = @simd.v128_bitselect(mn_577, mx_578, mask_merge2)
  let p_579 = @simd.v128_or_(
    @simd.i64x2_shl(v16, 32),
    @simd.i64x2_shr_u(v16, 32),
  )
  let mn_580 = @simd.i32x4_min_s(p_579, v16)
  let mx_581 = @simd.i32x4_max_s(p_579, v16)
  v16 = @simd.v128_bitselect(mn_580, mx_581, mask_merge2)
  let p_582 = @simd.v128_or_(
    @simd.i64x2_shl(v17, 32),
    @simd.i64x2_shr_u(v17, 32),
  )
  let mn_583 = @simd.i32x4_min_s(p_582, v17)
  let mx_584 = @simd.i32x4_max_s(p_582, v17)
  v17 = @simd.v128_bitselect(mn_583, mx_584, mask_merge2)
  let p_585 = @simd.v128_or_(
    @simd.i64x2_shl(v18, 32),
    @simd.i64x2_shr_u(v18, 32),
  )
  let mn_586 = @simd.i32x4_min_s(p_585, v18)
  let mx_587 = @simd.i32x4_max_s(p_585, v18)
  v18 = @simd.v128_bitselect(mn_586, mx_587, mask_merge2)
  let p_588 = @simd.v128_or_(
    @simd.i64x2_shl(v19, 32),
    @simd.i64x2_shr_u(v19, 32),
  )
  let mn_589 = @simd.i32x4_min_s(p_588, v19)
  let mx_590 = @simd.i32x4_max_s(p_588, v19)
  v19 = @simd.v128_bitselect(mn_589, mx_590, mask_merge2)
  let p_591 = @simd.v128_or_(
    @simd.i64x2_shl(v20, 32),
    @simd.i64x2_shr_u(v20, 32),
  )
  let mn_592 = @simd.i32x4_min_s(p_591, v20)
  let mx_593 = @simd.i32x4_max_s(p_591, v20)
  v20 = @simd.v128_bitselect(mn_592, mx_593, mask_merge2)
  let p_594 = @simd.v128_or_(
    @simd.i64x2_shl(v21, 32),
    @simd.i64x2_shr_u(v21, 32),
  )
  let mn_595 = @simd.i32x4_min_s(p_594, v21)
  let mx_596 = @simd.i32x4_max_s(p_594, v21)
  v21 = @simd.v128_bitselect(mn_595, mx_596, mask_merge2)
  let p_597 = @simd.v128_or_(
    @simd.i64x2_shl(v22, 32),
    @simd.i64x2_shr_u(v22, 32),
  )
  let mn_598 = @simd.i32x4_min_s(p_597, v22)
  let mx_599 = @simd.i32x4_max_s(p_597, v22)
  v22 = @simd.v128_bitselect(mn_598, mx_599, mask_merge2)
  let p_600 = @simd.v128_or_(
    @simd.i64x2_shl(v23, 32),
    @simd.i64x2_shr_u(v23, 32),
  )
  let mn_601 = @simd.i32x4_min_s(p_600, v23)
  let mx_602 = @simd.i32x4_max_s(p_600, v23)
  v23 = @simd.v128_bitselect(mn_601, mx_602, mask_merge2)
  let p_603 = @simd.v128_or_(
    @simd.i64x2_shl(v24, 32),
    @simd.i64x2_shr_u(v24, 32),
  )
  let mn_604 = @simd.i32x4_min_s(p_603, v24)
  let mx_605 = @simd.i32x4_max_s(p_603, v24)
  v24 = @simd.v128_bitselect(mn_604, mx_605, mask_merge2)
  let p_606 = @simd.v128_or_(
    @simd.i64x2_shl(v25, 32),
    @simd.i64x2_shr_u(v25, 32),
  )
  let mn_607 = @simd.i32x4_min_s(p_606, v25)
  let mx_608 = @simd.i32x4_max_s(p_606, v25)
  v25 = @simd.v128_bitselect(mn_607, mx_608, mask_merge2)
  let p_609 = @simd.v128_or_(
    @simd.i64x2_shl(v26, 32),
    @simd.i64x2_shr_u(v26, 32),
  )
  let mn_610 = @simd.i32x4_min_s(p_609, v26)
  let mx_611 = @simd.i32x4_max_s(p_609, v26)
  v26 = @simd.v128_bitselect(mn_610, mx_611, mask_merge2)
  let p_612 = @simd.v128_or_(
    @simd.i64x2_shl(v27, 32),
    @simd.i64x2_shr_u(v27, 32),
  )
  let mn_613 = @simd.i32x4_min_s(p_612, v27)
  let mx_614 = @simd.i32x4_max_s(p_612, v27)
  v27 = @simd.v128_bitselect(mn_613, mx_614, mask_merge2)
  let p_615 = @simd.v128_or_(
    @simd.i64x2_shl(v28, 32),
    @simd.i64x2_shr_u(v28, 32),
  )
  let mn_616 = @simd.i32x4_min_s(p_615, v28)
  let mx_617 = @simd.i32x4_max_s(p_615, v28)
  v28 = @simd.v128_bitselect(mn_616, mx_617, mask_merge2)
  let p_618 = @simd.v128_or_(
    @simd.i64x2_shl(v29, 32),
    @simd.i64x2_shr_u(v29, 32),
  )
  let mn_619 = @simd.i32x4_min_s(p_618, v29)
  let mx_620 = @simd.i32x4_max_s(p_618, v29)
  v29 = @simd.v128_bitselect(mn_619, mx_620, mask_merge2)
  let p_621 = @simd.v128_or_(
    @simd.i64x2_shl(v30, 32),
    @simd.i64x2_shr_u(v30, 32),
  )
  let mn_622 = @simd.i32x4_min_s(p_621, v30)
  let mx_623 = @simd.i32x4_max_s(p_621, v30)
  v30 = @simd.v128_bitselect(mn_622, mx_623, mask_merge2)
  let p_624 = @simd.v128_or_(
    @simd.i64x2_shl(v31, 32),
    @simd.i64x2_shr_u(v31, 32),
  )
  let mn_625 = @simd.i32x4_min_s(p_624, v31)
  let mx_626 = @simd.i32x4_max_s(p_624, v31)
  v31 = @simd.v128_bitselect(mn_625, mx_626, mask_merge2)
  let p_16 = v128_from_u64(
    (v128_high_u64(v16) >> 32) | (v128_high_u64(v16) << 32),
    (v128_low_u64(v16) >> 32) | (v128_low_u64(v16) << 32),
  )
  v16 = p_16
  let p_17 = v128_from_u64(
    (v128_high_u64(v17) >> 32) | (v128_high_u64(v17) << 32),
    (v128_low_u64(v17) >> 32) | (v128_low_u64(v17) << 32),
  )
  v17 = p_17
  let p_18 = v128_from_u64(
    (v128_high_u64(v18) >> 32) | (v128_high_u64(v18) << 32),
    (v128_low_u64(v18) >> 32) | (v128_low_u64(v18) << 32),
  )
  v18 = p_18
  let p_19 = v128_from_u64(
    (v128_high_u64(v19) >> 32) | (v128_high_u64(v19) << 32),
    (v128_low_u64(v19) >> 32) | (v128_low_u64(v19) << 32),
  )
  v19 = p_19
  let p_20 = v128_from_u64(
    (v128_high_u64(v20) >> 32) | (v128_high_u64(v20) << 32),
    (v128_low_u64(v20) >> 32) | (v128_low_u64(v20) << 32),
  )
  v20 = p_20
  let p_21 = v128_from_u64(
    (v128_high_u64(v21) >> 32) | (v128_high_u64(v21) << 32),
    (v128_low_u64(v21) >> 32) | (v128_low_u64(v21) << 32),
  )
  v21 = p_21
  let p_22 = v128_from_u64(
    (v128_high_u64(v22) >> 32) | (v128_high_u64(v22) << 32),
    (v128_low_u64(v22) >> 32) | (v128_low_u64(v22) << 32),
  )
  v22 = p_22
  let p_23 = v128_from_u64(
    (v128_high_u64(v23) >> 32) | (v128_high_u64(v23) << 32),
    (v128_low_u64(v23) >> 32) | (v128_low_u64(v23) << 32),
  )
  v23 = p_23
  let p_24 = v128_from_u64(
    (v128_high_u64(v24) >> 32) | (v128_high_u64(v24) << 32),
    (v128_low_u64(v24) >> 32) | (v128_low_u64(v24) << 32),
  )
  v24 = p_24
  let p_25 = v128_from_u64(
    (v128_high_u64(v25) >> 32) | (v128_high_u64(v25) << 32),
    (v128_low_u64(v25) >> 32) | (v128_low_u64(v25) << 32),
  )
  v25 = p_25
  let p_26 = v128_from_u64(
    (v128_high_u64(v26) >> 32) | (v128_high_u64(v26) << 32),
    (v128_low_u64(v26) >> 32) | (v128_low_u64(v26) << 32),
  )
  v26 = p_26
  let p_27 = v128_from_u64(
    (v128_high_u64(v27) >> 32) | (v128_high_u64(v27) << 32),
    (v128_low_u64(v27) >> 32) | (v128_low_u64(v27) << 32),
  )
  v27 = p_27
  let p_28 = v128_from_u64(
    (v128_high_u64(v28) >> 32) | (v128_high_u64(v28) << 32),
    (v128_low_u64(v28) >> 32) | (v128_low_u64(v28) << 32),
  )
  v28 = p_28
  let p_29 = v128_from_u64(
    (v128_high_u64(v29) >> 32) | (v128_high_u64(v29) << 32),
    (v128_low_u64(v29) >> 32) | (v128_low_u64(v29) << 32),
  )
  v29 = p_29
  let p_30 = v128_from_u64(
    (v128_high_u64(v30) >> 32) | (v128_high_u64(v30) << 32),
    (v128_low_u64(v30) >> 32) | (v128_low_u64(v30) << 32),
  )
  v30 = p_30
  let p_31 = v128_from_u64(
    (v128_high_u64(v31) >> 32) | (v128_high_u64(v31) << 32),
    (v128_low_u64(v31) >> 32) | (v128_low_u64(v31) << 32),
  )
  v31 = p_31
  let lo_627 = @simd.i32x4_min_s(v0, v31)
  let hi_628 = @simd.i32x4_max_s(v0, v31)
  v0 = lo_627
  v31 = hi_628
  let lo_629 = @simd.i32x4_min_s(v1, v30)
  let hi_630 = @simd.i32x4_max_s(v1, v30)
  v1 = lo_629
  v30 = hi_630
  let lo_631 = @simd.i32x4_min_s(v2, v29)
  let hi_632 = @simd.i32x4_max_s(v2, v29)
  v2 = lo_631
  v29 = hi_632
  let lo_633 = @simd.i32x4_min_s(v3, v28)
  let hi_634 = @simd.i32x4_max_s(v3, v28)
  v3 = lo_633
  v28 = hi_634
  let lo_635 = @simd.i32x4_min_s(v4, v27)
  let hi_636 = @simd.i32x4_max_s(v4, v27)
  v4 = lo_635
  v27 = hi_636
  let lo_637 = @simd.i32x4_min_s(v5, v26)
  let hi_638 = @simd.i32x4_max_s(v5, v26)
  v5 = lo_637
  v26 = hi_638
  let lo_639 = @simd.i32x4_min_s(v6, v25)
  let hi_640 = @simd.i32x4_max_s(v6, v25)
  v6 = lo_639
  v25 = hi_640
  let lo_641 = @simd.i32x4_min_s(v7, v24)
  let hi_642 = @simd.i32x4_max_s(v7, v24)
  v7 = lo_641
  v24 = hi_642
  let lo_643 = @simd.i32x4_min_s(v8, v23)
  let hi_644 = @simd.i32x4_max_s(v8, v23)
  v8 = lo_643
  v23 = hi_644
  let lo_645 = @simd.i32x4_min_s(v9, v22)
  let hi_646 = @simd.i32x4_max_s(v9, v22)
  v9 = lo_645
  v22 = hi_646
  let lo_647 = @simd.i32x4_min_s(v10, v21)
  let hi_648 = @simd.i32x4_max_s(v10, v21)
  v10 = lo_647
  v21 = hi_648
  let lo_649 = @simd.i32x4_min_s(v11, v20)
  let hi_650 = @simd.i32x4_max_s(v11, v20)
  v11 = lo_649
  v20 = hi_650
  let lo_651 = @simd.i32x4_min_s(v12, v19)
  let hi_652 = @simd.i32x4_max_s(v12, v19)
  v12 = lo_651
  v19 = hi_652
  let lo_653 = @simd.i32x4_min_s(v13, v18)
  let hi_654 = @simd.i32x4_max_s(v13, v18)
  v13 = lo_653
  v18 = hi_654
  let lo_655 = @simd.i32x4_min_s(v14, v17)
  let hi_656 = @simd.i32x4_max_s(v14, v17)
  v14 = lo_655
  v17 = hi_656
  let lo_657 = @simd.i32x4_min_s(v15, v16)
  let hi_658 = @simd.i32x4_max_s(v15, v16)
  v15 = lo_657
  v16 = hi_658
  let p_8 = v128_from_u64(
    (v128_high_u64(v8) >> 32) | (v128_high_u64(v8) << 32),
    (v128_low_u64(v8) >> 32) | (v128_low_u64(v8) << 32),
  )
  v8 = p_8
  let p_9 = v128_from_u64(
    (v128_high_u64(v9) >> 32) | (v128_high_u64(v9) << 32),
    (v128_low_u64(v9) >> 32) | (v128_low_u64(v9) << 32),
  )
  v9 = p_9
  let p_10 = v128_from_u64(
    (v128_high_u64(v10) >> 32) | (v128_high_u64(v10) << 32),
    (v128_low_u64(v10) >> 32) | (v128_low_u64(v10) << 32),
  )
  v10 = p_10
  let p_11 = v128_from_u64(
    (v128_high_u64(v11) >> 32) | (v128_high_u64(v11) << 32),
    (v128_low_u64(v11) >> 32) | (v128_low_u64(v11) << 32),
  )
  v11 = p_11
  let p_12 = v128_from_u64(
    (v128_high_u64(v12) >> 32) | (v128_high_u64(v12) << 32),
    (v128_low_u64(v12) >> 32) | (v128_low_u64(v12) << 32),
  )
  v12 = p_12
  let p_13 = v128_from_u64(
    (v128_high_u64(v13) >> 32) | (v128_high_u64(v13) << 32),
    (v128_low_u64(v13) >> 32) | (v128_low_u64(v13) << 32),
  )
  v13 = p_13
  let p_14 = v128_from_u64(
    (v128_high_u64(v14) >> 32) | (v128_high_u64(v14) << 32),
    (v128_low_u64(v14) >> 32) | (v128_low_u64(v14) << 32),
  )
  v14 = p_14
  let p_15 = v128_from_u64(
    (v128_high_u64(v15) >> 32) | (v128_high_u64(v15) << 32),
    (v128_low_u64(v15) >> 32) | (v128_low_u64(v15) << 32),
  )
  v15 = p_15
  let lo_659 = @simd.i32x4_min_s(v0, v15)
  let hi_660 = @simd.i32x4_max_s(v0, v15)
  v0 = lo_659
  v15 = hi_660
  let lo_661 = @simd.i32x4_min_s(v1, v14)
  let hi_662 = @simd.i32x4_max_s(v1, v14)
  v1 = lo_661
  v14 = hi_662
  let lo_663 = @simd.i32x4_min_s(v2, v13)
  let hi_664 = @simd.i32x4_max_s(v2, v13)
  v2 = lo_663
  v13 = hi_664
  let lo_665 = @simd.i32x4_min_s(v3, v12)
  let hi_666 = @simd.i32x4_max_s(v3, v12)
  v3 = lo_665
  v12 = hi_666
  let lo_667 = @simd.i32x4_min_s(v4, v11)
  let hi_668 = @simd.i32x4_max_s(v4, v11)
  v4 = lo_667
  v11 = hi_668
  let lo_669 = @simd.i32x4_min_s(v5, v10)
  let hi_670 = @simd.i32x4_max_s(v5, v10)
  v5 = lo_669
  v10 = hi_670
  let lo_671 = @simd.i32x4_min_s(v6, v9)
  let hi_672 = @simd.i32x4_max_s(v6, v9)
  v6 = lo_671
  v9 = hi_672
  let lo_673 = @simd.i32x4_min_s(v7, v8)
  let hi_674 = @simd.i32x4_max_s(v7, v8)
  v7 = lo_673
  v8 = hi_674
  let p_4 = v128_from_u64(
    (v128_high_u64(v4) >> 32) | (v128_high_u64(v4) << 32),
    (v128_low_u64(v4) >> 32) | (v128_low_u64(v4) << 32),
  )
  v4 = p_4
  let p_5 = v128_from_u64(
    (v128_high_u64(v5) >> 32) | (v128_high_u64(v5) << 32),
    (v128_low_u64(v5) >> 32) | (v128_low_u64(v5) << 32),
  )
  v5 = p_5
  let p_6 = v128_from_u64(
    (v128_high_u64(v6) >> 32) | (v128_high_u64(v6) << 32),
    (v128_low_u64(v6) >> 32) | (v128_low_u64(v6) << 32),
  )
  v6 = p_6
  let p_7 = v128_from_u64(
    (v128_high_u64(v7) >> 32) | (v128_high_u64(v7) << 32),
    (v128_low_u64(v7) >> 32) | (v128_low_u64(v7) << 32),
  )
  v7 = p_7
  let lo_675 = @simd.i32x4_min_s(v0, v7)
  let hi_676 = @simd.i32x4_max_s(v0, v7)
  v0 = lo_675
  v7 = hi_676
  let lo_677 = @simd.i32x4_min_s(v1, v6)
  let hi_678 = @simd.i32x4_max_s(v1, v6)
  v1 = lo_677
  v6 = hi_678
  let lo_679 = @simd.i32x4_min_s(v2, v5)
  let hi_680 = @simd.i32x4_max_s(v2, v5)
  v2 = lo_679
  v5 = hi_680
  let lo_681 = @simd.i32x4_min_s(v3, v4)
  let hi_682 = @simd.i32x4_max_s(v3, v4)
  v3 = lo_681
  v4 = hi_682
  let p_2 = v128_from_u64(
    (v128_high_u64(v2) >> 32) | (v128_high_u64(v2) << 32),
    (v128_low_u64(v2) >> 32) | (v128_low_u64(v2) << 32),
  )
  v2 = p_2
  let p_3 = v128_from_u64(
    (v128_high_u64(v3) >> 32) | (v128_high_u64(v3) << 32),
    (v128_low_u64(v3) >> 32) | (v128_low_u64(v3) << 32),
  )
  v3 = p_3
  let lo_683 = @simd.i32x4_min_s(v0, v3)
  let hi_684 = @simd.i32x4_max_s(v0, v3)
  v0 = lo_683
  v3 = hi_684
  let lo_685 = @simd.i32x4_min_s(v1, v2)
  let hi_686 = @simd.i32x4_max_s(v1, v2)
  v1 = lo_685
  v2 = hi_686
  let p_1 = v128_from_u64(
    (v128_high_u64(v1) >> 32) | (v128_high_u64(v1) << 32),
    (v128_low_u64(v1) >> 32) | (v128_low_u64(v1) << 32),
  )
  v1 = p_1
  let lo_687 = @simd.i32x4_min_s(v0, v1)
  let hi_688 = @simd.i32x4_max_s(v0, v1)
  v0 = lo_687
  v1 = hi_688
  let p_3 = v128_from_u64(
    (v128_high_u64(v3) >> 32) | (v128_high_u64(v3) << 32),
    (v128_low_u64(v3) >> 32) | (v128_low_u64(v3) << 32),
  )
  v3 = p_3
  let lo_689 = @simd.i32x4_min_s(v2, v3)
  let hi_690 = @simd.i32x4_max_s(v2, v3)
  v2 = lo_689
  v3 = hi_690
  let p_6 = v128_from_u64(
    (v128_high_u64(v6) >> 32) | (v128_high_u64(v6) << 32),
    (v128_low_u64(v6) >> 32) | (v128_low_u64(v6) << 32),
  )
  v6 = p_6
  let p_7 = v128_from_u64(
    (v128_high_u64(v7) >> 32) | (v128_high_u64(v7) << 32),
    (v128_low_u64(v7) >> 32) | (v128_low_u64(v7) << 32),
  )
  v7 = p_7
  let lo_691 = @simd.i32x4_min_s(v4, v7)
  let hi_692 = @simd.i32x4_max_s(v4, v7)
  v4 = lo_691
  v7 = hi_692
  let lo_693 = @simd.i32x4_min_s(v5, v6)
  let hi_694 = @simd.i32x4_max_s(v5, v6)
  v5 = lo_693
  v6 = hi_694
  let p_5 = v128_from_u64(
    (v128_high_u64(v5) >> 32) | (v128_high_u64(v5) << 32),
    (v128_low_u64(v5) >> 32) | (v128_low_u64(v5) << 32),
  )
  v5 = p_5
  let lo_695 = @simd.i32x4_min_s(v4, v5)
  let hi_696 = @simd.i32x4_max_s(v4, v5)
  v4 = lo_695
  v5 = hi_696
  let p_7 = v128_from_u64(
    (v128_high_u64(v7) >> 32) | (v128_high_u64(v7) << 32),
    (v128_low_u64(v7) >> 32) | (v128_low_u64(v7) << 32),
  )
  v7 = p_7
  let lo_697 = @simd.i32x4_min_s(v6, v7)
  let hi_698 = @simd.i32x4_max_s(v6, v7)
  v6 = lo_697
  v7 = hi_698
  let p_12 = v128_from_u64(
    (v128_high_u64(v12) >> 32) | (v128_high_u64(v12) << 32),
    (v128_low_u64(v12) >> 32) | (v128_low_u64(v12) << 32),
  )
  v12 = p_12
  let p_13 = v128_from_u64(
    (v128_high_u64(v13) >> 32) | (v128_high_u64(v13) << 32),
    (v128_low_u64(v13) >> 32) | (v128_low_u64(v13) << 32),
  )
  v13 = p_13
  let p_14 = v128_from_u64(
    (v128_high_u64(v14) >> 32) | (v128_high_u64(v14) << 32),
    (v128_low_u64(v14) >> 32) | (v128_low_u64(v14) << 32),
  )
  v14 = p_14
  let p_15 = v128_from_u64(
    (v128_high_u64(v15) >> 32) | (v128_high_u64(v15) << 32),
    (v128_low_u64(v15) >> 32) | (v128_low_u64(v15) << 32),
  )
  v15 = p_15
  let lo_699 = @simd.i32x4_min_s(v8, v15)
  let hi_700 = @simd.i32x4_max_s(v8, v15)
  v8 = lo_699
  v15 = hi_700
  let lo_701 = @simd.i32x4_min_s(v9, v14)
  let hi_702 = @simd.i32x4_max_s(v9, v14)
  v9 = lo_701
  v14 = hi_702
  let lo_703 = @simd.i32x4_min_s(v10, v13)
  let hi_704 = @simd.i32x4_max_s(v10, v13)
  v10 = lo_703
  v13 = hi_704
  let lo_705 = @simd.i32x4_min_s(v11, v12)
  let hi_706 = @simd.i32x4_max_s(v11, v12)
  v11 = lo_705
  v12 = hi_706
  let p_10 = v128_from_u64(
    (v128_high_u64(v10) >> 32) | (v128_high_u64(v10) << 32),
    (v128_low_u64(v10) >> 32) | (v128_low_u64(v10) << 32),
  )
  v10 = p_10
  let p_11 = v128_from_u64(
    (v128_high_u64(v11) >> 32) | (v128_high_u64(v11) << 32),
    (v128_low_u64(v11) >> 32) | (v128_low_u64(v11) << 32),
  )
  v11 = p_11
  let lo_707 = @simd.i32x4_min_s(v8, v11)
  let hi_708 = @simd.i32x4_max_s(v8, v11)
  v8 = lo_707
  v11 = hi_708
  let lo_709 = @simd.i32x4_min_s(v9, v10)
  let hi_710 = @simd.i32x4_max_s(v9, v10)
  v9 = lo_709
  v10 = hi_710
  let p_9 = v128_from_u64(
    (v128_high_u64(v9) >> 32) | (v128_high_u64(v9) << 32),
    (v128_low_u64(v9) >> 32) | (v128_low_u64(v9) << 32),
  )
  v9 = p_9
  let lo_711 = @simd.i32x4_min_s(v8, v9)
  let hi_712 = @simd.i32x4_max_s(v8, v9)
  v8 = lo_711
  v9 = hi_712
  let p_11 = v128_from_u64(
    (v128_high_u64(v11) >> 32) | (v128_high_u64(v11) << 32),
    (v128_low_u64(v11) >> 32) | (v128_low_u64(v11) << 32),
  )
  v11 = p_11
  let lo_713 = @simd.i32x4_min_s(v10, v11)
  let hi_714 = @simd.i32x4_max_s(v10, v11)
  v10 = lo_713
  v11 = hi_714
  let p_14 = v128_from_u64(
    (v128_high_u64(v14) >> 32) | (v128_high_u64(v14) << 32),
    (v128_low_u64(v14) >> 32) | (v128_low_u64(v14) << 32),
  )
  v14 = p_14
  let p_15 = v128_from_u64(
    (v128_high_u64(v15) >> 32) | (v128_high_u64(v15) << 32),
    (v128_low_u64(v15) >> 32) | (v128_low_u64(v15) << 32),
  )
  v15 = p_15
  let lo_715 = @simd.i32x4_min_s(v12, v15)
  let hi_716 = @simd.i32x4_max_s(v12, v15)
  v12 = lo_715
  v15 = hi_716
  let lo_717 = @simd.i32x4_min_s(v13, v14)
  let hi_718 = @simd.i32x4_max_s(v13, v14)
  v13 = lo_717
  v14 = hi_718
  let p_13 = v128_from_u64(
    (v128_high_u64(v13) >> 32) | (v128_high_u64(v13) << 32),
    (v128_low_u64(v13) >> 32) | (v128_low_u64(v13) << 32),
  )
  v13 = p_13
  let lo_719 = @simd.i32x4_min_s(v12, v13)
  let hi_720 = @simd.i32x4_max_s(v12, v13)
  v12 = lo_719
  v13 = hi_720
  let p_15 = v128_from_u64(
    (v128_high_u64(v15) >> 32) | (v128_high_u64(v15) << 32),
    (v128_low_u64(v15) >> 32) | (v128_low_u64(v15) << 32),
  )
  v15 = p_15
  let lo_721 = @simd.i32x4_min_s(v14, v15)
  let hi_722 = @simd.i32x4_max_s(v14, v15)
  v14 = lo_721
  v15 = hi_722
  let p_24 = v128_from_u64(
    (v128_high_u64(v24) >> 32) | (v128_high_u64(v24) << 32),
    (v128_low_u64(v24) >> 32) | (v128_low_u64(v24) << 32),
  )
  v24 = p_24
  let p_25 = v128_from_u64(
    (v128_high_u64(v25) >> 32) | (v128_high_u64(v25) << 32),
    (v128_low_u64(v25) >> 32) | (v128_low_u64(v25) << 32),
  )
  v25 = p_25
  let p_26 = v128_from_u64(
    (v128_high_u64(v26) >> 32) | (v128_high_u64(v26) << 32),
    (v128_low_u64(v26) >> 32) | (v128_low_u64(v26) << 32),
  )
  v26 = p_26
  let p_27 = v128_from_u64(
    (v128_high_u64(v27) >> 32) | (v128_high_u64(v27) << 32),
    (v128_low_u64(v27) >> 32) | (v128_low_u64(v27) << 32),
  )
  v27 = p_27
  let p_28 = v128_from_u64(
    (v128_high_u64(v28) >> 32) | (v128_high_u64(v28) << 32),
    (v128_low_u64(v28) >> 32) | (v128_low_u64(v28) << 32),
  )
  v28 = p_28
  let p_29 = v128_from_u64(
    (v128_high_u64(v29) >> 32) | (v128_high_u64(v29) << 32),
    (v128_low_u64(v29) >> 32) | (v128_low_u64(v29) << 32),
  )
  v29 = p_29
  let p_30 = v128_from_u64(
    (v128_high_u64(v30) >> 32) | (v128_high_u64(v30) << 32),
    (v128_low_u64(v30) >> 32) | (v128_low_u64(v30) << 32),
  )
  v30 = p_30
  let p_31 = v128_from_u64(
    (v128_high_u64(v31) >> 32) | (v128_high_u64(v31) << 32),
    (v128_low_u64(v31) >> 32) | (v128_low_u64(v31) << 32),
  )
  v31 = p_31
  let lo_723 = @simd.i32x4_min_s(v16, v31)
  let hi_724 = @simd.i32x4_max_s(v16, v31)
  v16 = lo_723
  v31 = hi_724
  let lo_725 = @simd.i32x4_min_s(v17, v30)
  let hi_726 = @simd.i32x4_max_s(v17, v30)
  v17 = lo_725
  v30 = hi_726
  let lo_727 = @simd.i32x4_min_s(v18, v29)
  let hi_728 = @simd.i32x4_max_s(v18, v29)
  v18 = lo_727
  v29 = hi_728
  let lo_729 = @simd.i32x4_min_s(v19, v28)
  let hi_730 = @simd.i32x4_max_s(v19, v28)
  v19 = lo_729
  v28 = hi_730
  let lo_731 = @simd.i32x4_min_s(v20, v27)
  let hi_732 = @simd.i32x4_max_s(v20, v27)
  v20 = lo_731
  v27 = hi_732
  let lo_733 = @simd.i32x4_min_s(v21, v26)
  let hi_734 = @simd.i32x4_max_s(v21, v26)
  v21 = lo_733
  v26 = hi_734
  let lo_735 = @simd.i32x4_min_s(v22, v25)
  let hi_736 = @simd.i32x4_max_s(v22, v25)
  v22 = lo_735
  v25 = hi_736
  let lo_737 = @simd.i32x4_min_s(v23, v24)
  let hi_738 = @simd.i32x4_max_s(v23, v24)
  v23 = lo_737
  v24 = hi_738
  let p_20 = v128_from_u64(
    (v128_high_u64(v20) >> 32) | (v128_high_u64(v20) << 32),
    (v128_low_u64(v20) >> 32) | (v128_low_u64(v20) << 32),
  )
  v20 = p_20
  let p_21 = v128_from_u64(
    (v128_high_u64(v21) >> 32) | (v128_high_u64(v21) << 32),
    (v128_low_u64(v21) >> 32) | (v128_low_u64(v21) << 32),
  )
  v21 = p_21
  let p_22 = v128_from_u64(
    (v128_high_u64(v22) >> 32) | (v128_high_u64(v22) << 32),
    (v128_low_u64(v22) >> 32) | (v128_low_u64(v22) << 32),
  )
  v22 = p_22
  let p_23 = v128_from_u64(
    (v128_high_u64(v23) >> 32) | (v128_high_u64(v23) << 32),
    (v128_low_u64(v23) >> 32) | (v128_low_u64(v23) << 32),
  )
  v23 = p_23
  let lo_739 = @simd.i32x4_min_s(v16, v23)
  let hi_740 = @simd.i32x4_max_s(v16, v23)
  v16 = lo_739
  v23 = hi_740
  let lo_741 = @simd.i32x4_min_s(v17, v22)
  let hi_742 = @simd.i32x4_max_s(v17, v22)
  v17 = lo_741
  v22 = hi_742
  let lo_743 = @simd.i32x4_min_s(v18, v21)
  let hi_744 = @simd.i32x4_max_s(v18, v21)
  v18 = lo_743
  v21 = hi_744
  let lo_745 = @simd.i32x4_min_s(v19, v20)
  let hi_746 = @simd.i32x4_max_s(v19, v20)
  v19 = lo_745
  v20 = hi_746
  let p_18 = v128_from_u64(
    (v128_high_u64(v18) >> 32) | (v128_high_u64(v18) << 32),
    (v128_low_u64(v18) >> 32) | (v128_low_u64(v18) << 32),
  )
  v18 = p_18
  let p_19 = v128_from_u64(
    (v128_high_u64(v19) >> 32) | (v128_high_u64(v19) << 32),
    (v128_low_u64(v19) >> 32) | (v128_low_u64(v19) << 32),
  )
  v19 = p_19
  let lo_747 = @simd.i32x4_min_s(v16, v19)
  let hi_748 = @simd.i32x4_max_s(v16, v19)
  v16 = lo_747
  v19 = hi_748
  let lo_749 = @simd.i32x4_min_s(v17, v18)
  let hi_750 = @simd.i32x4_max_s(v17, v18)
  v17 = lo_749
  v18 = hi_750
  let p_17 = v128_from_u64(
    (v128_high_u64(v17) >> 32) | (v128_high_u64(v17) << 32),
    (v128_low_u64(v17) >> 32) | (v128_low_u64(v17) << 32),
  )
  v17 = p_17
  let lo_751 = @simd.i32x4_min_s(v16, v17)
  let hi_752 = @simd.i32x4_max_s(v16, v17)
  v16 = lo_751
  v17 = hi_752
  let p_19 = v128_from_u64(
    (v128_high_u64(v19) >> 32) | (v128_high_u64(v19) << 32),
    (v128_low_u64(v19) >> 32) | (v128_low_u64(v19) << 32),
  )
  v19 = p_19
  let lo_753 = @simd.i32x4_min_s(v18, v19)
  let hi_754 = @simd.i32x4_max_s(v18, v19)
  v18 = lo_753
  v19 = hi_754
  let p_22 = v128_from_u64(
    (v128_high_u64(v22) >> 32) | (v128_high_u64(v22) << 32),
    (v128_low_u64(v22) >> 32) | (v128_low_u64(v22) << 32),
  )
  v22 = p_22
  let p_23 = v128_from_u64(
    (v128_high_u64(v23) >> 32) | (v128_high_u64(v23) << 32),
    (v128_low_u64(v23) >> 32) | (v128_low_u64(v23) << 32),
  )
  v23 = p_23
  let lo_755 = @simd.i32x4_min_s(v20, v23)
  let hi_756 = @simd.i32x4_max_s(v20, v23)
  v20 = lo_755
  v23 = hi_756
  let lo_757 = @simd.i32x4_min_s(v21, v22)
  let hi_758 = @simd.i32x4_max_s(v21, v22)
  v21 = lo_757
  v22 = hi_758
  let p_21 = v128_from_u64(
    (v128_high_u64(v21) >> 32) | (v128_high_u64(v21) << 32),
    (v128_low_u64(v21) >> 32) | (v128_low_u64(v21) << 32),
  )
  v21 = p_21
  let lo_759 = @simd.i32x4_min_s(v20, v21)
  let hi_760 = @simd.i32x4_max_s(v20, v21)
  v20 = lo_759
  v21 = hi_760
  let p_23 = v128_from_u64(
    (v128_high_u64(v23) >> 32) | (v128_high_u64(v23) << 32),
    (v128_low_u64(v23) >> 32) | (v128_low_u64(v23) << 32),
  )
  v23 = p_23
  let lo_761 = @simd.i32x4_min_s(v22, v23)
  let hi_762 = @simd.i32x4_max_s(v22, v23)
  v22 = lo_761
  v23 = hi_762
  let p_28 = v128_from_u64(
    (v128_high_u64(v28) >> 32) | (v128_high_u64(v28) << 32),
    (v128_low_u64(v28) >> 32) | (v128_low_u64(v28) << 32),
  )
  v28 = p_28
  let p_29 = v128_from_u64(
    (v128_high_u64(v29) >> 32) | (v128_high_u64(v29) << 32),
    (v128_low_u64(v29) >> 32) | (v128_low_u64(v29) << 32),
  )
  v29 = p_29
  let p_30 = v128_from_u64(
    (v128_high_u64(v30) >> 32) | (v128_high_u64(v30) << 32),
    (v128_low_u64(v30) >> 32) | (v128_low_u64(v30) << 32),
  )
  v30 = p_30
  let p_31 = v128_from_u64(
    (v128_high_u64(v31) >> 32) | (v128_high_u64(v31) << 32),
    (v128_low_u64(v31) >> 32) | (v128_low_u64(v31) << 32),
  )
  v31 = p_31
  let lo_763 = @simd.i32x4_min_s(v24, v31)
  let hi_764 = @simd.i32x4_max_s(v24, v31)
  v24 = lo_763
  v31 = hi_764
  let lo_765 = @simd.i32x4_min_s(v25, v30)
  let hi_766 = @simd.i32x4_max_s(v25, v30)
  v25 = lo_765
  v30 = hi_766
  let lo_767 = @simd.i32x4_min_s(v26, v29)
  let hi_768 = @simd.i32x4_max_s(v26, v29)
  v26 = lo_767
  v29 = hi_768
  let lo_769 = @simd.i32x4_min_s(v27, v28)
  let hi_770 = @simd.i32x4_max_s(v27, v28)
  v27 = lo_769
  v28 = hi_770
  let p_26 = v128_from_u64(
    (v128_high_u64(v26) >> 32) | (v128_high_u64(v26) << 32),
    (v128_low_u64(v26) >> 32) | (v128_low_u64(v26) << 32),
  )
  v26 = p_26
  let p_27 = v128_from_u64(
    (v128_high_u64(v27) >> 32) | (v128_high_u64(v27) << 32),
    (v128_low_u64(v27) >> 32) | (v128_low_u64(v27) << 32),
  )
  v27 = p_27
  let lo_771 = @simd.i32x4_min_s(v24, v27)
  let hi_772 = @simd.i32x4_max_s(v24, v27)
  v24 = lo_771
  v27 = hi_772
  let lo_773 = @simd.i32x4_min_s(v25, v26)
  let hi_774 = @simd.i32x4_max_s(v25, v26)
  v25 = lo_773
  v26 = hi_774
  let p_25 = v128_from_u64(
    (v128_high_u64(v25) >> 32) | (v128_high_u64(v25) << 32),
    (v128_low_u64(v25) >> 32) | (v128_low_u64(v25) << 32),
  )
  v25 = p_25
  let lo_775 = @simd.i32x4_min_s(v24, v25)
  let hi_776 = @simd.i32x4_max_s(v24, v25)
  v24 = lo_775
  v25 = hi_776
  let p_27 = v128_from_u64(
    (v128_high_u64(v27) >> 32) | (v128_high_u64(v27) << 32),
    (v128_low_u64(v27) >> 32) | (v128_low_u64(v27) << 32),
  )
  v27 = p_27
  let lo_777 = @simd.i32x4_min_s(v26, v27)
  let hi_778 = @simd.i32x4_max_s(v26, v27)
  v26 = lo_777
  v27 = hi_778
  let p_30 = v128_from_u64(
    (v128_high_u64(v30) >> 32) | (v128_high_u64(v30) << 32),
    (v128_low_u64(v30) >> 32) | (v128_low_u64(v30) << 32),
  )
  v30 = p_30
  let p_31 = v128_from_u64(
    (v128_high_u64(v31) >> 32) | (v128_high_u64(v31) << 32),
    (v128_low_u64(v31) >> 32) | (v128_low_u64(v31) << 32),
  )
  v31 = p_31
  let lo_779 = @simd.i32x4_min_s(v28, v31)
  let hi_780 = @simd.i32x4_max_s(v28, v31)
  v28 = lo_779
  v31 = hi_780
  let lo_781 = @simd.i32x4_min_s(v29, v30)
  let hi_782 = @simd.i32x4_max_s(v29, v30)
  v29 = lo_781
  v30 = hi_782
  let p_29 = v128_from_u64(
    (v128_high_u64(v29) >> 32) | (v128_high_u64(v29) << 32),
    (v128_low_u64(v29) >> 32) | (v128_low_u64(v29) << 32),
  )
  v29 = p_29
  let lo_783 = @simd.i32x4_min_s(v28, v29)
  let hi_784 = @simd.i32x4_max_s(v28, v29)
  v28 = lo_783
  v29 = hi_784
  let p_31 = v128_from_u64(
    (v128_high_u64(v31) >> 32) | (v128_high_u64(v31) << 32),
    (v128_low_u64(v31) >> 32) | (v128_low_u64(v31) << 32),
  )
  v31 = p_31
  let lo_785 = @simd.i32x4_min_s(v30, v31)
  let hi_786 = @simd.i32x4_max_s(v30, v31)
  v30 = lo_785
  v31 = hi_786
  let p_787 = v128_from_u64(
    (v128_high_u64(v0) >> 32) | (v128_high_u64(v0) << 32),
    (v128_low_u64(v0) >> 32) | (v128_low_u64(v0) << 32),
  )
  let mn_788 = @simd.i32x4_min_s(p_787, v0)
  let mx_789 = @simd.i32x4_max_s(p_787, v0)
  v0 = @simd.v128_bitselect(mn_788, mx_789, mask_merge4)
  let p_790 = v128_from_u64(
    (v128_high_u64(v1) >> 32) | (v128_high_u64(v1) << 32),
    (v128_low_u64(v1) >> 32) | (v128_low_u64(v1) << 32),
  )
  let mn_791 = @simd.i32x4_min_s(p_790, v1)
  let mx_792 = @simd.i32x4_max_s(p_790, v1)
  v1 = @simd.v128_bitselect(mn_791, mx_792, mask_merge4)
  let p_793 = v128_from_u64(
    (v128_high_u64(v2) >> 32) | (v128_high_u64(v2) << 32),
    (v128_low_u64(v2) >> 32) | (v128_low_u64(v2) << 32),
  )
  let mn_794 = @simd.i32x4_min_s(p_793, v2)
  let mx_795 = @simd.i32x4_max_s(p_793, v2)
  v2 = @simd.v128_bitselect(mn_794, mx_795, mask_merge4)
  let p_796 = v128_from_u64(
    (v128_high_u64(v3) >> 32) | (v128_high_u64(v3) << 32),
    (v128_low_u64(v3) >> 32) | (v128_low_u64(v3) << 32),
  )
  let mn_797 = @simd.i32x4_min_s(p_796, v3)
  let mx_798 = @simd.i32x4_max_s(p_796, v3)
  v3 = @simd.v128_bitselect(mn_797, mx_798, mask_merge4)
  let p_799 = v128_from_u64(
    (v128_high_u64(v4) >> 32) | (v128_high_u64(v4) << 32),
    (v128_low_u64(v4) >> 32) | (v128_low_u64(v4) << 32),
  )
  let mn_800 = @simd.i32x4_min_s(p_799, v4)
  let mx_801 = @simd.i32x4_max_s(p_799, v4)
  v4 = @simd.v128_bitselect(mn_800, mx_801, mask_merge4)
  let p_802 = v128_from_u64(
    (v128_high_u64(v5) >> 32) | (v128_high_u64(v5) << 32),
    (v128_low_u64(v5) >> 32) | (v128_low_u64(v5) << 32),
  )
  let mn_803 = @simd.i32x4_min_s(p_802, v5)
  let mx_804 = @simd.i32x4_max_s(p_802, v5)
  v5 = @simd.v128_bitselect(mn_803, mx_804, mask_merge4)
  let p_805 = v128_from_u64(
    (v128_high_u64(v6) >> 32) | (v128_high_u64(v6) << 32),
    (v128_low_u64(v6) >> 32) | (v128_low_u64(v6) << 32),
  )
  let mn_806 = @simd.i32x4_min_s(p_805, v6)
  let mx_807 = @simd.i32x4_max_s(p_805, v6)
  v6 = @simd.v128_bitselect(mn_806, mx_807, mask_merge4)
  let p_808 = v128_from_u64(
    (v128_high_u64(v7) >> 32) | (v128_high_u64(v7) << 32),
    (v128_low_u64(v7) >> 32) | (v128_low_u64(v7) << 32),
  )
  let mn_809 = @simd.i32x4_min_s(p_808, v7)
  let mx_810 = @simd.i32x4_max_s(p_808, v7)
  v7 = @simd.v128_bitselect(mn_809, mx_810, mask_merge4)
  let p_811 = v128_from_u64(
    (v128_high_u64(v8) >> 32) | (v128_high_u64(v8) << 32),
    (v128_low_u64(v8) >> 32) | (v128_low_u64(v8) << 32),
  )
  let mn_812 = @simd.i32x4_min_s(p_811, v8)
  let mx_813 = @simd.i32x4_max_s(p_811, v8)
  v8 = @simd.v128_bitselect(mn_812, mx_813, mask_merge4)
  let p_814 = v128_from_u64(
    (v128_high_u64(v9) >> 32) | (v128_high_u64(v9) << 32),
    (v128_low_u64(v9) >> 32) | (v128_low_u64(v9) << 32),
  )
  let mn_815 = @simd.i32x4_min_s(p_814, v9)
  let mx_816 = @simd.i32x4_max_s(p_814, v9)
  v9 = @simd.v128_bitselect(mn_815, mx_816, mask_merge4)
  let p_817 = v128_from_u64(
    (v128_high_u64(v10) >> 32) | (v128_high_u64(v10) << 32),
    (v128_low_u64(v10) >> 32) | (v128_low_u64(v10) << 32),
  )
  let mn_818 = @simd.i32x4_min_s(p_817, v10)
  let mx_819 = @simd.i32x4_max_s(p_817, v10)
  v10 = @simd.v128_bitselect(mn_818, mx_819, mask_merge4)
  let p_820 = v128_from_u64(
    (v128_high_u64(v11) >> 32) | (v128_high_u64(v11) << 32),
    (v128_low_u64(v11) >> 32) | (v128_low_u64(v11) << 32),
  )
  let mn_821 = @simd.i32x4_min_s(p_820, v11)
  let mx_822 = @simd.i32x4_max_s(p_820, v11)
  v11 = @simd.v128_bitselect(mn_821, mx_822, mask_merge4)
  let p_823 = v128_from_u64(
    (v128_high_u64(v12) >> 32) | (v128_high_u64(v12) << 32),
    (v128_low_u64(v12) >> 32) | (v128_low_u64(v12) << 32),
  )
  let mn_824 = @simd.i32x4_min_s(p_823, v12)
  let mx_825 = @simd.i32x4_max_s(p_823, v12)
  v12 = @simd.v128_bitselect(mn_824, mx_825, mask_merge4)
  let p_826 = v128_from_u64(
    (v128_high_u64(v13) >> 32) | (v128_high_u64(v13) << 32),
    (v128_low_u64(v13) >> 32) | (v128_low_u64(v13) << 32),
  )
  let mn_827 = @simd.i32x4_min_s(p_826, v13)
  let mx_828 = @simd.i32x4_max_s(p_826, v13)
  v13 = @simd.v128_bitselect(mn_827, mx_828, mask_merge4)
  let p_829 = v128_from_u64(
    (v128_high_u64(v14) >> 32) | (v128_high_u64(v14) << 32),
    (v128_low_u64(v14) >> 32) | (v128_low_u64(v14) << 32),
  )
  let mn_830 = @simd.i32x4_min_s(p_829, v14)
  let mx_831 = @simd.i32x4_max_s(p_829, v14)
  v14 = @simd.v128_bitselect(mn_830, mx_831, mask_merge4)
  let p_832 = v128_from_u64(
    (v128_high_u64(v15) >> 32) | (v128_high_u64(v15) << 32),
    (v128_low_u64(v15) >> 32) | (v128_low_u64(v15) << 32),
  )
  let mn_833 = @simd.i32x4_min_s(p_832, v15)
  let mx_834 = @simd.i32x4_max_s(p_832, v15)
  v15 = @simd.v128_bitselect(mn_833, mx_834, mask_merge4)
  let p_835 = v128_from_u64(
    (v128_high_u64(v16) >> 32) | (v128_high_u64(v16) << 32),
    (v128_low_u64(v16) >> 32) | (v128_low_u64(v16) << 32),
  )
  let mn_836 = @simd.i32x4_min_s(p_835, v16)
  let mx_837 = @simd.i32x4_max_s(p_835, v16)
  v16 = @simd.v128_bitselect(mn_836, mx_837, mask_merge4)
  let p_838 = v128_from_u64(
    (v128_high_u64(v17) >> 32) | (v128_high_u64(v17) << 32),
    (v128_low_u64(v17) >> 32) | (v128_low_u64(v17) << 32),
  )
  let mn_839 = @simd.i32x4_min_s(p_838, v17)
  let mx_840 = @simd.i32x4_max_s(p_838, v17)
  v17 = @simd.v128_bitselect(mn_839, mx_840, mask_merge4)
  let p_841 = v128_from_u64(
    (v128_high_u64(v18) >> 32) | (v128_high_u64(v18) << 32),
    (v128_low_u64(v18) >> 32) | (v128_low_u64(v18) << 32),
  )
  let mn_842 = @simd.i32x4_min_s(p_841, v18)
  let mx_843 = @simd.i32x4_max_s(p_841, v18)
  v18 = @simd.v128_bitselect(mn_842, mx_843, mask_merge4)
  let p_844 = v128_from_u64(
    (v128_high_u64(v19) >> 32) | (v128_high_u64(v19) << 32),
    (v128_low_u64(v19) >> 32) | (v128_low_u64(v19) << 32),
  )
  let mn_845 = @simd.i32x4_min_s(p_844, v19)
  let mx_846 = @simd.i32x4_max_s(p_844, v19)
  v19 = @simd.v128_bitselect(mn_845, mx_846, mask_merge4)
  let p_847 = v128_from_u64(
    (v128_high_u64(v20) >> 32) | (v128_high_u64(v20) << 32),
    (v128_low_u64(v20) >> 32) | (v128_low_u64(v20) << 32),
  )
  let mn_848 = @simd.i32x4_min_s(p_847, v20)
  let mx_849 = @simd.i32x4_max_s(p_847, v20)
  v20 = @simd.v128_bitselect(mn_848, mx_849, mask_merge4)
  let p_850 = v128_from_u64(
    (v128_high_u64(v21) >> 32) | (v128_high_u64(v21) << 32),
    (v128_low_u64(v21) >> 32) | (v128_low_u64(v21) << 32),
  )
  let mn_851 = @simd.i32x4_min_s(p_850, v21)
  let mx_852 = @simd.i32x4_max_s(p_850, v21)
  v21 = @simd.v128_bitselect(mn_851, mx_852, mask_merge4)
  let p_853 = v128_from_u64(
    (v128_high_u64(v22) >> 32) | (v128_high_u64(v22) << 32),
    (v128_low_u64(v22) >> 32) | (v128_low_u64(v22) << 32),
  )
  let mn_854 = @simd.i32x4_min_s(p_853, v22)
  let mx_855 = @simd.i32x4_max_s(p_853, v22)
  v22 = @simd.v128_bitselect(mn_854, mx_855, mask_merge4)
  let p_856 = v128_from_u64(
    (v128_high_u64(v23) >> 32) | (v128_high_u64(v23) << 32),
    (v128_low_u64(v23) >> 32) | (v128_low_u64(v23) << 32),
  )
  let mn_857 = @simd.i32x4_min_s(p_856, v23)
  let mx_858 = @simd.i32x4_max_s(p_856, v23)
  v23 = @simd.v128_bitselect(mn_857, mx_858, mask_merge4)
  let p_859 = v128_from_u64(
    (v128_high_u64(v24) >> 32) | (v128_high_u64(v24) << 32),
    (v128_low_u64(v24) >> 32) | (v128_low_u64(v24) << 32),
  )
  let mn_860 = @simd.i32x4_min_s(p_859, v24)
  let mx_861 = @simd.i32x4_max_s(p_859, v24)
  v24 = @simd.v128_bitselect(mn_860, mx_861, mask_merge4)
  let p_862 = v128_from_u64(
    (v128_high_u64(v25) >> 32) | (v128_high_u64(v25) << 32),
    (v128_low_u64(v25) >> 32) | (v128_low_u64(v25) << 32),
  )
  let mn_863 = @simd.i32x4_min_s(p_862, v25)
  let mx_864 = @simd.i32x4_max_s(p_862, v25)
  v25 = @simd.v128_bitselect(mn_863, mx_864, mask_merge4)
  let p_865 = v128_from_u64(
    (v128_high_u64(v26) >> 32) | (v128_high_u64(v26) << 32),
    (v128_low_u64(v26) >> 32) | (v128_low_u64(v26) << 32),
  )
  let mn_866 = @simd.i32x4_min_s(p_865, v26)
  let mx_867 = @simd.i32x4_max_s(p_865, v26)
  v26 = @simd.v128_bitselect(mn_866, mx_867, mask_merge4)
  let p_868 = v128_from_u64(
    (v128_high_u64(v27) >> 32) | (v128_high_u64(v27) << 32),
    (v128_low_u64(v27) >> 32) | (v128_low_u64(v27) << 32),
  )
  let mn_869 = @simd.i32x4_min_s(p_868, v27)
  let mx_870 = @simd.i32x4_max_s(p_868, v27)
  v27 = @simd.v128_bitselect(mn_869, mx_870, mask_merge4)
  let p_871 = v128_from_u64(
    (v128_high_u64(v28) >> 32) | (v128_high_u64(v28) << 32),
    (v128_low_u64(v28) >> 32) | (v128_low_u64(v28) << 32),
  )
  let mn_872 = @simd.i32x4_min_s(p_871, v28)
  let mx_873 = @simd.i32x4_max_s(p_871, v28)
  v28 = @simd.v128_bitselect(mn_872, mx_873, mask_merge4)
  let p_874 = v128_from_u64(
    (v128_high_u64(v29) >> 32) | (v128_high_u64(v29) << 32),
    (v128_low_u64(v29) >> 32) | (v128_low_u64(v29) << 32),
  )
  let mn_875 = @simd.i32x4_min_s(p_874, v29)
  let mx_876 = @simd.i32x4_max_s(p_874, v29)
  v29 = @simd.v128_bitselect(mn_875, mx_876, mask_merge4)
  let p_877 = v128_from_u64(
    (v128_high_u64(v30) >> 32) | (v128_high_u64(v30) << 32),
    (v128_low_u64(v30) >> 32) | (v128_low_u64(v30) << 32),
  )
  let mn_878 = @simd.i32x4_min_s(p_877, v30)
  let mx_879 = @simd.i32x4_max_s(p_877, v30)
  v30 = @simd.v128_bitselect(mn_878, mx_879, mask_merge4)
  let p_880 = v128_from_u64(
    (v128_high_u64(v31) >> 32) | (v128_high_u64(v31) << 32),
    (v128_low_u64(v31) >> 32) | (v128_low_u64(v31) << 32),
  )
  let mn_881 = @simd.i32x4_min_s(p_880, v31)
  let mx_882 = @simd.i32x4_max_s(p_880, v31)
  v31 = @simd.v128_bitselect(mn_881, mx_882, mask_merge4)
  let p_883 = @simd.v128_or_(@simd.i64x2_shl(v0, 32), @simd.i64x2_shr_u(v0, 32))
  let mn_884 = @simd.i32x4_min_s(p_883, v0)
  let mx_885 = @simd.i32x4_max_s(p_883, v0)
  v0 = @simd.v128_bitselect(mn_884, mx_885, mask_merge2)
  let p_886 = @simd.v128_or_(@simd.i64x2_shl(v1, 32), @simd.i64x2_shr_u(v1, 32))
  let mn_887 = @simd.i32x4_min_s(p_886, v1)
  let mx_888 = @simd.i32x4_max_s(p_886, v1)
  v1 = @simd.v128_bitselect(mn_887, mx_888, mask_merge2)
  let p_889 = @simd.v128_or_(@simd.i64x2_shl(v2, 32), @simd.i64x2_shr_u(v2, 32))
  let mn_890 = @simd.i32x4_min_s(p_889, v2)
  let mx_891 = @simd.i32x4_max_s(p_889, v2)
  v2 = @simd.v128_bitselect(mn_890, mx_891, mask_merge2)
  let p_892 = @simd.v128_or_(@simd.i64x2_shl(v3, 32), @simd.i64x2_shr_u(v3, 32))
  let mn_893 = @simd.i32x4_min_s(p_892, v3)
  let mx_894 = @simd.i32x4_max_s(p_892, v3)
  v3 = @simd.v128_bitselect(mn_893, mx_894, mask_merge2)
  let p_895 = @simd.v128_or_(@simd.i64x2_shl(v4, 32), @simd.i64x2_shr_u(v4, 32))
  let mn_896 = @simd.i32x4_min_s(p_895, v4)
  let mx_897 = @simd.i32x4_max_s(p_895, v4)
  v4 = @simd.v128_bitselect(mn_896, mx_897, mask_merge2)
  let p_898 = @simd.v128_or_(@simd.i64x2_shl(v5, 32), @simd.i64x2_shr_u(v5, 32))
  let mn_899 = @simd.i32x4_min_s(p_898, v5)
  let mx_900 = @simd.i32x4_max_s(p_898, v5)
  v5 = @simd.v128_bitselect(mn_899, mx_900, mask_merge2)
  let p_901 = @simd.v128_or_(@simd.i64x2_shl(v6, 32), @simd.i64x2_shr_u(v6, 32))
  let mn_902 = @simd.i32x4_min_s(p_901, v6)
  let mx_903 = @simd.i32x4_max_s(p_901, v6)
  v6 = @simd.v128_bitselect(mn_902, mx_903, mask_merge2)
  let p_904 = @simd.v128_or_(@simd.i64x2_shl(v7, 32), @simd.i64x2_shr_u(v7, 32))
  let mn_905 = @simd.i32x4_min_s(p_904, v7)
  let mx_906 = @simd.i32x4_max_s(p_904, v7)
  v7 = @simd.v128_bitselect(mn_905, mx_906, mask_merge2)
  let p_907 = @simd.v128_or_(@simd.i64x2_shl(v8, 32), @simd.i64x2_shr_u(v8, 32))
  let mn_908 = @simd.i32x4_min_s(p_907, v8)
  let mx_909 = @simd.i32x4_max_s(p_907, v8)
  v8 = @simd.v128_bitselect(mn_908, mx_909, mask_merge2)
  let p_910 = @simd.v128_or_(@simd.i64x2_shl(v9, 32), @simd.i64x2_shr_u(v9, 32))
  let mn_911 = @simd.i32x4_min_s(p_910, v9)
  let mx_912 = @simd.i32x4_max_s(p_910, v9)
  v9 = @simd.v128_bitselect(mn_911, mx_912, mask_merge2)
  let p_913 = @simd.v128_or_(
    @simd.i64x2_shl(v10, 32),
    @simd.i64x2_shr_u(v10, 32),
  )
  let mn_914 = @simd.i32x4_min_s(p_913, v10)
  let mx_915 = @simd.i32x4_max_s(p_913, v10)
  v10 = @simd.v128_bitselect(mn_914, mx_915, mask_merge2)
  let p_916 = @simd.v128_or_(
    @simd.i64x2_shl(v11, 32),
    @simd.i64x2_shr_u(v11, 32),
  )
  let mn_917 = @simd.i32x4_min_s(p_916, v11)
  let mx_918 = @simd.i32x4_max_s(p_916, v11)
  v11 = @simd.v128_bitselect(mn_917, mx_918, mask_merge2)
  let p_919 = @simd.v128_or_(
    @simd.i64x2_shl(v12, 32),
    @simd.i64x2_shr_u(v12, 32),
  )
  let mn_920 = @simd.i32x4_min_s(p_919, v12)
  let mx_921 = @simd.i32x4_max_s(p_919, v12)
  v12 = @simd.v128_bitselect(mn_920, mx_921, mask_merge2)
  let p_922 = @simd.v128_or_(
    @simd.i64x2_shl(v13, 32),
    @simd.i64x2_shr_u(v13, 32),
  )
  let mn_923 = @simd.i32x4_min_s(p_922, v13)
  let mx_924 = @simd.i32x4_max_s(p_922, v13)
  v13 = @simd.v128_bitselect(mn_923, mx_924, mask_merge2)
  let p_925 = @simd.v128_or_(
    @simd.i64x2_shl(v14, 32),
    @simd.i64x2_shr_u(v14, 32),
  )
  let mn_926 = @simd.i32x4_min_s(p_925, v14)
  let mx_927 = @simd.i32x4_max_s(p_925, v14)
  v14 = @simd.v128_bitselect(mn_926, mx_927, mask_merge2)
  let p_928 = @simd.v128_or_(
    @simd.i64x2_shl(v15, 32),
    @simd.i64x2_shr_u(v15, 32),
  )
  let mn_929 = @simd.i32x4_min_s(p_928, v15)
  let mx_930 = @simd.i32x4_max_s(p_928, v15)
  v15 = @simd.v128_bitselect(mn_929, mx_930, mask_merge2)
  let p_931 = @simd.v128_or_(
    @simd.i64x2_shl(v16, 32),
    @simd.i64x2_shr_u(v16, 32),
  )
  let mn_932 = @simd.i32x4_min_s(p_931, v16)
  let mx_933 = @simd.i32x4_max_s(p_931, v16)
  v16 = @simd.v128_bitselect(mn_932, mx_933, mask_merge2)
  let p_934 = @simd.v128_or_(
    @simd.i64x2_shl(v17, 32),
    @simd.i64x2_shr_u(v17, 32),
  )
  let mn_935 = @simd.i32x4_min_s(p_934, v17)
  let mx_936 = @simd.i32x4_max_s(p_934, v17)
  v17 = @simd.v128_bitselect(mn_935, mx_936, mask_merge2)
  let p_937 = @simd.v128_or_(
    @simd.i64x2_shl(v18, 32),
    @simd.i64x2_shr_u(v18, 32),
  )
  let mn_938 = @simd.i32x4_min_s(p_937, v18)
  let mx_939 = @simd.i32x4_max_s(p_937, v18)
  v18 = @simd.v128_bitselect(mn_938, mx_939, mask_merge2)
  let p_940 = @simd.v128_or_(
    @simd.i64x2_shl(v19, 32),
    @simd.i64x2_shr_u(v19, 32),
  )
  let mn_941 = @simd.i32x4_min_s(p_940, v19)
  let mx_942 = @simd.i32x4_max_s(p_940, v19)
  v19 = @simd.v128_bitselect(mn_941, mx_942, mask_merge2)
  let p_943 = @simd.v128_or_(
    @simd.i64x2_shl(v20, 32),
    @simd.i64x2_shr_u(v20, 32),
  )
  let mn_944 = @simd.i32x4_min_s(p_943, v20)
  let mx_945 = @simd.i32x4_max_s(p_943, v20)
  v20 = @simd.v128_bitselect(mn_944, mx_945, mask_merge2)
  let p_946 = @simd.v128_or_(
    @simd.i64x2_shl(v21, 32),
    @simd.i64x2_shr_u(v21, 32),
  )
  let mn_947 = @simd.i32x4_min_s(p_946, v21)
  let mx_948 = @simd.i32x4_max_s(p_946, v21)
  v21 = @simd.v128_bitselect(mn_947, mx_948, mask_merge2)
  let p_949 = @simd.v128_or_(
    @simd.i64x2_shl(v22, 32),
    @simd.i64x2_shr_u(v22, 32),
  )
  let mn_950 = @simd.i32x4_min_s(p_949, v22)
  let mx_951 = @simd.i32x4_max_s(p_949, v22)
  v22 = @simd.v128_bitselect(mn_950, mx_951, mask_merge2)
  let p_952 = @simd.v128_or_(
    @simd.i64x2_shl(v23, 32),
    @simd.i64x2_shr_u(v23, 32),
  )
  let mn_953 = @simd.i32x4_min_s(p_952, v23)
  let mx_954 = @simd.i32x4_max_s(p_952, v23)
  v23 = @simd.v128_bitselect(mn_953, mx_954, mask_merge2)
  let p_955 = @simd.v128_or_(
    @simd.i64x2_shl(v24, 32),
    @simd.i64x2_shr_u(v24, 32),
  )
  let mn_956 = @simd.i32x4_min_s(p_955, v24)
  let mx_957 = @simd.i32x4_max_s(p_955, v24)
  v24 = @simd.v128_bitselect(mn_956, mx_957, mask_merge2)
  let p_958 = @simd.v128_or_(
    @simd.i64x2_shl(v25, 32),
    @simd.i64x2_shr_u(v25, 32),
  )
  let mn_959 = @simd.i32x4_min_s(p_958, v25)
  let mx_960 = @simd.i32x4_max_s(p_958, v25)
  v25 = @simd.v128_bitselect(mn_959, mx_960, mask_merge2)
  let p_961 = @simd.v128_or_(
    @simd.i64x2_shl(v26, 32),
    @simd.i64x2_shr_u(v26, 32),
  )
  let mn_962 = @simd.i32x4_min_s(p_961, v26)
  let mx_963 = @simd.i32x4_max_s(p_961, v26)
  v26 = @simd.v128_bitselect(mn_962, mx_963, mask_merge2)
  let p_964 = @simd.v128_or_(
    @simd.i64x2_shl(v27, 32),
    @simd.i64x2_shr_u(v27, 32),
  )
  let mn_965 = @simd.i32x4_min_s(p_964, v27)
  let mx_966 = @simd.i32x4_max_s(p_964, v27)
  v27 = @simd.v128_bitselect(mn_965, mx_966, mask_merge2)
  let p_967 = @simd.v128_or_(
    @simd.i64x2_shl(v28, 32),
    @simd.i64x2_shr_u(v28, 32),
  )
  let mn_968 = @simd.i32x4_min_s(p_967, v28)
  let mx_969 = @simd.i32x4_max_s(p_967, v28)
  v28 = @simd.v128_bitselect(mn_968, mx_969, mask_merge2)
  let p_970 = @simd.v128_or_(
    @simd.i64x2_shl(v29, 32),
    @simd.i64x2_shr_u(v29, 32),
  )
  let mn_971 = @simd.i32x4_min_s(p_970, v29)
  let mx_972 = @simd.i32x4_max_s(p_970, v29)
  v29 = @simd.v128_bitselect(mn_971, mx_972, mask_merge2)
  let p_973 = @simd.v128_or_(
    @simd.i64x2_shl(v30, 32),
    @simd.i64x2_shr_u(v30, 32),
  )
  let mn_974 = @simd.i32x4_min_s(p_973, v30)
  let mx_975 = @simd.i32x4_max_s(p_973, v30)
  v30 = @simd.v128_bitselect(mn_974, mx_975, mask_merge2)
  let p_976 = @simd.v128_or_(
    @simd.i64x2_shl(v31, 32),
    @simd.i64x2_shr_u(v31, 32),
  )
  let mn_977 = @simd.i32x4_min_s(p_976, v31)
  let mx_978 = @simd.i32x4_max_s(p_976, v31)
  v31 = @simd.v128_bitselect(mn_977, mx_978, mask_merge2)
  let s0 = @simd.v128_xor(v0, sign_flip)
  data.unsafe_set(off + 0, v128_low_u64(s0).to_uint())
  data.unsafe_set(off + 1, (v128_low_u64(s0) >> 32).to_uint())
  data.unsafe_set(off + 2, v128_high_u64(s0).to_uint())
  data.unsafe_set(off + 3, (v128_high_u64(s0) >> 32).to_uint())
  let s1 = @simd.v128_xor(v1, sign_flip)
  data.unsafe_set(off + 4, v128_low_u64(s1).to_uint())
  data.unsafe_set(off + 5, (v128_low_u64(s1) >> 32).to_uint())
  data.unsafe_set(off + 6, v128_high_u64(s1).to_uint())
  data.unsafe_set(off + 7, (v128_high_u64(s1) >> 32).to_uint())
  let s2 = @simd.v128_xor(v2, sign_flip)
  data.unsafe_set(off + 8, v128_low_u64(s2).to_uint())
  data.unsafe_set(off + 9, (v128_low_u64(s2) >> 32).to_uint())
  data.unsafe_set(off + 10, v128_high_u64(s2).to_uint())
  data.unsafe_set(off + 11, (v128_high_u64(s2) >> 32).to_uint())
  let s3 = @simd.v128_xor(v3, sign_flip)
  data.unsafe_set(off + 12, v128_low_u64(s3).to_uint())
  data.unsafe_set(off + 13, (v128_low_u64(s3) >> 32).to_uint())
  data.unsafe_set(off + 14, v128_high_u64(s3).to_uint())
  data.unsafe_set(off + 15, (v128_high_u64(s3) >> 32).to_uint())
  let s4 = @simd.v128_xor(v4, sign_flip)
  data.unsafe_set(off + 16, v128_low_u64(s4).to_uint())
  data.unsafe_set(off + 17, (v128_low_u64(s4) >> 32).to_uint())
  data.unsafe_set(off + 18, v128_high_u64(s4).to_uint())
  data.unsafe_set(off + 19, (v128_high_u64(s4) >> 32).to_uint())
  let s5 = @simd.v128_xor(v5, sign_flip)
  data.unsafe_set(off + 20, v128_low_u64(s5).to_uint())
  data.unsafe_set(off + 21, (v128_low_u64(s5) >> 32).to_uint())
  data.unsafe_set(off + 22, v128_high_u64(s5).to_uint())
  data.unsafe_set(off + 23, (v128_high_u64(s5) >> 32).to_uint())
  let s6 = @simd.v128_xor(v6, sign_flip)
  data.unsafe_set(off + 24, v128_low_u64(s6).to_uint())
  data.unsafe_set(off + 25, (v128_low_u64(s6) >> 32).to_uint())
  data.unsafe_set(off + 26, v128_high_u64(s6).to_uint())
  data.unsafe_set(off + 27, (v128_high_u64(s6) >> 32).to_uint())
  let s7 = @simd.v128_xor(v7, sign_flip)
  data.unsafe_set(off + 28, v128_low_u64(s7).to_uint())
  data.unsafe_set(off + 29, (v128_low_u64(s7) >> 32).to_uint())
  data.unsafe_set(off + 30, v128_high_u64(s7).to_uint())
  data.unsafe_set(off + 31, (v128_high_u64(s7) >> 32).to_uint())
  let s8 = @simd.v128_xor(v8, sign_flip)
  data.unsafe_set(off + 32, v128_low_u64(s8).to_uint())
  data.unsafe_set(off + 33, (v128_low_u64(s8) >> 32).to_uint())
  data.unsafe_set(off + 34, v128_high_u64(s8).to_uint())
  data.unsafe_set(off + 35, (v128_high_u64(s8) >> 32).to_uint())
  let s9 = @simd.v128_xor(v9, sign_flip)
  data.unsafe_set(off + 36, v128_low_u64(s9).to_uint())
  data.unsafe_set(off + 37, (v128_low_u64(s9) >> 32).to_uint())
  data.unsafe_set(off + 38, v128_high_u64(s9).to_uint())
  data.unsafe_set(off + 39, (v128_high_u64(s9) >> 32).to_uint())
  let s10 = @simd.v128_xor(v10, sign_flip)
  data.unsafe_set(off + 40, v128_low_u64(s10).to_uint())
  data.unsafe_set(off + 41, (v128_low_u64(s10) >> 32).to_uint())
  data.unsafe_set(off + 42, v128_high_u64(s10).to_uint())
  data.unsafe_set(off + 43, (v128_high_u64(s10) >> 32).to_uint())
  let s11 = @simd.v128_xor(v11, sign_flip)
  data.unsafe_set(off + 44, v128_low_u64(s11).to_uint())
  data.unsafe_set(off + 45, (v128_low_u64(s11) >> 32).to_uint())
  data.unsafe_set(off + 46, v128_high_u64(s11).to_uint())
  data.unsafe_set(off + 47, (v128_high_u64(s11) >> 32).to_uint())
  let s12 = @simd.v128_xor(v12, sign_flip)
  data.unsafe_set(off + 48, v128_low_u64(s12).to_uint())
  data.unsafe_set(off + 49, (v128_low_u64(s12) >> 32).to_uint())
  data.unsafe_set(off + 50, v128_high_u64(s12).to_uint())
  data.unsafe_set(off + 51, (v128_high_u64(s12) >> 32).to_uint())
  let s13 = @simd.v128_xor(v13, sign_flip)
  data.unsafe_set(off + 52, v128_low_u64(s13).to_uint())
  data.unsafe_set(off + 53, (v128_low_u64(s13) >> 32).to_uint())
  data.unsafe_set(off + 54, v128_high_u64(s13).to_uint())
  data.unsafe_set(off + 55, (v128_high_u64(s13) >> 32).to_uint())
  let s14 = @simd.v128_xor(v14, sign_flip)
  data.unsafe_set(off + 56, v128_low_u64(s14).to_uint())
  data.unsafe_set(off + 57, (v128_low_u64(s14) >> 32).to_uint())
  data.unsafe_set(off + 58, v128_high_u64(s14).to_uint())
  data.unsafe_set(off + 59, (v128_high_u64(s14) >> 32).to_uint())
  let s15 = @simd.v128_xor(v15, sign_flip)
  data.unsafe_set(off + 60, v128_low_u64(s15).to_uint())
  data.unsafe_set(off + 61, (v128_low_u64(s15) >> 32).to_uint())
  data.unsafe_set(off + 62, v128_high_u64(s15).to_uint())
  data.unsafe_set(off + 63, (v128_high_u64(s15) >> 32).to_uint())
  let s16 = @simd.v128_xor(v16, sign_flip)
  data.unsafe_set(off + 64, v128_low_u64(s16).to_uint())
  data.unsafe_set(off + 65, (v128_low_u64(s16) >> 32).to_uint())
  data.unsafe_set(off + 66, v128_high_u64(s16).to_uint())
  data.unsafe_set(off + 67, (v128_high_u64(s16) >> 32).to_uint())
  let s17 = @simd.v128_xor(v17, sign_flip)
  data.unsafe_set(off + 68, v128_low_u64(s17).to_uint())
  data.unsafe_set(off + 69, (v128_low_u64(s17) >> 32).to_uint())
  data.unsafe_set(off + 70, v128_high_u64(s17).to_uint())
  data.unsafe_set(off + 71, (v128_high_u64(s17) >> 32).to_uint())
  let s18 = @simd.v128_xor(v18, sign_flip)
  data.unsafe_set(off + 72, v128_low_u64(s18).to_uint())
  data.unsafe_set(off + 73, (v128_low_u64(s18) >> 32).to_uint())
  data.unsafe_set(off + 74, v128_high_u64(s18).to_uint())
  data.unsafe_set(off + 75, (v128_high_u64(s18) >> 32).to_uint())
  let s19 = @simd.v128_xor(v19, sign_flip)
  data.unsafe_set(off + 76, v128_low_u64(s19).to_uint())
  data.unsafe_set(off + 77, (v128_low_u64(s19) >> 32).to_uint())
  data.unsafe_set(off + 78, v128_high_u64(s19).to_uint())
  data.unsafe_set(off + 79, (v128_high_u64(s19) >> 32).to_uint())
  let s20 = @simd.v128_xor(v20, sign_flip)
  data.unsafe_set(off + 80, v128_low_u64(s20).to_uint())
  data.unsafe_set(off + 81, (v128_low_u64(s20) >> 32).to_uint())
  data.unsafe_set(off + 82, v128_high_u64(s20).to_uint())
  data.unsafe_set(off + 83, (v128_high_u64(s20) >> 32).to_uint())
  let s21 = @simd.v128_xor(v21, sign_flip)
  data.unsafe_set(off + 84, v128_low_u64(s21).to_uint())
  data.unsafe_set(off + 85, (v128_low_u64(s21) >> 32).to_uint())
  data.unsafe_set(off + 86, v128_high_u64(s21).to_uint())
  data.unsafe_set(off + 87, (v128_high_u64(s21) >> 32).to_uint())
  let s22 = @simd.v128_xor(v22, sign_flip)
  data.unsafe_set(off + 88, v128_low_u64(s22).to_uint())
  data.unsafe_set(off + 89, (v128_low_u64(s22) >> 32).to_uint())
  data.unsafe_set(off + 90, v128_high_u64(s22).to_uint())
  data.unsafe_set(off + 91, (v128_high_u64(s22) >> 32).to_uint())
  let s23 = @simd.v128_xor(v23, sign_flip)
  data.unsafe_set(off + 92, v128_low_u64(s23).to_uint())
  data.unsafe_set(off + 93, (v128_low_u64(s23) >> 32).to_uint())
  data.unsafe_set(off + 94, v128_high_u64(s23).to_uint())
  data.unsafe_set(off + 95, (v128_high_u64(s23) >> 32).to_uint())
  let s24 = @simd.v128_xor(v24, sign_flip)
  data.unsafe_set(off + 96, v128_low_u64(s24).to_uint())
  data.unsafe_set(off + 97, (v128_low_u64(s24) >> 32).to_uint())
  data.unsafe_set(off + 98, v128_high_u64(s24).to_uint())
  data.unsafe_set(off + 99, (v128_high_u64(s24) >> 32).to_uint())
  let s25 = @simd.v128_xor(v25, sign_flip)
  data.unsafe_set(off + 100, v128_low_u64(s25).to_uint())
  data.unsafe_set(off + 101, (v128_low_u64(s25) >> 32).to_uint())
  data.unsafe_set(off + 102, v128_high_u64(s25).to_uint())
  data.unsafe_set(off + 103, (v128_high_u64(s25) >> 32).to_uint())
  let s26 = @simd.v128_xor(v26, sign_flip)
  data.unsafe_set(off + 104, v128_low_u64(s26).to_uint())
  data.unsafe_set(off + 105, (v128_low_u64(s26) >> 32).to_uint())
  data.unsafe_set(off + 106, v128_high_u64(s26).to_uint())
  data.unsafe_set(off + 107, (v128_high_u64(s26) >> 32).to_uint())
  let s27 = @simd.v128_xor(v27, sign_flip)
  data.unsafe_set(off + 108, v128_low_u64(s27).to_uint())
  data.unsafe_set(off + 109, (v128_low_u64(s27) >> 32).to_uint())
  data.unsafe_set(off + 110, v128_high_u64(s27).to_uint())
  data.unsafe_set(off + 111, (v128_high_u64(s27) >> 32).to_uint())
  let s28 = @simd.v128_xor(v28, sign_flip)
  data.unsafe_set(off + 112, v128_low_u64(s28).to_uint())
  data.unsafe_set(off + 113, (v128_low_u64(s28) >> 32).to_uint())
  data.unsafe_set(off + 114, v128_high_u64(s28).to_uint())
  data.unsafe_set(off + 115, (v128_high_u64(s28) >> 32).to_uint())
  let s29 = @simd.v128_xor(v29, sign_flip)
  data.unsafe_set(off + 116, v128_low_u64(s29).to_uint())
  data.unsafe_set(off + 117, (v128_low_u64(s29) >> 32).to_uint())
  data.unsafe_set(off + 118, v128_high_u64(s29).to_uint())
  data.unsafe_set(off + 119, (v128_high_u64(s29) >> 32).to_uint())
  let s30 = @simd.v128_xor(v30, sign_flip)
  data.unsafe_set(off + 120, v128_low_u64(s30).to_uint())
  data.unsafe_set(off + 121, (v128_low_u64(s30) >> 32).to_uint())
  data.unsafe_set(off + 122, v128_high_u64(s30).to_uint())
  data.unsafe_set(off + 123, (v128_high_u64(s30) >> 32).to_uint())
  let s31 = @simd.v128_xor(v31, sign_flip)
  data.unsafe_set(off + 124, v128_low_u64(s31).to_uint())
  data.unsafe_set(off + 125, (v128_low_u64(s31) >> 32).to_uint())
  data.unsafe_set(off + 126, v128_high_u64(s31).to_uint())
  data.unsafe_set(off + 127, (v128_high_u64(s31) >> 32).to_uint())
}
