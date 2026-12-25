// Cross-package differential checks: justjavac/poly1305 vs mooncrypt mac/poly1305.
// Runs on all 4 backends via `moon -C benchmarks test --target all poly1305`.
// Aliases from moon.pkg (`for "wbtest"`): `@poly1305`, `@mc_poly`, `@bench`, `@env`.

///|
/// Decodes one hex digit code unit into integer value `0..15`.
fn cross_hex_digit(c : UInt16) -> Int32 {
  let v = c.to_int()
  if v >= 97 {
    v - 87
  } else {
    v - 48
  }
}

///|
/// Decodes lowercase hex into fresh `Bytes` for cross-check vectors.
fn cross_unhex(s : String) -> Bytes {
  let n = s.length() / 2
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    let v = (cross_hex_digit(s[i * 2]) << 4) | cross_hex_digit(s[i * 2 + 1])
    out.unsafe_set(i, v.to_byte())
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Deterministic LCG byte buffer with fresh state per call (`UInt32` wrapping).
fn cross_bytes(n : Int32, seed : UInt32) -> Bytes {
  let out = FixedArray::make(n, b'\x00')
  let mut st = seed
  for i in 0..<n {
    st = st * 1664525U + 1013904223U
    out[i] = (st >> 24).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// RFC 8439 official test vectors `(key_hex, msg_hex, tag_hex)` (Python-verified).
let cross_rfc_kats : Array[(String, String, String)] = [
  (
    "85d6be7857556d337f4452fe42d506a80103808afb0db2fd4abff6af4149f51b", "43727970746f6772617068696320466f72756d2052657365617263682047726f7570",
    "a8061dc1305136c6c22b8baf0c0127a9",
  ),
  (
    "0000000000000000000000000000000000000000000000000000000000000000", "00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000",
    "00000000000000000000000000000000",
  ),
  (
    "0000000000000000000000000000000036e5f6b5c5e06070f0efca96227a863e", "416e79207375626d697373696f6e20746f20746865204945544620696e74656e6465642062792074686520436f6e7472696275746f7220666f72207075626c69636174696f6e20617320616c6c206f722070617274206f6620616e204945544620496e7465726e65742d4472616674206f722052464320616e6420616e792073746174656d656e74206d6164652077697468696e2074686520636f6e74657874206f6620616e204945544620616374697669747920697320636f6e7369646572656420616e20224945544620436f6e747269627574696f6e222e20537563682073746174656d656e747320696e636c756465206f72616c2073746174656d656e747320696e20494554462073657373696f6e732c2061732077656c6c206173207772697474656e20616e6420656c656374726f6e696320636f6d6d756e69636174696f6e73206d61646520617420616e792074696d65206f7220706c6163652c207768696368206172652061646472657373656420746f",
    "36e5f6b5c5e06070f0efca96227a863e",
  ),
  (
    "36e5f6b5c5e06070f0efca96227a863e00000000000000000000000000000000", "416e79207375626d697373696f6e20746f20746865204945544620696e74656e6465642062792074686520436f6e7472696275746f7220666f72207075626c69636174696f6e20617320616c6c206f722070617274206f6620616e204945544620496e7465726e65742d4472616674206f722052464320616e6420616e792073746174656d656e74206d6164652077697468696e2074686520636f6e74657874206f6620616e204945544620616374697669747920697320636f6e7369646572656420616e20224945544620436f6e747269627574696f6e222e20537563682073746174656d656e747320696e636c756465206f72616c2073746174656d656e747320696e20494554462073657373696f6e732c2061732077656c6c206173207772697474656e20616e6420656c656374726f6e696320636f6d6d756e69636174696f6e73206d61646520617420616e792074696d65206f7220706c6163652c207768696368206172652061646472657373656420746f",
    "f3477e7cd95417af89a6b8794c310cf0",
  ),
  (
    "1c9240a5eb55d38af333888604f6b5f0473917c1402b80099dca5cbc207075c0", "2754776173206272696c6c69672c20616e642074686520736c6974687920746f7665730a446964206779726520616e642067696d626c6520696e2074686520776162653a0a416c6c206d696d737920776572652074686520626f726f676f7665732c0a416e6420746865206d6f6d65207261746873206f757467726162652e",
    "4541669a7eaaee61e708dc7cbcc5eb62",
  ),
  (
    "0200000000000000000000000000000000000000000000000000000000000000", "ffffffffffffffffffffffffffffffff",
    "03000000000000000000000000000000",
  ),
  (
    "02000000000000000000000000000000ffffffffffffffffffffffffffffffff", "02000000000000000000000000000000",
    "03000000000000000000000000000000",
  ),
  (
    "0100000000000000000000000000000000000000000000000000000000000000", "fffffffffffffffffffffffffffffffff0ffffffffffffffffffffffffffffff11000000000000000000000000000000",
    "05000000000000000000000000000000",
  ),
  (
    "0100000000000000000000000000000000000000000000000000000000000000", "fffffffffffffffffffffffffffffffffbfefefefefefefefefefefefefefefe01010101010101010101010101010101",
    "00000000000000000000000000000000",
  ),
  (
    "0200000000000000000000000000000000000000000000000000000000000000", "fdffffffffffffffffffffffffffffff",
    "faffffffffffffffffffffffffffffff",
  ),
  (
    "0100000000000000040000000000000000000000000000000000000000000000", "e33594d7505e43b900000000000000003394d7505e4379cd01000000000000000000000000000000000000000000000001000000000000000000000000000000",
    "14000000000000005500000000000000",
  ),
  (
    "0100000000000000040000000000000000000000000000000000000000000000", "e33594d7505e43b900000000000000003394d7505e4379cd010000000000000000000000000000000000000000000000",
    "13000000000000000000000000000000",
  ),
]

///|
/// Returns `true` if mooncrypt `Poly1305::new` accepts `key` length without raising.
fn mc_poly_accepts_key(key : BytesView) -> Bool {
  try {
    ignore(@mc_poly.Poly1305::new(key))
    true
  } catch {
    _ => false
  }
}

///|
test "mooncrypt and ours agree on all RFC 8439 official vectors" {
  for kat in cross_rfc_kats {
    let (kh, mh, th) = kat
    let key = cross_unhex(kh)
    let msg = cross_unhex(mh)
    let tag = cross_unhex(th)
    assert_eq(tag.length(), 16)
    assert_eq(try! @poly1305.mac(key, msg, simd=false), tag)
    assert_eq(try! @poly1305.mac(key, msg, simd=true), tag)
    assert_eq(try! @mc_poly.mac(key, msg), tag)
    // Fresh mooncrypt instances for streaming finish (finish is one-shot consuming).
    let mc = try! @mc_poly.Poly1305::new(key)
    let mid = msg.length() / 2
    mc.write(msg[0:mid])
    mc.write(msg[mid:])
    assert_eq(mc.finish(), tag)
    let ours = try! @poly1305.Poly1305::new(key, simd=true)
    ours.write(msg[0:mid])
    ours.write(msg[mid:])
    assert_eq(ours.digest(), tag)
  }
}

///|
test "cross-check ours vs mooncrypt on 260 random lengths offsets and chunk splits" {
  for i in 0..<260 {
    let key_len_ok = 32
    let key_full = cross_bytes(key_len_ok + 19, 1000U + i.reinterpret_as_uint())
    let koff = i % 17
    let key = key_full[koff:koff + 32]
    let base_len = i % 97
    let extra = if i < 100 { 0 } else { i * 37 % 4096 }
    let n = if i < 100 { base_len } else { extra + base_len }
    let msg_full = cross_bytes(n + 33, 5000U + i.reinterpret_as_uint() * 7U)
    let moff = i * 3 % 19
    let msg = msg_full[moff:moff + n]
    assert_eq(key.length(), key_len_ok)
    assert_eq(msg.length(), n)

    let ours_s = try! @poly1305.mac(key, msg, simd=false)
    let ours_v = try! @poly1305.mac(key, msg, simd=true)
    let mc_one = try! @mc_poly.mac(key, msg)
    assert_eq(ours_s, mc_one)
    assert_eq(ours_v, mc_one)
    assert_eq(ours_s.length(), 16)

    // Streaming random chunk splits on all three implementations; mooncrypt gets
    // one fresh instance for its single finish() call (finish spends state).
    for simd in [false, true] {
      let h_ours = try! @poly1305.Poly1305::new(key, simd~)
      let h_mc = try! @mc_poly.Poly1305::new(key)
      let mut st = (i * 9781 + 31).reinterpret_as_uint()
      let mut pos = 0
      while pos < n {
        st = st * 1103515245U + 12345U
        let step = (st % 257U).reinterpret_as_int() + 1
        let end = if pos + step < n { pos + step } else { n }
        let chunk = msg[pos:end]
        h_ours.write(chunk)
        h_mc.write(chunk)
        if st % 11U == 0U {
          h_ours.write(b"")
          h_mc.write(b"")
        }
        pos = end
      }
      assert_eq(h_ours.digest(), h_mc.finish())
      assert_eq(h_ours.digest(), mc_one)
    }
  }
}

///|
test "non-consuming digest vs mooncrypt one-shot finish and key length errors" {
  let key = cross_bytes(32, 777U)
  let m1 = cross_bytes(123, 888U)
  let m2 = cross_bytes(45, 999U)
  let expected_m1 = try! @mc_poly.mac(key, m1)
  let expected_m12 = try! @mc_poly.mac(key, cross_join(m1, m2))

  // Ours digest() is non-consuming and repeatable; subsequent write continues.
  let h = try! @poly1305.Poly1305::new(key, simd=true)
  h.write(m1)
  let d1 = h.digest()
  let d2 = h.digest()
  assert_eq(d1, d2)
  assert_eq(d1, expected_m1)
  h.write(m2)
  assert_eq(h.digest(), expected_m12)
  assert_eq(d1, expected_m1)

  // mooncrypt finish() is one-shot consuming; use fresh instances per finalization.
  let mc1 = try! @mc_poly.Poly1305::new(key)
  mc1.write(m1)
  assert_eq(mc1.finish(), expected_m1)
  let mc2 = try! @mc_poly.Poly1305::new(key)
  mc2.write(m1)
  mc2.write(m2)
  assert_eq(mc2.finish(), expected_m12)

  // Key length validation symmetry: mooncrypt raises on invalid lengths, ours
  // raises exact Poly1305Error::InvalidKeyLength(length=k).
  for bad_len in [0, 1, 16, 31, 33, 64] {
    let bad_key = cross_bytes(bad_len, 42U)
    assert_eq(mc_poly_accepts_key(bad_key), false)
    let res : Result[@poly1305.Poly1305, @poly1305.Poly1305Error] = Ok(
      @poly1305.Poly1305::new(bad_key),
    ) catch {
      e => Err(e)
    }
    match res {
      Ok(_) => fail("expected InvalidKeyLength from ours")
      Err(e) => assert_eq(e, @poly1305.InvalidKeyLength(length=bad_len))
    }
  }
}

///|
/// Concatenates two `Bytes` values into fresh `Bytes` for cross-check tests.
fn cross_join(a : Bytes, b : Bytes) -> Bytes {
  let out = FixedArray::make(a.length() + b.length(), b'\x00')
  out.blit_from_bytes(0, a, 0, a.length())
  out.blit_from_bytes(a.length(), b, 0, b.length())
  out.unsafe_reinterpret_as_bytes()
}
