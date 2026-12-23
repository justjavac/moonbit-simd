///|
/// Builds one 256-entry `V128` packing-shuffle table (allocated once at module
/// startup, never per call) for the 1/2-byte lead-position compaction of
/// `simdutf` `convert_1_2_byte_utf8_to_utf16_16` and `pack_8` in
/// `src/tables/utf8_to_latin1_tables.h`. When `high_half=false`, entry `m`
/// (`0..255`) places the indices (in `0..7`) of set bits of `m` at output byte
/// positions `0..popcnt(m)-1` and leaves all other bytes `0` (so two such
/// entries can be combined with `v128_or_` without overlap). When
/// `high_half=true`, entry `m` places source index `pos + 8` at output byte
/// position `8 + k` for the `k`-th set bit `pos` of `m`, leaving low bytes `0`
/// — matching upstream `pack_8[hi] + 0x0808080808080808` padding with index `0`.
fn build_pack8_table(high_half : Bool) -> FixedArray[V128] {
  let raw = FixedArray::make(256 * 16, b'\x00')
  for m = 0; m < 256; m = m + 1 {
    let mut out_idx = 0
    for pos = 0; pos < 8; pos = pos + 1 {
      if ((m >> pos) & 1) != 0 {
        if high_half {
          raw.unsafe_set(m * 16 + 8 + out_idx, (pos + 8).to_byte())
        } else {
          raw.unsafe_set(m * 16 + out_idx, pos.to_byte())
        }
        out_idx += 1
      }
    }
  }
  FixedArray::makei(256, i => @simd.v128_load(raw, i * 16))
}

///|
/// Low-half (`lo` byte mask of `leading_mask`) packing shuffle vectors, one
/// per 8-bit lead mask; derived table allocated once at module initialization.
let pack8_lo_v : FixedArray[V128] = build_pack8_table(false)

///|
/// High-half (`hi` byte mask of `leading_mask`) packing shuffle vectors, one
/// per 8-bit lead mask; derived table allocated once at module initialization.
let pack8_hi_v : FixedArray[V128] = build_pack8_table(true)

///|
/// Lookup4 special-case error bitmask vector from `simdutf`
/// `src/generic/utf8_validation/utf8_lookup4_algorithm.h` and
/// `src/generic/utf8_to_utf16/utf8_to_utf16.h` `check_special_cases`, using
/// native Wasm `i8x16.swizzle` (`lookup_16`) for the three 16-entry nibble
/// tables and `i8x16.shr_u` for the high-nibble shift. Bit meanings match
/// upstream: `TOO_SHORT=1`, `TOO_LONG=2`, `OVERLONG_3=4`, `TOO_LARGE=8`,
/// `SURROGATE=16`, `OVERLONG_2=32`, `TOO_LARGE_1000`/`OVERLONG_4=64`,
/// `TWO_CONTS=128`.
fn lookup4_check_special_cases(input : V128, prev1 : V128) -> V128 {
  let byte_1_high_lut = @simd.i8x16_const(
    2, 2, 2, 2, 2, 2, 2, 2, 128, 128, 128, 128, 33, 1, 21, 73,
  )
  let byte_1_low_lut = @simd.i8x16_const(
    231, 163, 131, 131, 139, 203, 203, 203, 203, 203, 203, 203, 203, 219, 203, 203,
  )
  let byte_2_high_lut = @simd.i8x16_const(
    1, 1, 1, 1, 1, 1, 1, 1, 230, 174, 186, 186, 1, 1, 1, 1,
  )
  let b1h = @simd.i8x16_swizzle(byte_1_high_lut, @simd.i8x16_shr_u(prev1, 4))
  let b1l = @simd.i8x16_swizzle(
    byte_1_low_lut,
    @simd.v128_and_(prev1, @simd.i8x16_splat(b'\x0F')),
  )
  let b2h = @simd.i8x16_swizzle(byte_2_high_lut, @simd.i8x16_shr_u(input, 4))
  @simd.v128_and_(@simd.v128_and_(b1h, b1l), b2h)
}

///|
/// Combined lookup4 error vector (`must23_80 ^ sc`) for one 16-byte `input`
/// with its preceding three bytes aligned in `prev1`, `prev2`, `prev3` (each
/// loaded so lane `k` holds byte `pos + k - 1`, `pos + k - 2`, `pos + k - 3`
/// respectively). Ports `check_utf8_bytes` / `check_multibyte_lengths` and
/// `must_be_2_3_continuation` from `src/westmere/implementation.cpp` and
/// `src/generic/utf8_validation/utf8_lookup4_algorithm.h`. Any nonzero bit in
/// the result indicates malformed UTF-8; `v128_any_true` tests all bits.
fn wasm_utf8_block16_error(
  input : V128,
  prev1 : V128,
  prev2 : V128,
  prev3 : V128,
) -> V128 {
  let sc = lookup4_check_special_cases(input, prev1)
  let is_third = @simd.i8x16_sub_sat_u(prev2, @simd.i8x16_splat(b'\x60'))
  let is_fourth = @simd.i8x16_sub_sat_u(prev3, @simd.i8x16_splat(b'\x70'))
  let must23_80 = @simd.v128_and_(
    @simd.v128_or_(is_third, is_fourth),
    @simd.i8x16_splat(b'\x80'),
  )
  @simd.v128_xor(must23_80, sc)
}

///|
/// Converts one validated 16-byte UTF-8 block consisting solely of ASCII and
/// 2-byte characters into UTF-16LE using native Wasm swizzle/shuffle, porting
/// `convert_1_2_byte_utf8_to_utf16_16` from
/// `src/westmere/sse_convert_utf8_to_utf16.cpp` and `pack_8` index packing.
/// `input` starts at a code point boundary, all bytes are `< 0xE0`, and the
/// block has no lookup4 error. Leaves a trailing lead byte at index 15 for
/// the next iteration (`consumed = 15`); otherwise consumes all 16 bytes.
/// Stores two 16-byte vectors (overlapping at `w + 2 * lo_count`); caller
/// guarantees `w + 32 <= output.length()`. Returns `pack_positions(consumed,
/// code_point_count)` so the caller advances input by `consumed` bytes and
/// output by `2 * code_point_count` bytes (exact written bytes on valid input).
fn convert_1_2_utf8_16_wasm(
  input : V128,
  next : V128,
  output : FixedArray[Byte],
  w : Int32,
) -> Int64 {
  let cont_bytes = @simd.i8x16_eq(
    @simd.v128_and_(input, @simd.i8x16_splat(b'\xC0')),
    @simd.i8x16_splat(b'\x80'),
  )
  let lead_bytes = @simd.i8x16_eq(
    @simd.v128_and_(input, @simd.i8x16_splat(b'\xC0')),
    @simd.i8x16_splat(b'\xC0'),
  )
  // Start mask has bit j set iff byte j is NOT a continuation (ASCII or lead),
  // matching upstream ~utf8_continuation_mask for 1/2-byte code point starts.
  let start_mask = @simd.i8x16_bitmask(cont_bytes).lnot() & 0xFFFF
  let b15 = @simd.i8x16_extract_lane_u(input, 15)
  let mut m = start_mask
  let mut consumed = 16
  if b15 >= 0xC0 {
    m = start_mask & 0x7FFF
    consumed = 15
  }
  let lo = m & 0xFF
  let hi = (m >> 8) & 0xFF
  let shuffle = @simd.v128_or_(
    pack8_lo_v.unsafe_get(lo),
    pack8_hi_v.unsafe_get(hi),
  )
  let combined = @simd.v128_or_(
    @simd.v128_and_(@simd.i16x8_shl(input, 6), @simd.i8x16_splat(b'\xC0')),
    @simd.v128_and_(next, @simd.i8x16_splat(b'\x3F')),
  )
  let low = @simd.v128_bitselect(combined, input, lead_bytes)
  let high = @simd.v128_and_(
    @simd.v128_and_(@simd.i16x8_shr_u(input, 2), @simd.i8x16_splat(b'\x07')),
    @simd.i8x16_lt_s(input, @simd.i8x16_splat(b'\x00')),
  )
  let low_packed = @simd.i8x16_swizzle(low, shuffle)
  let high_packed = @simd.i8x16_swizzle(high, shuffle)
  let first = @simd.i8x16_shuffle(
    low_packed, high_packed, 0, 16, 1, 17, 2, 18, 3, 19, 4, 20, 5, 21, 6, 22, 7,
    23,
  )
  let second = @simd.i8x16_shuffle(
    low_packed, high_packed, 8, 24, 9, 25, 10, 26, 11, 27, 12, 28, 13, 29, 14, 30,
    15, 31,
  )
  @simd.v128_store(output, w, first)
  @simd.v128_store(output, w + lo.popcnt() * 2, second)
  pack_positions(consumed, m.popcnt())
}

///|
/// Linear-memory Wasm UTF-8 -> UTF-16LE vector loop. Uses native Wasm SIMD128
/// `V128` operations throughout: 16/32-byte ASCII widening, 2-byte pair lane
/// composition, lookup4 + swizzle/shuffle 1/2-byte mixed blocks (ported from
/// `src/generic/utf8_to_utf16/valid_utf8_to_utf16.h` block dispatch,
/// `utf8_lookup4_algorithm.h`, and `sse_convert_utf8_to_utf16.cpp`), SWAR
/// 3-byte CJK groups, and bounded validating scalar spans for 3/4-byte mixes
/// and tails. All loads are bounds-checked against `end` (and `i - start >= 4`
/// before reading `i - 3`), so no load touches bytes outside the view.
fn utf8_to_utf16_wasm_into(
  source : Bytes,
  start : Int32,
  end : Int32,
  view_start : Int32,
  output : FixedArray[Byte],
) -> Int32 raise TranscodeError {
  let m80 = @simd.i8x16_splat(b'\x80')
  let me0 = @simd.i8x16_splat(b'\xE0')
  let mc0 = @simd.i8x16_splat(b'\xC0')
  let m80c = @simd.i8x16_splat(b'\x80')
  let mut i = start
  let mut w = 0
  while i < end {
    if end - i >= 32 {
      let a = source.unsafe_extract_v128_aligned(i)
      let b = source.unsafe_extract_v128_aligned(i + 16)
      if !@simd.v128_any_true(@simd.v128_and_(@simd.v128_or_(a, b), m80)) {
        store_ascii16_as_u16le(a, output, w)
        store_ascii16_as_u16le(b, output, w + 32)
        i += 32
        w += 64
        continue
      }
      let v = a
      if !@simd.v128_any_true(@simd.v128_and_(v, m80)) {
        store_ascii16_as_u16le(v, output, w)
        i += 16
        w += 32
        continue
      }
      let cont_mask = @simd.i8x16_bitmask(
        @simd.i8x16_eq(@simd.v128_and_(v, mc0), m80c),
      )
      if cont_mask == 0xAAAA && utf8_two_byte_block_valid(v) {
        @simd.v128_store(output, w, utf8_two_byte_block_compose(v))
        i += 16
        w += 16
        continue
      }
      if i - start >= 4 &&
        w + 32 <= output.length() &&
        @simd.i8x16_all_true(@simd.i8x16_lt_u(v, me0)) {
        let prev1 = source.unsafe_extract_v128_aligned(i - 1)
        let prev2 = source.unsafe_extract_v128_aligned(i - 2)
        let prev3 = source.unsafe_extract_v128_aligned(i - 3)
        if !@simd.v128_any_true(wasm_utf8_block16_error(v, prev1, prev2, prev3)) {
          let next = source.unsafe_extract_v128_aligned(i + 1)
          let r = convert_1_2_utf8_16_wasm(v, next, output, w)
          i += packed_pos(r)
          w += 2 * packed_out(r)
          continue
        }
      }
      let b0 = source.unsafe_get(i).to_int()
      if (b0 & 0xF0) == 0xE0 && cjk4_utf8_to_u16le_swar(source, i, output, w) {
        i += 12
        w += 8
        continue
      }
      let r = utf8_to_utf16_span(source, i, i + 12, end, view_start, output, w)
      i = packed_pos(r)
      w = packed_out(r)
    } else {
      let r = utf8_to_utf16_span(source, i, end, end, view_start, output, w)
      i = packed_pos(r)
      w = packed_out(r)
    }
  }
  w
}

///|
/// Wasm UTF-8 -> UTF-16LE public dispatch: vector loop from
/// `SIMD_U8_TO_U16_MIN` input bytes when `simd=true`, scalar loop below
/// threshold and when `simd=false`. One exact-size allocation, zero-copy
/// `Bytes` result on success, exact `InvalidUtf8` offset on failure.
fn utf8_to_utf16_fast(
  input : BytesView,
  simd : Bool,
) -> Bytes raise TranscodeError {
  let length = input.length()
  if length == 0 {
    return b""
  }
  guard length <= MAX_U8_TO_U16_INPUT else {
    abort("transcode.utf8_to_utf16le: input exceeds maximum supported size")
  }
  let source = input.data()
  let base = input.start_offset()
  let end = base + length
  let est_units = if simd && length >= SIMD_U8_TO_U16_MIN {
    utf8_to_utf16_units_estimate_vector(source, base, end)
  } else {
    utf8_to_utf16_units_estimate(source, base, end)
  }
  let output : FixedArray[Byte] = FixedArray::make(est_units * 2, b'\x00')
  if simd && length >= SIMD_U8_TO_U16_MIN {
    let written = utf8_to_utf16_wasm_into(source, base, end, base, output)
    if written != output.length() {
      abort("transcode: internal UTF-16LE size estimate mismatch")
    }
  } else {
    let r = utf8_to_utf16_span(source, base, end, end, base, output, 0)
    if packed_pos(r) != end || packed_out(r) != output.length() {
      abort("transcode: internal UTF-16LE size estimate mismatch")
    }
  }
  output.unsafe_reinterpret_as_bytes()
}

///|
/// Wasm UTF-16LE -> UTF-8 public dispatch: parity check first (`OddByteLength`);
/// with `simd=true` and `length >= SIMD_U16_TO_U8_MIN`, vector pass 1 validates
/// pairing and computes exact UTF-8 length and vector pass 2 converts into one
/// exact `FixedArray[Byte]`; scalar estimator + scalar checked pass otherwise.
fn utf16_to_utf8_fast(
  input : BytesView,
  simd : Bool,
) -> Bytes raise TranscodeError {
  let length = input.length()
  if length % 2 != 0 {
    raise OddByteLength
  }
  if length == 0 {
    return b""
  }
  guard length <= MAX_U16_TO_U8_INPUT else {
    abort("transcode.utf16le_to_utf8: input exceeds maximum supported size")
  }
  let source = input.data()
  let base = input.start_offset()
  let end = base + length
  if simd && length >= SIMD_U16_TO_U8_MIN {
    let exact_len = utf16le_length_and_validate_vector(source, base, end, base)
    let output : FixedArray[Byte] = FixedArray::make(exact_len, b'\x00')
    let written = utf16le_to_utf8_vector_into(source, base, end, output)
    if written != exact_len {
      abort("transcode: internal UTF-8 vector length mismatch")
    }
    output.unsafe_reinterpret_as_bytes()
  } else {
    let est_len = utf16le_to_utf8_bytes_estimate(source, base, end)
    let output : FixedArray[Byte] = FixedArray::make(est_len, b'\x00')
    let r = utf16le_to_utf8_checked_span(
      source, base, end, end, base, output, 0,
    )
    if packed_out(r) != est_len {
      abort("transcode: internal UTF-8 size estimate mismatch")
    }
    output.unsafe_reinterpret_as_bytes()
  }
}

///|
/// Wasm UTF-16LE well-formedness validation: non-allocating vector surrogate
/// bitmask scan from `SIMD_VALIDATE_MIN` bytes when `simd=true`, scalar SWAR
/// loop otherwise. Odd byte length returns `false`.
fn is_valid_utf16le_fast(input : BytesView, simd : Bool) -> Bool {
  let length = input.length()
  if length % 2 != 0 {
    return false
  }
  if length == 0 {
    return true
  }
  let base = input.start_offset()
  let end = base + length
  let source = input.data()
  if simd && length >= SIMD_VALIDATE_MIN {
    is_valid_utf16le_vector(source, base, end)
  } else {
    is_valid_utf16le_scalar(source, base, end)
  }
}

///|
/// Wasm UTF-8 byte length from UTF-16LE: parity checked first, then vector
/// pairing + class-sum kernel from `SIMD_LENGTH_MIN` bytes when `simd=true`
/// and scalar SWAR/pairing loop otherwise. No UTF-8 buffer is allocated.
fn utf8_length_from_utf16le_fast(
  input : BytesView,
  simd : Bool,
) -> Int32 raise TranscodeError {
  let length = input.length()
  if length % 2 != 0 {
    raise OddByteLength
  }
  if length == 0 {
    return 0
  }
  let base = input.start_offset()
  let end = base + length
  let source = input.data()
  if simd && length >= SIMD_LENGTH_MIN {
    utf16le_length_and_validate_vector(source, base, end, base)
  } else {
    utf16le_validate_and_length_scalar(source, base, end, base)
  }
}
