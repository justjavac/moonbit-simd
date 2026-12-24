///|
/// Deterministic xorshift32 step for black-box tests.
fn next_u32(s : UInt32) -> UInt32 {
  let mut x = s
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  x
}

///|
/// Converts an `Array[Byte]` into an exact-length owned `Bytes`.
fn arr_to_bytes(arr : Array[Byte]) -> Bytes {
  FixedArray::from_array(arr).unsafe_reinterpret_as_bytes()
}

///|
/// Returns a copy of `data` placed at byte `view_offset` inside a larger
/// backing buffer surrounded by non-zero sentinel bytes so view-relative
/// indexing mistakes are observable. The returned `Bytes` is the backing
/// buffer; callers slice `backing[view_offset:view_offset + data.length()]`.
fn padded_backing(data : Bytes, view_offset : Int32, tail_pad : Int32) -> Bytes {
  let total = view_offset + data.length() + tail_pad
  let out : FixedArray[Byte] = FixedArray::make(total, b'\xA5')
  for i in 0..<view_offset {
    out[i] = ((0x31 + i * 17) & 0xFF).to_byte()
  }
  for i in 0..<data.length() {
    out[view_offset + i] = data[i]
  }
  for i in 0..<tail_pad {
    out[view_offset + data.length() + i] = ((0xC7 + i * 13) & 0xFF).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Independent LZ4 block format decoder written directly from the normative
/// `lz4_Block_format.md` text (token, literal length extension bytes, literals,
/// 2-byte LE offset, match length extension bytes, minimum match 4, and final
/// literals-only sequence ending at exact block end). Uses only `Array.push`
/// and per-byte overlap copying; shares no logic with the package decoder.
fn spec_decode(input : BytesView) -> Bytes raise {
  let out : Array[Byte] = []
  let n = input.length()
  let mut ip = 0
  for ;; {
    assert_true(ip < n)
    let token = input[ip].to_int()
    ip += 1
    let mut lit = token >> 4
    if lit == 15 {
      for ;; {
        assert_true(ip < n)
        let b = input[ip].to_int()
        ip += 1
        lit += b
        if b != 255 {
          break
        }
      }
    }
    assert_true(lit <= n - ip)
    for _ in 0..<lit {
      out.push(input[ip])
      ip += 1
    }
    if ip == n {
      break
    }
    assert_true(n - ip >= 2)
    let off = input[ip].to_int() | (input[ip + 1].to_int() << 8)
    ip += 2
    assert_true(off != 0 && off <= out.length())
    let mut ml = token & 15
    if ml == 15 {
      for ;; {
        assert_true(ip < n)
        let b = input[ip].to_int()
        ip += 1
        ml += b
        if b != 255 {
          break
        }
      }
    }
    ml += 4
    for _ in 0..<ml {
      out.push(out[out.length() - off])
    }
  }
  arr_to_bytes(out)
}

///|
/// Verifies that `comp` decodes per the normative spec to exactly `expected`
/// and obeys all three LZ4 block end-of-block conditions from
/// `lz4_Block_format.md` (literals-only final sequence ending at exact input
/// end; last literals >= 5 when uncompressed length >= 5 and whole input in a
/// single sequence when uncompressed length < 5; last match starting at least
/// 12 uncompressed bytes before end of uncompressed block), plus independent
/// block rule that a compressible independent block is >= 13 bytes and starts
/// with at least one literal before its first match.
fn assert_spec_valid_and_equal(comp : Bytes, expected : Bytes) -> Unit raise {
  let input = comp[:]
  assert_eq(spec_decode(input), expected)
  let n = comp.length()
  let uncompressed_len = expected.length()
  let mut ip = 0
  let mut produced = 0
  let mut seq_index = 0
  let mut last_match_start = -1
  for ;; {
    let cur_seq = seq_index
    seq_index += 1
    assert_true(ip < n)
    let token = comp[ip].to_int()
    ip += 1
    let mut lit = token >> 4
    if lit == 15 {
      for ;; {
        assert_true(ip < n)
        let b = comp[ip].to_int()
        ip += 1
        lit += b
        if b != 255 {
          break
        }
      }
    }
    assert_true(lit <= n - ip)
    ip += lit
    produced += lit
    if ip == n {
      if uncompressed_len < 5 {
        assert_eq(cur_seq, 0)
        assert_eq(lit, uncompressed_len)
      } else {
        assert_true(lit >= 5)
      }
      assert_eq(produced, uncompressed_len)
      break
    }
    if cur_seq == 0 {
      assert_true(lit >= 1)
      assert_true(uncompressed_len >= 13)
    }
    assert_true(n - ip >= 2)
    let off = comp[ip].to_int() | (comp[ip + 1].to_int() << 8)
    ip += 2
    assert_true(off >= 1 && off <= 65535 && off <= produced)
    let mut ml_code = token & 15
    if ml_code == 15 {
      for ;; {
        assert_true(ip < n)
        let b = comp[ip].to_int()
        ip += 1
        ml_code += b
        if b != 255 {
          break
        }
      }
    }
    last_match_start = produced
    produced += ml_code + 4
  }
  if last_match_start >= 0 {
    assert_true(last_match_start <= uncompressed_len - 12)
  }
}

///|
/// Builds one spec-formatted sequence-plus-final-literals block from explicit
/// parts (`match_len >= 4`, `offset` in `1..=65535` and `<= prefix.length()`,
/// `tail.length() >= 5`) using only the format rules from the spec document.
fn build_match_block(
  prefix : Bytes,
  offset : Int32,
  match_len : Int32,
  tail : Bytes,
) -> Bytes raise {
  assert_true(match_len >= 4)
  assert_true(offset >= 1 && offset <= 65535 && offset <= prefix.length())
  assert_true(tail.length() >= 5)
  let out : Array[Byte] = []
  let lit_len = prefix.length()
  let ml_code = (match_len - 4).min(15)
  out.push(((lit_len.min(15) << 4) | ml_code).to_byte())
  if lit_len >= 15 {
    let mut rest = lit_len - 15
    while rest >= 255 {
      out.push(255)
      rest -= 255
    }
    out.push(rest.to_byte())
  }
  for i in 0..<lit_len {
    out.push(prefix[i])
  }
  out.push((offset & 0xFF).to_byte())
  out.push(((offset >> 8) & 0xFF).to_byte())
  if match_len - 4 >= 15 {
    let mut rest = match_len - 4 - 15
    while rest >= 255 {
      out.push(255)
      rest -= 255
    }
    out.push(rest.to_byte())
  }
  let tl = tail.length()
  if tl >= 15 {
    out.push(b'\xF0')
    let mut rest = tl - 15
    while rest >= 255 {
      out.push(255)
      rest -= 255
    }
    out.push(rest.to_byte())
  } else {
    out.push((tl << 4).to_byte())
  }
  for i in 0..<tl {
    out.push(tail[i])
  }
  arr_to_bytes(out)
}

///|
/// Computes expected uncompressed bytes of `build_match_block` via simple
/// byte-at-a-time LZ77 simulation on a fresh `Array[Byte]`.
fn expected_match_output(
  prefix : Bytes,
  offset : Int32,
  match_len : Int32,
  tail : Bytes,
) -> Bytes {
  let out : Array[Byte] = []
  for i in 0..<prefix.length() {
    out.push(prefix[i])
  }
  for _ in 0..<match_len {
    out.push(out[out.length() - offset])
  }
  for i in 0..<tail.length() {
    out.push(tail[i])
  }
  arr_to_bytes(out)
}

///|
/// Deterministic pattern generator for round-trip inventories.
fn pattern_bytes(n : Int32, kind : Int32, seed : UInt32) -> Bytes {
  let mut s = seed
  Bytes::makei(n, i => {
    match kind {
      0 => b'\x00'
      1 => {
        // English-like ASCII word stream with spaces and punctuation.
        let words = [
          't', 'h', 'e', ' ', 'q', 'u', 'i', 'c', 'k', ' ', 'b', 'r', 'o', 'w', 'n',
          ' ', 'f', 'o', 'x', ' ', 'j', 'u', 'm', 'p', 's', ' ', 'o', 'v', 'e', 'r',
          ' ', 'd', 'o', 'g', '.', '\n',
        ]
        words[i % words.length()].to_int().to_byte()
      }
      2 => (i % ((s % 50U).reinterpret_as_int() + 1) * 13 + 65).to_byte()
      3 => (if i % 8 < 4 { 0x41 } else { 0x42 }).to_byte()
      _ => {
        s = next_u32(s)
        (s & 0xFFU).to_byte()
      }
    }
  })
}

///|
/// Outcome of a non-raising `decompress` call for fuzz and error checks.
#derive(Eq, Debug)
priv enum DecodeOutcome {
  Decoded(Bytes)
  Rejected(@lz4.Lz4Error)
}

///|
/// Runs `decompress` catching `Lz4Error` as an ordinary `DecodeOutcome` value.
fn catch_decompress(
  input : BytesView,
  max_output : Int32,
  expected_size : Int32,
  simd : Bool,
) -> DecodeOutcome {
  try @lz4.decompress(input, max_output~, expected_size~, simd~) catch {
    e => Rejected(e)
  } noraise {
    out => Decoded(out)
  }
}

///|
test "compress_bound matches LZ4_COMPRESSBOUND and returns 0 outside range" {
  assert_eq(@lz4.compress_bound(0), 16)
  assert_eq(@lz4.compress_bound(1), 17)
  assert_eq(@lz4.compress_bound(254), 270)
  assert_eq(@lz4.compress_bound(255), 272)
  assert_eq(@lz4.compress_bound(1000), 1019)
  assert_eq(@lz4.compress_bound(65536), 65809)
  assert_eq(@lz4.compress_bound(-1), 0)
  assert_eq(@lz4.compress_bound(-1000), 0)
  assert_eq(@lz4.compress_bound(0x7E000000), 0x7E000000 + 0x7E000000 / 255 + 16)
  assert_eq(@lz4.compress_bound(0x7E000001), 0)
  assert_eq(@lz4.compress_bound(2147483647), 0)
}

///|
test "Lz4Error variants support Eq, Show to_string, and Debug" {
  let e1 = @lz4.Truncated(offset=12)
  let e2 = @lz4.Truncated(offset=12)
  let e3 = @lz4.Truncated(offset=13)
  assert_eq(e1, e2)
  assert_true(e1 != e3)
  assert_eq(e1.to_string(), "lz4: truncated block input at view byte offset 12")
  let m = @lz4.Malformed(offset=7)
  assert_eq(
    m.to_string(),
    "lz4: malformed block sequence at view byte offset 7",
  )
  let o = @lz4.OutputOverflow(limit=64)
  assert_eq(o.to_string(), "lz4: decoded output exceeds limit 64 bytes")
  let l = @lz4.LengthMismatch(expected=20, actual=15)
  assert_eq(
    l.to_string(),
    "lz4: decoded size 15 bytes does not match expected_size 20",
  )
  assert_true(@lz4.Truncated(offset=1) != @lz4.Malformed(offset=1))
}

///|
test "empty and tiny inputs compress to spec literal-only blocks" {
  assert_eq(@lz4.compress(b""), b"\x00")
  assert_eq(@lz4.compress(b"\x00"), b"\x10\x00")
  for n in 0..<=20 {
    let src = pattern_bytes(n, 1, 1234U)
    let c = @lz4.compress(src[:])
    assert_eq(c, @lz4.compress(src[:], simd=false))
    if n == 0 {
      assert_eq(c, b"\x00")
    } else if n < 13 {
      assert_eq(c.length(), n + 1)
      assert_eq(c[0], (n << 4).to_byte())
    }
    assert_spec_valid_and_equal(c, src)
    for simd in [false, true] {
      assert_eq(try! @lz4.decompress(c, max_output=n), src)
      assert_eq(
        try! @lz4.decompress(c, max_output=n, expected_size=n, simd~),
        src,
      )
    }
  }
  assert_eq(try! @lz4.decompress(b"\x00", max_output=0), b"")
  assert_eq(try! @lz4.decompress(b"\x00", max_output=100), b"")
}

///|
test "spec hand-built literal and length extension sequences decode" {
  for lit_len in [5, 14, 15, 16, 269, 270, 271, 279, 280, 524, 525, 526] {
    let lit = pattern_bytes(lit_len, 3, lit_len.reinterpret_as_uint())
    let out : Array[Byte] = []
    if lit_len < 15 {
      out.push((lit_len << 4).to_byte())
    } else {
      out.push(b'\xF0')
      let mut rest = lit_len - 15
      while rest >= 255 {
        out.push(255)
        rest -= 255
      }
      out.push(rest.to_byte())
    }
    for i in 0..<lit_len {
      out.push(lit[i])
    }
    let comp = arr_to_bytes(out)
    for max_out in [lit_len, lit_len + 1, lit_len + 100] {
      for expected_size in [-1, lit_len] {
        for simd in [false, true] {
          let got = try! @lz4.decompress(
            comp,
            max_output=max_out,
            expected_size~,
            simd~,
          )
          assert_eq(got, lit)
          assert_eq(got.length(), lit_len)
        }
      }
    }
  }
  assert_eq(try! @lz4.decompress(b"\x50hello", max_output=5), b"hello")
  assert_eq(try! @lz4.decompress(b"\x50hello", max_output=100), b"hello")
}

///|
test "spec literal length extension bytes match exact values" {
  // L = 15 -> [0xF0, 0x00] + 15 literals.
  let lit15 = pattern_bytes(15, 4, 15U)
  let a0 : Array[Byte] = [b'\xF0', b'\x00']
  for i in 0..<15 {
    a0.push(lit15[i])
  }
  assert_eq(try! @lz4.decompress(arr_to_bytes(a0), max_output=15), lit15)
  // L = 280 -> [0xF0, 0xFF, 0x0A] + 280 literals (280 - 15 = 265 = 255 + 10).
  let mut a = a0.copy()
  let lit280 = pattern_bytes(280, 2, 7U)
  a = [b'\xF0', b'\xFF', b'\x0A']
  for i in 0..<280 {
    a.push(lit280[i])
  }
  assert_eq(try! @lz4.decompress(arr_to_bytes(a), max_output=280), lit280)
  // L = 270 -> L - 15 = 255 -> [0xF0, 0xFF, 0x00] + 270 literals.
  let lit270 = pattern_bytes(270, 3, 9U)
  a = [b'\xF0', b'\xFF', b'\x00']
  for i in 0..<270 {
    a.push(lit270[i])
  }
  assert_eq(try! @lz4.decompress(arr_to_bytes(a), max_output=270), lit270)
}

///|
test "match offsets, RLE, overlaps, and unaligned views decode via spec and API" {
  for offset in [1, 2, 3, 4, 5, 7, 8, 15, 16, 17, 31, 255, 256, 4096, 65535] {
    let prefix = pattern_bytes(
      offset,
      4,
      offset.reinterpret_as_uint() * 2654435761U,
    )
    for ml in [4, 5, 15, 16, 17, 18, 19, 33, 34, 254, 270, 300, 1030] {
      let tail = pattern_bytes(5 + ml % 21, 1, offset.reinterpret_as_uint())
      let comp = build_match_block(prefix, offset, ml, tail)
      let expected = expected_match_output(prefix, offset, ml, tail)
      assert_eq(spec_decode(comp), expected)
      for view_off in [0, 1, 7, 15] {
        let backing = padded_backing(comp, view_off, 23)
        let view = backing[view_off:view_off + comp.length()]
        for max_out in [expected.length(), expected.length() + 100] {
          for expected_size in [-1, expected.length()] {
            for simd in [false, true] {
              let got = try! @lz4.decompress(
                view,
                max_output=max_out,
                expected_size~,
                simd~,
              )
              assert_eq(got, expected)
            }
          }
        }
      }
    }
  }
  // Systematically exercise `copy_match` period-stride boundary lengths.
  for offset in 2..<16 {
    let period_bytes = (16 + offset - 1) / offset * offset
    let prefix = pattern_bytes(
      offset + 20,
      4,
      offset.reinterpret_as_uint() + 99U,
    )
    for ml in (period_bytes - 3)..<=(period_bytes + 40) {
      if ml < 4 {
        continue
      }
      let tail = b"\x01\x02\x03\x04\x05\x06"
      let comp = build_match_block(prefix, offset, ml, tail)
      let expected = expected_match_output(prefix, offset, ml, tail)
      assert_eq(
        try! @lz4.decompress(comp, max_output=expected.length(), simd=true),
        expected,
      )
      assert_eq(
        try! @lz4.decompress(comp, max_output=expected.length(), simd=false),
        expected,
      )
    }
  }
}

///|
test "exhaustive small and boundary round trips with independent spec decoder" {
  let sizes : Array[Int32] = []
  for n in 0..<=700 {
    sizes.push(n)
  }
  for
    n in [
      1023, 1024, 4095, 4096, 8191, 8192, 65534, 65535, 65536, 65546, 65547, 70000,
    ] {
    sizes.push(n)
  }
  let view_offsets = [0, 1, 3, 7, 15]
  let mut index = 0
  for n in sizes {
    let kinds = if n <= 700 { [0, 1, 2, 3, 4] } else { [1, 2, 3] }
    for kind in kinds {
      let src = pattern_bytes(
        n,
        kind,
        (n * 31 + kind * 7 + 1).reinterpret_as_uint(),
      )
      let voff = view_offsets[index % view_offsets.length()]
      let backing = padded_backing(src, voff, 19)
      let view = backing[voff:voff + n]
      let c_scalar = @lz4.compress(view, simd=false)
      let c_simd = @lz4.compress(view, simd=true)
      assert_eq(c_simd, c_scalar)
      assert_true(c_scalar.length() <= @lz4.compress_bound(n))
      assert_spec_valid_and_equal(c_scalar, src)
      for simd in [false, true] {
        assert_eq(
          try! @lz4.decompress(c_scalar, max_output=n, expected_size=n, simd~),
          src,
        )
        assert_eq(try! @lz4.decompress(c_scalar, max_output=n + 37, simd~), src)
      }
      assert_eq(spec_decode(c_scalar), src)
      index += 1
    }
  }
}

///|
test "acceleration clamps and affects only search effort" {
  let src = pattern_bytes(8192, 2, 77U)
  assert_eq(@lz4.compress(src), @lz4.compress(src, acceleration=1))
  assert_eq(
    @lz4.compress(src, acceleration=0),
    @lz4.compress(src, acceleration=1),
  )
  assert_eq(
    @lz4.compress(src, acceleration=-50),
    @lz4.compress(src, acceleration=1),
  )
  assert_eq(
    @lz4.compress(src, acceleration=999999),
    @lz4.compress(src, acceleration=65537),
  )
  assert_eq(
    @lz4.compress(src, acceleration=100000, simd=false),
    @lz4.compress(src, acceleration=65537, simd=true),
  )
  for acc in [1, 2, 4, 16, 256, 65537] {
    let c = @lz4.compress(src, acceleration=acc, simd=true)
    assert_eq(c, @lz4.compress(src, acceleration=acc, simd=false))
    assert_spec_valid_and_equal(c, src)
    assert_eq(
      try! @lz4.decompress(
        c,
        max_output=src.length(),
        expected_size=src.length(),
      ),
      src,
    )
  }
}

///|
test "malformed blocks raise exact documented Lz4Error variants" {
  let cases : Array[(Bytes, Int32, Int32, @lz4.Lz4Error)] = [
    (b"", 10, -1, @lz4.Truncated(offset=0)),
    (b"\xF0", 100, -1, @lz4.Truncated(offset=1)),
    (b"\xF0\xFF", 1000, -1, @lz4.Truncated(offset=2)),
    (b"\x50abc", 100, -1, @lz4.Truncated(offset=4)),
    (b"\xF0\xFF\x00", 100, -1, @lz4.Truncated(offset=3)),
    // Zero offset at view index 2 (8 bytes after literals so non-final branch runs).
    (
      b"\x10a\x00\x00\x01\x02\x03\x04\x05\x06",
      100,
      -1,
      @lz4.Malformed(offset=2),
    ),
    // Offset 2 exceeds produced output bytes (1).
    (
      b"\x10a\x02\x00\x01\x02\x03\x04\x05\x06",
      100,
      -1,
      @lz4.Malformed(offset=2),
    ),
    // Offset 1 with zero produced bytes.
    (b"\x00\x01\x00\x01\x02\x03\x04\x05\x06", 100, -1, @lz4.Malformed(offset=1)),
    // Match-length extension chain of 0xFF bytes ends before a <255 byte.
    (
      b"\x1Fa\x01\x00\xFF\xFF\xFF\xFF\xFF\xFF",
      100000,
      -1,
      @lz4.Truncated(offset=10),
    ),
    // Non-final sequence leaves only 3 input bytes after literals (needs >= 8).
    (b"\x00\x01\x00\x00", 100, -1, @lz4.Malformed(offset=0)),
    // Trailing extra byte after a valid literal-only sequence (`token_pos` = 0).
    (b"\x50hello\x00", 100, -1, @lz4.Malformed(offset=0)),
    // Literal run exceeds output limit (input has all 5 literal bytes).
    (b"\x50hello", 4, -1, @lz4.OutputOverflow(limit=4)),
    (b"\x50hello", 10, 3, @lz4.OutputOverflow(limit=3)),
    // Negative and inconsistent limit parameters (checked before reading input).
    (b"\x00", -1, -1, @lz4.OutputOverflow(limit=-1)),
    (b"", -5, -1, @lz4.OutputOverflow(limit=-5)),
    (b"\x00", 10, -2, @lz4.OutputOverflow(limit=-2)),
    (b"\x00", 5, 8, @lz4.OutputOverflow(limit=5)),
    // Clean decode with wrong expected_size -> LengthMismatch.
    (b"\x00", 10, 4, @lz4.LengthMismatch(expected=4, actual=0)),
    (b"\x50hello", 20, 10, @lz4.LengthMismatch(expected=10, actual=5)),
  ]
  for entry in cases {
    let (input, max_out, exp_size, expected_err) = entry
    for view_off in [0, 1, 5] {
      let backing = padded_backing(input, view_off, 13)
      let view = backing[view_off:view_off + input.length()]
      for simd in [false, true] {
        let got = catch_decompress(view, max_out, exp_size, simd)
        assert_eq(got, Rejected(expected_err))
      }
    }
  }
  // Input ending immediately after a completed match with no final literal token.
  let end_after_match = b"\x1Fa\x01\x00\xFF\xFF\xFF\xFF\xFF\x00"
  for simd in [false, true] {
    assert_eq(
      catch_decompress(end_after_match, 2000, -1, simd),
      Rejected(@lz4.Truncated(offset=10)),
    )
  }
  // Empty token `0x00` inside an over-long literal extension still truncates cleanly.
  assert_true(catch_decompress(b"\xF0\xFF", 50, -1, true) is Rejected(_))
}

///|
test "output capacity boundaries produce exact overflow and mismatch errors" {
  for n in [0, 1, 5, 12, 13, 64, 300, 4096, 70000] {
    for kind in [1, 2, 4] {
      let src = pattern_bytes(n, kind, (n + 17).reinterpret_as_uint())
      let comp = @lz4.compress(src)
      assert_eq(try! @lz4.decompress(comp, max_output=n, expected_size=n), src)
      if n > 0 {
        for max_out in [0, n / 2, n - 1] {
          for simd in [false, true] {
            assert_eq(
              catch_decompress(comp, max_out, -1, simd),
              Rejected(@lz4.OutputOverflow(limit=max_out)),
            )
          }
        }
        assert_eq(
          catch_decompress(comp, n, n - 1, true),
          Rejected(@lz4.OutputOverflow(limit=n - 1)),
        )
      }
      // Expected size larger than actual capacity permits -> LengthMismatch.
      let big_max = n + 100
      assert_eq(
        catch_decompress(comp, big_max, n + 10, true),
        Rejected(@lz4.LengthMismatch(expected=n + 10, actual=n)),
      )
      assert_eq(
        catch_decompress(comp, big_max, n + 10, false),
        Rejected(@lz4.LengthMismatch(expected=n + 10, actual=n)),
      )
    }
  }
}

///|
test "long extension chains and max match lengths decode without overflow" {
  // Long RLE run with offset 1 followed by 10 trailing literals.
  let prefix = b"Z"
  let ml = 70000
  let tail = b"1234567890"
  let comp = build_match_block(prefix, 1, ml, tail)
  let expected = expected_match_output(prefix, 1, ml, tail)
  for simd in [false, true] {
    assert_eq(
      try! @lz4.decompress(
        comp,
        max_output=expected.length(),
        expected_size=expected.length(),
        simd~,
      ),
      expected,
    )
  }
  assert_spec_valid_and_equal(comp, expected)
}

///|
fn assert_fuzz_invariants(
  res : DecodeOutcome,
  input_len : Int32,
  max_output : Int32,
  expected_size : Int32,
) -> Unit raise {
  match res {
    Decoded(out) => {
      assert_true(max_output >= 0)
      assert_true(out.length() <= max_output)
      if expected_size >= 0 {
        assert_eq(out.length(), expected_size)
      }
    }
    Rejected(e) =>
      match e {
        @lz4.Truncated(offset~) => assert_eq(offset, input_len)
        @lz4.Malformed(offset~) =>
          assert_true(offset >= 0 && offset < input_len)
        @lz4.OutputOverflow(limit~) =>
          if max_output < 0 ||
            (expected_size >= 0 && expected_size > max_output) {
            assert_eq(limit, max_output)
          } else if expected_size < -1 {
            assert_eq(limit, expected_size)
          } else {
            assert_eq(
              limit,
              if expected_size >= 0 {
                expected_size
              } else {
                max_output
              },
            )
          }
        @lz4.LengthMismatch(expected~, actual~) => {
          assert_true(expected_size >= 0)
          assert_eq(expected, expected_size)
          assert_true(actual >= 0 && actual < expected)
        }
      }
  }
}

///|
test "50000 random byte sequences fuzzed through decompress never panic" {
  let mut s = 0xC0FFEE11U
  let pool : Array[Byte] = [
    b'\x00', b'\x01', b'\x0F', b'\x10', b'\xFF', b'\xF0', b'\x50', b'\x40', b'\x11',
    b'\x0F',
  ]
  for i in 0..<50000 {
    s = next_u32(s)
    let n = (s % 96U).reinterpret_as_int()
    s = next_u32(s)
    let backing_len = n + 3
    let fixed : FixedArray[Byte] = FixedArray::make(backing_len, b'\xA5')
    for k in 0..<n {
      s = next_u32(s)
      fixed[k] = if i % 2 == 0 {
        pool[(s & 0xFU).reinterpret_as_int() % pool.length()]
      } else {
        (s & 0xFFU).to_byte()
      }
    }
    let backing = fixed.unsafe_reinterpret_as_bytes()
    let view = backing[0:n]
    let max_output = (s >> 8).reinterpret_as_int() % 2048
    s = next_u32(s)
    let expected_size = if i % 3 == 0 {
      (s % (max_output.reinterpret_as_uint() + 1U)).reinterpret_as_int()
    } else {
      -1
    }
    let simd = i % 2 == 0
    let res = catch_decompress(view, max_output, expected_size, simd)
    assert_fuzz_invariants(res, view.length(), max_output, expected_size)
    // Cross-check scalar and SIMD decoders return identical results or errors.
    let res_other = catch_decompress(view, max_output, expected_size, !simd)
    assert_eq(res, res_other)
  }
}

///|
test "fuzz mutated valid compressed blocks never panic and match across simd" {
  let mut s = 0xBEEF1234U
  for round in 0..<4000 {
    let base_len = (s % 2000U).reinterpret_as_int()
    let kind = round % 4
    let orig = pattern_bytes(base_len, kind, s)
    let comp = @lz4.compress(
      orig,
      acceleration=if round % 2 == 0 { 1 } else { 3 },
    )
    s = next_u32(s)
    let mut bytes_arr = comp.to_array()
    let mutations = (s % 5U).reinterpret_as_int() + 1
    for _ in 0..<mutations {
      s = next_u32(s)
      let op = (s & 3U).reinterpret_as_int()
      if bytes_arr.length() > 0 && op <= 1 {
        let idx = (s >> 4).reinterpret_as_int() % bytes_arr.length()
        bytes_arr[idx] = ((s >> 16) & 0xFFU).to_byte()
      } else if op == 2 && bytes_arr.length() > 0 {
        let keep = (s >> 8).reinterpret_as_int() % bytes_arr.length()
        bytes_arr = Array::makei(keep, i => bytes_arr[i])
      } else {
        bytes_arr.push((s & 0xFFU).to_byte())
      }
    }
    let mutated = arr_to_bytes(bytes_arr)
    let max_output = (base_len + 256).min(4096)
    let expected_size = if round % 4 == 0 { base_len } else { -1 }
    let r_scalar = catch_decompress(mutated, max_output, expected_size, false)
    let r_simd = catch_decompress(mutated, max_output, expected_size, true)
    assert_fuzz_invariants(
      r_scalar,
      mutated.length(),
      max_output,
      expected_size,
    )
    assert_eq(r_scalar, r_simd)
  }
}
