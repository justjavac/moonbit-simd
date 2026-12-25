///|
/// Concatenates two `Bytes` values into freshly allocated `Bytes`.
fn api_concat(a : Bytes, b : Bytes) -> Bytes {
  let out = FixedArray::make(a.length() + b.length(), b'\x00')
  if a.length() > 0 {
    out.blit_from_bytes(0, a, 0, a.length())
  }
  if b.length() > 0 {
    out.blit_from_bytes(a.length(), b, 0, b.length())
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Extracts `InflateError` from an `inf_catch` result, asserting failure occurred.
fn api_expect_err(res : InfOutcome) -> @inflate.InflateError {
  match res {
    InfOk(_) => abort("expected InflateError but call succeeded")
    InfErr(e) => e
  }
}

///|
test "public inflate known fixed stored and empty raw streams" {
  let fixed_hello = b"\xcb\x48\xcd\xc9\xc9\x57\x28\xcf\x2f\xca\x49\x01\x00"
  let stored_hello = b"\x01\x0b\x00\xf4\xff\x68\x65\x6c\x6c\x6f\x20\x77\x6f\x72\x6c\x64"
  assert_eq(
    try! @inflate.inflate(fixed_hello[:], max_output=32),
    b"hello world",
  )
  assert_eq(
    try! @inflate.inflate(
      fixed_hello[:],
      max_output=11,
      expected_size=11,
      simd=false,
    ),
    b"hello world",
  )
  assert_eq(
    try! @inflate.inflate(stored_hello[:], max_output=11),
    b"hello world",
  )
  assert_eq(
    try! @inflate.inflate(stored_hello[:], max_output=11, simd=false),
    b"hello world",
  )
  assert_eq(try! @inflate.inflate(b"\x03\x00"[:], max_output=0), b"")
  assert_eq(
    try! @inflate.inflate(b"\x03\x00"[:], max_output=0, simd=false),
    b"",
  )
  assert_eq(
    try! @inflate.inflate(b"\x01\x00\x00\xff\xff"[:], max_output=0),
    b"",
  )
  assert_eq(
    try! @inflate.inflate(
      b"\x4b\x4c\x4a\x06\x00"[:],
      max_output=3,
      expected_size=3,
    ),
    b"abc",
  )
}

///|
test "limit parameter validation exact fields and precedence before reading data" {
  assert_eq(
    api_expect_err(inf_catch(b"\x07"[:], -1, -1, true)),
    @inflate.OutputOverflow(limit=-1),
  )
  assert_eq(
    api_expect_err(inf_catch(b""[:], -42, -1, false)),
    @inflate.OutputOverflow(limit=-42),
  )
  // `max_output < 0` takes precedence over `expected_size < -1`.
  assert_eq(
    api_expect_err(inf_catch(b"\x07"[:], -3, -2, true)),
    @inflate.OutputOverflow(limit=-3),
  )
  assert_eq(
    api_expect_err(inf_catch(b"\x07"[:], 10, -2, true)),
    @inflate.OutputOverflow(limit=-2),
  )
  assert_eq(
    api_expect_err(inf_catch(b"\x07"[:], 10, 11, true)),
    @inflate.OutputOverflow(limit=10),
  )
  assert_eq(
    api_expect_err(inf_catch(b"\x07"[:], 0, 1, false)),
    @inflate.OutputOverflow(limit=0),
  )
  // Negative parameter limit must beat BTYPE=3 and Truncated even on tiny invalid inputs.
  assert_eq(
    api_expect_err(inf_catch(b"\x07"[:], -5, -1, true)),
    @inflate.OutputOverflow(limit=-5),
  )
  assert_eq(
    api_expect_err(inf_catch(b""[:], -5, -1, false)),
    @inflate.OutputOverflow(limit=-5),
  )
}

///|
test "output cap enforced during decode across all valid vectors and max_output zero" {
  let hello = b"\xcb\x48\xcd\xc9\xc9\x57\x28\xcf\x2f\xca\x49\x01\x00"
  assert_eq(
    api_expect_err(inf_catch(hello[:], 10, -1, true)),
    @inflate.OutputOverflow(limit=10),
  )
  assert_eq(
    api_expect_err(inf_catch(hello[:], 0, -1, false)),
    @inflate.OutputOverflow(limit=0),
  )
  // expected_size = 0 passes parameter check with max_output = 0, then decode overflows max_output.
  assert_eq(
    api_expect_err(inf_catch(hello[:], 0, 0, true)),
    @inflate.OutputOverflow(limit=0),
  )
  assert_eq(
    try! @inflate.inflate(hello[:], max_output=11, simd=true),
    b"hello world",
  )
  for v in vec_valid_cases {
    if v.2 >= 1 {
      for simd in [false, true] {
        assert_eq(
          inf_catch(vec_hex_bytes(v.0)[:], v.2 - 1, -1, simd),
          InfErr(@inflate.OutputOverflow(limit=v.2 - 1)),
        )
      }
    } else {
      let comp0 = vec_hex_bytes(v.0)
      assert_eq(inf_catch(comp0[:], 0, -1, true), InfOk(b""))
      assert_eq(inf_catch(comp0[:], 0, -1, false), InfOk(b""))
    }
  }
}

///|
test "expected_size mismatch raises LengthMismatch with exact expected and actual" {
  let hello = b"\xcb\x48\xcd\xc9\xc9\x57\x28\xcf\x2f\xca\x49\x01\x00"
  assert_eq(
    api_expect_err(inf_catch(hello[:], 32, 12, true)),
    @inflate.LengthMismatch(expected=12, actual=11),
  )
  assert_eq(
    api_expect_err(inf_catch(hello[:], 32, 10, false)),
    @inflate.LengthMismatch(expected=10, actual=11),
  )
  assert_eq(
    api_expect_err(inf_catch(b"\x03\x00"[:], 10, 3, true)),
    @inflate.LengthMismatch(expected=3, actual=0),
  )
  for v in vec_valid_cases {
    if v.2 <= 512 {
      let comp = vec_hex_bytes(v.0)
      assert_eq(
        api_expect_err(inf_catch(comp[:], v.2 + 16, v.2 + 1, true)),
        @inflate.LengthMismatch(expected=v.2 + 1, actual=v.2),
      )
      if v.2 >= 1 {
        assert_eq(
          api_expect_err(inf_catch(comp[:], v.2 + 16, v.2 - 1, false)),
          @inflate.LengthMismatch(expected=v.2 - 1, actual=v.2),
        )
      }
    }
  }
}

///|
test "trailing whole bytes after final block are ignored per documented policy" {
  let hello = b"\xcb\x48\xcd\xc9\xc9\x57\x28\xcf\x2f\xca\x49\x01\x00"
  // Concatenate hello fixed stream with trailing bytes including a 0x07 BTYPE=3 byte.
  let trailer = b"\x99\x88\x07\x00\xff"
  let combined = api_concat(hello, trailer)
  assert_eq(
    try! @inflate.inflate(combined[:], max_output=11, expected_size=11),
    b"hello world",
  )
  assert_eq(
    try! @inflate.inflate(
      combined[:],
      max_output=11,
      expected_size=11,
      simd=false,
    ),
    b"hello world",
  )
  // Unaligned subview containing stream + trailing bytes still decodes first final stream.
  let padded = vec_pad_backing(combined, 5, 4)
  let view = padded[5:padded.length() - 4]
  assert_eq(view.start_offset(), 5)
  assert_eq(
    try! @inflate.inflate(view, max_output=11, expected_size=11),
    b"hello world",
  )
  // A second complete raw stream appended after the first is also ignored as trailing data.
  let twice = api_concat(hello, hello)
  assert_eq(try! @inflate.inflate(twice[:], max_output=11), b"hello world")
}

///|
test "unaligned views at many offsets preserve canaries and never mutate input" {
  let offsets = [0, 1, 2, 3, 7, 15, 16, 31]
  for idx in 0..<vec_valid_cases.length() {
    if idx % 4 != 0 {
      continue
    }
    let v = vec_valid_cases[idx]
    let comp = vec_hex_bytes(v.0)
    let clen = comp.length()
    for off in offsets {
      let total = off + clen + 19
      let backing : FixedArray[Byte] = FixedArray::make(total, b'\xA5')
      for i in 0..<off {
        backing.unsafe_set(i, ((0x31 + i * 17) & 0xFF).to_byte())
      }
      if clen > 0 {
        backing.blit_from_bytes(off, comp, 0, clen)
      }
      let data = backing.unsafe_reinterpret_as_bytes()
      let view = data[off:off + clen]
      assert_eq(view.length(), clen)
      assert_eq(view.start_offset(), off)
      let out_s = try! @inflate.inflate(
        view,
        max_output=v.2,
        expected_size=v.2,
        simd=false,
      )
      let out_v = try! @inflate.inflate(
        view,
        max_output=v.2,
        expected_size=v.2,
        simd=true,
      )
      assert_eq(out_s.length(), v.2)
      assert_eq(out_v, out_s)
      assert_eq(vec_fnv1a32(out_s), v.3)
      // Verify input backing and both prefix/suffix canaries are byte-for-byte untouched.
      for i in 0..<off {
        assert_eq(backing.unsafe_get(i), ((0x31 + i * 17) & 0xFF).to_byte())
      }
      for i in 0..<clen {
        assert_eq(backing.unsafe_get(off + i), comp.unsafe_get(i))
      }
      for i in (off + clen)..<total {
        assert_eq(backing.unsafe_get(i), b'\xA5')
      }
    }
  }
}

///|
test "error offsets are view-relative on unaligned subviews and Error show works" {
  let btype3 = vec_pad_backing(b"\x07", 7, 5)
  let v1 = btype3[7:8]
  assert_eq(v1.start_offset(), 7)
  assert_eq(
    inf_catch(v1, 100, -1, true),
    InfErr(@inflate.InvalidBlockType(offset=0)),
  )
  let bad_stored = vec_pad_backing(b"\x01\x01\x00\x00\x00", 13, 8)
  let v2 = bad_stored[13:13 + 5]
  assert_eq(
    inf_catch(v2, 100, -1, false),
    InfErr(@inflate.InvalidBlockType(offset=1)),
  )
  let tr = vec_pad_backing(b"\xcb\x48\xcd\xc9", 15, 3)
  let v3 = tr[15:15 + 4]
  assert_eq(inf_catch(v3, 100, -1, true), InfErr(@inflate.Truncated(offset=4)))

  // Show and to_string work for every variant.
  let errs : Array[@inflate.InflateError] = [
    @inflate.OutputOverflow(limit=1),
    @inflate.LengthMismatch(expected=2, actual=3),
    @inflate.Truncated(offset=0),
    @inflate.InvalidBlockType(offset=1),
    @inflate.InvalidHuffman(offset=2),
    @inflate.InvalidDistance(offset=3),
  ]
  for e in errs {
    assert_true(e.to_string().length() > 10)
    assert_eq(e.to_string(), e.to_string())
  }
  assert_eq(
    @inflate.OutputOverflow(limit=5) == @inflate.OutputOverflow(limit=5),
    true,
  )
  assert_true(
    @inflate.OutputOverflow(limit=5) != @inflate.OutputOverflow(limit=6),
  )
}

///|
test "max_output=0 on diverse empty-block encodings and repeated independent calls" {
  // Empty stored final block and empty fixed final block verified by Python zlib.
  assert_eq(
    try! @inflate.inflate(
      b"\x03\x00"[:],
      max_output=0,
      expected_size=0,
      simd=true,
    ),
    b"",
  )
  assert_eq(
    try! @inflate.inflate(
      b"\x01\x00\x00\xff\xff"[:],
      max_output=0,
      expected_size=0,
    ),
    b"",
  )
  // Non-aliasing output buffers: physical_equal is false between separate calls.
  let hello = b"\xcb\x48\xcd\xc9\xc9\x57\x28\xcf\x2f\xca\x49\x01\x00"
  let a = try! @inflate.inflate(hello[:], max_output=11)
  let b = try! @inflate.inflate(hello[:], max_output=11)
  assert_eq(a, b)
  assert_true(!physical_equal(a, b))
}

///|
test "corrupted and random garbage inputs never trap and keep simd parity" {
  let bases : Array[Bytes] = []
  for i in 0..<30 {
    bases.push(vec_hex_bytes(vec_valid_cases[i * 5].0))
  }
  for v in vec_exotic_valid_cases {
    bases.push(vec_hex_bytes(v.0))
  }
  let mut s = 0x9E3779B9U
  let mut ok_count = 0
  let mut err_count = 0
  for trial in 0..<5000 {
    let base = bases[trial % bases.length()]
    let mut arr : FixedArray[Byte] = FixedArray::make(base.length(), b'\x00')
    if base.length() > 0 {
      arr.blit_from_bytes(0, base, 0, base.length())
    }
    if trial % 4 == 0 {
      // Random garbage with forced dynamic block header (BFINAL=1, BTYPE=2).
      let glen = trial % 48
      arr = FixedArray::make(glen, b'\x00')
      for i in 0..<glen {
        s = test_next_u32(s)
        arr.unsafe_set(i, (s & 0xFFU).to_byte())
      }
      if glen > 0 {
        arr.unsafe_set(
          0,
          ((arr.unsafe_get(0).to_uint() & 0xF8U) | 5U).to_byte(),
        )
      }
    } else if trial % 4 == 1 {
      // Random arbitrary garbage bytes.
      let glen = trial % 64
      arr = FixedArray::make(glen, b'\x00')
      for i in 0..<glen {
        s = test_next_u32(s)
        arr.unsafe_set(i, (s & 0xFFU).to_byte())
      }
    } else if base.length() > 0 {
      // Bit flips / byte corruptions in valid stream.
      s = test_next_u32(s)
      let flips = (s % 3U).reinterpret_as_int() + 1
      for _ in 0..<flips {
        s = test_next_u32(s)
        let pos = (s % base.length().reinterpret_as_uint()).reinterpret_as_int()
        s = test_next_u32(s)
        let mask = (s % 255U + 1U).to_byte()
        arr.unsafe_set(pos, arr.unsafe_get(pos) ^ mask)
      }
    }
    let data = arr.unsafe_reinterpret_as_bytes()
    let max_out = 8192
    let r_scalar = inf_catch(data[:], max_out, -1, false)
    let r_simd = inf_catch(data[:], max_out, -1, true)
    assert_eq(r_scalar, r_simd)
    match r_scalar {
      InfOk(out) => {
        assert_true(out.length() <= max_out)
        ok_count = ok_count + 1
      }
      InfErr(e) => {
        assert_true(e.to_string().length() > 0)
        err_count = err_count + 1
      }
    }
  }
  assert_true(ok_count + err_count == 5000)
  assert_true(err_count > 100)
}
