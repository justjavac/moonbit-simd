///|
/// Horizontal sum of four non-negative `i32x4` lanes (`0..20480` each) into
/// `UInt64` via four lane extracts (`sum <= 81920` fits `UInt32` without overflow).
#inline
fn sum_i32x4_lanes(v : V128) -> UInt64 {
  (@simd.i32x4_extract_lane(v, 0) +
  @simd.i32x4_extract_lane(v, 1) +
  @simd.i32x4_extract_lane(v, 2) +
  @simd.i32x4_extract_lane(v, 3)).to_uint64()
}

///|
/// Zero-extends all 16 byte lanes of `v` to 16 `UInt64` values and stores them
/// into `out` at indices `i .. i+15` via `i16x8`/`i32x4`/`i64x2` widening chain
/// and lane extracts. Caller invariant: `0 <= i` and `i + 16 <= out.length()`,
/// which proves every `out.unsafe_set` index lies strictly inside `out`.
#inline
fn store_sixteen_u8_as_u64(v : V128, out : Array[UInt64], i : Int32) -> Unit {
  let u16_lo = @simd.i16x8_extend_low_i8x16_u(v)
  let u16_hi = @simd.i16x8_extend_high_i8x16_u(v)
  let a = @simd.i32x4_extend_low_i16x8_u(u16_lo)
  let b = @simd.i32x4_extend_high_i16x8_u(u16_lo)
  let c = @simd.i32x4_extend_low_i16x8_u(u16_hi)
  let d = @simd.i32x4_extend_high_i16x8_u(u16_hi)
  let q0 = @simd.i64x2_extend_low_i32x4_u(a)
  let q1 = @simd.i64x2_extend_high_i32x4_u(a)
  let q2 = @simd.i64x2_extend_low_i32x4_u(b)
  let q3 = @simd.i64x2_extend_high_i32x4_u(b)
  let q4 = @simd.i64x2_extend_low_i32x4_u(c)
  let q5 = @simd.i64x2_extend_high_i32x4_u(c)
  let q6 = @simd.i64x2_extend_low_i32x4_u(d)
  let q7 = @simd.i64x2_extend_high_i32x4_u(d)
  out.unsafe_set(i, @simd.i64x2_extract_lane(q0, 0))
  out.unsafe_set(i + 1, @simd.i64x2_extract_lane(q0, 1))
  out.unsafe_set(i + 2, @simd.i64x2_extract_lane(q1, 0))
  out.unsafe_set(i + 3, @simd.i64x2_extract_lane(q1, 1))
  out.unsafe_set(i + 4, @simd.i64x2_extract_lane(q2, 0))
  out.unsafe_set(i + 5, @simd.i64x2_extract_lane(q2, 1))
  out.unsafe_set(i + 6, @simd.i64x2_extract_lane(q3, 0))
  out.unsafe_set(i + 7, @simd.i64x2_extract_lane(q3, 1))
  out.unsafe_set(i + 8, @simd.i64x2_extract_lane(q4, 0))
  out.unsafe_set(i + 9, @simd.i64x2_extract_lane(q4, 1))
  out.unsafe_set(i + 10, @simd.i64x2_extract_lane(q5, 0))
  out.unsafe_set(i + 11, @simd.i64x2_extract_lane(q5, 1))
  out.unsafe_set(i + 12, @simd.i64x2_extract_lane(q6, 0))
  out.unsafe_set(i + 13, @simd.i64x2_extract_lane(q6, 1))
  out.unsafe_set(i + 14, @simd.i64x2_extract_lane(q7, 0))
  out.unsafe_set(i + 15, @simd.i64x2_extract_lane(q7, 1))
}

///|
/// Pass-1 canonical byte-length sum for `encode_u64s(simd=true)` on `native` and
/// `wasm` using a genuine `V128` `i32x4` length kernel for groups of four values
/// that all fit in `u32`. Each `u32` lane length is
/// `1 + (x > 127) + (x > 16383) + (x > 2097151) + (x > 268435455)`: unsigned
/// threshold comparisons are computed on SSE2/Wasm via `v128_xor` sign-bit bias
/// (`0x80000000`) and `i32x4_gt_s`, producing `0xFFFFFFFF` (`-1`) lanes where
/// true, summed via `i32x4_add` and subtracted from `1` via `i32x4_sub` (wrap-safe
/// `1 - (-k) = 1 + k` modulo `2^32` giving exact lengths `1..5`). Lane sums are
/// accumulated at most 4096 vectors (max lane value `5 * 4096 = 20480`) before
/// horizontal summing so `acc` never overflows. Groups containing values
/// `>= 2^32` (`(v0|v1|v2|v3) > 0xFFFFFFFF`) flush `acc` first and add scalar
/// `leb128_size_loop` lengths for all four values; remaining `< 4` values use
/// scalar `leb128_size_loop` tail. `unsafe_get` bounds: loop guards `n - i >= 4`
/// prove `i + 3 < n = values.length()` (`0 <= i`), and tail `i` is `< n`.
fn encode_u64s_size_vector(values : Array[UInt64]) -> UInt64 {
  let n = values.length()
  let one = @simd.i32x4_splat(1U)
  let zero = @simd.i32x4_splat(0U)
  let bias = @simd.i32x4_splat(0x80000000U)
  let t0 = @simd.i32x4_splat(0x8000007FU)
  let t1 = @simd.i32x4_splat(0x80003FFFU)
  let t2 = @simd.i32x4_splat(0x801FFFFFU)
  let t3 = @simd.i32x4_splat(0x8FFFFFFFU)
  let mut acc = zero
  let mut chunks = 0
  let mut total = 0UL
  let mut i = 0
  while n - i >= 4 {
    let v0 = values.unsafe_get(i)
    let v1 = values.unsafe_get(i + 1)
    let v2 = values.unsafe_get(i + 2)
    let v3 = values.unsafe_get(i + 3)
    if (v0 | v1 | v2 | v3) <= 0xFFFFFFFFUL {
      let raw = @simd.i32x4_const(
        v0.to_uint(),
        v1.to_uint(),
        v2.to_uint(),
        v3.to_uint(),
      )
      let b = @simd.v128_xor(raw, bias)
      let c0 = @simd.i32x4_gt_s(b, t0)
      let c1 = @simd.i32x4_gt_s(b, t1)
      let c2 = @simd.i32x4_gt_s(b, t2)
      let c3 = @simd.i32x4_gt_s(b, t3)
      let sum_gt = @simd.i32x4_add(
        @simd.i32x4_add(c0, c1),
        @simd.i32x4_add(c2, c3),
      )
      acc = @simd.i32x4_add(acc, @simd.i32x4_sub(one, sum_gt))
      chunks += 1
      if chunks == 4096 {
        total += sum_i32x4_lanes(acc)
        acc = zero
        chunks = 0
      }
      i += 4
    } else {
      if chunks != 0 {
        total += sum_i32x4_lanes(acc)
        acc = zero
        chunks = 0
      }
      total += leb128_size_loop(v0).to_uint64() +
        leb128_size_loop(v1).to_uint64() +
        leb128_size_loop(v2).to_uint64() +
        leb128_size_loop(v3).to_uint64()
      i += 4
    }
  }
  if chunks != 0 {
    total += sum_i32x4_lanes(acc)
  }
  while i < n {
    total += leb128_size_loop(values.unsafe_get(i)).to_uint64()
    i += 1
  }
  total
}

///|
/// Scalar view-bounded single-varint loop used as exact tail/fallback for
/// `decode_u64_vector` on `native`/`wasm`. Caller passes `source = input.data()`,
/// `base = input.start_offset()`, `n = input.length()` so `[base, base + n)` is
/// the exact backing byte range of the view (`base >= 0`, `base + n <=
/// source.length()`). Never reads outside view-relative `[pos, n)` and never
/// reads `pos < 0` (entry check `pos < 0 || pos >= n` before loop; `cur` advances
/// by 1 only after `cur < n` so `0 <= cur <= n` inside loop). Returns `(value,
/// octets_consumed)`. Raises `Truncated(offset=pos)` if `pos < 0` or `pos >= n`
/// on entry, `Truncated(offset=cur)` (`cur == n`) if view ends before a 10th
/// octet, and `Overflow(offset=cur)` (`cur == value_start + 9`) if a present 10th
/// octet is not `0x00`/`0x01`.
fn decode_uleb_scalar(
  source : Bytes,
  base : Int32,
  n : Int32,
  pos : Int32,
) -> (UInt64, Int32) raise VarIntError {
  if pos < 0 || pos >= n {
    raise Truncated(offset=pos)
  }
  let mut value = 0UL
  let mut cur = pos
  let mut used = 0
  for ;; {
    if cur >= n {
      raise Truncated(offset=cur)
    }
    let octet = source.unsafe_get(base + cur).to_int()
    if used == 9 {
      if octet > 1 {
        raise Overflow(offset=cur)
      }
      return (value | ((octet & 1).to_uint64() << 63), 10)
    }
    value = value | ((octet & 0x7F).to_uint64() << (used * 7))
    if (octet & 0x80) == 0 {
      return (value, used + 1)
    }
    cur += 1
    used += 1
  }
}

///|
/// Single-value vector decode (`decode_u64(simd=true)` on `native`/`wasm`):
/// - `remaining >= 16` view bytes from `at`: one 16-byte `V128` load guarded by
///   view length, `@simd.i8x16_bitmask(v)` yielding continuation MSB bits per
///   byte (`bit k = byte k MSB`, `pmovmskb` where lowered natively, `i8x16.bitmask`
///   on Wasm), `ctz` on inverted 16-bit mask finding first terminator (`used` in
///   `1..=16`), and `pext56` butterfly group extraction on low 64-bit lane.
/// - `8 <= remaining < 16`: 8-byte SWAR `unsafe_read_uint64_le` (inside view) +
///   terminator MSB mask `ctz` for first terminators at `len <= 8`.
/// - Tails, 8-byte all-continuation words, and `< 8` remaining prefixes fall back
///   to `decode_uleb_scalar` for exact shared error offsets and bounds checks.
/// Never loads past `input.length()` (`base + at + width <= base + n <= source.length()`).
fn decode_u64_vector(
  input : BytesView,
  at : Int32,
) -> (UInt64, Int32) raise VarIntError {
  let n = input.length()
  if at < 0 || at >= n {
    raise Truncated(offset=at)
  }
  let source = input.data()
  let base = input.start_offset()
  let rem = n - at
  if rem >= 16 {
    // SAFETY: `at >= 0` and `n - at >= 16` -> `[base+at, base+at+16)` inside view.
    let v = source.unsafe_extract_v128_aligned(base + at)
    let m = @simd.i8x16_bitmask(v)
    if m == 0 {
      return (source.unsafe_get(base + at).to_uint64(), 1)
    }
    if m == 0xFFFF {
      // All first 16 octets have MSB set: 10th octet at `at + 9` has MSB set (> 1)
      // and `at + 9 < at + 16 <= n` is inside the view.
      raise Overflow(offset=at + 9)
    }
    let used = (m.lnot() & 0xFFFF).ctz() + 1
    if used > 10 {
      // First terminator at byte index `used - 1 >= 10` -> byte 9 MSB set (> 1),
      // and `at + 9 < at + 16 <= n` is inside view.
      raise Overflow(offset=at + 9)
    }
    let w = @simd.i64x2_extract_lane(v, 0)
    if used <= 8 {
      // SAFETY: `used` in `1..8`, `mask7_u64` has fixed length 9.
      return (pext56(w) & mask7_u64.unsafe_get(used), used)
    }
    // `used` is 9 or 10: byte 8 (and byte 9 for 10) lie inside `[at, at+16) <= n`.
    let b8 = (source.unsafe_get(base + at + 8).to_uint64() & 0x7FUL) << 56
    let part = pext56(w) | b8
    if used == 9 {
      return (part, 9)
    }
    let octet9 = source.unsafe_get(base + at + 9).to_int()
    if octet9 > 1 {
      raise Overflow(offset=at + 9)
    }
    return (part | ((octet9 & 1).to_uint64() << 63), 10)
  }
  if rem >= 8 {
    // SAFETY: `n - at >= 8` -> 8-byte read `[base+at, base+at+8)` inside view.
    let w = source.unsafe_read_uint64_le(base + at)
    let end_bits = w.lnot() & 0x8080808080808080UL
    if end_bits != 0 {
      // Terminator MSB positions are bits `7, 15, ..., 63`; `(ctz >> 3) + 1` gives
      // `used` in `1..8` (`ctz` in `7..63` -> `ctz >> 3` in `0..7`), table length 9.
      let used = (end_bits.ctz() >> 3) + 1
      return (pext56(w) & mask7_u64.unsafe_get(used), used)
    }
  }
  decode_uleb_scalar(source, base, n, at)
}

///|
/// Bulk decode for `decode_u64s(simd=true)` on linear-memory `native` and `wasm`:
/// outer loop over `count` outputs. When at least 16 values remain
/// (`count - i >= 16`) and at least 16 view bytes remain (`n - pos >= 16`), loads
/// one 16-byte `V128` and computes `@simd.i8x16_bitmask(v)` (continuation MSB bits
/// per byte). A zero mask means sixteen consecutive 1-octet values, decoded and
/// widened to `UInt64` in one SIMD pass by `store_sixteen_u8_as_u64` (`i += 16`,
/// `pos += 16` -- measured ~2x faster than scalar on `< 0x80` value streams).
/// Mixed blocks (`m != 0`) decode an inline span of 16 values using the exact
/// same byte loop as `decode_u64s_scalar` (so mixed-input throughput matches the
/// tight scalar loop without per-element vector checks or helper calls), and
/// remaining `< 16` values use the same inline loop one element at a time.
/// Bounds safety: 16-byte vector load guarded by `n - pos >= 16` (`base + pos +
/// 16 <= base + n <= source.length()`); byte loads guarded by `pos < n` with
/// `0 <= pos <= n` (`pos` advances by 1 only after `pos < n`); every
/// `out.unsafe_set(i, ...)` has `i < count == out.length()` (`i < span_end` with
/// `span_end = i + 16 <= count` by `count - i >= 16`, or `i < count` in tail).
/// Raises `InvalidCount(count)` for `count < 0`, returns `[]` for `count == 0`
/// without touching `input`, and reports identical view-relative stream error
/// offsets to `simd=false`.
fn decode_u64s_vector_linear(
  input : BytesView,
  count : Int32,
) -> Array[UInt64] raise VarIntError {
  if count < 0 {
    raise InvalidCount(count~)
  }
  let out = Array::make(count, 0UL)
  if count == 0 {
    return out
  }
  let source = input.data()
  let base = input.start_offset()
  let n = input.length()
  let mut pos = 0
  let mut i = 0
  while i < count {
    if count - i >= 16 && n - pos >= 16 {
      // SAFETY: `n - pos >= 16` -> `[base+pos, base+pos+16)` inside view.
      let v = source.unsafe_extract_v128_aligned(base + pos)
      if @simd.i8x16_bitmask(v) == 0 {
        // SAFETY: `count - i >= 16` -> `i + 16 <= count == out.length()`.
        store_sixteen_u8_as_u64(v, out, i)
        pos += 16
        i += 16
        continue
      }
      let span_end = i + 16
      while i < span_end {
        let mut value = 0UL
        let mut used = 0
        for ;; {
          if pos >= n {
            raise Truncated(offset=pos)
          }
          let octet = source.unsafe_get(base + pos).to_int()
          if used == 9 {
            if octet > 1 {
              raise Overflow(offset=pos)
            }
            value = value | ((octet & 1).to_uint64() << 63)
            pos += 1
            break
          }
          value = value | ((octet & 0x7F).to_uint64() << (used * 7))
          pos += 1
          if (octet & 0x80) == 0 {
            break
          }
          used += 1
        }
        out.unsafe_set(i, value)
        i += 1
      }
      continue
    }
    let mut value = 0UL
    let mut used = 0
    for ;; {
      if pos >= n {
        raise Truncated(offset=pos)
      }
      let octet = source.unsafe_get(base + pos).to_int()
      if used == 9 {
        if octet > 1 {
          raise Overflow(offset=pos)
        }
        value = value | ((octet & 1).to_uint64() << 63)
        pos += 1
        break
      }
      value = value | ((octet & 0x7F).to_uint64() << (used * 7))
      pos += 1
      if (octet & 0x80) == 0 {
        break
      }
      used += 1
    }
    out.unsafe_set(i, value)
    i += 1
  }
  out
}

///|
/// `native`/`wasm` implementation of `decode_u64` dispatching on `simd`.
fn decode_u64_impl(
  input : BytesView,
  at : Int32,
  simd : Bool,
) -> (UInt64, Int32) raise VarIntError {
  if simd {
    decode_u64_vector(input, at)
  } else {
    decode_u64_scalar(input, at)
  }
}

///|
/// `native`/`wasm` implementation of `encode_u64s` (`simd=true` uses `V128`
/// `i32x4` pass-1 length sizing; `simd=false` uses scalar loop pass 1; both use
/// the shared exact-allocation inline byte-store pass 2 for identical `Bytes`).
fn encode_u64s_impl(values : Array[UInt64], simd : Bool) -> Bytes {
  if simd {
    encode_u64s_alloc_and_write(values, encode_u64s_size_vector(values))
  } else {
    encode_u64s_scalar(values)
  }
}

///|
/// `native`/`wasm` implementation of `decode_u64s` dispatching on `simd`
/// (`simd=true` -> `decode_u64s_vector_linear`, `simd=false` -> `decode_u64s_scalar`).
fn decode_u64s_impl(
  input : BytesView,
  count : Int32,
  simd : Bool,
) -> Array[UInt64] raise VarIntError {
  if simd {
    decode_u64s_vector_linear(input, count)
  } else {
    decode_u64s_scalar(input, count)
  }
}
