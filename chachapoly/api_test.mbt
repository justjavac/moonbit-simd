///|
/// Returns deterministic bytes for `n` byte length from linear formula `seed`.
fn api_det_bytes(n : Int32, seed : Int32) -> Bytes {
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    out[i] = ((i * 131 + i / 7 + seed * 37 + (i ^ seed) % 251) & 0xFF).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
test "RFC 8439 section 2.8.2 official vector exact ciphertext, tag, and roundtrip" {
  let key = cp_hex_to_bytes(
    "808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9f",
  )
  let nonce = cp_hex_to_bytes("070000004041424344454647")
  let aad = cp_hex_to_bytes("50515253c0c1c2c3c4c5c6c7")
  assert_eq(aad.length(), 12)
  let plain = cp_hex_to_bytes(
    "4c616469657320616e642047656e746c656d656e206f662074686520636c617373206f66202739393a204966204920636f756c64206f6666657220796f75206f6e6c79206f6e652074697020666f7220746865206675747572652c2073756e73637265656e20776f756c642062652069742e",
  )
  assert_eq(plain.length(), 114)
  let expected_ct = cp_hex_to_bytes(
    "d31a8d34648e60db7b86afbc53ef7ec2a4aded51296e08fea9e2b5a736ee62d63dbea45e8ca9671282fafb69da92728b1a71de0a9e060b2905d6a5b67ecd3b3692ddbd7f2d778b8c9803aee328091b58fab324e4fad675945585808b4831d7bc3ff4def08e4b7a9de576d26586cec64b6116",
  )
  let expected_tag = cp_hex_to_bytes("1ae10b594f09e26a7e902ecbd0600691")
  let expected_wire = cp_hex_to_bytes(
    "d31a8d34648e60db7b86afbc53ef7ec2a4aded51296e08fea9e2b5a736ee62d63dbea45e8ca9671282fafb69da92728b1a71de0a9e060b2905d6a5b67ecd3b3692ddbd7f2d778b8c9803aee328091b58fab324e4fad675945585808b4831d7bc3ff4def08e4b7a9de576d26586cec64b61161ae10b594f09e26a7e902ecbd0600691",
  )
  for simd in [false, true] {
    let c = try! @chachapoly.ChaChaPoly::new(key, simd~)
    let wire = try! c.seal(nonce, plain, aad~)
    assert_eq(wire.length(), 130)
    assert_eq(wire, expected_wire)
    assert_eq(wire[:114].to_owned(), expected_ct)
    assert_eq(wire[114:].to_owned(), expected_tag)
    let opened = try! c.open(nonce, wire, aad~)
    assert_eq(opened.length(), plain.length())
    assert_eq(opened, plain)
    assert_false(physical_equal(opened, plain))
    // Default aad parameter (empty) differs from non-empty aad.
    let wire_no_aad = try! c.seal(nonce, plain)
    assert_true(wire_no_aad != wire)
    assert_eq(try! c.open(nonce, wire_no_aad), plain)
    assert_eq(
      cp_open_err(c, nonce, wire, b""),
      Some(@chachapoly.AuthenticationFailed),
    )
  }
}

///|
test "named official and boundary AEAD vectors match Python oracle" {
  assert_eq(cp_named_aead_vectors.length(), 10)
  assert_eq(cp_named_aead_vectors[0].0, "rfc8439-2.8.2")
  assert_eq(cp_named_aead_vectors[1].0, "rfc8439-A.5.1")
  for i in 0..<cp_named_aead_vectors.length() {
    let (_, kh, nh, ah, ph, wh) = cp_named_aead_vectors[i]
    let k = cp_hex_to_bytes(kh)
    let n = cp_hex_to_bytes(nh)
    let a = cp_hex_to_bytes(ah)
    let p = cp_hex_to_bytes(ph)
    let w = cp_hex_to_bytes(wh)
    assert_eq(k.length(), 32)
    assert_eq(n.length(), 12)
    assert_eq(w.length(), p.length() + 16)
    let off = [0, 1, 3, 7, 15][i % 5]
    let (_, nv) = cp_wrap_view(n, (off + 3) % 8, b'\xA1')
    let (_, av) = cp_wrap_view(a, off, b'\xB2')
    let (_, pv) = cp_wrap_view(p, (off + 1) % 8, b'\xC3')
    let (_, wv) = cp_wrap_view(w, (off + 5) % 8, b'\xD4')
    for simd in [false, true] {
      let c = try! @chachapoly.ChaChaPoly::new(k, simd~)
      let got = try! c.seal(nv, pv, aad=av)
      assert_eq(got.length(), w.length())
      assert_eq(got, w)
      let back = try! c.open(nv, wv, aad=av)
      assert_eq(back.length(), p.length())
      assert_eq(back, p)
    }
  }
}

///|
test "459 Python KAT vectors match scalar and SIMD at unaligned view offsets" {
  assert_eq(cp_kat_vectors.length(), 459)
  let offsets = [0, 1, 3, 7, 15]
  for idx in 0..<cp_kat_vectors.length() {
    let (kh, nh, ah, ph, wh) = cp_kat_vectors[idx]
    let k = cp_hex_to_bytes(kh)
    let n = cp_hex_to_bytes(nh)
    let a = cp_hex_to_bytes(ah)
    let p = cp_hex_to_bytes(ph)
    let w = cp_hex_to_bytes(wh)
    assert_eq(w.length(), p.length() + 16)
    let p_off = offsets[idx % 5]
    let w_off = offsets[(idx + 1) % 5]
    let n_off = offsets[(idx + 2) % 5]
    let a_off = offsets[(idx + 3) % 5]
    let (p_back, pv) = cp_wrap_view(p, p_off, b'\xA5')
    let (w_back, wv) = cp_wrap_view(w, w_off, b'\x5A')
    let (n_back, nv) = cp_wrap_view(n, n_off, b'\xC3')
    let (a_back, av) = cp_wrap_view(a, a_off, b'\x3C')
    assert_eq(pv.start_offset(), p_off)
    assert_eq(wv.start_offset(), w_off)
    assert_eq(nv.start_offset(), n_off)
    assert_eq(av.start_offset(), a_off)
    let cs = try! @chachapoly.ChaChaPoly::new(k, simd=false)
    let cv = try! @chachapoly.ChaChaPoly::new(k, simd=true)
    let cdef = try! @chachapoly.ChaChaPoly::new(k)
    // Caller key view offset coverage (key itself embedded in a larger backing at offset idx%5).
    let (k_back, kv) = cp_wrap_view(k, idx % 5, b'\x7E')
    let ck_off = try! @chachapoly.ChaChaPoly::new(kv, simd=true)
    let rs = try! cs.seal(nv, pv, aad=av)
    let rv = try! cv.seal(nv, pv, aad=av)
    let rd = try! cdef.seal(nv, pv, aad=av)
    let rk = try! ck_off.seal(nv, pv, aad=av)
    assert_eq(rs.length(), p.length() + 16)
    assert_eq(rs, w)
    assert_eq(rv, w)
    assert_eq(rd, w)
    assert_eq(rk, w)
    assert_eq(rs, rv)
    assert_eq(try! cs.seal(nv, pv, aad=av), rs)
    assert_false(physical_equal(rs, try! cs.seal(nv, pv, aad=av)))
    let os = try! cs.open(nv, wv, aad=av)
    let ov = try! cv.open(nv, wv, aad=av)
    assert_eq(os.length(), p.length())
    assert_eq(os, p)
    assert_eq(ov, p)
    assert_eq(try! cs.open(nv, rv, aad=av), p)
    assert_eq(try! cv.open(nv, rs, aad=av), p)
    // Default aad label equals explicit empty aad view.
    if a.length() == 0 {
      assert_eq(try! cs.seal(nv, pv), rs)
      assert_eq(try! cs.open(nv, wv), p)
    }
    // Canaries around every wrapped view and inputs remain untouched.
    cp_assert_canaries(p_back, p_off, p.length(), b'\xA5')
    cp_assert_canaries(w_back, w_off, w.length(), b'\x5A')
    cp_assert_canaries(n_back, n_off, n.length(), b'\xC3')
    cp_assert_canaries(a_back, a_off, a.length(), b'\x3C')
    cp_assert_canaries(k_back, idx % 5, k.length(), b'\x7E')
    assert_eq(pv.to_owned(), p)
    assert_eq(wv.to_owned(), w)
    assert_eq(nv.to_owned(), n)
    assert_eq(av.to_owned(), a)
    assert_eq(kv.to_owned(), k)
  }
}

///|
test "key non-retention and immutable stateless self across calls" {
  let nonce = api_det_bytes(12, 5)
  let plain = api_det_bytes(333, 9)
  let aad = api_det_bytes(29, 11)
  for simd in [false, true] {
    let fa = FixedArray::make(80, b'\x11')
    let key_src = api_det_bytes(32, 21)
    fa.blit_from_bytes(7, key_src, 0, 32)
    let backing : Bytes = fa.unsafe_reinterpret_as_bytes()
    let kv = backing[7:39]
    assert_eq(kv.start_offset(), 7)
    let c = try! @chachapoly.ChaChaPoly::new(kv, simd~)
    let expected = try! @chachapoly.ChaChaPoly::new(key_src, simd=false).seal(
      nonce,
      plain,
      aad~,
    )
    assert_eq(try! c.seal(nonce, plain, aad~), expected)
    // Overwrite all 80 caller key backing bytes.
    for i in 0..<80 {
      fa[i] = b'\xFF'
    }
    assert_eq(try! c.seal(nonce, plain, aad~), expected)
    assert_eq(try! c.open(nonce, expected, aad~), plain)
    let alias_c = c
    assert_eq(try! alias_c.seal(nonce, plain, aad~), expected)
  }
}

///|
test "invalid lengths raise exact error variants, fields, Eq, and Show text" {
  let valid_key = api_det_bytes(32, 3)
  let valid_nonce = api_det_bytes(12, 4)
  let c = try! @chachapoly.ChaChaPoly::new(valid_key)
  for k in [0, 1, 16, 24, 31, 33, 64] {
    let raw = api_det_bytes(k, 17)
    let (_, kv) = cp_wrap_view(raw, 3, b'\x99')
    for simd in [false, true] {
      let err = cp_capture_err(fn() -> Unit raise @chachapoly.ChaChaPolyError {
        ignore(@chachapoly.ChaChaPoly::new(kv, simd~))
      })
      assert_eq(err, Some(@chachapoly.InvalidKeyLength(length=k)))
      match err {
        Some(e) => {
          assert_eq(
            e.to_string(),
            "chachapoly: invalid key length \{k}; expected 32 bytes",
          )
          assert_eq("\{e}", e.to_string())
        }
        None => fail("expected InvalidKeyLength")
      }
    }
  }
  assert_eq(
    @chachapoly.InvalidKeyLength(length=31) !=
    @chachapoly.InvalidKeyLength(length=32),
    true,
  )
  assert_true(
    @chachapoly.AuthenticationFailed != @chachapoly.InvalidKeyLength(length=0),
  )
  assert_eq(
    @chachapoly.AuthenticationFailed.to_string(),
    "chachapoly: authentication failed",
  )
  for nl in [0, 1, 8, 11, 13, 24, 64] {
    let raw_n = api_det_bytes(nl, 23)
    let (_, nv) = cp_wrap_view(raw_n, 5, b'\x88')
    let e_seal = cp_capture_err(fn() -> Unit raise @chachapoly.ChaChaPolyError {
      ignore(c.seal(nv, b"payload", aad=b"aad"))
    })
    let e_open = cp_capture_err(fn() -> Unit raise @chachapoly.ChaChaPolyError {
      ignore(c.open(nv, b"0123456789abcdef", aad=b"aad"))
    })
    assert_eq(e_seal, Some(@chachapoly.InvalidNonceLength(length=nl)))
    assert_eq(e_open, Some(@chachapoly.InvalidNonceLength(length=nl)))
    assert_eq(
      e_seal.unwrap().to_string(),
      "chachapoly: invalid nonce length \{nl}; expected 12 bytes",
    )
    // Precedence: invalid nonce length wins over invalid ciphertext length 0.
    let e_both = cp_capture_err(fn() -> Unit raise @chachapoly.ChaChaPolyError {
      ignore(c.open(nv, b"", aad=b""))
    })
    assert_eq(e_both, Some(@chachapoly.InvalidNonceLength(length=nl)))
  }
  for cl in [0, 1, 2, 15] {
    let raw_c = api_det_bytes(cl, 29)
    let (_, cv) = cp_wrap_view(raw_c, 7, b'\x77')
    let err = cp_open_err(c, valid_nonce, cv, b"")
    assert_eq(err, Some(@chachapoly.InvalidCiphertextLength(length=cl)))
    assert_eq(
      err.unwrap().to_string(),
      "chachapoly: invalid ciphertext length \{cl}; expected at least 16 bytes",
    )
    // Even with invalid AAD content and unaligned cipher, length checked before MAC.
    assert_eq(
      cp_open_err(c, valid_nonce, cv, api_det_bytes(37, 31)),
      Some(@chachapoly.InvalidCiphertextLength(length=cl)),
    )
  }
}

///|
test "tampering with tag, ciphertext, AAD, nonce, or key always fails closed" {
  let key = cp_hex_to_bytes(
    "808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9f",
  )
  let nonce = cp_hex_to_bytes("070000004041424344454647")
  let plain = api_det_bytes(300, 41)
  let aad = api_det_bytes(29, 43)
  let expected_auth = @chachapoly.AuthenticationFailed
  for simd in [false, true] {
    let c = try! @chachapoly.ChaChaPoly::new(key, simd~)
    let wire = try! c.seal(nonce, plain, aad~)
    let wlen = wire.length()
    // Flip every bit position in every tag byte position and sample ct bytes.
    let sample_positions : Array[Int32] = [
      0,
      1,
      15,
      16,
      63,
      64,
      65,
      127,
      128,
      129,
      wlen - 17,
      wlen - 16,
      wlen - 15,
      wlen - 1,
    ]
    for pos in sample_positions {
      for bit in 0..<8 {
        let bent = FixedArray::make(wlen, b'\x00')
        for i in 0..<wlen {
          bent[i] = wire[i]
        }
        bent[pos] = wire[pos] ^ (1 << bit).to_byte()
        let bent_b : Bytes = bent.unsafe_reinterpret_as_bytes()
        let (_, bv) = cp_wrap_view(bent_b, 3, b'\xEE')
        assert_eq(cp_open_err(c, nonce, bv, aad), Some(expected_auth))
        assert_eq(
          cp_open_err(c, nonce, bv, aad),
          Some(@chachapoly.AuthenticationFailed),
        )
      }
    }
    // Every tag byte flipped individually.
    for t in 0..<16 {
      let pos = wlen - 16 + t
      let bent = FixedArray::make(wlen, b'\x00')
      for i in 0..<wlen {
        bent[i] = wire[i]
      }
      bent[pos] = wire[pos] ^ b'\x01'
      assert_eq(
        cp_open_err(c, nonce, bent.unsafe_reinterpret_as_bytes(), aad),
        Some(expected_auth),
      )
    }
    // AAD tamper: every AAD byte and bit-0..bit-7 on first/last AAD bytes.
    for i in 0..<aad.length() {
      for bit in [0, 3, 7] {
        let bent_a = FixedArray::make(aad.length(), b'\x00')
        for j in 0..<aad.length() {
          bent_a[j] = aad[j]
        }
        bent_a[i] = aad[i] ^ (1 << bit).to_byte()
        let ab : Bytes = bent_a.unsafe_reinterpret_as_bytes()
        let (_, av) = cp_wrap_view(ab, 1, b'\x55')
        assert_eq(cp_open_err(c, nonce, wire, av), Some(expected_auth))
      }
    }
    // Changing AAD length (extra or missing AAD byte) fails authentication.
    assert_eq(cp_open_err(c, nonce, wire, aad[0:28]), Some(expected_auth))
    assert_eq(
      cp_open_err(c, nonce, wire, api_det_bytes(30, 44)),
      Some(expected_auth),
    )
    // Truncated or extended wire fails authentication (never returns partial plaintext).
    assert_eq(cp_open_err(c, nonce, wire[0:wlen - 1], aad), Some(expected_auth))
    assert_eq(cp_open_err(c, nonce, wire[0:16], aad), Some(expected_auth))
    let extended = FixedArray::make(wlen + 1, b'\x00')
    for i in 0..<wlen {
      extended[i] = wire[i]
    }
    extended[wlen] = b'\x00'
    assert_eq(
      cp_open_err(c, nonce, extended.unsafe_reinterpret_as_bytes(), aad),
      Some(expected_auth),
    )
    // Wrong nonce (1-bit flip) fails authentication.
    let bad_nonce = FixedArray::make(12, b'\x00')
    for i in 0..<12 {
      bad_nonce[i] = nonce[i]
    }
    bad_nonce[4] = nonce[4] ^ b'\x08'
    assert_eq(
      cp_open_err(c, bad_nonce.unsafe_reinterpret_as_bytes(), wire, aad),
      Some(expected_auth),
    )
    // Wrong key (1-bit key flip) fails authentication.
    for kp in [0, 7, 16, 31] {
      let bad_key = FixedArray::make(32, b'\x00')
      for i in 0..<32 {
        bad_key[i] = key[i]
      }
      bad_key[kp] = key[kp] ^ b'\x04'
      let ck = try! @chachapoly.ChaChaPoly::new(
        bad_key.unsafe_reinterpret_as_bytes(),
        simd~,
      )
      assert_eq(cp_open_err(ck, nonce, wire, aad), Some(expected_auth))
    }
    // Failed opens never mutate `self` and never release partial plaintext.
    assert_eq(try! c.seal(nonce, plain, aad~), wire)
    assert_eq(try! c.open(nonce, wire, aad~), plain)
  }
}

///|
test "empty and tiny plaintext boundaries and empty AAD padding" {
  let key = api_det_bytes(32, 61)
  let nonce = api_det_bytes(12, 62)
  let cs = try! @chachapoly.ChaChaPoly::new(key, simd=false)
  let cv = try! @chachapoly.ChaChaPoly::new(key, simd=true)
  for ln in 0..<130 {
    let p = api_det_bytes(ln, ln + 100)
    for al in [0, 1, 15, 16, 17, 31] {
      let a = api_det_bytes(al, ln + al + 200)
      let ws = try! cs.seal(nonce, p, aad=a)
      let wv = try! cv.seal(nonce, p, aad=a)
      assert_eq(ws.length(), ln + 16)
      assert_eq(ws, wv)
      assert_eq(try! cs.open(nonce, ws, aad=a), p)
      assert_eq(try! cv.open(nonce, ws, aad=a), p)
    }
  }
  let empty_wire_s = try! cs.seal(nonce, b"", aad=b"")
  assert_eq(empty_wire_s.length(), 16)
  assert_eq(empty_wire_s, try! cv.seal(nonce, b"", aad=b""))
  assert_eq(try! cs.open(nonce, empty_wire_s, aad=b""), b"")
  assert_eq(try! cv.open(nonce, empty_wire_s), b"")
}

///|
test "SIMD 256-byte group and tail remainder exhaustive parity" {
  let key = api_det_bytes(32, 71)
  let cs = try! @chachapoly.ChaChaPoly::new(key, simd=false)
  let cv = try! @chachapoly.ChaChaPoly::new(key, simd=true)
  for group_base in [0, 256, 512, 1024] {
    for rem in 0..<256 {
      let ln = group_base + rem
      let p = api_det_bytes(ln, ln + group_base)
      let a = api_det_bytes(rem * 7 % 33, rem + 11)
      let nonce = api_det_bytes(12, rem + group_base + 1)
      let w = try! cv.seal(nonce, p, aad=a)
      assert_eq(try! cs.seal(nonce, p, aad=a), w)
      assert_eq(try! cv.open(nonce, w, aad=a), p)
      assert_eq(try! cs.open(nonce, w, aad=a), p)
    }
  }
}

///|
test "large messages up to 1 MiB plus tails match scalar and roundtrip at unaligned offsets" {
  let key = api_det_bytes(32, 81)
  let nonce = api_det_bytes(12, 82)
  let cs = try! @chachapoly.ChaChaPoly::new(key, simd=false)
  let cv = try! @chachapoly.ChaChaPoly::new(key, simd=true)
  for
    ln in [16383, 16384, 16385, 65535, 65536, 65537, 1048575, 1048576, 1048577] {
    let backing_p = api_det_bytes(ln + 17, ln % 997)
    let pv = backing_p[1:1 + ln]
    let aad = api_det_bytes(13, ln % 101)
    let w = try! cv.seal(nonce, pv, aad~)
    assert_eq(w.length(), ln + 16)
    assert_eq(try! cs.seal(nonce, pv, aad~), w)
    let (ct_back, ctv) = cp_wrap_view(w, 3, b'\x69')
    cp_assert_canaries(ct_back, 3, w.length(), b'\x69')
    assert_eq(try! cv.open(nonce, ctv, aad~), pv.to_owned())
    assert_eq(try! cs.open(nonce, ctv, aad~), pv.to_owned())
    assert_eq(pv.to_owned(), backing_p[1:1 + ln].to_owned())
  }
}
