///|
test "Hasher digest is non-consuming non-aliasing and write continues cleanly" {
  let backing = t_pattern_bytes(4000, 17)
  for simd in [false, true] {
    let h = @md5.Hasher::new(simd~)
    let mut total = 0
    for step in [0, 1, 55, 56, 63, 64, 65, 119, 120, 127, 500, 0, 1] {
      h.write(backing[total:total + step])
      total += step
      let d1 = h.digest()
      let d2 = h.digest()
      assert_eq(d1, d2)
      assert_false(physical_equal(d1, d2))
      assert_eq(d1.length(), 16)
      assert_eq(d1, @md5.hash(backing[0:total], simd=false))
      assert_eq(d1, @md5.hash(backing[0:total], simd=true))
      assert_eq(d1, @core_md5.sum(backing[0:total]))
      let saved = h.digest()
      h.write(backing[total:total + 37])
      assert_eq(saved, @md5.hash(backing[0:total]))
      total += 37
      assert_eq(h.digest(), @md5.hash(backing[0:total]))
    }
  }
}

///|
test "Hasher reset restores initial state and works for both simd modes" {
  let data = t_pattern_bytes(1000, 3)
  for simd in [false, true] {
    let h = @md5.Hasher::new(simd~)
    let fresh = @md5.Hasher::new(simd~)
    assert_eq(h.digest(), fresh.digest())
    h.write(data)
    h.reset()
    assert_eq(h.digest(), @md5.hash(b""))
    assert_eq(h.digest(), fresh.digest())
    h.write(data[100:137])
    h.reset()
    h.reset()
    h.write(b"abc")
    assert_eq(h.digest(), @md5.hash(b"abc"))
    assert_eq(h.digest(), @md5.hash(b"abc", simd=false))
    assert_eq(h.digest(), @md5.hash(b"abc", simd=true))
  }
}

///|
test "Hasher copy is deeply independent and plain assignment aliases" {
  let a = @md5.Hasher::new()
  a.write(b"shared prefix ")
  let b = a.copy()
  a.write(b"left")
  b.write(b"right")
  a.reset()
  assert_eq(a.digest(), @md5.hash(b""))
  assert_eq(b.digest(), @md5.hash(b"shared prefix right"))
  let c = b.copy()
  let d = c.copy()
  c.write(b"-1")
  d.write(b"-2")
  assert_eq(b.digest(), @md5.hash(b"shared prefix right"))
  assert_eq(c.digest(), @md5.hash(b"shared prefix right-1"))
  assert_eq(d.digest(), @md5.hash(b"shared prefix right-2"))
  let alias_h = b
  alias_h.write(b"!")
  assert_eq(b.digest(), alias_h.digest())
  assert_eq(b.digest(), @md5.hash(b"shared prefix right!"))
  for fill in [55, 56, 63, 64, 65, 119, 120] {
    let msg = t_pattern_bytes(fill, fill)
    let x = @md5.Hasher::new(simd=true)
    x.write(msg)
    let _ = x.digest()
    let y = x.copy()
    x.write(b"x")
    y.write(b"y")
    assert_eq(x.digest(), @md5.hash(t_concat_bytes(msg, b"x")))
    assert_eq(y.digest(), @md5.hash(t_concat_bytes(msg, b"y")))
    y.reset()
    assert_eq(y.digest(), @md5.hash(b""))
    assert_eq(x.digest(), @md5.hash(t_concat_bytes(msg, b"x")))
  }
}

///|
test "Hasher write neither retains nor mutates caller views" {
  let pat = t_pattern_bytes(130, 5)
  let fa = FixedArray::make(200, b'\xEE')
  fa.blit_from_bytes(20, pat, 0, 130)
  let bs = fa.unsafe_reinterpret_as_bytes()
  let view = bs[20:150]
  assert_eq(view.start_offset(), 20)
  assert_eq(view.length(), 130)
  let h = @md5.Hasher::new()
  h.write(view)
  // Scribble over the entire backing buffer after write() returns.
  for i in 0..<fa.length() {
    fa[i] = b'\x00'
  }
  assert_eq(h.digest(), @md5.hash(pat))
  let more = b"-after-scribble"
  h.write(more)
  assert_eq(h.digest(), @md5.hash(t_concat_bytes(pat, more)))
  assert_eq(bs[0], b'\x00')
}

///|
test "Hasher streaming fixed chunk sizes with zero-byte writes match hash and core" {
  let backing = t_lcg_bytes(6000, 0xABCDEFU)
  let chunk_sizes = [
    1, 2, 3, 7, 16, 31, 32, 55, 56, 63, 64, 65, 127, 128, 129, 1024,
  ]
  let lengths = [0, 1, 55, 56, 63, 64, 65, 119, 120, 127, 128, 129, 1000, 4099]
  for ci in 0..<chunk_sizes.length() {
    let cs = chunk_sizes[ci]
    for li in 0..<lengths.length() {
      let n = lengths[li]
      let view = backing[7:7 + n]
      assert_eq(view.start_offset(), 7)
      let h = @md5.Hasher::new(simd=(ci + li) % 2 == 0)
      let ch = @core_md5.Md5()
      let mut pos = 0
      while pos < n {
        h.write(view[pos:pos])
        ch.update(view[pos:pos])
        let left = n - pos
        let take = if cs < left { cs } else { left }
        h.write(view[pos:pos + take])
        ch.update(view[pos:pos + take])
        pos += take
      }
      let want = @md5.hash(view, simd=false)
      assert_eq(h.digest(), want)
      assert_eq(h.digest(), @core_md5.sum(view))
      assert_eq(h.digest(), ch.finish())
      assert_eq(ch.finish(), ch.finish())
    }
  }
}

///|
test "Hasher random streaming splits mid-stream digests and core streaming parity" {
  let backing = t_lcg_bytes(200000, 0x11223344U)
  let mut rng = 0xDEADBEEFU
  for _t in 0..<150 {
    rng = rng * 1664525U + 1013904223U
    let n = (rng % 3001U).reinterpret_as_int()
    rng = rng * 1664525U + 1013904223U
    let off = (rng % 32U).reinterpret_as_int()
    let view = backing[off:off + n]
    for simd in [false, true] {
      let h = @md5.Hasher::new(simd~)
      let ch = @core_md5.Md5()
      let mut pos = 0
      let mut step = 0
      while pos < n {
        rng = rng * 1664525U + 1013904223U
        let want_step = (rng % 250U).reinterpret_as_int()
        if step % 3 == 0 {
          h.write(view[pos:pos])
          ch.update(view[pos:pos])
        }
        let left = n - pos
        let take = if want_step < left { want_step } else { left }
        h.write(view[pos:pos + take])
        ch.update(view[pos:pos + take])
        pos += take
        step += 1
        if step % 4 == 0 {
          assert_eq(h.digest(), ch.finish())
          assert_eq(h.digest(), @core_md5.sum(view[:pos]))
        }
      }
      assert_eq(h.digest(), @md5.hash(view, simd=false))
      assert_eq(h.digest(), @md5.hash(view, simd=true))
      assert_eq(h.digest(), @core_md5.sum(view))
      assert_eq(h.digest(), ch.finish())
    }
  }
}

///|
test "hash_many empty single all-empty and non-aliasing results" {
  let empty : Array[BytesView] = []
  let e0 = @md5.hash_many(empty)
  let e1 = @md5.hash_many(empty, simd=false)
  assert_eq(e0.length(), 0)
  assert_eq(e1.length(), 0)
  assert_false(physical_equal(e0, e1))
  let backing = t_pattern_bytes(256, 1)
  for cnt in 0..<=17 {
    let views : Array[BytesView] = []
    for j in 0..<cnt {
      let off = j % 32
      views.push(backing[off:off])
    }
    let rs = @md5.hash_many(views, simd=false)
    let rv = @md5.hash_many(views, simd=true)
    assert_eq(rs.length(), cnt)
    assert_eq(rv.length(), cnt)
    for j in 0..<cnt {
      assert_eq(rs[j], @md5.hash(b"", simd=false))
      assert_eq(rv[j], @md5.hash(b""))
      assert_eq(rs[j], @core_md5.sum(views[j]))
    }
    if cnt >= 2 {
      assert_false(physical_equal(rs[0], rs[1]))
      assert_false(physical_equal(rv[0], rv[1]))
    }
  }
  for n in 0..<=130 {
    let views : Array[BytesView] = [backing[3:3 + n]]
    let rs = @md5.hash_many(views, simd=false)
    let rv = @md5.hash_many(views, simd=true)
    assert_eq(rs.length(), 1)
    assert_eq(rv.length(), 1)
    assert_eq(rv[0], @md5.hash(views[0]))
    assert_eq(rs[0], @core_md5.sum(views[0]))
  }
}

///|
test "hash_many exhaustive batch counts 0..70 match hash core and SIMD parity" {
  let backing = t_lcg_bytes(200000, 0x55667788U)
  let bounds = [0, 1, 55, 56, 63, 64, 65, 119, 120, 121, 127, 128]
  for n in 0..<=70 {
    let views : Array[BytesView] = []
    for j in 0..<n {
      let ln = if j % 3 == 0 {
        bounds[(j + n) % bounds.length()]
      } else {
        (j * 37 + n * 13) % 700
      }
      let off = (j * 11 + n) % 32
      views.push(backing[off:off + ln])
    }
    let before_views = views.copy()
    let rs = @md5.hash_many(views, simd=false)
    let rv = @md5.hash_many(views, simd=true)
    assert_eq(rs.length(), n)
    assert_eq(rv.length(), n)
    assert_false(physical_equal(rs, rv))
    for j in 0..<n {
      let want = @md5.hash(views[j], simd=false)
      assert_eq(rs[j], want)
      assert_eq(rv[j], want)
      assert_eq(rs[j], @core_md5.sum(views[j]))
      assert_eq(rs[j].length(), 16)
      assert_eq(views[j], before_views[j])
    }
  }
}

///|
test "hash_many SIMD boundary combinations and large unequal lengths match core" {
  let backing = t_lcg_bytes(300000, 0x13579BDFU)
  let pool = [
    0, 1, 2, 54, 55, 56, 57, 63, 64, 65, 118, 119, 120, 121, 127, 128, 129, 200,
    500,
  ]
  let pl = pool.length()
  for i in 0..<pl {
    for j in 0..<pl {
      let lens = [
        pool[i],
        pool[j],
        pool[(i + j) % pl],
        pool[(2 * i + 3 * j) % pl],
      ]
      let views : Array[BytesView] = []
      for l in 0..<4 {
        let off = (i * 3 + l * 7) % 32
        views.push(backing[off:off + lens[l]])
      }
      let rs = @md5.hash_many(views, simd=false)
      let rv = @md5.hash_many(views, simd=true)
      for l in 0..<4 {
        assert_eq(rv[l], rs[l])
        assert_eq(rv[l], @core_md5.sum(views[l]))
      }
    }
  }
  let big_lens : Array[Array[Int32]] = [
    [64, 4096, 1023, 8191],
    [4096, 4152, 65, 65536],
    [65536, 1, 0, 65537],
    [65536, 65536, 65536, 65536],
    [65535, 65536, 65537, 65538],
    [131072, 100000, 3, 77777],
    [1024, 1024, 1024, 1024],
    [1024, 1025, 1023, 1080],
    [56, 120, 56, 120],
    [55, 119, 55, 119],
  ]
  for lens in big_lens {
    let views : Array[BytesView] = []
    for l in 0..<4 {
      let off = l * 7 + 1
      views.push(backing[off:off + lens[l]])
    }
    let rs = @md5.hash_many(views, simd=false)
    let rv = @md5.hash_many(views, simd=true)
    assert_eq(rs, rv)
    for l in 0..<4 {
      assert_eq(rv[l], @md5.hash(views[l], simd=false))
      assert_eq(rv[l], @core_md5.sum(views[l]))
    }
  }
}

///|
test "hash_many preserves caller canaries and view contents" {
  let cnt = 29
  let stride = 640
  let fa = FixedArray::make(cnt * stride + 64, b'\x5A')
  let expected_msgs : Array[Bytes] = []
  let views : Array[BytesView] = []
  let pool = [0, 1, 55, 56, 63, 64, 65, 119, 120, 121, 500]
  let bs = fa.unsafe_reinterpret_as_bytes()
  for j in 0..<cnt {
    let ln = pool[j % 11]
    let start = 37 + j * stride
    let msg = t_pattern_bytes(ln, j * 17 + 3)
    expected_msgs.push(@core_md5.sum(msg))
    fa.blit_from_bytes(start, msg, 0, ln)
    views.push(bs[start:start + ln])
  }
  let before : Array[Byte] = []
  for i in 0..<fa.length() {
    before.push(fa[i])
  }
  let rs = @md5.hash_many(views, simd=false)
  let rv = @md5.hash_many(views, simd=true)
  assert_eq(bs.length(), fa.length())
  for j in 0..<cnt {
    assert_eq(rs[j], expected_msgs[j])
    assert_eq(rv[j], expected_msgs[j])
    assert_eq(rv[j], @md5.hash(views[j]))
    assert_eq(rv[j], @core_md5.sum(views[j]))
    assert_eq(rs[j].length(), 16)
  }
  for i in 0..<fa.length() {
    assert_eq(fa[i], before[i])
  }
  for i in 0..<37 {
    assert_eq(fa[i], b'\x5A')
  }
  for j in 0..<(cnt - 1) {
    let ln = pool[j % 11]
    let gap_start = 37 + j * stride + ln
    let gap_end = 37 + (j + 1) * stride
    for i in gap_start..<gap_end {
      assert_eq(fa[i], b'\x5A')
    }
  }
  let last_ln = pool[(cnt - 1) % 11]
  for i in (37 + (cnt - 1) * stride + last_ln)..<fa.length() {
    assert_eq(fa[i], b'\x5A')
  }
}

///|
test "doc and README.mbt.md example statements typecheck and hold" {
  // api.mbt hash doc example
  let expected = b"\x90\x01\x50\x98\x3c\xd2\x4f\xb0\xd6\x96\x3f\x7d\x28\xe1\x7f\x72"
  assert_eq(@md5.hash(b"abc"), expected)
  assert_eq(@md5.hash(b"abc", simd=false), expected)
  assert_eq(
    @md5.hash(b""),
    b"\xd4\x1d\x8c\xd9\x8f\x00\xb2\x04\xe9\x80\x09\x98\xec\xf8\x42\x7e",
  )
  assert_eq(@md5.hash(b"abc").length(), 16)

  // api.mbt hash_many doc example
  let views : Array[BytesView] = [b"", b"abc", b"md5 batch"]
  let a = @md5.hash_many(views)
  let b = @md5.hash_many(views, simd=false)
  assert_eq(a, b)
  assert_eq(a.length(), 3)
  assert_eq(a[1], @md5.hash(b"abc"))
  assert_eq(a[0], @md5.hash(b""))
  assert_eq(@md5.hash_many([]).length(), 0)

  // api.mbt Hasher examples
  let h_new = @md5.Hasher::new(simd=false)
  h_new.write(b"abc")
  assert_eq(h_new.digest(), @md5.hash(b"abc"))
  let h_w = @md5.Hasher::new()
  h_w.write(b"a")
  h_w.write(b"")
  h_w.write(b"bc")
  assert_eq(h_w.digest(), @md5.hash(b"abc"))
  let h_d = @md5.Hasher::new()
  h_d.write(b"ab")
  let first_d = h_d.digest()
  assert_eq(first_d, h_d.digest())
  h_d.write(b"c")
  assert_eq(first_d, @md5.hash(b"ab"))
  assert_eq(h_d.digest(), @md5.hash(b"abc"))
  let h_r = @md5.Hasher::new()
  h_r.write(b"ignored")
  h_r.reset()
  assert_eq(h_r.digest(), @md5.hash(b""))
  let h_c = @md5.Hasher::new()
  h_c.write(b"foo")
  let c_c = h_c.copy()
  h_c.write(b"bar")
  c_c.write(b"baz")
  assert_eq(h_c.digest(), @md5.hash(b"foobar"))
  assert_eq(c_c.digest(), @md5.hash(b"foobaz"))

  // README.mbt.md examples
  assert_eq(@md5.hash(b"abc"[:], simd=true), expected)
  let r_views : Array[BytesView] = [b"", b"abc", b"abcdef"]
  let r_many = @md5.hash_many(r_views, simd=true)
  assert_eq(r_many, @md5.hash_many(r_views, simd=false))
  assert_eq(r_many[1], expected)
  assert_eq(r_many[0], @md5.hash(b""))
  let rh = @md5.Hasher::new(simd=true)
  rh.write(b"a")
  let partial = rh.digest()
  assert_eq(partial, @md5.hash(b"a"))
  let branch = rh.copy()
  rh.write(b"bc")
  branch.write(b"d")
  assert_eq(rh.digest(), @md5.hash(b"abc"))
  assert_eq(branch.digest(), @md5.hash(b"ad"))
  assert_eq(partial, @md5.hash(b"a"))
  rh.reset()
  assert_eq(rh.digest(), @md5.hash(b""))
}
