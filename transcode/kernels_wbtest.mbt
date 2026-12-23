///|
/// Whitebox test outcome wrapper for `Eq`/`Debug` comparisons via `assert_eq`.
#derive(Eq, Debug)
enum WbOut[T] {
  WbOk(T)
  WbErr(TranscodeError)
}

///|
/// Maps a `WbOut[Int64]` packed-position result to `WbOut[Int32]` dropping the
/// position on success (for error parity comparisons across kernels).
fn wb_drop_pos(r : WbOut[Int64]) -> WbOut[Int32] {
  match r {
    WbOk(_) => WbOk(-1)
    WbErr(e) => WbErr(e)
  }
}

///|
/// Captures `utf8_to_utf16_span` into `output` at `dst` as `WbOut[Int64]`.
fn wb_u8_span(
  source : Bytes,
  start : Int32,
  stop_before : Int32,
  hard_end : Int32,
  view_start : Int32,
  output : FixedArray[Byte],
  dst : Int32,
) -> WbOut[Int64] {
  WbOk(
    utf8_to_utf16_span(
      source, start, stop_before, hard_end, view_start, output, dst,
    ),
  ) catch {
    err => WbErr(err)
  }
}

///|
/// Captures `utf16le_to_utf8_checked_span` into `WbOut[Int64]`.
fn wb_u16_checked(
  source : Bytes,
  start : Int32,
  stop_before : Int32,
  hard_end : Int32,
  view_start : Int32,
  output : FixedArray[Byte],
  dst : Int32,
) -> WbOut[Int64] {
  WbOk(
    utf16le_to_utf8_checked_span(
      source, start, stop_before, hard_end, view_start, output, dst,
    ),
  ) catch {
    err => WbErr(err)
  }
}

///|
/// Captures `utf16le_length_and_validate_vector` into `WbOut[Int32]`.
#cfg(any(target="native", target="wasm"))
fn wb_u16_vec_len(
  source : Bytes,
  start : Int32,
  end : Int32,
  view_start : Int32,
) -> WbOut[Int32] {
  WbOk(utf16le_length_and_validate_vector(source, start, end, view_start)) catch {
    err => WbErr(err)
  }
}

///|
/// Captures `utf16le_validate_and_length_scalar` into `WbOut[Int32]`.
fn wb_u16_scalar_len(
  source : Bytes,
  start : Int32,
  end : Int32,
  view_start : Int32,
) -> WbOut[Int32] {
  WbOk(utf16le_validate_and_length_scalar(source, start, end, view_start)) catch {
    err => WbErr(err)
  }
}

///|
/// Captures `utf16le_to_utf8` (public) into `WbOut[Bytes]`.
#cfg(any(target="native", target="wasm"))
fn wb_u16_pub_to_u8(view : BytesView, simd : Bool) -> WbOut[Bytes] {
  WbOk(utf16le_to_utf8(view, simd~)) catch {
    err => WbErr(err)
  }
}

///|
/// Independent test-local textbook length of valid UTF-16LE `source[start..end)`
/// computed by a simple code-unit loop (no module helpers).
fn wb_ref_u16_length(source : Bytes, start : Int32, end : Int32) -> Int32 {
  let mut total = 0
  let mut i = start
  while i < end {
    let u = source[i].to_int() | (source[i + 1].to_int() << 8)
    if u < 0x80 {
      total += 1
    } else if u < 0x800 || (u >= 0xD800 && u <= 0xDFFF) {
      total += 2
    } else {
      total += 3
    }
    i += 2
  }
  total
}

///|
/// Independent test-local UTF-16 pairing validity on even-length range.
#cfg(any(target="native", target="wasm"))
fn ref_pair_valid_u16(source : Bytes, start : Int32, end : Int32) -> Bool {
  let mut i = start
  while i < end {
    let u = source[i].to_int() | (source[i + 1].to_int() << 8)
    if u >= 0xD800 && u <= 0xDBFF {
      if i + 2 >= end {
        return false
      }
      let lo = source[i + 2].to_int() | (source[i + 3].to_int() << 8)
      if lo < 0xDC00 || lo > 0xDFFF {
        return false
      }
      i += 4
    } else if u >= 0xDC00 && u <= 0xDFFF {
      return false
    } else {
      i += 2
    }
  }
  true
}

///|
/// Independent expected byte offset of first invalid surrogate (assumes invalid).
#cfg(any(target="native", target="wasm"))
fn scalar_expected_off(source : Bytes, start : Int32, end : Int32) -> Int32 {
  let mut i = start
  while i < end {
    let u = source[i].to_int() | (source[i + 1].to_int() << 8)
    if u >= 0xD800 && u <= 0xDBFF {
      if i + 2 >= end {
        return i - start
      }
      let lo = source[i + 2].to_int() | (source[i + 3].to_int() << 8)
      if lo < 0xDC00 || lo > 0xDFFF {
        return i - start
      }
      i += 4
    } else if u >= 0xDC00 && u <= 0xDFFF {
      return i - start
    } else {
      i += 2
    }
  }
  -1
}

///|
/// Serializes code units to fresh little-endian `Bytes`.
fn wb_u16_bytes(units : Array[Int32]) -> Bytes {
  let b = FixedArray::make(units.length() * 2, b'\x00')
  for i in 0..<units.length() {
    b.unsafe_write_uint16_le(i * 2, units[i].to_uint16())
  }
  b.unsafe_reinterpret_as_bytes()
}

///|
/// Builds `V128` from 16 byte values.
#cfg(any(target="native", target="wasm"))
fn v128_from_bytes(bytes : Array[Int32]) -> V128 {
  let b = FixedArray::make(16, b'\x00')
  for k in 0..<16 {
    b[k] = bytes[k].to_byte()
  }
  b.unsafe_extract_v128_aligned(0)
}

///|
/// Simple xorshift64 PRNG for whitebox tests.
fn next_wb_rand(state : Ref[UInt64]) -> UInt64 {
  let mut x = state.val
  x = x ^ (x << 13)
  x = x ^ (x >> 7)
  x = x ^ (x << 17)
  state.val = x
  x
}

///|
/// Random integer in `[0, n)` (`n > 0`) for whitebox tests.
fn rand_wb_below(state : Ref[UInt64], n : Int32) -> Int32 {
  (next_wb_rand(state) & 0x7FFFFFFFUL).to_int() % n
}

///|
/// Checks guard bytes outside `[off, off + len)` equal `guard_b` (`assert_eq` raises).
fn assert_guards_wb(
  backing : Bytes,
  off : Int32,
  len : Int32,
  guard_b : Byte,
) -> Unit raise {
  let mut bad = 0
  for i in 0..<off {
    if backing[i] != guard_b {
      bad += 1
    }
  }
  for i in (off + len)..<backing.length() {
    if backing[i] != guard_b {
      bad += 1
    }
  }
  assert_eq(bad, 0)
}

///|
/// Independent Unicode Table 3-7 byte validator returning `-1` when valid or
/// view-relative byte offset of first malformed sequence.
fn indep_u8_off(view : BytesView) -> Int32 {
  let n = view.length()
  let mut i = 0
  while i < n {
    let b0 = view[i].to_int()
    if b0 < 0x80 {
      i += 1
    } else if b0 >= 0xC2 && b0 <= 0xDF {
      if i + 1 >= n || view[i + 1] < 0x80 || view[i + 1] > 0xBF {
        return i
      }
      i += 2
    } else if b0 >= 0xE0 && b0 <= 0xEF {
      let lo = if b0 == 0xE0 { 0xA0 } else { 0x80 }
      let hi = if b0 == 0xED { 0x9F } else { 0xBF }
      if i + 2 >= n ||
        view[i + 1].to_int() < lo ||
        view[i + 1].to_int() > hi ||
        view[i + 2] < 0x80 ||
        view[i + 2] > 0xBF {
        return i
      }
      i += 3
    } else if b0 >= 0xF0 && b0 <= 0xF4 {
      let lo = if b0 == 0xF0 { 0x90 } else { 0x80 }
      let hi = if b0 == 0xF4 { 0x8F } else { 0xBF }
      if i + 3 >= n ||
        view[i + 1].to_int() < lo ||
        view[i + 1].to_int() > hi ||
        view[i + 2] < 0x80 ||
        view[i + 2] > 0xBF ||
        view[i + 3] < 0x80 ||
        view[i + 3] > 0xBF {
        return i
      }
      i += 4
    } else {
      return i
    }
  }
  -1
}

///|
test "cursor pack/unpack roundtrip including extremes" {
  let pairs = [(0, 0), (1, 2), (123456, 789012), (2147483647, 2147483646)]
  for (p, o) in pairs {
    let pk = pack_positions(p, o)
    assert_eq(packed_pos(pk), p)
    assert_eq(packed_out(pk), o)
  }
}

///|
test "v128 load lane 0 is little-endian u16 of bytes 0..1 on unaligned view" {
  let raw : Bytes = b"\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0A\x0B\x0C\x0D\x0E\x0F\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1A\x1B\x1C\x1D\x1E\x1F\x20\x21"
  let view = raw[1:33] // odd absolute start offset inside backing Bytes
  assert_eq(view.length(), 32)
  assert_eq(view.start_offset(), 1)
  let v = view.unsafe_extract_v128_aligned(0)
  assert_eq(@simd.i16x8_extract_lane_u(v, 0), 0x0302U)
  assert_eq(@simd.i16x8_extract_lane_u(v, 1), 0x0504U)
  assert_eq(@simd.i16x8_extract_lane_u(v, 7), 0x1110U)
  assert_eq(@simd.i8x16_extract_lane_u(v, 0), 0x02U)
  assert_eq(@simd.i8x16_extract_lane_u(v, 15), 0x11U)
  for k in 0..<8 {
    let expect = view[k * 2].to_uint() | (view[k * 2 + 1].to_uint() << 8)
    assert_eq(@simd.i16x8_extract_lane_u(v, k), expect)
  }
  let v_odd = view.unsafe_extract_v128_aligned(3)
  assert_eq(@simd.i16x8_extract_lane_u(v_odd, 0), 0x0605U)
}

///|
test "SWAR surrogate mask, carry, and 4-unit pairing match state machine" {
  // Codes: class 0 = non-surrogate 0x0041, class 1 = high 0xD834, class 2 = low 0xDC11.
  let codes = [0x0041, 0xD834, 0xDC11]
  for a in 0..<3 {
    for b in 0..<3 {
      for c in 0..<3 {
        for d in 0..<3 {
          let classes = [a, b, c, d]
          let word = codes[a].to_uint64() |
            (codes[b].to_uint64() << 16) |
            (codes[c].to_uint64() << 32) |
            (codes[d].to_uint64() << 48)
          for prev_high in [false, true] {
            let carry = if prev_high { 0x8000UL } else { 0UL }
            // Reference state machine: `prev_high` models a preceding lane high.
            let mut ok = true
            let mut pending = prev_high
            for cls in classes {
              if pending {
                if cls == 2 {
                  pending = false
                } else {
                  ok = false
                  pending = false
                }
              } else if cls == 2 {
                ok = false
              } else if cls == 1 {
                pending = true
              }
            }
            assert_eq(swar_pairing_matches(word, carry), ok)
            let expect_carry = if d == 1 { 0x8000UL } else { 0UL }
            assert_eq(swar_pairing_carry(word), expect_carry)
            let sur = surrogate_mask_4le(word)
            for lane in 0..<4 {
              let bit_set = ((sur >> (lane * 16 + 15)) & 1UL) == 1UL
              assert_eq(bit_set, classes[lane] != 0)
            }
          }
        }
      }
    }
  }
}

///|
test "is_valid_utf16le_scalar SWAR carry across 8-byte word boundaries and tails" {
  assert_eq(is_valid_utf16le_scalar(b"\x00", 0, 1), false)
  let hi : UInt16 = 0xD83D
  let lo : UInt16 = 0xDE00
  let sp : UInt16 = 0x0041
  let valid_sets : Array[Array[UInt16]] = [
    [],
    [hi, lo],
    [sp, sp, sp, hi, lo],
    [sp, sp, sp, hi, lo, sp, sp, sp, sp],
    [hi, lo, sp, sp, sp, hi, lo, sp, sp, sp, hi, lo, sp, sp, sp],
    [sp, sp, sp, sp, sp, sp, sp, hi, lo],
    [hi, lo, hi, lo, hi, lo, hi, lo],
  ]
  for u in valid_sets {
    let bytes = wb_u16_bytes_from_u16(u)
    assert_eq(is_valid_utf16le_scalar(bytes, 0, bytes.length()), true)
    assert_eq(utf16le_valid_tail(bytes, 0, bytes.length(), false), true)
    assert_eq(
      wb_u16_scalar_len(bytes, 0, bytes.length(), 0),
      WbOk(wb_ref_u16_length(bytes, 0, bytes.length())),
    )
  }
  let bad_sets : Array[Array[UInt16]] = [
    [hi, sp, lo, sp],
    [sp, sp, sp, hi, sp, sp, sp, sp, sp],
    [sp, sp, sp, hi, lo, lo],
    [sp, sp, sp, hi],
    [lo, sp, sp, sp],
  ]
  for u in bad_sets {
    let b = wb_u16_bytes_from_u16(u)
    assert_eq(is_valid_utf16le_scalar(b, 0, b.length()), false)
    assert_eq(utf16le_valid_tail(b, 0, b.length(), false), false)
    let sl = wb_u16_scalar_len(b, 0, b.length(), 0)
    let ct = wb_u16_checked(
      b,
      0,
      b.length(),
      b.length(),
      0,
      FixedArray::make(b.length() * 2 + 16, b'\x00'),
      0,
    )
    assert_true(sl is WbErr(_))
    assert_eq(sl, wb_drop_pos(ct))
    assert_eq(is_valid_utf16le(b, simd=false), false)
    assert_eq(is_valid_utf16le(b, simd=true), false)
  }
}

///|
/// Serializes `Array[UInt16]` to little-endian `Bytes`.
fn wb_u16_bytes_from_u16(units : Array[UInt16]) -> Bytes {
  let b = FixedArray::make(units.length() * 2, b'\x00')
  for i in 0..<units.length() {
    b.unsafe_write_uint16_le(i * 2, units[i])
  }
  b.unsafe_reinterpret_as_bytes()
}

///|
test "utf8_to_utf16_span stop_before never splits sequences or reads later errors" {
  // Boundaries at bytes 0, 1, 3, 6, 10; invalid 0xFF sits at byte 10.
  let src = b"\x41\xC3\xA9\xE6\xB1\x89\xF0\x9F\x98\x80\xFF"
  for stop in 0..<src.length() {
    let out = FixedArray::make(128, b'\xAA')
    let r = wb_u8_span(src, 0, stop, src.length(), 0, out, 4)
    if stop <= 10 {
      match r {
        WbOk(pk) => {
          let pos = packed_pos(pk)
          let w = packed_out(pk)
          assert_true(pos == 0 || pos == 1 || pos == 3 || pos == 6 || pos == 10)
          assert_true(pos >= stop)
          if pos == 0 {
            assert_eq(stop, 0)
          }
          let s = try! @core_utf8.decode(src[:pos], ignore_bom=false)
          let expected = @core_utf16.encode(
            s,
            bom=false,
            endianness=@core_utf16.Little,
          )
          assert_eq(w - 4, expected.length())
          for i in 0..<expected.length() {
            assert_eq(out[4 + i], expected[i])
          }
          for i in 0..<4 {
            assert_eq(out[i], b'\xAA')
          }
        }
        WbErr(_) => fail("unexpected error before poison byte 10")
      }
    } else {
      assert_eq(r, WbErr(InvalidUtf8(10)))
    }
  }
}

///|

///|
/// Test-local scalar 3-byte UTF-8 decoder reference (`-1` on invalid).
#inline
fn decode_cjk3_u16(b0 : Int32, b1 : Int32, b2 : Int32) -> Int32 {
  if (b0 & 0xF0) != 0xE0 {
    return -1
  }
  let lo1 = if b0 == 0xE0 { 0xA0 } else { 0x80 }
  let hi1 = if b0 == 0xED { 0x9F } else { 0xBF }
  if b1 < lo1 || b1 > hi1 || (b2 & 0xC0) != 0x80 {
    return -1
  }
  ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
}

///|
/// Test-local byte extractor from a 12-byte pair `(x0, y0)` for indices `0..11`.
#inline
fn byte_of_12(x0 : UInt64, y0 : UInt32, idx : Int32) -> Int32 {
  if idx < 8 {
    ((x0 >> (idx * 8)) & 0xFFUL).to_int()
  } else {
    ((y0 >> ((idx - 8) * 8)) & 0xFFU).reinterpret_as_int()
  }
}

///|
test "decode_cjk3_u16 and cjk4_utf8_to_u16le_swar exact behavior and no partial writes" {
  assert_eq(decode_cjk3_u16(0xE0, 0xA0, 0x80), 0x800)
  assert_eq(decode_cjk3_u16(0xE0, 0x9F, 0xBF), -1)
  assert_eq(decode_cjk3_u16(0xE0, 0xA0, 0x7F), -1)
  assert_eq(decode_cjk3_u16(0xE0, 0xA0, 0xC0), -1)
  assert_eq(decode_cjk3_u16(0xED, 0x9F, 0xBF), 0xD7FF)
  assert_eq(decode_cjk3_u16(0xED, 0xA0, 0x80), -1)
  assert_eq(decode_cjk3_u16(0xEE, 0x80, 0x80), 0xE000)
  assert_eq(decode_cjk3_u16(0xEF, 0xBF, 0xBF), 0xFFFF)
  assert_eq(decode_cjk3_u16(0xDF, 0x80, 0x80), -1)
  assert_eq(decode_cjk3_u16(0xF0, 0x90, 0x80), -1)
  let good : Bytes = b"\xE6\xB1\x89\xE5\xAD\x97\xE4\xB8\xAD\xE6\x96\x87"
  assert_eq(byte_of_12(0x0706050403020100UL, 0x0B0A0908U, 0), 0)
  assert_eq(byte_of_12(0x0706050403020100UL, 0x0B0A0908U, 1), 1)
  assert_eq(byte_of_12(0x0706050403020100UL, 0x0B0A0908U, 7), 7)
  assert_eq(byte_of_12(0x0706050403020100UL, 0x0B0A0908U, 8), 8)
  assert_eq(byte_of_12(0x0706050403020100UL, 0x0B0A0908U, 11), 11)
  let out = FixedArray::make(32, b'\xEE')
  assert_true(cjk4_utf8_to_u16le_swar(good, 0, out, 5))
  let expect : Bytes = b"\x49\x6C\x57\x5B\x2D\x4E\x87\x65"
  for i in 0..<8 {
    assert_eq(out[5 + i], expect[i])
  }
  for i in 0..<5 {
    assert_eq(out[i], b'\xEE')
  }
  for i in 13..<32 {
    assert_eq(out[i], b'\xEE')
  }
  for lead_pos in [0, 3, 6, 9] {
    for bad_b in [0xDF, 0xF0, 0xED] {
      let arr = FixedArray::make(12, b'\x00')
      for k in 0..<12 {
        arr[k] = good[k]
      }
      arr[lead_pos] = bad_b.to_byte()
      if bad_b == 0xED {
        arr[lead_pos + 1] = b'\xA0'
      }
      let b = arr.unsafe_reinterpret_as_bytes()
      let o2 = FixedArray::make(32, b'\x77')
      assert_eq(cjk4_utf8_to_u16le_swar(b, 0, o2, 4), false)
      for i in 0..<32 {
        assert_eq(o2[i], b'\x77')
      }
    }
  }
}

///|
test "utf16le scalar checked span and estimator write exact bytes at nonzero dst" {
  let units = [
    0x41, 0x7F, 0x80, 0x7FF, 0x800, 0xD7FF, 0xE000, 0xFFFE, 0xFFFF, 0xFEFF, 0xD83D,
    0xDE00, 0xDBFF, 0xDFFF, 0xD800, 0xDC00,
  ]
  let b = wb_u16_bytes(units)
  let est = utf16le_to_utf8_bytes_estimate(b, 0, b.length())
  let ref_len = wb_ref_u16_length(b, 0, b.length())
  assert_eq(est, ref_len)
  let out = FixedArray::make(est + 32, b'\x99')
  let r = wb_u16_checked(b, 0, b.length(), b.length(), 0, out, 7)
  match r {
    WbOk(pk) => {
      assert_eq(packed_pos(pk), b.length())
      assert_eq(packed_out(pk), 7 + est)
    }
    WbErr(_) => fail("expected valid UTF-16LE")
  }
  let pub8 = utf16_to_utf8_fast(b, true)
  assert_eq(pub8.length(), est)
  for i in 0..<est {
    assert_eq(out[7 + i], pub8[i])
  }
  for i in 0..<7 {
    assert_eq(out[i], b'\x99')
  }
  for i in (7 + est)..<out.length() {
    assert_eq(out[i], b'\x99')
  }
  // Invalid surrogate checked span error parity with scalar length validator.
  let bad = wb_u16_bytes([0x41, 0xDC00, 0x42])
  assert_eq(
    wb_drop_pos(
      wb_u16_checked(
        bad,
        0,
        bad.length(),
        bad.length(),
        0,
        FixedArray::make(64, b'\x00'),
        0,
      ),
    ),
    wb_u16_scalar_len(bad, 0, bad.length(), 0),
  )
}

///|
#cfg(any(target="native", target="wasm"))
test "utf16le_to_utf8_valid_span stop_before consumes whole pairs and returns positions" {
  let pair_bytes = wb_u16_bytes([0x41, 0xD83D, 0xDE00, 0x42])
  let out3 = FixedArray::make(64, b'\x55')
  let r3 = utf16le_to_utf8_valid_span(pair_bytes, 0, 3, out3, 0)
  assert_eq(packed_pos(r3), 6)
  assert_eq(packed_out(r3), 5)
  assert_eq(pair_bytes.length(), 8)
  // Verify out3[0..5] is 'A' (0x41) + 4-byte emoji UTF-8 F0 9F 98 80? Compute exact:
  // High 0xD83D, low 0xDE00 -> U+1F600 -> F0 9F 98 80.
  assert_eq(out3[0], b'\x41')
  assert_eq(out3[1], b'\xF0')
  assert_eq(out3[2], b'\x9F')
  assert_eq(out3[3], b'\x98')
  assert_eq(out3[4], b'\x80')
  assert_eq(out3[5], b'\x55')
}

///|
test "utf16le_validate_length_tail and utf16le_valid_tail with prev_high carry" {
  let hi_lo = wb_u16_bytes([0xDC00, 0x0041]) // low surrogate completes carry, then 'A'
  assert_eq(
    utf16le_validate_length_tail(hi_lo, 0, hi_lo.length(), true, 0, 10L),
    13L,
  )
  assert_eq(utf16le_valid_tail(hi_lo, 0, hi_lo.length(), true), true)
  let with_hi = wb_u16_bytes([0xD83D, 0x0041])
  // prev_high = true at pos = 2 with end = 2 -> pending high at byte 0 unpaired.
  let t1 = try {
    let _ = utf16le_validate_length_tail(with_hi, 2, 2, true, 0, 0L)
    -999
  } catch {
    InvalidUtf16(o) => o
    _ => -888
  } noraise {
    _ => -777
  }
  assert_eq(t1, 0)
  assert_eq(utf16le_valid_tail(with_hi, 2, 2, true), false)
  // prev_high = true at pos = 2 with non-low unit at bytes 2..4 -> InvalidUtf16(0).
  let t2 = try {
    let _ = utf16le_validate_length_tail(
      with_hi,
      2,
      with_hi.length(),
      true,
      0,
      0L,
    )
    -999
  } catch {
    InvalidUtf16(o) => o
    _ => -888
  } noraise {
    _ => -777
  }
  assert_eq(t2, 0)
  assert_eq(utf16le_valid_tail(with_hi, 2, with_hi.length(), true), false)
}

///|
#cfg(any(target="native", target="wasm"))
test "vector length and validation kernels match scalar on exhaustive boundary placements" {
  let hi : Int32 = 0xD83D
  let lo : Int32 = 0xDE00
  for pos_units in [0, 1, 6, 7, 8, 14, 15, 16, 23, 31, 33] {
    for filler_kind in 0..<3 {
      let units : Array[Int32] = []
      for u in 0..<(pos_units + 12) {
        if u == pos_units {
          units.push(hi)
        } else if u == pos_units + 1 {
          units.push(lo)
        } else if filler_kind == 0 {
          units.push(0x41 + u % 20)
        } else if filler_kind == 1 {
          units.push(0x800 + u * 3 % 0x500)
        } else {
          units.push(if u % 2 == 0 { 0x80 } else { 0x7FF })
        }
      }
      let b = wb_u16_bytes(units)
      assert_eq(is_valid_utf16le_scalar(b, 0, b.length()), true)
      assert_eq(is_valid_utf16le_vector(b, 0, b.length()), true)
      assert_eq(
        wb_u16_vec_len(b, 0, b.length(), 0),
        WbOk(wb_ref_u16_length(b, 0, b.length())),
      )
      for corrupt in 0..<5 {
        let u2 = units.map(x => x)
        if corrupt == 0 {
          u2[pos_units + 1] = 0x43
        } else if corrupt == 1 {
          u2[units.length() - 1] = 0xDBFF
        } else if corrupt == 2 {
          u2[pos_units + 2] = 0xDC11
        } else if corrupt == 3 {
          u2[pos_units + 1] = 0x44
          u2[units.length() - 2] = 0xD800
          u2[units.length() - 1] = 0xDC00
        } else {
          let p7 = pos_units / 8 * 8 + 7
          for k in 0..<u2.length() {
            u2[k] = 0x61
          }
          u2[p7] = 0xD800
        }
        let bb = wb_u16_bytes(u2)
        let valid_ref = ref_pair_valid_u16(bb, 0, bb.length())
        let s_res = wb_u16_scalar_len(bb, 0, bb.length(), 0)
        let c_res = wb_drop_pos(
          wb_u16_checked(
            bb,
            0,
            bb.length(),
            bb.length(),
            0,
            FixedArray::make(bb.length() * 3 + 16, b'\x00'),
            0,
          ),
        )
        assert_eq(s_res, c_res)
        assert_eq(s_res is WbOk(_), valid_ref)
        assert_eq(is_valid_utf16le_scalar(bb, 0, bb.length()), valid_ref)
        assert_eq(is_valid_utf16le_vector(bb, 0, bb.length()), valid_ref)
        if !valid_ref {
          assert_eq(
            first_invalid_utf16le_offset(bb, 0, bb.length(), 0),
            scalar_expected_off(bb, 0, bb.length()),
          )
        }
        assert_eq(wb_u16_vec_len(bb, 0, bb.length(), 0), s_res)
        assert_eq(wb_u16_pub_to_u8(bb, false), wb_u16_pub_to_u8(bb, true))
        match s_res {
          WbErr(e) => {
            assert_eq(wb_u16_pub_to_u8(bb, false), WbErr(e))
            assert_eq(wb_u16_pub_to_u8(bb, true), WbErr(e))
          }
          WbOk(l) =>
            match wb_u16_pub_to_u8(bb, true) {
              WbOk(bytes) => assert_eq(bytes.length(), l)
              WbErr(_) => fail("public conversion disagreed with validator")
            }
        }
      }
    }
  }
  let good_b = wb_u16_bytes([0x41, 0xD83D, 0xDE00])
  assert_eq(first_invalid_utf16le_offset(good_b, 0, good_b.length(), 0), -1)
}

///|
#cfg(any(target="native", target="wasm"))
test "surrogate_low_mask_matches exhaustive over all 3^8 lane assignments and carry" {
  let classes = FixedArray::make(8, 0)
  let u16buf = FixedArray::make(16, b'\x00')
  let u16vals : Array[Int32] = [0x0123, 0xD834, 0xDC11]
  let mut bad_cases = 0
  for code in 0..<6561 {
    let mut n = code
    let mut low_mask = 0
    let mut high_mask = 0
    for lane in 0..<8 {
      let d = n % 3
      n = n / 3
      classes.unsafe_set(lane, d)
      if d == 1 {
        high_mask = high_mask | (1 << lane)
      } else if d == 2 {
        low_mask = low_mask | (1 << lane)
      }
      u16buf.unsafe_write_uint16_le(lane * 2, u16vals[d].to_uint16())
    }
    let v = u16buf.unsafe_extract_v128_aligned(0)
    if u16x8_high_mask(v) != high_mask ||
      u16x8_surrogate_mask(v) != (high_mask | low_mask) {
      bad_cases += 1
    }
    for prev_high in [false, true] {
      let mut ok = true
      let mut pending = prev_high
      for lane in 0..<8 {
        let c = classes.unsafe_get(lane)
        if pending {
          if c == 2 {
            pending = false
          } else {
            ok = false
            pending = false
          }
        } else if c == 2 {
          ok = false
        } else if c == 1 {
          pending = true
        }
      }
      if surrogate_low_mask_matches(low_mask, high_mask, prev_high) != ok {
        bad_cases += 1
      }
    }
  }
  assert_eq(bad_cases, 0)
}

///|
#cfg(any(target="native", target="wasm"))
test "utf8_two_byte_block_valid and compose exact on boundary and corrupted lanes" {
  let base_pairs = [
    0xC2, 0x80, 0xC3, 0xA9, 0xC3, 0xBC, 0xC3, 0xB1, 0xDF, 0xBF, 0xD0, 0x90, 0xC2,
    0xA2, 0xD3, 0xBF,
  ]
  let v_base = v128_from_bytes(base_pairs)
  assert_true(utf8_two_byte_block_valid(v_base))
  let out = FixedArray::make(64, b'\x00')
  @simd.v128_store(out, 0, utf8_two_byte_block_compose(v_base))
  let b_in_arr : Array[Byte] = base_pairs.map(x => x.to_byte())
  let b_in = Bytes::from_array(b_in_arr)
  let expected = utf8_to_utf16le(b_in, simd=false)
  for i in 0..<16 {
    assert_eq(out[i], expected[i])
  }
  for pos in 0..<16 {
    for bad_b in [0x00, 0x7F, 0x80, 0xBF, 0xC0, 0xC1, 0xC2, 0xDF, 0xE0, 0xFF] {
      let arr = base_pairs.map(x => x)
      arr[pos] = bad_b
      let vv = v128_from_bytes(arr)
      assert_eq(utf8_two_byte_block_valid(vv), ref_all_pairs_2byte(arr))
    }
  }
}

///|
/// Independent byte-level check that 16 bytes are 8 valid 2-byte sequences.
#cfg(any(target="native", target="wasm"))
fn ref_all_pairs_2byte(arr : Array[Int32]) -> Bool {
  for k in 0..<8 {
    let l = arr[2 * k]
    let c = arr[2 * k + 1]
    if l < 0xC2 || l > 0xDF || c < 0x80 || c > 0xBF {
      return false
    }
  }
  true
}

///|
#cfg(any(target="native", target="wasm"))
test "pack_u32x4_3byte_lanes and store_3byte8_vector match byte reference with exact guards" {
  let state = Ref(12345UL)
  let units = FixedArray::make(8, 0)
  let u16buf = FixedArray::make(16, b'\x00')
  let fixed8 = [0x0800, 0x0801, 0x1000, 0xD7FF, 0xE000, 0xFFFE, 0xFFFF, 0x7FFF]
  let mut mismatches = 0
  for round in 0..<2000 {
    for kk in 0..<8 {
      let u = if round == 0 {
        fixed8[kk]
      } else {
        let r = 0x800 + rand_wb_below(state, 0xF800)
        if r >= 0xD800 && r <= 0xDFFF {
          0xE000 + r % 1000
        } else {
          r
        }
      }
      units.unsafe_set(kk, u)
      u16buf.unsafe_write_uint16_le(kk * 2, u.to_uint16())
    }
    let v = u16buf.unsafe_extract_v128_aligned(0)
    let out = FixedArray::make(80, b'\x5A')
    store_3byte8_vector(v, out, 7)
    let mut expected_w = 7
    for i in 0..<8 {
      let u = units.unsafe_get(i)
      let b0 = (0xE0 | (u >> 12)).to_byte()
      let b1 = (0x80 | ((u >> 6) & 0x3F)).to_byte()
      let b2 = (0x80 | (u & 0x3F)).to_byte()
      if out[expected_w] != b0 ||
        out[expected_w + 1] != b1 ||
        out[expected_w + 2] != b2 {
        mismatches += 1
      }
      expected_w += 3
    }
    for i in 0..<7 {
      if out[i] != b'\x5A' {
        mismatches += 1
      }
    }
    for i in (7 + 24)..<80 {
      if out[i] != b'\x5A' {
        mismatches += 1
      }
    }
  }
  assert_eq(mismatches, 0)
}

///|
#cfg(any(target="native", target="wasm"))
test "utf16le_to_utf8_vector_into writes exact bytes for pure and mixed classes" {
  for mode in 0..<5 {
    for n_units in 0..<160 {
      let units : Array[Int32] = []
      for u in 0..<n_units {
        if mode == 0 {
          units.push(u % 0x80)
        } else if mode == 1 {
          units.push(0x80 + u * 7 % 0x780)
        } else if mode == 2 {
          let v = 0x800 + u * 13 % 0xD000
          units.push(
            if v >= 0xD800 && v <= 0xDFFF {
              0xE000 + u % 1000
            } else {
              v
            },
          )
        } else if mode == 3 {
          if u % 4 == 0 {
            units.push(0xD800 + u % 0x400)
            units.push(0xDC00 + u % 0x400)
          } else {
            units.push(0x41 + u % 50)
          }
        } else {
          let r = u % 10
          if r < 3 {
            units.push(u % 0x80)
          } else if r < 5 {
            units.push(0x100 + u % 0x600)
          } else if r < 8 {
            units.push(0x2000 + u % 0x5000)
          } else {
            units.push(0x41)
          }
        }
      }
      let b = wb_u16_bytes(units)
      assert_eq(ref_pair_valid_u16(b, 0, b.length()), true)
      let expected = utf16le_to_utf8(b, simd=false)
      let out = FixedArray::make(expected.length() + 64, b'\x33')
      let w = utf16le_to_utf8_vector_into(b, 0, b.length(), out)
      assert_eq(w, expected.length())
      let mut bad_b = 0
      for i in 0..<w {
        if out[i] != expected[i] {
          bad_b += 1
        }
      }
      for i in w..<out.length() {
        if out[i] != b'\x33' {
          bad_b += 1
        }
      }
      assert_eq(bad_b, 0)
      assert_eq(utf16le_to_utf8(b, simd=true), expected)
      assert_eq(utf16le_to_utf8(b, simd=false), expected)
    }
  }
}

///|
test "utf16le vector length flush boundary at 4096 vectors and large non-ASCII lanes" {
  let units : Array[Int32] = []
  for u in 0..<70_000 {
    if u % 97 == 96 {
      units.push(0xD800)
      units.push(0xDC00)
    } else if u % 3 == 0 {
      units.push(0x0800 + u % 0x4000)
    } else if u % 3 == 1 {
      units.push(0x0080 + u % 0x700)
    } else {
      units.push(0xE000 + u % 0x1000)
    }
  }
  let b = wb_u16_bytes(units)
  let expected = wb_ref_u16_length(b, 0, b.length())
  assert_eq(utf16le_validate_and_length_scalar(b, 0, b.length(), 0), expected)
  assert_eq(utf8_length_from_utf16le(b, simd=false), expected)
  assert_eq(utf8_length_from_utf16le(b, simd=true), expected)
  let ascii_units : Array[Int32] = []
  for u in 0..<80_000 {
    ascii_units.push(0x30 + u % 10)
  }
  let ab = wb_u16_bytes(ascii_units)
  assert_eq(utf8_length_from_utf16le(ab, simd=true), 80_000)
  assert_eq(utf8_length_from_utf16le(ab, simd=false), 80_000)
}

///|
#cfg(any(target="native", target="wasm"))
test "utf16le_length_and_validate_vector large pure ASCII block base accounting" {
  let ascii_units : Array[Int32] = []
  for u in 0..<80_000 {
    ascii_units.push(0x30 + u % 10)
  }
  let ab = wb_u16_bytes(ascii_units)
  assert_eq(utf16le_length_and_validate_vector(ab, 0, ab.length(), 0), 80_000)
}

///|
test "scalar and vector utf8_to_utf16 kernels direct error parity across vector blocks" {
  let state = Ref(0x5555_AAAA_3333_CCCCUL)
  for iter in 0..<3000 {
    let sb = StringBuilder()
    let n_chars = rand_wb_below(state, 40)
    for _ in 0..<n_chars {
      let r = rand_wb_below(state, 5)
      let cp = if r == 0 {
        0x41 + rand_wb_below(state, 26)
      } else if r == 1 {
        0x80 + rand_wb_below(state, 0x700)
      } else if r == 2 {
        0x800 + rand_wb_below(state, 0xCF00)
      } else if r == 3 {
        0x10000 + rand_wb_below(state, 0x100000)
      } else {
        0xE000 + rand_wb_below(state, 0x1000)
      }
      match cp.to_char() {
        Some(c) => sb.write_char(c)
        None => sb.write_char('x')
      }
    }
    let valid_u8 = @core_utf8.encode(sb.to_string(), bom=false)
    let n = valid_u8.length() + rand_wb_below(state, 5)
    let raw = FixedArray::make(n.max(1), b'\x00')
    for i in 0..<valid_u8.length() {
      raw[i] = valid_u8[i]
    }
    let inject = if iter % 3 == 0 { 0 } else { 1 + rand_wb_below(state, 3) }
    let bad_bytes = [0x80, 0xC0, 0xC1, 0xE0, 0xED, 0xF0, 0xF4, 0xF5, 0xFF, 0xBF]
    for _ in 0..<inject {
      let pos = rand_wb_below(state, raw.length())
      raw[pos] = bad_bytes[rand_wb_below(state, bad_bytes.length())].to_byte()
    }
    let full = raw.unsafe_reinterpret_as_bytes()
    let off = iter % 16 // unaligned subview offsets 0..15
    let backing = FixedArray::make(full.length() + off + 8, b'\xA5')
    for i in 0..<full.length() {
      backing[off + i] = full[i]
    }
    let backing_b = backing.unsafe_reinterpret_as_bytes()
    let view = backing_b[off:off + full.length()]
    let expected = wb_u8_to_u16_ref(view)
    assert_eq(wb_u8_pub(view, false), expected)
    assert_eq(wb_u8_pub(view, true), expected)
    assert_guards_wb(backing_b, off, full.length(), b'\xA5')
  }
}

///|
/// Independent expected `WbOut[Bytes]` using core decode/encode oracles plus
/// our independent byte-grammar offset for malformed inputs.
fn wb_u8_to_u16_ref(view : BytesView) -> WbOut[Bytes] {
  let off = indep_u8_off(view)
  if off < 0 {
    let s = try! @core_utf8.decode(view, ignore_bom=false)
    WbOk(@core_utf16.encode(s, bom=false, endianness=@core_utf16.Little))
  } else {
    WbErr(InvalidUtf8(off))
  }
}

///|
/// Captures public `utf8_to_utf16le` into `WbOut[Bytes]`.
fn wb_u8_pub(view : BytesView, simd : Bool) -> WbOut[Bytes] {
  WbOk(utf8_to_utf16le(view, simd~)) catch {
    err => WbErr(err)
  }
}

///|
#cfg(target="native")
test "native utf8_to_utf16_vector_into direct dst offset and guard preservation" {
  let src = b"\xC3\xA9" +
    b"0123456789abcdef" +
    b"\xE6\xB1\x89\xE5\xAD\x97\xE4\xB8\xAD\xE6\x96\x87" +
    b"ABCDEFGH" +
    b"\xF0\x9F\x98\x80" +
    b"tail text 1234567890"
  let backing = FixedArray::make(src.length() + 32, b'\x5A')
  for i in 0..<src.length() {
    backing[11 + i] = src[i]
  }
  let bb = backing.unsafe_reinterpret_as_bytes()
  let view = bb[11:11 + src.length()]
  let expected = utf8_to_utf16le(view, simd=false)
  let out = FixedArray::make(expected.length() + 32, b'\x77')
  let w = utf8_to_utf16_vector_into(
    bb,
    view.start_offset(),
    view.start_offset() + view.length(),
    view.start_offset(),
    out,
    13,
  )
  assert_eq(w, 13 + expected.length())
  for i in 0..<expected.length() {
    assert_eq(out[13 + i], expected[i])
  }
  for i in 0..<13 {
    assert_eq(out[i], b'\x77')
  }
  for i in (13 + expected.length())..<out.length() {
    assert_eq(out[i], b'\x77')
  }
  // Malformed sequence at view-relative byte 33 (clean boundary after C3 A9 at 31..32).
  let raw2 = FixedArray::make(90, b'y')
  raw2[41] = b'\xC3'
  raw2[42] = b'\xA9'
  raw2[43] = b'\xE0'
  raw2[44] = b'\x80'
  raw2[45] = b'\x80'
  let b3 = raw2.unsafe_reinterpret_as_bytes()
  let v3 = b3[10:90]
  let rb = FixedArray::make(512, b'\x00')
  let r_vec = try {
    let _ = utf8_to_utf16_vector_into(
      b3,
      v3.start_offset(),
      v3.start_offset() + v3.length(),
      v3.start_offset(),
      rb,
      0,
    )
    -1
  } catch {
    InvalidUtf8(o) => o
    _ => -5
  } noraise {
    _ => -6
  }
  assert_eq(r_vec, 33)
  assert_eq(indep_u8_off(v3), 33)
}

///|
#cfg(target="wasm")
test "wasm convert_1_2_utf8_16_wasm and wasm_utf8_block16_error on random 1/2-byte blocks" {
  let state = Ref(0x9999_1111_2222_3333UL)
  for _ in 0..<5000 {
    let pool : Array[Byte] = []
    for _ in 0..<40 {
      if rand_wb_below(state, 3) == 0 {
        pool.push(rand_wb_below(state, 0x80).to_byte())
      } else {
        let cp = 0x80 + rand_wb_below(state, 0x780)
        pool.push((0xC0 | (cp >> 6)).to_byte())
        pool.push((0x80 | (cp & 0x3F)).to_byte())
      }
    }
    let boundaries : Array[Int32] = [0]
    let mut p = 0
    while p < pool.length() {
      let b0 = pool[p].to_int()
      if b0 >= 0xC0 {
        p += 2
      } else {
        p += 1
      }
      boundaries.push(p)
    }
    let start_p = boundaries[rand_wb_below(
        state,
        (boundaries.length() - 12).max(1),
      )]
    if start_p + 20 > pool.length() || start_p < 4 {
      continue
    }
    let full_arr = FixedArray::make(pool.length() + 32, b'a')
    for k in 0..<pool.length() {
      full_arr[k] = pool[k]
    }
    let full = full_arr.unsafe_reinterpret_as_bytes()
    let abs_start = start_p
    let v = full.unsafe_extract_v128_aligned(abs_start)
    let next = full.unsafe_extract_v128_aligned(abs_start + 1)
    let p1 = full.unsafe_extract_v128_aligned(abs_start - 1)
    let p2 = full.unsafe_extract_v128_aligned(abs_start - 2)
    let p3 = full.unsafe_extract_v128_aligned(abs_start - 3)
    assert_false(@simd.v128_any_true(wasm_utf8_block16_error(v, p1, p2, p3)))
    let out = FixedArray::make(128, b'\x00')
    let r = convert_1_2_utf8_16_wasm(v, next, out, 4)
    let consumed = packed_pos(r)
    let cp_count = packed_out(r)
    assert_true(consumed == 15 || consumed == 16)
    let prefix = full[abs_start:abs_start + consumed]
    let expected = try! utf8_to_utf16le(prefix, simd=false)
    assert_eq(expected.length(), cp_count * 2)
    for i in 0..<expected.length() {
      assert_eq(out[4 + i], expected[i])
    }
    // Slice ending at pool.length(), a whole code point boundary of pool, so
    // win is always well-formed UTF-8 regardless of start_p.
    let win = full[abs_start:pool.length()]
    assert_eq(
      try! utf8_to_utf16le(win, simd=true),
      try! utf8_to_utf16le(win, simd=false),
    )
  }
  let bad_inputs : Array[Bytes] = [
    b"\xC0\xAF\x41\x41\x41\x41\x41\x41\x41\x41\x41\x41\x41\x41\x41\x41", b"\xED\xA0\x80\x41\x41\x41\x41\x41\x41\x41\x41\x41\x41\x41\x41\x41",
    b"\xF4\x90\x80\x80\x41\x41\x41\x41\x41\x41\x41\x41\x41\x41\x41\x41", b"\x80\x41\x41\x41\x41\x41\x41\x41\x41\x41\x41\x41\x41\x41\x41\x41",
  ]
  for bb in bad_inputs {
    let v = bb.unsafe_extract_v128_aligned(0)
    let z = @simd.i8x16_splat(b'a')
    assert_true(@simd.v128_any_true(wasm_utf8_block16_error(v, z, z, z)))
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "utf8_to_utf16_units_estimate_vector matches scalar estimator on arbitrary bytes" {
  let state = Ref(0x2468_ACE0_1357_9BDFUL)
  let mut bad = 0
  for iter in 0..<6000 {
    let n = if iter < 80 { iter } else { rand_wb_below(state, 300) }
    let arr = FixedArray::make(n, b'\x00')
    for i in 0..<n {
      arr[i] = rand_wb_below(state, 256).to_byte()
    }
    let off = iter % 5
    // Include non-zero absolute start inside backing to test offset arithmetic.
    let back = FixedArray::make(n + off + 4, b'\xAA')
    for i in 0..<n {
      back[off + i] = arr[i]
    }
    let bb = back.unsafe_reinterpret_as_bytes()
    let s1 = utf8_to_utf16_units_estimate(bb, off, off + n)
    let s2 = utf8_to_utf16_units_estimate_vector(bb, off, off + n)
    if s1 != s2 || s1 < 0 {
      bad += 1
    }
  }
  assert_eq(bad, 0)
}

///|
test "latin4_utf8_to_u16le_swar and emoji2_utf8_to_u16le_swar exact output and guards" {
  let lat : Bytes = b"\xC2\x80\xDF\xBF\xC3\xA9\xC2\xA2"
  let lout = FixedArray::make(24, b'\x77')
  assert_true(latin4_utf8_to_u16le_swar(lat, 0, lout, 3))
  let lexp : Bytes = b"\x80\x00\xFF\x07\xE9\x00\xA2\x00"
  for i in 0..<8 {
    assert_eq(lout[3 + i], lexp[i])
  }
  for i in 0..<3 {
    assert_eq(lout[i], b'\x77')
  }
  for i in 11..<24 {
    assert_eq(lout[i], b'\x77')
  }
  // Invalid lane positions 0..3 -> returns false and writes nothing.
  for k in 0..<4 {
    for bad_b in [0xC0, 0xC1, 0xE0, 0x80] {
      let arr = lat.to_fixedarray()
      arr[2 * k] = bad_b.to_byte()
      let bb = arr.unsafe_reinterpret_as_bytes()
      let o2 = FixedArray::make(24, b'\x55')
      assert_eq(latin4_utf8_to_u16le_swar(bb, 0, o2, 4), false)
      for j in 0..<24 {
        assert_eq(o2[j], b'\x55')
      }
    }
    // Bad continuation byte in pair k.
    let arr2 = lat.to_fixedarray()
    arr2[2 * k + 1] = b'\x7F'
    let bb2 = arr2.unsafe_reinterpret_as_bytes()
    assert_eq(
      latin4_utf8_to_u16le_swar(bb2, 0, FixedArray::make(16, b'\x00'), 0),
      false,
    )
  }
  let em : Bytes = b"\xF0\x90\x80\x80\xF4\x8F\xBF\xBF"
  let eout = FixedArray::make(24, b'\x66')
  assert_true(emoji2_utf8_to_u16le_swar(em, 0, eout, 5))
  let eexp : Bytes = b"\x00\xD8\x00\xDC\xFF\xDB\xFF\xDF"
  for i in 0..<8 {
    assert_eq(eout[5 + i], eexp[i])
  }
  for i in 0..<5 {
    assert_eq(eout[i], b'\x66')
  }
  for i in 13..<24 {
    assert_eq(eout[i], b'\x66')
  }
  // Invalid second sequence cases: F0 80 (overlong), F4 90 (too large), F5 lead, bad conts.
  for
    bad_seq in [
      b"\xF0\x80\x80\x80", b"\xF4\x90\x80\x80", b"\xF5\x80\x80\x80", b"\xEF\x80\x80\x80",
      b"\xF0\x9F\x41\x80",
    ] {
    let buf = FixedArray::make(8, b'\x00')
    // First 4 bytes = F0 90 80 80 (valid U+10000), last 4 = bad_seq:
    buf[0] = b'\xF0'
    buf[1] = b'\x90'
    buf[2] = b'\x80'
    buf[3] = b'\x80'
    for j in 0..<4 {
      buf[4 + j] = bad_seq[j]
    }
    let bb = buf.unsafe_reinterpret_as_bytes()
    let o3 = FixedArray::make(24, b'\x33')
    assert_eq(emoji2_utf8_to_u16le_swar(bb, 0, o3, 0), false)
    for j in 0..<24 {
      assert_eq(o3[j], b'\x33')
    }
  }
  // Also corrupt first sequence lead/cont to exercise emoji4_bad on first word.
  for p in [0, 1, 2, 3] {
    let buf = em.to_fixedarray()
    buf[p] = b'\xF5'
    let bb = buf.unsafe_reinterpret_as_bytes()
    assert_eq(
      emoji2_utf8_to_u16le_swar(bb, 0, FixedArray::make(16, b'\x00'), 0),
      false,
    )
  }
}
