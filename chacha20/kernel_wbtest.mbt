///|
/// Parses a compact ASCII hex string into owned `Bytes` for kernel tests.
fn hex_b(s : String) -> Bytes {
  let u = s.code_units()
  let out = FixedArray::make(u.length() / 2, b'\x00')
  for i in 0..<(u.length() / 2) {
    out[i] = ((hex_n(u[i * 2]) << 4) | hex_n(u[i * 2 + 1])).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Decodes one ASCII hex digit code unit.
fn hex_n(u : UInt16) -> Int32 {
  let v = u.to_int()
  if v >= 48 && v <= 57 {
    v - 48
  } else if v >= 97 && v <= 102 {
    v - 87
  } else {
    v - 55
  }
}

///|
/// Rotates a scalar reference word left by a constant nonzero amount.
fn ref_rotl(x : UInt32, n : Int32) -> UInt32 {
  (x << n) | (x >> (32 - n))
}

///|
/// Independent index-based ChaCha20 quarter round from RFC 8439 section 2.1.
fn ref_qr(
  s : FixedArray[UInt32],
  a : Int32,
  b : Int32,
  c : Int32,
  d : Int32,
) -> Unit {
  s[a] = s[a] + s[b]
  s[d] = ref_rotl(s[d] ^ s[a], 16)
  s[c] = s[c] + s[d]
  s[b] = ref_rotl(s[b] ^ s[c], 12)
  s[a] = s[a] + s[b]
  s[d] = ref_rotl(s[d] ^ s[a], 8)
  s[c] = s[c] + s[d]
  s[b] = ref_rotl(s[b] ^ s[c], 7)
}

///|
/// Independent textbook ChaCha20 block function returning 64 bytes.
fn ref_block(key : BytesView, counter : UInt32, nonce : BytesView) -> Bytes {
  let st = FixedArray::make(16, 0U)
  st[0] = 0x61707865U
  st[1] = 0x3320646eU
  st[2] = 0x79622d32U
  st[3] = 0x6b206574U
  for i in 0..<8 {
    st[4 + i] = key[i * 4].to_uint() |
      (key[i * 4 + 1].to_uint() << 8) |
      (key[i * 4 + 2].to_uint() << 16) |
      (key[i * 4 + 3].to_uint() << 24)
  }
  st[12] = counter
  for i in 0..<3 {
    st[13 + i] = nonce[i * 4].to_uint() |
      (nonce[i * 4 + 1].to_uint() << 8) |
      (nonce[i * 4 + 2].to_uint() << 16) |
      (nonce[i * 4 + 3].to_uint() << 24)
  }
  let w = FixedArray::make(16, 0U)
  for i in 0..<16 {
    w[i] = st[i]
  }
  for _ in 0..<10 {
    ref_qr(w, 0, 4, 8, 12)
    ref_qr(w, 1, 5, 9, 13)
    ref_qr(w, 2, 6, 10, 14)
    ref_qr(w, 3, 7, 11, 15)
    ref_qr(w, 0, 5, 10, 15)
    ref_qr(w, 1, 6, 11, 12)
    ref_qr(w, 2, 7, 8, 13)
    ref_qr(w, 3, 4, 9, 14)
  }
  let out = FixedArray::make(64, b'\x00')
  for i in 0..<16 {
    let v = w[i] + st[i]
    out[i * 4] = (v & 0xFFU).to_byte()
    out[i * 4 + 1] = ((v >> 8) & 0xFFU).to_byte()
    out[i * 4 + 2] = ((v >> 16) & 0xFFU).to_byte()
    out[i * 4 + 3] = ((v >> 24) & 0xFFU).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Independent multi-block keystream reference for block-aligned `counter`.
fn ref_xor(
  key : BytesView,
  nonce : BytesView,
  counter : UInt32,
  data : BytesView,
) -> Bytes {
  let out = FixedArray::make(data.length(), b'\x00')
  let mut ctr = counter.to_uint64()
  let mut at = 0
  while at < data.length() {
    let ks = ref_block(key, ctr.to_uint(), nonce)
    let end = at + (data.length() - at).min(64)
    for i in at..<end {
      out[i] = data[i] ^ ks[i - at]
    }
    at += 64
    ctr += 1UL
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Official RFC 8439 section 2.3.2 and Appendix A.1 block vectors.
let wb_blocks : Array[(Bytes, Bytes, UInt32, Bytes)] = [
  (
    hex_b("000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f"),
    hex_b("000000090000004a00000000"),
    1U,
    hex_b(
      "10f1e7e4d13b5915500fdd1fa32071c4c7d1f4c733c068030422aa9ac3d46c4ed2826446079faa0914c2d705d98b02a2b5129cd1de164eb9cbd083e8a2503c4e",
    ),
  ),
  (
    hex_b("0000000000000000000000000000000000000000000000000000000000000000"),
    hex_b("000000000000000000000000"),
    0U,
    hex_b(
      "76b8e0ada0f13d90405d6ae55386bd28bdd219b8a08ded1aa836efcc8b770dc7da41597c5157488d7724e03fb8d84a376a43b8f41518a11cc387b669b2ee6586",
    ),
  ),
  (
    hex_b("0000000000000000000000000000000000000000000000000000000000000000"),
    hex_b("000000000000000000000000"),
    1U,
    hex_b(
      "9f07e7be5551387a98ba977c732d080dcb0f29a048e3656912c6533e32ee7aed29b721769ce64e43d57133b074d839d531ed1f28510afb45ace10a1f4b794d6f",
    ),
  ),
  (
    hex_b("0000000000000000000000000000000000000000000000000000000000000001"),
    hex_b("000000000000000000000000"),
    1U,
    hex_b(
      "3aeb5224ecf849929b9d828db1ced4dd832025e8018b8160b82284f3c949aa5a8eca00bbb4a73bdad192b5c42f73f2fd4e273644c8b36125a64addeb006c13a0",
    ),
  ),
  (
    hex_b("00ff000000000000000000000000000000000000000000000000000000000000"),
    hex_b("000000000000000000000000"),
    2U,
    hex_b(
      "72d54dfbf12ec44b362692df94137f328fea8da73990265ec1bbbea1ae9af0ca13b25aa26cb4a648cb9b9d1be65b2c0924a66c54d545ec1b7374f4872e99f096",
    ),
  ),
  (
    hex_b("0000000000000000000000000000000000000000000000000000000000000000"),
    hex_b("000000000000000000000002"),
    0U,
    hex_b(
      "c2c64d378cd536374ae204b9ef933fcd1a8b2288b3dfa49672ab765b54ee27c78a970e0e955c14f3a88e741b97c286f75f8fc299e8148362fa198a39531bed6d",
    ),
  ),
]

///|
test "quarter-round helpers and reference match RFC 2.1.1 and 2.2.1" {
  // RFC 8439 section 2.1.1 quarter-round vector on index 0,1,2,3 of a scratch state.
  let s : FixedArray[UInt32] = [
    0x11111111U, 0x01020304U, 0x9b8d6f43U, 0x01234567U,
  ]
  ref_qr(s, 0, 1, 2, 3)
  assert_eq(s[0], 0xea2a92f4U)
  assert_eq(s[1], 0xcb1cf8ceU)
  assert_eq(s[2], 0x4581472eU)
  assert_eq(s[3], 0x5881c4bbU)
  // RFC 8439 section 2.2.1 QUARTERROUND(2, 7, 8, 13) on a full 16-word state.
  let full : FixedArray[UInt32] = [
    0x879531e0U, 0xc5ecf37dU, 0x516461b1U, 0xc9a62f8aU, 0x44c20ef3U, 0x3390af7fU,
    0xd9fc690bU, 0x2a5f714cU, 0x53372767U, 0xb00a5631U, 0x974c541aU, 0x359e9963U,
    0x5c971061U, 0x3d631689U, 0x2098d9d6U, 0x91dbd320U,
  ]
  let expected : FixedArray[UInt32] = [
    0x879531e0U, 0xc5ecf37dU, 0xbdb886dcU, 0xc9a62f8aU, 0x44c20ef3U, 0x3390af7fU,
    0xd9fc690bU, 0xcfacafd2U, 0xe46bea80U, 0xb00a5631U, 0x974c541aU, 0x359e9963U,
    0x5c971061U, 0xccc07c79U, 0x2098d9d6U, 0x91dbd320U,
  ]
  ref_qr(full, 2, 7, 8, 13)
  for i in 0..<16 {
    assert_eq(full[i], expected[i])
  }
}

///|
test "official block hex vectors match independent reference" {
  for (key, nonce, ctr, expected) in wb_blocks {
    assert_eq(ref_block(key, ctr, nonce), expected)
  }
}

///|
test "scalar kernels match independent reference on official and random vectors" {
  let counters : Array[UInt32] = [
    0U, 1U, 2U, 42U, 0x7FFFFFFFU, 0x80000000U, 0xDEADBEEFU, 0xFFFFFFFEU, 0xFFFFFFFFU,
  ]
  for (key, nonce, off_ctr, expected) in wb_blocks {
    let c = try! Cipher::new(key)
    let (n0, n1, n2) = nonce_words(nonce)
    let out = FixedArray::make(80, b'\xA5')
    scalar_block_into(c, off_ctr, n0, n1, n2, out, 8)
    for j in 0..<64 {
      assert_eq(out[8 + j], expected[j])
    }
    // Check guards around written 64-byte window.
    for g in [0, 1, 2, 3, 4, 5, 6, 7, 72, 73, 74, 75, 76, 77, 78, 79] {
      assert_eq(out[g], b'\xA5')
    }
    let via_xor = scalar_xor(c, Bytes::make(64, b'\x00'), n0, n1, n2, off_ctr)
    assert_eq(via_xor, expected)
  }
  for ctr in counters {
    let key_arr = FixedArray::make(32, b'\x00')
    for i in 0..<32 {
      key_arr[i] = (ctr.to_byte().to_int() + i * 7).to_byte()
    }
    let nonce_arr = FixedArray::make(12, b'\x00')
    for i in 0..<12 {
      nonce_arr[i] = ((ctr >> 16).to_byte().to_int() + i * 13).to_byte()
    }
    let key = key_arr.unsafe_reinterpret_as_bytes()
    let nonce = nonce_arr.unsafe_reinterpret_as_bytes()
    let c = try! Cipher::new(key)
    let (n0, n1, n2) = nonce_words(nonce)
    assert_eq(n0.to_byte(), nonce[0])
    let out = FixedArray::make(64, b'\x00')
    scalar_block_into(c, ctr, n0, n1, n2, out, 0)
    assert_eq(out.unsafe_reinterpret_as_bytes(), ref_block(key, ctr, nonce))
  }
}

///|
test "check_counter_range boundaries including huge UInt64 lengths" {
  let counters : Array[UInt32] = [
    0U, 1U, 0x7FFFFFFFU, 0x80000000U, 0xFE000000U, 0xFFFFFF00U, 0xFFFFFFFEU, 0xFFFFFFFFU,
  ]
  let lengths : Array[Int32] = [
    0, 1, 63, 64, 65, 127, 128, 129, 4096, 0x7FFFFFBF, 0x7FFFFFC0, 0x7FFFFFFF,
  ]
  for length in lengths {
    for counter in counters {
      let blocks = (length.to_uint64() + 63UL) >> 6
      let should_pass = length == 0 ||
        counter.to_uint64() + blocks <= 0x100000000UL
      if should_pass {
        check_counter_range(length, counter)
      } else {
        let mut raised = false
        check_counter_range(length, counter) catch {
          CounterOverflow => raised = true
          _ => assert_true(false)
        }
        assert_true(raised)
      }
    }
  }
}

///|
test "scalar_xor and nonce_words across lengths, offsets, and counters" {
  let key = hex_b(
    "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f",
  )
  let c = try! Cipher::new(key)
  for
    length in [
      0, 1, 15, 16, 17, 31, 63, 64, 65, 127, 128, 129, 191, 192, 193, 255, 256, 257,
      511, 1023,
    ] {
    for off in [0, 1, 3, 7, 15] {
      let raw = Bytes::makei(length + off + 11, i => {
        ((i * 29 + 7) ^ (i >> 3)).to_byte()
      })
      let view = raw[off:off + length]
      for ctr in [0U, 1U, 0x12345678U, 0x80000000U] {
        let nraw = Bytes::makei(32, i => (0xC3 ^ (i * 5)).to_byte())
        let nonce = nraw[off:off + 12]
        let (n0, n1, n2) = nonce_words(nonce)
        assert_eq(
          n0,
          nonce[0].to_uint() |
          (nonce[1].to_uint() << 8) |
          (nonce[2].to_uint() << 16) |
          (nonce[3].to_uint() << 24),
        )
        let got = scalar_xor(c, view, n0, n1, n2, ctr)
        assert_eq(got, ref_xor(key, nonce, ctr, view))
        assert_eq(got, try! c.xor(view, nonce~, counter=ctr, simd=false))
      }
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
fn wb_check_vector_words_and_tails() -> Unit raise {
  let key = hex_b(
    "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f",
  )
  let nonce = hex_b("000000090000004a00000000")
  let c = try! Cipher::new(key)
  let (n0, n1, n2) = nonce_words(nonce)
  let words = FixedArray::make(16, 0U)
  for ctr in [0U, 1U, 0xFFFFFFFFU, 0xDEADBEEFU] {
    scalar_block_words(c, ctr, n0, n1, n2, words)
    for w in 0..<16 {
      let bs = ref_block(key, ctr, nonce)
      let from_bytes = bs[w * 4].to_uint() |
        (bs[w * 4 + 1].to_uint() << 8) |
        (bs[w * 4 + 2].to_uint() << 16) |
        (bs[w * 4 + 3].to_uint() << 24)
      assert_eq(words[w], from_bytes)
    }
  }
  // Tail helper with guard windows and every remainder 0..255.
  for start_at in [0, 64, 256] {
    for len in 0..<256 {
      let total = start_at + len
      let raw = Bytes::makei(total + 32, i => {
        ((i * 17 + 3) ^ (i >> 4)).to_byte()
      })
      let view = raw[3:total + 3]
      let out_buf = FixedArray::make(total + 32, b'\xA5')
      let base_ctr = 9U
      let tail_ctr = base_ctr + (start_at / 64).reinterpret_as_uint()
      xor_tail_into(c, view, n0, n1, n2, tail_ctr, start_at, out_buf)
      let expected = ref_xor(key, nonce, base_ctr, view)
      for i in 0..<start_at {
        assert_eq(out_buf[i], b'\xA5')
      }
      for i in start_at..<total {
        assert_eq(out_buf[i], expected[i])
      }
      for i in total..<(total + 32) {
        assert_eq(out_buf[i], b'\xA5')
      }
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "native/wasm scalar words and tail helper guards" {
  wb_check_vector_words_and_tails()
}

///|
#cfg(any(target="native", target="wasm"))
test "vector rotate helpers rotate all i32x4 lanes left" {
  let inputs : Array[UInt32] = [
    0U, 1U, 0x80000000U, 0xFFFFFFFFU, 0x12345678U, 0xDEADBEEFU, 0x55555555U, 0xAAAAAAAAU,
  ]
  for x in inputs {
    let v = @simd.i32x4_const(
      x,
      x ^ 0x01010101U,
      x + 0x11223344U,
      x ^ 0x80000000U,
    )
    let expected_inputs = [x, x ^ 0x01010101U, x + 0x11223344U, x ^ 0x80000000U]
    let r16 = vrotl16(v)
    let r12 = vrotl12(v)
    let r8 = vrotl8(v)
    let r7 = vrotl7(v)
    for lane in 0..<4 {
      let e = expected_inputs[lane]
      assert_eq(@simd.i32x4_extract_lane(r16, lane), ref_rotl(e, 16))
      assert_eq(@simd.i32x4_extract_lane(r12, lane), ref_rotl(e, 12))
      assert_eq(@simd.i32x4_extract_lane(r8, lane), ref_rotl(e, 8))
      assert_eq(@simd.i32x4_extract_lane(r7, lane), ref_rotl(e, 7))
    }
  }
}

///|
#cfg(target="native")
fn wb_check_native_lane_kernel() -> Unit raise {
  let key = hex_b(
    "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f",
  )
  let nonce = hex_b("000000090000004a00000000")
  let c = try! Cipher::new(key)
  let (n0, n1, n2) = nonce_words(nonce)
  for base_ctr in [0U, 1U, 42U, 0x7FFFFFFFU, 0x80000000U, 0xFFFFFFFCU] {
    for v_off in [0, 1, 3, 15] {
      // Unaligned BytesView with nonzero start_offset, plus data_at inside it.
      let storage = Bytes::makei(600, i => ((i * 31 + 11) ^ (i >> 2)).to_byte())
      let data = storage[5:600]
      let data_at = v_off
      let out_buf = FixedArray::make(400, b'\x5A')
      let out_at = 32
      simd_xor_4_extract(
        c, base_ctr, n0, n1, n2, data, data_at, out_buf, out_at,
      )
      // Guard bytes before and after the 256-byte output window.
      for i in 0..<out_at {
        assert_eq(out_buf[i], b'\x5A')
      }
      for i in (out_at + 256)..<400 {
        assert_eq(out_buf[i], b'\x5A')
      }
      // Each lane must be block base_ctr + lane, checked against ref_block.
      for b in 0..<4 {
        let expected_block = ref_block(
          key,
          base_ctr + b.reinterpret_as_uint(),
          nonce,
        )
        for j in 0..<64 {
          let got = out_buf[out_at + b * 64 + j]
          let exp = data[data_at + b * 64 + j] ^ expected_block[j]
          assert_eq(got, exp)
        }
      }
      // Compare against production scalar block bytes as well.
      for b in 0..<4 {
        let sb = FixedArray::make(64, b'\x00')
        scalar_block_into(
          c,
          base_ctr + b.reinterpret_as_uint(),
          n0,
          n1,
          n2,
          sb,
          0,
        )
        for j in 0..<64 {
          assert_eq(
            out_buf[out_at + b * 64 + j],
            sb[j] ^ data[data_at + b * 64 + j],
          )
        }
      }
      // All-zero plaintext yields pure keystream for the four lanes.
      let zeros = Bytes::make(300, b'\x00')
      let ks_buf = FixedArray::make(256, b'\x00')
      simd_xor_4_extract(c, base_ctr, n0, n1, n2, zeros, 0, ks_buf, 0)
      for b in 0..<4 {
        let e = ref_block(key, base_ctr + b.reinterpret_as_uint(), nonce)
        for j in 0..<64 {
          assert_eq(ks_buf[b * 64 + j], e[j])
        }
      }
    }
  }
}

///|
#cfg(target="native")
test "native lane-parallel vector block kernel matches scalar and reference" {
  wb_check_native_lane_kernel()
}

///|
#cfg(target="wasm")
fn wb_check_wasm_vector_kernels() -> Unit raise {
  let key = hex_b(
    "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f",
  )
  let nonce = hex_b("000000090000004a00000000")
  let c = try! Cipher::new(key)
  let (n0, n1, n2) = nonce_words(nonce)
  for base_ctr in [0U, 1U, 42U, 0xFFFFFFFCU] {
    let data = Bytes::makei(300, i => (i * 13 + 1).to_byte())
    for data_at in [0, 1, 7] {
      let out_buf = FixedArray::make(320, b'\x5A')
      let out_at = 16
      simd_xor_4_vecstore(
        c, base_ctr, n0, n1, n2, data, data_at, out_buf, out_at,
      )
      for i in 0..<out_at {
        assert_eq(out_buf[i], b'\x5A')
      }
      for i in (out_at + 256)..<320 {
        assert_eq(out_buf[i], b'\x5A')
      }
      for b in 0..<4 {
        let e = ref_block(key, base_ctr + b.reinterpret_as_uint(), nonce)
        for j in 0..<64 {
          assert_eq(
            out_buf[out_at + b * 64 + j],
            data[data_at + b * 64 + j] ^ e[j],
          )
        }
      }
    }
  }
  // Official RFC 2.3.2 single block through row-layout Wasm kernel.
  for (k, n, ctr, expected) in wb_blocks {
    let c2 = try! Cipher::new(k)
    let (a0, a1, a2) = nonce_words(n)
    let out = FixedArray::make(64, b'\x00')
    simd_block_row_wasm(c2, ctr, a0, a1, a2, out, 0)
    assert_eq(out.unsafe_reinterpret_as_bytes(), expected)
    assert_eq(c2.block(ctr, nonce=n, simd=true) catch { _ => b"" }, expected)
  }
}

///|
#cfg(target="wasm")
test "wasm vector kernels match scalar, reference, and official blocks" {
  wb_check_wasm_vector_kernels()
}
