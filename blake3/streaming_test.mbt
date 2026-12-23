///|
test "Hasher assignment aliases state while copy is deeply independent" {
  let input = Bytes::makei(20000, i => (i * 19 % 251).to_byte())
  for simd in [true, false] {
    let h = @blake3.Hasher::new(simd~)
    h.write(input[0:5000])
    let alias_h = h
    alias_h.write(input[5000:7000])
    assert_eq(h.digest(), @blake3.hash(input[:7000], simd~))

    // Deep copy at a mid-chunk position; then diverge both states.
    let mid_copy = h.copy()
    h.write(input[7000:17001])
    mid_copy.write(input[7000:12003])
    assert_eq(h.digest(), @blake3.hash(input[:17001], simd~))
    assert_eq(mid_copy.digest(), @blake3.hash(input[:12003], simd~))
    assert_eq(
      mid_copy.xof(length=777),
      @blake3.hash_xof(input[:12003], length=777, simd~),
    )
    // Resetting original must not reset copy.
    h.reset()
    assert_eq(h.digest(), @blake3.hash(b""[:], simd~))
    assert_eq(mid_copy.digest(), @blake3.hash(input[:12003], simd~))
    // Resetting copy must not affect a fresh branch from a snapshot.
    let snap = mid_copy.copy()
    mid_copy.reset()
    snap.write(b"tail bytes")
    let snap_input = Bytes::makei(12013, i => {
      if i < 12003 {
        input[i]
      } else {
        b"tail bytes"[i - 12003]
      }
    })
    assert_eq(snap.digest(), @blake3.hash(snap_input, simd~))
    assert_eq(
      snap.xof(length=100),
      @blake3.hash_xof(snap_input, length=100, simd~),
    )
    assert_eq(mid_copy.digest(), @blake3.hash(b""[:], simd~))
    assert_eq(mid_copy.xof(length=65), @blake3.hash_xof(b""[:], length=65))

    // Copy after reading and before any write.
    let empty_h = @blake3.Hasher::new(simd~)
    let empty_copy = empty_h.copy()
    empty_h.write(b"abc")
    assert_eq(empty_h.digest(), @blake3.hash(b"abc", simd~))
    assert_eq(empty_copy.digest(), @blake3.hash(b""[:], simd~))
  }
}

///|
test "Hasher reset reuse and non-consuming XOF cursor contract" {
  for simd in [true, false] {
    let h = @blake3.Hasher::new(simd~)
    for round in 0..<25 {
      let len = round * 1373 % 19000
      let data = Bytes::makei(len, i => ((i + round) % 251).to_byte())
      h.write(data)
      let d1 = h.digest()
      let d2 = h.digest()
      assert_eq(d1, d2)
      assert_eq(d1, @blake3.hash(data, simd~))
      assert_eq(h.xof(length=32), d1)
      assert_eq(h.xof(length=32), h.xof(length=32))
      let x100 = h.xof(length=100)
      assert_eq(h.xof(length=100), x100)
      assert_eq(x100[:32].to_owned(), d1)
      assert_eq(x100[:10].to_owned(), h.xof(length=10))
      assert_eq(h.xof(length=0), b"")
      assert_eq(h.xof(length=-100), b"")
      // Continue writing after reads changes digest and extended prefix.
      let extra_len = if len >= 7 { 7 } else { len }
      let combined = Bytes::makei(len + extra_len, i => {
        if i < len {
          data[i]
        } else {
          data[i - len]
        }
      })
      h.write(data[:extra_len])
      assert_eq(h.digest(), @blake3.hash(combined, simd~))
      assert_eq(
        h.xof(length=150),
        @blake3.hash_xof(combined, length=150, simd~),
      )
      h.reset()
    }
  }
}
