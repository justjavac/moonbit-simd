///|
/// Deterministic byte generator for cross-check fixtures.
fn cross_bytes(n : Int32, seed : Int32) -> Bytes {
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    out[i] = ((i * 131 + i / 7 + seed * 37 + (i ^ seed) % 251 + i % 17) & 0xFF).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Decodes lowercase hex into `Bytes` for RFC vector constants in cross-checks.
fn cross_unhex(s : String) -> Bytes {
  let n = s.length() / 2
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    let hi = s[i * 2].to_int()
    let lo = s[i * 2 + 1].to_int()
    let hd = if hi >= 97 { hi - 87 } else { hi - 48 }
    let ld = if lo >= 97 { lo - 87 } else { lo - 48 }
    out[i] = ((hd << 4) | ld).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Places `b` into backing at byte offset `off` and returns `(backing, view)`.
fn cross_view(b : Bytes, off : Int32) -> (Bytes, BytesView) {
  let fa = FixedArray::make(off + b.length() + 16, b'\xA5')
  for i in 0..<b.length() {
    fa[off + i] = b[i]
  }
  let bb : Bytes = fa.unsafe_reinterpret_as_bytes()
  (bb, bb[off:off + b.length()])
}

///|
/// Non-raising predicate returning `true` iff `f()` raises.
fn cross_raises(f : () -> Unit raise) -> Bool {
  try {
    f()
    false
  } catch {
    _ => true
  }
}

///|
/// Captures `ChaChaPolyError` raised by `open` (or `None` on success).
fn cross_open_error(
  c : @chachapoly.ChaChaPoly,
  nonce : BytesView,
  wire : BytesView,
  aad : BytesView,
) -> @chachapoly.ChaChaPolyError? {
  try c.open(nonce, wire, aad~) catch {
    err => Some(err)
  } noraise {
    _ => None
  }
}

///|
test "mooncrypt tag constant and RFC vectors match across all three labels" {
  assert_eq(@mc_cp.tag, 16)
  let key = cross_unhex(
    "808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9f",
  )
  let nonce = cross_unhex("070000004041424344454647")
  let aad = cross_unhex("50515253c0c1c2c3c4c5c6c7")
  let plain = cross_unhex(
    "4c616469657320616e642047656e746c656d656e206f662074686520636c617373206f66202739393a204966204920636f756c64206f6666657220796f75206f6e6c79206f6e652074697020666f7220746865206675747572652c2073756e73637265656e20776f756c642062652069742e",
  )
  let expected_wire = cross_unhex(
    "d31a8d34648e60db7b86afbc53ef7ec2a4aded51296e08fea9e2b5a736ee62d63dbea45e8ca9671282fafb69da92728b1a71de0a9e060b2905d6a5b67ecd3b3692ddbd7f2d778b8c9803aee328091b58fab324e4fad675945585808b4831d7bc3ff4def08e4b7a9de576d26586cec64b61161ae10b594f09e26a7e902ecbd0600691",
  )
  let cs = try! @chachapoly.ChaChaPoly::new(key, simd=false)
  let cv = try! @chachapoly.ChaChaPoly::new(key, simd=true)
  let cm = try! @mc_cp.ChaChaPoly::new(key)
  assert_eq(try! cs.seal(nonce, plain, aad~), expected_wire)
  assert_eq(try! cv.seal(nonce, plain, aad~), expected_wire)
  assert_eq(cm.seal(nonce~, plain~, aad~), expected_wire)
  assert_eq(try! cs.open(nonce, expected_wire, aad~), plain)
  assert_eq(try! cv.open(nonce, expected_wire, aad~), plain)
  assert_eq(try! cm.open(nonce~, cipher=expected_wire, aad~), plain)

  // RFC 8439 Appendix A.5.1 decryption vector.
  let ka5 = cross_unhex(
    "1c9240a5eb55d38af333888604f6b5f0473917c1402b80099dca5cbc207075c0",
  )
  let na5 = cross_unhex("000000000102030405060708")
  let aa5 = cross_unhex("f33388860000000000004e91")
  let wa5 = cross_unhex(
    "64a0861575861af460f062c79be643bd5e805cfd345cf389f108670ac76c8cb24c6cfc18755d43eea09ee94e382d26b0bdb7b73c321b0100d4f03b7f355894cf332f830e710b97ce98c8a84abd0b948114ad176e008d33bd60f982b1ff37c8559797a06ef4f0ef61c186324e2b3506383606907b6a7c02b0f9f6157b53c867e4b9166c767b804d46a59b5216cde7a4e99040c5a40433225ee282a1b0a06c523eaf4534d7f83fa1155b0047718cbc546a0d072b04b3564eea1b422273f548271a0bb2316053fa76991955ebd63159434ecebb4e466dae5a1073a6727627097a1049e617d91d361094fa68f0ff77987130305beaba2eda04df997b714d6c6f2c29a6ad5cb4022b02709beead9d67890cbb22392336fea1851f38",
  )
  let ck = try! @chachapoly.ChaChaPoly::new(ka5)
  let mk = try! @mc_cp.ChaChaPoly::new(ka5)
  let op = try! ck.open(na5, wa5, aad=aa5)
  assert_eq(try! mk.open(nonce=na5, cipher=wa5, aad=aa5), op)
  assert_eq(try! ck.seal(na5, op, aad=aa5), wa5)
  assert_eq(mk.seal(nonce=na5, plain=op, aad=aa5), wa5)
}

///|
test "cross-check mooncrypt seal/open exact byte equality across 290 shapes and offsets" {
  let plen_list = [
    0, 1, 2, 15, 16, 17, 31, 32, 33, 63, 64, 65, 127, 128, 129, 191, 192, 255, 256,
    257, 511, 512, 513, 1023, 1024, 1025, 4095, 4096, 4097,
  ]
  let alen_list = [0, 1, 12, 13, 15, 16, 17, 63, 64, 65]
  let offsets = [0, 1, 3, 7, 15]
  let mut idx = 0
  for plen in plen_list {
    for alen in alen_list {
      let key = cross_bytes(32, 100 + idx)
      let nonce = cross_bytes(12, 900 + idx * 3)
      let plain = cross_bytes(plen, 2000 + idx)
      let aad = cross_bytes(alen, 5000 + idx)
      let p_off = offsets[idx % 5]
      let n_off = offsets[(idx + 1) % 5]
      let a_off = offsets[(idx + 2) % 5]
      let w_off = offsets[(idx + 3) % 5]
      let (_, pv) = cross_view(plain, p_off)
      let (_, nv) = cross_view(nonce, n_off)
      let (_, av) = cross_view(aad, a_off)
      assert_eq(pv.start_offset(), p_off)
      assert_eq(nv.start_offset(), n_off)
      assert_eq(av.start_offset(), a_off)
      // Prebuilt cipher objects (outside timed benchmark; stateless across calls).
      let cs = try! @chachapoly.ChaChaPoly::new(key, simd=false)
      let cv = try! @chachapoly.ChaChaPoly::new(key, simd=true)
      let cm = try! @mc_cp.ChaChaPoly::new(key)
      let ws = try! cs.seal(nv, pv, aad=av)
      let wv = try! cv.seal(nv, pv, aad=av)
      let wm = cm.seal(nonce=nv, plain=pv, aad=av)
      assert_eq(ws.length(), plen + 16)
      assert_eq(ws, wm)
      assert_eq(wv, wm)
      // Wrap wire into unaligned subview at a different offset for open.
      let wb : Bytes = wm
      let (_, wv_in) = cross_view(wb, w_off)
      assert_eq(wv_in.start_offset(), w_off)
      assert_eq(try! cs.open(nv, wv_in, aad=av), pv.to_owned())
      assert_eq(try! cv.open(nv, wv_in, aad=av), pv.to_owned())
      assert_eq(try! cm.open(nonce=nv, cipher=wv_in, aad=av), pv.to_owned())
      // Cross-open: ours opens mooncrypt seal and mooncrypt opens ours.
      assert_eq(try! cm.open(nonce=nv, cipher=ws, aad=av), pv.to_owned())
      assert_eq(try! cs.open(nv, wm, aad=av), pv.to_owned())
      assert_eq(pv.to_owned(), plain)
      idx += 1
    }
  }
  assert_eq(idx, 290)
}

///|
test "cross-check mooncrypt and own open agree on every tamper and trailing rule" {
  let plen_list = [0, 1, 15, 16, 17, 63, 64, 65, 255, 256, 257, 1024]
  let alen_list = [0, 1, 13, 16, 17, 64]
  let offsets = [0, 1, 3, 7, 15]
  for k_idx in 0..<plen_list.length() {
    let plen = plen_list[k_idx]
    let alen = alen_list[k_idx % alen_list.length()]
    let key = cross_bytes(32, 300 + k_idx)
    let nonce = cross_bytes(12, 400 + k_idx)
    let plain = cross_bytes(plen, 600 + k_idx)
    let aad = cross_bytes(alen, 700 + k_idx)
    let cs = try! @chachapoly.ChaChaPoly::new(key, simd=false)
    let cv = try! @chachapoly.ChaChaPoly::new(key, simd=true)
    let cm = try! @mc_cp.ChaChaPoly::new(key)
    let wire = try! cs.seal(nonce, plain, aad~)
    assert_eq(wire, cm.seal(nonce~, plain~, aad~))
    let wlen = wire.length()
    for off in offsets {
      let (_, nv) = cross_view(nonce, off)
      let (_, av) = cross_view(aad, off)
      // Flip each tag byte (bit t % 8) in turn at unaligned wire offset `off`.
      for t in 0..<16 {
        let bent = FixedArray::make(wlen, b'\x00')
        for i in 0..<wlen {
          bent[i] = wire[i]
        }
        bent[wlen - 16 + t] = wire[wlen - 16 + t] ^ (1 << (t % 8)).to_byte()
        let bent_b : Bytes = bent.unsafe_reinterpret_as_bytes()
        let (_, wv) = cross_view(bent_b, off)
        assert_eq(
          cross_open_error(cs, nv, wv, av),
          Some(@chachapoly.AuthenticationFailed),
        )
        assert_eq(
          cross_open_error(cv, nv, wv, av),
          Some(@chachapoly.AuthenticationFailed),
        )
        assert_true(
          cross_raises(fn() -> Unit raise {
            ignore(cm.open(nonce=nv, cipher=wv, aad=av))
          }),
        )
      }
      // Ciphertext byte tamper when non-empty.
      if plen > 0 {
        for pos in [0, plen / 2, plen - 1] {
          let bent = FixedArray::make(wlen, b'\x00')
          for i in 0..<wlen {
            bent[i] = wire[i]
          }
          bent[pos] = wire[pos] ^ b'\x40'
          let bent_b : Bytes = bent.unsafe_reinterpret_as_bytes()
          let (_, wv) = cross_view(bent_b, off)
          assert_eq(
            cross_open_error(cv, nv, wv, av),
            Some(@chachapoly.AuthenticationFailed),
          )
          assert_true(
            cross_raises(fn() -> Unit raise {
              ignore(cm.open(nonce=nv, cipher=wv, aad=av))
            }),
          )
        }
      }
      // Trailing extra byte (length + 1) and dropped trailing byte (length - 1, >= 16).
      let extra_fa = FixedArray::make(wlen + 1, b'\x00')
      for i in 0..<wlen {
        extra_fa[i] = wire[i]
      }
      extra_fa[wlen] = b'\x00'
      let extra_b : Bytes = extra_fa.unsafe_reinterpret_as_bytes()
      let (_, extra_v) = cross_view(extra_b, off)
      assert_eq(
        cross_open_error(cv, nv, extra_v, av),
        Some(@chachapoly.AuthenticationFailed),
      )
      assert_true(
        cross_raises(fn() -> Unit raise {
          ignore(cm.open(nonce=nv, cipher=extra_v, aad=av))
        }),
      )
      let (_, drop_v) = cross_view(wire[:wlen - 1].to_owned(), off)
      if wlen - 1 < 16 {
        assert_eq(
          cross_open_error(cv, nv, drop_v, av),
          Some(@chachapoly.InvalidCiphertextLength(length=wlen - 1)),
        )
      } else {
        assert_eq(
          cross_open_error(cv, nv, drop_v, av),
          Some(@chachapoly.AuthenticationFailed),
        )
      }
      assert_true(
        cross_raises(fn() -> Unit raise {
          ignore(cm.open(nonce=nv, cipher=drop_v, aad=av))
        }),
      )
      // Wrong AAD (wrong content when empty, flipped byte when non-empty).
      let bad_aad = cross_bytes(alen + 1, 999)
      let (_, bav) = cross_view(bad_aad, off)
      assert_eq(
        cross_open_error(cv, nv, wire, bav),
        Some(@chachapoly.AuthenticationFailed),
      )
      assert_true(
        cross_raises(fn() -> Unit raise {
          ignore(cm.open(nonce=nv, cipher=wire, aad=bav))
        }),
      )
      // Non-12-byte nonce rejected by both open implementations (never call seal on mooncrypt).
      let bad_nonce = cross_bytes(11, 42)
      let (_, bnv) = cross_view(bad_nonce, off)
      assert_eq(
        cross_open_error(cv, bnv, wire, av),
        Some(@chachapoly.InvalidNonceLength(length=11)),
      )
      assert_true(
        cross_raises(fn() -> Unit raise {
          ignore(cm.open(nonce=bnv, cipher=wire, aad=av))
        }),
      )
    }
  }
}
