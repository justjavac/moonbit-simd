// Shared four-lane merge and vector byte-array view helpers for SIMD backends.

///|
/// Reinterprets immutable `Bytes` as `FixedArray[Byte]` (zero-copy `%identity`) for
/// read-only `@simd` vector loads on `native` and linear-memory `wasm` (same cast as
/// core `sha512_simd` and sibling `blake2`/`sha256` SIMD loaders). Never written through.
fn bytes_as_fixedarray(data : Bytes) -> FixedArray[Byte] = "%identity"

///|
/// Merges four SIMD polynomial lanes `lanes` down to one reduced 5x26 accumulator.
///
/// Uses upstream `Merger` weights `(R^4, R^3, R^2, R)` where lane 0 holds the oldest
/// stream (`R^4` weight) and lane 3 the newest (`R` weight): with 4-lane step
/// `P <-- R^4*P + blocks`, merging computes `R^4*p0 + R^3*p1 + R^2*p2 + R*p3`
/// (`simd.rs` `merge` doc, `neon/helpers.rs` `Multiplier4x130::spaced`). Each lane's
/// five unreduced limb products are summed across lanes into `UInt64` scalars (each
/// limb sum below `2^59.5`, well inside `UInt64`) and reduced by the scalar carry
/// chain into `out_h`. Only called once per `digest` when lanes were initialized.
fn simd_merge_lanes_into(
  lanes : FixedArray[UInt32],
  mults : FixedArray[UInt32],
  out_h : FixedArray[UInt64],
) -> Unit {
  let p0 = @simd.i32x4_replace_lane(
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
  let p1 = @simd.i32x4_replace_lane(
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
  let p2 = @simd.i32x4_replace_lane(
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
  let p3 = @simd.i32x4_replace_lane(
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
  let p4 = @simd.i32x4_replace_lane(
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
  let mer0 = @simd.i32x4_replace_lane(
    @simd.i32x4_replace_lane(
      @simd.i32x4_replace_lane(
        @simd.i32x4_splat(mults.unsafe_get(15)),
        mults.unsafe_get(10),
        1,
      ),
      mults.unsafe_get(5),
      2,
    ),
    mults.unsafe_get(0),
    3,
  )
  let mer1 = @simd.i32x4_replace_lane(
    @simd.i32x4_replace_lane(
      @simd.i32x4_replace_lane(
        @simd.i32x4_splat(mults.unsafe_get(16)),
        mults.unsafe_get(11),
        1,
      ),
      mults.unsafe_get(6),
      2,
    ),
    mults.unsafe_get(1),
    3,
  )
  let mer2 = @simd.i32x4_replace_lane(
    @simd.i32x4_replace_lane(
      @simd.i32x4_replace_lane(
        @simd.i32x4_splat(mults.unsafe_get(17)),
        mults.unsafe_get(12),
        1,
      ),
      mults.unsafe_get(7),
      2,
    ),
    mults.unsafe_get(2),
    3,
  )
  let mer3 = @simd.i32x4_replace_lane(
    @simd.i32x4_replace_lane(
      @simd.i32x4_replace_lane(
        @simd.i32x4_splat(mults.unsafe_get(18)),
        mults.unsafe_get(13),
        1,
      ),
      mults.unsafe_get(8),
      2,
    ),
    mults.unsafe_get(3),
    3,
  )
  let mer4 = @simd.i32x4_replace_lane(
    @simd.i32x4_replace_lane(
      @simd.i32x4_replace_lane(
        @simd.i32x4_splat(mults.unsafe_get(19)),
        mults.unsafe_get(14),
        1,
      ),
      mults.unsafe_get(9),
      2,
    ),
    mults.unsafe_get(4),
    3,
  )
  let mers1 = @simd.i32x4_replace_lane(
    @simd.i32x4_replace_lane(
      @simd.i32x4_replace_lane(
        @simd.i32x4_splat(mults.unsafe_get(16) * 5U),
        mults.unsafe_get(11) * 5U,
        1,
      ),
      mults.unsafe_get(6) * 5U,
      2,
    ),
    mults.unsafe_get(1) * 5U,
    3,
  )
  let mers2 = @simd.i32x4_replace_lane(
    @simd.i32x4_replace_lane(
      @simd.i32x4_replace_lane(
        @simd.i32x4_splat(mults.unsafe_get(17) * 5U),
        mults.unsafe_get(12) * 5U,
        1,
      ),
      mults.unsafe_get(7) * 5U,
      2,
    ),
    mults.unsafe_get(2) * 5U,
    3,
  )
  let mers3 = @simd.i32x4_replace_lane(
    @simd.i32x4_replace_lane(
      @simd.i32x4_replace_lane(
        @simd.i32x4_splat(mults.unsafe_get(18) * 5U),
        mults.unsafe_get(13) * 5U,
        1,
      ),
      mults.unsafe_get(8) * 5U,
      2,
    ),
    mults.unsafe_get(3) * 5U,
    3,
  )
  let mers4 = @simd.i32x4_replace_lane(
    @simd.i32x4_replace_lane(
      @simd.i32x4_replace_lane(
        @simd.i32x4_splat(mults.unsafe_get(19) * 5U),
        mults.unsafe_get(14) * 5U,
        1,
      ),
      mults.unsafe_get(9) * 5U,
      2,
    ),
    mults.unsafe_get(4) * 5U,
    3,
  )
  let m_0_lo_t0_0 = @simd.i64x2_add(
    @simd.i64x2_extmul_low_i32x4_u(p0, mer0),
    @simd.i64x2_extmul_low_i32x4_u(p1, mers4),
  )
  let m_0_lo_t0_2 = @simd.i64x2_add(
    @simd.i64x2_extmul_low_i32x4_u(p2, mers3),
    @simd.i64x2_extmul_low_i32x4_u(p3, mers2),
  )
  let m_0_lo_t1_0 = @simd.i64x2_add(m_0_lo_t0_0, m_0_lo_t0_2)
  let m_0_lo_t2_0 = @simd.i64x2_add(
    m_0_lo_t1_0,
    @simd.i64x2_extmul_low_i32x4_u(p4, mers1),
  )
  let m_0_lo = m_0_lo_t2_0
  let m_1_lo_t0_0 = @simd.i64x2_add(
    @simd.i64x2_extmul_low_i32x4_u(p0, mer1),
    @simd.i64x2_extmul_low_i32x4_u(p1, mer0),
  )
  let m_1_lo_t0_2 = @simd.i64x2_add(
    @simd.i64x2_extmul_low_i32x4_u(p2, mers4),
    @simd.i64x2_extmul_low_i32x4_u(p3, mers3),
  )
  let m_1_lo_t1_0 = @simd.i64x2_add(m_1_lo_t0_0, m_1_lo_t0_2)
  let m_1_lo_t2_0 = @simd.i64x2_add(
    m_1_lo_t1_0,
    @simd.i64x2_extmul_low_i32x4_u(p4, mers2),
  )
  let m_1_lo = m_1_lo_t2_0
  let m_2_lo_t0_0 = @simd.i64x2_add(
    @simd.i64x2_extmul_low_i32x4_u(p0, mer2),
    @simd.i64x2_extmul_low_i32x4_u(p1, mer1),
  )
  let m_2_lo_t0_2 = @simd.i64x2_add(
    @simd.i64x2_extmul_low_i32x4_u(p2, mer0),
    @simd.i64x2_extmul_low_i32x4_u(p3, mers4),
  )
  let m_2_lo_t1_0 = @simd.i64x2_add(m_2_lo_t0_0, m_2_lo_t0_2)
  let m_2_lo_t2_0 = @simd.i64x2_add(
    m_2_lo_t1_0,
    @simd.i64x2_extmul_low_i32x4_u(p4, mers3),
  )
  let m_2_lo = m_2_lo_t2_0
  let m_3_lo_t0_0 = @simd.i64x2_add(
    @simd.i64x2_extmul_low_i32x4_u(p0, mer3),
    @simd.i64x2_extmul_low_i32x4_u(p1, mer2),
  )
  let m_3_lo_t0_2 = @simd.i64x2_add(
    @simd.i64x2_extmul_low_i32x4_u(p2, mer1),
    @simd.i64x2_extmul_low_i32x4_u(p3, mer0),
  )
  let m_3_lo_t1_0 = @simd.i64x2_add(m_3_lo_t0_0, m_3_lo_t0_2)
  let m_3_lo_t2_0 = @simd.i64x2_add(
    m_3_lo_t1_0,
    @simd.i64x2_extmul_low_i32x4_u(p4, mers4),
  )
  let m_3_lo = m_3_lo_t2_0
  let m_4_lo_t0_0 = @simd.i64x2_add(
    @simd.i64x2_extmul_low_i32x4_u(p0, mer4),
    @simd.i64x2_extmul_low_i32x4_u(p1, mer3),
  )
  let m_4_lo_t0_2 = @simd.i64x2_add(
    @simd.i64x2_extmul_low_i32x4_u(p2, mer2),
    @simd.i64x2_extmul_low_i32x4_u(p3, mer1),
  )
  let m_4_lo_t1_0 = @simd.i64x2_add(m_4_lo_t0_0, m_4_lo_t0_2)
  let m_4_lo_t2_0 = @simd.i64x2_add(
    m_4_lo_t1_0,
    @simd.i64x2_extmul_low_i32x4_u(p4, mer0),
  )
  let m_4_lo = m_4_lo_t2_0
  let m_0_hi_t0_0 = @simd.i64x2_add(
    @simd.i64x2_extmul_high_i32x4_u(p0, mer0),
    @simd.i64x2_extmul_high_i32x4_u(p1, mers4),
  )
  let m_0_hi_t0_2 = @simd.i64x2_add(
    @simd.i64x2_extmul_high_i32x4_u(p2, mers3),
    @simd.i64x2_extmul_high_i32x4_u(p3, mers2),
  )
  let m_0_hi_t1_0 = @simd.i64x2_add(m_0_hi_t0_0, m_0_hi_t0_2)
  let m_0_hi_t2_0 = @simd.i64x2_add(
    m_0_hi_t1_0,
    @simd.i64x2_extmul_high_i32x4_u(p4, mers1),
  )
  let m_0_hi = m_0_hi_t2_0
  let m_1_hi_t0_0 = @simd.i64x2_add(
    @simd.i64x2_extmul_high_i32x4_u(p0, mer1),
    @simd.i64x2_extmul_high_i32x4_u(p1, mer0),
  )
  let m_1_hi_t0_2 = @simd.i64x2_add(
    @simd.i64x2_extmul_high_i32x4_u(p2, mers4),
    @simd.i64x2_extmul_high_i32x4_u(p3, mers3),
  )
  let m_1_hi_t1_0 = @simd.i64x2_add(m_1_hi_t0_0, m_1_hi_t0_2)
  let m_1_hi_t2_0 = @simd.i64x2_add(
    m_1_hi_t1_0,
    @simd.i64x2_extmul_high_i32x4_u(p4, mers2),
  )
  let m_1_hi = m_1_hi_t2_0
  let m_2_hi_t0_0 = @simd.i64x2_add(
    @simd.i64x2_extmul_high_i32x4_u(p0, mer2),
    @simd.i64x2_extmul_high_i32x4_u(p1, mer1),
  )
  let m_2_hi_t0_2 = @simd.i64x2_add(
    @simd.i64x2_extmul_high_i32x4_u(p2, mer0),
    @simd.i64x2_extmul_high_i32x4_u(p3, mers4),
  )
  let m_2_hi_t1_0 = @simd.i64x2_add(m_2_hi_t0_0, m_2_hi_t0_2)
  let m_2_hi_t2_0 = @simd.i64x2_add(
    m_2_hi_t1_0,
    @simd.i64x2_extmul_high_i32x4_u(p4, mers3),
  )
  let m_2_hi = m_2_hi_t2_0
  let m_3_hi_t0_0 = @simd.i64x2_add(
    @simd.i64x2_extmul_high_i32x4_u(p0, mer3),
    @simd.i64x2_extmul_high_i32x4_u(p1, mer2),
  )
  let m_3_hi_t0_2 = @simd.i64x2_add(
    @simd.i64x2_extmul_high_i32x4_u(p2, mer1),
    @simd.i64x2_extmul_high_i32x4_u(p3, mer0),
  )
  let m_3_hi_t1_0 = @simd.i64x2_add(m_3_hi_t0_0, m_3_hi_t0_2)
  let m_3_hi_t2_0 = @simd.i64x2_add(
    m_3_hi_t1_0,
    @simd.i64x2_extmul_high_i32x4_u(p4, mers4),
  )
  let m_3_hi = m_3_hi_t2_0
  let m_4_hi_t0_0 = @simd.i64x2_add(
    @simd.i64x2_extmul_high_i32x4_u(p0, mer4),
    @simd.i64x2_extmul_high_i32x4_u(p1, mer3),
  )
  let m_4_hi_t0_2 = @simd.i64x2_add(
    @simd.i64x2_extmul_high_i32x4_u(p2, mer2),
    @simd.i64x2_extmul_high_i32x4_u(p3, mer1),
  )
  let m_4_hi_t1_0 = @simd.i64x2_add(m_4_hi_t0_0, m_4_hi_t0_2)
  let m_4_hi_t2_0 = @simd.i64x2_add(
    m_4_hi_t1_0,
    @simd.i64x2_extmul_high_i32x4_u(p4, mer0),
  )
  let m_4_hi = m_4_hi_t2_0
  let sd0 = @simd.i64x2_extract_lane(m_0_lo, 0) +
    @simd.i64x2_extract_lane(m_0_lo, 1) +
    @simd.i64x2_extract_lane(m_0_hi, 0) +
    @simd.i64x2_extract_lane(m_0_hi, 1)
  let sd1 = @simd.i64x2_extract_lane(m_1_lo, 0) +
    @simd.i64x2_extract_lane(m_1_lo, 1) +
    @simd.i64x2_extract_lane(m_1_hi, 0) +
    @simd.i64x2_extract_lane(m_1_hi, 1)
  let sd2 = @simd.i64x2_extract_lane(m_2_lo, 0) +
    @simd.i64x2_extract_lane(m_2_lo, 1) +
    @simd.i64x2_extract_lane(m_2_hi, 0) +
    @simd.i64x2_extract_lane(m_2_hi, 1)
  let sd3 = @simd.i64x2_extract_lane(m_3_lo, 0) +
    @simd.i64x2_extract_lane(m_3_lo, 1) +
    @simd.i64x2_extract_lane(m_3_hi, 0) +
    @simd.i64x2_extract_lane(m_3_hi, 1)
  let sd4 = @simd.i64x2_extract_lane(m_4_lo, 0) +
    @simd.i64x2_extract_lane(m_4_lo, 1) +
    @simd.i64x2_extract_lane(m_4_hi, 0) +
    @simd.i64x2_extract_lane(m_4_hi, 1)
  let md1 = sd1 + (sd0 >> 26)
  let mh0 = sd0 & LIMB26_MASK
  let md2 = sd2 + (md1 >> 26)
  let mh1 = md1 & LIMB26_MASK
  let md3 = sd3 + (md2 >> 26)
  let mh2 = md2 & LIMB26_MASK
  let md4 = sd4 + (md3 >> 26)
  let mh3 = md3 & LIMB26_MASK
  let mh4 = md4 & LIMB26_MASK
  let mc4 = md4 >> 26
  let mh0 = mh0 + mc4 * 5UL
  let mh1 = mh1 + (mh0 >> 26)
  out_h.unsafe_set(0, mh0 & LIMB26_MASK)
  out_h.unsafe_set(1, mh1)
  out_h.unsafe_set(2, mh2)
  out_h.unsafe_set(3, mh3)
  out_h.unsafe_set(4, mh4)
}
