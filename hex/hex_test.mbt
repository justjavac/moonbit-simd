///|
/// Converts ASCII string text to `Bytes` without deprecated `to_bytes`.
fn ascii_bytes(s : StringView) -> Bytes {
  Bytes::makei(s.length(), i => s[i].to_int().to_byte())
}

///|
/// Independent spec predicate: ASCII `0-9`, `a-f`, `A-F` only.
fn spec_is_hex(byte : Byte) -> Bool {
  let x = byte.to_int()
  (x >= 48 && x <= 57) || (x >= 97 && x <= 102) || (x >= 65 && x <= 70)
}

///|
/// Independent spec nibble value (`0..15`, or `-1` for non-hex).
fn spec_nibble(byte : Byte) -> Int32 {
  let x = byte.to_int()
  if x >= 48 && x <= 57 {
    x - 48
  } else if x >= 97 && x <= 102 {
    x - 97 + 10
  } else if x >= 65 && x <= 70 {
    x - 65 + 10
  } else {
    -1
  }
}

///|
/// Independent reference ASCII hex encoder producing `Bytes` via one formula
/// per output index.
fn ref_encode_bytes(data : BytesView, uppercase : Bool) -> Bytes {
  let alphabet : Bytes = if uppercase {
    b"0123456789ABCDEF"
  } else {
    b"0123456789abcdef"
  }
  let n = data.length()
  Bytes::makei(n * 2, i => {
    let b = data[i / 2].to_int()
    let nib = if i % 2 == 0 { b / 16 } else { b % 16 }
    alphabet[nib]
  })
}

///|
/// Independent reference hex `String` encoder built via `StringBuilder`.
fn ref_encode_string(data : BytesView, uppercase : Bool) -> String {
  let alphabet : Bytes = if uppercase {
    b"0123456789ABCDEF"
  } else {
    b"0123456789abcdef"
  }
  let sb = StringBuilder(capacity=data.length() * 2)
  for i in 0..<data.length() {
    let v = data[i].to_int()
    sb.write_char(alphabet[v >> 4].to_char())
    sb.write_char(alphabet[v & 15].to_char())
  }
  sb.to_string()
}

///|
/// Independent strict reference decoder: returns `Some` bytes only when length
/// is even and all characters are hex digits, else `None`.
fn ref_decode(text : BytesView) -> Bytes? {
  let n = text.length()
  if n % 2 != 0 {
    return None
  }
  for i in 0..<n {
    if !spec_is_hex(text[i]) {
      return None
    }
  }
  Some(
    Bytes::makei(n / 2, i => {
      let hi = spec_nibble(text[2 * i])
      let lo = spec_nibble(text[2 * i + 1])
      (hi * 16 + lo).to_byte()
    }),
  )
}

///|
/// Independent first invalid byte offset (spec scan), or `-1` when none.
fn ref_first_invalid(text : BytesView) -> Int32 {
  for i in 0..<text.length() {
    if !spec_is_hex(text[i]) {
      return i
    }
  }
  -1
}

///|
/// Checks `encode`, `encode_bytes`, `decode`, and `is_valid` against independent
/// references for both `simd=false` and `simd=true`.
fn check_all_apis_against_spec(data : BytesView) -> Unit raise {
  for uppercase in [false, true] {
    let expected_str = ref_encode_string(data, uppercase)
    let expected_bytes = ref_encode_bytes(data, uppercase)
    for simd in [false, true] {
      assert_eq(@hex.encode(data, uppercase~, simd~), expected_str)
      assert_eq(@hex.encode_bytes(data, uppercase~, simd~), expected_bytes)
      assert_eq(
        @hex.encode(data, uppercase~, simd~).length(),
        data.length() * 2,
      )
      assert_eq(
        @hex.encode_bytes(data, uppercase~, simd~).length(),
        data.length() * 2,
      )
    }
  }
  let expected_decode = ref_decode(data)
  for simd in [false, true] {
    assert_eq(@hex.is_valid(data, simd~), expected_decode is Some(_))
    try @hex.decode(data, simd~) catch {
      err => {
        assert_true(expected_decode is None)
        if data.length() % 2 != 0 {
          assert_eq(err, @hex.OddLength(length=data.length()))
        } else {
          let off = ref_first_invalid(data)
          assert_true(off >= 0)
          assert_eq(err, @hex.InvalidByte(offset=off, byte=data[off]))
        }
      }
    } noraise {
      actual => assert_eq(Some(actual), expected_decode)
    }
  }
}

///|
/// Deterministic `UInt64` xorshift PRNG for reproducible differential tests.
priv struct TestRng {
  mut state : UInt64
}

///|
/// Advances the PRNG state and returns the next 64-bit unsigned word.
fn TestRng::next_u64(self : TestRng) -> UInt64 {
  let mut x = self.state
  x = x ^ (x << 13)
  x = x ^ (x >> 7)
  x = x ^ (x << 17)
  self.state = x
  x
}

///|
/// Returns a random integer in `[0, bound)` for positive `bound`.
fn TestRng::below(self : TestRng, bound : Int32) -> Int32 {
  (self.next_u64() % bound.to_uint64()).to_int()
}

///|
/// Extracts a byte subview copy of `[start, start + length)` from `FixedArray`.
fn slice_copy(arr : FixedArray[Byte], start : Int32, length : Int32) -> Bytes {
  Bytes::makei(length, i => arr[start + i])
}

///|
test "RFC 4648 section 8 official hex vectors in both cases" {
  let vectors : Array[(Bytes, String)] = [
    (b"", ""),
    (b"f", "66"),
    (b"fo", "666f"),
    (b"foo", "666f6f"),
    (b"foob", "666f6f62"),
    (b"fooba", "666f6f6261"),
    (b"foobar", "666f6f626172"),
  ]
  for (raw, lower_hex) in vectors {
    assert_eq(@hex.encode(raw), lower_hex)
    assert_eq(@hex.encode(raw, simd=false), lower_hex)
    assert_eq(@hex.encode_bytes(raw), ascii_bytes(lower_hex))
    let upper_hex = ref_encode_string(raw, true)
    assert_eq(@hex.encode(raw, uppercase=true), upper_hex)
    assert_eq(@hex.encode(raw, uppercase=true, simd=false), upper_hex)
    assert_eq(@hex.encode_bytes(raw, uppercase=true), ascii_bytes(upper_hex))
    assert_eq(@hex.decode(ascii_bytes(lower_hex)), raw)
    assert_eq(@hex.decode(ascii_bytes(upper_hex)), raw)
    assert_eq(@hex.decode(ascii_bytes(upper_hex), simd=false), raw)
    assert_true(@hex.is_valid(ascii_bytes(lower_hex)))
    assert_true(@hex.is_valid(ascii_bytes(upper_hex)))
    assert_true(@hex.is_valid(ascii_bytes(upper_hex), simd=false))
    assert_eq(@core_hex.decode(lower_hex), raw)
    assert_eq(@hex.decode(ascii_bytes(lower_hex)), @core_hex.decode(lower_hex))
  }
}

///|
test "all 256 byte values encode and decode in both cases and mixed case" {
  let all = Bytes::makei(256, i => i.to_byte())
  assert_eq(@hex.encode(all), ref_encode_string(all, false))
  assert_eq(@hex.encode(all, uppercase=true), ref_encode_string(all, true))
  assert_eq(@hex.encode_bytes(all, uppercase=true), ref_encode_bytes(all, true))
  let lower = @hex.encode_bytes(all)
  let upper = @hex.encode_bytes(all, uppercase=true)
  assert_eq(@hex.decode(lower), all)
  assert_eq(@hex.decode(upper), all)
  assert_eq(@hex.decode(upper, simd=false), all)
  assert_eq(@hex.decode(lower, simd=false), all)
  let mixed = Bytes::makei(lower.length(), i => {
    if i % 3 == 0 {
      upper[i]
    } else {
      lower[i]
    }
  })
  assert_eq(@hex.decode(mixed), all)
  assert_eq(@hex.decode(mixed, simd=false), all)
  assert_true(@hex.is_valid(mixed))
  for v in 0..<256 {
    let one = Bytes::makei(1, _ => v.to_byte())
    let s_up = @hex.encode(one, uppercase=true)
    let s_lo = @hex.encode(one)
    assert_eq(@hex.decode(ascii_bytes(s_up[:])), one)
    assert_eq(@hex.decode(ascii_bytes(s_lo[:])), one)
    assert_eq(@hex.decode(@hex.encode_bytes(one, uppercase=true)), one)
  }
  assert_eq(@core_hex.encode(all), @hex.encode(all))
  assert_eq(@core_hex.encode(all[1:250]), @hex.encode(all[1:250]))
  let all_upper = @hex.encode(all, uppercase=true)
  assert_eq(@core_hex.decode(all_upper[:]), all)
}

///|
test "every byte value 0..255 classified identically to spec across vector positions" {
  let base = Bytes::makei(96, i => if i % 2 == 0 { b'9' } else { b'f' })
  for c in 0..<256 {
    let byte = c.to_byte()
    let valid_char = spec_is_hex(byte)
    for pos in 0..<96 {
      let backing = Bytes::makei(104, i => {
        if i >= 4 && i < 100 {
          base[i - 4]
        } else {
          0xff
        }
      })
      let arr = backing[4:100].to_array()
      arr[pos] = byte
      let text = Bytes::from_array(arr)
      assert_eq(@hex.is_valid(text, simd=true), valid_char)
      assert_eq(@hex.is_valid(text, simd=false), valid_char)
      if valid_char {
        assert_eq(@hex.decode(text, simd=true), ref_decode(text).unwrap())
      } else {
        for simd in [false, true] {
          try @hex.decode(text, simd~) catch {
            e => assert_eq(e, @hex.InvalidByte(offset=pos, byte~))
          } noraise {
            _ => fail("expected InvalidByte")
          }
        }
      }
    }
  }
}

///|
test "first invalid byte wins across blocks and lanes" {
  let pairs = [
    (50, 3),
    (45, 2),
    (10, 70),
    (33, 32),
    (0, 95),
    (95, 0),
    (64, 17),
    (63, 64),
    (15, 16),
    (47, 16),
    (63, 33),
    (127, 2),
  ]
  for (a, b) in pairs {
    let length = 128
    let arr = Bytes::makei(length, i => if i % 2 == 0 { b'7' } else { b'e' }).to_array()
    arr[a] = b'!'
    arr[b] = 0xff
    let text = Bytes::from_array(arr)
    let expected_off = if a < b { a } else { b }
    assert_true(!@hex.is_valid(text, simd=true))
    assert_true(!@hex.is_valid(text, simd=false))
    for simd in [false, true] {
      try @hex.decode(text, simd~) catch {
        e =>
          assert_eq(
            e,
            @hex.InvalidByte(offset=expected_off, byte=text[expected_off]),
          )
      } noraise {
        _ => fail("expected InvalidByte for multi-error input")
      }
    }
  }
}

///|
test "adjacent non-hex ASCII boundaries and odd lengths follow parity-first rule" {
  let boundary_bytes : Array[Byte] = [
    0x00, 0x2f, 0x3a, 0x40, 0x47, 0x5b, 0x60, 0x67, 0x7a, 0x7b, 0x7f, 0x80, 0xff,
    b' ', b'\n', b'\t', b':', b'/',
  ]
  for b in boundary_bytes {
    assert_true(!spec_is_hex(b))
    for length in [2, 16, 18, 30, 32, 34, 48, 62, 64, 66] {
      let clean = Bytes::makei(length, i => if i % 2 == 0 { b'a' } else { b'0' })
      for pos in [0, 1, length / 2, length - 2, length - 1] {
        let arr = clean.to_array()
        arr[pos] = b
        let text = Bytes::from_array(arr)
        check_all_apis_against_spec(text)
        for simd in [false, true] {
          try @hex.decode(text, simd~) catch {
            e => assert_eq(e, @hex.InvalidByte(offset=pos, byte=b))
          } noraise {
            _ => fail("expected invalid byte rejection")
          }
        }
      }
    }
  }
  // Odd length must raise OddLength even when byte 0 is invalid.
  for length in [1, 3, 15, 17, 31, 33, 65, 101] {
    let text = Bytes::makei(length, i => if i == 0 { 0xff } else { b'z' })
    check_all_apis_against_spec(text)
    for simd in [false, true] {
      try @hex.decode(text, simd~) catch {
        e => assert_eq(e, @hex.OddLength(length~))
      } noraise {
        _ => fail("expected OddLength before InvalidByte")
      }
    }
  }
}

///|
test "lengths 0..70 and vector boundaries with round trips and core cross-check" {
  let lengths : Array[Int32] = []
  for n in 0..<=70 {
    lengths.push(n)
  }
  for
    extra in [
      95, 96, 97, 127, 128, 129, 255, 256, 257, 511, 512, 513, 1023, 1024, 1025,
    ] {
    lengths.push(extra)
  }
  let rng = TestRng::{ state: 0x9e3779b97f4a7c15UL, }
  for n in lengths {
    let data = Bytes::makei(n, _ => rng.below(256).to_byte())
    check_all_apis_against_spec(data)
    let enc_lo = @hex.encode(data)
    let enc_up = @hex.encode(data, uppercase=true)
    assert_eq(@hex.decode(ascii_bytes(enc_lo[:])), data)
    assert_eq(@hex.decode(ascii_bytes(enc_up[:]), simd=false), data)
    assert_eq(
      @hex.decode(@hex.encode_bytes(data, uppercase=true), simd=true),
      data,
    )
    assert_eq(@core_hex.encode(data), enc_lo)
    assert_eq(@core_hex.decode(enc_up[:]), data)
  }
  for n in 0..<=70 {
    let valid_hex = Bytes::makei(n, i => {
      b"0123456789abcdefABCDEF"[(i * 7 + n) % 22]
    })
    check_all_apis_against_spec(valid_hex)
    let odd_dirty = Bytes::makei(n, i => {
      if i == 0 && n > 0 {
        0x00
      } else {
        valid_hex[i]
      }
    })
    check_all_apis_against_spec(odd_dirty)
  }
}

///|
test "empty input and zero-byte decode_into boundaries" {
  assert_eq(@hex.encode(b""), "")
  assert_eq(@hex.encode_bytes(b""), b"")
  assert_eq(@hex.decode(b""), b"")
  assert_eq(@hex.decode(b"", simd=false), b"")
  assert_true(@hex.is_valid(b""))
  assert_true(@hex.is_valid(b"", simd=false))
  assert_true(!@hex.is_valid(b"0"))
  let out = FixedArray::make(4, b'\x55')
  assert_eq(@hex.decode_into(b"", out), 0)
  assert_eq(@hex.decode_into(b"", out, offset=4), 0)
  assert_eq(@hex.decode_into(b"", out, offset=0, simd=false), 0)
  for b in out {
    assert_eq(b, b'\x55')
  }
  for bad_offset in [-1, 5, 2147483647] {
    try @hex.decode_into(b"", out, offset=bad_offset) catch {
      e =>
        assert_eq(
          e,
          @hex.InvalidBuffer(offset=bad_offset, required=0, length=4),
        )
    } noraise {
      _ => fail("expected InvalidBuffer for zero-byte invalid offset")
    }
  }
  try @hex.decode_into(b"", out, offset=-1, simd=false) catch {
    e => assert_eq(e, @hex.InvalidBuffer(offset=-1, required=0, length=4))
  } noraise {
    _ => fail("expected InvalidBuffer for offset=-1")
  }
}

///|
test "unaligned views at offsets 1..15 with guard bytes and view-relative error offsets" {
  for offset in 1..<=15 {
    for length in [0, 1, 2, 15, 16, 17, 31, 32, 33, 48, 64, 79, 128] {
      // Surround binary input with bytes that would produce invalid hex or
      // different hex output if the kernel read outside the view.
      let total = offset + length + 7
      let backing = Bytes::makei(total, i => {
        if i >= offset && i < offset + length {
          ((i * 73) ^ (length * 19)).to_byte()
        } else {
          0xff
        }
      })
      let view = backing[offset:offset + length]
      let fresh = Bytes::makei(length, i => backing[offset + i])
      assert_eq(@hex.encode(view), @hex.encode(fresh))
      assert_eq(@hex.encode_bytes(view), @hex.encode_bytes(fresh))
      assert_eq(
        @hex.encode(view, uppercase=true, simd=false),
        ref_encode_string(fresh, true),
      )
      // Guard bytes before and after the view are unchanged by encode calls.
      for i in 0..<offset {
        assert_eq(backing[i], 0xff)
      }
      for i in (offset + length)..<total {
        assert_eq(backing[i], 0xff)
      }

      // Hex text subview surrounded by non-hex guard bytes (`0xff` and `!`).
      let hex_backing = Bytes::makei(total * 2 + 5, i => {
        if i >= offset * 2 + 1 && i < offset * 2 + 1 + 2 * length {
          b"0123456789abcdefABCDEF"[(i * 11 + length) % 22]
        } else if i % 2 == 0 {
          0xff
        } else {
          b'!'
        }
      })
      let hstart = offset * 2 + 1
      let hview = hex_backing[hstart:hstart + 2 * length]
      let hfresh = Bytes::makei(2 * length, i => hex_backing[hstart + i])
      assert_eq(ref_decode(hview), Some(@hex.decode(hview)))
      assert_eq(@hex.decode(hview), @hex.decode(hfresh))
      assert_eq(@hex.decode(hview, simd=false), @hex.decode(hfresh))
      assert_true(@hex.is_valid(hview))
      assert_true(@hex.is_valid(hview, simd=false))
      // Invalid byte inside subview reports view-relative offset, not absolute
      // backing-buffer offset `hstart + rel`.
      let dirty_buf : FixedArray[Byte] = FixedArray::makei(2 * length + 4, i => {
        if i < 2 || i >= 2 * length + 2 {
          0xff
        } else {
          hview[i - 2]
        }
      })
      if length > 0 {
        dirty_buf[2 + length % (2 * length)] = b'x'
        let dbacking : Bytes = dirty_buf.unsafe_reinterpret_as_bytes()
        let dview = dbacking[2:2 + 2 * length]
        assert_true(!@hex.is_valid(dview))
        for simd in [false, true] {
          try @hex.decode(dview, simd~) catch {
            e => {
              let expected = ref_first_invalid(dview)
              assert_eq(
                e,
                @hex.InvalidByte(offset=expected, byte=dview[expected]),
              )
            }
          } noraise {
            _ => fail("expected InvalidByte in subview")
          }
        }
      }
    }
  }
  // Explicit check that InvalidByte.offset is relative to view start, not backing buffer.
  let storage = b"xx6y"
  let sub = storage[2:4] // view holds "6y"; 'y' is at view offset 1 (absolute 3)
  try @hex.decode(sub) catch {
    e => assert_eq(e, @hex.InvalidByte(offset=1, byte=b'y'))
  } noraise {
    _ => fail("expected InvalidByte in offset view")
  }
}

///|
test "decode_into capacity, offset, overflow safety, and prevalidation no-mutation" {
  let clean_hex = @hex.encode_bytes(b"0123456789abcdef"[:]) // 32 ASCII hex chars
  let expected_bin = @hex.decode(clean_hex)
  for out_len in [14, 15, 16, 17, 20] {
    for offset in [0, 1, 4] {
      let fits = offset >= 0 && offset <= out_len - 16
      for simd in [false, true] {
        let out2 = FixedArray::make(out_len, b'\x5a')
        if fits {
          assert_eq(@hex.decode_into(clean_hex, out2, offset~, simd~), 16)
          for i in 0..<offset {
            assert_eq(out2[i], b'\x5a')
          }
          assert_eq(slice_copy(out2, offset, 16), expected_bin)
          for i in (offset + 16)..<out_len {
            assert_eq(out2[i], b'\x5a')
          }
        } else {
          try @hex.decode_into(clean_hex, out2, offset~, simd~) catch {
            e =>
              assert_eq(
                e,
                @hex.InvalidBuffer(offset~, required=16, length=out_len),
              )
          } noraise {
            _ => fail("expected InvalidBuffer")
          }
          for b in out2 {
            assert_eq(b, b'\x5a')
          }
        }
        // Offset errors without modifying output:
        for bad_off in [-2147483647, -1, out_len + 1, 2147483647] {
          let bad_out = FixedArray::make(out_len, b'\x5a')
          try
            @hex.decode_into(clean_hex, bad_out, offset=bad_off, simd~)
          catch {
            e =>
              assert_eq(
                e,
                @hex.InvalidBuffer(offset=bad_off, required=16, length=out_len),
              )
          } noraise {
            _ => fail("expected InvalidBuffer for bad offset")
          }
          for b in bad_out {
            assert_eq(b, b'\x5a')
          }
        }
      }
    }
  }

  // Malformed inputs never mutate output, regardless of offset validity order.
  let dirty_cases : Array[(Bytes, @hex.HexError)] = [
    (b"abc", @hex.OddLength(length=3)),
    (b"6x6x", @hex.InvalidByte(offset=1, byte=b'x')),
    (b"0g", @hex.InvalidByte(offset=1, byte=b'g')),
    (b"\xff0", @hex.InvalidByte(offset=0, byte=0xff)),
  ]
  for (text, expected_err) in dirty_cases {
    for offset in [0, 2] {
      let out = FixedArray::make(16, b'\x7e')
      try @hex.decode_into(text, out, offset~) catch {
        e => assert_eq(e, expected_err)
      } noraise {
        _ => fail("expected error from dirty decode_into")
      }
      for b in out {
        assert_eq(b, b'\x7e')
      }
    }
  }
  // Odd length beats InvalidBuffer priority (documented parity-first).
  try @hex.decode_into(b"abc", FixedArray::make(0, 0), offset=-5) catch {
    e => assert_eq(e, @hex.OddLength(length=3))
  } noraise {
    _ => fail("expected OddLength priority over InvalidBuffer")
  }
  // Invalid content with valid capacity, in scalar, 16-block, and 64-batch ranges.
  for length in [2, 16, 32, 48, 64, 96, 130] {
    let good = @hex.encode_bytes(Bytes::makei(length / 2, i => i.to_byte()))
    for bad_pos in [0, 1, length / 2, length - 1] {
      let arr = good.to_array()
      arr[bad_pos] = 0x00
      let bad = Bytes::from_array(arr)
      for simd in [false, true] {
        let out = FixedArray::make(length / 2 + 8, b'\x3c')
        try @hex.decode_into(bad, out, offset=3, simd~) catch {
          e => assert_eq(e, @hex.InvalidByte(offset=bad_pos, byte=b'\x00'))
        } noraise {
          _ => fail("expected InvalidByte from prevalidation")
        }
        for b in out {
          assert_eq(b, b'\x3c')
        }
      }
    }
  }
}

///|
test "decode_into works across many lengths, offsets, and simd settings" {
  let rng = TestRng::{ state: 0x123456789abcdef1UL, }
  for trial in 0..<300 {
    let n = rng.below(200)
    let data = Bytes::makei(n, _ => rng.below(256).to_byte())
    let text = if trial % 2 == 0 {
      @hex.encode_bytes(data)
    } else {
      @hex.encode_bytes(data, uppercase=true)
    }
    let view_text = text[:]
    for simd in [false, true] {
      let out = FixedArray::make(n + 9, b'\xa5')
      let off = rng.below(8)
      let written = @hex.decode_into(view_text, out, offset=off, simd~)
      assert_eq(written, n)
      assert_eq(slice_copy(out, off, n), data)
      for i in 0..<off {
        assert_eq(out[i], b'\xa5')
      }
      for i in (off + n)..<(n + 9) {
        assert_eq(out[i], b'\xa5')
      }
    }
  }
}

///|
test "HexError Eq and Show formatting are exact" {
  let e1 = @hex.OddLength(length=7)
  let e2 = @hex.OddLength(length=7)
  let e3 = @hex.OddLength(length=8)
  assert_eq(e1, e2)
  assert_true(e1 != e3)
  assert_eq(
    e1.to_string(),
    "hex: odd input length 7; expected an even byte count",
  )
  let e4 = @hex.InvalidByte(offset=19, byte=0xff)
  assert_eq(e4.to_string(), "hex: invalid byte value 255 at view offset 19")
  let e5 = @hex.InvalidBuffer(offset=4, required=16, length=12)
  assert_eq(
    e5.to_string(),
    "hex: cannot write 16 decoded bytes at offset 4 into FixedArray of length 12",
  )
}

///|
test "raised Show strings match raised payloads" {
  try @hex.decode(b"123") catch {
    e => assert_eq(e.to_string(), @hex.OddLength(length=3).to_string())
  } noraise {
    _ => fail("expected OddLength")
  }
  try @hex.decode(b"zz") catch {
    e =>
      assert_eq(e.to_string(), "hex: invalid byte value 122 at view offset 0")
  } noraise {
    _ => fail("expected InvalidByte")
  }
}

///|
/// Copies a `BytesView` into a fresh owned `Bytes` value.
fn view_to_bytes(view : BytesView) -> Bytes {
  Bytes::makei(view.length(), i => view[i])
}

///|
test "randomized differential tests across thousands of binary inputs" {
  let rng = TestRng::{ state: 0xd1b54a32d192ed03UL, }
  for iter in 0..<3200 {
    let n = match iter % 8 {
      0 => rng.below(32)
      1 => rng.below(64)
      2 => rng.below(200)
      3 => 16 + rng.below(49)
      4 => 64 + rng.below(65)
      5 => 1024 + rng.below(1024)
      _ => rng.below(600)
    }
    let raw = Bytes::makei(n + 23, _ => rng.below(256).to_byte())
    let offset = rng.below(16)
    let data = raw[offset:offset + n]
    assert_eq(@hex.encode(data), ref_encode_string(data, false))
    assert_eq(@hex.encode(data, uppercase=true), ref_encode_string(data, true))
    assert_eq(@hex.encode(data, simd=false), ref_encode_string(data, false))
    assert_eq(
      @hex.encode_bytes(data, uppercase=true),
      ref_encode_bytes(data, true),
    )
    assert_eq(
      @hex.encode_bytes(data, simd=false),
      ref_encode_bytes(data, false),
    )
    assert_eq(@hex.encode(data), @core_hex.encode(data))
    assert_eq(@hex.decode(@hex.encode_bytes(data)), view_to_bytes(data))
    assert_eq(
      @hex.decode(@hex.encode_bytes(data, uppercase=true), simd=false),
      view_to_bytes(data),
    )
    assert_true(@hex.is_valid(@hex.encode_bytes(data)))
    if data.length() > 0 {
      assert_true(
        !@hex.is_valid(@hex.encode_bytes(data)[:data.length() * 2 - 1]),
      )
    }
    let out = FixedArray::make(n + 5, b'\x99')
    let off = rng.below(5)
    assert_eq(@hex.decode_into(@hex.encode_bytes(data), out, offset=off), n)
    assert_eq(slice_copy(out, off, n), view_to_bytes(data))
    for i in 0..<off {
      assert_eq(out[i], b'\x99')
    }
    for i in (off + n)..<(n + 5) {
      assert_eq(out[i], b'\x99')
    }
  }
}

///|
test "randomized malformed hex differential tests across thousands of mutations" {
  let rng = TestRng::{ state: 0x517cc1b727220a95UL, }
  for iter in 0..<3000 {
    let bin_len = rng.below(160)
    let bin = Bytes::makei(bin_len, _ => rng.below(256).to_byte())
    let mut hex_arr = @hex.encode_bytes(
      bin,
      uppercase=iter % 2 == 0,
      simd=iter % 3 != 0,
    ).to_array()
    let mode = iter % 6
    match mode {
      0 =>
        // One random non-hex byte at a random position.
        if hex_arr.length() > 0 {
          let pos = rng.below(hex_arr.length())
          let mut bad_byte = rng.below(256).to_byte()
          while spec_is_hex(bad_byte) {
            bad_byte = rng.below(256).to_byte()
          }
          hex_arr[pos] = bad_byte
        }
      1 =>
        // Append one hex char to make length odd.
        hex_arr.push(b'a')
      2 =>
        // Truncate one char to make length odd, and put garbage at index 0.
        if hex_arr.length() > 0 {
          hex_arr = hex_arr[:hex_arr.length() - 1].to_owned()
          hex_arr[0] = 0xff
        }
      3 =>
        // Two non-hex mutations in different vector blocks.
        if hex_arr.length() >= 2 {
          let p1 = rng.below(hex_arr.length())
          let mut p2 = rng.below(hex_arr.length())
          if p2 == p1 {
            p2 = (p1 + 1) % hex_arr.length()
          }
          hex_arr[p1] = 0x00
          hex_arr[p2] = b'g'
        }
      4 =>
        // High bytes >= 0x80 in valid positions (never valid hex digits).
        if hex_arr.length() >= 4 {
          hex_arr[3] = (0x80 + rng.below(128)).to_byte()
          hex_arr[hex_arr.length() - 2] = 0x80
        }
      _ =>
        // Pure valid hex control case (still must succeed and round-trip).
        ()
    }
    let backing_arr = hex_arr
    let raw_storage = Bytes::makei(backing_arr.length() + 7, i => {
      if i >= 3 && i < 3 + backing_arr.length() {
        backing_arr[i - 3]
      } else {
        0xff
      }
    })
    let view = raw_storage[3:3 + backing_arr.length()]
    check_all_apis_against_spec(view)
    if mode == 0 || mode == 1 || mode == 2 || mode == 3 || mode == 4 {
      let expected_valid = ref_decode(view) is Some(_)
      assert_eq(@hex.is_valid(view, simd=true), expected_valid)
      assert_eq(@hex.is_valid(view, simd=false), expected_valid)
      if !expected_valid {
        let sentinel_out = FixedArray::make(bin_len + 12, b'\x77')
        for simd in [false, true] {
          let copy = FixedArray::make(bin_len + 12, b'\x77')
          let ok = try {
            let _ = @hex.decode_into(view, copy, offset=2, simd~)
            true
          } catch {
            _ => false
          }
          assert_true(!ok)
          assert_eq(copy, sentinel_out)
        }
      }
    }
  }
}

///|
/// Independent spec oracle for `decode_into` error results.
fn oracle_hex_error(view : BytesView) -> @hex.HexError? {
  if view.length() % 2 != 0 {
    return Some(@hex.OddLength(length=view.length()))
  }
  for i in 0..<view.length() {
    let b = view[i]
    let ok = (b >= b'0' && b <= b'9') ||
      (b >= b'a' && b <= b'f') ||
      (b >= b'A' && b <= b'F')
    if !ok {
      return Some(@hex.InvalidByte(offset=i, byte=b))
    }
  }
  None
}

///|
/// Checks `decode_into` exact return/error, zero mutation on error, and tight buffer bounds.
fn check_decode_into_case(view : BytesView, out_off : Int32) -> Unit raise {
  for simd in [false, true] {
    let exact_len = out_off + view.length() / 2
    let out = FixedArray::make(exact_len + 3, b'\x77')
    let got : @hex.HexError? = try {
      let n = @hex.decode_into(view, out, offset=out_off, simd~)
      assert_eq(n, view.length() / 2)
      None
    } catch {
      @hex.OddLength(length~) => Some(@hex.OddLength(length~))
      @hex.InvalidByte(offset~, byte~) => Some(@hex.InvalidByte(offset~, byte~))
      _ => fail("unexpected HexError variant")
    }
    assert_eq(got, oracle_hex_error(view))
    for g in 0..<out_off {
      assert_eq(out[g], b'\x77')
    }
    for g in (out_off + view.length() / 2)..<(exact_len + 3) {
      assert_eq(out[g], b'\x77')
    }
    if got is None {
      let expected = @hex.decode(view, simd=false)
      for i in 0..<(view.length() / 2) {
        assert_eq(out[out_off + i], expected[i])
      }
    } else {
      for i in out_off..<(out_off + view.length() / 2) {
        assert_eq(out[i], b'\x77')
      }
    }
  }
}

///|
test "decode_into exact subview errors, offsets, and error atomicity" {
  for view_start in [1, 2, 3, 7, 15, 16, 17] {
    for hex_len in [0, 2, 16, 30, 32, 34, 48, 64, 96, 128, 130] {
      let hex_alphabet = b"0123456789abcdefABCDEF"
      let storage = Bytes::makei(hex_len + view_start + 4, i => {
        if i < view_start || i >= view_start + hex_len {
          0xff
        } else {
          hex_alphabet[(i - view_start) % hex_alphabet.length()]
        }
      })
      let view = storage[view_start:view_start + hex_len]
      for out_off in [0, 1, 3, 5] {
        check_decode_into_case(view, out_off)
      }
      for bad_pos in [0, 1, 15, 16, 31, 32, hex_len - 1] {
        if hex_len >= 2 && bad_pos >= 0 && bad_pos < hex_len {
          let bad_val : Byte = match bad_pos % 7 {
            0 => 0x00
            1 => 0x2f
            2 => 0x3a
            3 => 0x47
            4 => 0x67
            5 => 0x80
            _ => 0xff
          }
          let mutable = storage.to_array()
          mutable[view_start + bad_pos] = bad_val
          let fixed : FixedArray[Byte] = FixedArray::from_array(mutable)
          let dirty_backing : Bytes = fixed.unsafe_reinterpret_as_bytes()
          let dirty_view = dirty_backing[view_start:view_start + hex_len]
          check_decode_into_case(dirty_view, 2)
        }
      }
    }
  }
  for n in [1, 3, 17, 33, 129] {
    let storage = Bytes::make(n + 6, b'0')
    let view = storage[3:3 + n]
    check_decode_into_case(view, 4)
  }
  let mut state : UInt64 = 0x9E3779B97F4A7C15UL
  for round in 0..<3000 {
    state = state * 6364136223846793005UL + 1442695040888963407UL
    let n = ((state >> 33).to_int() % 150).abs()
    let start = 1 + round % 19
    let backing = Bytes::makei(n + start + 5, i => {
      if i < start || i >= start + n {
        0xfe
      } else {
        let b = (i * 73 + round * 29) & 0xff
        if b % 5 == 0 {
          0x2f
        } else if b % 7 == 0 {
          0xff
        } else {
          b'0' + (b % 10).to_byte()
        }
      }
    })
    let view = backing[start:start + n]
    let out_off = round % 5
    check_decode_into_case(view, out_off)
  }
}
