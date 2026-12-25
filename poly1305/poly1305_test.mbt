///|
/// Runs a `Poly1305Error`-raising action and captures its error if raised.
fn capture_poly_err(
  f : () -> Unit raise @poly1305.Poly1305Error,
) -> @poly1305.Poly1305Error? {
  try f() catch {
    err => Some(err)
  } noraise {
    _ => None
  }
}

///|
/// Concatenates two byte views into one newly allocated `Bytes` value.
fn concat_byte_views(a : BytesView, b : BytesView) -> Bytes {
  let out = FixedArray::make(a.length() + b.length(), b'\x00')
  out.blit_from_bytes(0, a.data(), a.start_offset(), a.length())
  out.blit_from_bytes(a.length(), b.data(), b.start_offset(), b.length())
  out.unsafe_reinterpret_as_bytes()
}

///|
test "RFC 8439 official vectors and named upstream vectors match scalar and SIMD" {
  let rfc_key = poly_hex_to_bytes(
    "85d6be7857556d337f4452fe42d506a80103808afb0db2fd4abff6af4149f51b",
  )
  let rfc_msg = poly_hex_to_bytes(
    "43727970746f6772617068696320466f72756d2052657365617263682047726f7570",
  )
  let rfc_tag = poly_hex_to_bytes("a8061dc1305136c6c22b8baf0c0127a9")
  assert_eq(@poly1305.mac(rfc_key, rfc_msg, simd=false), rfc_tag)
  assert_eq(@poly1305.mac(rfc_key, rfc_msg, simd=true), rfc_tag)
  assert_eq(@poly1305.mac(rfc_key, rfc_msg), rfc_tag)
  assert_eq(poly1305_named_vectors.length(), 285)
  let mut edge_count = 0
  for item in poly1305_named_vectors {
    if item.0.has_prefix("edge-") {
      edge_count += 1
    }
  }
  assert_eq(edge_count, 270)
  for item in poly1305_named_vectors {
    let (_, kh, mh, th) = item
    let k = poly_hex_to_bytes(kh)
    let m = poly_hex_to_bytes(mh)
    let t = poly_hex_to_bytes(th)
    assert_eq(k.length(), 32)
    assert_eq(t.length(), 16)
    let ts = @poly1305.mac(k, m, simd=false)
    let tv = @poly1305.mac(k, m, simd=true)
    assert_eq(ts.length(), 16)
    assert_eq(ts, t)
    assert_eq(tv, t)
    assert_eq(tv, ts)
  }
}

///|
test "empty input returns pad s and all-zero key returns all-zero tag" {
  let zero_key = poly_hex_to_bytes(
    "0000000000000000000000000000000000000000000000000000000000000000",
  )
  let ff_key = poly_hex_to_bytes(
    "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
  )
  let ramp_key = poly_hex_to_bytes(
    "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f",
  )
  for k in [zero_key, ff_key, ramp_key] {
    let pad = k[16:32].to_owned()
    assert_eq(@poly1305.mac(k, b"", simd=false), pad)
    assert_eq(@poly1305.mac(k, b"", simd=true), pad)
    for msg in [b"", b"\x00", b"\x01\x02\x03"] {
      assert_eq(
        @poly1305.mac(k, msg, simd=false),
        @poly1305.mac(k, msg, simd=true),
      )
      let h = @poly1305.Poly1305::new(k, simd=true)
      h.write(msg)
      assert_eq(h.digest(), @poly1305.mac(k, msg, simd=false))
      let hs = @poly1305.Poly1305::new(k, simd=false)
      hs.write(msg)
      assert_eq(h.digest(), hs.digest())
    }
  }
  let zeros16 = FixedArray::make(16, b'\x00').unsafe_reinterpret_as_bytes()
  for ln in [0, 1, 15, 16, 17, 63, 64, 65, 1000] {
    let msg = offline_msg_bytes(ln, 77)
    assert_eq(@poly1305.mac(zero_key, msg, simd=false), zeros16)
    assert_eq(@poly1305.mac(zero_key, msg, simd=true), zeros16)
  }
}

///|
test "offline closed-form oracle cases match scalar SIMD and unaligned views" {
  assert_eq(poly1305_offline_cases.length(), 2400)
  let offsets = [0, 1, 2, 3, 7, 8, 15, 16, 31]
  let key_offsets = [1, 3, 7, 15]
  for idx in 0..<poly1305_offline_cases.length() {
    let (sk, sm, ln, lo, hi) = poly1305_offline_cases[idx]
    let key = offline_key_bytes(sk)
    let msg = offline_msg_bytes(ln, sm)
    let exp = offline_tag_from_u64(lo, hi)
    let ts = @poly1305.mac(key, msg, simd=false)
    let tv = @poly1305.mac(key, msg, simd=true)
    assert_eq(ts.length(), 16)
    assert_eq(ts, exp)
    assert_eq(tv, exp)
    if idx % 10 == 0 {
      for off in offsets {
        let fa = FixedArray::make(off + ln + 19, b'\xA5')
        fa.blit_from_bytes(off, msg, 0, ln)
        let bb : Bytes = fa.unsafe_reinterpret_as_bytes()
        let v = bb[off:off + ln]
        assert_eq(v.length(), ln)
        assert_eq(v.start_offset(), off)
        assert_eq(@poly1305.mac(key, v, simd=false), exp)
        assert_eq(@poly1305.mac(key, v, simd=true), exp)
        if off > 0 {
          assert_eq(fa.unsafe_get(off - 1), b'\xA5', msg="left idx=\{idx}")
        }
        assert_eq(
          fa.unsafe_get(fa.length() - 1),
          b'\xA5',
          msg="idx=\{idx} off=\{off} ln=\{ln}",
        )
        assert_eq(
          fa.unsafe_get(off + ln),
          b'\xA5',
          msg="idx=\{idx} off=\{off} ln=\{ln}",
        )
      }
    }
    if idx % 20 == 0 {
      let ko = key_offsets[idx % key_offsets.length()]
      let kfa = FixedArray::make(50, b'\xA5')
      kfa.blit_from_bytes(ko, key, 0, 32)
      let kb : Bytes = kfa.unsafe_reinterpret_as_bytes()
      let kv = kb[ko:ko + 32]
      assert_eq(@poly1305.mac(kv, msg, simd=false), exp)
      assert_eq(@poly1305.mac(kv, msg, simd=true), exp)
    }
  }
}

///|
test "streaming fixed and random chunk splits with mid-stream digests match oracle" {
  let fixed_chunks = [1, 2, 7, 15, 16, 17, 31, 63, 64, 65, 127, 128, 129, 1000]
  for idx in 0..<24 {
    let (sk, sm, ln, lo, hi) = poly1305_offline_cases[idx]
    let key = offline_key_bytes(sk)
    let full = offline_msg_bytes(ln, sm)
    let exp = offline_tag_from_u64(lo, hi)
    for csize in fixed_chunks {
      for simd in [false, true] {
        let h = @poly1305.Poly1305::new(key, simd~)
        let mut pos = 0
        let mut step_idx = 0
        let mut mid_tag : Bytes? = None
        let mut mid_pos = 0
        while pos < ln {
          let rem = ln - pos
          let take = if csize < rem { csize } else { rem }
          h.write(full[pos:pos + take])
          pos += take
          step_idx += 1
          if step_idx % 3 == 0 {
            h.write(b"")
          }
          if step_idx == 5 && pos < ln {
            mid_tag = Some(h.digest())
            mid_pos = pos
            assert_eq(h.digest(), h.digest())
          }
        }
        assert_eq(h.digest(), exp)
        assert_eq(h.digest(), @poly1305.mac(key, full, simd=false))
        assert_eq(h.digest(), @poly1305.mac(key, full, simd=true))
        match mid_tag {
          Some(t) =>
            assert_eq(t, @poly1305.mac(key, full[0:mid_pos], simd=false))
          None => assert_true(true)
        }
      }
    }
  }
  for idx in 0..<160 {
    let (sk, sm, ln, lo, hi) = poly1305_offline_cases[idx *
      13 %
      poly1305_offline_cases.length()]
    let key = offline_key_bytes(sk)
    let full = offline_msg_bytes(ln, sm)
    let exp = offline_tag_from_u64(lo, hi)
    for simd in [false, true] {
      let h = @poly1305.Poly1305::new(key, simd~)
      let mut state = idx.reinterpret_as_uint() * 2654435761U + 12345U
      let mut pos = 0
      let saved_tags : Array[(Int32, Bytes)] = []
      while pos < ln {
        state = state * 1103515245U + 12345U
        let take = (state % 300U).reinterpret_as_int() + 1
        let end = if pos + take < ln { pos + take } else { ln }
        h.write(full[pos:end])
        pos = end
        if state % 7U == 0U {
          h.write(full[pos:pos])
        }
        if state % 5U == 0U {
          let t = h.digest()
          assert_eq(t, h.digest())
          saved_tags.push((pos, t))
        }
      }
      assert_eq(h.digest(), exp)
      for entry in saved_tags {
        let (p, t) = entry
        assert_eq(t, @poly1305.mac(key, full[0:p], simd=false))
      }
    }
  }
}

///|
test "digest non-consuming copy independence reset and aliasing semantics" {
  let key = poly_hex_to_bytes(
    "85d6be7857556d337f4452fe42d506a80103808afb0db2fd4abff6af4149f51b",
  )
  let part1 = offline_msg_bytes(137, 11)
  let part2 = offline_msg_bytes(211, 22)
  let joined12 = concat_byte_views(part1, part2)
  for simd in [false, true] {
    let a = @poly1305.Poly1305::new(key, simd~)
    a.write(part1)
    let d1 = a.digest()
    let d2 = a.digest()
    assert_eq(d1, d2)
    assert_true(!physical_equal(d1, d2))
    assert_eq(d1, @poly1305.mac(key, part1, simd=false))
    let c = a.copy()
    assert_true(!physical_equal(a, c))
    a.write(part2)
    c.write(part2[0:17])
    assert_eq(a.digest(), @poly1305.mac(key, joined12, simd=false))
    let c_expected = concat_byte_views(part1, part2[0:17])
    assert_eq(c.digest(), @poly1305.mac(key, c_expected, simd=false))
    assert_eq(d1, @poly1305.mac(key, part1, simd=false))
    c.reset()
    assert_eq(c.digest(), key[16:32].to_owned())
    assert_eq(c.digest(), @poly1305.mac(key, b"", simd=false))
    assert_eq(a.digest(), @poly1305.mac(key, joined12, simd=false))
    let alias_a = a
    alias_a.write(b"!")
    let ab = concat_byte_views(joined12, b"!")
    assert_eq(a.digest(), @poly1305.mac(key, ab, simd=false))
    a.reset()
    assert_eq(a.digest(), @poly1305.mac(key, b"", simd=false))
    let big = offline_msg_bytes(5000, 99)
    a.write(big)
    assert_eq(a.digest(), @poly1305.mac(key, big, simd=false))
    assert_eq(a.digest(), a.digest())
  }
}

///|
test "key schedule copied immediately and tag never aliases caller buffers" {
  let fa = FixedArray::make(36, b'\xA5')
  for i in 0..<32 {
    fa[i + 2] = ((i * 19 + 7) & 0xFF).to_byte()
  }
  let kb : Bytes = fa.unsafe_reinterpret_as_bytes()
  let kview = kb[2:34]
  let msg = offline_msg_bytes(300, 5)
  let h = @poly1305.Poly1305::new(kview, simd=true)
  h.write(msg)
  let expected_before = @poly1305.mac(kview, msg, simd=false)
  let t_before = h.digest()
  assert_eq(t_before, expected_before)
  fa[2] = (fa[2].to_uint() ^ 0xFF).to_byte()
  fa[18] = (fa[18].to_uint() ^ 0x55).to_byte()
  fa[33] = (fa[33].to_uint() ^ 0x01).to_byte()
  assert_eq(h.digest(), t_before)
  let fresh_after = @poly1305.mac(kview, msg, simd=false)
  assert_true(fresh_after != t_before)

  let ifa = FixedArray::make(64, b'\x11')
  let ib : Bytes = ifa.unsafe_reinterpret_as_bytes()
  let expected_tag = @poly1305.mac(kview, ib[0:64], simd=false)
  let tag = @poly1305.mac(kview, ib[0:64], simd=true)
  assert_eq(tag, expected_tag)
  for i in 0..<64 {
    ifa[i] = b'\xFF'
  }
  assert_eq(tag, expected_tag)
  assert_true(@poly1305.mac(kview, ib[0:64], simd=false) != tag)
}

///|
test "upstream donna self test 2 nested 256-tag streaming MAC matches" {
  let total_key = poly_hex_to_bytes(
    "01020304050607fffefdfcfbfaf9ffffffffffffffffffffffffffff00000000",
  )
  let expected_total = poly_hex_to_bytes("64afe2e8d6ad7bbdd287f97c44623d39")
  for simd in [false, true] {
    let tp = @poly1305.Poly1305::new(total_key, simd~)
    for i in 0..<256 {
      let kfa = FixedArray::make(32, i.to_byte())
      let kbytes : Bytes = kfa.unsafe_reinterpret_as_bytes()
      let mfa = FixedArray::make(i, i.to_byte())
      let mbytes : Bytes = mfa.unsafe_reinterpret_as_bytes()
      let inner = @poly1305.mac(kbytes, mbytes, simd~)
      assert_eq(inner, @poly1305.mac(kbytes, mbytes, simd=false))
      tp.write(inner)
    }
    assert_eq(tp.digest(), expected_total)
  }
}

///|
test "large offline cases up to 1 MiB match scalar SIMD and streaming" {
  assert_true(poly1305_large_cases.length() >= 5)
  for entry in poly1305_large_cases {
    let (sk, sm, ln, lo, hi) = entry
    let key = offline_key_bytes(sk)
    let msg = offline_msg_bytes(ln, sm)
    let exp = offline_tag_from_u64(lo, hi)
    assert_eq(@poly1305.mac(key, msg, simd=false), exp)
    assert_eq(@poly1305.mac(key, msg, simd=true), exp)
    assert_eq(@poly1305.mac(key, msg), exp)
    for simd in [false, true] {
      for csize in [4096, 65536] {
        let h = @poly1305.Poly1305::new(key, simd~)
        let mut pos = 0
        while pos < ln {
          let rem = ln - pos
          let take = if csize < rem { csize } else { rem }
          h.write(msg[pos:pos + take])
          pos += take
        }
        assert_eq(h.digest(), exp)
      }
    }
  }
}

///|
test "invalid key lengths raise exact InvalidKeyLength with Eq and Show" {
  let bad_lengths = [0, 1, 15, 16, 31, 33, 64]
  for k in bad_lengths {
    let backing = FixedArray::make(k + 10, b'\x42')
    let bb : Bytes = backing.unsafe_reinterpret_as_bytes()
    let kv = bb[5:5 + k]
    for simd in [false, true] {
      let e_mac = capture_poly_err(fn() -> Unit raise @poly1305.Poly1305Error {
        ignore(@poly1305.mac(kv, b"message", simd~))
      })
      assert_eq(e_mac, Some(@poly1305.InvalidKeyLength(length=k)))
      match e_mac {
        Some(@poly1305.InvalidKeyLength(length=l)) => assert_eq(l, k)
        None => fail("expected InvalidKeyLength from mac")
      }
      let e_new = capture_poly_err(fn() -> Unit raise @poly1305.Poly1305Error {
        ignore(@poly1305.Poly1305::new(kv, simd~))
      })
      assert_eq(e_new, Some(@poly1305.InvalidKeyLength(length=k)))
      match e_new {
        Some(err) => {
          assert_eq(err, @poly1305.InvalidKeyLength(length=k))
          assert_eq(
            err.to_string(),
            "poly1305: invalid key length \{k}; expected 32 bytes",
          )
          assert_true(err.to_string().length() > 0)
        }
        None => fail("expected InvalidKeyLength from Poly1305::new")
      }
    }
  }
  assert_eq(
    @poly1305.InvalidKeyLength(length=5),
    @poly1305.InvalidKeyLength(length=5),
  )
  assert_true(
    @poly1305.InvalidKeyLength(length=5) != @poly1305.InvalidKeyLength(length=6),
  )
}
