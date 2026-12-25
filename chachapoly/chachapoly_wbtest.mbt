///|
/// Decodes one lowercase ASCII hex digit (`0-9`, `a-f`) into `0..15`.
fn wb_hex_digit(c : UInt16) -> Int32 {
  let v = c.to_int()
  if v >= 97 {
    v - 87
  } else {
    v - 48
  }
}

///|
/// Decodes an even-length lowercase hex string into freshly allocated `Bytes`.
fn wb_hex_bytes(s : String) -> Bytes {
  let n = s.length() / 2
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    let v = (wb_hex_digit(s[i * 2]) << 4) | wb_hex_digit(s[i * 2 + 1])
    out.unsafe_set(i, v.to_byte())
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Independent `UInt32` left rotation via variable shift.
fn wb_rotl(x : UInt32, n : Int32) -> UInt32 {
  (x << n) | (x >> (32 - n))
}

///|
/// Independent RFC 8439 section 2.1 quarter round on four array indices.
fn wb_ref_qr(
  s : FixedArray[UInt32],
  a : Int32,
  b : Int32,
  c : Int32,
  d : Int32,
) -> Unit {
  s[a] = s[a] + s[b]
  s[d] = wb_rotl(s[d] ^ s[a], 16)
  s[c] = s[c] + s[d]
  s[b] = wb_rotl(s[b] ^ s[c], 12)
  s[a] = s[a] + s[b]
  s[d] = wb_rotl(s[d] ^ s[a], 8)
  s[c] = s[c] + s[d]
  s[b] = wb_rotl(s[b] ^ s[c], 7)
}

///|
/// Independent data-driven ChaCha20 block reference returning 16 words.
///
/// Uses a 32-entry quarter-round index schedule and array-indexed state rather
/// than `scalar_block_words`'s unrolled local-variable round body, giving an
/// independent structural cross-check of all round indices and rotations.
fn wb_ref_block(
  key : Bytes,
  nonce : Bytes,
  counter : UInt32,
) -> FixedArray[UInt32] {
  let init : FixedArray[UInt32] = [
    0x61707865U,
    0x3320646eU,
    0x79622d32U,
    0x6b206574U,
    key.unsafe_read_uint32_le(0),
    key.unsafe_read_uint32_le(4),
    key.unsafe_read_uint32_le(8),
    key.unsafe_read_uint32_le(12),
    key.unsafe_read_uint32_le(16),
    key.unsafe_read_uint32_le(20),
    key.unsafe_read_uint32_le(24),
    key.unsafe_read_uint32_le(28),
    counter,
    nonce.unsafe_read_uint32_le(0),
    nonce.unsafe_read_uint32_le(4),
    nonce.unsafe_read_uint32_le(8),
  ]
  let s = FixedArray::make(16, 0U)
  for i in 0..<16 {
    s[i] = init[i]
  }
  let schedule : Array[Int32] = [
    0, 4, 8, 12, 1, 5, 9, 13, 2, 6, 10, 14, 3, 7, 11, 15, 0, 5, 10, 15, 1, 6, 11,
    12, 2, 7, 8, 13, 3, 4, 9, 14,
  ]
  for _ in 0..<10 {
    for q in 0..<8 {
      let p = q * 4
      wb_ref_qr(
        s,
        schedule[p],
        schedule[p + 1],
        schedule[p + 2],
        schedule[p + 3],
      )
    }
  }
  let out = FixedArray::make(16, 0U)
  for i in 0..<16 {
    out[i] = s[i] + init[i]
  }
  out
}

///|
/// Independent byte-wise ChaCha20 XOR reference over backing slice `[src_off, src_off+len)`.
fn wb_ref_xor(
  key : Bytes,
  nonce : Bytes,
  counter : UInt32,
  src : Bytes,
  src_off : Int32,
  len : Int32,
) -> Bytes {
  let out = FixedArray::make(len, b'\x00')
  let mut at = 0
  let mut ctr = counter
  while at < len {
    let words = wb_ref_block(key, nonce, ctr)
    let take = if len - at < 64 { len - at } else { 64 }
    for j in 0..<take {
      let w = words[j >> 2]
      let kb = ((w >> ((j & 3) * 8)) & 0xFFU).to_byte()
      out[at + j] = src[src_off + at + j] ^ kb
    }
    at += take
    ctr += 1U
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Independent bit-by-bit extractor of clamped 26-bit `r` limbs from 16 key bytes.
fn wb_r_limbs_ref(key16 : Bytes) -> FixedArray[UInt64] {
  let c = FixedArray::make(16, b'\x00')
  for i in 0..<16 {
    c[i] = key16[i]
  }
  c[3] = (c[3].to_int() & 0x0F).to_byte()
  c[4] = (c[4].to_int() & 0xFC).to_byte()
  c[7] = (c[7].to_int() & 0x0F).to_byte()
  c[8] = (c[8].to_int() & 0xFC).to_byte()
  c[11] = (c[11].to_int() & 0x0F).to_byte()
  c[12] = (c[12].to_int() & 0xFC).to_byte()
  c[15] = (c[15].to_int() & 0x0F).to_byte()
  let out = FixedArray::make(5, 0UL)
  for j in 0..<5 {
    let mut val = 0UL
    let blim = if j == 4 { 24 } else { 26 }
    for b in 0..<blim {
      let pos = j * 26 + b
      let byte_i = pos >> 3
      let bit_i = pos & 7
      let bit = (c[byte_i].to_int() >> bit_i) & 1
      val = val | (bit.to_uint64() << b)
    }
    out[j] = val
  }
  out
}

///|
/// Extracts `len` bytes from `FixedArray` `fa` starting at `at` into a `Bytes` value.
fn wb_slice_bytes(fa : FixedArray[Byte], at : Int32, len : Int32) -> Bytes {
  let out = FixedArray::make(len, b'\x00')
  for i in 0..<len {
    out[i] = fa[at + i]
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Asserts canary byte on `fa` outside `[start, start + len)` equals `canary`.
fn wb_assert_canary(
  fa : FixedArray[Byte],
  start : Int32,
  len : Int32,
  canary : Byte,
) -> Unit raise {
  for i in 0..<start {
    assert_eq(fa[i], canary)
  }
  for i in (start + len)..<fa.length() {
    assert_eq(fa[i], canary)
  }
}

///|
test "scalar ChaCha20 block kernels match RFC KATs, independent reference, and canaries" {
  assert_eq(wb_block_kats.length(), 14)
  for item in wb_block_kats {
    let (kh, nh, ctr, bh) = item
    let key_b = wb_hex_bytes(kh)
    let nonce_b = wb_hex_bytes(nh)
    let expected_b = wb_hex_bytes(bh)
    let c = try! ChaChaPoly::new(key_b, simd=false)
    let n0 = nonce_b.unsafe_read_uint32_le(0)
    let n1 = nonce_b.unsafe_read_uint32_le(4)
    let n2 = nonce_b.unsafe_read_uint32_le(8)
    let ref_words = wb_ref_block(key_b, nonce_b, ctr)
    let words = FixedArray::make(20, 0xDEADBEEFU)
    scalar_block_words(c, ctr, n0, n1, n2, words)
    for j in 0..<16 {
      assert_eq(words[j], ref_words[j])
      assert_eq(words[j], expected_b.unsafe_read_uint32_le(j * 4))
    }
    for j in 16..<20 {
      assert_eq(words[j], 0xDEADBEEFU)
    }
    let out_fa = FixedArray::make(88, b'\xA5')
    scalar_block_into(c, ctr, n0, n1, n2, out_fa, 13)
    assert_eq(wb_slice_bytes(out_fa, 13, 64), expected_b)
    wb_assert_canary(out_fa, 13, 64, b'\xA5')
  }
}

///|
test "scalar_xor_into unaligned backing slices and UInt32 counter wrap match reference" {
  let key_b = wb_hex_bytes(
    "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f",
  )
  let nonce_b = wb_hex_bytes("000000090000004a00000000")
  let c = try! ChaChaPoly::new(key_b, simd=false)
  let n0 = nonce_b.unsafe_read_uint32_le(0)
  let n1 = nonce_b.unsafe_read_uint32_le(4)
  let n2 = nonce_b.unsafe_read_uint32_le(8)
  for ctr0 in [0U, 1U, 0xFFFFFFFFU, 0xFFFFFFFEU, 0x80000000U] {
    for src_off in [0, 1, 3, 7, 15] {
      for out_at in [0, 1, 5, 16] {
        for len in [0, 1, 63, 64, 65, 127, 128, 129, 255, 256, 257, 319] {
          let src_fa = FixedArray::make(src_off + 328, b'\x11')
          for i in 0..<320 {
            src_fa[src_off + i] = ((i * 29 + len + src_off) & 0xFF).to_byte()
          }
          let src_bytes : Bytes = src_fa.unsafe_reinterpret_as_bytes()
          let expected = wb_ref_xor(
            key_b, nonce_b, ctr0, src_bytes, src_off, len,
          )
          let out_fa = FixedArray::make(out_at + len + 13, b'\xA5')
          scalar_xor_into(
            c, src_bytes, src_off, len, n0, n1, n2, ctr0, out_fa, out_at,
          )
          assert_eq(wb_slice_bytes(out_fa, out_at, len), expected)
          wb_assert_canary(out_fa, out_at, len, b'\xA5')
        }
      }
    }
  }
}

///|
test "Poly1305 clamp masks, r and pad extraction, and OTK block 0 KATs" {
  assert_eq(wb_otk_kats.length(), 3)
  for item in wb_otk_kats {
    let (kh, nh, oh) = item
    let kb = wb_hex_bytes(kh)
    let nb = wb_hex_bytes(nh)
    let c = try! ChaChaPoly::new(kb, simd=false)
    let b0 = FixedArray::make(64, b'\x00')
    scalar_block_into(
      c,
      0U,
      nb.unsafe_read_uint32_le(0),
      nb.unsafe_read_uint32_le(4),
      nb.unsafe_read_uint32_le(8),
      b0,
      0,
    )
    assert_eq(wb_slice_bytes(b0, 0, 32), wb_hex_bytes(oh))
  }
  assert_eq(
    wb_otk_kats[1].2,
    "7bac2b252db447af09b67a55a4e955840ae1d6731075d9eb2a9375783ed553ff",
  )
  let key_cases : Array[Bytes] = [
    wb_hex_bytes(
      "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
    ),
    wb_hex_bytes(
      "00000000000000000000000000000000ffffffffffffffffffffffffffffffff",
    ),
  ]
  for bit in 0..<128 {
    let fa = FixedArray::make(32, b'\x00')
    fa[bit >> 3] = (1 << (bit & 7)).to_byte()
    key_cases.push(fa.unsafe_reinterpret_as_bytes())
  }
  for kb in key_cases {
    let b0 = FixedArray::make(64, b'\xEE')
    for i in 0..<32 {
      b0[i] = kb[i]
    }
    let st = poly_mac_new(b0.unsafe_reinterpret_as_bytes())
    let key16 = FixedArray::make(16, b'\x00')
    for i in 0..<16 {
      key16[i] = kb[i]
    }
    let ref_r = wb_r_limbs_ref(key16.unsafe_reinterpret_as_bytes())
    for j in 0..<5 {
      assert_eq(st.r.unsafe_get(j), ref_r.unsafe_get(j))
      assert_true(st.r.unsafe_get(j) < 0x4000000UL)
    }
    for j in 0..<4 {
      assert_eq(
        st.pad.unsafe_get(j),
        kb.unsafe_read_uint32_le(16 + j * 4).to_uint64(),
      )
    }
    assert_eq(st.h.length(), 5)
    assert_eq(st.used, 0)
  }
}

///|
test "Poly1305 5x26 kernels match 122 KATs across chunkings, unaligned views, and canaries" {
  assert_eq(wb_poly_kats.length(), 122)
  for idx in 0..<wb_poly_kats.length() {
    let (kh, mh, th) = wb_poly_kats[idx]
    let kb = wb_hex_bytes(kh)
    let msg = wb_hex_bytes(mh)
    let expected_tag = wb_hex_bytes(th)
    let b0 = FixedArray::make(64, b'\x77')
    for i in 0..<32 {
      b0[i] = kb[i]
    }
    let off = [0, 1, 3, 7, 15][idx % 5]
    let mlen = msg.length()
    let back_fa = FixedArray::make(off + mlen + 19, b'\xA5')
    for i in 0..<mlen {
      back_fa[off + i] = msg[i]
    }
    let src : Bytes = back_fa.unsafe_reinterpret_as_bytes()
    for pattern in 0..<3 {
      let st = poly_mac_new(b0.unsafe_reinterpret_as_bytes())
      if pattern == 0 {
        poly_mac_write(st, src, off, mlen)
        assert_true(st.used >= 0 && st.used < 16)
      } else if pattern == 1 {
        for j in 0..<mlen {
          poly_mac_write(st, src, off + j, 1)
          assert_true(st.used >= 0 && st.used < 16)
        }
      } else {
        let sizes : Array[Int32] = [0, 1, 2, 3, 7, 15, 16, 17, 31, 64, 0, 5]
        let mut pos = 0
        let mut k = 0
        while pos < mlen {
          let want = sizes[k % sizes.length()]
          let take = if mlen - pos < want { mlen - pos } else { want }
          poly_mac_write(st, src, off + pos, take)
          assert_true(st.used >= 0 && st.used < 16)
          pos += take
          k += 1
          if k > mlen * 4 + 16 {
            fail("chunk loop did not advance")
          }
        }
      }
      let out_fa = FixedArray::make(30, b'\x5A')
      poly_mac_finish_into(st, out_fa, 5)
      assert_eq(wb_slice_bytes(out_fa, 5, 16), expected_tag)
      wb_assert_canary(out_fa, 5, 16, b'\x5A')
    }
    for i in 0..<off {
      assert_eq(back_fa[i], b'\xA5')
    }
    for i in (off + mlen)..<back_fa.length() {
      assert_eq(back_fa[i], b'\xA5')
    }
  }
}

///|
test "Poly1305 modulus wrap r=1 cases, pad16 residues, and limb bounds stress" {
  assert_eq(wb_r1_modulus_kats.length(), 8)
  for item in wb_r1_modulus_kats {
    let (kh, mh, th) = item
    let kb = wb_hex_bytes(kh)
    let b0 = FixedArray::make(64, b'\x00')
    for i in 0..<32 {
      b0[i] = kb[i]
    }
    let st = poly_mac_new(b0.unsafe_reinterpret_as_bytes())
    let msg = wb_hex_bytes(mh)
    poly_mac_write(st, msg, 0, msg.length())
    let out = FixedArray::make(16, b'\x00')
    poly_mac_finish_into(st, out, 0)
    assert_eq(out.unsafe_reinterpret_as_bytes(), wb_hex_bytes(th))
  }
  let (pkh, pah, pth) = wb_poly_padded_aad
  let pkb = wb_hex_bytes(pkh)
  let pab = wb_hex_bytes(pah)
  let pb0 = FixedArray::make(64, b'\x00')
  for i in 0..<32 {
    pb0[i] = pkb[i]
  }
  let pst = poly_mac_new(pb0.unsafe_reinterpret_as_bytes())
  poly_mac_write(pst, pab, 0, pab.length())
  poly_mac_pad16(pst, pab.length())
  assert_eq(pst.used, 0)
  let pout = FixedArray::make(16, b'\x00')
  poly_mac_finish_into(pst, pout, 0)
  assert_eq(pout.unsafe_reinterpret_as_bytes(), wb_hex_bytes(pth))

  for section_len in 0..<80 {
    let body = FixedArray::make(section_len, b'\x3C')
    let body_bytes : Bytes = body.unsafe_reinterpret_as_bytes()
    let st1 = poly_mac_new(pb0.unsafe_reinterpret_as_bytes())
    let st2 = poly_mac_new(pb0.unsafe_reinterpret_as_bytes())
    poly_mac_write(st1, body_bytes, 0, section_len)
    poly_mac_write(st2, body_bytes, 0, section_len)
    poly_mac_pad16(st1, section_len)
    let pad_len = (16 - section_len % 16) % 16
    poly_mac_write(st2, poly_zero16, 0, pad_len)
    assert_eq(st1.used, 0)
    assert_eq(st2.used, 0)
    let o1 = FixedArray::make(16, b'\x00')
    let o2 = FixedArray::make(16, b'\x00')
    poly_mac_finish_into(st1, o1, 0)
    poly_mac_finish_into(st2, o2, 0)
    assert_eq(o1, o2)
  }

  let ff_b0 = FixedArray::make(64, b'\xFF')
  let ff_msg = FixedArray::make(4097, b'\xFF').unsafe_reinterpret_as_bytes()
  let st = poly_mac_new(ff_b0.unsafe_reinterpret_as_bytes())
  let mut pos = 0
  let chunk_sizes = [1, 15, 16, 17, 63, 64, 65, 127, 128, 129, 255]
  let mut ci = 0
  while pos < 4097 {
    let want = chunk_sizes[ci % chunk_sizes.length()]
    let take = if 4097 - pos < want { 4097 - pos } else { want }
    poly_mac_write(st, ff_msg, pos, take)
    assert_true(st.h.unsafe_get(0) < 0x4000000UL)
    assert_true(st.h.unsafe_get(1) <= 0x4000000UL)
    assert_true(st.h.unsafe_get(2) < 0x4000000UL)
    assert_true(st.h.unsafe_get(3) < 0x4000000UL)
    assert_true(st.h.unsafe_get(4) < 0x4000000UL)
    assert_true(st.used >= 0 && st.used < 16)
    pos += take
    ci += 1
  }
  let tag_out = FixedArray::make(16, b'\x00')
  poly_mac_finish_into(st, tag_out, 0)
  let st_ref = poly_mac_new(ff_b0.unsafe_reinterpret_as_bytes())
  poly_mac_write(st_ref, ff_msg, 0, 4097)
  let ref_out = FixedArray::make(16, b'\x00')
  poly_mac_finish_into(st_ref, ref_out, 0)
  assert_eq(tag_out, ref_out)
}

///|
test "xor_dispatch and compute_tag_into write exact bytes into offset buffers with canaries" {
  assert_eq(wb_aead_small.length(), 39)
  for item in wb_aead_small {
    let (kh, nh, ah, ph, wh) = item
    let kb = wb_hex_bytes(kh)
    let nb = wb_hex_bytes(nh)
    let ab = wb_hex_bytes(ah)
    let pb = wb_hex_bytes(ph)
    let wire_b = wb_hex_bytes(wh)
    let plen = pb.length()
    assert_eq(wire_b.length(), plen + 16)
    let aad_back = FixedArray::make(ab.length() + 8, b'\x66')
    for i in 0..<ab.length() {
      aad_back[5 + i] = ab[i]
    }
    let aad_bytes : Bytes = aad_back.unsafe_reinterpret_as_bytes()
    let av = aad_bytes[5:5 + ab.length()]
    let n0 = nb.unsafe_read_uint32_le(0)
    let n1 = nb.unsafe_read_uint32_le(4)
    let n2 = nb.unsafe_read_uint32_le(8)
    for simd in [false, true] {
      let c = try! ChaChaPoly::new(kb, simd~)
      for out_at in [0, 3, 16] {
        let out_fa = FixedArray::make(out_at + plen + 16 + 9, b'\xA5')
        xor_dispatch(c, pb, 0, plen, n0, n1, n2, 1U, out_fa, out_at, simd)
        let ct_want = FixedArray::make(plen, b'\x00')
        for i in 0..<plen {
          ct_want[i] = wire_b[i]
        }
        assert_eq(
          wb_slice_bytes(out_fa, out_at, plen),
          ct_want.unsafe_reinterpret_as_bytes(),
        )
        wb_assert_canary(out_fa, out_at, plen, b'\xA5')
        compute_tag_into(
          c,
          n0,
          n1,
          n2,
          av,
          out_fa.unsafe_reinterpret_as_bytes(),
          out_at,
          plen,
          out_fa,
          out_at + plen,
        )
        let tag_want = FixedArray::make(16, b'\x00')
        for i in 0..<16 {
          tag_want[i] = wire_b[plen + i]
        }
        assert_eq(
          wb_slice_bytes(out_fa, out_at + plen, 16),
          tag_want.unsafe_reinterpret_as_bytes(),
        )
        wb_assert_canary(out_fa, out_at, plen + 16, b'\xA5')
        assert_eq(wb_slice_bytes(out_fa, out_at, plen + 16), wire_b)
      }
    }
  }
}

///|
/// Target-gated 4-block SIMD wrapper for native kernels.
#cfg(target="native")
fn wb_call_simd4(
  c : ChaChaPoly,
  ctr : UInt32,
  n0 : UInt32,
  n1 : UInt32,
  n2 : UInt32,
  src : Bytes,
  src_off : Int32,
  out : FixedArray[Byte],
  out_at : Int32,
) -> Unit {
  simd_xor_4_native(c, ctr, n0, n1, n2, src, src_off, out, out_at)
}

///|
/// Target-gated 4-block SIMD wrapper for linear-memory Wasm kernels.
#cfg(target="wasm")
fn wb_call_simd4(
  c : ChaChaPoly,
  ctr : UInt32,
  n0 : UInt32,
  n1 : UInt32,
  n2 : UInt32,
  src : Bytes,
  src_off : Int32,
  out : FixedArray[Byte],
  out_at : Int32,
) -> Unit {
  simd_xor_4_wasm(c, ctr, n0, n1, n2, src, src_off, out, out_at)
}

///|
/// Direct 4-block SIMD kernel and rotation checks on `native` and `wasm`.
#cfg(any(target="native", target="wasm"))
fn run_simd4_wb_checks() -> Unit raise {
  let rot_in : V128 = @simd.i32x4_const(
    0x00000001U, 0x12345678U, 0x80000000U, 0xFFFFFFFFU,
  )
  let rot_outs : Array[V128] = [
    vrotl16(rot_in),
    vrotl12(rot_in),
    vrotl8(rot_in),
    vrotl7(rot_in),
  ]
  let amounts = [16, 12, 8, 7]
  for i in 0..<4 {
    for lane in 0..<4 {
      let got = @simd.i32x4_extract_lane(rot_outs[i], lane)
      let want = wb_rotl(@simd.i32x4_extract_lane(rot_in, lane), amounts[i])
      assert_eq(got, want)
    }
  }
  for ctr in [1U, 0U, 3U, 100U, 0xFFFFFFFEU, 0xFFFFFFFFU] {
    for src_off in [0, 1, 3, 7, 15] {
      for out_at in [0, 1, 4, 16] {
        let key_b = wb_hex_bytes(
          "1c9240a5eb55d38af333888604f6b5f0473917c1402b80099dca5cbc207075c0",
        )
        let nonce_b = wb_hex_bytes("000000000102030405060708")
        let c = try! ChaChaPoly::new(key_b, simd=true)
        let n0 = nonce_b.unsafe_read_uint32_le(0)
        let n1 = nonce_b.unsafe_read_uint32_le(4)
        let n2 = nonce_b.unsafe_read_uint32_le(8)
        let src_fa = FixedArray::make(src_off + 256 + 32, b'\x2B')
        for i in 0..<src_fa.length() {
          src_fa[i] = ((i * 17 + src_off * 3) & 0xFF).to_byte()
        }
        let src_bytes : Bytes = src_fa.unsafe_reinterpret_as_bytes()
        let out_fa = FixedArray::make(out_at + 256 + 32, b'\xA5')
        wb_call_simd4(c, ctr, n0, n1, n2, src_bytes, src_off, out_fa, out_at)
        let expected = wb_ref_xor(key_b, nonce_b, ctr, src_bytes, src_off, 256)
        assert_eq(wb_slice_bytes(out_fa, out_at, 256), expected)
        wb_assert_canary(out_fa, out_at, 256, b'\xA5')
        for i in 0..<256 {
          assert_eq(
            src_fa[src_off + i],
            (((src_off + i) * 17 + src_off * 3) & 0xFF).to_byte(),
          )
        }
      }
    }
  }
}

///|
/// No-op whitebox entry on `wasm-gc` and `js` where V128 kernels are not compiled.
#cfg(not(any(target="native", target="wasm")))
fn run_simd4_wb_checks() -> Unit {

}

///|
test "SIMD four-block kernels match independent reference and preserve canaries" {
  run_simd4_wb_checks()
}
