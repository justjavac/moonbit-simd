// Four-lane SIMD128 consume kernel with shuffle packing for linear-memory Wasm.

///|
/// Consumes `nfull64` complete 64-byte groups (four 16-byte full blocks each) from
/// backing bytes `src` starting at backing byte offset `off0` into 4-lane polynomial
/// lanes `lanes` (limb-major `lanes[j * 4 + l]`), returning updated `initialized`.
///
/// Linear-memory Wasm SIMD128 path: `v128.load` plus `i8x16.shuffle` 4x4 word transpose and single-shuffle limb narrowing, pre-splatted `i32x4` multipliers outside loops.
/// Math follows upstream `simd.rs` (`process_blocks`, `process_eight_blocks` with
/// `mul_add_two`: `P <-- reduce(R^8*P + R^4*first) + second`, 4-block
/// `P <-- reduce(R^4*P) + block`, first group initializes `P = blocks`) and
/// `neon/helpers.rs` `reduce_pair` (`2^130 = 5 mod p` fold). Lane `l` (`0..3`) holds
/// the `l`-th oldest block of each 4-block group. `p` limbs after each step stay
/// below `2^27` (verified bound `2^26 + 2^11 + 2^26 < 2^27.1`), multipliers below
/// `2^26 + 2^11` and their multiples of 5 below `2^28.4`, so each product is below
/// `2^55.5` and the largest 10-term sum below `2^58.7` (`<< 2^64`, no overflow).
/// Zero heap allocations occur inside this function or its loops; all state stays
/// in local `V128` values and fixed `unsafe_get`/`unsafe_set` array slots.
/// Caller guarantees `off0 >= 0` and `off0 + nfull64 * 64 <= src.length()`; loads
/// read exactly `nfull64 * 64` bytes inside that backing range.
fn simd_consume_groups(
  lanes : FixedArray[UInt32],
  initialized : Bool,
  mults : FixedArray[UInt32],
  src : Bytes,
  off0 : Int32,
  nfull64 : Int32,
) -> Bool {
  if nfull64 <= 0 {
    return initialized
  }
  let fa = bytes_as_fixedarray(src)
  let mask26_64 = @simd.i64x2_splat(0x3FFFFFFUL)
  let mask26_32 = @simd.i32x4_splat(0x3FFFFFFU)
  let hibit_vec = @simd.i32x4_splat(0x1000000U)
  let mut p0 = @simd.i32x4_replace_lane(
    @simd.i32x4_replace_lane(
      @simd.i32x4_replace_lane(
        @simd.i32x4_splat(lanes.unsafe_get(0)),
        lanes.unsafe_get(1),
        1,
      ),
      lanes.unsafe_get(2),
      2,
    ),
    lanes.unsafe_get(3),
    3,
  )
  let mut p1 = @simd.i32x4_replace_lane(
    @simd.i32x4_replace_lane(
      @simd.i32x4_replace_lane(
        @simd.i32x4_splat(lanes.unsafe_get(4)),
        lanes.unsafe_get(5),
        1,
      ),
      lanes.unsafe_get(6),
      2,
    ),
    lanes.unsafe_get(7),
    3,
  )
  let mut p2 = @simd.i32x4_replace_lane(
    @simd.i32x4_replace_lane(
      @simd.i32x4_replace_lane(
        @simd.i32x4_splat(lanes.unsafe_get(8)),
        lanes.unsafe_get(9),
        1,
      ),
      lanes.unsafe_get(10),
      2,
    ),
    lanes.unsafe_get(11),
    3,
  )
  let mut p3 = @simd.i32x4_replace_lane(
    @simd.i32x4_replace_lane(
      @simd.i32x4_replace_lane(
        @simd.i32x4_splat(lanes.unsafe_get(12)),
        lanes.unsafe_get(13),
        1,
      ),
      lanes.unsafe_get(14),
      2,
    ),
    lanes.unsafe_get(15),
    3,
  )
  let mut p4 = @simd.i32x4_replace_lane(
    @simd.i32x4_replace_lane(
      @simd.i32x4_replace_lane(
        @simd.i32x4_splat(lanes.unsafe_get(16)),
        lanes.unsafe_get(17),
        1,
      ),
      lanes.unsafe_get(18),
      2,
    ),
    lanes.unsafe_get(19),
    3,
  )
  let r4m0 = @simd.i32x4_splat(mults.unsafe_get(15))
  let r4m1 = @simd.i32x4_splat(mults.unsafe_get(16))
  let r4m2 = @simd.i32x4_splat(mults.unsafe_get(17))
  let r4m3 = @simd.i32x4_splat(mults.unsafe_get(18))
  let r4m4 = @simd.i32x4_splat(mults.unsafe_get(19))
  let r4ms1 = @simd.i32x4_splat(mults.unsafe_get(16) * 5U)
  let r4ms2 = @simd.i32x4_splat(mults.unsafe_get(17) * 5U)
  let r4ms3 = @simd.i32x4_splat(mults.unsafe_get(18) * 5U)
  let r4ms4 = @simd.i32x4_splat(mults.unsafe_get(19) * 5U)
  let r8m0 = @simd.i32x4_splat(mults.unsafe_get(20))
  let r8m1 = @simd.i32x4_splat(mults.unsafe_get(21))
  let r8m2 = @simd.i32x4_splat(mults.unsafe_get(22))
  let r8m3 = @simd.i32x4_splat(mults.unsafe_get(23))
  let r8m4 = @simd.i32x4_splat(mults.unsafe_get(24))
  let r8ms1 = @simd.i32x4_splat(mults.unsafe_get(21) * 5U)
  let r8ms2 = @simd.i32x4_splat(mults.unsafe_get(22) * 5U)
  let r8ms3 = @simd.i32x4_splat(mults.unsafe_get(23) * 5U)
  let r8ms4 = @simd.i32x4_splat(mults.unsafe_get(24) * 5U)
  let mut off = off0
  let mut rem = nfull64
  let mut started = initialized
  if !started {
    let init_b0 = @simd.v128_load(fa, off + 0)
    let init_b1 = @simd.v128_load(fa, off + 16)
    let init_b2 = @simd.v128_load(fa, off + 32)
    let init_b3 = @simd.v128_load(fa, off + 48)
    let init_a0 = @simd.i8x16_shuffle(
      init_b0, init_b1, 0, 1, 2, 3, 16, 17, 18, 19, 4, 5, 6, 7, 20, 21, 22, 23,
    )
    let init_a1 = @simd.i8x16_shuffle(
      init_b0, init_b1, 8, 9, 10, 11, 24, 25, 26, 27, 12, 13, 14, 15, 28, 29, 30,
      31,
    )
    let init_a2 = @simd.i8x16_shuffle(
      init_b2, init_b3, 0, 1, 2, 3, 16, 17, 18, 19, 4, 5, 6, 7, 20, 21, 22, 23,
    )
    let init_a3 = @simd.i8x16_shuffle(
      init_b2, init_b3, 8, 9, 10, 11, 24, 25, 26, 27, 12, 13, 14, 15, 28, 29, 30,
      31,
    )
    let init_w0 = @simd.i8x16_shuffle(
      init_a0, init_a2, 0, 1, 2, 3, 4, 5, 6, 7, 16, 17, 18, 19, 20, 21, 22, 23,
    )
    let init_w1 = @simd.i8x16_shuffle(
      init_a0, init_a2, 8, 9, 10, 11, 12, 13, 14, 15, 24, 25, 26, 27, 28, 29, 30,
      31,
    )
    let init_w2 = @simd.i8x16_shuffle(
      init_a1, init_a3, 0, 1, 2, 3, 4, 5, 6, 7, 16, 17, 18, 19, 20, 21, 22, 23,
    )
    let init_w3 = @simd.i8x16_shuffle(
      init_a1, init_a3, 8, 9, 10, 11, 12, 13, 14, 15, 24, 25, 26, 27, 28, 29, 30,
      31,
    )
    let init_l0 = @simd.v128_and_(init_w0, mask26_32)
    let init_l1 = @simd.v128_and_(
      @simd.v128_or_(
        @simd.i32x4_shr_u(init_w0, 26),
        @simd.i32x4_shl(init_w1, 6),
      ),
      mask26_32,
    )
    let init_l2 = @simd.v128_and_(
      @simd.v128_or_(
        @simd.i32x4_shr_u(init_w1, 20),
        @simd.i32x4_shl(init_w2, 12),
      ),
      mask26_32,
    )
    let init_l3 = @simd.v128_and_(
      @simd.v128_or_(
        @simd.i32x4_shr_u(init_w2, 14),
        @simd.i32x4_shl(init_w3, 18),
      ),
      mask26_32,
    )
    let init_l4 = @simd.v128_or_(@simd.i32x4_shr_u(init_w3, 8), hibit_vec)
    p0 = init_l0
    p1 = init_l1
    p2 = init_l2
    p3 = init_l3
    p4 = init_l4
    off += 64
    rem -= 1
    started = true
  }
  while rem >= 2 {
    let fl_b0 = @simd.v128_load(fa, off + 0)
    let fl_b1 = @simd.v128_load(fa, off + 16)
    let fl_b2 = @simd.v128_load(fa, off + 32)
    let fl_b3 = @simd.v128_load(fa, off + 48)
    let fl_a0 = @simd.i8x16_shuffle(
      fl_b0, fl_b1, 0, 1, 2, 3, 16, 17, 18, 19, 4, 5, 6, 7, 20, 21, 22, 23,
    )
    let fl_a1 = @simd.i8x16_shuffle(
      fl_b0, fl_b1, 8, 9, 10, 11, 24, 25, 26, 27, 12, 13, 14, 15, 28, 29, 30, 31,
    )
    let fl_a2 = @simd.i8x16_shuffle(
      fl_b2, fl_b3, 0, 1, 2, 3, 16, 17, 18, 19, 4, 5, 6, 7, 20, 21, 22, 23,
    )
    let fl_a3 = @simd.i8x16_shuffle(
      fl_b2, fl_b3, 8, 9, 10, 11, 24, 25, 26, 27, 12, 13, 14, 15, 28, 29, 30, 31,
    )
    let fl_w0 = @simd.i8x16_shuffle(
      fl_a0, fl_a2, 0, 1, 2, 3, 4, 5, 6, 7, 16, 17, 18, 19, 20, 21, 22, 23,
    )
    let fl_w1 = @simd.i8x16_shuffle(
      fl_a0, fl_a2, 8, 9, 10, 11, 12, 13, 14, 15, 24, 25, 26, 27, 28, 29, 30, 31,
    )
    let fl_w2 = @simd.i8x16_shuffle(
      fl_a1, fl_a3, 0, 1, 2, 3, 4, 5, 6, 7, 16, 17, 18, 19, 20, 21, 22, 23,
    )
    let fl_w3 = @simd.i8x16_shuffle(
      fl_a1, fl_a3, 8, 9, 10, 11, 12, 13, 14, 15, 24, 25, 26, 27, 28, 29, 30, 31,
    )
    let fl_l0 = @simd.v128_and_(fl_w0, mask26_32)
    let fl_l1 = @simd.v128_and_(
      @simd.v128_or_(@simd.i32x4_shr_u(fl_w0, 26), @simd.i32x4_shl(fl_w1, 6)),
      mask26_32,
    )
    let fl_l2 = @simd.v128_and_(
      @simd.v128_or_(@simd.i32x4_shr_u(fl_w1, 20), @simd.i32x4_shl(fl_w2, 12)),
      mask26_32,
    )
    let fl_l3 = @simd.v128_and_(
      @simd.v128_or_(@simd.i32x4_shr_u(fl_w2, 14), @simd.i32x4_shl(fl_w3, 18)),
      mask26_32,
    )
    let fl_l4 = @simd.v128_or_(@simd.i32x4_shr_u(fl_w3, 8), hibit_vec)
    let sl_b0 = @simd.v128_load(fa, off + 64 + 0)
    let sl_b1 = @simd.v128_load(fa, off + 64 + 16)
    let sl_b2 = @simd.v128_load(fa, off + 64 + 32)
    let sl_b3 = @simd.v128_load(fa, off + 64 + 48)
    let sl_a0 = @simd.i8x16_shuffle(
      sl_b0, sl_b1, 0, 1, 2, 3, 16, 17, 18, 19, 4, 5, 6, 7, 20, 21, 22, 23,
    )
    let sl_a1 = @simd.i8x16_shuffle(
      sl_b0, sl_b1, 8, 9, 10, 11, 24, 25, 26, 27, 12, 13, 14, 15, 28, 29, 30, 31,
    )
    let sl_a2 = @simd.i8x16_shuffle(
      sl_b2, sl_b3, 0, 1, 2, 3, 16, 17, 18, 19, 4, 5, 6, 7, 20, 21, 22, 23,
    )
    let sl_a3 = @simd.i8x16_shuffle(
      sl_b2, sl_b3, 8, 9, 10, 11, 24, 25, 26, 27, 12, 13, 14, 15, 28, 29, 30, 31,
    )
    let sl_w0 = @simd.i8x16_shuffle(
      sl_a0, sl_a2, 0, 1, 2, 3, 4, 5, 6, 7, 16, 17, 18, 19, 20, 21, 22, 23,
    )
    let sl_w1 = @simd.i8x16_shuffle(
      sl_a0, sl_a2, 8, 9, 10, 11, 12, 13, 14, 15, 24, 25, 26, 27, 28, 29, 30, 31,
    )
    let sl_w2 = @simd.i8x16_shuffle(
      sl_a1, sl_a3, 0, 1, 2, 3, 4, 5, 6, 7, 16, 17, 18, 19, 20, 21, 22, 23,
    )
    let sl_w3 = @simd.i8x16_shuffle(
      sl_a1, sl_a3, 8, 9, 10, 11, 12, 13, 14, 15, 24, 25, 26, 27, 28, 29, 30, 31,
    )
    let sl_l0 = @simd.v128_and_(sl_w0, mask26_32)
    let sl_l1 = @simd.v128_and_(
      @simd.v128_or_(@simd.i32x4_shr_u(sl_w0, 26), @simd.i32x4_shl(sl_w1, 6)),
      mask26_32,
    )
    let sl_l2 = @simd.v128_and_(
      @simd.v128_or_(@simd.i32x4_shr_u(sl_w1, 20), @simd.i32x4_shl(sl_w2, 12)),
      mask26_32,
    )
    let sl_l3 = @simd.v128_and_(
      @simd.v128_or_(@simd.i32x4_shr_u(sl_w2, 14), @simd.i32x4_shl(sl_w3, 18)),
      mask26_32,
    )
    let sl_l4 = @simd.v128_or_(@simd.i32x4_shr_u(sl_w3, 8), hibit_vec)
    let d_0_lo_t0_0 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(p0, r8m0),
      @simd.i64x2_extmul_low_i32x4_u(p1, r8ms4),
    )
    let d_0_lo_t0_2 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(p2, r8ms3),
      @simd.i64x2_extmul_low_i32x4_u(p3, r8ms2),
    )
    let d_0_lo_t0_4 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(p4, r8ms1),
      @simd.i64x2_extmul_low_i32x4_u(fl_l0, r4m0),
    )
    let d_0_lo_t0_6 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(fl_l1, r4ms4),
      @simd.i64x2_extmul_low_i32x4_u(fl_l2, r4ms3),
    )
    let d_0_lo_t0_8 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(fl_l3, r4ms2),
      @simd.i64x2_extmul_low_i32x4_u(fl_l4, r4ms1),
    )
    let d_0_lo_t1_0 = @simd.i64x2_add(d_0_lo_t0_0, d_0_lo_t0_2)
    let d_0_lo_t1_2 = @simd.i64x2_add(d_0_lo_t0_4, d_0_lo_t0_6)
    let d_0_lo_t2_0 = @simd.i64x2_add(d_0_lo_t1_0, d_0_lo_t1_2)
    let d_0_lo_t3_0 = @simd.i64x2_add(d_0_lo_t2_0, d_0_lo_t0_8)
    let d_0_lo = d_0_lo_t3_0
    let d_1_lo_t0_0 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(p0, r8m1),
      @simd.i64x2_extmul_low_i32x4_u(p1, r8m0),
    )
    let d_1_lo_t0_2 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(p2, r8ms4),
      @simd.i64x2_extmul_low_i32x4_u(p3, r8ms3),
    )
    let d_1_lo_t0_4 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(p4, r8ms2),
      @simd.i64x2_extmul_low_i32x4_u(fl_l0, r4m1),
    )
    let d_1_lo_t0_6 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(fl_l1, r4m0),
      @simd.i64x2_extmul_low_i32x4_u(fl_l2, r4ms4),
    )
    let d_1_lo_t0_8 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(fl_l3, r4ms3),
      @simd.i64x2_extmul_low_i32x4_u(fl_l4, r4ms2),
    )
    let d_1_lo_t1_0 = @simd.i64x2_add(d_1_lo_t0_0, d_1_lo_t0_2)
    let d_1_lo_t1_2 = @simd.i64x2_add(d_1_lo_t0_4, d_1_lo_t0_6)
    let d_1_lo_t2_0 = @simd.i64x2_add(d_1_lo_t1_0, d_1_lo_t1_2)
    let d_1_lo_t3_0 = @simd.i64x2_add(d_1_lo_t2_0, d_1_lo_t0_8)
    let d_1_lo = d_1_lo_t3_0
    let d_2_lo_t0_0 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(p0, r8m2),
      @simd.i64x2_extmul_low_i32x4_u(p1, r8m1),
    )
    let d_2_lo_t0_2 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(p2, r8m0),
      @simd.i64x2_extmul_low_i32x4_u(p3, r8ms4),
    )
    let d_2_lo_t0_4 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(p4, r8ms3),
      @simd.i64x2_extmul_low_i32x4_u(fl_l0, r4m2),
    )
    let d_2_lo_t0_6 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(fl_l1, r4m1),
      @simd.i64x2_extmul_low_i32x4_u(fl_l2, r4m0),
    )
    let d_2_lo_t0_8 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(fl_l3, r4ms4),
      @simd.i64x2_extmul_low_i32x4_u(fl_l4, r4ms3),
    )
    let d_2_lo_t1_0 = @simd.i64x2_add(d_2_lo_t0_0, d_2_lo_t0_2)
    let d_2_lo_t1_2 = @simd.i64x2_add(d_2_lo_t0_4, d_2_lo_t0_6)
    let d_2_lo_t2_0 = @simd.i64x2_add(d_2_lo_t1_0, d_2_lo_t1_2)
    let d_2_lo_t3_0 = @simd.i64x2_add(d_2_lo_t2_0, d_2_lo_t0_8)
    let d_2_lo = d_2_lo_t3_0
    let d_3_lo_t0_0 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(p0, r8m3),
      @simd.i64x2_extmul_low_i32x4_u(p1, r8m2),
    )
    let d_3_lo_t0_2 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(p2, r8m1),
      @simd.i64x2_extmul_low_i32x4_u(p3, r8m0),
    )
    let d_3_lo_t0_4 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(p4, r8ms4),
      @simd.i64x2_extmul_low_i32x4_u(fl_l0, r4m3),
    )
    let d_3_lo_t0_6 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(fl_l1, r4m2),
      @simd.i64x2_extmul_low_i32x4_u(fl_l2, r4m1),
    )
    let d_3_lo_t0_8 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(fl_l3, r4m0),
      @simd.i64x2_extmul_low_i32x4_u(fl_l4, r4ms4),
    )
    let d_3_lo_t1_0 = @simd.i64x2_add(d_3_lo_t0_0, d_3_lo_t0_2)
    let d_3_lo_t1_2 = @simd.i64x2_add(d_3_lo_t0_4, d_3_lo_t0_6)
    let d_3_lo_t2_0 = @simd.i64x2_add(d_3_lo_t1_0, d_3_lo_t1_2)
    let d_3_lo_t3_0 = @simd.i64x2_add(d_3_lo_t2_0, d_3_lo_t0_8)
    let d_3_lo = d_3_lo_t3_0
    let d_4_lo_t0_0 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(p0, r8m4),
      @simd.i64x2_extmul_low_i32x4_u(p1, r8m3),
    )
    let d_4_lo_t0_2 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(p2, r8m2),
      @simd.i64x2_extmul_low_i32x4_u(p3, r8m1),
    )
    let d_4_lo_t0_4 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(p4, r8m0),
      @simd.i64x2_extmul_low_i32x4_u(fl_l0, r4m4),
    )
    let d_4_lo_t0_6 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(fl_l1, r4m3),
      @simd.i64x2_extmul_low_i32x4_u(fl_l2, r4m2),
    )
    let d_4_lo_t0_8 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(fl_l3, r4m1),
      @simd.i64x2_extmul_low_i32x4_u(fl_l4, r4m0),
    )
    let d_4_lo_t1_0 = @simd.i64x2_add(d_4_lo_t0_0, d_4_lo_t0_2)
    let d_4_lo_t1_2 = @simd.i64x2_add(d_4_lo_t0_4, d_4_lo_t0_6)
    let d_4_lo_t2_0 = @simd.i64x2_add(d_4_lo_t1_0, d_4_lo_t1_2)
    let d_4_lo_t3_0 = @simd.i64x2_add(d_4_lo_t2_0, d_4_lo_t0_8)
    let d_4_lo = d_4_lo_t3_0
    let d_0_hi_t0_0 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(p0, r8m0),
      @simd.i64x2_extmul_high_i32x4_u(p1, r8ms4),
    )
    let d_0_hi_t0_2 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(p2, r8ms3),
      @simd.i64x2_extmul_high_i32x4_u(p3, r8ms2),
    )
    let d_0_hi_t0_4 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(p4, r8ms1),
      @simd.i64x2_extmul_high_i32x4_u(fl_l0, r4m0),
    )
    let d_0_hi_t0_6 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(fl_l1, r4ms4),
      @simd.i64x2_extmul_high_i32x4_u(fl_l2, r4ms3),
    )
    let d_0_hi_t0_8 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(fl_l3, r4ms2),
      @simd.i64x2_extmul_high_i32x4_u(fl_l4, r4ms1),
    )
    let d_0_hi_t1_0 = @simd.i64x2_add(d_0_hi_t0_0, d_0_hi_t0_2)
    let d_0_hi_t1_2 = @simd.i64x2_add(d_0_hi_t0_4, d_0_hi_t0_6)
    let d_0_hi_t2_0 = @simd.i64x2_add(d_0_hi_t1_0, d_0_hi_t1_2)
    let d_0_hi_t3_0 = @simd.i64x2_add(d_0_hi_t2_0, d_0_hi_t0_8)
    let d_0_hi = d_0_hi_t3_0
    let d_1_hi_t0_0 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(p0, r8m1),
      @simd.i64x2_extmul_high_i32x4_u(p1, r8m0),
    )
    let d_1_hi_t0_2 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(p2, r8ms4),
      @simd.i64x2_extmul_high_i32x4_u(p3, r8ms3),
    )
    let d_1_hi_t0_4 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(p4, r8ms2),
      @simd.i64x2_extmul_high_i32x4_u(fl_l0, r4m1),
    )
    let d_1_hi_t0_6 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(fl_l1, r4m0),
      @simd.i64x2_extmul_high_i32x4_u(fl_l2, r4ms4),
    )
    let d_1_hi_t0_8 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(fl_l3, r4ms3),
      @simd.i64x2_extmul_high_i32x4_u(fl_l4, r4ms2),
    )
    let d_1_hi_t1_0 = @simd.i64x2_add(d_1_hi_t0_0, d_1_hi_t0_2)
    let d_1_hi_t1_2 = @simd.i64x2_add(d_1_hi_t0_4, d_1_hi_t0_6)
    let d_1_hi_t2_0 = @simd.i64x2_add(d_1_hi_t1_0, d_1_hi_t1_2)
    let d_1_hi_t3_0 = @simd.i64x2_add(d_1_hi_t2_0, d_1_hi_t0_8)
    let d_1_hi = d_1_hi_t3_0
    let d_2_hi_t0_0 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(p0, r8m2),
      @simd.i64x2_extmul_high_i32x4_u(p1, r8m1),
    )
    let d_2_hi_t0_2 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(p2, r8m0),
      @simd.i64x2_extmul_high_i32x4_u(p3, r8ms4),
    )
    let d_2_hi_t0_4 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(p4, r8ms3),
      @simd.i64x2_extmul_high_i32x4_u(fl_l0, r4m2),
    )
    let d_2_hi_t0_6 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(fl_l1, r4m1),
      @simd.i64x2_extmul_high_i32x4_u(fl_l2, r4m0),
    )
    let d_2_hi_t0_8 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(fl_l3, r4ms4),
      @simd.i64x2_extmul_high_i32x4_u(fl_l4, r4ms3),
    )
    let d_2_hi_t1_0 = @simd.i64x2_add(d_2_hi_t0_0, d_2_hi_t0_2)
    let d_2_hi_t1_2 = @simd.i64x2_add(d_2_hi_t0_4, d_2_hi_t0_6)
    let d_2_hi_t2_0 = @simd.i64x2_add(d_2_hi_t1_0, d_2_hi_t1_2)
    let d_2_hi_t3_0 = @simd.i64x2_add(d_2_hi_t2_0, d_2_hi_t0_8)
    let d_2_hi = d_2_hi_t3_0
    let d_3_hi_t0_0 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(p0, r8m3),
      @simd.i64x2_extmul_high_i32x4_u(p1, r8m2),
    )
    let d_3_hi_t0_2 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(p2, r8m1),
      @simd.i64x2_extmul_high_i32x4_u(p3, r8m0),
    )
    let d_3_hi_t0_4 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(p4, r8ms4),
      @simd.i64x2_extmul_high_i32x4_u(fl_l0, r4m3),
    )
    let d_3_hi_t0_6 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(fl_l1, r4m2),
      @simd.i64x2_extmul_high_i32x4_u(fl_l2, r4m1),
    )
    let d_3_hi_t0_8 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(fl_l3, r4m0),
      @simd.i64x2_extmul_high_i32x4_u(fl_l4, r4ms4),
    )
    let d_3_hi_t1_0 = @simd.i64x2_add(d_3_hi_t0_0, d_3_hi_t0_2)
    let d_3_hi_t1_2 = @simd.i64x2_add(d_3_hi_t0_4, d_3_hi_t0_6)
    let d_3_hi_t2_0 = @simd.i64x2_add(d_3_hi_t1_0, d_3_hi_t1_2)
    let d_3_hi_t3_0 = @simd.i64x2_add(d_3_hi_t2_0, d_3_hi_t0_8)
    let d_3_hi = d_3_hi_t3_0
    let d_4_hi_t0_0 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(p0, r8m4),
      @simd.i64x2_extmul_high_i32x4_u(p1, r8m3),
    )
    let d_4_hi_t0_2 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(p2, r8m2),
      @simd.i64x2_extmul_high_i32x4_u(p3, r8m1),
    )
    let d_4_hi_t0_4 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(p4, r8m0),
      @simd.i64x2_extmul_high_i32x4_u(fl_l0, r4m4),
    )
    let d_4_hi_t0_6 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(fl_l1, r4m3),
      @simd.i64x2_extmul_high_i32x4_u(fl_l2, r4m2),
    )
    let d_4_hi_t0_8 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(fl_l3, r4m1),
      @simd.i64x2_extmul_high_i32x4_u(fl_l4, r4m0),
    )
    let d_4_hi_t1_0 = @simd.i64x2_add(d_4_hi_t0_0, d_4_hi_t0_2)
    let d_4_hi_t1_2 = @simd.i64x2_add(d_4_hi_t0_4, d_4_hi_t0_6)
    let d_4_hi_t2_0 = @simd.i64x2_add(d_4_hi_t1_0, d_4_hi_t1_2)
    let d_4_hi_t3_0 = @simd.i64x2_add(d_4_hi_t2_0, d_4_hi_t0_8)
    let d_4_hi = d_4_hi_t3_0
    let d_d4_lo = @simd.i64x2_add(d_4_lo, @simd.i64x2_shr_u(d_3_lo, 26))
    let d_h3_lo = @simd.v128_and_(d_3_lo, mask26_64)
    let d_d1_lo = @simd.i64x2_add(d_1_lo, @simd.i64x2_shr_u(d_0_lo, 26))
    let d_h0_lo = @simd.v128_and_(d_0_lo, mask26_64)
    let d_c4_lo = @simd.i64x2_shr_u(d_d4_lo, 26)
    let d_h4_lo = @simd.v128_and_(d_d4_lo, mask26_64)
    let d_h0_lo = @simd.i64x2_add(
      d_h0_lo,
      @simd.i64x2_add(d_c4_lo, @simd.i64x2_shl(d_c4_lo, 2)),
    )
    let d_d2_lo = @simd.i64x2_add(d_2_lo, @simd.i64x2_shr_u(d_d1_lo, 26))
    let d_h1_lo = @simd.v128_and_(d_d1_lo, mask26_64)
    let d_h3_lo = @simd.i64x2_add(d_h3_lo, @simd.i64x2_shr_u(d_d2_lo, 26))
    let d_h2_lo = @simd.v128_and_(d_d2_lo, mask26_64)
    let d_h1_lo = @simd.i64x2_add(d_h1_lo, @simd.i64x2_shr_u(d_h0_lo, 26))
    let d_h0_lo = @simd.v128_and_(d_h0_lo, mask26_64)
    let d_h4_lo = @simd.i64x2_add(d_h4_lo, @simd.i64x2_shr_u(d_h3_lo, 26))
    let d_h3_lo = @simd.v128_and_(d_h3_lo, mask26_64)
    let d_d4_hi = @simd.i64x2_add(d_4_hi, @simd.i64x2_shr_u(d_3_hi, 26))
    let d_h3_hi = @simd.v128_and_(d_3_hi, mask26_64)
    let d_d1_hi = @simd.i64x2_add(d_1_hi, @simd.i64x2_shr_u(d_0_hi, 26))
    let d_h0_hi = @simd.v128_and_(d_0_hi, mask26_64)
    let d_c4_hi = @simd.i64x2_shr_u(d_d4_hi, 26)
    let d_h4_hi = @simd.v128_and_(d_d4_hi, mask26_64)
    let d_h0_hi = @simd.i64x2_add(
      d_h0_hi,
      @simd.i64x2_add(d_c4_hi, @simd.i64x2_shl(d_c4_hi, 2)),
    )
    let d_d2_hi = @simd.i64x2_add(d_2_hi, @simd.i64x2_shr_u(d_d1_hi, 26))
    let d_h1_hi = @simd.v128_and_(d_d1_hi, mask26_64)
    let d_h3_hi = @simd.i64x2_add(d_h3_hi, @simd.i64x2_shr_u(d_d2_hi, 26))
    let d_h2_hi = @simd.v128_and_(d_d2_hi, mask26_64)
    let d_h1_hi = @simd.i64x2_add(d_h1_hi, @simd.i64x2_shr_u(d_h0_hi, 26))
    let d_h0_hi = @simd.v128_and_(d_h0_hi, mask26_64)
    let d_h4_hi = @simd.i64x2_add(d_h4_hi, @simd.i64x2_shr_u(d_h3_hi, 26))
    let d_h3_hi = @simd.v128_and_(d_h3_hi, mask26_64)
    let q0 = @simd.i8x16_shuffle(
      d_h0_lo, d_h0_hi, 0, 1, 2, 3, 8, 9, 10, 11, 16, 17, 18, 19, 24, 25, 26, 27,
    )
    let q1 = @simd.i8x16_shuffle(
      d_h1_lo, d_h1_hi, 0, 1, 2, 3, 8, 9, 10, 11, 16, 17, 18, 19, 24, 25, 26, 27,
    )
    let q2 = @simd.i8x16_shuffle(
      d_h2_lo, d_h2_hi, 0, 1, 2, 3, 8, 9, 10, 11, 16, 17, 18, 19, 24, 25, 26, 27,
    )
    let q3 = @simd.i8x16_shuffle(
      d_h3_lo, d_h3_hi, 0, 1, 2, 3, 8, 9, 10, 11, 16, 17, 18, 19, 24, 25, 26, 27,
    )
    let q4 = @simd.i8x16_shuffle(
      d_h4_lo, d_h4_hi, 0, 1, 2, 3, 8, 9, 10, 11, 16, 17, 18, 19, 24, 25, 26, 27,
    )
    p0 = @simd.i32x4_add(q0, sl_l0)
    p1 = @simd.i32x4_add(q1, sl_l1)
    p2 = @simd.i32x4_add(q2, sl_l2)
    p3 = @simd.i32x4_add(q3, sl_l3)
    p4 = @simd.i32x4_add(q4, sl_l4)
    off += 128
    rem -= 2
  }
  if rem == 1 {
    let tl_b0 = @simd.v128_load(fa, off + 0)
    let tl_b1 = @simd.v128_load(fa, off + 16)
    let tl_b2 = @simd.v128_load(fa, off + 32)
    let tl_b3 = @simd.v128_load(fa, off + 48)
    let tl_a0 = @simd.i8x16_shuffle(
      tl_b0, tl_b1, 0, 1, 2, 3, 16, 17, 18, 19, 4, 5, 6, 7, 20, 21, 22, 23,
    )
    let tl_a1 = @simd.i8x16_shuffle(
      tl_b0, tl_b1, 8, 9, 10, 11, 24, 25, 26, 27, 12, 13, 14, 15, 28, 29, 30, 31,
    )
    let tl_a2 = @simd.i8x16_shuffle(
      tl_b2, tl_b3, 0, 1, 2, 3, 16, 17, 18, 19, 4, 5, 6, 7, 20, 21, 22, 23,
    )
    let tl_a3 = @simd.i8x16_shuffle(
      tl_b2, tl_b3, 8, 9, 10, 11, 24, 25, 26, 27, 12, 13, 14, 15, 28, 29, 30, 31,
    )
    let tl_w0 = @simd.i8x16_shuffle(
      tl_a0, tl_a2, 0, 1, 2, 3, 4, 5, 6, 7, 16, 17, 18, 19, 20, 21, 22, 23,
    )
    let tl_w1 = @simd.i8x16_shuffle(
      tl_a0, tl_a2, 8, 9, 10, 11, 12, 13, 14, 15, 24, 25, 26, 27, 28, 29, 30, 31,
    )
    let tl_w2 = @simd.i8x16_shuffle(
      tl_a1, tl_a3, 0, 1, 2, 3, 4, 5, 6, 7, 16, 17, 18, 19, 20, 21, 22, 23,
    )
    let tl_w3 = @simd.i8x16_shuffle(
      tl_a1, tl_a3, 8, 9, 10, 11, 12, 13, 14, 15, 24, 25, 26, 27, 28, 29, 30, 31,
    )
    let tl_l0 = @simd.v128_and_(tl_w0, mask26_32)
    let tl_l1 = @simd.v128_and_(
      @simd.v128_or_(@simd.i32x4_shr_u(tl_w0, 26), @simd.i32x4_shl(tl_w1, 6)),
      mask26_32,
    )
    let tl_l2 = @simd.v128_and_(
      @simd.v128_or_(@simd.i32x4_shr_u(tl_w1, 20), @simd.i32x4_shl(tl_w2, 12)),
      mask26_32,
    )
    let tl_l3 = @simd.v128_and_(
      @simd.v128_or_(@simd.i32x4_shr_u(tl_w2, 14), @simd.i32x4_shl(tl_w3, 18)),
      mask26_32,
    )
    let tl_l4 = @simd.v128_or_(@simd.i32x4_shr_u(tl_w3, 8), hibit_vec)
    let e_0_lo_t0_0 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(p0, r4m0),
      @simd.i64x2_extmul_low_i32x4_u(p1, r4ms4),
    )
    let e_0_lo_t0_2 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(p2, r4ms3),
      @simd.i64x2_extmul_low_i32x4_u(p3, r4ms2),
    )
    let e_0_lo_t1_0 = @simd.i64x2_add(e_0_lo_t0_0, e_0_lo_t0_2)
    let e_0_lo_t2_0 = @simd.i64x2_add(
      e_0_lo_t1_0,
      @simd.i64x2_extmul_low_i32x4_u(p4, r4ms1),
    )
    let e_0_lo = e_0_lo_t2_0
    let e_1_lo_t0_0 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(p0, r4m1),
      @simd.i64x2_extmul_low_i32x4_u(p1, r4m0),
    )
    let e_1_lo_t0_2 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(p2, r4ms4),
      @simd.i64x2_extmul_low_i32x4_u(p3, r4ms3),
    )
    let e_1_lo_t1_0 = @simd.i64x2_add(e_1_lo_t0_0, e_1_lo_t0_2)
    let e_1_lo_t2_0 = @simd.i64x2_add(
      e_1_lo_t1_0,
      @simd.i64x2_extmul_low_i32x4_u(p4, r4ms2),
    )
    let e_1_lo = e_1_lo_t2_0
    let e_2_lo_t0_0 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(p0, r4m2),
      @simd.i64x2_extmul_low_i32x4_u(p1, r4m1),
    )
    let e_2_lo_t0_2 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(p2, r4m0),
      @simd.i64x2_extmul_low_i32x4_u(p3, r4ms4),
    )
    let e_2_lo_t1_0 = @simd.i64x2_add(e_2_lo_t0_0, e_2_lo_t0_2)
    let e_2_lo_t2_0 = @simd.i64x2_add(
      e_2_lo_t1_0,
      @simd.i64x2_extmul_low_i32x4_u(p4, r4ms3),
    )
    let e_2_lo = e_2_lo_t2_0
    let e_3_lo_t0_0 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(p0, r4m3),
      @simd.i64x2_extmul_low_i32x4_u(p1, r4m2),
    )
    let e_3_lo_t0_2 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(p2, r4m1),
      @simd.i64x2_extmul_low_i32x4_u(p3, r4m0),
    )
    let e_3_lo_t1_0 = @simd.i64x2_add(e_3_lo_t0_0, e_3_lo_t0_2)
    let e_3_lo_t2_0 = @simd.i64x2_add(
      e_3_lo_t1_0,
      @simd.i64x2_extmul_low_i32x4_u(p4, r4ms4),
    )
    let e_3_lo = e_3_lo_t2_0
    let e_4_lo_t0_0 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(p0, r4m4),
      @simd.i64x2_extmul_low_i32x4_u(p1, r4m3),
    )
    let e_4_lo_t0_2 = @simd.i64x2_add(
      @simd.i64x2_extmul_low_i32x4_u(p2, r4m2),
      @simd.i64x2_extmul_low_i32x4_u(p3, r4m1),
    )
    let e_4_lo_t1_0 = @simd.i64x2_add(e_4_lo_t0_0, e_4_lo_t0_2)
    let e_4_lo_t2_0 = @simd.i64x2_add(
      e_4_lo_t1_0,
      @simd.i64x2_extmul_low_i32x4_u(p4, r4m0),
    )
    let e_4_lo = e_4_lo_t2_0
    let e_0_hi_t0_0 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(p0, r4m0),
      @simd.i64x2_extmul_high_i32x4_u(p1, r4ms4),
    )
    let e_0_hi_t0_2 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(p2, r4ms3),
      @simd.i64x2_extmul_high_i32x4_u(p3, r4ms2),
    )
    let e_0_hi_t1_0 = @simd.i64x2_add(e_0_hi_t0_0, e_0_hi_t0_2)
    let e_0_hi_t2_0 = @simd.i64x2_add(
      e_0_hi_t1_0,
      @simd.i64x2_extmul_high_i32x4_u(p4, r4ms1),
    )
    let e_0_hi = e_0_hi_t2_0
    let e_1_hi_t0_0 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(p0, r4m1),
      @simd.i64x2_extmul_high_i32x4_u(p1, r4m0),
    )
    let e_1_hi_t0_2 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(p2, r4ms4),
      @simd.i64x2_extmul_high_i32x4_u(p3, r4ms3),
    )
    let e_1_hi_t1_0 = @simd.i64x2_add(e_1_hi_t0_0, e_1_hi_t0_2)
    let e_1_hi_t2_0 = @simd.i64x2_add(
      e_1_hi_t1_0,
      @simd.i64x2_extmul_high_i32x4_u(p4, r4ms2),
    )
    let e_1_hi = e_1_hi_t2_0
    let e_2_hi_t0_0 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(p0, r4m2),
      @simd.i64x2_extmul_high_i32x4_u(p1, r4m1),
    )
    let e_2_hi_t0_2 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(p2, r4m0),
      @simd.i64x2_extmul_high_i32x4_u(p3, r4ms4),
    )
    let e_2_hi_t1_0 = @simd.i64x2_add(e_2_hi_t0_0, e_2_hi_t0_2)
    let e_2_hi_t2_0 = @simd.i64x2_add(
      e_2_hi_t1_0,
      @simd.i64x2_extmul_high_i32x4_u(p4, r4ms3),
    )
    let e_2_hi = e_2_hi_t2_0
    let e_3_hi_t0_0 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(p0, r4m3),
      @simd.i64x2_extmul_high_i32x4_u(p1, r4m2),
    )
    let e_3_hi_t0_2 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(p2, r4m1),
      @simd.i64x2_extmul_high_i32x4_u(p3, r4m0),
    )
    let e_3_hi_t1_0 = @simd.i64x2_add(e_3_hi_t0_0, e_3_hi_t0_2)
    let e_3_hi_t2_0 = @simd.i64x2_add(
      e_3_hi_t1_0,
      @simd.i64x2_extmul_high_i32x4_u(p4, r4ms4),
    )
    let e_3_hi = e_3_hi_t2_0
    let e_4_hi_t0_0 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(p0, r4m4),
      @simd.i64x2_extmul_high_i32x4_u(p1, r4m3),
    )
    let e_4_hi_t0_2 = @simd.i64x2_add(
      @simd.i64x2_extmul_high_i32x4_u(p2, r4m2),
      @simd.i64x2_extmul_high_i32x4_u(p3, r4m1),
    )
    let e_4_hi_t1_0 = @simd.i64x2_add(e_4_hi_t0_0, e_4_hi_t0_2)
    let e_4_hi_t2_0 = @simd.i64x2_add(
      e_4_hi_t1_0,
      @simd.i64x2_extmul_high_i32x4_u(p4, r4m0),
    )
    let e_4_hi = e_4_hi_t2_0
    let e_d4_lo = @simd.i64x2_add(e_4_lo, @simd.i64x2_shr_u(e_3_lo, 26))
    let e_h3_lo = @simd.v128_and_(e_3_lo, mask26_64)
    let e_d1_lo = @simd.i64x2_add(e_1_lo, @simd.i64x2_shr_u(e_0_lo, 26))
    let e_h0_lo = @simd.v128_and_(e_0_lo, mask26_64)
    let e_c4_lo = @simd.i64x2_shr_u(e_d4_lo, 26)
    let e_h4_lo = @simd.v128_and_(e_d4_lo, mask26_64)
    let e_h0_lo = @simd.i64x2_add(
      e_h0_lo,
      @simd.i64x2_add(e_c4_lo, @simd.i64x2_shl(e_c4_lo, 2)),
    )
    let e_d2_lo = @simd.i64x2_add(e_2_lo, @simd.i64x2_shr_u(e_d1_lo, 26))
    let e_h1_lo = @simd.v128_and_(e_d1_lo, mask26_64)
    let e_h3_lo = @simd.i64x2_add(e_h3_lo, @simd.i64x2_shr_u(e_d2_lo, 26))
    let e_h2_lo = @simd.v128_and_(e_d2_lo, mask26_64)
    let e_h1_lo = @simd.i64x2_add(e_h1_lo, @simd.i64x2_shr_u(e_h0_lo, 26))
    let e_h0_lo = @simd.v128_and_(e_h0_lo, mask26_64)
    let e_h4_lo = @simd.i64x2_add(e_h4_lo, @simd.i64x2_shr_u(e_h3_lo, 26))
    let e_h3_lo = @simd.v128_and_(e_h3_lo, mask26_64)
    let e_d4_hi = @simd.i64x2_add(e_4_hi, @simd.i64x2_shr_u(e_3_hi, 26))
    let e_h3_hi = @simd.v128_and_(e_3_hi, mask26_64)
    let e_d1_hi = @simd.i64x2_add(e_1_hi, @simd.i64x2_shr_u(e_0_hi, 26))
    let e_h0_hi = @simd.v128_and_(e_0_hi, mask26_64)
    let e_c4_hi = @simd.i64x2_shr_u(e_d4_hi, 26)
    let e_h4_hi = @simd.v128_and_(e_d4_hi, mask26_64)
    let e_h0_hi = @simd.i64x2_add(
      e_h0_hi,
      @simd.i64x2_add(e_c4_hi, @simd.i64x2_shl(e_c4_hi, 2)),
    )
    let e_d2_hi = @simd.i64x2_add(e_2_hi, @simd.i64x2_shr_u(e_d1_hi, 26))
    let e_h1_hi = @simd.v128_and_(e_d1_hi, mask26_64)
    let e_h3_hi = @simd.i64x2_add(e_h3_hi, @simd.i64x2_shr_u(e_d2_hi, 26))
    let e_h2_hi = @simd.v128_and_(e_d2_hi, mask26_64)
    let e_h1_hi = @simd.i64x2_add(e_h1_hi, @simd.i64x2_shr_u(e_h0_hi, 26))
    let e_h0_hi = @simd.v128_and_(e_h0_hi, mask26_64)
    let e_h4_hi = @simd.i64x2_add(e_h4_hi, @simd.i64x2_shr_u(e_h3_hi, 26))
    let e_h3_hi = @simd.v128_and_(e_h3_hi, mask26_64)
    let tq0 = @simd.i8x16_shuffle(
      e_h0_lo, e_h0_hi, 0, 1, 2, 3, 8, 9, 10, 11, 16, 17, 18, 19, 24, 25, 26, 27,
    )
    let tq1 = @simd.i8x16_shuffle(
      e_h1_lo, e_h1_hi, 0, 1, 2, 3, 8, 9, 10, 11, 16, 17, 18, 19, 24, 25, 26, 27,
    )
    let tq2 = @simd.i8x16_shuffle(
      e_h2_lo, e_h2_hi, 0, 1, 2, 3, 8, 9, 10, 11, 16, 17, 18, 19, 24, 25, 26, 27,
    )
    let tq3 = @simd.i8x16_shuffle(
      e_h3_lo, e_h3_hi, 0, 1, 2, 3, 8, 9, 10, 11, 16, 17, 18, 19, 24, 25, 26, 27,
    )
    let tq4 = @simd.i8x16_shuffle(
      e_h4_lo, e_h4_hi, 0, 1, 2, 3, 8, 9, 10, 11, 16, 17, 18, 19, 24, 25, 26, 27,
    )
    p0 = @simd.i32x4_add(tq0, tl_l0)
    p1 = @simd.i32x4_add(tq1, tl_l1)
    p2 = @simd.i32x4_add(tq2, tl_l2)
    p3 = @simd.i32x4_add(tq3, tl_l3)
    p4 = @simd.i32x4_add(tq4, tl_l4)
  }
  lanes.unsafe_set(0, @simd.i32x4_extract_lane(p0, 0))
  lanes.unsafe_set(1, @simd.i32x4_extract_lane(p0, 1))
  lanes.unsafe_set(2, @simd.i32x4_extract_lane(p0, 2))
  lanes.unsafe_set(3, @simd.i32x4_extract_lane(p0, 3))
  lanes.unsafe_set(4, @simd.i32x4_extract_lane(p1, 0))
  lanes.unsafe_set(5, @simd.i32x4_extract_lane(p1, 1))
  lanes.unsafe_set(6, @simd.i32x4_extract_lane(p1, 2))
  lanes.unsafe_set(7, @simd.i32x4_extract_lane(p1, 3))
  lanes.unsafe_set(8, @simd.i32x4_extract_lane(p2, 0))
  lanes.unsafe_set(9, @simd.i32x4_extract_lane(p2, 1))
  lanes.unsafe_set(10, @simd.i32x4_extract_lane(p2, 2))
  lanes.unsafe_set(11, @simd.i32x4_extract_lane(p2, 3))
  lanes.unsafe_set(12, @simd.i32x4_extract_lane(p3, 0))
  lanes.unsafe_set(13, @simd.i32x4_extract_lane(p3, 1))
  lanes.unsafe_set(14, @simd.i32x4_extract_lane(p3, 2))
  lanes.unsafe_set(15, @simd.i32x4_extract_lane(p3, 3))
  lanes.unsafe_set(16, @simd.i32x4_extract_lane(p4, 0))
  lanes.unsafe_set(17, @simd.i32x4_extract_lane(p4, 1))
  lanes.unsafe_set(18, @simd.i32x4_extract_lane(p4, 2))
  lanes.unsafe_set(19, @simd.i32x4_extract_lane(p4, 3))
  started
}
