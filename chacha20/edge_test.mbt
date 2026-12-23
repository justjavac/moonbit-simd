///|
/// Converts ASCII hex into bytes for cross-path differential checks.
fn edge_hex(s : String) -> Bytes {
  let u = s.code_units()
  let out = FixedArray::make(u.length() / 2, b'\x00')
  for i in 0..<(u.length() / 2) {
    let hi = edge_digit(u[i * 2])
    let lo = edge_digit(u[i * 2 + 1])
    out[i] = ((hi << 4) | lo).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Decodes one ASCII hex code unit.
fn edge_digit(u : UInt16) -> Int32 {
  let v = u.to_int()
  if v >= 48 && v <= 57 {
    v - 48
  } else {
    v - 87
  }
}

///|
/// Asserts `Cipher::xor` raised `CounterOverflow`.
fn edge_expect_overflow(
  action : () -> Bytes raise @chacha20.ChaChaError,
) -> Unit raise {
  try action() catch {
    @chacha20.CounterOverflow => ()
    _ => fail("expected CounterOverflow, got another error")
  } noraise {
    _ => fail("expected CounterOverflow, call succeeded")
  }
}

///|
test "block and xor keystream paths agree across backends and modes" {
  let key = edge_hex(
    "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f",
  )
  let nonce = edge_hex("000000090000004a00000000")
  let c = try! @chacha20.Cipher::new(key)
  for ctr in [0U, 1U, 42U, 0x7FFFFFFFU, 0x80000000U, 0xFFFFFFFEU, 0xFFFFFFFFU] {
    for bs in [false, true] {
      let b = try! c.block(ctr, nonce~, simd=bs)
      assert_eq(b.length(), 64)
      assert_eq(b, try! c.block(ctr, nonce~, simd=!bs))
      for xs in [false, true] {
        let zeros = Bytes::make(64, b'\x00')
        assert_eq(try! c.xor(zeros, nonce~, counter=ctr, simd=xs), b)
      }
    }
  }
  // Multi-block xor must equal concatenation of single-block outputs.
  let zeros = Bytes::make(512, b'\x00')
  for start in [0U, 1U, 0xFFFFFFFFU - 7U] {
    let whole_s = try! c.xor(zeros, nonce~, counter=start, simd=false)
    let whole_v = try! c.xor(zeros, nonce~, counter=start, simd=true)
    assert_eq(whole_s, whole_v)
    for i in 0..<8 {
      let blk = try! c.block(start + i.reinterpret_as_uint(), nonce~)
      for j in 0..<64 {
        assert_eq(whole_s[i * 64 + j], blk[j])
        assert_eq(whole_v[i * 64 + j], blk[j])
      }
    }
  }
}

///|
test "counter boundary sweep matches UInt64 formula on all modes" {
  let key = Bytes::makei(32, i => (i * 5 + 3).to_byte())
  let nonce = Bytes::makei(12, i => (i * 11 + 1).to_byte())
  let c = try! @chacha20.Cipher::new(key)
  let counters : Array[UInt32] = [
    0xFFFFFFF8U, 0xFFFFFFFCU, 0xFFFFFFFDU, 0xFFFFFFFEU, 0xFFFFFFFFU,
  ]
  let lengths = [0, 1, 63, 64, 65, 127, 128, 129, 191, 192, 193]
  for ctr in counters {
    for len in lengths {
      let blocks = (len.to_uint64() + 63UL) >> 6
      let valid = ctr.to_uint64() + blocks <= 0x100000000UL
      let data = Bytes::make(len, b'\x5A')
      for simd in [false, true] {
        if valid {
          let got = try! c.xor(data, nonce~, counter=ctr, simd~)
          assert_eq(got.length(), len)
          let scalar_ref = try! c.xor(data, nonce~, counter=ctr, simd=false)
          assert_eq(got, scalar_ref)
        } else {
          edge_expect_overflow(() => c.xor(data, nonce~, counter=ctr, simd~))
          edge_expect_overflow(() => {
            @chacha20.xor(data, key~, nonce~, counter=ctr, simd~)
          })
        }
      }
    }
  }
}

///|
test "Cipher reuse across nonces, counters, and interleaved calls is stateless" {
  let key = edge_hex(
    "1c9240a5eb55d38af333888604f6b5f0473917c1402b80099dca5cbc207075c0",
  )
  let nonce_a = edge_hex("000000000000000000000002")
  let nonce_b = edge_hex("ffffffffffffffffffffffff")
  let c = try! @chacha20.Cipher::new(key)
  let msg = Bytes::makei(777, i => ((i * 97 + 13) ^ (i >> 5)).to_byte())
  let first_a = try! c.xor(msg, nonce=nonce_a, counter=17U)
  let first_b = try! c.xor(msg, nonce=nonce_b, counter=99U)
  let first_c0 = try! c.xor(msg, nonce=nonce_a, counter=0U)
  for _ in 0..<10 {
    assert_eq(try! c.xor(msg, nonce=nonce_b, counter=99U), first_b)
    assert_eq(try! c.xor(msg, nonce=nonce_a, counter=0U), first_c0)
    assert_eq(try! c.xor(msg, nonce=nonce_a, counter=17U), first_a)
  }
  // Aliasing the Cipher value preserves immutable state.
  let alias_c = c
  assert_eq(try! alias_c.xor(msg, nonce=nonce_a, counter=17U), first_a)
  assert_eq(try! c.xor(msg, nonce=nonce_a, counter=17U, simd=false), first_a)
  // Unaligned key view from a larger buffer matches standalone key bytes.
  let key_sub = edge_hex(
    "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f",
  )
  let key_storage = FixedArray::make(48, b'\xEE')
  for i in 0..<32 {
    key_storage[i + 5] = key_sub[i]
  }
  let ks_bytes = key_storage.unsafe_reinterpret_as_bytes()
  let c_sub = try! @chacha20.Cipher::new(ks_bytes[5:37])
  assert_eq(
    try! c_sub.xor(msg, nonce=nonce_a, counter=3U),
    try! @chacha20.Cipher::new(key_sub).xor(msg, nonce=nonce_a, counter=3U),
  )
  // Guard bytes surrounding key subview remain untouched.
  for i in 0..<5 {
    assert_eq(ks_bytes[i], b'\xEE')
    assert_eq(ks_bytes[i + 37], b'\xEE')
  }
}

///|
test "one-shot and prebuilt Cipher give identical bytes for varied sizes" {
  let key = edge_hex(
    "808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9f",
  )
  let nonce = edge_hex("404142434445464748494a4b")
  for len in [0, 1, 63, 64, 65, 255, 256, 257, 1024, 4099] {
    let storage = Bytes::makei(len + 32, i => {
      ((i * 41 + 19) ^ (i >> 1)).to_byte()
    })
    let view = storage[7:7 + len]
    let c = try! @chacha20.Cipher::new(key)
    for ctr in [0U, 7U, 0x7FFFFFF0U] {
      let max_len = (0x100000000UL - ctr.to_uint64()) * 64UL
      if len.to_uint64() <= max_len {
        assert_eq(
          try! @chacha20.xor(view, key~, nonce~, counter=ctr),
          try! c.xor(view, nonce~, counter=ctr),
        )
      }
    }
  }
}
