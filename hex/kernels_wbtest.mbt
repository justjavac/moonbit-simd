///|
/// Independent spec nibble for white-box table checks.
fn wb_spec_nibble(code : Int32) -> Int32 {
  if code >= 48 && code <= 57 {
    code - 48
  } else if code >= 97 && code <= 102 {
    code - 97 + 10
  } else if code >= 65 && code <= 70 {
    code - 65 + 10
  } else {
    255
  }
}

///|
test "scalar tables and parse_hex_byte cover all 256 byte values" {
  for c in 0..<256 {
    let b = c.to_byte()
    let expected = wb_spec_nibble(c)
    assert_eq(parse_hex_byte(b).to_int(), expected)
    assert_eq(unhex_table.unsafe_get(c).to_int(), expected)
    let alpha_l : Bytes = lower_digits
    let alpha_u : Bytes = upper_digits
    let true_hi = alpha_l[(c >> 4) & 15].to_int()
    let true_lo = alpha_l[c & 15].to_int()
    let pl = lower_pairs.unsafe_get(c).to_int()
    assert_eq(pl & 0xff, true_hi)
    assert_eq((pl >> 8) & 0xff, true_lo)
    let pu = upper_pairs.unsafe_get(c).to_int()
    assert_eq(pu & 0xff, alpha_u[(c >> 4) & 15].to_int())
    assert_eq((pu >> 8) & 0xff, alpha_u[c & 15].to_int())
    let wl = lower_utf16_words.unsafe_get(c)
    assert_eq(wl & 0xffU, alpha_l[(c >> 4) & 15].to_uint())
    assert_eq((wl >> 8) & 0xffU, 0U)
    assert_eq((wl >> 16) & 0xffU, alpha_l[c & 15].to_uint())
    assert_eq((wl >> 24) & 0xffU, 0U)
    let wu = upper_utf16_words.unsafe_get(c)
    assert_eq(wu & 0xffU, alpha_u[(c >> 4) & 15].to_uint())
    assert_eq((wu >> 8) & 0xffU, 0U)
    assert_eq((wu >> 16) & 0xffU, alpha_u[c & 15].to_uint())
    assert_eq((wu >> 24) & 0xffU, 0U)
  }
}

///|
test "encode range kernels write exact subranges without touching guards" {
  let source = Bytes::makei(80, i => ((i * 29) ^ 0x5a).to_byte())
  for uppercase in [false, true] {
    let pairs = if uppercase { upper_pairs } else { lower_pairs }
    let words = if uppercase { upper_utf16_words } else { lower_utf16_words }
    let alphabet = if uppercase { upper_digits } else { lower_digits }
    for start in [0, 3, 17] {
      for length in [0, 1, 2, 15, 16, 17, 33] {
        let out_b = FixedArray::make(128, b'\xee')
        let dst = 7
        encode_bytes_range(pairs, source, start, length, out_b, dst)
        for i in 0..<dst {
          assert_eq(out_b[i], b'\xee')
        }
        for k in 0..<length {
          let byte = source[start + k].to_int()
          assert_eq(out_b[dst + 2 * k], alphabet[byte >> 4])
          assert_eq(out_b[dst + 2 * k + 1], alphabet[byte & 15])
        }
        for i in (dst + 2 * length)..<128 {
          assert_eq(out_b[i], b'\xee')
        }
        let out_u = FixedArray::make(256, b'\xee')
        let dst_byte = 12
        encode_utf16_range(words, source, start, length, out_u, dst_byte)
        for i in 0..<dst_byte {
          assert_eq(out_u[i], b'\xee')
        }
        for k in 0..<length {
          let byte = source[start + k].to_int()
          assert_eq(out_u[dst_byte + 4 * k], alphabet[byte >> 4])
          assert_eq(out_u[dst_byte + 4 * k + 1], b'\x00')
          assert_eq(out_u[dst_byte + 4 * k + 2], alphabet[byte & 15])
          assert_eq(out_u[dst_byte + 4 * k + 3], b'\x00')
        }
        for i in (dst_byte + 4 * length)..<256 {
          assert_eq(out_u[i], b'\xee')
        }
      }
    }
  }
}

///|
test "scalar helpers branch coverage on empty ranges and invalid positions" {
  assert_true(all_hex_range(b"", 0, 0))
  assert_true(all_hex_range(b"0123456789abcdefABCDEF", 0, 22))
  assert_true(!all_hex_range(b"0123g678", 0, 8))
  assert_true(!all_hex_range(b"01234567g", 7, 2))

  // find_first_invalid_or fallback returns start when no invalid byte exists.
  assert_eq(find_first_invalid_or(b"abcdef", 0, 6), 0)
  assert_eq(find_first_invalid_or(b"0123456789ab", 3, 10), 3)
  assert_eq(find_first_invalid_or(b"0123456g89ab", 0, 10), 7)
  assert_eq(find_first_invalid_or(b"0123456g89ab", 3, 10), 7)
  assert_eq(find_first_invalid_or(b"0123456g89ab", 2, 8), 7)
  assert_eq(find_first_invalid_or(b"xx0g00zz", 2, 8), 3)

  let text = b"00112233445566778899aabbccddeeff"
  let out = FixedArray::make(32, b'\x11')
  // Empty subrange [4, 4) writes nothing.
  decode_scalar_range(text, 4, 4, out, 5) catch {
    _ => fail("unexpected error on empty range")
  }
  for i in 0..<32 {
    assert_eq(out[i], b'\x11')
  }
  decode_scalar_range(text, 4, 20, out, 3) catch {
    _ => fail("unexpected error on valid subrange")
  }
  for k in 0..<8 {
    let hi = wb_spec_nibble(text[4 + 2 * k].to_int())
    let lo = wb_spec_nibble(text[5 + 2 * k].to_int())
    assert_eq(out[3 + k].to_int(), hi * 16 + lo)
  }
  // Direct scalar error branches in batch and tail.
  let dirty_batch = b"00x20000000000000000000000000000" // 'x' at index 2
  let out2 = FixedArray::make(32, b'\x22')
  try decode_scalar_range(dirty_batch, 0, dirty_batch.length(), out2, 0) catch {
    e => assert_eq(e, InvalidByte(offset=2, byte=b'x'))
  } noraise {
    _ => fail("expected batch InvalidByte")
  }
  let dirty_tail_hi = b"00112233445566778899aabbccddeegg" // 'g' at 30
  try
    decode_scalar_range(dirty_tail_hi, 0, dirty_tail_hi.length(), out2, 0)
  catch {
    e => assert_eq(e, InvalidByte(offset=30, byte=b'g'))
  } noraise {
    _ => fail("expected tail hi InvalidByte")
  }
  let dirty_tail_lo = b"00112233445566778899aabbccdde0e0"
  let arr = dirty_tail_lo.to_array()
  arr[29] = b'\x00'
  let dirty_lo_b = Bytes::from_array(arr)
  try decode_scalar_range(dirty_lo_b, 0, dirty_lo_b.length(), out2, 0) catch {
    e => assert_eq(e, InvalidByte(offset=29, byte=b'\x00'))
  } noraise {
    _ => fail("expected tail lo InvalidByte")
  }
}

///|
test "is_valid_scalar and all_hex_range parity combinations" {
  assert_true(!is_valid_scalar(b"a"))
  assert_true(is_valid_scalar(b""))
  assert_true(is_valid_scalar(b"Ab09fF"))
  assert_true(!is_valid_scalar(b"Ab0 9fF"))
  assert_true(!is_valid_scalar(b"Ab09fFg0"))
}

///|
#cfg(any(target="native", target="wasm"))
test "merge_nibbles16 and pack_two_nibbles match scalar nibble packing" {
  let raw_a = FixedArray::makei(16, i => i.to_byte()) // 0..15 nibble values
  let raw_b = FixedArray::makei(16, i => (15 - i).to_byte())
  let va = @simd.v128_load(raw_a, 0)
  let vb = @simd.v128_load(raw_b, 0)
  let packed = pack_two_nibbles(va, vb)
  let out = FixedArray::make(16, b'\x00')
  @simd.v128_store(out, 0, packed)
  for k in 0..<8 {
    assert_eq(out[k].to_int(), 2 * k * 16 + (2 * k + 1))
    assert_eq(out[8 + k].to_int(), (15 - 2 * k) * 16 + (14 - 2 * k))
  }
  let merged = merge_nibbles16(va)
  let mout = FixedArray::make(16, b'\x00')
  @simd.v128_store(mout, 0, merged)
  for k in 0..<8 {
    assert_eq(mout[2 * k].to_int(), 2 * k * 16 + (2 * k + 1))
    assert_eq(mout[2 * k + 1], b'\x00')
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "decode_vector_into direct offsets, guards, block tails, and error offsets" {
  for length in [0, 2, 14, 16, 18, 30, 32, 34, 46, 48, 60, 62, 64, 96, 130] {
    let bin = Bytes::makei(length / 2, i => ((i * 41) ^ 0xa7).to_byte())
    let hex = encode_bytes(bin, simd=false)
    let offset = 5
    let out = FixedArray::make(offset + length / 2 + 4, b'\x7b')
    decode_vector_into(hex, out, offset) catch {
      _ => fail("unexpected decode_vector_into failure on valid hex")
    }
    for i in 0..<offset {
      assert_eq(out[i], b'\x7b')
    }
    for i in 0..<(length / 2) {
      assert_eq(out[offset + i], bin[i])
    }
    for i in (offset + length / 2)..<(offset + length / 2 + 4) {
      assert_eq(out[i], b'\x7b')
    }

    // Inject one invalid byte at each region type: 32-block, 16-block, scalar tail.
    let bad_positions : Array[Int32] = []
    if length >= 32 {
      bad_positions.push(1)
      bad_positions.push(17)
      bad_positions.push(31)
    }
    if length - length / 32 * 32 >= 16 {
      let after_main = length / 32 * 32
      bad_positions.push(after_main + 3)
    }
    if length % 32 > 0 {
      let tail_start = length / 32 * 32 +
        (if length % 32 >= 16 { 16 } else { 0 })
      if tail_start < length {
        bad_positions.push(tail_start)
      }
    }
    for pos in bad_positions {
      let arr = hex.to_array()
      arr[pos] = 0x00
      let bad = Bytes::from_array(arr)
      try decode_vector_into(bad, out, offset) catch {
        e => assert_eq(e, InvalidByte(offset=pos, byte=b'\x00'))
      } noraise {
        _ => fail("expected InvalidByte from decode_vector_into at pos \{pos}")
      }
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "is_valid_vector direct stage-by-stage acceptance and rejection" {
  for length in [0, 16, 20, 32, 48, 64, 80, 84, 96, 112, 128, 144, 160] {
    let clean = Bytes::makei(length, i => {
      if i % 3 == 0 {
        b'5'
      } else if i % 3 == 1 {
        b'a'
      } else {
        b'F'
      }
    })
    assert_true(is_valid_vector(clean))
    // Test rejection at every 16-byte stage and in scalar tail.
    for pos in [0, 15, 16, 31, 32, 47, 48, 63, 64, 70, 79, 80, 95, 127] {
      if pos < length {
        let arr = clean.to_array()
        arr[pos] = 0x80
        let bad = Bytes::from_array(arr)
        assert_true(!is_valid_vector(bad))
      }
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "native and wasm vector encode direct range offsets leave guards intact" {
  for length in [0, 15, 16, 17, 31, 32, 33, 63, 64, 65, 130] {
    let source = Bytes::makei(length + 12, i => (i * 17 + length).to_byte())
    for uppercase in [false, true] {
      let out_b = FixedArray::make(2 * (length + 12) + 40, b'\x66')
      let dst = 9
      encode_bytes_vector_into(source, 3, length, out_b, dst, uppercase)
      let expected_b = encode_bytes(
        source[3:3 + length],
        uppercase~,
        simd=false,
      )
      for k in 0..<(2 * length) {
        assert_eq(out_b[dst + k], expected_b[k])
      }
      for i in 0..<dst {
        assert_eq(out_b[i], b'\x66')
      }
      for i in (dst + 2 * length)..<out_b.length() {
        assert_eq(out_b[i], b'\x66')
      }

      let out_u = FixedArray::make(4 * length + 40, b'\x66')
      encode_utf16_vector_into(source, 3, length, out_u, uppercase)
      let expected_u = encode(source[3:3 + length], uppercase~, simd=false)
      for k in 0..<(2 * length) {
        assert_eq(out_u[2 * k], expected_u[k].to_int().to_byte())
        assert_eq(out_u[2 * k + 1], b'\x00')
      }
      for i in (4 * length)..<out_u.length() {
        assert_eq(out_u[i], b'\x66')
      }
    }
  }
}

///|
#cfg(not(any(target="native", target="wasm")))
test "wasm-gc and js fast dispatch functions use scalar kernels with simd=true" {
  for n in [0, 1, 15, 16, 31, 32, 33, 64, 100] {
    let data = Bytes::makei(n + 3, i => (i * 19).to_byte())
    let view = data[2:2 + n]
    let ob1 = FixedArray::make(2 * n + 2, b'\x11')
    let ob2 = FixedArray::make(2 * n + 2, b'\x11')
    encode_bytes_fast(view, ob1, 1, false, true)
    encode_bytes_fast(view, ob2, 1, false, false)
    assert_eq(ob1, ob2)
    let ou1 = FixedArray::make(4 * n + 4, b'\x11')
    let ou2 = FixedArray::make(4 * n + 4, b'\x11')
    encode_utf16_fast(view, ou1, true, true)
    encode_utf16_fast(view, ou2, false, false)
    let hex_bytes = encode_bytes(view, uppercase=false)
    let db1 = FixedArray::make(n + 2, b'\x00')
    let db2 = FixedArray::make(n + 2, b'\x00')
    decode_fast(hex_bytes, db1, 0, true) catch {
      _ => fail("unexpected decode failure")
    }
    decode_fast(hex_bytes, db2, 1, false) catch {
      _ => fail("unexpected decode failure")
    }
    for i in 0..<n {
      assert_eq(db1[i], view[i])
      assert_eq(db2[i + 1], view[i])
    }
    assert_true(is_valid_fast(hex_bytes, true))
    assert_true(is_valid_fast(hex_bytes, false))
    assert_true(!is_valid_fast(b"abc", true))
    assert_true(!is_valid_fast(b"0x", false))
  }
}
