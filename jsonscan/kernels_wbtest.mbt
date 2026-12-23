///|
/// White-box outcome for `UInt32` returning helpers.
#derive(Eq, Debug)
enum WbU32Outcome {
  /// Returned `UInt32` value.
  WbU32Ok(UInt32)
  /// Raised `UnescapeError`.
  WbU32Err(UnescapeError)
}

///|
/// White-box outcome for `UInt64` returning helpers.
#derive(Eq, Debug)
enum WbU64Outcome {
  /// Returned `UInt64` value.
  WbU64Ok(UInt64)
  /// Raised `UnescapeError`.
  WbU64Err(UnescapeError)
}

///|
/// Captures `hex4_truncated` into `WbU32Outcome`.
fn capture_hex4_trunc(
  input : BytesView,
  digit_start : Int32,
  end : Int32,
  blame : Int32,
) -> WbU32Outcome {
  try hex4_truncated(input, digit_start, end, blame) catch {
    e => WbU32Err(e)
  } noraise {
    v => WbU32Ok(v)
  }
}

///|
/// Local wb LCG closure.
#cfg(not(target="wasm-gc"))
fn make_rng_wb(seed : UInt32) -> () -> UInt32 {
  let mut s = seed
  () => {
    s = s * 1664525U + 1013904223U
    s
  }
}

///|
/// Local wb integer draw in `[0, bound)` (`bound > 0`).
#cfg(any(target="native", target="wasm"))
fn rand_int_wb(rng : () -> UInt32, bound : Int32) -> Int32 {
  (rng() % bound.reinterpret_as_uint()).reinterpret_as_int()
}

///|
/// Local wb codepoint to `Char`.
#cfg(target="js")
fn char_wb(cp : Int32) -> Char {
  match cp.to_char() {
    Some(c) => c
    None => abort("bad char in wb test")
  }
}

///|
/// Independent whitespace predicate by integer code for wb tests.
fn spec_ws_wb(i : Int32) -> Bool {
  i == 32 || i == 9 || i == 10 || i == 13
}

///|
/// Independent structural predicate by integer code for wb tests.
fn spec_struct_wb(i : Int32) -> Bool {
  i == 123 || i == 125 || i == 91 || i == 93 || i == 58 || i == 44
}

///|
test "wb: escape_map and hex_val32 match independent spec on all 256 entries" {
  assert_eq(escape_map.length(), 256)
  assert_eq(hex_val32.length(), 256)
  for i in 0..<256 {
    let expected_esc : Byte = match i {
      34 => 34
      92 => 92
      47 => 47
      98 => 8
      102 => 12
      110 => 10
      114 => 13
      116 => 9
      _ => 0
    }
    assert_eq(escape_map.unsafe_get(i), expected_esc)
    let expected_hex : UInt32 = if i >= 48 && i <= 57 {
      (i - 48).reinterpret_as_uint()
    } else if i >= 65 && i <= 70 {
      (i - 65 + 10).reinterpret_as_uint()
    } else if i >= 97 && i <= 102 {
      (i - 97 + 10).reinterpret_as_uint()
    } else {
      0xFFFFFFFFU
    }
    assert_eq(hex_val32.unsafe_get(i), expected_hex)
    assert_eq(is_json_ws_byte(i.to_byte()), spec_ws_wb(i))
    assert_eq(is_structural_byte(i.to_byte()), spec_struct_wb(i))
  }
}

///|
test "wb: hex4_bits exact for all 65536 4-hex values and invalid positions" {
  let alpha : Bytes = b"0123456789abcdef"
  let upper_alpha : Bytes = b"0123456789ABCDEF"
  for v in 0..<65536 {
    let buf = Bytes::makei(11, i => {
      if i >= 3 && i < 7 {
        let shift = (6 - i) * 4
        let nib = (v >> shift) & 15
        if i % 2 == 0 {
          upper_alpha[nib]
        } else {
          alpha[nib]
        }
      } else {
        0xFF
      }
    })
    assert_eq(hex4_bits(buf[:], 3), v.reinterpret_as_uint())
  }
  for pos in 0..<4 {
    let b = Bytes::makei(6, i => if i == pos { b'g' } else { b'a' })
    let h = hex4_bits(b[:], 0)
    assert_true(h > 0xFFFFU)
  }
}

///|
test "wb: hex4_truncated valid return and left-to-right error ordering" {
  let valid = b"0aF90aF9"
  assert_eq(capture_hex4_trunc(valid[:], 0, 8, 0), WbU32Ok(0x0AF9U))
  assert_eq(capture_hex4_trunc(valid[:], 0, 4, 0), WbU32Ok(0x0AF9U))
  assert_eq(capture_hex4_trunc(valid[:], 4, 8, 4), WbU32Ok(0x0AF9U))
  assert_eq(
    capture_hex4_trunc(valid[:], 0, 3, 99),
    WbU32Err(UnescapeError::UnclosedString),
  )
  assert_eq(
    capture_hex4_trunc(valid[:], 0, 2, 99),
    WbU32Err(UnescapeError::UnclosedString),
  )
  assert_eq(
    capture_hex4_trunc(valid[:], 0, 1, 99),
    WbU32Err(UnescapeError::UnclosedString),
  )
  assert_eq(
    capture_hex4_trunc(valid[:], 0, 0, 99),
    WbU32Err(UnescapeError::UnclosedString),
  )
  let bad = b"0g34"
  assert_eq(
    capture_hex4_trunc(bad[:], 0, 1, 77),
    WbU32Err(UnescapeError::UnclosedString),
  )
  assert_eq(
    capture_hex4_trunc(b"g000"[:], 0, 1, 77),
    WbU32Err(UnescapeError::InvalidEscape(77)),
  )
  assert_eq(
    capture_hex4_trunc(bad[:], 0, 2, 77),
    WbU32Err(UnescapeError::InvalidEscape(77)),
  )
  let bad2 = b"0ag4"
  assert_eq(
    capture_hex4_trunc(bad2[:], 0, 3, 55),
    WbU32Err(UnescapeError::InvalidEscape(55)),
  )
}

///|
#cfg(target="js")
fn char_string_wb_js(cp : Int32) -> String {
  let sb = StringBuilder(capacity=4)
  sb.write_char(char_wb(cp))
  sb.to_string()
}

///|
#cfg(target="js")
test "wb js: codepoint_utf8_len and write_codepoint_utf8 match @utf8.encode" {
  let cps : Array[Int32] = [
    0, 1, 0x7F, 0x80, 0x7FF, 0x800, 0xD7FF, 0xE000, 0xFFFF, 0x10000, 0x10001, 0x10FFFF,
  ]
  let rng = make_rng_wb(99U)
  for _ in 0..<300 {
    let raw = (rng() % 0x110000U).reinterpret_as_int()
    if raw < 0xD800 || raw > 0xDFFF {
      cps.push(raw)
    }
  }
  for cp in cps {
    let expected = @utf8.encode(char_string_wb_js(cp))
    assert_eq(codepoint_utf8_len(cp.reinterpret_as_uint()), expected.length())
    let out : FixedArray[Byte] = FixedArray::make(12, b'\xEE')
    let written = write_codepoint_utf8(out, 3, cp.reinterpret_as_uint())
    assert_eq(written, expected.length())
    for i in 0..<12 {
      if i < 3 || i >= 3 + expected.length() {
        assert_eq(out[i], b'\xEE')
      } else {
        assert_eq(out[i], expected[i - 3])
      }
    }
  }
}

///|
#cfg(target="js")
fn capture_decode_escape_js(
  input : BytesView,
  bs : Int32,
  out : FixedArray[Byte],
  dst : Int32,
) -> WbU64Outcome {
  try decode_escape_into(input, bs, out, dst) catch {
    e => WbU64Err(e)
  } noraise {
    v => WbU64Ok(v)
  }
}

///|
#cfg(target="js")
test "wb js: decode_escape_into packed values and error variants" {
  let out : FixedArray[Byte] = FixedArray::make(32, b'\xAA')
  assert_eq(
    capture_decode_escape_js(b"\\n...", 0, out, 5),
    WbU64Ok((2UL << 32) | 1UL),
  )
  assert_eq(out[5], b'\n')
  let sp = b"\\uD83D\\uDE00\""
  assert_eq(
    capture_decode_escape_js(sp, 0, out, 2),
    WbU64Ok((12UL << 32) | 4UL),
  )
  assert_eq(out[2], 0xF0)
  assert_eq(out[3], 0x9F)
  assert_eq(out[4], 0x98)
  assert_eq(out[5], 0x80)
  let o : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  assert_eq(
    capture_decode_escape_js(b"\\", 0, o, 0),
    WbU64Err(UnescapeError::UnclosedString),
  )
  assert_eq(
    capture_decode_escape_js(b"\\q\"", 0, o, 0),
    WbU64Err(UnescapeError::InvalidEscape(0)),
  )
}

///|
#cfg(target="js")
test "wb js: input_offset_of_output_byte and find_malformed_utf8" {
  let inp = b"\"a\\u0041\xC3\xA9\\u0080\""
  assert_eq(input_offset_of_output_byte(inp, 1, 16, 0), 1)
  assert_eq(input_offset_of_output_byte(inp, 1, 16, 1), 2)
  assert_eq(input_offset_of_output_byte(inp, 1, 16, 2), 8)
  assert_eq(input_offset_of_output_byte(inp, 1, 16, 3), 9)
  assert_eq(input_offset_of_output_byte(inp, 1, 16, 4), 10)
  assert_eq(input_offset_of_output_byte(inp, 1, 16, 5), 10)
  let inp2 = b"\"e\\n\\uD83D\\uDE00x\""
  assert_eq(input_offset_of_output_byte(inp2, 1, 17, 0), 1)
  assert_eq(input_offset_of_output_byte(inp2, 1, 17, 1), 2)
  assert_eq(input_offset_of_output_byte(inp2, 1, 17, 2), 4)
  assert_eq(input_offset_of_output_byte(inp2, 1, 17, 3), 4)
  assert_eq(input_offset_of_output_byte(inp2, 1, 17, 4), 4)
  assert_eq(input_offset_of_output_byte(inp2, 1, 17, 5), 4)
  assert_eq(input_offset_of_output_byte(inp2, 1, 17, 6), 16)
  assert_eq(input_offset_of_output_byte(inp2, 1, 17, 7), 17)
  // find_malformed_utf8 valid fallback and malformed positions across lead classes.
  assert_eq(find_malformed_utf8(b"abc"[:]), 0)
  assert_eq(find_malformed_utf8(b"\x80"[:]), 0)
  assert_eq(find_malformed_utf8(b"a\xC2\x80b"[:]), 0)
  assert_eq(find_malformed_utf8(b"a\xC2"[:]), 1)
  assert_eq(find_malformed_utf8(b"a\xC2\x20"[:]), 1)
  assert_eq(find_malformed_utf8(b"a\xE2\x82\xAC"[:]), 0)
  assert_eq(find_malformed_utf8(b"a\xE2\x82\x20"[:]), 1)
  assert_eq(find_malformed_utf8(b"\xE0\x80\x80"[:]), 0)
  assert_eq(find_malformed_utf8(b"\xED\xA0\x80"[:]), 0)
  assert_eq(find_malformed_utf8(b"\xE0\xA0"[:]), 0)
  assert_eq(find_malformed_utf8(b"\xF0\x9F\x98\x80"[:]), 0)
  assert_eq(find_malformed_utf8(b"\xF0\x80\x80\x80"[:]), 0)
  assert_eq(find_malformed_utf8(b"\xF4\x90\x80\x80"[:]), 0)
  assert_eq(find_malformed_utf8(b"\xF1\x80\x80\x20"[:]), 0)
  assert_eq(find_malformed_utf8(b"\xF1\x80\x80"[:]), 0)
  assert_eq(find_malformed_utf8(b"\xF0\x9F\x98"[:]), 0)
}

///|
/// White-box outcome for `UInt64` UTF-16 raw decoder result (non-raising fn).
#cfg(not(target="js"))
fn unpack_u16_r(r : UInt64) -> (Int32, Int32, Bool) {
  ((r >> 32).to_int(), (r & 7UL).to_int(), (r & 0x80000000UL) != 0UL)
}

///|
#cfg(not(target="js"))
test "wb non-js: decode_escape_u16 code units, packed cursor, and all error branches" {
  fn u16_at(a : FixedArray[Byte], i : Int32) -> UInt16 {
    (a[i * 2].to_int() | (a[i * 2 + 1].to_int() << 8)).to_uint16()
  }
  fn run(inp : BytesView) -> WbU64Outcome {
    let out : FixedArray[Byte] = FixedArray::make(64, 0)
    try decode_escape_u16(inp, 0, out, 3) catch {
      e => WbU64Err(e)
    } noraise {
      v => WbU64Ok(v)
    }
  }
  // Simple escape `\n` -> next_pos=2, 1 code unit `0x0A`.
  assert_eq(run(b"\\n"), WbU64Ok((2UL << 32) | 1UL))
  let o1 : FixedArray[Byte] = FixedArray::make(32, 0)
  assert_eq(decode_escape_u16(b"\\u0041", 0, o1, 2), (6UL << 32) | 1UL)
  assert_eq(u16_at(o1, 2), 65)
  assert_eq(decode_escape_u16(b"\\u0800", 0, o1, 2), (6UL << 32) | 1UL)
  assert_eq(u16_at(o1, 2), 0x800)
  assert_eq(decode_escape_u16(b"\\uD83D\\uDE00", 0, o1, 1), (12UL << 32) | 2UL)
  assert_eq(u16_at(o1, 1), 0xD83D)
  assert_eq(u16_at(o1, 2), 0xDE00)
  // Error branches exact.
  assert_eq(run(b"\\"), WbU64Err(UnescapeError::UnclosedString))
  assert_eq(run(b"\\x"), WbU64Err(UnescapeError::InvalidEscape(0)))
  assert_eq(run(b"\\uZZZZ"), WbU64Err(UnescapeError::InvalidEscape(0)))
  assert_eq(run(b"\\u12"), WbU64Err(UnescapeError::UnclosedString))
  assert_eq(run(b"\\u1z"), WbU64Err(UnescapeError::InvalidEscape(0)))
  assert_eq(run(b"\\uD800"), WbU64Err(UnescapeError::UnclosedString))
  assert_eq(run(b"\\uD800\""), WbU64Err(UnescapeError::InvalidSurrogate(0)))
  assert_eq(run(b"\\uD800\\"), WbU64Err(UnescapeError::UnclosedString))
  assert_eq(run(b"\\uD800\\n"), WbU64Err(UnescapeError::InvalidSurrogate(0)))
  assert_eq(run(b"\\uD800\\uZZZZ"), WbU64Err(UnescapeError::InvalidEscape(6)))
  assert_eq(run(b"\\uD800\\uDC"), WbU64Err(UnescapeError::UnclosedString))
  assert_eq(run(b"\\uD800\\uDCz"), WbU64Err(UnescapeError::InvalidEscape(6)))
  assert_eq(
    run(b"\\uD800\\u0041"),
    WbU64Err(UnescapeError::InvalidSurrogate(0)),
  )
  assert_eq(run(b"\\uDC00"), WbU64Err(UnescapeError::InvalidSurrogate(0)))
}

///|
#cfg(not(target="js"))
test "wb non-js: decode_raw_utf8_u16 valid, range-invalid, continuation-invalid, truncated" {
  fn chk(
    codes : Array[Int32],
    exp_next : Int32,
    exp_cnt : Int32,
    exp_bad : Bool,
    exp_u0 : Int32,
    exp_u1 : Int32,
  ) -> Unit raise {
    fn u16_at(a : FixedArray[Byte], i : Int32) -> UInt16 {
      (a[i * 2].to_int() | (a[i * 2 + 1].to_int() << 8)).to_uint16()
    }
    let arr : Array[Byte] = codes.map(c => c.to_byte())
    let b = Bytes::from_array(arr)
    let out : FixedArray[Byte] = FixedArray::make(32, 0)
    let r = decode_raw_utf8_u16(b[:], 0, out, 2)
    let (next_p, cnt, bad) = unpack_u16_r(r)
    assert_eq(next_p, exp_next)
    assert_eq(cnt, exp_cnt)
    assert_eq(bad, exp_bad)
    assert_eq(u16_at(out, 2).to_int(), exp_u0)
    if exp_cnt == 2 {
      assert_eq(u16_at(out, 3).to_int(), exp_u1)
    }
  }
  // Valid 2-byte: U+00E9 = C3 A9 -> [0xE9], next=2, 1 unit.
  chk([0xC3, 0xA9], 2, 1, false, 0xE9, 0)
  // 2-byte truncated at view end (`pos + 2 > n`); `b1` bad low and high.
  chk([0xC3], 1, 1, true, 0xFFFD, 0)
  chk([0xC3, 0x20], 1, 1, true, 0xFFFD, 0)
  chk([0xC3, 0xC0], 1, 1, true, 0xFFFD, 0)
  // Valid 3-byte general, E0 special range, ED special range.
  chk([0xE2, 0x82, 0xAC], 3, 1, false, 0x20AC, 0)
  chk([0xE0, 0xA0, 0x80], 3, 1, false, 0x800, 0)
  chk([0xED, 0x9F, 0xBF], 3, 1, false, 0xD7FF, 0)
  // 3-byte truncated (`pos + 3 > n`) after valid b1.
  chk([0xE2, 0x82], 1, 1, true, 0xFFFD, 0)
  chk([0xE2], 1, 1, true, 0xFFFD, 0)
  // E0 range failures: b1 < 0xA0, b1 > 0xBF.
  chk([0xE0, 0x90, 0x80], 1, 1, true, 0xFFFD, 0)
  chk([0xE0, 0xC0, 0x80], 1, 1, true, 0xFFFD, 0)
  // ED range failures: b1 < 0x80, b1 > 0x9F.
  chk([0xED, 0x70, 0x80], 1, 1, true, 0xFFFD, 0)
  chk([0xED, 0xA5, 0x80], 1, 1, true, 0xFFFD, 0)
  // General E1 ok1 failures both sides, and b2 failures both sides (with ok1 true).
  chk([0xE1, 0x10, 0x80], 1, 1, true, 0xFFFD, 0)
  chk([0xE1, 0xC0, 0x80], 1, 1, true, 0xFFFD, 0)
  chk([0xE2, 0x82, 0x10], 1, 1, true, 0xFFFD, 0)
  chk([0xE2, 0x82, 0xFF], 1, 1, true, 0xFFFD, 0)
  // Valid 4-byte general, F0 lower bound, F4 upper bound.
  chk([0xF0, 0x90, 0x80, 0x80], 4, 2, false, 0xD800, 0xDC00)
  chk([0xF1, 0x80, 0x80, 0x80], 4, 2, false, 0xD8C0, 0xDC00)
  chk([0xF4, 0x8F, 0xBF, 0xBF], 4, 2, false, 0xDBFF, 0xDFFF)
  // 4-byte truncated at various lengths.
  chk([0xF0, 0x90, 0x80], 1, 1, true, 0xFFFD, 0)
  chk([0xF0, 0x90], 1, 1, true, 0xFFFD, 0)
  chk([0xF0], 1, 1, true, 0xFFFD, 0)
  // F0 / F4 b1 range failures both sides and general F1 b1 failures.
  chk([0xF0, 0x80, 0x80, 0x80], 1, 1, true, 0xFFFD, 0)
  chk([0xF0, 0xC0, 0x80, 0x80], 1, 1, true, 0xFFFD, 0)
  chk([0xF4, 0x10, 0x80, 0x80], 1, 1, true, 0xFFFD, 0)
  chk([0xF4, 0x90, 0x80, 0x80], 1, 1, true, 0xFFFD, 0)
  chk([0xF1, 0x10, 0x80, 0x80], 1, 1, true, 0xFFFD, 0)
  chk([0xF1, 0xC0, 0x80, 0x80], 1, 1, true, 0xFFFD, 0)
  // b2 and b3 failures both sides with earlier ranges valid.
  chk([0xF1, 0x80, 0x10, 0x80], 1, 1, true, 0xFFFD, 0)
  chk([0xF1, 0x80, 0xFF, 0x80], 1, 1, true, 0xFFFD, 0)
  chk([0xF1, 0x80, 0x80, 0x10], 1, 1, true, 0xFFFD, 0)
  chk([0xF1, 0x80, 0x80, 0xFF], 1, 1, true, 0xFFFD, 0)
  // Invalid lead bytes that are not in any branch (`0x80`, `0xC0`, `0xF5`, `0xFF`).
  chk([0x80, 0x80, 0x80, 0x80], 1, 1, true, 0xFFFD, 0)
  chk([0xC0, 0x80], 1, 1, true, 0xFFFD, 0)
  chk([0xF5, 0x80, 0x80, 0x80], 1, 1, true, 0xFFFD, 0)
  chk([0xFF], 1, 1, true, 0xFFFD, 0)
}

///|
#cfg(not(target="js"))
test "wb non-js: finish_unescape_u16 direct and cold raise helpers" {
  let input = b"\"abc\"  "
  let src : FixedArray[Byte] = FixedArray::make(10, 0)
  write_u16le_unit(src, 0, 97)
  write_u16le_unit(src, 2, 98)
  write_u16le_unit(src, 4, 99)
  assert_eq(finish_unescape_u16(input, src, 3, -1, 4, true), "abc")
  assert_eq(finish_unescape_u16(input, src, 3, -1, 4, false), "abc")
  // Trailing characters and bad_pos errors via direct finish_unescape_u16.
  let bad_t = try
    finish_unescape_u16(b"\"abc\" x"[:], src, 3, -1, 4, true)
  catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(bad_t, Some(UnescapeError::TrailingCharacters(6)))
  let bad_u = try finish_unescape_u16(input, src, 3, 2, 4, true) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(bad_u, Some(UnescapeError::InvalidUtf8(2)))
  // Cold raise helpers directly (caught).
  let e1 = try raise_u64_unescape(UnescapeError::InvalidEscape(1)) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(e1, Some(UnescapeError::InvalidEscape(1)))
  let e2 = try raise_str_unescape(UnescapeError::UnclosedString) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(e2, Some(UnescapeError::UnclosedString))
}

///|
#cfg(any(target="native", target="wasm"))
test "wb: dense all-structural inputs trigger block and tail buffer growth" {
  for n in [0, 1, 15, 63, 64, 65, 70, 128, 129, 300, 1030] {
    let b = Bytes::makei(n, i => b"[]{},:"[i % 6])
    let expected : Array[Int32] = []
    for i in 0..<n {
      expected.push(i)
    }
    assert_eq(structural_positions_simd(b[:]), expected)
    assert_eq(structural_positions_scalar(b[:]), expected)
  }
  // Sweep lengths so block loop finishes with count == cap and tail still has structurals -> tail grow path.
  for n in 65..<2500 {
    let b = Bytes::makei(n, _ => b'{')
    let res = structural_positions_simd(b[:])
    assert_eq(res.length(), n)
    assert_eq(res[0], 0)
    assert_eq(res[n - 1], n - 1)
  }
  // String with exactly 64 plain 'a' bytes inside spanning a full 64B block with no quotes -> open_quotes == 0 path.
  let codes : Array[Int32] = [34]
  for _ in 0..<200 {
    codes.push(97)
  }
  let b2 = Bytes::from_array(codes.map(c => c.to_byte()))
  assert_eq(
    capture_arr_wb(() => structural_positions_simd(b2[:])),
    WbArrErr(ScanError::UnclosedString(0)),
  )
}

///|
#cfg(any(target="native", target="wasm"))
fn ref_prefix_xor_wb(m : UInt64) -> UInt64 {
  let mut parity = 0UL
  let mut out = 0UL
  for i in 0..<64 {
    parity = parity ^ ((m >> i) & 1UL)
    out = out | (parity << i)
  }
  out
}

///|
#cfg(any(target="native", target="wasm"))
test "wb: prefix_xor64 official vector and random masks vs bit reference" {
  assert_eq(prefix_xor64(0x24UL), 0x1CUL)
  assert_eq(prefix_xor64(0x24UL), ref_prefix_xor_wb(0x24UL))
  assert_eq(prefix_xor64(0UL), 0UL)
  assert_eq(prefix_xor64(ALL_BITS), 0x5555555555555555UL)
  for k in 0..<64 {
    assert_eq(prefix_xor64(1UL << k), ref_prefix_xor_wb(1UL << k))
  }
  let rng = make_rng_wb(0xABCDEFU)
  for _ in 0..<20000 {
    let m = (rng().to_uint64() << 32) | rng().to_uint64()
    assert_eq(prefix_xor64(m), ref_prefix_xor_wb(m))
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "wb: escape helpers vs bit-by-bit backslash automaton" {
  let rng = make_rng_wb(0x13579BDFU)
  let fixed : Array[UInt64] = [
    0UL,
    1UL,
    ALL_BITS,
    ODD_BITS,
    0x5555555555555555UL,
    1UL << 63,
    (1UL << 63) | (1UL << 62),
    (1UL << 62) | 1UL,
  ]
  for round in 0..<12000 {
    let bs = if round < fixed.length() {
      fixed[round]
    } else {
      (rng().to_uint64() << 32) | rng().to_uint64()
    }
    for carry_flag in [0UL, 1UL] {
      let mut carry = carry_flag == 1UL
      let mut esc_ref = 0UL
      for i in 0..<64 {
        if carry {
          esc_ref = esc_ref | (1UL << i)
        }
        let is_bs = ((bs >> i) & 1UL) == 1UL
        carry = is_bs && !carry
      }
      let carry_u64 = if carry { 1UL } else { 0UL }
      assert_eq(escaped_bits_for_block(bs, carry_flag), esc_ref)
      assert_eq(next_escape_carry(bs, carry_flag), carry_u64)
      let pot = bs & (carry_flag ^ ALL_BITS)
      assert_eq(escape_terminal_code(pot), esc_ref ^ (bs | carry_flag))
      assert_eq((escape_terminal_code(pot) & bs) >> 63, carry_u64)
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "wb: pack_masks4 lane order matches bit-by-bit placement" {
  let rng = make_rng_wb(4242U)
  for _ in 0..<1000 {
    let m0 = rand_int_wb(rng, 65536)
    let m1 = rand_int_wb(rng, 65536)
    let m2 = rand_int_wb(rng, 65536)
    let m3 = rand_int_wb(rng, 65536)
    let packed = pack_masks4(m0, m1, m2, m3)
    for b in 0..<4 {
      let mb = [m0, m1, m2, m3][b]
      for k in 0..<16 {
        let expect_bit = ((mb >> k) & 1) != 0
        let got_bit = ((packed >> (16 * b + k)) & 1UL) == 1UL
        assert_eq(got_bit, expect_bit)
      }
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "wb: backend mask16 classifiers exact across all 256 bytes and all 16 lanes" {
  for group in 0..<16 {
    let bytes = Bytes::makei(16, k => (group * 16 + k).to_byte())
    let v = bytes.unsafe_extract_v128_aligned(0)
    let mut exp_struct = 0
    let mut exp_ws = 0
    let mut exp_special = 0
    for k in 0..<16 {
      let c = group * 16 + k
      if spec_struct_wb(c) {
        exp_struct = exp_struct | (1 << k)
      }
      if spec_ws_wb(c) {
        exp_ws = exp_ws | (1 << k)
      }
      if c < 0x20 || c == 34 || c == 92 {
        exp_special = exp_special | (1 << k)
      }
    }
    assert_eq(structural_mask16(v), exp_struct)
    assert_eq(ws_mask16(v), exp_ws)
    assert_eq(special_mask16(v), exp_special)
  }
  for c in 0..<256 {
    let bytes = Bytes::make(16, c.to_byte())
    let v = bytes.unsafe_extract_v128_aligned(0)
    assert_eq(structural_mask16(v), if spec_struct_wb(c) { 0xFFFF } else { 0 })
    assert_eq(ws_mask16(v), if spec_ws_wb(c) { 0xFFFF } else { 0 })
    assert_eq(
      special_mask16(v),
      if c < 0x20 || c == 34 || c == 92 {
        0xFFFF
      } else {
        0
      },
    )
  }
}

///|
#cfg(any(target="native", target="wasm"))
#derive(Eq, Debug)
enum WbArrOutcome {
  /// Returned array.
  WbArrOk(Array[Int32])
  /// Raised `ScanError`.
  WbArrErr(ScanError)
}

///|
#cfg(any(target="native", target="wasm"))
fn capture_arr_wb(f : () -> Array[Int32] raise ScanError) -> WbArrOutcome {
  try f() catch {
    e => WbArrErr(e)
  } noraise {
    v => WbArrOk(v)
  }
}

///|
#cfg(any(target="native", target="wasm"))
#derive(Eq, Debug)
enum WbStrOutcome {
  /// Returned string.
  WbStrOk(String)
  /// Raised `UnescapeError`.
  WbStrErr(UnescapeError)
}

///|
#cfg(any(target="native", target="wasm"))
fn capture_str_wb(f : () -> String raise UnescapeError) -> WbStrOutcome {
  try f() catch {
    e => WbStrErr(e)
  } noraise {
    v => WbStrOk(v)
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "wb: direct simd and dispatch helpers agree with scalar helpers" {
  let rng = make_rng_wb(7777U)
  for t in 0..<800 {
    let n = rand_int_wb(rng, 260)
    let bytes = Bytes::makei(n, _ => {
      b"\"\\\"\\\\{}[]:,ab \t\n\r\x00"[rand_int_wb(rng, 16)]
    })
    let off = t % 16
    let backing = Bytes::makei(off + n + 4, i => {
      if i >= off && i < off + n {
        bytes[i - off]
      } else {
        b'"'
      }
    })
    let view = backing[off:off + n]
    for simd in [false, true] {
      assert_eq(
        capture_arr_wb(() => structural_dispatch(view, simd)),
        capture_arr_wb(() => structural_positions_scalar(view)),
      )
      assert_eq(
        capture_str_wb(() => unescape_dispatch(view, simd)),
        capture_str_wb(() => unescape_u16_scalar(view)),
      )
    }
    assert_eq(
      capture_arr_wb(() => structural_positions_simd(view)),
      capture_arr_wb(() => structural_positions_scalar(view)),
    )
    assert_eq(
      capture_str_wb(() => unescape_simd(view)),
      capture_str_wb(() => unescape_u16_scalar(view)),
    )
    for s in [0, 1, n / 2, n, n + 3] {
      assert_eq(skip_whitespace_simd(view, s), skip_whitespace_scalar(view, s))
      assert_eq(
        skip_ws_dispatch(view, s, true),
        skip_ws_dispatch(view, s, false),
      )
    }
  }
}
