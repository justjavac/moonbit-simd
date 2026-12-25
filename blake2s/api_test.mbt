///|
/// Decodes one lowercase ASCII hex code unit into its integer value `0..15`.
fn test_hex_digit(c : UInt16) -> Int32 {
  let v = c.to_int()
  if v >= 97 {
    v - 87
  } else {
    v - 48
  }
}

///|
/// Decodes an even-length lowercase hex string into freshly allocated `Bytes`.
fn test_unhex(s : String) -> Bytes {
  let n = s.length() / 2
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    let v = (test_hex_digit(s[i * 2]) << 4) | test_hex_digit(s[i * 2 + 1])
    out.unsafe_set(i, v.to_byte())
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Closed-form deterministic message bytes matching `gen_vectors.py` `make_msg`.
fn test_pattern_msg(n : Int32, seed : Int32) -> Bytes {
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    out[i] = ((i * 131 + i / 37 * 17 + i % 251 * 13 + seed * 29) & 0xFF).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Closed-form deterministic key bytes matching `gen_vectors.py` `make_key`.
fn test_pattern_key(klen : Int32, seed : Int32) -> Bytes {
  let out = FixedArray::make(klen, b'\x00')
  for i in 0..<klen {
    out[i] = ((i * 73 + klen * 19 + i % 13 * 5 + seed * 7) & 0xFF).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Deterministic LCG byte buffer with fresh local state per call (`UInt32` wrapping).
fn test_lcg_bytes(n : Int32, seed : UInt32) -> Bytes {
  let out = FixedArray::make(n, b'\x00')
  let mut st = seed
  for i in 0..<n {
    st = st * 1664525U + 1013904223U
    out[i] = (st >> 24).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Runs a `Blake2sError`-raising action and captures its error if raised.
fn capture_blake2s_error(
  f : () -> Unit raise @blake2s.Blake2sError,
) -> @blake2s.Blake2sError? {
  try f() catch {
    err => Some(err)
  } noraise {
    _ => None
  }
}

///|
/// Writes `data` to `h` in fixed `chunk`-byte slices plus interspersed empty writes.
fn write_test_chunks(
  h : @blake2s.Blake2s,
  data : BytesView,
  chunk : Int32,
) -> Unit {
  let n = data.length()
  let mut pos = 0
  let mut count = 0
  while pos < n {
    let stop = if pos + chunk < n { pos + chunk } else { n }
    h.write(data[pos:stop])
    if count % 3 == 1 {
      h.write(b"")
    }
    pos = stop
    count += 1
  }
  h.write(b"")
}

///|
test "named official vectors match Python hashlib hex on every path" {
  assert_eq(named_vectors.length(), 14)
  for item in named_vectors {
    let (_, out_len, kh, mh, eh) = item
    let key = test_unhex(kh)
    let msg = test_unhex(mh)
    let exp = test_unhex(eh)
    assert_eq(key.length(), kh.length() / 2)
    assert_eq(exp.length(), out_len)
    assert_eq(try! @blake2s.hash(msg, out_len~, key~, simd=false), exp)
    assert_eq(try! @blake2s.hash(msg, out_len~, key~, simd=true), exp)
    assert_eq(try! @blake2s.hash(msg, out_len~, key~), exp)
    assert_eq(
      try! @blake2s.hash(msg, out_len~),
      try! @blake2s.hash(msg, out_len~, key=b""),
    )
    for chunk in [1, 7, 63, 64, 65] {
      for simd in [false, true] {
        let h = try! @blake2s.Blake2s::new(out_len~, key~, simd~)
        write_test_chunks(h, msg, chunk)
        assert_eq(h.digest(), exp)
      }
    }
  }
}

///|
test "official sequential 256 KAT vectors match Python hashlib blake2s-256" {
  assert_eq(official_kat_hex.length(), 256)
  assert_eq(unkeyed_seq_kat_hex.length(), 256)
  let kbuf = FixedArray::make(32, b'\x00')
  for i in 0..<32 {
    kbuf[i] = i.to_byte()
  }
  let key : Bytes = kbuf.unsafe_reinterpret_as_bytes()
  let mbuf = FixedArray::make(256, b'\x00')
  for i in 0..<256 {
    mbuf[i] = i.to_byte()
  }
  let msg : Bytes = mbuf.unsafe_reinterpret_as_bytes()
  for n in 0..<256 {
    let exp = test_unhex(official_kat_hex[n])
    let exp_unkeyed = test_unhex(unkeyed_seq_kat_hex[n])
    let view = msg[0:n]
    assert_eq(try! @blake2s.hash(view, simd=false), exp_unkeyed)
    assert_eq(try! @blake2s.hash(view, simd=true), exp_unkeyed)
    assert_eq(try! @blake2s.hash(view, key~, simd=false), exp)
    assert_eq(try! @blake2s.hash(view, key~, simd=true), exp)
    let h1 = try! @blake2s.Blake2s::new(key~, simd=false)
    let h2 = try! @blake2s.Blake2s::new(key~, simd=true)
    write_test_chunks(h1, view, 17)
    write_test_chunks(h2, view, 64)
    assert_eq(h1.digest(), exp)
    assert_eq(h2.digest(), exp)
  }
}

///|
test "closed-form Python oracle sweep covers exhaustive small and boundary lengths" {
  assert_eq(kat_vectors.length(), 3407)
  let offsets = [0, 1, 2, 3, 7, 15, 16, 31]
  let chunks = [1, 2, 3, 7, 16, 63, 64, 65, 127, 128, 129]
  let max_len : Int32 = 151000
  let mstore = FixedArray::make(max_len + 64, b'\xA5')
  let mbytes : Bytes = mstore.unsafe_reinterpret_as_bytes()
  let kstore = FixedArray::make(80, b'\x5A')
  let kbytes : Bytes = kstore.unsafe_reinterpret_as_bytes()
  let mut seen_out1 = 0
  let mut seen_out31 = 0
  let mut seen_key32 = 0
  for idx in 0..<kat_vectors.length() {
    let (out_len, key_len, msg_len, seed, hex) = kat_vectors[idx]
    if out_len == 1 {
      seen_out1 += 1
    }
    if out_len == 31 {
      seen_out31 += 1
    }
    if key_len == 32 {
      seen_key32 += 1
    }
    assert_true(out_len >= 1 && out_len <= 32)
    assert_true(key_len >= 0 && key_len <= 32)
    assert_true(msg_len >= 0 && msg_len <= max_len)
    let exp = test_unhex(hex)
    assert_eq(exp.length(), out_len)
    let msg = test_pattern_msg(msg_len, seed)
    let key = test_pattern_key(key_len, seed)
    let rs = try! @blake2s.hash(msg, out_len~, key~, simd=false)
    let rv = try! @blake2s.hash(msg, out_len~, key~, simd=true)
    assert_eq(rs.length(), out_len)
    assert_eq(rs, exp)
    assert_eq(rv, exp)

    // Unaligned input view inside sentinel-padded backing storage.
    let off = offsets[idx % offsets.length()]
    mstore.blit_from_bytes(off, msg, 0, msg_len)
    if off > 0 {
      mstore[off - 1] = b'\xA5'
    }
    mstore[off + msg_len] = b'\xC3'
    let mview = mbytes[off:off + msg_len]
    assert_eq(mview.start_offset(), off)
    assert_eq(mview.length(), msg_len)

    // Unaligned key view (or zero-length subview with non-zero start offset).
    let koff = idx % 16
    kstore.blit_from_bytes(koff, key, 0, key_len)
    if koff > 0 {
      kstore[koff - 1] = b'\x5A'
    }
    kstore[koff + key_len] = b'\x3C'
    let kview = kbytes[koff:koff + key_len]
    assert_eq(kview.start_offset(), koff)
    assert_eq(kview.length(), key_len)
    assert_eq(try! @blake2s.hash(mview, out_len~, key=kview, simd=false), exp)
    assert_eq(try! @blake2s.hash(mview, out_len~, key=kview, simd=true), exp)

    // Streaming across rotating chunk sizes on both modes.
    let h1 = try! @blake2s.Blake2s::new(out_len~, key=kview, simd=false)
    let h2 = try! @blake2s.Blake2s::new(out_len~, key=kview, simd=true)
    let c1 = chunks[idx % chunks.length()]
    let c2 = chunks[(idx + 5) % chunks.length()]
    write_test_chunks(h1, mview, c1)
    write_test_chunks(h2, mview, c2)
    assert_eq(h1.digest(), exp)
    assert_eq(h2.digest(), exp)

    // Canary and input non-mutation checks (constant-time O(1) per iteration).
    assert_eq(mstore[off + msg_len], b'\xC3')
    assert_eq(kstore[koff + key_len], b'\x3C')
    if off > 0 {
      assert_eq(mstore[off - 1], b'\xA5')
    }
    if koff > 0 {
      assert_eq(kstore[koff - 1], b'\x5A')
    }
    if idx % 25 == 0 {
      assert_eq(msg, test_pattern_msg(msg_len, seed))
    }
  }
  assert_true(seen_out1 > 10)
  assert_true(seen_out31 > 10)
  assert_true(seen_key32 > 100)
}

///|
test "every digest length 1..=32 and every key length 0..=32 at boundary sizes" {
  let mlens = [0, 1, 63, 64, 65, 127, 128, 129]
  for out_len in 1..<=32 {
    for key_len in 0..<=32 {
      let ml = mlens[(out_len + key_len) % mlens.length()]
      let msg = test_lcg_bytes(
        ml,
        (out_len * 131 + key_len).reinterpret_as_uint(),
      )
      let key = test_lcg_bytes(
        key_len,
        (out_len * 17 + key_len * 7 + 1).reinterpret_as_uint(),
      )
      let exp = try! @blake2s.hash(msg, out_len~, key~, simd=false)
      assert_eq(exp.length(), out_len)
      assert_eq(try! @blake2s.hash(msg, out_len~, key~, simd=true), exp)
      let h = try! @blake2s.Blake2s::new(out_len~, key~, simd=true)
      write_test_chunks(h, msg, 63)
      assert_eq(h.digest(), exp)
    }
  }
}

///|
test "fixed and random streaming chunk splits with zero-length writes" {
  let lengths = [
    0, 1, 2, 3, 31, 63, 64, 65, 66, 127, 128, 129, 191, 192, 193, 255, 256, 257,
    1024, 4097,
  ]
  let chunks = [1, 2, 3, 7, 16, 64, 65, 127, 128, 129]
  let key_lens = [0, 1, 16, 32]
  for ml in lengths {
    let msg = test_lcg_bytes(ml, (ml * 19 + 7).reinterpret_as_uint())
    for kl in key_lens {
      let key = test_lcg_bytes(kl, (kl * 31 + 11).reinterpret_as_uint())
      let out_len = [1, 7, 16, 24, 31, 32][ml % 6]
      let ref_tag = try! @blake2s.hash(msg, out_len~, key~, simd=false)
      for c in [chunks[ml % 10], chunks[(ml + 4) % 10], chunks[(ml + 7) % 10]] {
        for simd in [false, true] {
          let h = try! @blake2s.Blake2s::new(out_len~, key~, simd~)
          write_test_chunks(h, msg, c)
          assert_eq(h.digest(), ref_tag)
          assert_eq(h.digest(), ref_tag)
        }
      }
      // Random chunk splits with frequent empty writes.
      for simd in [false, true] {
        let h = try! @blake2s.Blake2s::new(out_len~, key~, simd~)
        let mut state = (ml * 65537 + kl * 131 + out_len).reinterpret_as_uint()
        let mut pos = 0
        while pos < ml {
          state = state * 1664525U + 1013904223U
          let step = ((state >> 24) % 211U).reinterpret_as_int()
          let stop = if pos + step < ml { pos + step } else { ml }
          h.write(msg[pos:stop])
          h.write(b"")
          pos = stop
        }
        assert_eq(h.digest(), ref_tag)
      }
    }
  }
}

///|
test "non-consuming digest after every byte prefix and output non-aliasing" {
  for key in [b"", test_lcg_bytes(16, 42), test_lcg_bytes(32, 43)] {
    for out_len in [7, 16, 32] {
      for simd in [false, true] {
        let msg = test_lcg_bytes(300, (987 + out_len).reinterpret_as_uint())
        let h = try! @blake2s.Blake2s::new(out_len~, key~, simd~)
        assert_eq(h.digest(), try! @blake2s.hash(b"", out_len~, key~))
        for pos in 1..<=300 {
          h.write(msg[pos - 1:pos])
          let d1 = h.digest()
          let d2 = h.digest()
          let exp = try! @blake2s.hash(msg[:pos], out_len~, key~)
          assert_eq(d1.length(), out_len)
          assert_eq(d1, exp)
          assert_eq(d2, exp)
          if pos == 128 {
            h.write(b"more")
            assert_eq(d1, exp)
            assert_eq(d2, exp)
            break
          }
        }
      }
    }
  }
}

///|
test "non-consuming digest of prefixes up to 300 without early stop" {
  let key = test_lcg_bytes(32, 77)
  let msg = test_lcg_bytes(300, 1234)
  for simd in [false, true] {
    let h = try! @blake2s.Blake2s::new(key~, simd~)
    for pos in 1..<=300 {
      h.write(msg[pos - 1:pos])
      if pos % 7 == 0 ||
        pos <= 5 ||
        pos == 63 ||
        pos == 64 ||
        pos == 65 ||
        pos == 128 ||
        pos == 129 {
        assert_eq(h.digest(), try! @blake2s.hash(msg[:pos], key~))
      }
    }
    assert_eq(h.digest(), try! @blake2s.hash(msg, key~))
  }
}

///|
test "reset restores exact post-new state for unkeyed and keyed hashers" {
  for
    key in [
      b"",
      test_lcg_bytes(1, 5),
      test_lcg_bytes(16, 6),
      test_lcg_bytes(32, 7),
    ] {
    for out_len in [13, 32] {
      for simd in [false, true] {
        let h = try! @blake2s.Blake2s::new(out_len~, key~, simd~)
        let empty_tag = try! @blake2s.hash(b"", out_len~, key~)
        assert_eq(h.digest(), empty_tag)
        h.write(b"short")
        h.reset()
        assert_eq(h.digest(), empty_tag)
        h.write(test_lcg_bytes(500, 99))
        ignore(h.digest())
        h.reset()
        assert_eq(h.digest(), empty_tag)
        let next = test_lcg_bytes(192, 123)
        h.write(next)
        assert_eq(h.digest(), try! @blake2s.hash(next, out_len~, key~))
        // Exact block multiple then reset.
        h.write(next)
        h.reset()
        h.write(b"\x00")
        assert_eq(h.digest(), try! @blake2s.hash(b"\x00", out_len~, key~))
      }
    }
  }
}

///|
test "assignment aliases share state while copy is deeply independent" {
  let key = b"0123456789abcdef0123456789abcdef"
  let a = try! @blake2s.Blake2s::new(out_len=24, key~, simd=true)
  let alias_h = a
  a.write(b"abc")
  assert_eq(alias_h.digest(), try! @blake2s.hash(b"abc", out_len=24, key~))
  alias_h.write(b"def")
  assert_eq(a.digest(), try! @blake2s.hash(b"abcdef", out_len=24, key~))
  alias_h.reset()
  assert_eq(a.digest(), try! @blake2s.hash(b"", out_len=24, key~))

  for prefix_len in [0, 1, 63, 64, 65, 200, 1000] {
    let prefix = test_lcg_bytes(
      prefix_len,
      (prefix_len + 10).reinterpret_as_uint(),
    )
    for simd in [false, true] {
      let h = try! @blake2s.Blake2s::new(key~, simd~)
      h.write(prefix)
      let c = h.copy()
      assert_false(physical_equal(h, c))
      h.write(b"-left-branch")
      c.write(b"-right-branch")
      assert_eq(
        h.digest(),
        try! @blake2s.hash(concat_two(prefix, b"-left-branch"), key~),
      )
      assert_eq(
        c.digest(),
        try! @blake2s.hash(concat_two(prefix, b"-right-branch"), key~),
      )
      h.reset()
      assert_eq(h.digest(), try! @blake2s.hash(b"", key~))
      assert_eq(
        c.digest(),
        try! @blake2s.hash(concat_two(prefix, b"-right-branch"), key~),
      )
      c.reset()
      assert_eq(c.digest(), try! @blake2s.hash(b"", key~))
    }
  }
}

///|
/// Concatenates two `Bytes` values into freshly allocated `Bytes`.
fn concat_two(a : Bytes, b : Bytes) -> Bytes {
  let out = FixedArray::make(a.length() + b.length(), b'\x00')
  out.blit_from_bytes(0, a, 0, a.length())
  out.blit_from_bytes(a.length(), b, 0, b.length())
  out.unsafe_reinterpret_as_bytes()
}

///|
test "caller key backing mutation after new and copy never affects hashers" {
  let original_key = test_lcg_bytes(32, 4242)
  for key_off in [0, 1, 7, 15] {
    let key_storage = FixedArray::make(key_off + 40, b'\x00')
    key_storage.blit_from_bytes(key_off, original_key, 0, 32)
    let key_bytes : Bytes = key_storage.unsafe_reinterpret_as_bytes()
    let key_view = key_bytes[key_off:key_off + 32]
    assert_eq(key_view.start_offset(), key_off)
    for simd in [false, true] {
      let h = try! @blake2s.Blake2s::new(out_len=32, key=key_view, simd~)
      let c = h.copy()
      h.write(b"prefix-")
      c.write(b"prefix-")
      for i in 0..<key_storage.length() {
        key_storage[i] = b'\xff'
      }
      let suffix = b"message"
      h.write(suffix)
      c.write(suffix)
      let expected = try! @blake2s.hash(
        b"prefix-message",
        key=original_key,
        simd=false,
      )
      assert_eq(h.digest(), expected)
      assert_eq(c.digest(), expected)
      h.reset()
      assert_eq(h.digest(), try! @blake2s.hash(b"", key=original_key))
      assert_eq(c.digest(), expected)
      // Restore storage for next simd iteration.
      for i in 0..<key_storage.length() {
        key_storage[i] = b'\x00'
      }
      key_storage.blit_from_bytes(key_off, original_key, 0, 32)
    }
  }
}

///|
test "input bytes and canary sentinels are never mutated or retained" {
  for ml in [0, 1, 63, 64, 65, 200, 1025] {
    let raw = FixedArray::make(ml + 64, b'\xA5')
    for i in 0..<ml {
      raw[13 + i] = ((i * 37 + 11) & 0xFF).to_byte()
    }
    let before : Bytes = raw.unsafe_reinterpret_as_bytes()
    let snapshot_fa = FixedArray::make(before.length(), b'\x00')
    snapshot_fa.blit_from_bytes(0, before, 0, before.length())
    let snapshot : Bytes = snapshot_fa.unsafe_reinterpret_as_bytes()
    let view = before[13:13 + ml]
    for simd in [false, true] {
      let d = try! @blake2s.hash(view, simd~)
      let exp = try! @blake2s.hash(view, simd=false)
      assert_eq(d.length(), 32)
      assert_eq(d, exp)
      let h = try! @blake2s.Blake2s::new(simd~)
      h.write(view)
      assert_eq(h.digest(), exp)
      assert_eq(before, snapshot)
      for i in 0..<raw.length() {
        raw[i] = b'\x11'
      }
      assert_eq(d, exp)
      for i in 0..<raw.length() {
        raw[i] = snapshot[i]
      }
      assert_eq(before, snapshot)
      assert_eq(h.digest(), exp)
    }
    assert_eq(before, snapshot)
  }
}

///|
test "zero-length non-zero-offset key view selects unkeyed BLAKE2s" {
  let backing = b"abcd"
  let zkey = backing[2:2]
  assert_eq(zkey.length(), 0)
  assert_eq(zkey.start_offset(), 2)
  assert_eq(
    try! @blake2s.hash(b"abc", key=zkey),
    try! @blake2s.hash(b"abc", key=b""),
  )
  let h = try! @blake2s.Blake2s::new(key=zkey)
  h.reset()
  h.write(b"abc")
  assert_eq(h.digest(), try! @blake2s.hash(b"abc"))
}

///|
test "unaligned key and input offsets 0 through 15 agree with one-shot" {
  for off in 0..<16 {
    for kl in [0, 1, 15, 16, 31, 32] {
      let key_raw = FixedArray::make(kl + 40, b'\x00')
      for i in 0..<kl {
        key_raw[off + i] = ((i * 29 + kl) & 0xFF).to_byte()
      }
      let key = key_raw.unsafe_reinterpret_as_bytes()[off:off + kl]
      for ml in [0, 1, 63, 64, 65, 127, 128, 129, 257] {
        let msg = test_lcg_bytes(
          ml,
          (off * 100 + kl * 3 + ml).reinterpret_as_uint(),
        )
        let exp = try! @blake2s.hash(msg, out_len=28, key~, simd=false)
        let msg_raw = FixedArray::make(ml + 48, b'\x7F')
        msg_raw.blit_from_bytes(off, msg, 0, ml)
        let mview = msg_raw.unsafe_reinterpret_as_bytes()[off:off + ml]
        for simd in [false, true] {
          assert_eq(try! @blake2s.hash(mview, out_len=28, key~, simd~), exp)
          let h = try! @blake2s.Blake2s::new(out_len=28, key~, simd~)
          write_test_chunks(h, mview, 13)
          assert_eq(h.digest(), exp)
        }
      }
    }
  }
}

///|
test "error variants fields Show strings and exact validation precedence" {
  for bad_len in [-100, -1, 0, 33, 34, 64, 1000] {
    for simd in [false, true] {
      let e1 = capture_blake2s_error(fn() -> Unit raise @blake2s.Blake2sError {
        ignore(@blake2s.hash(b"abc", out_len=bad_len, simd~))
      })
      let expected1 : @blake2s.Blake2sError? = Some(
        @blake2s.InvalidOutputLength(length=bad_len),
      )
      assert_eq(e1, expected1)
      assert_true(e1 == Some(@blake2s.InvalidOutputLength(length=bad_len)))
      assert_false(e1 == Some(@blake2s.InvalidKeyLength(length=bad_len)))
      match e1 {
        Some(@blake2s.InvalidOutputLength(length=l)) => assert_eq(l, bad_len)
        _ => fail("expected InvalidOutputLength")
      }
      let shown = match e1 {
        Some(err) => err.to_string()
        None => "none"
      }
      assert_eq(
        shown,
        "blake2s: invalid output length \{bad_len}; expected 1..=32 bytes",
      )
      let e2 = capture_blake2s_error(fn() -> Unit raise @blake2s.Blake2sError {
        ignore(@blake2s.Blake2s::new(out_len=bad_len, simd~))
      })
      assert_eq(e2, expected1)
    }
  }
  let big_key = FixedArray::make(64, b'\x55').unsafe_reinterpret_as_bytes()
  for bad_kl in [33, 34, 64] {
    for simd in [false, true] {
      let kview = big_key[:bad_kl]
      let e1 = capture_blake2s_error(fn() -> Unit raise @blake2s.Blake2sError {
        ignore(@blake2s.hash(b"payload", out_len=32, key=kview, simd~))
      })
      assert_eq(e1, Some(@blake2s.InvalidKeyLength(length=bad_kl)))
      match e1 {
        Some(@blake2s.InvalidKeyLength(length=l)) => assert_eq(l, bad_kl)
        _ => fail("expected InvalidKeyLength")
      }
      match e1 {
        Some(err) =>
          assert_eq(
            err.to_string(),
            "blake2s: invalid key length \{bad_kl}; expected 0..=32 bytes",
          )
        None => fail("missing error")
      }
      let e2 = capture_blake2s_error(fn() -> Unit raise @blake2s.Blake2sError {
        ignore(@blake2s.Blake2s::new(key=kview, simd~))
      })
      assert_eq(e2, Some(@blake2s.InvalidKeyLength(length=bad_kl)))
    }
  }
  // Precedence: invalid out_len wins over invalid key length on both APIs.
  for bad_out in [-1, 0, 33, 64] {
    let e_hash = capture_blake2s_error(fn() -> Unit raise @blake2s.Blake2sError {
      ignore(@blake2s.hash(b"input", out_len=bad_out, key=big_key))
    })
    assert_eq(e_hash, Some(@blake2s.InvalidOutputLength(length=bad_out)))
    let e_new = capture_blake2s_error(fn() -> Unit raise @blake2s.Blake2sError {
      ignore(@blake2s.Blake2s::new(out_len=bad_out, key=big_key))
    })
    assert_eq(e_new, Some(@blake2s.InvalidOutputLength(length=bad_out)))
  }
  assert_eq(
    capture_blake2s_error(fn() -> Unit raise @blake2s.Blake2sError {
      ignore(@blake2s.hash(b"", out_len=1))
    }),
    None,
  )
  // Valid extremes still construct and hash after errors.
  assert_eq(try! @blake2s.hash(b"x", out_len=1).length(), 1)
  assert_eq(try! @blake2s.hash(b"x", out_len=32, key=big_key[:32]).length(), 32)
}
