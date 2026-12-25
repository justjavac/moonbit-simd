// Cross-checks between `justjavac/sha1` and bundled `moonbitlang/core/crypto/sha1`
// anchored to offline Python `hashlib.sha1` vectors (runs in normal tests on all
// four backends; no benchmark driver or `dump_summaries` in this file).

///|
/// Decodes one lowercase ASCII hex code unit into `0..15`.
fn cc_hex_val(ch : Char) -> Int32 {
  match ch {
    '0'..<='9' => ch.to_int() - '0'.to_int()
    'a'..<='f' => ch.to_int() - 'a'.to_int() + 10
    _ => abort("bad hex digit in sha1 crosscheck vector")
  }
}

///|
/// Decodes an even-length hex string into freshly allocated `Bytes`.
fn cc_hex_bytes(s : String) -> Bytes {
  let out : Array[Byte] = []
  let mut hi = 0
  let mut have_hi = false
  for ch in s {
    let v = cc_hex_val(ch)
    if have_hi {
      out.push(((hi << 4) | v).to_byte())
      have_hi = false
    } else {
      hi = v
      have_hi = true
    }
  }
  Bytes::from_array(out)
}

///|
/// Generates `n` deterministic LCG bytes with `seed` (`UInt64` modulo 2^32 math).
fn cc_lcg_bytes(n : Int32, seed : UInt64) -> Bytes {
  let arr = FixedArray::make(n, b'\x00')
  let mut st = seed & 0xFFFFFFFFUL
  for i in 0..<n {
    st = (st * 1664525UL + 1013904223UL) & 0xFFFFFFFFUL
    arr[i] = (st >> 24).to_byte()
  }
  arr.unsafe_reinterpret_as_bytes()
}

///|
test "core sha1 baseline is anchored to Python hashlib and finish is non-consuming" {
  assert_eq(sha1_cc_python_vectors().length(), 12)
  for (mh, eh) in sha1_cc_python_vectors() {
    let msg = cc_hex_bytes(mh)
    let want = cc_hex_bytes(eh)
    assert_eq(want.length(), 20)
    assert_eq(@core_sha1.sum(msg), want)
    assert_eq(@sha1.hash(msg, simd=false), want)
    assert_eq(@sha1.hash(msg, simd=true), want)
    let h = @core_sha1.Sha1()
    h.update(msg[:0])
    let mid = msg.length() / 2
    h.update(msg[:mid])
    let part = h.finish()
    assert_eq(part, h.finish())
    assert_eq(part, @core_sha1.sum(msg[:mid]))
    assert_eq(part, @sha1.hash(msg[:mid], simd=true))
    h.update(msg[mid:])
    assert_eq(h.finish(), want)
    assert_eq(h.finish(), h.finish())
  }
}

///|
test "core cross-check on ~300 random one-shot and streaming cases" {
  let backing = cc_lcg_bytes(80000, 0x424242UL)
  let mut rng : UInt64 = 0x13572468UL
  let specials = [
    0, 1, 2, 54, 55, 56, 57, 63, 64, 65, 119, 120, 121, 127, 128, 129,
  ]
  for t in 0..<300 {
    rng = rng * 6364136223846793005UL + 1442695040888963407UL
    let n = if t < specials.length() {
      specials[t]
    } else {
      (rng % 2001UL).to_int()
    }
    rng = rng * 6364136223846793005UL + 1442695040888963407UL
    let off = (rng % 16UL).to_int()
    let view = backing[off:off + n]
    let core_one = @core_sha1.sum(view)
    assert_eq(@sha1.hash(view, simd=false), core_one)
    assert_eq(@sha1.hash(view, simd=true), core_one)

    for simd in [false, true] {
      let h = @sha1.Hasher::new(simd~)
      let ch = @core_sha1.Sha1()
      let mut pos = 0
      while pos < n {
        h.write(view[pos:pos])
        ch.update(view[pos:pos])
        rng = rng * 6364136223846793005UL + 1442695040888963407UL
        let want = (rng % 200UL).to_int() + 1
        let left = n - pos
        let take = if want < left { want } else { left }
        h.write(view[pos:pos + take])
        ch.update(view[pos:pos + take])
        if pos % 3 == 0 {
          assert_eq(h.digest(), ch.finish())
          assert_eq(h.digest(), @sha1.hash(view[:pos + take], simd=false))
          assert_eq(ch.finish(), ch.finish())
        }
        pos += take
      }
      assert_eq(h.digest(), core_one)
      assert_eq(ch.finish(), core_one)
    }
  }
}

///|
test "core cross-check on equal-length benchmark-like batches" {
  let backing = cc_lcg_bytes(300000, 0x102030UL)
  for
    (msg_bytes, cnt) in [
      (32, 16),
      (64, 64),
      (64, 256),
      (1024, 64),
      (1, 16),
      (56, 16),
    ] {
    for off_shift in [0, 1] {
      let views : Array[BytesView] = []
      for j in 0..<cnt {
        let base = j * msg_bytes + off_shift
        views.push(backing[base:base + msg_bytes])
      }
      let ours_s = @sha1.hash_many(views, simd=false)
      let ours_v = @sha1.hash_many(views, simd=true)
      assert_eq(ours_s.length(), cnt)
      assert_eq(ours_v.length(), cnt)
      for j in 0..<cnt {
        let want = @core_sha1.sum(views[j])
        assert_eq(ours_s[j], want)
        assert_eq(ours_v[j], want)
      }
    }
  }
}

///|
test "core cross-check on random heterogeneous hash_many batches" {
  let backing = cc_lcg_bytes(100000, 0xABCDEFUL)
  let mut rng : UInt64 = 0x98765432UL
  let mut batches_run = 0
  for _b in 0..<300 {
    rng = rng * 6364136223846793005UL + 1442695040888963407UL
    let cnt = (rng % 71UL).to_int()
    let views : Array[BytesView] = []
    for _j in 0..<cnt {
      rng = rng * 6364136223846793005UL + 1442695040888963407UL
      let ln = (rng % 601UL).to_int()
      rng = rng * 6364136223846793005UL + 1442695040888963407UL
      let off = (rng % 16UL).to_int()
      views.push(backing[off:off + ln])
    }
    let ours_s = @sha1.hash_many(views, simd=false)
    let ours_v = @sha1.hash_many(views, simd=true)
    assert_eq(ours_s.length(), cnt)
    assert_eq(ours_v.length(), cnt)
    for j in 0..<cnt {
      let want = @core_sha1.sum(views[j])
      assert_eq(ours_s[j], want)
      assert_eq(ours_v[j], want)
      if j % 5 == 0 {
        let sh = @core_sha1.Sha1()
        let v = views[j]
        let half = v.length() / 2
        sh.update(v[:half])
        sh.update(v[half:])
        assert_eq(sh.finish(), want)
        assert_eq(sh.finish(), sh.finish())
      }
    }
    batches_run += cnt
  }
  assert_true(batches_run > 5000)
}
