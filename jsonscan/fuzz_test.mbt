///|
/// Biased byte alphabet for stage-1 fuzzing: dense quotes, backslashes, all six
/// structural characters, whitespace, and a few non-ASCII/control bytes.
let fuzz_struct_alphabet : Bytes = b"\"\"\\\\{{}}[]:,,abcXYZ \t\n\r\x00\x0B\x1F\x80\xFF"

///|
/// Wraps `content` in a backing buffer at byte offset `off` with adversarial
/// non-whitespace guard bytes outside the view.
fn guarded_view(content : Bytes, off : Int32, guard_byte : Byte) -> BytesView {
  let n = content.length()
  let backing = Bytes::makei(off + n + 16, i => {
    if i < off || i >= off + n {
      guard_byte
    } else {
      content[i - off]
    }
  })
  backing[off:off + n]
}

///|
test "differential structural_positions 35000 random inputs vs independent state machine" {
  let rng = make_rng(0xC0FFEE01U)
  let alphabet_len = fuzz_struct_alphabet.length()
  let boundary_lens : Array[Int32] = [
    0, 1, 2, 3, 15, 16, 17, 31, 32, 33, 63, 64, 65, 127, 128, 129, 191, 192, 193,
  ]
  let mut ok_count = 0
  let mut err_count = 0
  for t in 0..<35000 {
    let len = if t % 2 == 0 {
      boundary_lens[rand_int(rng, boundary_lens.length())]
    } else {
      rand_int(rng, 300)
    }
    let content = Bytes::makei(len, _ => {
      fuzz_struct_alphabet[rand_int(rng, alphabet_len)]
    })
    let view = guarded_view(
      content,
      rand_int(rng, 5),
      if t % 3 == 0 {
        b'"'
      } else {
        b'\\'
      },
    )
    let outcome = check_structural_ref(view)
    match outcome {
      Returned(_) => ok_count += 1
      RaisedErr(@jsonscan.ScanError::UnclosedString(_)) => err_count += 1
    }
  }
  assert_true(ok_count > 5000)
  assert_true(err_count > 5000)
}

///|
test "backslash runs 0..70 before quote at every offset mod 64 from 0..63" {
  // Place `"` at view index `128 + off` so its position mod 64 equals `off` for every
  // `off` in `0..63`, preceded by `run_len` backslashes. Run starts at `128 + off - run_len`
  // (always `>= 58`, so inside view and crossing the 64-byte block boundary at 64/128).
  for run_len in 0..<=70 {
    for off in 0..<64 {
      for tail_mode in 0..<3 {
        let base = 128 + off
        let codes : Array[Int32] = []
        // View starts with a string opening quote at 0 and non-structural filler `a`.
        codes.push(34)
        for i in 1..<(base - run_len) {
          codes.push(if i % 17 == 0 { 123 } else { 97 })
        }
        for _ in 0..<run_len {
          codes.push(92)
        }
        codes.push(34) // the quote after the backslash run at `base`
        // Tail content with structurals and more quotes/backslashes.
        if tail_mode == 0 {
          for b in [44, 123, 125, 91, 93, 58] {
            codes.push(b)
          }
          codes.push(34) // extra quote
          codes.push(44)
        } else if tail_mode == 1 {
          // Remainder outside/inside string with backslash runs near next 64B boundary.
          for b in [34, 44, 91, 93, 92, 34, 125] {
            codes.push(b)
          }
        } else {
          for i in 0..<70 {
            codes.push(if i % 9 == 0 { 58 } else { 98 })
          }
          codes.push(34) // close string that may still be open
          codes.push(125)
        }
        let content = codes_to_bytes(codes)
        for view_off in [0, 1, 7, 31] {
          let view = guarded_view(content, view_off, b'{')
          let _ = check_structural_ref(view)
        }
      }
    }
  }
}

///|
test "skip_whitespace 6000 random ws-heavy views and start sweep vs reference" {
  let rng = make_rng(0x12345678U)
  let ws_alphabet : Bytes = b" \t\n\r  \t\x0B\x0C x{\"\x00"
  for _ in 0..<6000 {
    let len = rand_int(rng, 160)
    let content = Bytes::makei(len, i => {
      // Bias toward leading whitespace and occasional non-ws islands.
      if i > 0 && i < len - 5 && rand_int(rng, 4) > 0 {
        ws_alphabet[rand_int(rng, ws_alphabet.length())]
      } else if i < len / 2 {
        b" \t\n\r"[rand_int(rng, 4)]
      } else {
        ws_alphabet[rand_int(rng, ws_alphabet.length())]
      }
    })
    let view = guarded_view(content, rand_int(rng, 8), b' ')
    let starts : Array[Int32] = [
      rand_int(rng, len + 10) - 5,
      rand_int(rng, len + 10) - 5,
      -1,
      0,
      len / 2,
      len,
      len + 1,
      -2147483648,
      2147483647,
    ]
    for start in starts {
      let expected = ref_skip_ws(view, start)
      assert_eq(@jsonscan.skip_whitespace(view, start~, simd=false), expected)
      assert_eq(@jsonscan.skip_whitespace(view, start~, simd=true), expected)
    }
  }
}

///|
/// Generates a random valid JSON string content pair `(expected, literal_text)`
/// without surrounding whitespace, mixing raw characters and every escape kind.
fn gen_random_literal(
  rng : () -> UInt32,
  token_count : Int32,
) -> (String, String) {
  let expected_sb = StringBuilder(capacity=token_count * 2)
  let lit_sb = StringBuilder(capacity=token_count * 4)
  let simple_escapes : Array[(String, String)] = [
    ("\\\"", "\""),
    ("\\\\", "\\"),
    ("\\/", "/"),
    ("\\b", "\b"),
    ("\\f", "\f"),
    ("\\n", "\n"),
    ("\\r", "\r"),
    ("\\t", "\t"),
  ]
  for _ in 0..<token_count {
    let kind = rand_int(rng, 10)
    if kind < 3 {
      // Plain ASCII printable non-quote non-backslash.
      let pool : Bytes = b"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 !#$%&'()*+,-./:;<=>?@[]^_`{|}~"
      // Filter pool entries excluding `"` (34) and `\` (92) by explicit check.
      let mut idx = rand_int(rng, pool.length())
      while pool[idx] == b'"' || pool[idx] == b'\\' {
        idx = rand_int(rng, pool.length())
      }
      let c = pool[idx].to_char()
      expected_sb.write_char(c)
      lit_sb.write_char(c)
    } else if kind < 5 {
      // Simple escape.
      let (esc_text, plain_text) = simple_escapes[rand_int(
          rng,
          simple_escapes.length(),
        )]
      lit_sb.write_string(esc_text)
      expected_sb.write_string(plain_text)
    } else if kind < 7 {
      // BMP codepoint as `\uXXXX` with random hex case, or raw char.
      let cp = if rand_int(rng, 2) == 0 {
        0x20 + rand_int(rng, 0xD800 - 0x20) // 0x20..0xD7FF (printable non-surrogate)
      } else {
        0xE000 + rand_int(rng, 0x2000) // 0xE000..0xFFFF
      }
      if rand_int(rng, 3) > 0 {
        lit_sb.write_string("\\u" + hex4_string(cp, rand_int(rng, 2) == 0))
        expected_sb.write_char(codepoint_char(cp))
      } else {
        let ch = codepoint_char(cp)
        lit_sb.write_char(ch)
        expected_sb.write_char(ch)
      }
    } else if kind < 8 {
      // Raw control character must be escaped: emit `\u00XX` or named escape.
      let cp = rand_int(rng, 32)
      lit_sb.write_string("\\u" + hex4_string(cp, rand_int(rng, 2) == 0))
      expected_sb.write_char(codepoint_char(cp))
    } else {
      // Astral code point as surrogate pair escapes or raw UTF-8 character.
      let cp = 0x10000 + rand_int(rng, 0x100000)
      if rand_int(rng, 3) > 0 {
        let off = cp - 0x10000
        let hi = 0xD800 + (off >> 10)
        let lo = 0xDC00 + (off & 0x3FF)
        lit_sb.write_string(
          "\\u" +
          hex4_string(hi, rand_int(rng, 2) == 0) +
          "\\u" +
          hex4_string(lo, rand_int(rng, 2) == 0),
        )
        expected_sb.write_char(codepoint_char(cp))
      } else {
        let ch = codepoint_char(cp)
        lit_sb.write_char(ch)
        expected_sb.write_char(ch)
      }
    }
  }
  (expected_sb.to_string(), lit_sb.to_string())
}

///|
/// Random JSON whitespace string of `len` bytes.
fn random_ws_string(rng : () -> UInt32, len : Int32) -> String {
  let sb = StringBuilder(capacity=len)
  for _ in 0..<len {
    let c = match rand_int(rng, 4) {
      0 => ' '
      1 => '\t'
      2 => '\n'
      _ => '\r'
    }
    sb.write_char(c)
  }
  sb.to_string()
}

///|
test "unescape 4000 random valid literals cross-checked with core and reference" {
  let rng = make_rng(0xABCD1234U)
  for t in 0..<4000 {
    let (expected, body) = gen_random_literal(rng, rand_int(rng, 55))
    let text = random_ws_string(rng, rand_int(rng, 6)) +
      "\"" +
      body +
      "\"" +
      random_ws_string(rng, rand_int(rng, 6))
    // Generator sanity + core agreement on exact unescaped string.
    assert_eq(core_unescape_str(text[:]), expected)
    let bytes = str_to_bytes(text)
    // Also test at an unaligned guard offset for every literal.
    let off = rand_int(rng, 64)
    let view = guarded_view(bytes, off, b'x')
    for simd in [false, true] {
      assert_eq(@jsonscan.unescape(view, simd~), expected)
    }
    assert_eq(ref_unescape(view), expected)
    if t % 50 == 0 {
      // Unclosed version of same literal body must raise UnclosedString in ours and core rejects.
      let open_only = str_to_bytes("\"" + body)
      assert_eq(
        capture_unescape(() => @jsonscan.unescape(open_only[:])),
        RaisedErr(@jsonscan.UnescapeError::UnclosedString),
      )
    }
  }
}

///|
test "unescape vector boundary alignment sweep 0..63 with escapes at every alignment" {
  let rng = make_rng(0x77773333U)
  for align in 0..<64 {
    // `align` plain 'a' characters inside string before first escape push escapes to
    // every byte alignment mod 16 and mod 64 relative to view start.
    let prefix = "q".repeat(align)
    let (expected_tail, body_tail) = gen_random_literal(rng, 45)
    let text = "\"" + prefix + body_tail + "\""
    let expected = prefix + expected_tail
    let bytes = str_to_bytes(text)
    expect_unescape_ok(bytes[:], expected)
    // Unaligned backing view offsets 0..3 as well.
    for voff in [1, 3] {
      let view = guarded_view(bytes, voff, b'"')
      assert_eq(@jsonscan.unescape(view, simd=true), expected)
      assert_eq(@jsonscan.unescape(view, simd=false), expected)
    }
  }
}

///|
/// Random JSON-ish escape fragments including valid and invalid surrogate and hex pieces.
let fuzz_escape_fragments : Array[String] = [
  "\\uD83D", "\\uDE00", "\\uD800", "\\uDC00", "\\uDBFF", "\\uDFFF", "\\ud83d", "\\ude00",
  "\\u0041", "\\u0000", "\\u00ff", "\\uABCD", "\\uZZZZ", "\\u12", "\\u1", "\\u",
  "\\n", "\\r", "\\t", "\\b", "\\f", "\\\"", "\\\\", "\\/", "\\x", "\\ ", "\\", "a",
  "xyz", " ", "é", "😀", "\"", "\u{0}", "\u{1F}", "\n", "}", "{",
]

///|
test "unescape 20000 random and fragment-spliced inputs: simd, scalar, and ref agree exactly" {
  let rng = make_rng(0x55AA55AAU)
  let byte_pool : Bytes = b"\"\\\"\\\\uU0123456789abcdefABCDEFgGxX\t\n\r \x00\x1F\x7F\x80\xC2\xC3\xE2\xED\xF0\xFFaA{}:,"
  for t in 0..<20000 {
    let codes : Array[Int32] = []
    if t % 5 != 0 {
      // Leading optional ws + opening quote on most inputs.
      let ws_n = rand_int(rng, 5)
      for _ in 0..<ws_n {
        codes.push(b" \t\n\r"[rand_int(rng, 4)].to_int())
      }
      if rand_int(rng, 5) > 0 {
        codes.push(34)
      }
    }
    let pieces = rand_int(rng, 30)
    for _ in 0..<pieces {
      if t % 2 == 0 {
        codes.push(byte_pool[rand_int(rng, byte_pool.length())].to_int())
      } else {
        let frag = str_to_bytes(
          fuzz_escape_fragments[rand_int(rng, fuzz_escape_fragments.length())],
        )
        for i in 0..<frag.length() {
          codes.push(frag[i].to_int())
        }
      }
    }
    if rand_int(rng, 3) != 0 {
      codes.push(34) // closing quote on most fragment inputs
      // Random trailing bytes after closing quote.
      let trail_n = rand_int(rng, 6)
      for _ in 0..<trail_n {
        codes.push(byte_pool[rand_int(rng, byte_pool.length())].to_int())
      }
    }
    let content = codes_to_bytes(codes)
    let view = guarded_view(content, rand_int(rng, 7), b'"')
    let scalar_out = capture_unescape(() => @jsonscan.unescape(view, simd=false))
    let simd_out = capture_unescape(() => @jsonscan.unescape(view, simd=true))
    let ref_out = capture_unescape(() => ref_unescape(view))
    assert_eq(simd_out, scalar_out)
    assert_eq(scalar_out, ref_out)
  }
}
