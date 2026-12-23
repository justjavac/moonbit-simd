///|
/// Formats a 4-hex-digit string for `v` (`0..0xFFFF`) in lowercase or uppercase.
fn hex4_string(v : Int32, upper : Bool) -> String {
  let alpha : Bytes = if upper {
    b"0123456789ABCDEF"
  } else {
    b"0123456789abcdef"
  }
  let sb = StringBuilder(capacity=4)
  sb.write_char(alpha[((v >> 12) & 15).to_int()].to_char())
  sb.write_char(alpha[((v >> 8) & 15).to_int()].to_char())
  sb.write_char(alpha[((v >> 4) & 15).to_int()].to_char())
  sb.write_char(alpha[(v & 15).to_int()].to_char())
  sb.to_string()
}

///|
test "unescape malformed hex digits in every hex slot and offset base" {
  let bad_hex = [58, 47, 64, 71, 96, 103, 88, 32, 45, 43, 0x80, 0xFF, 0, 34]
  for b in bad_hex {
    for slot in 0..<4 {
      for lead_ws in [0, 3, 17] {
        let codes : Array[Int32] = []
        for _ in 0..<lead_ws {
          codes.push(32)
        }
        codes.push(34)
        codes.push(92)
        codes.push(117)
        for k in 0..<4 {
          codes.push(if k == slot { b } else { 48 })
        }
        codes.push(34)
        let bs = lead_ws + 1
        expect_unescape_err(
          codes_to_view(codes),
          @jsonscan.UnescapeError::InvalidEscape(bs),
        )
      }
    }
  }
  // Malformed second \u hex after high surrogate blames second backslash.
  for bad_b in [71, 103, 120, 34, 58, 0xFF] {
    for slot in 0..<4 {
      let codes : Array[Int32] = [32, 32, 34, 92, 117, 68, 56, 48, 48]
      // Index of first backslash is 3, so second backslash is at 3 + 6 = 9.
      codes.push(92)
      codes.push(117)
      for k in 0..<4 {
        codes.push(if k == slot { bad_b } else { 68 })
      }
      codes.push(34)
      expect_unescape_err(
        codes_to_view(codes),
        @jsonscan.UnescapeError::InvalidEscape(9),
      )
    }
  }
}

///|
test "unescape truncated escape and hex EOF vs non-hex ordering" {
  for
    codes in [
      [34],
      [34, 97, 98],
      [34, 97, 92],
      [34, 92, 117],
      [34, 92, 117, 49],
      [34, 92, 117, 49, 50],
      [34, 92, 117, 49, 50, 51],
      [34, 92, 117, 49, 50, 51, 52],
      [34, 92, 117, 48, 48, 52, 49, 92],
    ] {
    expect_unescape_err(
      codes_to_view(codes),
      @jsonscan.UnescapeError::UnclosedString,
    )
  }
  expect_unescape_err(
    codes_to_view([34, 92, 117, 49, 120]),
    @jsonscan.UnescapeError::InvalidEscape(1),
  )
  expect_unescape_err(
    codes_to_view([34, 92, 117, 49, 50, 34]),
    @jsonscan.UnescapeError::InvalidEscape(1),
  )
  expect_unescape_err(
    codes_to_view([34, 92, 117, 49, 50, 51, 34]),
    @jsonscan.UnescapeError::InvalidEscape(1),
  )
  expect_unescape_err(
    codes_to_view([34, 92, 117, 49, 50, 32]),
    @jsonscan.UnescapeError::InvalidEscape(1),
  )
  expect_unescape_err(b"\"\\u0041", @jsonscan.UnescapeError::UnclosedString)
  expect_unescape_err(b"\"\\n", @jsonscan.UnescapeError::UnclosedString)
}

///|
test "unescape surrogate pairs across range and lone surrogates rejected like core" {
  let highs : Array[Int32] = [0xD800, 0xD801, 0xD83D, 0xDBFE, 0xDBFF]
  let lows : Array[Int32] = [0xDC00, 0xDC01, 0xDE00, 0xDFFE, 0xDFFF]
  for hi in highs {
    for lo in lows {
      for upper in [false, true] {
        for pad in [0, 1, 7, 15, 16, 63] {
          let pad_str = "a".repeat(pad)
          let lit = " \t\"" +
            pad_str +
            "\\u" +
            hex4_string(hi, upper) +
            "\\u" +
            hex4_string(lo, !upper) +
            "\"\r\n"
          let cp = (((hi - 0xD800) << 10) | (lo - 0xDC00)) + 0x10000
          let expected = pad_str + char_string(cp)
          let bytes = str_to_bytes(lit)
          expect_unescape_ok(bytes[:], expected)
        }
      }
    }
  }
  let lone_lows = [0xDC00, 0xDDDD, 0xDFFF]
  for h in lone_lows {
    let lit = str_to_bytes("\"\\u" + hex4_string(h, true) + "\"")
    expect_unescape_err(lit[:], @jsonscan.UnescapeError::InvalidSurrogate(1))
  }
  let lone_highs = [0xD800, 0xD900, 0xDBFF]
  for h in lone_highs {
    let lit_x = str_to_bytes("\"\\u" + hex4_string(h, false) + "x\"")
    expect_unescape_err(lit_x[:], @jsonscan.UnescapeError::InvalidSurrogate(1))
    let lit_q = str_to_bytes("\"\\u" + hex4_string(h, false) + "\"")
    expect_unescape_err(lit_q[:], @jsonscan.UnescapeError::InvalidSurrogate(1))
    // Lone low followed by another escape still blames first low surrogate's backslash.
    let lit_pair_low = str_to_bytes(
      "\"\\u" + hex4_string(h, true) + "\\uDC00\"",
    )
    if h >= 0xDC00 {
      expect_unescape_err(
        lit_pair_low[:],
        @jsonscan.UnescapeError::InvalidSurrogate(1),
      )
    }
  }
}

///|
test "unescape high surrogate EOF and follower edge matrix with exact offsets" {
  expect_unescape_err(
    codes_to_view([34, 92, 117, 68, 56, 48, 48]),
    @jsonscan.UnescapeError::UnclosedString,
  )
  expect_unescape_err(
    codes_to_view([34, 92, 117, 68, 56, 48, 48, 92]),
    @jsonscan.UnescapeError::UnclosedString,
  )
  expect_unescape_err(
    codes_to_view([34, 92, 117, 68, 56, 48, 48, 34]),
    @jsonscan.UnescapeError::InvalidSurrogate(1),
  )
  expect_unescape_err(
    codes_to_view([34, 92, 117, 68, 56, 48, 48, 92, 110, 34]),
    @jsonscan.UnescapeError::InvalidSurrogate(1),
  )
  expect_unescape_err(
    codes_to_view([34, 92, 117, 68, 56, 48, 48, 92, 117, 90, 48, 48, 48, 34]),
    @jsonscan.UnescapeError::InvalidEscape(7),
  )
  expect_unescape_err(
    codes_to_view([34, 92, 117, 68, 56, 48, 48, 92, 117, 68, 67, 48, 34]),
    @jsonscan.UnescapeError::InvalidEscape(7),
  )
  expect_unescape_err(
    codes_to_view([34, 92, 117, 68, 56, 48, 48, 92, 117, 68, 67, 48]),
    @jsonscan.UnescapeError::UnclosedString,
  )
  for second in ["0041", "D800", "dbff", "E000", "FFFF"] {
    let lit = str_to_bytes("\"\\uD800\\u" + second + "\"")
    expect_unescape_err(lit[:], @jsonscan.UnescapeError::InvalidSurrogate(1))
  }
  expect_unescape_err(
    b" \t\n\r\"\\uD800\"",
    @jsonscan.UnescapeError::InvalidSurrogate(5),
  )
}

///|
test "unescape UTF-8 boundary sequences valid and invalid with exact InvalidUtf8 offsets" {
  let valid_seqs : Array[Bytes] = [
    b"\x7F", b"\xC2\x80", b"\xDF\xBF", b"\xE0\xA0\x80", b"\xED\x9F\xBF", b"\xEE\x80\x80",
    b"\xEF\xBF\xBF", b"\xF0\x90\x80\x80", b"\xF4\x8F\xBF\xBF",
  ]
  for seq in valid_seqs {
    let codes : Array[Int32] = [34]
    for i in 0..<seq.length() {
      codes.push(seq[i].to_int())
    }
    codes.push(34)
    let expected = try! @utf8.decode(seq)
    expect_unescape_ok(codes_to_view(codes), expected)
  }
  let invalid_seqs : Array[Array[Int32]] = [
    [0x80],
    [0xBF],
    [0xC0, 0x80],
    [0xC1, 0xBF],
    [0xF5, 0x80, 0x80, 0x80],
    [0xFE],
    [0xFF],
    [0xC2],
    [0xC2, 0x7F],
    [0xE2],
    [0xE2, 0x82],
    [0xE2, 40, 0xA1],
    [0xE2, 0x82, 40],
    [0xE0, 0x80, 0x80],
    [0xE0, 0x9F, 0xBF],
    [0xED, 0xA0, 0x80],
    [0xED, 0xBF, 0xBF],
    [0xF0],
    [0xF0, 0x9F],
    [0xF0, 0x9F, 0x98],
    [0xF0, 0x80, 0x80, 0x80],
    [0xF0, 0x8F, 0xBF, 0xBF],
    [0xF4, 0x90, 0x80, 0x80],
    [0xF0, 0x9F, 40, 0x80],
    [0xF0, 0x9F, 0x98, 40],
    [0x80, 0x80],
    [0xFF, 0xFF],
  ]
  for seq in invalid_seqs {
    for pad in [0, 1, 15, 16, 17, 31, 32, 63, 64, 65] {
      for esc_prefix in [false, true] {
        let codes : Array[Int32] = [34]
        for _ in 0..<pad {
          if esc_prefix {
            codes.push(92)
            codes.push(110)
          } else {
            codes.push(97)
          }
        }
        let lead_pos = codes.length()
        for b in seq {
          codes.push(b)
        }
        codes.push(34)
        expect_unescape_err(
          codes_to_view(codes),
          @jsonscan.UnescapeError::InvalidUtf8(lead_pos),
        )
      }
    }
  }
}

///|
test "unescape InvalidUtf8 offset mapping after escapes and across escapes" {
  let codes = [
    34, 92, 117, 48, 48, 52, 49, 0xC3, 0xA9, 92, 117, 68, 56, 51, 68, 92, 117, 68,
    69, 48, 48, 0xFF, 34,
  ]
  let mut ff_idx = 0
  for i in 0..<codes.length() {
    if codes[i] == 0xFF {
      ff_idx = i
    }
  }
  assert_eq(codes[ff_idx], 0xFF)
  expect_unescape_err(
    codes_to_view(codes),
    @jsonscan.UnescapeError::InvalidUtf8(ff_idx),
  )
  let split_seq = codes_to_view([34, 0xE2, 92, 110, 34])
  expect_unescape_err(split_seq, @jsonscan.UnescapeError::InvalidUtf8(1))
  let split_seq2 = codes_to_view([34, 0xC2, 92, 117, 48, 48, 52, 49, 34])
  expect_unescape_err(split_seq2, @jsonscan.UnescapeError::InvalidUtf8(1))
  let two_bad = codes_to_view([34, 97, 0x80, 0xFF, 34])
  expect_unescape_err(two_bad, @jsonscan.UnescapeError::InvalidUtf8(2))
}

///|
test "all three functions agree on guarded unaligned subviews vs standalone slices" {
  let struct_samples : Array[Bytes] = [
    b"{\"a\":[1,2,{\"b\":\"{}[],:\\\"\\\\\"}],\"c\":true}",
    b"{\"\\uD83D\\uDE00\": [\"x\", \"\\\\\\\"\xF0\x9F\x98\x80\"]}",
    b"\"unclosed string running past several vector blocks ........................",
    codes_to_bytes(
      concat_ints([
        [34, 92],
        Array::makei(70, _ => 92),
        [34, 123, 125, 34, 91, 93, 44],
      ]),
    ),
  ]
  let unesc_samples : Array[Bytes] = [
    b"\"\\uD83D\\uDE00\\n\\t\\u00ff\"",
    b"\"\\u0041\\uD83D\\uDE00plain text with UTF-8 \xC3\xA9\xE4\xB8\x96 more text here\"",
    b"  \"\\u0041\\uD83D\\uDE00plain text with UTF-8 \xC3\xA9\xE4\xB8\x96 more text here\" \t",
    codes_to_bytes(
      concat_ints([
        [34],
        Array::makei(40, i => if i % 7 == 0 { 92 } else { 97 }),
        [110, 34],
      ]),
    ),
    codes_to_bytes([34, 92, 117, 68, 56, 48, 48, 34]),
  ]
  for off in [0, 1, 2, 3, 7, 15, 16, 31, 63, 64] {
    for src in struct_samples {
      let view_bytes = codes_to_bytes(src.to_array().map(x => x.to_int()))
      let len = view_bytes.length()
      let backing = Bytes::makei(off + len + 16, i => {
        if i < off {
          if i % 2 == 0 {
            b'{'
          } else {
            b'"'
          }
        } else if i >= off + len {
          if i % 3 == 0 {
            b','
          } else {
            b'\\'
          }
        } else {
          view_bytes[i - off]
        }
      })
      let view = backing[off:off + len]
      let standalone = view.to_owned()
      for simd in [false, true] {
        assert_eq(
          capture_scan(() => @jsonscan.structural_positions(view, simd~)),
          capture_scan(() => {
            @jsonscan.structural_positions(standalone[:], simd~)
          }),
        )
      }
      for i in 0..<off {
        assert_true(backing[i] == b'{' || backing[i] == b'"')
      }
      for i in (off + len)..<backing.length() {
        assert_true(backing[i] == b',' || backing[i] == b'\\')
      }
    }
    for src in unesc_samples {
      let view_bytes = codes_to_bytes(src.to_array().map(x => x.to_int()))
      let len = view_bytes.length()
      let backing = Bytes::makei(off + len + 16, i => {
        if i < off || i >= off + len {
          b'"'
        } else {
          view_bytes[i - off]
        }
      })
      let view = backing[off:off + len]
      let standalone = view.to_owned()
      for simd in [false, true] {
        assert_eq(
          capture_unescape(() => @jsonscan.unescape(view, simd~)),
          capture_unescape(() => @jsonscan.unescape(standalone[:], simd~)),
        )
      }
      for i in 0..<off {
        assert_eq(backing[i], b'"')
      }
      for i in (off + len)..<backing.length() {
        assert_eq(backing[i], b'"')
      }
    }
  }
}
