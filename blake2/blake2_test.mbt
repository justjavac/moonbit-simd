///|
/// Runs a raising `Blake2Error` action and captures its error, if any.
fn capture_blake2_error(
  f : () -> Unit raise @blake2.Blake2Error,
) -> @blake2.Blake2Error? {
  try f() catch {
    err => Some(err)
  } noraise {
    _ => None
  }
}

///|
/// Formats an optional `Blake2Error` via `to_string` (or `"none"`).
fn blake2_err_string(e : @blake2.Blake2Error?) -> String {
  match e {
    Some(err) => err.to_string()
    None => "none"
  }
}

///|
/// Deterministic byte buffer generator independent of package code.
fn test_bytes(n : Int32, seed : Int32) -> Bytes {
  let buf = FixedArray::make(n, b'\x00')
  let mut s = (seed & 0x7fffffff).to_uint64()
  for i in 0..<n {
    s = (s * 6364136223846793005UL + 1442695040888963407UL) &
      0xffffffffffffffffUL
    buf[i] = ((s >> 33) & 0xffUL).to_byte()
  }
  buf.unsafe_reinterpret_as_bytes()
}

///|
/// Feeds `data` into `h` in fixed `chunk`-byte slices plus trailing slice.
fn write_in_chunks(h : @blake2.Hasher, data : BytesView, chunk : Int32) -> Unit {
  let n = data.length()
  let mut pos = 0
  while n - pos > chunk {
    h.write(data[pos:pos + chunk])
    pos += chunk
  }
  h.write(data[pos:n])
}

///|
/// Concatenates two byte slices into freshly allocated `Bytes`.
fn concat_bytes(a : Bytes, b : Bytes) -> Bytes {
  let out = FixedArray::make(a.length() + b.length(), b'\x00')
  out.blit_from_bytes(0, a, 0, a.length())
  out.blit_from_bytes(a.length(), b, 0, b.length())
  out.unsafe_reinterpret_as_bytes()
}

///|
test "explicit prompt length digest key and chunk grids agree across simd and streaming" {
  let lengths = [0, 1, 63, 64, 65, 127, 128, 129, 255, 256, 257, 1024, 4096]
  let digest_lens = [1, 16, 20, 28, 32, 48, 64]
  let key_lens = [0, 1, 16, 32, 64]
  let chunks = [1, 2, 7, 63, 64, 127, 128, 129, 1000]
  let mut case_no = 0
  for ml in lengths {
    let msg = test_bytes(ml, ml * 31 + 5)
    for kl in key_lens {
      let key = test_bytes(kl, kl * 17 + 99)
      for dl in digest_lens {
        let ref_s = try! @blake2.hash(msg[:], length=dl, key=key[:], simd=false)
        let ref_v = try! @blake2.hash(msg[:], length=dl, key=key[:], simd=true)
        assert_eq(ref_s, ref_v)
        assert_eq(ref_s.length(), dl)
        let chunk = chunks[case_no % chunks.length()]
        for simd in [false, true] {
          let h = try! @blake2.Hasher::new(length=dl, key=key[:], simd~)
          write_in_chunks(h, msg[:], chunk)
          assert_eq(h.digest(), ref_s)
        }
        case_no += 1
      }
    }
  }
}

///|
test "every tail length 0 through 299 with many chunk sizes and keys" {
  for ml in 0..<300 {
    let msg = test_bytes(ml, ml + 1234)
    let key_len = [0, 1, 63, 64][ml % 4]
    let key = test_bytes(key_len, ml + 77)
    let dl = [1, 20, 32, 48, 64][ml % 5]
    let expected = try! @blake2.hash(msg[:], length=dl, key=key[:])
    assert_eq(
      try! @blake2.hash(msg[:], length=dl, key=key[:], simd=false),
      expected,
    )
    for chunk in [1, 2, 3, 7, 63, 64, 127, 128, 129, 1000] {
      for simd in [false, true] {
        let h = try! @blake2.Hasher::new(length=dl, key=key[:], simd~)
        write_in_chunks(h, msg[:], chunk)
        assert_eq(h.digest(), expected)
      }
    }
  }
}

///|
test "unaligned view offsets 0 through 31 hash exactly the view bytes" {
  for off in 0..<32 {
    for ml in [0, 1, 63, 64, 65, 127, 128, 129, 255, 257, 1000] {
      let raw = test_bytes(ml + 64, ml * 13 + off * 101)
      let view = raw[off:off + ml]
      assert_eq(view.start_offset(), off)
      assert_eq(
        try! @blake2.hash(view, length=48, simd=true),
        try! @blake2.hash(view, length=48, simd=false),
      )
      for key_len in [0, 32] {
        let key = test_bytes(key_len, key_len + 11)
        let kraw = test_bytes(key_len + 16, key_len + 300)
        let kview = kraw[key_len % 5:key_len % 5 + key_len]
        for simd in [false, true] {
          assert_eq(
            try! @blake2.hash(view, length=48, key=kview, simd~),
            try! @blake2.hash(view, length=48, key=kview, simd=false),
          )
          assert_eq(
            try! @blake2.hash(view, length=48, key=key[:], simd~),
            try! @blake2.hash(view, length=48, key=key[:], simd=false),
          )
        }
      }
    }
  }
}

///|
test "random chunk splits with empty writes interleaved" {
  let total_lens = []
  for i in 0..<700 {
    total_lens.push(i)
  }
  total_lens.push(700)
  total_lens.push(4096)
  total_lens.push(10000)
  for ml in total_lens {
    let msg = test_bytes(ml, ml * 7 + 3)
    let key_len = [0, 1, 16, 64][ml % 4]
    let key = test_bytes(key_len, ml + 5)
    let dl = [16, 32, 64][ml % 3]
    let expected = try! @blake2.hash(msg[:], length=dl, key=key[:], simd=false)
    for simd in [false, true] {
      let h = try! @blake2.Hasher::new(length=dl, key=key[:], simd~)
      let mut state = (ml * 1234567 + 8910).to_uint64()
      let mut pos = 0
      while pos < ml {
        state = state * 6364136223846793005UL + 1UL
        let want = ((state >> 32) % 250UL).to_int() + 1
        let mut take = want
        if ml - pos < take {
          take = ml - pos
        }
        h.write(msg[pos:pos + take])
        h.write(b"")
        pos += take
      }
      h.write(b"")
      assert_eq(h.digest(), expected)
      assert_eq(
        h.digest(),
        try! @blake2.hash(msg[:], length=dl, key=key[:], simd=true),
      )
    }
  }
}

///|
test "non-consuming digest is idempotent and subsequent writes continue cleanly" {
  for key_len in [0, 1, 32, 64] {
    let key = test_bytes(key_len, key_len + 42)
    for dl in [1, 28, 32, 64] {
      for simd in [false, true] {
        let h = try! @blake2.Hasher::new(length=dl, key=key[:], simd~)
        let mut acc = b""
        for piece_len in [0, 1, 127, 1, 127, 1, 128, 128, 129, 1000] {
          let piece = test_bytes(piece_len, piece_len + acc.length() * 3 + dl)
          h.write(piece[:])
          acc = concat_bytes(acc, piece)
          let d1 = h.digest()
          let d2 = h.digest()
          assert_eq(d1, d2)
          assert_eq(d1.length(), dl)
          assert_eq(d1, try! @blake2.hash(acc[:], length=dl, key=key[:], simd~))
          let saved = d1
          h.write(b"x")
          assert_eq(saved, d2)
          acc = concat_bytes(acc, b"x")
          assert_eq(
            h.digest(),
            try! @blake2.hash(acc[:], length=dl, key=key[:], simd~),
          )
        }
      }
    }
  }
}

///|
test "reset restores initial keyed and unkeyed state and preserves length and simd" {
  for key_len in [0, 1, 32, 64] {
    let key = test_bytes(key_len, key_len + 777)
    for dl in [1, 32, 64] {
      for simd in [false, true] {
        let h = try! @blake2.Hasher::new(length=dl, key=key[:], simd~)
        let empty_expected = try! @blake2.hash(
          b"",
          length=dl,
          key=key[:],
          simd~,
        )
        assert_eq(h.digest(), empty_expected)
        for before_reset in [0, 1, 100, 128, 129, 500] {
          h.write(test_bytes(before_reset, before_reset + dl)[:])
          let _ = h.digest()
          h.reset()
          assert_eq(h.digest(), empty_expected)
          assert_eq(h.digest(), empty_expected)
          let fresh = test_bytes(333, before_reset + 5)
          h.write(fresh[:200])
          h.reset()
          h.write(fresh[200:])
          assert_eq(
            h.digest(),
            try! @blake2.hash(fresh[200:], length=dl, key=key[:], simd~),
          )
          h.reset()
          h.write(fresh[:])
          assert_eq(
            h.digest(),
            try! @blake2.hash(fresh[:], length=dl, key=key[:], simd~),
          )
          assert_eq(
            h.digest(),
            try! @blake2.hash(fresh[:], length=dl, key=key[:], simd=false),
          )
        }
      }
    }
  }
}

///|
test "copy is deeply independent across partial full and post-compression states" {
  for key_len in [0, 32, 64] {
    let key = test_bytes(key_len, key_len + 99)
    for dl in [20, 64] {
      for simd in [false, true] {
        for prefix_len in [0, 37, 128, 256, 300] {
          let prefix = test_bytes(prefix_len, prefix_len + 11)
          let a = try! @blake2.Hasher::new(length=dl, key=key[:], simd~)
          a.write(prefix[:])
          let b = a.copy()
          assert_eq(a.digest(), b.digest())
          assert_eq(
            a.digest(),
            try! @blake2.hash(prefix[:], length=dl, key=key[:], simd~),
          )
          let left = test_bytes(200, prefix_len + 1)
          let right = test_bytes(513, prefix_len + 2)
          a.write(left[:])
          b.write(right[:])
          assert_eq(
            a.digest(),
            try! @blake2.hash(
              concat_bytes(prefix, left)[:],
              length=dl,
              key=key[:],
              simd~,
            ),
          )
          assert_eq(
            b.digest(),
            try! @blake2.hash(
              concat_bytes(prefix, right)[:],
              length=dl,
              key=key[:],
              simd~,
            ),
          )
          let b_snap = b.digest()
          a.reset()
          assert_eq(b.digest(), b_snap)
          b.reset()
          assert_eq(
            a.digest(),
            try! @blake2.hash(b"", length=dl, key=key[:], simd~),
          )
          a.write(b"abc")
          let c = a.copy()
          a.write(b"def")
          assert_eq(
            c.digest(),
            try! @blake2.hash(b"abc", length=dl, key=key[:], simd~),
          )
          assert_eq(
            a.digest(),
            try! @blake2.hash(b"abcdef", length=dl, key=key[:], simd~),
          )
        }
      }
    }
  }
}

///|
test "assignment aliases hasher reference while copy does not" {
  let a = try! @blake2.Hasher::new()
  a.write(b"foo")
  let alias_h = a
  alias_h.write(b"bar")
  assert_eq(a.digest(), try! @blake2.hash(b"foobar"))
  let independent = a.copy()
  independent.write(b"baz")
  assert_eq(a.digest(), try! @blake2.hash(b"foobar"))
  assert_eq(independent.digest(), try! @blake2.hash(b"foobarbaz"))
}

///|
test "hasher does not retain caller key view and outputs do not alias input" {
  let key_storage = FixedArray::make(80, b'\x00')
  let original_key = test_bytes(32, 4242)
  key_storage.blit_from_bytes(7, original_key, 0, 32)
  let key_bytes : Bytes = key_storage.unsafe_reinterpret_as_bytes()
  let key_view = key_bytes[7:39]
  assert_eq(key_view.start_offset(), 7)
  let h = try! @blake2.Hasher::new(length=32, key=key_view)
  for i in 0..<key_storage.length() {
    key_storage[i] = b'\xff'
  }
  h.write(b"message")
  let expected = try! @blake2.hash(b"message", length=32, key=original_key[:])
  assert_eq(h.digest(), expected)
  h.reset()
  assert_eq(h.digest(), try! @blake2.hash(b"", length=32, key=original_key[:]))

  let msg_storage = FixedArray::make(200, b'\x00')
  msg_storage.blit_from_bytes(5, original_key, 0, 32)
  let msg_bytes : Bytes = msg_storage.unsafe_reinterpret_as_bytes()
  let msg_view = msg_bytes[5:37]
  let d = try! @blake2.hash(msg_view, length=32)
  let expected_msg = try! @blake2.hash(msg_view, length=32)
  assert_eq(d, expected_msg)
  for i in 0..<msg_storage.length() {
    msg_storage[i] = b'\x00'
  }
  assert_eq(d, expected_msg)
}

///|
test "exact Blake2Error variants fields and Show formatting" {
  for bad_len in [0, -1, -2147483648, 65, 100, 100000] {
    for simd in [false, true] {
      let e1 = capture_blake2_error(fn() -> Unit raise @blake2.Blake2Error {
        ignore(@blake2.hash(b"data", length=bad_len, simd~))
      })
      let expected1 : @blake2.Blake2Error? = Some(
        @blake2.InvalidLength(length=bad_len),
      )
      assert_eq(e1, expected1)
      assert_true(e1 == Some(@blake2.InvalidLength(length=bad_len)))
      assert_false(e1 == Some(@blake2.InvalidLength(length=bad_len + 1)))
      match e1 {
        Some(@blake2.InvalidLength(length=l)) => assert_eq(l, bad_len)
        _ => fail("expected InvalidLength")
      }
      assert_eq(
        blake2_err_string(e1),
        "blake2: invalid digest length \{bad_len}; expected 1..=64 bytes",
      )
      let e2 = capture_blake2_error(fn() -> Unit raise @blake2.Blake2Error {
        ignore(@blake2.Hasher::new(length=bad_len, simd~))
      })
      assert_eq(e2, expected1)
      assert_eq(blake2_err_string(None), "none")
    }
  }
  for key_len in [65, 128, 500] {
    let big_key = test_bytes(key_len, key_len)
    for simd in [false, true] {
      let e1 = capture_blake2_error(fn() -> Unit raise @blake2.Blake2Error {
        ignore(@blake2.hash(b"data", key=big_key[:], simd~))
      })
      assert_eq(e1, Some(@blake2.InvalidKeyLength(length=key_len)))
      assert_true(e1 == Some(@blake2.InvalidKeyLength(length=key_len)))
      match e1 {
        Some(@blake2.InvalidKeyLength(length=l)) => assert_eq(l, key_len)
        _ => fail("expected InvalidKeyLength")
      }
      assert_eq(
        blake2_err_string(e1),
        "blake2: invalid key length \{key_len}; expected 0..=64 bytes",
      )
      let e2 = capture_blake2_error(fn() -> Unit raise @blake2.Blake2Error {
        ignore(@blake2.Hasher::new(key=big_key[:], simd~))
      })
      assert_eq(e2, Some(@blake2.InvalidKeyLength(length=key_len)))
    }
  }
  let huge_key = test_bytes(70, 1)
  let e_both = capture_blake2_error(fn() -> Unit raise @blake2.Blake2Error {
    ignore(@blake2.hash(b"", length=0, key=huge_key[:]))
  })
  assert_eq(e_both, Some(@blake2.InvalidLength(length=0)))
  let e_new_both = capture_blake2_error(fn() -> Unit raise @blake2.Blake2Error {
    ignore(@blake2.Hasher::new(length=65, key=huge_key[:]))
  })
  assert_eq(e_new_both, Some(@blake2.InvalidLength(length=65)))

  assert_eq(try! @blake2.hash(b"x", length=1).length(), 1)
  assert_eq(try! @blake2.hash(b"x", length=64).length(), 64)
  let max_key = test_bytes(64, 9)
  assert_eq(try! @blake2.hash(b"", length=64, key=max_key[:]).length(), 64)
  for ml in [0, 1, 128, 129, 1000] {
    let msg = test_bytes(ml, ml)
    assert_eq(try! @blake2.hash(msg[:], key=b""), try! @blake2.hash(msg[:]))
  }
  assert_eq(try! @blake2.hash(b"abc", key=b""), try! @blake2.hash(b"abc"))
  let max_key_hash = try! @blake2.hash(b"abc", key=max_key[:])
  let unkeyed_hash = try! @blake2.hash(b"abc")
  assert_true(max_key_hash != unkeyed_hash)
}
