///|
/// Parses an ASCII hexadecimal string into owned bytes.
fn hex_bytes(s : String) -> Bytes {
  let units = s.code_units()
  let out = FixedArray::make(units.length() / 2, b'\x00')
  for i in 0..<(units.length() / 2) {
    let hi = hex_nibble(units[i * 2])
    let lo = hex_nibble(units[i * 2 + 1])
    out[i] = ((hi << 4) | lo).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Converts one ASCII hex digit code unit to its integer value.
fn hex_nibble(u : UInt16) -> Int32 {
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
/// RFC 8439 section 2.3.2 block vector, section A.1 block vectors, and A.4 blocks.
let official_blocks : Array[(Bytes, Bytes, UInt32, Bytes)] = [
  (
    hex_bytes(
      "0000000000000000000000000000000000000000000000000000000000000000",
    ),
    hex_bytes("000000000000000000000000"),
    0U,
    hex_bytes(
      "76b8e0ada0f13d90405d6ae55386bd28bdd219b8a08ded1aa836efcc8b770dc7da41597c5157488d7724e03fb8d84a376a43b8f41518a11cc387b669b2ee6586",
    ),
  ),
  (
    hex_bytes(
      "0000000000000000000000000000000000000000000000000000000000000000",
    ),
    hex_bytes("000000000000000000000000"),
    1U,
    hex_bytes(
      "9f07e7be5551387a98ba977c732d080dcb0f29a048e3656912c6533e32ee7aed29b721769ce64e43d57133b074d839d531ed1f28510afb45ace10a1f4b794d6f",
    ),
  ),
  (
    hex_bytes(
      "0000000000000000000000000000000000000000000000000000000000000001",
    ),
    hex_bytes("000000000000000000000000"),
    1U,
    hex_bytes(
      "3aeb5224ecf849929b9d828db1ced4dd832025e8018b8160b82284f3c949aa5a8eca00bbb4a73bdad192b5c42f73f2fd4e273644c8b36125a64addeb006c13a0",
    ),
  ),
  (
    hex_bytes(
      "00ff000000000000000000000000000000000000000000000000000000000000",
    ),
    hex_bytes("000000000000000000000000"),
    2U,
    hex_bytes(
      "72d54dfbf12ec44b362692df94137f328fea8da73990265ec1bbbea1ae9af0ca13b25aa26cb4a648cb9b9d1be65b2c0924a66c54d545ec1b7374f4872e99f096",
    ),
  ),
  (
    hex_bytes(
      "0000000000000000000000000000000000000000000000000000000000000000",
    ),
    hex_bytes("000000000000000000000002"),
    0U,
    hex_bytes(
      "c2c64d378cd536374ae204b9ef933fcd1a8b2288b3dfa49672ab765b54ee27c78a970e0e955c14f3a88e741b97c286f75f8fc299e8148362fa198a39531bed6d",
    ),
  ),
  (
    hex_bytes(
      "0000000000000000000000000000000000000000000000000000000000000000",
    ),
    hex_bytes("000000000000000000000000"),
    0U,
    hex_bytes(
      "76b8e0ada0f13d90405d6ae55386bd28bdd219b8a08ded1aa836efcc8b770dc7da41597c5157488d7724e03fb8d84a376a43b8f41518a11cc387b669b2ee6586",
    ),
  ),
  (
    hex_bytes(
      "0000000000000000000000000000000000000000000000000000000000000001",
    ),
    hex_bytes("000000000000000000000002"),
    0U,
    hex_bytes(
      "ecfa254f845f647473d3cb140da9e87606cb33066c447b87bc2666dde3fbb739a371c9ec7abcb4cfa9211f7d90f64c2d07f89e5cf9b93e330a6e4c08af5ba6d5",
    ),
  ),
  (
    hex_bytes(
      "1c9240a5eb55d38af333888604f6b5f0473917c1402b80099dca5cbc207075c0",
    ),
    hex_bytes("000000000000000000000002"),
    0U,
    hex_bytes(
      "965e3bc6f9ec7ed9560808f4d229f94b137ff275ca9b3fcbdd59deaad23310aeb3f29d0897b7f345edea64af6f34f511529094bf6166ec3106a09cb9e77ef9cf",
    ),
  ),
]

///|
/// RFC 8439 section 2.4.2 and Appendix A.2 encryption vectors.
let official_encryptions : Array[(Bytes, Bytes, UInt32, Bytes, Bytes)] = [
  (
    hex_bytes(
      "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f",
    ),
    hex_bytes("000000000000004a00000000"),
    1U,
    hex_bytes(
      "4c616469657320616e642047656e746c656d656e206f662074686520636c617373206f66202739393a204966204920636f756c64206f6666657220796f75206f6e6c79206f6e652074697020666f7220746865206675747572652c2073756e73637265656e20776f756c642062652069742e",
    ),
    hex_bytes(
      "6e2e359a2568f98041ba0728dd0d6981e97e7aec1d4360c20a27afccfd9fae0bf91b65c5524733ab8f593dabcd62b3571639d624e65152ab8f530c359f0861d807ca0dbf500d6a6156a38e088a22b65e52bc514d16ccf806818ce91ab77937365af90bbf74a35be6b40b8eedf2785e42874d",
    ),
  ),
  (
    hex_bytes(
      "0000000000000000000000000000000000000000000000000000000000000000",
    ),
    hex_bytes("000000000000000000000000"),
    0U,
    hex_bytes(
      "00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000",
    ),
    hex_bytes(
      "76b8e0ada0f13d90405d6ae55386bd28bdd219b8a08ded1aa836efcc8b770dc7da41597c5157488d7724e03fb8d84a376a43b8f41518a11cc387b669b2ee6586",
    ),
  ),
  (
    hex_bytes(
      "0000000000000000000000000000000000000000000000000000000000000001",
    ),
    hex_bytes("000000000000000000000002"),
    1U,
    hex_bytes(
      "416e79207375626d697373696f6e20746f20746865204945544620696e74656e6465642062792074686520436f6e7472696275746f7220666f72207075626c69636174696f6e20617320616c6c206f722070617274206f6620616e204945544620496e7465726e65742d4472616674206f722052464320616e6420616e792073746174656d656e74206d6164652077697468696e2074686520636f6e74657874206f6620616e204945544620616374697669747920697320636f6e7369646572656420616e20224945544620436f6e747269627574696f6e222e20537563682073746174656d656e747320696e636c756465206f72616c2073746174656d656e747320696e20494554462073657373696f6e732c2061732077656c6c206173207772697474656e20616e6420656c656374726f6e696320636f6d6d756e69636174696f6e73206d61646520617420616e792074696d65206f7220706c6163652c207768696368206172652061646472657373656420746f",
    ),
    hex_bytes(
      "a3fbf07df3fa2fde4f376ca23e82737041605d9f4f4f57bd8cff2c1d4b7955ec2a97948bd3722915c8f3d337f7d370050e9e96d647b7c39f56e031ca5eb6250d4042e02785ececfa4b4bb5e8ead0440e20b6e8db09d881a7c6132f420e52795042bdfa7773d8a9051447b3291ce1411c680465552aa6c405b7764d5e87bea85ad00f8449ed8f72d0d662ab052691ca66424bc86d2df80ea41f43abf937d3259dc4b2d0dfb48a6c9139ddd7f76966e928e635553ba76c5c879d7b35d49eb2e62b0871cdac638939e25e8a1e0ef9d5280fa8ca328b351c3c765989cbcf3daa8b6ccc3aaf9f3979c92b3720fc88dc95ed84a1be059c6499b9fda236e7e818b04b0bc39c1e876b193bfe5569753f88128cc08aaa9b63d1a16f80ef2554d7189c411f5869ca52c5b83fa36ff216b9c1d30062bebcfd2dc5bce0911934fda79a86f6e698ced759c3ff9b6477338f3da4f9cd8514ea9982ccafb341b2384dd902f3d1ab7ac61dd29c6f21ba5b862f3730e37cfdc4fd806c22f221",
    ),
  ),
  (
    hex_bytes(
      "1c9240a5eb55d38af333888604f6b5f0473917c1402b80099dca5cbc207075c0",
    ),
    hex_bytes("000000000000000000000002"),
    42U,
    hex_bytes(
      "2754776173206272696c6c69672c20616e642074686520736c6974687920746f7665730a446964206779726520616e642067696d626c6520696e2074686520776162653a0a416c6c206d696d737920776572652074686520626f726f676f7665732c0a416e6420746865206d6f6d65207261746873206f757467726162652e",
    ),
    hex_bytes(
      "62e6347f95ed87a45ffae7426f27a1df5fb69110044c0d73118effa95b01e5cf166d3df2d721caf9b21e5fb14c616871fd84c54f9d65b283196c7fe4f60553ebf39c6402c42234e32a356b3e764312a61a5532055716ead6962568f87d3f3f7704c6a8d1bcd1bf4d50d6154b6da731b187b58dfd728afa36757a797ac188d1",
    ),
  ),
]

///|
/// Upstream `tests/data/chacha20.blb` vectors with recovered initial counters.
let upstream_blb : Array[(Bytes, Bytes, UInt32, Bytes, Bytes)] = [
  (
    hex_bytes(
      "0000000000000000000000000000000000000000000000000000000000000000",
    ),
    hex_bytes("000000000000000000000000"),
    0U,
    hex_bytes(
      "00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000",
    ),
    hex_bytes(
      "76b8e0ada0f13d90405d6ae55386bd28bdd219b8a08ded1aa836efcc8b770dc7da41597c5157488d7724e03fb8d84a376a43b8f41518a11cc387b669b2ee6586",
    ),
  ),
  (
    hex_bytes(
      "0000000000000000000000000000000000000000000000000000000000000000",
    ),
    hex_bytes("000000000000000000000002"),
    0U,
    hex_bytes(
      "00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000",
    ),
    hex_bytes(
      "c2c64d378cd536374ae204b9ef933fcd1a8b2288b3dfa49672ab765b54ee27c78a970e0e955c14f3a88e741b97c286f75f8fc299e8148362fa198a39531bed6d1a91288c874ec254f322c2a197340c55bb3e9b3998f7de2309486a0bb494abd20c9c5ef99c1370d61e77f408ac5514f49202bcc6828d45409d2d1416f8ae106b06ebd2541256264fa415bd54cb12e1d4449ed85299a1b7a249b75ff6c89b2e3f2e0a13881b024b80658fc2b69eaf2da024815374d867b1051af9b108a712cafdd18cdc6cfc921d76e5700e33f09af911ce8c6ca89c4d6cfc83ac1eb02ac16da387bb5348b20e7ddbb05f7dff3bbbc69630357f7697da8e76c2eabdf5502f66dc",
    ),
  ),
  (
    hex_bytes(
      "0000000000000000000000000000000000000000000000000000000000000001",
    ),
    hex_bytes("000000000000000000000000"),
    0U,
    hex_bytes(
      "00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000",
    ),
    hex_bytes(
      "4540f05a9f1fb296d7736e7b208e3c96eb4fe1834688d2604f450952ed432d41bbe2a0b6ea7566d2a5d1e7e20d42af2c53d792b1c43fea817e9ad275ae546963",
    ),
  ),
]

///|
/// Upstream `tests/kats.rs` RFC 8439 section 2.4.2 constants (counter starts at 1).
let upstream_kat : (Bytes, Bytes, Bytes, Bytes, Bytes) = (
  hex_bytes("000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f"),
  hex_bytes("000000000000004a00000000"),
  hex_bytes(
    "4c616469657320616e642047656e746c656d656e206f662074686520636c617373206f66202739393a204966204920636f756c64206f6666657220796f75206f6e6c79206f6e652074697020666f7220746865206675747572652c2073756e73637265656e20776f756c642062652069742e",
  ),
  hex_bytes(
    "224f51f3401bd9e12fde276fb8631ded8c131f823d2c06e27e4fcaec9ef3cf788a3b0aa372600a92b57974cded2b9334794cba40c63e34cdea212c4cf07d41b769a6749f3f630f4122cafe28ec4dc47e26d4346d70b98c73f3e9c53ac40c5945398b6eda1a832c89c167eacd901d7e2bf363",
  ),
  hex_bytes(
    "6e2e359a2568f98041ba0728dd0d6981e97e7aec1d4360c20a27afccfd9fae0bf91b65c5524733ab8f593dabcd62b3571639d624e65152ab8f530c359f0861d807ca0dbf500d6a6156a38e088a22b65e52bc514d16ccf806818ce91ab77937365af90bbf74a35be6b40b8eedf2785e42874d",
  ),
)

///|
test "RFC 8439 block vectors on scalar and SIMD paths" {
  for (key, nonce, ctr, expected) in official_blocks {
    let cipher = try! @chacha20.Cipher::new(key)
    assert_eq(try! cipher.block(ctr, nonce~, simd=false), expected)
    assert_eq(try! cipher.block(ctr, nonce~, simd=true), expected)
    // Partial views with guard bytes before and after key and nonce.
    let kb = FixedArray::make(40, b'z')
    let nb = FixedArray::make(20, b'Z')
    for i in 0..<32 {
      kb[i + 3] = key[i]
    }
    for i in 0..<12 {
      nb[i + 2] = nonce[i]
    }
    let key_buf = kb.unsafe_reinterpret_as_bytes()
    let nonce_buf = nb.unsafe_reinterpret_as_bytes()
    let key_view = key_buf[3:35]
    let nonce_view = nonce_buf[2:14]
    assert_eq(key_view.length(), 32)
    assert_eq(nonce_view.length(), 12)
    for i in 0..<3 {
      assert_eq(key_buf[i], b'z')
      assert_eq(key_buf[i + 35], b'z')
    }
    assert_eq(nonce_buf[0], b'Z')
    assert_eq(nonce_buf[1], b'Z')
    assert_eq(nonce_buf[14], b'Z')
    let c2 = try! @chacha20.Cipher::new(key_view)
    assert_eq(try! c2.block(ctr, nonce=nonce_view, simd=false), expected)
    assert_eq(try! c2.block(ctr, nonce=nonce_view, simd=true), expected)
  }
}

///|
test "RFC 8439 and upstream encryption vectors on scalar and SIMD paths" {
  for (key, nonce, ctr, pt, ct) in official_encryptions {
    for simd in [false, true] {
      let cipher = try! @chacha20.Cipher::new(key)
      assert_eq(try! cipher.xor(pt, nonce~, counter=ctr, simd~), ct)
      assert_eq(try! cipher.xor(ct, nonce~, counter=ctr, simd~), pt)
      assert_eq(try! @chacha20.xor(pt, key~, nonce~, counter=ctr, simd~), ct)
      assert_eq(try! @chacha20.xor(ct, key~, nonce~, counter=ctr, simd~), pt)
      // Zero plaintext yields the raw keystream starting at block `ctr`.
      let zeros = Bytes::make(pt.length(), b'\x00')
      assert_eq(
        try! cipher.xor(zeros, nonce~, counter=ctr, simd~),
        ct_xor_pt(ct, pt),
      )
    }
  }
  let (kkey, kiv, kpt, kks, kct) = upstream_kat
  let kcipher = try! @chacha20.Cipher::new(kkey)
  for simd in [false, true] {
    assert_eq(try! kcipher.xor(kpt, nonce=kiv, counter=1U, simd~), kct)
    assert_eq(
      try! kcipher.xor(Bytes::make(114, b'\x00'), nonce=kiv, counter=1U, simd~),
      kks,
    )
    assert_eq(try! kcipher.xor(kct, nonce=kiv, counter=1U, simd~), kpt)
  }
  for (key, nonce, ctr, pt, ct) in upstream_blb {
    for simd in [false, true] {
      let cipher = try! @chacha20.Cipher::new(key)
      assert_eq(try! cipher.xor(pt, nonce~, counter=ctr, simd~), ct)
      assert_eq(try! cipher.xor(ct, nonce~, counter=ctr, simd~), pt)
    }
  }
}

///|
/// XORs ciphertext with plaintext to recover the keystream.
fn ct_xor_pt(ct : Bytes, pt : Bytes) -> Bytes {
  let out = FixedArray::make(ct.length(), b'\x00')
  for i in 0..<ct.length() {
    out[i] = ct[i] ^ pt[i]
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
test "stream block concatenation and one-shot parity" {
  for (key, nonce, ctr, pt, _) in official_encryptions {
    for extra in [0, 1, 63, 64, 65, 127, 128, 191, 255, 256, 257, 511, 1023] {
      let n = pt.length() + extra
      let buf = Bytes::makei(n + 19, i => ((i * 73 + 5) ^ (i >> 2)).to_byte())
      let start = 7
      let view = buf[start:start + n]
      let expected = try! @chacha20.xor(
        view,
        key~,
        nonce~,
        counter=ctr,
        simd=false,
      )
      let cipher = try! @chacha20.Cipher::new(key)
      assert_eq(try! cipher.xor(view, nonce~, counter=ctr, simd=true), expected)
      // Concatenating consecutive 64-byte blocks must equal `xor` of zeros.
      let zeros = Bytes::make((n + 63) / 64 * 64, b'\x00')
      let stream = try! cipher.xor(zeros, nonce~, counter=ctr, simd=true)
      assert_eq(try! cipher.xor(view, nonce~, counter=ctr, simd=true), expected)
      for i in 0..<n {
        assert_eq(view[i] ^ stream[i], expected[i])
      }
    }
  }
}

///|
/// Asserts that `action` raises `InvalidKeyLength`.
fn expect_invalid_key(
  action : () -> Unit raise @chacha20.ChaChaError,
) -> Unit raise {
  try action() catch {
    @chacha20.InvalidKeyLength => ()
    _ => fail("Expected InvalidKeyLength, got another error")
  } noraise {
    _ => fail("Expected InvalidKeyLength was not raised")
  }
}

///|
/// Asserts that `action` raises `InvalidNonceLength`.
fn expect_invalid_nonce(
  action : () -> Unit raise @chacha20.ChaChaError,
) -> Unit raise {
  try action() catch {
    @chacha20.InvalidNonceLength => ()
    _ => fail("Expected InvalidNonceLength, got another error")
  } noraise {
    _ => fail("Expected InvalidNonceLength was not raised")
  }
}

///|
/// Asserts that `action` raises `CounterOverflow`.
fn expect_counter_overflow(
  action : () -> Unit raise @chacha20.ChaChaError,
) -> Unit raise {
  try action() catch {
    @chacha20.CounterOverflow => ()
    _ => fail("Expected CounterOverflow, got another error")
  } noraise {
    _ => fail("Expected CounterOverflow was not raised")
  }
}

///|
test "key, nonce, and counter validation errors" {
  for bad_len in [0, 16, 31, 33, 64] {
    let bad_key = Bytes::make(bad_len, b'\x01')
    expect_invalid_key(() => {
      let _ = @chacha20.Cipher::new(bad_key)
    })
    expect_invalid_key(() => {
      let _ = @chacha20.xor(b"", key=bad_key, nonce=Bytes::make(12, 0))
    })
  }
  let key = Bytes::make(32, b'\x02')
  let cipher = try! @chacha20.Cipher::new(key)
  for bad_len in [0, 8, 11, 13, 16] {
    let bad_nonce = Bytes::make(bad_len, b'\x03')
    for simd in [false, true] {
      expect_invalid_nonce(() => {
        let _ = cipher.block(0U, nonce=bad_nonce, simd~)
      })
      expect_invalid_nonce(() => {
        let _ = cipher.xor(b"", nonce=bad_nonce, simd~)
      })
      expect_invalid_nonce(() => {
        let _ = cipher.xor(b"abc", nonce=bad_nonce, simd~)
      })
    }
  }
  let nonce = Bytes::make(12, b'\x04')
  for simd in [false, true] {
    assert_eq(
      try! cipher
      .xor(Bytes::make(64, 1), nonce~, counter=0xFFFFFFFFU, simd~)
      .length(),
      64,
    )
    assert_eq(
      try! cipher
      .xor(Bytes::make(128, 1), nonce~, counter=0xFFFFFFFEU, simd~)
      .length(),
      128,
    )
    assert_eq(
      try! cipher
      .xor(Bytes::make(0, 1), nonce~, counter=0xFFFFFFFFU, simd~)
      .length(),
      0,
    )
    expect_counter_overflow(() => {
      let _ = cipher.xor(Bytes::make(65, 1), nonce~, counter=0xFFFFFFFFU, simd~)
    })
    expect_counter_overflow(() => {
      let _ = cipher.xor(
        Bytes::make(129, 1),
        nonce~,
        counter=0xFFFFFFFEU,
        simd~,
      )
    })
    expect_counter_overflow(() => {
      let _ = @chacha20.xor(
        Bytes::make(65, 1),
        key~,
        nonce~,
        counter=0xFFFFFFFFU,
        simd~,
      )
    })
    expect_invalid_nonce(() => {
      let _ = cipher.xor(
        Bytes::make(65, 1),
        nonce=Bytes::make(11, 0),
        counter=0xFFFFFFFFU,
        simd~,
      )
    })
  }
  let k_hi = Bytes::makei(32, i => (255 - i).to_byte())
  let n_hi = Bytes::makei(12, i => (0x80 + i).to_byte())
  let ch_hi = try! @chacha20.Cipher::new(k_hi)
  assert_eq(
    try! ch_hi.block(0xFFFFFFFFU, nonce=n_hi, simd=true),
    try! ch_hi.block(0xFFFFFFFFU, nonce=n_hi, simd=false),
  )
}

///|
test "lengths, unaligned views, guard bytes, and cipher reuse" {
  let key = hex_bytes(
    "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f",
  )
  let cipher = try! @chacha20.Cipher::new(key)
  let lengths = [
    0, 1, 2, 3, 7, 8, 15, 16, 17, 31, 32, 33, 63, 64, 65, 127, 128, 129, 191, 192,
    193, 255, 256, 257, 511, 512, 1023, 4097,
  ]
  for len in lengths {
    let raw = Bytes::makei(len + 40, i => ((i * 131 + 17) ^ (i * i)).to_byte())
    for offset in [0, 1, 3, 15] {
      let view = raw[offset:offset + len]
      // Nonce from an unaligned subview of a larger buffer.
      let nonce_storage = Bytes::makei(32, i => (0xA0 + i).to_byte())
      let nonce_view = nonce_storage[offset:offset + 12]
      let plain_scalar = try! cipher.xor(view, nonce=nonce_view, simd=false)
      let plain_simd = try! cipher.xor(view, nonce=nonce_view, simd=true)
      assert_eq(plain_simd, plain_scalar)
      assert_eq(plain_simd.length(), len)
      assert_eq(
        try! @chacha20.xor(view, key~, nonce=nonce_view, simd=true),
        plain_scalar,
      )
      // Round trip: xor is its own inverse on identical nonce/counter.
      let back = try! cipher.xor(
        plain_simd,
        nonce=nonce_view,
        counter=0U,
        simd=true,
      )
      assert_eq(back, view.to_owned())
      // Reusing the same Cipher for an earlier block range is stateless.
      assert_eq(
        try! cipher.block(5U, nonce=nonce_view, simd=true),
        try! cipher.block(5U, nonce=nonce_view, simd=false),
      )
      assert_eq(try! cipher.xor(view, nonce=nonce_view, simd=true), plain_simd)
      // Guard bytes outside input view and nonce view are untouched.
      for i in 0..<offset {
        assert_eq(raw[i], ((i * 131 + 17) ^ (i * i)).to_byte())
      }
      for i in (offset + len)..<(len + 40) {
        assert_eq(raw[i], ((i * 131 + 17) ^ (i * i)).to_byte())
      }
      for i in 0..<32 {
        assert_eq(nonce_storage[i], (0xA0 + i).to_byte())
      }
    }
  }
}

///|
test "scalar vs SIMD parity fuzz across random counters and lengths" {
  let mut state = 0x12345678U
  let next_u32 = () => {
    state = state ^ (state << 13)
    state = state ^ (state >> 17)
    state = state ^ (state << 5)
    state
  }
  for iter in 0..<1500 {
    let key_arr = FixedArray::make(32, b'\x00')
    for j in 0..<32 {
      key_arr[j] = (next_u32() & 0xFFU).to_byte()
    }
    let key = key_arr.unsafe_reinterpret_as_bytes()
    let nonce_arr = FixedArray::make(12, b'\x00')
    for j in 0..<12 {
      nonce_arr[j] = (next_u32() & 0xFFU).to_byte()
    }
    let nonce = nonce_arr.unsafe_reinterpret_as_bytes()
    let len = (next_u32() % 1200U).reinterpret_as_int()
    let offset = (next_u32() % 16U).reinterpret_as_int()
    let raw = Bytes::makei(len + offset + 5, _ => (next_u32() & 0xFFU).to_byte())
    let view = raw[offset:offset + len]
    let max_counter = 0xFFFFFFFFU - (len / 64).reinterpret_as_uint()
    let ctr = next_u32() % max_counter
    let cipher = try! @chacha20.Cipher::new(key)
    let s = try! cipher.xor(view, nonce~, counter=ctr, simd=false)
    let v = try! cipher.xor(view, nonce~, counter=ctr, simd=true)
    assert_eq(s, v)
    if iter % 50 == 0 {
      let b_s = try! cipher.block(ctr, nonce~, simd=false)
      let b_v = try! cipher.block(ctr, nonce~, simd=true)
      assert_eq(b_s, b_v)
      assert_eq(b_s, try! cipher.block(ctr, nonce~))
    }
  }
}
