///|
/// Vector threshold for `utf8_to_utf16le` on `native` and linear-memory `wasm`:
/// inputs with at least this many bytes enter the `V128` loop.
const SIMD_U8_TO_U16_MIN : Int32 = 32

///|
/// Vector threshold for `utf16le_to_utf8` on `native` and linear-memory `wasm`.
const SIMD_U16_TO_U8_MIN : Int32 = 32

///|
/// Vector threshold for `is_valid_utf16le` on `native` and linear-memory `wasm`.
const SIMD_VALIDATE_MIN : Int32 = 32

///|
/// Vector threshold for `utf8_length_from_utf16le` on `native` and `wasm`.
const SIMD_LENGTH_MIN : Int32 = 32

///|
/// Vector UTF-16 code unit count estimate for `utf8_to_utf16le` pre-sizing on
/// `native` and `wasm`: counts continuation bytes (`(b & 0xC0) == 0x80`) and
/// `>= 0xF0` lead bytes (`(b & 0xF0) == 0xF0`) via `pmovmskb` masks and `popcnt`,
/// applying the exact per-byte weights of `utf8_to_utf16_units_estimate`
/// (`16 - cont + lead4` per 16 bytes, same formula on the `< 16` byte tail).
/// Uses only `pand`, `pcmpeqb`, `pmovmskb` on SSE2 (no shuffles or unsigned
/// byte compares). Computes the exact UTF-16 code unit count on any valid
/// UTF-8 input and bounds prefix writes on invalid input. Ported from the
/// continuation/4-byte counter idea in `simdutf`
/// `src/generic/utf8_validation/utf8_lookup4_algorithm.h` `utf8_counters`.
fn utf8_to_utf16_units_estimate_vector(
  source : Bytes,
  start : Int32,
  end : Int32,
) -> Int32 {
  let m_c0 = @simd.i8x16_splat(b'\xC0')
  let m_80 = @simd.i8x16_splat(b'\x80')
  let m_f0 = @simd.i8x16_splat(b'\xF0')
  let mut units = 0
  let mut i = start
  while end - i >= 16 {
    let v = source.unsafe_extract_v128_aligned(i)
    let cont_bits = @simd.i8x16_bitmask(
      @simd.i8x16_eq(@simd.v128_and_(v, m_c0), m_80),
    )
    let lead4_bits = @simd.i8x16_bitmask(
      @simd.i8x16_eq(@simd.v128_and_(v, m_f0), m_f0),
    )
    units += 16 - cont_bits.popcnt() + lead4_bits.popcnt()
    i += 16
  }
  while i < end {
    let b = source.unsafe_get(i).to_int()
    if b < 0x80 || b >= 0xC0 {
      units += 1
      if b >= 0xF0 {
        units += 1
      }
    }
    i += 1
  }
  units
}

///|
/// Stores 16 ASCII bytes from `v` as 16 little-endian UTF-16 code units
/// (32 output bytes) into `output` starting at byte `w` using zero-extension
/// (`punpcklbw`/`punpckhbw` with zero on SSE2). Caller guarantees `v` is all
/// ASCII and `output` has `>= w + 32` byte capacity. Adapted from `simdutf`
/// `convert_ascii_tail` / `store_ascii_as_utf16` in
/// `src/generic/utf8_to_utf16/utf8_to_utf16.h`.
#inline
fn store_ascii16_as_u16le(
  v : V128,
  output : FixedArray[Byte],
  w : Int32,
) -> Unit {
  @simd.v128_store(output, w, @simd.i16x8_extend_low_i8x16_u(v))
  @simd.v128_store(output, w + 16, @simd.i16x8_extend_high_i8x16_u(v))
}

///|
/// Checks whether `v` holds eight aligned 2-byte UTF-8 sequences:
/// even-indexed bytes in `0xC2..0xDF` (no overlong `0xC0`/`0xC1`) and
/// odd-indexed bytes in `0x80..0xBF`. Uses `i16x8` lane masking and signed
/// 16-bit compares on values in `0..255` (positive in `i16`), so no unsigned
/// byte compare or shuffle is required. Ported from the 2-byte range rules in
/// `src/westmere/sse_convert_utf8_to_utf16.cpp` `convert_1_2_byte_utf8_to_utf16_16`.
#inline
fn utf8_two_byte_block_valid(v : V128) -> Bool {
  let l = @simd.v128_and_(v, @simd.i16x8_splat(0x00FF))
  let c = @simd.i16x8_shr_u(v, 8)
  let l_ok = @simd.v128_and_(
    @simd.i16x8_gt_s(l, @simd.i16x8_splat(0xC1)),
    @simd.i16x8_lt_s(l, @simd.i16x8_splat(0xE0)),
  )
  let c_ok = @simd.v128_and_(
    @simd.i16x8_gt_s(c, @simd.i16x8_splat(0x7F)),
    @simd.i16x8_lt_s(c, @simd.i16x8_splat(0xC0)),
  )
  @simd.i16x8_bitmask(@simd.v128_and_(l_ok, c_ok)) == 0xFF
}

///|
/// Composes eight UTF-16 code units from eight 2-byte UTF-8 pairs packed in
/// `v` (each `u16` lane holds `L | (C << 8)`; result lane is
/// `((L & 0x1F) << 6) | (C & 0x3F)`). Caller checks
/// `utf8_two_byte_block_valid` first. Pure lane arithmetic (`psllw`, `psrlw`,
/// `pand`, `por` on SSE2), no byte shuffle. Bit assembly matches `simdutf`
/// `src/westmere/sse_convert_utf8_to_utf16.cpp` 2-byte composition.
#inline
fn utf8_two_byte_block_compose(v : V128) -> V128 {
  let lo = @simd.i16x8_shl(@simd.v128_and_(v, @simd.i16x8_splat(0x001F)), 6)
  let hi = @simd.v128_and_(@simd.i16x8_shr_u(v, 8), @simd.i16x8_splat(0x003F))
  @simd.v128_or_(lo, hi)
}

///|
/// Returns an 8-bit mask with bit `k` (`0..7`) set iff `i16x8` lane `k` of `v`
/// is a surrogate code unit (`0xD800..0xDFFF`): `(u & 0xF800) == 0xD800`.
/// Uses only `pand`, `pcmpeqw`, `pmovmskb` on SSE2. Matches the mask
/// construction in `simdutf` `src/generic/validate_utf16.h` and
/// `src/westmere/sse_convert_utf16_to_utf8.cpp`.
#inline
fn u16x8_surrogate_mask(v : V128) -> Int32 {
  @simd.i16x8_bitmask(
    @simd.i16x8_eq(
      @simd.v128_and_(v, @simd.i16x8_splat(0xF800)),
      @simd.i16x8_splat(0xD800),
    ),
  )
}

///|
/// Returns an 8-bit mask with bit `k` set iff `i16x8` lane `k` of `v` is a
/// high (leading) surrogate (`0xD800..0xDBFF`): `(u & 0xFC00) == 0xD800`.
#inline
fn u16x8_high_mask(v : V128) -> Int32 {
  @simd.i16x8_bitmask(
    @simd.i16x8_eq(
      @simd.v128_and_(v, @simd.i16x8_splat(0xFC00)),
      @simd.i16x8_splat(0xD800),
    ),
  )
}

///|
/// Non-allocating vector UTF-16LE surrogate-pairing validation over
/// `[start, end)` (absolute byte indices in `source`; caller guarantees even
/// byte length). Processes eight code units per `V128` load using surrogate
/// and high-surrogate bitmasks plus O(1) bit math with a one-bit carry across
/// 16-byte blocks, finishing with the scalar tail for `< 16` bytes and any
/// pending carry. Never allocates on any path. Adapted from `simdutf`
/// `src/generic/validate_utf16.h` and `validate_utf16_blocks.h`.
fn is_valid_utf16le_vector(source : Bytes, start : Int32, end : Int32) -> Bool {
  let mut pos = start
  let mut prev_high = false
  while end - pos >= 16 {
    let v = source.unsafe_extract_v128_aligned(pos)
    let sur_mask = u16x8_surrogate_mask(v)
    if sur_mask == 0 && !prev_high {
      pos += 16
      continue
    }
    if sur_mask == 0 {
      // No low surrogate in lane 0 can complete a pending high surrogate.
      return false
    }
    let high_mask = u16x8_high_mask(v)
    if !surrogate_low_mask_matches(sur_mask ^ high_mask, high_mask, prev_high) {
      return false
    }
    prev_high = (high_mask & 0x80) != 0
    pos += 16
  }
  utf16le_valid_tail(source, pos, end, prev_high)
}

///|
/// Horizontally sums the eight unsigned 16-bit lanes of `v` into `Int64`
/// via zero-extension to two `i32x4` vectors and four lane extracts.
#inline
fn sum_u16x8(v : V128) -> Int64 {
  let lo = @simd.i32x4_extend_low_i16x8_u(v)
  let hi = @simd.i32x4_extend_high_i16x8_u(v)
  let s = @simd.i32x4_add(lo, hi)
  (@simd.i32x4_extract_lane(s, 0) +
  @simd.i32x4_extract_lane(s, 1) +
  @simd.i32x4_extract_lane(s, 2) +
  @simd.i32x4_extract_lane(s, 3)).to_int64()
}

///|
/// Validates even-length UTF-16LE `source[start..<end]` with vector surrogate
/// pairing checks and computes exact UTF-8 byte length in one non-allocating
/// scan (raises `InvalidUtf16` on invalid pairing; caller raises
/// `OddByteLength` on odd length first). Uses the `utf8_length_from_utf16`
/// bytemask cost identity (`1` base per code unit plus `c0` for `u >= 0x80`,
/// `c1` for `u >= 0x800`, and `-1` per surrogate lane, giving `1/2/3` bytes per
/// BMP code unit and `2` per surrogate code unit = `4` per pair), adapted from
/// `simdutf` `src/generic/utf16/utf8_length_from_utf16_bytemask.h` and
/// `src/generic/utf16/utf8_length_from_utf16.h` without `pminuw` so every op is
/// SSE2 (`pand`, `pcmpeqw`, `paddw`, `psubw`). ASCII blocks skip accumulation
/// entirely. Sums in `Int64` and aborts cleanly above `Int32::MAX`.
fn utf16le_length_and_validate_vector(
  source : Bytes,
  start : Int32,
  end : Int32,
  view_start : Int32,
) -> Int32 raise TranscodeError {
  let m_ff80 = @simd.i16x8_splat(0xFF80)
  let m_f800 = @simd.i16x8_splat(0xF800)
  let m_d800 = @simd.i16x8_splat(0xD800)
  let one = @simd.i16x8_splat(1)
  let zero = @simd.i16x8_splat(0)
  let mut pos = start
  let mut prev_high = false
  let mut v_count = zero
  let mut vec_units = 0L
  let mut delta_total = 0L
  let mut since_flush = 0
  while end - pos >= 16 {
    let v = source.unsafe_extract_v128_aligned(pos)
    let non_ascii = @simd.v128_and_(v, m_ff80)
    if !@simd.v128_any_true(non_ascii) {
      if prev_high {
        raise InvalidUtf16(pos - view_start - 2)
      }
      vec_units += 8L
      pos += 16
      continue
    }
    let sur_vec = @simd.i16x8_eq(@simd.v128_and_(v, m_f800), m_d800)
    let sur_mask = @simd.i16x8_bitmask(sur_vec)
    if sur_mask == 0 {
      if prev_high {
        raise InvalidUtf16(pos - view_start - 2)
      }
    } else {
      let high_mask = u16x8_high_mask(v)
      if !surrogate_low_mask_matches(sur_mask ^ high_mask, high_mask, prev_high) {
        let bad_start = if prev_high { pos - 2 } else { pos }
        let off = first_invalid_utf16le_offset(
          source, bad_start, end, view_start,
        )
        if off >= 0 {
          raise InvalidUtf16(off)
        } else {
          raise InvalidUtf16(bad_start - view_start)
        }
      }
      prev_high = (high_mask & 0x80) != 0
    }
    let is_ascii_v = @simd.i16x8_eq(non_ascii, zero)
    let c0 = @simd.i16x8_sub(one, @simd.v128_and_(is_ascii_v, one))
    let below_v = @simd.i16x8_eq(@simd.v128_and_(v, m_f800), zero)
    let c1 = @simd.i16x8_sub(one, @simd.v128_and_(below_v, one))
    v_count = @simd.i16x8_add(
      v_count,
      @simd.i16x8_add(@simd.i16x8_add(c0, c1), sur_vec),
    )
    vec_units += 8L
    since_flush += 1
    if since_flush == 4096 {
      delta_total += sum_u16x8(v_count)
      v_count = zero
      since_flush = 0
    }
    pos += 16
  }
  if since_flush != 0 {
    delta_total += sum_u16x8(v_count)
  }
  let acc = vec_units + delta_total
  let total = utf16le_validate_length_tail(
    source, pos, end, prev_high, view_start, acc,
  )
  if total > MAX_UTF8_LEN_I64 {
    abort("transcode: UTF-8 length exceeds Int32::MAX")
  }
  total.to_int()
}

///|
/// Packs four zero-extended BMP code units in `i32x4` lanes (`u` in
/// `0x800..0xFFFF`, non-surrogate) into four `u32` lanes each holding the three
/// UTF-8 bytes `[b0, b1, b2, 0]` in little-endian byte order. Pure `i32x4`
/// shifts, masks, and ors — no shuffle, no multiply. Bit layout matches the
/// 3-byte branch of `simdutf` `include/simdutf/scalar/utf16_to_utf8/utf16_to_utf8.h`.
#inline
fn pack_u32x4_3byte_lanes(u32v : V128) -> V128 {
  let b0 = @simd.v128_or_(@simd.i32x4_shr_u(u32v, 12), @simd.i32x4_splat(0xE0))
  let mid = @simd.v128_and_(@simd.i32x4_shr_u(u32v, 6), @simd.i32x4_splat(0x3F))
  let b1 = @simd.v128_or_(@simd.i32x4_shl(mid, 8), @simd.i32x4_splat(0x8000))
  let low6 = @simd.v128_and_(u32v, @simd.i32x4_splat(0x3F))
  let b2 = @simd.v128_or_(
    @simd.i32x4_shl(low6, 16),
    @simd.i32x4_splat(0x800000),
  )
  @simd.v128_or_(@simd.v128_or_(b0, b1), b2)
}

///|
/// Stores exactly 24 UTF-8 bytes from eight non-surrogate BMP code units
/// `>= 0x800` in `v` (`i16x8`) into `output` at byte index `w`. Uses two
/// `pack_u32x4_3byte_lanes` vectors; lanes 0..6 use overlapping 32-bit stores
/// at byte stride 3 whose extra byte is immediately overwritten by the next
/// store, and lane 7 uses one 16-bit and one 8-bit store so no byte at or beyond
/// `w + 24` is written. Caller guarantees `v` has only `0x800..0xFFFF`
/// non-surrogates and `w + 24 <= output.length()`.
fn store_3byte8_vector(v : V128, output : FixedArray[Byte], w : Int32) -> Unit {
  let a = pack_u32x4_3byte_lanes(@simd.i32x4_extend_low_i16x8_u(v))
  let b = pack_u32x4_3byte_lanes(@simd.i32x4_extend_high_i16x8_u(v))
  output.unsafe_write_uint32_le(w, @simd.i32x4_extract_lane(a, 0))
  output.unsafe_write_uint32_le(w + 3, @simd.i32x4_extract_lane(a, 1))
  output.unsafe_write_uint32_le(w + 6, @simd.i32x4_extract_lane(a, 2))
  output.unsafe_write_uint32_le(w + 9, @simd.i32x4_extract_lane(a, 3))
  output.unsafe_write_uint32_le(w + 12, @simd.i32x4_extract_lane(b, 0))
  output.unsafe_write_uint32_le(w + 15, @simd.i32x4_extract_lane(b, 1))
  output.unsafe_write_uint32_le(w + 18, @simd.i32x4_extract_lane(b, 2))
  let last = @simd.i32x4_extract_lane(b, 3)
  output.unsafe_write_uint16_le(w + 21, (last & 0xFFFFU).to_uint16())
  output.unsafe_set(w + 23, (last >> 16).to_byte())
}

///|
/// UTF-16LE -> UTF-8 conversion pass over prevalidated input `source[start..<end]`
/// (even byte length, well-formed surrogate pairs verified by a prior pass)
/// into exact-size `output` starting at byte 0, returning final written byte
/// count (equals `output.length()` on valid input). Uses 32-byte ASCII
/// narrowing (`i8x16_narrow_i16x8_u` = `packuswb`), 16-byte ASCII narrowing,
/// pure 2-byte `0x80..0x7FF` vector packing, pure 3-byte vector packing, and
/// scalar whole-pair spans for mixed/surrogate blocks and the tail. Adapted
/// from `simdutf` `src/westmere/sse_convert_utf16_to_utf8.cpp`
/// `sse_convert_utf16_to_utf8` block classes and ASCII narrowing fast paths.
fn utf16le_to_utf8_vector_into(
  source : Bytes,
  start : Int32,
  end : Int32,
  output : FixedArray[Byte],
) -> Int32 {
  let m_ff80 = @simd.i16x8_splat(0xFF80)
  let m_f800 = @simd.i16x8_splat(0xF800)
  let zero = @simd.i16x8_splat(0)
  let mut i = start
  let mut w = 0
  while i < end {
    if end - i >= 32 {
      let v0 = source.unsafe_extract_v128_aligned(i)
      let v1 = source.unsafe_extract_v128_aligned(i + 16)
      if !@simd.v128_any_true(@simd.v128_and_(@simd.v128_or_(v0, v1), m_ff80)) {
        let packed = @simd.i8x16_narrow_i16x8_u(v0, v1)
        @simd.v128_store(output, w, packed)
        i += 32
        w += 16
        continue
      }
    }
    if end - i >= 16 {
      let v = source.unsafe_extract_v128_aligned(i)
      let non_ascii = @simd.v128_and_(v, m_ff80)
      if !@simd.v128_any_true(non_ascii) {
        let packed = @simd.i8x16_narrow_i16x8_u(v, v)
        output.unsafe_write_uint64_le(w, @simd.i64x2_extract_lane(packed, 0))
        i += 16
        w += 8
        continue
      }
      let ascii_lanes = @simd.i16x8_bitmask(@simd.i16x8_eq(non_ascii, zero))
      let small_lanes = @simd.i16x8_bitmask(
        @simd.i16x8_eq(@simd.v128_and_(v, m_f800), zero),
      )
      if ascii_lanes == 0 && small_lanes == 0xFF {
        // All eight code units are in 0x80..0x7FF: each becomes exactly two
        // contiguous UTF-8 bytes inside its 16-bit lane.
        let b0 = @simd.v128_or_(
          @simd.i16x8_shr_u(v, 6),
          @simd.i16x8_splat(0xC0),
        )
        let b1 = @simd.v128_or_(
          @simd.i16x8_shl(@simd.v128_and_(v, @simd.i16x8_splat(0x3F)), 8),
          @simd.i16x8_splat(0x8000),
        )
        @simd.v128_store(output, w, @simd.v128_or_(b0, b1))
        i += 16
        w += 16
        continue
      }
      if small_lanes == 0 &&
        u16x8_surrogate_mask(v) == 0 &&
        w + 24 <= output.length() {
        store_3byte8_vector(v, output, w)
        i += 16
        w += 24
        continue
      }
      let r = utf16le_to_utf8_valid_span(source, i, end.min(i + 16), output, w)
      i = packed_pos(r)
      w = packed_out(r)
    } else {
      let r = utf16le_to_utf8_valid_span(source, i, end, output, w)
      i = packed_pos(r)
      w = packed_out(r)
    }
  }
  w
}

///|
/// Converts an already-validated UTF-16LE range `source[start..]` into UTF-8
/// bytes in `output` at byte index `dst`, processing whole code units or
/// surrogate pairs while `i < stop_before` (never splitting a surrogate pair
/// across `stop_before`). Input validity (even length, `stop_before <=` range
/// end, and well-formed surrogate pairing) must have been verified by a
/// validation pass first. Returns packed `(i, w)` positions and never raises.
/// Ported from `simdutf`
/// `include/simdutf/scalar/utf16_to_utf8/utf16_to_utf8.h` `convert`.
fn utf16le_to_utf8_valid_span(
  source : Bytes,
  start : Int32,
  stop_before : Int32,
  output : FixedArray[Byte],
  dst : Int32,
) -> Int64 {
  let mut i = start
  let mut w = dst
  while i < stop_before {
    let u = read_u16_le(source, i)
    if u < 0x80 {
      output.unsafe_set(w, u.to_byte())
      i += 2
      w += 1
    } else if u < 0x800 {
      let b0 = 0xC0 | (u >> 6)
      let b1 = 0x80 | (u & 0x3F)
      output.unsafe_write_uint16_le(w, (b0 | (b1 << 8)).to_uint16())
      i += 2
      w += 2
    } else if (u & 0xF800) == 0xD800 {
      // Prevalidated input always places a low surrogate right after a high
      // surrogate and consumes both halves together.
      let next = read_u16_le(source, i + 2)
      let v = ((u - 0xD800) << 10) + (next - 0xDC00) + 0x10000
      let b0 = (0xF0 | (v >> 18)).reinterpret_as_uint()
      let b1 = (0x80 | ((v >> 12) & 0x3F)).reinterpret_as_uint()
      let b2 = (0x80 | ((v >> 6) & 0x3F)).reinterpret_as_uint()
      let b3 = (0x80 | (v & 0x3F)).reinterpret_as_uint()
      output.unsafe_write_uint32_le(w, b0 | (b1 << 8) | (b2 << 16) | (b3 << 24))
      i += 4
      w += 4
    } else {
      let b0 = 0xE0 | (u >> 12)
      let b1 = 0x80 | ((u >> 6) & 0x3F)
      let b2 = 0x80 | (u & 0x3F)
      output.unsafe_write_uint16_le(w, (b0 | (b1 << 8)).to_uint16())
      output.unsafe_set(w + 2, b2.to_byte())
      i += 2
      w += 3
    }
  }
  pack_positions(i, w)
}

///|
/// Pure 8-lane bit-math surrogate pairing check for one `i16x8` block.
/// `low_mask` has bit `b` (`0..7`) set iff lane `b` is a low surrogate
/// (`0xDC00..0xDFFF`), `high_mask` has bit `b` set iff lane `b` is a high
/// surrogate (`0xD800..0xDBFF`), and `prev_high` is `true` iff lane `-1` (lane
/// 7 of the preceding vector) was an unmatched high surrogate.
///
/// The set of low-surrogate positions must equal the set of positions
/// immediately following a high surrogate (`(high_mask << 1) | carry_bit`),
/// masked to the 8 in-register lanes. A high surrogate at lane 7 is deferred
/// to the next block; callers set the next `prev_high` to `(high_mask & 0x80) != 0`.
/// Ported and simplified from
/// `simdutf` `src/generic/validate_utf16.h` bitmasks and
/// `include/simdutf/scalar/utf16.h` shift-carry relation.
#inline
fn surrogate_low_mask_matches(
  low_mask : Int32,
  high_mask : Int32,
  prev_high : Bool,
) -> Bool {
  let expected_low = ((high_mask << 1) | (if prev_high { 1 } else { 0 })) & 0xFF
  low_mask == expected_low
}

///|
/// Finds the view-relative byte offset of the first unpaired/misordered UTF-16
/// code unit in even-length `source[start..<end]`, or returns `-1` if the
/// range is well-formed from a clean boundary. `start` must begin at a clean
/// character boundary (no pending high surrogate before `start`). `view_start`
/// is the absolute source index of view byte 0. Used on vector error paths to
/// report exact offsets after a block-level mask mismatch.
fn first_invalid_utf16le_offset(
  source : Bytes,
  start : Int32,
  end : Int32,
  view_start : Int32,
) -> Int32 {
  let mut i = start
  while i < end {
    let u = read_u16_le(source, i)
    if (u & 0xF800) != 0xD800 {
      i += 2
    } else if u <= 0xDBFF {
      if i + 2 >= end {
        return i - view_start
      }
      let next = read_u16_le(source, i + 2)
      if next < 0xDC00 || next > 0xDFFF {
        return i - view_start
      }
      i += 4
    } else {
      return i - view_start
    }
  }
  -1
}
