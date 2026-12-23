///|
/// Asserts `unescape` raises exactly `expected` for `simd=false` and `simd=true`
/// and that the independent `ref_unescape` reference agrees.
fn expect_unescape_err(
  input : BytesView,
  expected : @jsonscan.UnescapeError,
) -> Unit raise {
  for simd in [false, true] {
    let got = capture_unescape(() => @jsonscan.unescape(input, simd~))
    assert_eq(got, RaisedErr(expected))
  }
  assert_eq(capture_unescape(() => ref_unescape(input)), RaisedErr(expected))
  // Whenever input bytes form valid UTF-8 text, core @json.parse must also reject it.
  let as_text = try @utf8.decode(input) catch {
    _ => None
  } noraise {
    s => Some(s)
  }
  match as_text {
    Some(text) => assert_false(core_accepts_string(text[:]))
    None => ()
  }
}

///|
/// Asserts `unescape` returns `expected` for both `simd` modes and matches both
/// `ref_unescape` and (when `check_core` is true) core `@json.parse`.
fn expect_unescape_ok(
  input : BytesView,
  expected : String,
  check_core~ : Bool = true,
) -> Unit raise {
  for simd in [false, true] {
    assert_eq(@jsonscan.unescape(input, simd~), expected)
  }
  assert_eq(ref_unescape(input), expected)
  if check_core {
    let text = try! @utf8.decode(input)
    assert_eq(core_unescape_str(text[:]), expected)
  }
}

///|
/// Asserts `structural_positions` matches `ref_structural` (value or exact
/// `UnclosedString` error) for both `simd` modes and returns the outcome.
fn check_structural_ref(
  data : BytesView,
) -> TestOutcome[Array[Int32], @jsonscan.ScanError] raise {
  let expected = capture_scan(() => ref_structural(data))
  assert_eq(
    capture_scan(() => @jsonscan.structural_positions(data, simd=false)),
    expected,
  )
  assert_eq(
    capture_scan(() => @jsonscan.structural_positions(data, simd=true)),
    expected,
  )
  expected
}

///|
test "error types implement Eq, Debug, and Show with exact payloads" {
  let s_err : @jsonscan.ScanError = @jsonscan.ScanError::UnclosedString(12)
  assert_true(s_err == @jsonscan.ScanError::UnclosedString(12))
  assert_true(s_err != @jsonscan.ScanError::UnclosedString(13))
  debug_inspect(s_err, content="UnclosedString(12)")
  assert_true(s_err.to_string().contains("12"))
  let uerr : Array[@jsonscan.UnescapeError] = [
    @jsonscan.UnescapeError::NotStringLiteral,
    @jsonscan.UnescapeError::UnclosedString,
    @jsonscan.UnescapeError::TrailingCharacters(3),
    @jsonscan.UnescapeError::InvalidEscape(4),
    @jsonscan.UnescapeError::InvalidControlChar(5),
    @jsonscan.UnescapeError::InvalidSurrogate(6),
    @jsonscan.UnescapeError::InvalidUtf8(7),
  ]
  for e in uerr {
    assert_true(e.to_string().length() > 0)
    assert_eq(e, e)
  }
  assert_true(
    @jsonscan.UnescapeError::InvalidEscape(1) !=
    @jsonscan.UnescapeError::InvalidEscape(2),
  )
  debug_inspect(
    @jsonscan.UnescapeError::InvalidSurrogate(9),
    content="InvalidSurrogate(9)",
  )
  assert_true(
    @jsonscan.UnescapeError::NotStringLiteral.to_string().length() > 0,
  )
  assert_true(@jsonscan.UnescapeError::UnclosedString.to_string().length() > 0)
}

///|
test "structural_positions basic, inside-string masking, and stage-1 scope" {
  assert_eq(@jsonscan.structural_positions(b""), [])
  assert_eq(@jsonscan.structural_positions(b"", simd=false), [])
  assert_eq(@jsonscan.structural_positions(b"{:,,}"), [0, 1, 2, 3, 4])
  assert_eq(@jsonscan.structural_positions(b"]}"), [0, 1])
  assert_eq(@jsonscan.structural_positions(b"{\"a\":[1, 2]}"), [
    0, 4, 5, 7, 10, 11,
  ])
  assert_eq(@jsonscan.structural_positions(b"\"{}[]:,\""), [])
  let doc = b"{\"k\":\"{}[]:,\\\"\\\\\",\"arr\":[1,2,{\"x\":true}]}"
  let got = check_structural_ref(doc)
  assert_true(got is Returned(_))
  let non_utf8_outside = codes_to_bytes([
    0xFF, 123, 0x80, 58, 0x00, 91, 0xC0, 0xAF, 93, 125, 44,
  ])
  assert_eq(@jsonscan.structural_positions(non_utf8_outside), [
    1, 3, 5, 8, 9, 10,
  ])
  assert_structural_ref_ok(non_utf8_outside)
  // Unescaped control bytes inside strings do NOT raise in structural_positions.
  let ctrl_in_str = codes_to_bytes([34, 0, 10, 13, 9, 31, 34, 44])
  assert_eq(@jsonscan.structural_positions(ctrl_in_str), [7])
  assert_structural_ref_ok(ctrl_in_str)
}

///|
/// Helper asserting `structural_positions` matches `ref_structural`.
fn assert_structural_ref_ok(data : BytesView) -> Unit raise {
  let _ = check_structural_ref(data)
}

///|
test "structural_positions backslash and quote escape rules and global parity" {
  let s1 = codes_to_view([34, 92, 34, 123, 125, 34, 44])
  assert_eq(@jsonscan.structural_positions(s1), [6])
  let s2 = codes_to_view([34, 92, 92, 34, 123, 44])
  assert_eq(@jsonscan.structural_positions(s2), [4, 5])
  let s3 = codes_to_view([34, 92, 92, 92, 34, 123, 44])
  assert_eq(
    capture_scan(() => @jsonscan.structural_positions(s3)),
    RaisedErr(@jsonscan.ScanError::UnclosedString(0)),
  )
  assert_eq(
    capture_scan(() => @jsonscan.structural_positions(s3, simd=false)),
    RaisedErr(@jsonscan.ScanError::UnclosedString(0)),
  )
  let outside_esc = codes_to_view([92, 34, 123, 125, 34, 58])
  assert_eq(
    capture_scan(() => @jsonscan.structural_positions(outside_esc)),
    RaisedErr(@jsonscan.ScanError::UnclosedString(4)),
  )
  let outside_esc2 = codes_to_view([92, 34, 123, 125])
  assert_eq(@jsonscan.structural_positions(outside_esc2), [2, 3])
  assert_structural_ref_ok(outside_esc2)
  assert_structural_ref_ok(outside_esc)
}

///|
test "structural_positions unclosed string reports exact opening quote offset" {
  assert_eq(
    capture_scan(() => @jsonscan.structural_positions(b"\"")),
    RaisedErr(@jsonscan.ScanError::UnclosedString(0)),
  )
  assert_eq(
    capture_scan(() => {
      @jsonscan.structural_positions(
        codes_to_view([123, 34, 97, 34, 58, 34, 98, 99]),
      )
    }),
    RaisedErr(@jsonscan.ScanError::UnclosedString(5)),
  )
  let codes : Array[Int32] = [34, 120, 34, 32, 123, 125, 44, 32, 91, 93, 34]
  for i in 0..<150 {
    codes.push(97 + i % 26)
  }
  assert_eq(
    capture_scan(() => @jsonscan.structural_positions(codes_to_view(codes))),
    RaisedErr(@jsonscan.ScanError::UnclosedString(10)),
  )
  let s_esc_end = codes_to_view([34, 97, 98, 99, 92, 34])
  assert_eq(
    capture_scan(() => @jsonscan.structural_positions(s_esc_end)),
    RaisedErr(@jsonscan.ScanError::UnclosedString(0)),
  )
  assert_structural_ref_ok(s_esc_end)
}

///|
test "skip_whitespace exact set, clamping, and start sweep" {
  assert_eq(@jsonscan.skip_whitespace(b""), 0)
  assert_eq(@jsonscan.skip_whitespace(b"", start=-2147483648), 0)
  assert_eq(@jsonscan.skip_whitespace(b"", start=2147483647), 0)
  for c in [0, 11, 12, 31, 0x85, 0xA0, 0xFF] {
    let b = codes_to_bytes([c, 32, 32])
    assert_eq(@jsonscan.skip_whitespace(b[:]), 0)
    assert_eq(@jsonscan.skip_whitespace(b[:], simd=false), 0)
  }
  for
    total_len in [0, 1, 2, 3, 15, 16, 17, 31, 32, 33, 63, 64, 65, 127, 128, 129] {
    for off in [0, 1, 3, 7, 15] {
      let buf = Bytes::makei(total_len + off + 8, i => {
        if i >= off && i < off + total_len {
          match (i - off) % 4 {
            0 => b' '
            1 => b'\t'
            2 => b'\n'
            _ => b'\r'
          }
        } else {
          b'Z'
        }
      })
      let view = buf[off:off + total_len]
      for start in -5..<(total_len + 6) {
        let expected = ref_skip_ws(view, start)
        assert_eq(@jsonscan.skip_whitespace(view, start~, simd=false), expected)
        assert_eq(@jsonscan.skip_whitespace(view, start~, simd=true), expected)
      }
      assert_eq(@jsonscan.skip_whitespace(view, start=-2147483648), total_len)
      assert_eq(@jsonscan.skip_whitespace(view, start=2147483647), total_len)
    }
  }
  let mixed = b" \t\n\r\x0B \t"
  assert_eq(@jsonscan.skip_whitespace(mixed), 4)
  assert_eq(@jsonscan.skip_whitespace(mixed, start=5), 7)
}

///|
test "skip_whitespace never reads guard bytes outside view" {
  for off in [0, 1, 3, 7, 15, 16, 17, 63, 64] {
    for len in [0, 1, 15, 16, 17, 31, 32, 63, 64, 65] {
      let buf = Bytes::makei(off + len + 16, i => {
        if i >= off && i < off + len {
          b' '
        } else {
          b'X'
        }
      })
      let view = buf[off:off + len]
      assert_eq(@jsonscan.skip_whitespace(view, simd=false), len)
      assert_eq(@jsonscan.skip_whitespace(view, simd=true), len)
      let stop_at = if len > 0 { len / 2 } else { 0 }
      let buf2 = Bytes::makei(off + len + 16, i => {
        if i >= off && i < off + stop_at {
          b'\t'
        } else {
          b'X'
        }
      })
      let view2 = buf2[off:off + len]
      assert_eq(@jsonscan.skip_whitespace(view2, simd=false), stop_at)
      assert_eq(@jsonscan.skip_whitespace(view2, simd=true), stop_at)
      for i in 0..<off {
        assert_eq(buf[i], b'X')
        assert_eq(buf2[i], b'X')
      }
      for i in (off + len)..<buf.length() {
        assert_eq(buf[i], b'X')
        assert_eq(buf2[i], b'X')
      }
    }
  }
}

///|
test "unescape simple, unicode boundaries, BOM, and whitespace match core" {
  expect_unescape_ok(b"\"\"", "")
  expect_unescape_ok(b"\"hello\"", "hello")
  expect_unescape_ok(b"\"\\\"\\\\\\/\\b\\f\\n\\r\\t\"", "\"\\/\b\f\n\r\t")
  expect_unescape_ok(b"\"\\u0000\\u001F\\u007F\"", "\u{0}\u{1F}\u{7F}")
  expect_unescape_ok(b"\"\\u0080\\u07FF\\u0800\"", "\u{80}\u{7FF}\u{800}")
  expect_unescape_ok(b"\"\\uD7FF\\uE000\\uFFFF\"", "\u{D7FF}\u{E000}\u{FFFF}")
  expect_unescape_ok(
    b"\"\\u00aB\\u00Ab\\u00AB\\u00ab\"", "\u{AB}\u{AB}\u{AB}\u{AB}",
  )
  expect_unescape_ok(b"\"\\uD83D\\uDE00\"", "\u{1F600}")
  expect_unescape_ok(b"\"\\ud83d\\ude00\"", "\u{1F600}")
  expect_unescape_ok(b"\"\\uD83d\\udE00\"", "\u{1F600}")
  expect_unescape_ok(b"\"\\ud800\\udc00\"", "\u{10000}")
  expect_unescape_ok(b"\"\\uDBFF\\uDFFF\"", "\u{10FFFF}")
  expect_unescape_ok(b"\"\\uFEFF\"", "\u{FEFF}")
  expect_unescape_ok(b"\"\xEF\xBB\xBF\"", "\u{FEFF}")
  expect_unescape_ok(b" \t\r\n \"x\" \r\n\t ", "x")
  expect_unescape_ok(b"\"a\\\"b\\\\c\\/d\\u0021\"", "a\"b\\c/d!")
  let uni = "héllo 世界 😀\u{10FFFF}𝄞 café — «»"
  let lit = str_to_bytes(" \t\"" + uni + "\"\n")
  expect_unescape_ok(lit[:], uni)
  let a = @jsonscan.unescape(lit[:])
  let b = @jsonscan.unescape(lit[:])
  assert_eq(a, b)
}

///|
test "unescape rejects non-string tokens and trailing characters with exact offsets" {
  for
    sample in [
      codes_to_view([]),
      b"   ",
      b"\t\n\r ",
      b"a",
      b"null",
      b"123",
      b"true",
      b"[\"a\"]",
      b"{'a':1}",
      b"\\",
    ] {
    expect_unescape_err(sample, @jsonscan.UnescapeError::NotStringLiteral)
  }
  assert_eq(@jsonscan.unescape(b"\"abc\" \t\n\r "), "abc")
  expect_unescape_err(
    codes_to_view([34, 97, 34, 120]),
    @jsonscan.UnescapeError::TrailingCharacters(3),
  )
  expect_unescape_err(
    codes_to_view([34, 97, 34, 32, 9, 44]),
    @jsonscan.UnescapeError::TrailingCharacters(5),
  )
  expect_unescape_err(
    codes_to_view([34, 34, 11]),
    @jsonscan.UnescapeError::TrailingCharacters(2),
  )
  expect_unescape_err(
    b"\"a\" \"b\"",
    @jsonscan.UnescapeError::TrailingCharacters(4),
  )
  expect_unescape_err(
    codes_to_view([34, 97, 92, 34]),
    @jsonscan.UnescapeError::UnclosedString,
  )
}

///|
test "unescape rejects all raw control bytes 0x00..0x1F at many positions" {
  for c in 0..<=31 {
    for prefix_kind in 0..<3 {
      for pad in [0, 1, 14, 15, 16, 17, 31, 32, 63, 64, 65] {
        let codes : Array[Int32] = [34]
        for _ in 0..<pad {
          if prefix_kind == 0 {
            codes.push(97)
          } else if prefix_kind == 1 {
            codes.push(92)
            codes.push(110)
          } else {
            for b in [92, 117, 48, 48, 52, 49] {
              codes.push(b)
            }
          }
        }
        let ctrl_pos = codes.length()
        codes.push(c)
        codes.push(34)
        let view = codes_to_view(codes)
        expect_unescape_err(
          view,
          @jsonscan.UnescapeError::InvalidControlChar(ctrl_pos),
        )
      }
    }
  }
}

///|
test "unescape escape_map behavior across all 256 escape target bytes" {
  let simple_pairs : Array[(Int32, Int32)] = [
    (34, 34),
    (92, 92),
    (47, 47),
    (98, 8),
    (102, 12),
    (110, 10),
    (114, 13),
    (116, 9),
  ]
  for code in 0..<256 {
    let input = codes_to_view([34, 92, code, 34])
    if code == 117 {
      expect_unescape_err(input, @jsonscan.UnescapeError::InvalidEscape(1))
    } else {
      let mut found = -1
      for (k, v) in simple_pairs {
        if k == code {
          found = v
        }
      }
      if found >= 0 {
        let expected_str = char_string(found)
        expect_unescape_ok(input, expected_str, check_core=false)
        let text = try! @utf8.decode(input)
        assert_eq(core_unescape_str(text[:]), expected_str)
      } else {
        expect_unescape_err(input, @jsonscan.UnescapeError::InvalidEscape(1))
      }
    }
  }
}
