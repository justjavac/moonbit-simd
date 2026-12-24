///|
/// Concatenates two `Bytes` values into a fresh `Bytes` for expected values.
fn concat_two(a : Bytes, b : Bytes) -> Bytes {
  let out = FixedArray::make(a.length() + b.length(), b'\x00')
  out.blit_from_bytes(0, a, 0, a.length())
  out.blit_from_bytes(a.length(), b, 0, b.length())
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Feeds `data` into `h` in successive slices of sizes cycling through
/// `chunks` (never passing chunks larger than remaining bytes), with an
/// optional unaligned subview offset `off` inside `backing`. Asserts digest.
fn feed_and_check(
  h : @sha256.Hasher,
  msg : Bytes,
  off : Int32,
  chunks : Array[Int32],
  expected : Bytes,
) -> Unit raise {
  let n = msg.length()
  let backing_arr = FixedArray::make(n + off + 32, b'\xEE')
  backing_arr.blit_from_bytes(off, msg, 0, n)
  let raw = backing_arr.unsafe_reinterpret_as_bytes()
  let mut pos = 0
  let mut ci = 0
  while pos < n {
    // Exercise explicit zero-length view writes at nonzero absolute offsets.
    h.write(raw[off + pos:off + pos])
    let want = chunks[ci % chunks.length()]
    let left = n - pos
    let take = if want < left { want } else { left }
    h.write(raw[off + pos:off + pos + take])
    pos += take
    ci += 1
  }
  h.write(raw[off + n:off + n])
  assert_eq(h.digest(), expected)
}

///|
test "streaming fixed chunk sizes match hashlib anchors on all backends" {
  let chunk_sizes = [1, 2, 3, 7, 31, 55, 56, 63, 64, 65, 127, 128, 1000]
  for (n, seed, hex) in stream_anchor_cases() {
    let msg = lcg_bytes(n, seed)
    let expected = hex_to_bytes(hex)
    assert_eq(msg.length(), n)
    for simd in [true, false] {
      assert_eq(@sha256.hash(msg[:], simd~), expected)
      for cs in chunk_sizes {
        // Skip extremely tiny chunks only on the largest anchors where byte-by-byte
        // streaming would multiply test time without new code paths.
        if n > 4096 && cs < 32 {
          continue
        }
        let h = @sha256.Hasher::new(simd~)
        feed_and_check(h, msg, cs % 16, [cs], expected)
      }
    }
  }
}

///|
test "streaming random splits on representative boundary lengths match one-shot" {
  let mut rng : UInt64 = 0x12345678UL
  for n in [0, 1, 2, 63, 64, 65, 700, 65536] {
    let msg = lcg_bytes(n, (n * 7919 + 13).to_uint64())
    for simd in [true, false] {
      let expected = @sha256.hash(msg[:], simd~)
      let h = @sha256.Hasher::new(simd~)
      let backing_arr = FixedArray::make(n + 19, b'\x5A')
      backing_arr.blit_from_bytes(7, msg, 0, n)
      let view_all = backing_arr.unsafe_reinterpret_as_bytes()[7:7 + n]
      let mut pos = 0
      while pos < n {
        rng = (rng * 1664525UL + 1013904223UL) & 0xFFFFFFFFUL
        let take_max = (rng >> 16).to_int() % 53
        let left = n - pos
        let take = if take_max < left { take_max } else { left }
        // Nested slice of an already-sliced BytesView exercises start_offset arithmetic.
        h.write(view_all[pos:pos + take])
        pos += take
      }
      assert_eq(h.digest(), expected)
    }
  }
}

///|
test "digest is non-consuming, repeatable, and supports continued writes" {
  for n in [0, 1, 54, 55, 56, 63, 64, 65, 118, 119, 120, 127, 128, 300] {
    let full = lcg_bytes(n + 300, 555UL + n.to_uint64())
    for simd in [true, false] {
      let h = @sha256.Hasher::new(simd~)
      h.write(full[0:n])
      let expected_prefix = @sha256.hash(full[0:n], simd~)
      let d1 = h.digest()
      let d2 = h.digest()
      assert_eq(d1, d2)
      assert_eq(d1, expected_prefix)
      let mut cur_len = n
      for extra in [1, 55, 64, 129] {
        h.write(full[cur_len:cur_len + extra])
        cur_len += extra
        let cur_expected = @sha256.hash(full[0:cur_len], simd~)
        assert_eq(h.digest(), cur_expected)
        assert_eq(d1, expected_prefix)
      }
    }
  }
}

///|
test "reset restores initial state, is idempotent, and keeps simd flag" {
  for simd in [true, false] {
    let h = @sha256.Hasher::new(simd~)
    let empty_expected = @sha256.hash(b""[:], simd~)
    assert_eq(h.digest(), empty_expected)
    h.write(lcg_bytes(137, 99UL))
    assert_eq(h.digest(), @sha256.hash(lcg_bytes(137, 99UL)[:], simd~))
    h.reset()
    assert_eq(h.digest(), empty_expected)
    h.reset()
    assert_eq(h.digest(), empty_expected)
    let next = lcg_bytes(259, 12345UL)
    h.write(next[0:63])
    h.write(next[63:])
    assert_eq(h.digest(), @sha256.hash(next[:], simd~))
    assert_eq(h.digest(), @sha256.hash(next[:], simd=!simd))
  }
}

///|
test "copy creates deeply independent hashers at varied buffer positions" {
  for simd in [true, false] {
    for prefix_len in [0, 1, 55, 56, 63, 64, 65, 119, 127, 128, 257] {
      let prefix = lcg_bytes(prefix_len, (prefix_len * 31 + 7).to_uint64())
      let h = @sha256.Hasher::new(simd~)
      // Feed in odd chunks so partial-block buffer state is non-trivial.
      let mut pos = 0
      for step in [13, 1, 64, 7, 128] {
        if pos < prefix_len {
          let left = prefix_len - pos
          let take = if step < left { step } else { left }
          h.write(prefix[pos:pos + take])
          pos += take
        }
      }
      if pos < prefix_len {
        h.write(prefix[pos:prefix_len])
      }
      let c = h.copy()
      assert_eq(h.digest(), @sha256.hash(prefix[:], simd~))
      assert_eq(c.digest(), h.digest())
      let sa = lcg_bytes(137, (prefix_len + 1000).to_uint64())
      let sb = lcg_bytes(73, (prefix_len + 2000).to_uint64())
      h.write(sa[:])
      c.write(sb[0:55])
      ignore(c.digest())
      c.write(sb[55:])
      let expected_h = concat_two(prefix, sa)
      let expected_c = concat_two(prefix, sb)
      assert_eq(h.digest(), @sha256.hash(expected_h[:], simd~))
      assert_eq(c.digest(), @sha256.hash(expected_c[:], simd~))
      // Reset on one side must not touch the other; mutating copy further
      // must not mutate snapshots taken earlier.
      let snapshot = c.digest()
      let before_reset_c = @sha256.hash(expected_c[:], simd~)
      h.reset()
      assert_eq(h.digest(), @sha256.hash(b""[:], simd~))
      assert_eq(c.digest(), snapshot)
      c.reset()
      assert_eq(c.digest(), @sha256.hash(b""[:], simd~))
      assert_eq(snapshot, before_reset_c)
      assert_eq(h.digest(), @sha256.hash(b""[:], simd~))
    }
  }
}

///|
test "assignment aliases hasher state while copy does not" {
  let h = @sha256.Hasher::new()
  h.write(b"foo")
  let alias_h = h
  alias_h.write(b"bar")
  assert_eq(h.digest(), @sha256.hash(b"foobar"))
  let independent = h.copy()
  alias_h.write(b"baz")
  assert_eq(h.digest(), @sha256.hash(b"foobarbaz"))
  assert_eq(independent.digest(), @sha256.hash(b"foobar"))
  independent.write(b"qux")
  assert_eq(h.digest(), @sha256.hash(b"foobarbaz"))
  assert_eq(independent.digest(), @sha256.hash(b"foobarqux"))
}

///|
test "default simd parameters agree with explicit scalar and vector requests" {
  for n in [0, 55, 56, 64, 1000, 10000] {
    let msg = make_pattern("ramp", 0UL, n)
    let expected = @sha256.hash(msg[:], simd=false)
    assert_eq(@sha256.hash(msg[:]), expected)
    assert_eq(@sha256.hash(msg[:], simd=true), expected)
    let h_def = @sha256.Hasher::new()
    h_def.write(msg[:])
    assert_eq(h_def.digest(), expected)
    let h_simd = @sha256.Hasher::new(simd=true)
    h_simd.write(msg[:])
    assert_eq(h_simd.digest(), expected)
    let h_scal = @sha256.Hasher::new(simd=false)
    h_scal.write(msg[:])
    assert_eq(h_scal.digest(), expected)
  }
}
