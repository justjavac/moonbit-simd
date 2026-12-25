///|
/// Deterministic xorshift32 step for black-box tests.
fn sn_next_u32(s : UInt32) -> UInt32 {
  let mut x = s
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  x
}

///|
/// Outcome of a non-raising `decompress` call for black-box error checks.
#derive(Eq, Debug)
priv enum SnOutcome {
  SnOk(Bytes)
  SnErr(@snappy.SnappyError)
}

///|
/// Runs `@snappy.decompress` catching `SnappyError` into `SnOutcome`.
fn sn_catch(
  input : BytesView,
  max_output : Int32,
  expected_size : Int32,
  simd : Bool,
) -> SnOutcome {
  try @snappy.decompress(input, max_output~, expected_size~, simd~) catch {
    e => SnErr(e)
  } noraise {
    out => SnOk(out)
  }
}

///|
/// Places `data` into a fresh backing buffer at byte `view_offset` surrounded by
/// deterministic non-zero sentinel bytes.
fn sn_backing(data : Bytes, view_offset : Int32, tail_pad : Int32) -> Bytes {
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
/// Builds deterministic uncompressed test data of length `n` for pattern `kind`.
fn sn_corpus(n : Int32, kind : Int32, seed : UInt32) -> Bytes {
  let mut s = seed
  Bytes::makei(n, idx => {
    match kind % 6 {
      0 => {
        s = sn_next_u32(s)
        (s & 0xFFU).to_byte()
      }
      1 => b'\x00'
      2 => {
        let period = (s % 50U).reinterpret_as_int() + 1
        (idx % period * 17 % 256).to_byte()
      }
      3 => if idx % 2 == 0 { b'\xAA' } else { b'\x55' }
      4 => {
        let words = b"the quick brown fox jumps over the lazy dog and then into snappy "
        words[(idx + idx / 29) % words.length()]
      }
      _ =>
        if idx % 97 < 80 {
          ((idx * 5 + kind) & 0x7F).to_byte()
        } else {
          s = sn_next_u32(s)
          (s & 0xFFU).to_byte()
        }
    }
  })
}

///|
/// Decodes or fails with a recoverable `Failure` carrying `SnappyError` details.
fn sn_must(
  input : BytesView,
  max_output : Int32,
  expected_size : Int32,
  simd : Bool,
) -> Bytes raise Failure {
  try @snappy.decompress(input, max_output~, expected_size~, simd~) catch {
    e => fail("unexpected SnappyError: \{e.to_string()}")
  } noraise {
    out => out
  }
}

///|
test "compress_bound matches upstream MaxCompressedLength and never overflows" {
  assert_eq(@snappy.compress_bound(0), 32)
  assert_eq(@snappy.compress_bound(1), 33)
  assert_eq(@snappy.compress_bound(6), 39)
  assert_eq(@snappy.compress_bound(65536), 32 + 65536 + 65536 / 6)
  assert_eq(@snappy.compress_bound(-1), 0)
  assert_eq(@snappy.compress_bound(-1000000), 0)
  assert_eq(@snappy.compress_bound(1840700242), 2147483647)
  assert_eq(@snappy.compress_bound(1840700243), 0)
  assert_eq(@snappy.compress_bound(2147483647), 0)
  assert_eq(@snappy.compress_bound(2147483646), 0)
  for
    n in [
      0, 1, 2, 5, 6, 7, 59, 60, 61, 255, 256, 4096, 65535, 65536, 65537, 1048576,
    ] {
    assert_eq(@snappy.compress_bound(n), 32 + n + n / 6)
  }
  let mut prev = 32
  for n in 0..<=2000 {
    let b = @snappy.compress_bound(n)
    assert_true(b >= prev)
    assert_true(b == 32 + n + n / 6)
    prev = b
  }
}

///|
test "compress and decompress round-trip across lengths patterns and view offsets" {
  let lengths : Array[Int32] = []
  for n in 0..<=700 {
    lengths.push(n)
  }
  for
    n in [
      1023,
      1024,
      4095,
      4096,
      32767,
      32768,
      65535,
      65536,
      65537,
      65536 + 15,
      131071,
      131072,
      1048576,
    ] {
    lengths.push(n)
  }
  for idx in 0..<lengths.length() {
    let n = lengths[idx]
    for kind in 0..<6 {
      if n > 131072 && kind % 2 == 1 {
        continue
      }
      let orig = sn_corpus(
        n,
        kind,
        (idx * 7919 + kind * 131 + 17).reinterpret_as_uint(),
      )
      let offs = if n > 131072 { [0, 1, 7] } else { [0, 1, 2, 3, 7, 15] }
      for voff in offs {
        let backing = sn_backing(orig, voff, 19)
        let view = backing[voff:voff + n]
        assert_eq(view.length(), n)
        assert_eq(view.start_offset(), voff)
        let cs = @snappy.compress(view, simd=false)
        let cv = @snappy.compress(view, simd=true)
        if cs != cv {
          fail("simd compress diff n=\{n} kind=\{kind} voff=\{voff}")
        }
        assert_eq(@snappy.compress(view), cv)
        assert_true(cs.length() <= @snappy.compress_bound(n))
        for simd in [false, true] {
          let got = vec_must_decode(
            "rt n=\{n} kind=\{kind} voff=\{voff} simd=\{simd}",
            cs[:],
            n,
            n,
            simd,
          )
          if got != orig {
            fail("rt bytes diff n=\{n} kind=\{kind} voff=\{voff} simd=\{simd}")
          }
          if sn_must(cs[:], n + 64, -1, simd) != orig {
            fail("rt slack diff n=\{n} kind=\{kind} voff=\{voff} simd=\{simd}")
          }
          if sn_must(cs[:], n, -1, simd) != orig {
            fail("rt eq diff n=\{n} kind=\{kind} voff=\{voff} simd=\{simd}")
          }
        }
        // View remains unmodified after compress and decompress.
        assert_eq(view.to_owned(), orig)
      }
    }
  }
  assert_eq(@snappy.compress(b""), b"\x00")
  assert_eq(@snappy.compress(b""[:], simd=false), b"\x00")
  assert_eq(sn_must(b"\x00", 0, -1, true), b"")
  assert_eq(sn_must(b"\x00", 0, 0, true), b"")
  assert_eq(sn_must(b"\x00", 100, -1, true), b"")
}

///|
test "cross-fragment matches and multi-fragment streams decode cleanly" {
  // 64 KiB fragment boundaries crossed by periodic patterns and copy chains.
  for n in [65534, 65535, 65536, 65537, 65551, 131071, 131072, 131073, 196700] {
    for period in [1, 2, 3, 15, 16, 17, 63, 64, 251, 1024] {
      let orig = Bytes::makei(n, i => (i % period * 7 + period).to_byte())
      let c0 = @snappy.compress(orig[:], simd=false)
      let c1 = @snappy.compress(orig[:], simd=true)
      assert_eq(c0, c1)
      let d0 = try
        @snappy.decompress(c0[:], max_output=n, expected_size=n, simd=false)
      catch {
        e =>
          fail(
            "cross decompress simd=false n=\{n} p=\{period}: \{e.to_string()}",
          )
      } noraise {
        out => out
      }
      let d1 = try
        @snappy.decompress(c0[:], max_output=n, expected_size=n, simd=true)
      catch {
        e =>
          fail(
            "cross decompress simd=true n=\{n} p=\{period}: \{e.to_string()}",
          )
      } noraise {
        out => out
      }
      if d0 != orig || d1 != orig {
        fail("cross bytes mismatch n=\{n} p=\{period}")
      }
    }
  }
  // Cross-boundary backreference beyond 64 KiB: copy-4 with offset 65536 (> 65535)
  // and len 64 after a 65536-byte literal, proving no 64 KiB window limit on decode.
  let lit_len = 65536
  let total = lit_len + 64
  let stream = FixedArray::make(lit_len + 32, b'\x00')
  let mut v = total.reinterpret_as_uint()
  let mut p = 0
  while v >= 0x80U {
    stream[p] = ((v & 0x7FU) | 0x80U).to_byte()
    p += 1
    v = v >> 7
  }
  stream[p] = v.to_byte()
  p += 1
  // Literal length 65536 => n = 65535 = 0xFFFF, code 61 (tag 0xF4) + FF FF.
  stream[p] = 0xF4
  stream[p + 1] = 0xFF
  stream[p + 2] = 0xFF
  p += 3
  for i in 0..<lit_len {
    stream[p + i] = (i % 251).to_byte()
  }
  p += lit_len
  // copy-4 tag for len 64: 3 | (63 << 2) = 0xFF, LE offset 65536 = 0x00010000.
  stream[p] = (3 | (63 << 2)).to_byte()
  stream[p + 1] = 0x00
  stream[p + 2] = 0x00
  stream[p + 3] = 0x01
  stream[p + 4] = 0x00
  p += 5
  let exact_arr = FixedArray::make(p, b'\x00')
  for i in 0..<p {
    exact_arr[i] = stream[i]
  }
  let exact = exact_arr.unsafe_reinterpret_as_bytes()
  let exp_arr = FixedArray::make(total, b'\x00')
  for i in 0..<lit_len {
    exp_arr[i] = (i % 251).to_byte()
  }
  for i in 0..<64 {
    exp_arr[lit_len + i] = exp_arr[lit_len + i - 65536]
  }
  let expected = exp_arr.unsafe_reinterpret_as_bytes()
  assert_eq(sn_must(exact[:], total, total, false), expected)
  assert_eq(sn_must(exact[:], total, total, true), expected)
}

///|
test "hand-built format_description examples decode to exact bytes" {
  assert_eq(sn_must(b"\x07\x08xab\x01\x02", 7, -1, true), b"xababab")
  assert_eq(sn_must(b"\x01\x00a", 1, -1, true), b"a")
  assert_eq(sn_must(b"\x02\x00a\x02\x01\x00", 2, -1, true), b"aa")
  assert_eq(sn_must(b"\x04\x00a\x0a\x01\x00", 4, -1, true), b"aaaa")
  assert_eq(sn_must(b"\x05\x00a\x0f\x01\x00\x00\x00", 5, -1, true), b"aaaaa")
  // Copy-1 high offset bits: offset 2047 length 11 at produced 2047.
  let prefix = Bytes::makei(2047, i => (i % 256).to_byte())
  let buf = FixedArray::make(2047 + 16, b'\x00')
  // varint(2047 + 11 = 2058) = 0x8A 0x10 (10 + 16 * 128 = 2058)
  buf[0] = 0x8A
  buf[1] = 0x10
  // literal 2047 -> n = 2046 = 0x07FE -> code 61 (0xF4) + FE 07
  buf[2] = 0xF4
  buf[3] = 0xFE
  buf[4] = 0x07
  for i in 0..<2047 {
    buf[5 + i] = prefix[i]
  }
  let mut pos = 5 + 2047
  // copy-1 len 11 offset 2047: tag = 1 | (7 << 2) | ((2047 >> 8) << 5) = 1 | 28 | 0xE0 = 0xFD? 28+1+224 = 253 = 0xFD
  buf[pos] = 0xFD
  buf[pos + 1] = 0xFF
  pos += 2
  let exact = FixedArray::make(pos, b'\x00')
  for i in 0..<pos {
    exact[i] = buf[i]
  }
  let b = exact.unsafe_reinterpret_as_bytes()
  let out = sn_must(b[:], 2058, 2058, true)
  assert_eq(out[:2047], prefix[:])
  for i in 0..<11 {
    assert_eq(out[2047 + i], prefix[i])
  }
}

///|
test "decompress parameter checks and exact OutputOverflow precedence" {
  assert_eq(
    sn_catch(b"", -1, -1, false),
    SnErr(@snappy.OutputOverflow(limit=-1)),
  )
  assert_eq(
    sn_catch(b"", -5, -1, true),
    SnErr(@snappy.OutputOverflow(limit=-5)),
  )
  assert_eq(
    sn_catch(b"\x00", -1, -1, false),
    SnErr(@snappy.OutputOverflow(limit=-1)),
  )
  assert_eq(
    sn_catch(b"", 10, -2, false),
    SnErr(@snappy.OutputOverflow(limit=-2)),
  )
  assert_eq(
    sn_catch(b"\x00", 10, -100, true),
    SnErr(@snappy.OutputOverflow(limit=-100)),
  )
  assert_eq(sn_catch(b"", 5, 6, false), SnErr(@snappy.OutputOverflow(limit=5)))
  assert_eq(
    sn_catch(b"\x00", 5, 6, true),
    SnErr(@snappy.OutputOverflow(limit=5)),
  )
  assert_eq(sn_catch(b"\x00", 0, -1, false), SnOk(b""))
  assert_eq(sn_catch(b"\x00", 0, 0, true), SnOk(b""))
  assert_eq(
    sn_catch(b"\x00", 0, 1, true),
    SnErr(@snappy.OutputOverflow(limit=0)),
  )
  assert_eq(
    sn_catch(b"\x05\x00a", 4, -1, false),
    SnErr(@snappy.OutputOverflow(limit=4)),
  )
  assert_eq(
    sn_catch(b"\x05\x00a", 4, -1, true),
    SnErr(@snappy.OutputOverflow(limit=4)),
  )
  assert_eq(
    sn_catch(b"\xff\xff\xff\x7f", 100, -1, false),
    SnErr(@snappy.OutputOverflow(limit=100)),
  )
  // Parameter validation happens before reading input: invalid max_output on b"" raises OutputOverflow.
  assert_eq(
    sn_catch(b"", -1, -2, true),
    SnErr(@snappy.OutputOverflow(limit=-1)),
  )
  assert_eq(
    sn_catch(b"", -3, -2, true),
    SnErr(@snappy.OutputOverflow(limit=-3)),
  )
  // Step 1 max_output < 0 precedes step 2 expected_size < -1.
  assert_eq(
    sn_catch(b"", -10, -2, false),
    SnErr(@snappy.OutputOverflow(limit=-10)),
  )
}

///|
test "decompress LengthMismatch header rules and precedence with OutputOverflow" {
  let comp = @snappy.compress(b"aaaaa") // declares 5
  for simd in [false, true] {
    assert_eq(
      sn_catch(comp[:], 10, 6, simd),
      SnErr(@snappy.LengthMismatch(expected=6, actual=5)),
    )
    assert_eq(
      sn_catch(comp[:], 10, 3, simd),
      SnErr(@snappy.LengthMismatch(expected=3, actual=5)),
    )
    assert_eq(sn_catch(comp[:], 5, 5, simd), SnOk(b"aaaaa"))
    assert_eq(
      sn_catch(comp[:], 5, 3, simd),
      SnErr(@snappy.LengthMismatch(expected=3, actual=5)),
    )
    // declared (5) > max_output (4) wins over expected_size (3) mismatch.
    assert_eq(
      sn_catch(comp[:], 4, 3, simd),
      SnErr(@snappy.OutputOverflow(limit=4)),
    )
  }
  assert_eq(
    sn_catch(b"\x00", 10, 1, false),
    SnErr(@snappy.LengthMismatch(expected=1, actual=0)),
  )
  assert_eq(
    sn_catch(b"\x00", 10, 1, true),
    SnErr(@snappy.LengthMismatch(expected=1, actual=0)),
  )
  assert_eq(sn_catch(b"", 10, 5, false), SnErr(@snappy.Truncated(offset=0)))
}

///|
test "decompress exact Truncated and Corrupt variants and view-relative offsets" {
  let truncated_cases : Array[(Bytes, Int32)] = [
    (b"", 0),
    (b"\x80", 1),
    (b"\x80\x80", 2),
    (b"\x80\x80\x80\x80", 4),
    (b"\x05\xf0", 2),
    (b"\x05\xf4\x01", 3),
    (b"\x05\xf8\x01\x00", 4),
    (b"\x05\xfc\x01\x00\x00", 5),
    (b"\x03\x08ab", 4),
    (b"\x01\x08ab", 4),
    (b"\x05\x00a\x01", 4),
    (b"\x05\x00a\x02\x01", 5),
    (b"\x05\x00a\x0f\x01", 5),
    (b"\x05\x00a\x0f\x01\x00", 6),
    (b"\x05\x00a\x0f\x01\x00\x00", 7),
    (b"\x02\x00a", 3),
    (b"\x06\x00a\x01\x01", 5),
    (b"\x01\x00a\x00", 4), // trailing 0x00 tag with 0 literal bytes left -> Truncated
  ]
  for (stream, exp_off) in truncated_cases {
    assert_true(exp_off == stream.length())
    for simd in [false, true] {
      assert_eq(
        sn_catch(stream[:], 100000, -1, simd),
        SnErr(@snappy.Truncated(offset=exp_off)),
      )
      // View-relative offset check: prefix 5 sentinel bytes must not shift offset.
      let back = sn_backing(stream, 5, 3)
      assert_eq(
        sn_catch(back[5:5 + stream.length()], 100000, -1, simd),
        SnErr(@snappy.Truncated(offset=exp_off)),
      )
    }
  }

  let corrupt_cases : Array[(Bytes, Int32, Int32)] = [
    // (stream, max_output, expected Corrupt offset)
    (b"\x80\x80\x80\x80\x80\x01", 100, 0),
    (b"\xff\xff\xff\xff\x10", 0x7FFFFFFF, 0),
    (b"\xfb\xff\xff\xff\x7f", 0x7FFFFFFF, 0),
    (b"\xff\xff\x7f\x00a", 1 << 24, 0), // impossible expansion -> Corrupt(offset=0)
    (b"\x01", 100, 0), // declared 1 with 0 element bytes fails 22x pre-allocation guard
    (b"\x05\x0f\x01\x00\x00\x00", 100, 1), // copy-4 offset 1 with produced 0 -> Corrupt tag at 1
    (b"\x05\x12\x00\x00", 100, 1), // zero offset copy-2 tag at view byte 1
    (b"\x05\x00a\x01\x00", 100, 3), // zero offset copy-1 tag at view byte 3
    (b"\x05\x00a\x01\x02", 100, 3), // offset 2 > produced 1 -> tag at 3
    (b"\x05\x00a\x02\x00\x00", 100, 3),
    (b"\x05\x00a\x02\x02\x00", 100, 3),
    (b"\x05\x00a\x0f\x00\x00\x00\x00", 100, 3), // copy-4 zero offset
    (b"\x05\x00a\x0f\x00\x00\x00\x80", 100, 3), // copy-4 offset 2^31
    (b"\x05\x00a\x0f\xff\xff\xff\xff", 100, 3), // copy-4 offset 2^32-1
    (b"\x02\x08abcd", 100, 1), // literal len 3 > declared 2, input has 4 -> Corrupt tag at 1
    (b"\x05\x00a\x12\x01\x00", 100, 3), // copy-2 len 5 > remaining 4 -> Corrupt tag at 3
    (b"\x05\x00a\x13\x01\x00\x00\x00", 100, 3), // copy-4 len 5 > remaining 4 -> Corrupt tag at 3
    (b"\x01\x00a\x00b", 100, 3), // trailing complete extra literal -> Corrupt at tag_pos 3
  ]
  for (stream, limit, exp_off) in corrupt_cases {
    for simd in [false, true] {
      assert_eq(
        sn_catch(stream[:], limit, -1, simd),
        SnErr(@snappy.Corrupt(offset=exp_off)),
      )
      let back = sn_backing(stream, 7, 4)
      assert_eq(
        sn_catch(back[7:7 + stream.length()], limit, -1, simd),
        SnErr(@snappy.Corrupt(offset=exp_off)),
      )
    }
  }
  // Expansion bound precedence: small max_output beats impossible-expansion Corrupt.
  assert_eq(
    sn_catch(b"\xff\xff\x7f\x00a", 100, -1, false),
    SnErr(@snappy.OutputOverflow(limit=100)),
  )
  // Zero declared length with a complete non-empty literal has input available -> Corrupt not Truncated.
  assert_eq(
    sn_catch(b"\x00\x00a", 100, -1, true),
    SnErr(@snappy.Corrupt(offset=1)),
  )
}

///|
test "SnappyError Show to_string Eq Debug and non-aliasing results" {
  let e1 = @snappy.Truncated(offset=3)
  let e2 = @snappy.Truncated(offset=3)
  assert_eq(e1, e2)
  assert_true(e1 != @snappy.Corrupt(offset=3))
  assert_true(e1.to_string().contains("snappy"))
  assert_true(e1.to_string().contains("3"))
  assert_true(
    (@snappy.Corrupt(offset=1) : @snappy.SnappyError)
    .to_string()
    .contains("snappy"),
  )
  assert_true(
    (@snappy.OutputOverflow(limit=7) : @snappy.SnappyError)
    .to_string()
    .contains("7"),
  )
  assert_true(
    (@snappy.LengthMismatch(expected=5, actual=3) : @snappy.SnappyError)
    .to_string()
    .contains("5"),
  )

  let src = b"non-aliasing source buffer for snappy compression"
  let backing = sn_backing(src, 3, 4)
  let snapshot = backing
  let view = backing[3:3 + src.length()]
  let c = @snappy.compress(view)
  let d1 = sn_must(c[:], src.length(), -1, true)
  let d2 = sn_must(c[:], src.length(), -1, true)
  assert_eq(d1, src)
  assert_eq(d2, src)
  assert_eq(backing, snapshot)
  assert_true(c.length() > 0)
}

///|
test "fuzz 50000 random tag-biased byte arrays give identical outcomes across simd" {
  let mut s = 0xC0FFEE11U
  let tag_pool : Array[Byte] = [
    b'\x00', b'\x01', b'\x02', b'\x03', b'\x04', b'\x05', b'\x06', b'\x07', b'\x08',
    b'\x0C', b'\x0F', b'\x10', b'\x1F', b'\x3F', b'\x40', b'\x7F', b'\x80', b'\x81',
    b'\xFC', b'\xF0', b'\xF4', b'\xF8', b'\xFF',
  ]
  let limits = [0, 1, 4, 16, 64, 256, 4096]
  let expected_choices = [-1, -1, -1, -1, 0, 1, 8, 32]
  for iter in 0..<50000 {
    s = sn_next_u32(s)
    let n = (s % 81U).reinterpret_as_int()
    let arr = FixedArray::make(n, b'\x00')
    for i in 0..<n {
      s = sn_next_u32(s)
      if (s & 3U) == 0U {
        arr[i] = ((s >> 8) & 0xFFU).to_byte()
      } else {
        arr[i] = tag_pool[((s >> 8) & 31U).reinterpret_as_int() %
          tag_pool.length()]
      }
    }
    if n > 0 && (iter & 3) == 0 {
      // Bias preamble varint to a plausible small declared length.
      arr[0] = (iter * 13 % 70).to_byte()
    }
    let b = arr.unsafe_reinterpret_as_bytes()
    let limit = limits[iter % limits.length()]
    let exp = expected_choices[iter /
      limits.length() %
      expected_choices.length()]
    let r0 = sn_catch(b[:], limit, exp, false)
    let r1 = sn_catch(b[:], limit, exp, true)
    assert_eq(r0, r1)
    match r0 {
      SnOk(out) => {
        assert_true(out.length() <= limit)
        if exp >= 0 {
          assert_eq(out.length(), exp)
        }
      }
      SnErr(err) => assert_true(err.to_string().length() > 0)
    }
  }
}

///|
test "fuzz 5000 mutations of valid blocks give identical outcomes across simd" {
  let mut s = 0x12345678U
  let pool : Array[Bytes] = []
  for k in 0..<64 {
    let n = (k * 997 + 17) % 5000
    let orig = sn_corpus(n, k, k.reinterpret_as_uint() + 1U)
    pool.push(@snappy.compress(orig[:], simd=false))
  }
  for _iter in 0..<5000 {
    s = sn_next_u32(s)
    let base = pool[(s % 64U).reinterpret_as_int()]
    let mode = (s >> 8) % 5U
    let arr = FixedArray::make(base.length() + 4, b'\xFF')
    for i in 0..<base.length() {
      arr[i] = base[i]
    }
    let mut len = base.length()
    match mode {
      0 => {
        // Flip bits in 1..4 random bytes.
        let cnt = ((s >> 16) % 4U).reinterpret_as_int() + 1
        for _ in 0..<cnt {
          s = sn_next_u32(s)
          if len > 0 {
            let pos = (s % len.reinterpret_as_uint()).reinterpret_as_int()
            arr[pos] = (arr[pos].to_int() ^
            ((s >> 16) & 0xFF).reinterpret_as_int()).to_byte()
          }
        }
      }
      1 => {
        // Truncate.
        s = sn_next_u32(s)
        len = (s % (base.length().reinterpret_as_uint() + 1U)).reinterpret_as_int()
      }
      2 => {
        // Append 1..4 trailing bytes.
        s = sn_next_u32(s)
        let cnt = (s % 4U).reinterpret_as_int() + 1
        for j in 0..<cnt {
          arr[base.length() + j] = ((s >> (j * 8)) & 0xFFU).to_byte()
        }
        len += cnt
      }
      3 => {
        // Corrupt first varint byte or tag byte.
        arr[0] = (arr[0].to_int() | 0x80).to_byte()
        if len > 2 {
          arr[1] = (arr[1].to_int() ^ 0x03).to_byte()
        }
      }
      _ => {
        // Overwrite a small window with zeros or FF.
        let fill : Byte = if (s & 0x10000U) == 0U { b'\x00' } else { b'\xFF' }
        if len > 1 {
          let start = (s % (len.reinterpret_as_uint() - 1U)).reinterpret_as_int()
          let cnt = ((s >> 20) % 4U).reinterpret_as_int() + 1
          for j in 0..<cnt {
            if start + j < len {
              arr[start + j] = fill
            }
          }
        }
      }
    }
    let view_arr = FixedArray::make(len, b'\x00')
    for i in 0..<len {
      view_arr[i] = arr[i]
    }
    let b = view_arr.unsafe_reinterpret_as_bytes()
    let limit = 8192
    let r0 = sn_catch(b[:], limit, -1, false)
    let r1 = sn_catch(b[:], limit, -1, true)
    assert_eq(r0, r1)
    match r0 {
      SnOk(out) => assert_true(out.length() <= limit)
      SnErr(_) => ()
    }
  }
}

///|
test "decode inline copy paths cover offsets 1..24 and lengths 1..70 with sentinels" {
  for offset in 1..<=24 {
    let seed_len = offset.max(32)
    let seed = Bytes::makei(seed_len, i => (i * 31 + offset * 7).to_byte())
    for len in 1..<=70 {
      // Choose tag type copy-1 when 4 <= len <= 11 and offset < 2048, else copy-2 (len 1..=64), else split.
      let total = seed_len + len
      let comp = FixedArray::make(total + 64, b'\x00')
      let mut p = 0
      let mut v = total.reinterpret_as_uint()
      while v >= 0x80U {
        comp[p] = ((v & 0x7FU) | 0x80U).to_byte()
        p += 1
        v = v >> 7
      }
      comp[p] = v.to_byte()
      p += 1
      // literal seed_len
      let n1 = seed_len - 1
      if n1 < 60 {
        comp[p] = (n1 << 2).to_byte()
        p += 1
      } else {
        comp[p] = 60 << 2
        comp[p + 1] = n1.to_byte()
        p += 2
      }
      for i in 0..<seed_len {
        comp[p] = seed[i]
        p += 1
      }
      // copy of len bytes possibly split into 64-byte chunks with remainder >= 1 via copy-2 for len < 4
      let mut left = len
      while left > 0 {
        let step = if left >= 68 { 64 } else if left > 64 { 60 } else { left }
        let chunk = step
        left -= chunk
        if chunk >= 4 && chunk < 12 && offset < 2048 {
          comp[p] = (1 | ((chunk - 4) << 2) | (offset >> 8 << 5)).to_byte()
          comp[p + 1] = offset.to_byte()
          p += 2
        } else {
          comp[p] = (2 | ((chunk - 1) << 2)).to_byte()
          comp[p + 1] = (offset & 0xFF).to_byte()
          comp[p + 2] = (offset >> 8).to_byte()
          p += 3
        }
      }
      let exact = FixedArray::make(p, b'\x00')
      for i in 0..<p {
        exact[i] = comp[i]
      }
      let cb = exact.unsafe_reinterpret_as_bytes()
      // Build reference expected via byte-by-byte forward copy in local array
      let ref_arr = FixedArray::make(total, b'\x00')
      for i in 0..<seed_len {
        ref_arr[i] = seed[i]
      }
      for i in 0..<len {
        ref_arr[seed_len + i] = ref_arr[seed_len + i - offset]
      }
      let expected = ref_arr.unsafe_reinterpret_as_bytes()
      // Also run from unaligned view offset 3 to exercise ib + offsets in hoisted Bytes reads.
      let back = FixedArray::make(cb.length() + 6, b'\xC3')
      for i in 0..<cb.length() {
        back[3 + i] = cb[i]
      }
      let bb = back.unsafe_reinterpret_as_bytes()
      let view = bb[3:3 + cb.length()]
      for simd in [false, true] {
        let d = sn_must(view, total, total, simd)
        assert_eq(d, expected)
      }
    }
  }
}
