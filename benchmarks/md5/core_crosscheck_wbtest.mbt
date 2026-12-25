///|
/// Generates `n` deterministic LCG bytes from `seed` for cross-check inputs.
fn cc_lcg_bytes(n : Int32, seed : UInt32) -> Bytes {
  let arr = FixedArray::make(n, b'\x00')
  let mut st = seed
  for i in 0..<n {
    st = st * 1664525U + 1013904223U
    arr[i] = (st >> 24).to_byte()
  }
  arr.unsafe_reinterpret_as_bytes()
}

///|
test "md5 benchmark cross-check: one-shot and streaming match core on random views" {
  let backing = cc_lcg_bytes(80000, 0x424242U)
  let mut rng = 0x13572468U
  let specials = [0, 1, 2, 55, 56, 57, 63, 64, 65, 119, 120, 121]
  for t in 0..<250 {
    rng = rng * 1664525U + 1013904223U
    let n = if t < specials.length() {
      specials[t]
    } else {
      (rng % 3000U).reinterpret_as_int()
    }
    rng = rng * 1664525U + 1013904223U
    let off = (rng % 16U).reinterpret_as_int()
    let view = backing[off:off + n]
    let core_one = @core_md5.sum(view)
    assert_eq(@md5.hash(view, simd=false), core_one)
    assert_eq(@md5.hash(view, simd=true), core_one)
    assert_eq(@md5.hash(view, simd=true), @md5.hash(view, simd=false))

    for simd in [false, true] {
      let h = @md5.Hasher::new(simd~)
      let ch = @core_md5.Md5()
      let mut pos = 0
      let mut step = 0
      while pos < n {
        rng = rng * 1664525U + 1013904223U
        let want = (rng % 150U).reinterpret_as_int() + 1
        let left = n - pos
        let take = if want < left { want } else { left }
        if step % 4 == 0 {
          h.write(view[pos:pos])
          ch.update(view[pos:pos])
        }
        if step % 5 == 0 {
          assert_eq(h.digest(), ch.finish())
          assert_eq(h.digest(), h.digest())
        }
        h.write(view[pos:pos + take])
        ch.update(view[pos:pos + take])
        pos += take
        step += 1
      }
      assert_eq(h.digest(), core_one)
      assert_eq(ch.finish(), core_one)
      assert_eq(ch.finish(), ch.finish())
    }
  }
}

///|
test "md5 benchmark cross-check: heterogeneous hash_many batches match core" {
  let backing = cc_lcg_bytes(150000, 0xABCDEFU)
  let mut rng = 0x98765432U
  let mut messages_checked = 0
  for b in 0..<90 {
    let cnt = b * 13 % 71
    let views : Array[BytesView] = []
    for _j in 0..<cnt {
      rng = rng * 1664525U + 1013904223U
      let ln = (rng % 801U).reinterpret_as_int()
      rng = rng * 1664525U + 1013904223U
      let off = (rng % 16U).reinterpret_as_int()
      views.push(backing[off:off + ln])
    }
    let ours_s = @md5.hash_many(views, simd=false)
    let ours_v = @md5.hash_many(views, simd=true)
    assert_eq(ours_s.length(), cnt)
    assert_eq(ours_v.length(), cnt)
    for j in 0..<cnt {
      let want = @core_md5.sum(views[j])
      assert_eq(ours_s[j], want)
      assert_eq(ours_v[j], want)
      assert_eq(ours_s[j].length(), 16)
    }
    messages_checked += cnt
  }
  assert_true(messages_checked > 15000)
}
