///|
/// Counts matching leading code units with `V128` loads and XOR reduction.
///
/// Uses `v128_load_i16x8`, `v128_xor`, and `v128_any_true`, which lower without
/// closures on native and as vector instructions on Wasm (unlike `i16x8_eq`,
/// whose core body allocates a closure in native C).
#cfg(any(target="native", target="wasm"))
fn simd_common_prefix(a : StringView, b : StringView, limit : Int32) -> Int32 {
  let a_str = a.data()
  let b_str = b.data()
  let a_off = a.start_offset()
  let b_off = b.start_offset()
  let mut i = 0
  // Caller guarantees `limit <= a.length()` and `limit <= b.length()`, so
  // `limit - i >= 8` avoids Int32 sum overflow and keeps loads inside both strings.
  while limit - i >= 8 {
    let va = @simd.v128_load_i16x8(a_str, a_off + i)
    let vb = @simd.v128_load_i16x8(b_str, b_off + i)
    if @simd.v128_any_true(@simd.v128_xor(va, vb)) {
      for k in 0..<8 {
        if a.unsafe_get(i + k) != b.unsafe_get(i + k) {
          return i + k
        }
      }
    }
    i += 8
  }
  while i < limit && a.unsafe_get(i) == b.unsafe_get(i) {
    i += 1
  }
  i
}

///|
/// Counts matching trailing code units after prefix `p` with `V128` loads.
#cfg(any(target="native", target="wasm"))
fn simd_common_suffix(a : StringView, b : StringView, p : Int32) -> Int32 {
  let limit = a.length().min(b.length()) - p
  let la = a.length()
  let lb = b.length()
  let a_str = a.data()
  let b_str = b.data()
  let a_off = a.start_offset()
  let b_off = b.start_offset()
  let mut s = 0
  // With `limit <= la` and `limit <= lb`, `limit - s >= 8` implies
  // `0 <= la - s - 8 <= la - 8` without Int32 sum overflow, keeping loads in bounds.
  while limit - s >= 8 {
    let va = @simd.v128_load_i16x8(a_str, a_off + la - s - 8)
    let vb = @simd.v128_load_i16x8(b_str, b_off + lb - s - 8)
    if @simd.v128_any_true(@simd.v128_xor(va, vb)) {
      let mut k = 7
      while k >= 0 {
        if a.unsafe_get(la - s - 8 + k) != b.unsafe_get(lb - s - 8 + k) {
          return s + (7 - k)
        }
        k -= 1
      }
    }
    s += 8
  }
  while s < limit && a.unsafe_get(la - 1 - s) == b.unsafe_get(lb - 1 - s) {
    s += 1
  }
  s
}

///|
/// Native/Wasm common-prefix length dispatch (`i16x8` blocks when `simd=true`).
#cfg(any(target="native", target="wasm"))
fn common_prefix_dispatch(
  a : StringView,
  b : StringView,
  limit : Int32,
  simd : Bool,
) -> Int32 {
  if simd {
    simd_common_prefix(a, b, limit)
  } else {
    common_prefix_scalar(a, b, limit)
  }
}

///|
/// Native/Wasm common-suffix length dispatch (`i16x8` blocks when `simd=true`).
#cfg(any(target="native", target="wasm"))
fn common_suffix_dispatch(
  a : StringView,
  b : StringView,
  p : Int32,
  simd : Bool,
) -> Int32 {
  if simd {
    simd_common_suffix(a, b, p)
  } else {
    common_suffix_scalar(a, b, p)
  }
}

///|
/// Moves lane 0 of `t` into lane 1 and zeroes lane 0 without byte swizzle.
#cfg(any(target="native", target="wasm"))
#inline
fn lane0_to_lane1(t : V128) -> V128 {
  @simd.i64x2_const(0UL, @simd.i64x2_extract_lane(t, 0))
}

///|
/// Moves lane 1 of `t` into lane 0 and zeroes lane 1 without byte swizzle.
#cfg(any(target="native", target="wasm"))
#inline
fn lane1_to_lane0(t : V128) -> V128 {
  @simd.i64x2_const(@simd.i64x2_extract_lane(t, 1), 0UL)
}

///|
/// Multi-word Myers kernel packing two 64-bit words per `V128` (`i64x2` lanes).
///
/// Because lane 1's `X` needs lane 0's `HN` bit 63 from the same column, `D0`
/// is evaluated in two stages: stage 1 computes exact lane 0 `D0` to extract
/// `HN` bit 63, and stage 2 computes exact `D0` with carry injected into lane 1.
/// Carries are kept in `V128` vectors and lane moves use `i64x2_const` of `lo`/`hi`
/// extracts so LLVM folds them into vector lane shuffles (no byte shuffle, no
/// scalar arithmetic between lane extract and insert). Distance is recovered
/// once at the end via `n + popcnt(VP) - popcnt(VN)` over the low `m` bits.
#cfg(any(target="native", target="wasm"))
fn myers_multi_simd(
  pm : FixedArray[UInt64],
  stride : Int32,
  rb : FixedArray[Int32],
  m : Int32,
) -> Int32 {
  let nvec = stride >> 1
  let ones_v = @simd.i64x2_splat(0xFFFF_FFFF_FFFF_FFFFUL)
  let zero_v = @simd.i64x2_splat(0UL)
  let vp_vecs = FixedArray::make(nvec, ones_v)
  let vn_vecs = FixedArray::make(nvec, zero_v)
  let n = rb.length()
  let one_in = @simd.i64x2_const(1UL, 0UL)
  for j in 0..<n {
    let row_base = rb.unsafe_get(j)
    let mut hp_in = one_in
    let mut hn_in = zero_v
    // `v < nvec = stride / 2` implies `2*v + 1 < stride`, so both `pm` words at
    // `row_base + 2*v` and `row_base + 2*v + 1` lie inside this row's `stride`
    // words, and `v` indexes `vp_vecs`/`vn_vecs` of length `nvec`.
    for v in 0..<nvec {
      let base = row_base + v * 2
      let x1 = @simd.v128_or_(
        @simd.i64x2_const(pm.unsafe_get(base), pm.unsafe_get(base + 1)),
        hn_in,
      )
      let vp = vp_vecs.unsafe_get(v)
      let vn = vn_vecs.unsafe_get(v)
      let d0_tmp = @simd.v128_or_(
        @simd.v128_or_(
          @simd.v128_xor(@simd.i64x2_add(@simd.v128_and_(x1, vp), vp), vp),
          x1,
        ),
        vn,
      )
      let hn_mid = lane0_to_lane1(
        @simd.i64x2_shr_u(@simd.v128_and_(d0_tmp, vp), 63),
      )
      let x = @simd.v128_or_(x1, hn_mid)
      let d0 = @simd.v128_or_(
        @simd.v128_or_(
          @simd.v128_xor(@simd.i64x2_add(@simd.v128_and_(x, vp), vp), vp),
          x,
        ),
        vn,
      )
      let hp = @simd.v128_or_(vn, @simd.v128_not(@simd.v128_or_(d0, vp)))
      let hn = @simd.v128_and_(d0, vp)
      let hp_top = @simd.i64x2_shr_u(hp, 63)
      let hn_top = @simd.i64x2_shr_u(hn, 63)
      let hp_next = @simd.v128_or_(
        @simd.v128_or_(@simd.i64x2_shl(hp, 1), lane0_to_lane1(hp_top)),
        hp_in,
      )
      let hn_next = @simd.v128_or_(
        @simd.v128_or_(@simd.i64x2_shl(hn, 1), lane0_to_lane1(hn_top)),
        hn_in,
      )
      vp_vecs.unsafe_set(
        v,
        @simd.v128_or_(hn_next, @simd.v128_not(@simd.v128_or_(d0, hp_next))),
      )
      vn_vecs.unsafe_set(v, @simd.v128_and_(hp_next, d0))
      hp_in = lane1_to_lane0(hp_top)
      hn_in = lane1_to_lane0(hn_top)
    }
  }
  let words = (m + 63) >> 6
  let mut dist = n
  for w in 0..<words {
    let rem = m - w * 64
    let mask = if rem >= 64 {
      0xFFFF_FFFF_FFFF_FFFFUL
    } else {
      (1UL << rem) - 1UL
    }
    let v = w >> 1
    let vp_v = vp_vecs.unsafe_get(v)
    let vn_v = vn_vecs.unsafe_get(v)
    if (w & 1) == 0 {
      dist += (@simd.i64x2_extract_lane(vp_v, 0) & mask).popcnt() -
        (@simd.i64x2_extract_lane(vn_v, 0) & mask).popcnt()
    } else {
      dist += (@simd.i64x2_extract_lane(vp_v, 1) & mask).popcnt() -
        (@simd.i64x2_extract_lane(vn_v, 1) & mask).popcnt()
    }
  }
  dist
}

///|
/// Native/Wasm multi-word dispatch: `V128` `i64x2` blocks when `simd=true`.
#cfg(any(target="native", target="wasm"))
fn myers_multi_dispatch(
  pat : StringView,
  text : StringView,
  simd : Bool,
) -> Int32 {
  if !simd {
    return multi_scalar_entry(pat, text)
  }
  let m = pat.length()
  let words = (m + 63) >> 6
  let stride = (words + 1) & 0x7FFF_FFFE
  if is_ascii_pattern(pat) {
    let pm = build_pm_multi_ascii(pat, stride)
    let rb = build_rows_ascii(text, stride)
    myers_multi_simd(pm, stride, rb, m)
  } else {
    let mp = build_pm_multi_hash(pat, stride)
    let rb = build_rows_multi_hash(mp, text)
    myers_multi_simd(mp.pm, stride, rb, m)
  }
}
