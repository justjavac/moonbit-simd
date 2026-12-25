///|
/// Builds a fresh `Bytes` copy of `b` via an explicit byte copy loop (no alias).
fn t_clone_bytes(b : BytesView) -> Bytes {
  let arr = FixedArray::make(b.length(), b'\x00')
  for i in 0..<b.length() {
    arr[i] = b[i]
  }
  arr.unsafe_reinterpret_as_bytes()
}

///|
/// Concatenates two `Bytes` values into a fresh `Bytes` for expected messages.
fn t_concat_bytes(a : Bytes, b : Bytes) -> Bytes {
  let arr = FixedArray::make(a.length() + b.length(), b'\x00')
  arr.blit_from_bytes(0, a, 0, a.length())
  arr.blit_from_bytes(a.length(), b, 0, b.length())
  arr.unsafe_reinterpret_as_bytes()
}

///|
/// Places `msg` at byte offset `off` inside a fresh backing filled with canary
/// byte `canary` (plus 37 trailing canary bytes) and returns the backing `Bytes`.
fn t_canary_backing(msg : Bytes, off : Int32, canary : Byte) -> Bytes {
  let arr = FixedArray::make(off + msg.length() + 37, canary)
  if msg.length() > 0 {
    arr.blit_from_bytes(off, msg, 0, msg.length())
  }
  arr.unsafe_reinterpret_as_bytes()
}

///|
/// Looks up the offline Python `hashlib.sha1` digest hex for LCG message length
/// `n` from `lcg_oracle_cases()`, aborting if `n` is not in the oracle table.
fn t_find_oracle_hex(n : Int32) -> String {
  for (k, hx) in lcg_oracle_cases() {
    if k == n {
      return hx
    }
  }
  abort("length missing from LCG oracle table")
}

///|
/// Returns the offline Python expected digest `Bytes` for LCG length `n`.
fn t_oracle_digest(n : Int32) -> Bytes {
  t_hex_to_bytes(t_find_oracle_hex(n))
}

///|
/// Feeds `view` into a fresh `Hasher` in slices of `chunk` bytes (with explicit
/// 0-byte writes interleaved), asserting `used` stays inside `0..<64` via digests.
fn t_stream_check(
  view : BytesView,
  chunk : Int32,
  simd : Bool,
  expected : Bytes,
) -> Unit raise {
  let h = @sha1.Hasher::new(simd~)
  let backing = view.data()
  let base = view.start_offset()
  let n = view.length()
  h.write(backing[base:base])
  let mut pos = 0
  while pos < n {
    h.write(backing[base + pos:base + pos])
    let left = n - pos
    let take = if chunk < left { chunk } else { left }
    h.write(backing[base + pos:base + pos + take])
    pos += take
  }
  h.write(backing[base + n:base + n])
  assert_eq(h.digest(), expected)
  assert_eq(h.digest(), expected)
}

///|
test "classic FIPS and RFC KATs match Python hashlib on all entry points" {
  let pairs = classic_kat_pairs()
  assert_eq(pairs.length(), 14)
  for (mh, dh) in pairs {
    let msg = t_hex_to_bytes(mh)
    let want = t_hex_to_bytes(dh)
    assert_eq(want.length(), 20)
    assert_eq(msg, t_hex_to_bytes(mh))
    assert_eq(@sha1.hash(msg, simd=false), want)
    assert_eq(@sha1.hash(msg, simd=true), want)
    let padded = t_canary_backing(msg, 1, b'\xA5')
    let sub = padded[1:1 + msg.length()]
    assert_eq(@sha1.hash(sub, simd=false), want)
    assert_eq(@sha1.hash(sub, simd=true), want)
    let views : Array[BytesView] = [sub]
    assert_eq(@sha1.hash_many(views, simd=false), [want])
    assert_eq(@sha1.hash_many(views, simd=true), [want])
    let h1 = @sha1.Hasher::new(simd=false)
    let h2 = @sha1.Hasher::new(simd=true)
    let mid = msg.length() / 2
    h1.write(sub[:mid])
    h1.write(sub[mid:])
    h2.write(sub[:mid])
    h2.write(sub[mid:])
    assert_eq(h1.digest(), want)
    assert_eq(h2.digest(), want)
    assert_eq(padded, t_canary_backing(msg, 1, b'\xA5'))
  }
}

///|
test "exhaustive lengths 0..300 at eight offsets against Python oracle and canaries" {
  let offsets : Array[Int32] = [0, 1, 2, 3, 7, 15, 16, 31]
  let mut checked = 0
  for (n, hx) in lcg_oracle_cases() {
    if n <= 300 {
      checked += 1
      let msg = t_lcg_bytes(n, t_lcg_seed(n))
      assert_eq(msg.length(), n)
      let want = t_hex_to_bytes(hx)
      for off in offsets {
        let backing = t_canary_backing(msg, off, b'\xA5')
        let view = backing[off:off + n]
        assert_eq(view.start_offset(), off)
        assert_eq(view.length(), n)
        assert_eq(@sha1.hash(view, simd=false), want)
        assert_eq(@sha1.hash(view, simd=true), want)
        for i in 0..<off {
          assert_eq(backing[i], b'\xA5')
        }
        for i in (off + n)..<backing.length() {
          assert_eq(backing[i], b'\xA5')
        }
      }
    }
  }
  assert_eq(checked, 301)
}

///|
test "long boundary and multi-block LCG lengths match Python hashlib" {
  let mut long_count = 0
  for (n, hx) in lcg_oracle_cases() {
    if n > 300 {
      long_count += 1
      let msg = t_lcg_bytes(n, t_lcg_seed(n))
      let want = t_hex_to_bytes(hx)
      let backing = t_canary_backing(msg, 1, b'\x5A')
      let view = backing[1:1 + n]
      assert_eq(@sha1.hash(view, simd=false), want)
      assert_eq(@sha1.hash(view, simd=true), want)
      assert_eq(backing, t_canary_backing(msg, 1, b'\x5A'))
    }
  }
  assert_eq(long_count, 31)
}

///|
test "million a and 1 MiB ramp pattern match Python hashlib and streaming" {
  let m_a = FixedArray::make(1_000_000, b'a').unsafe_reinterpret_as_bytes()
  let want_a = t_hex_to_bytes(million_a_expected_hex())
  assert_eq(@sha1.hash(m_a, simd=false), want_a)
  assert_eq(@sha1.hash(m_a, simd=true), want_a)
  for simd in [false, true] {
    t_stream_check(m_a[:], 65536, simd, want_a)
    t_stream_check(m_a[:], 33333, simd, want_a)
  }
  let ramp_arr = FixedArray::make(1_048_576, b'\x00')
  for i in 0..<1_048_576 {
    ramp_arr[i] = (i & 255).to_byte()
  }
  let ramp = ramp_arr.unsafe_reinterpret_as_bytes()
  let want_ramp = t_hex_to_bytes(ramp_1m_expected_hex())
  assert_eq(@sha1.hash(ramp, simd=false), want_ramp)
  assert_eq(@sha1.hash(ramp, simd=true), want_ramp)
  let views : Array[BytesView] = [ramp, m_a[:1], b""]
  let rv = @sha1.hash_many(views, simd=true)
  assert_eq(rv[0], want_ramp)
  assert_eq(rv[1], @sha1.hash(m_a[:1], simd=false))
  assert_eq(rv[2], @sha1.hash(b""))
  let rs = @sha1.hash_many(views, simd=false)
  assert_eq(rs, rv)
}

///|
test "streaming chunk sizes, zero-byte writes, and mid-stream non-consuming digest" {
  let lengths : Array[Int32] = [
    0, 1, 2, 3, 55, 56, 57, 63, 64, 65, 119, 120, 121, 127, 128, 129, 300, 512, 1000,
  ]
  let chunk_sizes : Array[Int32] = [1, 2, 3, 7, 16, 64, 65, 127, 128, 129]
  for n in lengths {
    let msg = t_lcg_bytes(n, t_lcg_seed(n))
    let want = t_oracle_digest(n)
    assert_eq(want, @sha1.hash(msg, simd=false))
    for cs in chunk_sizes {
      if cs == 1 && n > 130 {
        continue
      }
      let off = cs % 16
      let backing = t_canary_backing(msg, off, b'\x3C')
      let view = backing[off:off + n]
      for simd in [false, true] {
        t_stream_check(view, cs, simd, want)
        let h = @sha1.Hasher::new(simd~)
        let mut pos = 0
        let mut saved_d : Bytes = b""
        let mut saved_prefix : Bytes = b""
        while pos < n {
          let left = n - pos
          let take = if cs < left { cs } else { left }
          h.write(view[pos:pos + take])
          pos += take
          if saved_d.length() == 0 || pos == n / 2 {
            let d1 = h.digest()
            assert_eq(d1, h.digest())
            assert_eq(d1, @sha1.hash(view[:pos], simd=false))
            assert_eq(d1, @sha1.hash(view[:pos], simd=true))
            if saved_d.length() == 0 {
              saved_d = d1
              saved_prefix = t_clone_bytes(view[:pos])
            }
          }
          h.write(view[pos:pos])
        }
        assert_eq(h.digest(), want)
        if n > 0 {
          assert_eq(saved_d, @sha1.hash(saved_prefix))
        }
        assert_true(!physical_equal(h.digest(), h.digest()))
      }
      assert_eq(backing, t_canary_backing(msg, off, b'\x3C'))
    }
  }
}

///|
test "Hasher reference aliasing, reset, and deep copy independence" {
  for simd in [false, true] {
    let base_msg = t_lcg_bytes(137, 999UL)
    let h = @sha1.Hasher::new(simd~)
    h.write(base_msg[:80])
    let alias_h = h
    alias_h.write(base_msg[80:])
    assert_eq(h.digest(), @sha1.hash(base_msg, simd~))
    let c = h.copy()
    let extra_a = b"extra-A"
    let extra_b = b"different-B"
    h.write(extra_a)
    c.write(extra_b)
    assert_eq(h.digest(), @sha1.hash(t_concat_bytes(base_msg, extra_a), simd~))
    assert_eq(c.digest(), @sha1.hash(t_concat_bytes(base_msg, extra_b), simd~))
    c.reset()
    assert_eq(c.digest(), @sha1.hash(b"", simd~))
    assert_eq(h.digest(), @sha1.hash(t_concat_bytes(base_msg, extra_a), simd~))
    c.write(b"abc")
    assert_eq(c.digest(), @sha1.hash(b"abc", simd~))
    h.reset()
    assert_eq(h.digest(), @sha1.hash(b"", simd~))
    assert_eq(h.digest(), h.digest())
    h.write(b"after reset")
    assert_eq(h.digest(), @sha1.hash(b"after reset", simd~))
  }
}

///|
test "hash_many mixed unequal and empty batches match Python oracle and hash" {
  let pool : Array[Int32] = [
    0, 1, 2, 3, 7, 15, 16, 31, 32, 55, 56, 57, 63, 64, 65, 119, 120, 121, 127, 128,
    129, 191, 192, 255, 256, 300, 511, 512, 1000, 1024, 4096,
  ]
  let batch_sizes : Array[Int32] = [0, 1, 2, 3, 4, 5, 7, 8, 13, 64, 257]
  let mut rng : UInt64 = 0x9E3779B97F4A7C15UL
  for cnt in batch_sizes {
    for trial in 0..<4 {
      let views : Array[BytesView] = []
      let wants : Array[Bytes] = []
      let backings : Array[Bytes] = []
      let snapshots : Array[Bytes] = []
      for j in 0..<cnt {
        rng = rng * 6364136223846793005UL + 1442695040888963407UL
        let pi = if trial == 0 {
          j % pool.length()
        } else {
          ((rng >> 32) % pool.length().to_uint64()).to_int()
        }
        let n = pool[pi]
        let msg = t_lcg_bytes(n, t_lcg_seed(n))
        rng = rng * 6364136223846793005UL + 1442695040888963407UL
        let off = ((rng >> 32) % 32UL).to_int()
        let backing = t_canary_backing(msg, off, b'\x7E')
        snapshots.push(t_clone_bytes(backing))
        backings.push(backing)
        views.push(backing[off:off + n])
        wants.push(t_oracle_digest(n))
      }
      let rs = @sha1.hash_many(views, simd=false)
      let rv = @sha1.hash_many(views, simd=true)
      assert_eq(rs.length(), cnt)
      assert_eq(rv.length(), cnt)
      assert_eq(wants.length(), cnt)
      for j in 0..<cnt {
        assert_eq(rs[j], wants[j])
        assert_eq(rv[j], wants[j])
        assert_eq(rs[j], @sha1.hash(views[j], simd=false))
        assert_eq(rv[j], @sha1.hash(views[j], simd=true))
        assert_eq(rs[j].length(), 20)
        assert_eq(rv[j].length(), 20)
        assert_eq(backings[j], snapshots[j])
      }
      for j in 0..<cnt {
        for k in (j + 1)..<cnt {
          assert_true(!physical_equal(rv[j], rv[k]))
          assert_true(!physical_equal(rs[j], rs[k]))
        }
      }
      let again = @sha1.hash_many(views, simd=true)
      for j in 0..<cnt {
        assert_eq(again[j], rv[j])
      }
    }
  }
}

///|
test "hash_many overlapping views sharing one backing match hash per element" {
  let shared = t_lcg_bytes(8192, 424242UL)
  let specs : Array[(Int32, Int32)] = [
    (0, 0),
    (0, 1),
    (1, 64),
    (64, 64),
    (0, 120),
    (3, 4097),
    (15, 8192 - 15),
    (4096, 4096),
    (8191, 1),
    (8192, 0),
  ]
  let views : Array[BytesView] = []
  for (start, len) in specs {
    views.push(shared[start:start + len])
  }
  let rv = @sha1.hash_many(views, simd=true)
  let rs = @sha1.hash_many(views, simd=false)
  assert_eq(rv.length(), specs.length())
  for j in 0..<specs.length() {
    assert_eq(rv[j], @sha1.hash(views[j], simd=false))
    assert_eq(rs[j], rv[j])
  }
}
