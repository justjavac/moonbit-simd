///|
/// Concatenates two byte views into freshly owned `Bytes` for continuation oracles.
fn test_concat(a : BytesView, b : BytesView) -> Bytes {
  let out = FixedArray::make(a.length() + b.length(), b'\x00')
  for i in 0..<a.length() {
    out[i] = a[i]
  }
  for i in 0..<b.length() {
    out[a.length() + i] = b[i]
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Builds view-relative pattern `Bytes` of `length` bytes for streaming tests.
fn test_pattern_owned(length : Int32, seed : Int32) -> Bytes {
  Bytes::makei(length, i => vector_pattern_byte(i, seed))
}

///|
test "concatenation and continuation laws hold for all split points" {
  let msg = test_pattern_owned(700, 17)
  assert_eq(msg.length(), 700)
  for s in 0..<=700 {
    let a = msg[0:s]
    let b = msg[s:700]
    let joined = test_concat(a, b)
    assert_eq(joined, msg)
    for simd_first in [false, true] {
      for simd_second in [false, true] {
        let first = @crc32c.crc32c_update(0U, a, simd=simd_first)
        assert_eq(first, @crc32c.crc32c(a, simd=simd_first))
        let continued = @crc32c.crc32c_update(first, b, simd=simd_second)
        assert_eq(continued, @crc32c.crc32c(joined, simd=false))
      }
    }
    // Nonzero starting finalized state also obeys continuation associativity.
    let init = 0x12345678U ^ (s.reinterpret_as_uint() * 2654435761U)
    let ab = @crc32c.crc32c_update(
      @crc32c.crc32c_update(init, a, simd=false),
      b,
      simd=true,
    )
    let ba = @crc32c.crc32c_update(init, joined, simd=false)
    assert_eq(ab, ba)
  }
}

///|
test "empty input preserves every finalized initial state including nonzero offsets" {
  let backing = test_pattern_owned(64, 9)
  let inits : Array[UInt32] = [
    0U, 1U, 0x7FFFFFFFU, 0x80000000U, 0xFFFFFFFEU, 0xFFFFFFFFU, 0xDEADBEEFU, 0xE3069283U,
  ]
  for init in inits {
    assert_eq(@crc32c.crc32c_update(init, b"", simd=false), init)
    assert_eq(@crc32c.crc32c_update(init, b"", simd=true), init)
    assert_eq(@crc32c.crc32c_update(init, backing[0:0], simd=true), init)
    assert_eq(@crc32c.crc32c_update(init, backing[5:5], simd=false), init)
    assert_eq(@crc32c.crc32c_update(init, backing[5:5], simd=true), init)
    assert_eq(@crc32c.crc32c_update(init, backing[64:64], simd=true), init)
  }
  assert_eq(@crc32c.crc32c(backing[5:5], simd=false), 0U)
  assert_eq(@crc32c.crc32c(backing[5:5], simd=true), 0U)
  assert_eq(@crc32c.crc32c(backing[5:5]), 0U)
}

///|
test "streaming fixed chunk sizes and random splits with empty writes match Python oracle" {
  let length = 70000
  let seed = 29
  let backing = vector_canary_backing(length, 3, seed)
  let view = backing[3:3 + length]
  let expected : UInt32 = 0x7FD3150FU
  assert_eq(@crc32c.crc32c(view, simd=false), expected)
  assert_eq(@crc32c.crc32c(view, simd=true), expected)
  let chunk_sizes : Array[Int32] = [
    1, 2, 3, 4, 7, 8, 15, 16, 31, 32, 63, 64, 65, 127, 128, 129, 255, 256, 257, 1024,
  ]
  for chunk_size in chunk_sizes {
    for simd in [false, true] {
      let mut acc = 0U
      let mut pos = 0
      while pos < length {
        let stop = if pos + chunk_size < length {
          pos + chunk_size
        } else {
          length
        }
        if pos / chunk_size % 3 == 0 {
          acc = @crc32c.crc32c_update(acc, view[pos:pos], simd~)
        }
        acc = @crc32c.crc32c_update(acc, view[pos:stop], simd~)
        pos = stop
      }
      assert_eq(acc, expected)
    }
  }
  // Deterministic LCG random chunk splits with frequent empty updates.
  let mut state = 0x9E3779B9U
  for round in 0..<20 {
    let simd_a = round % 2 == 0
    let simd_b = round % 3 == 0
    let mut acc = 0U
    let mut pos = 0
    while pos < length {
      state = state * 1664525U + 1013904223U
      let step = (state % 600U).reinterpret_as_int()
      acc = @crc32c.crc32c_update(acc, view[pos:pos], simd=simd_a)
      if step == 0 {
        state = state * 1664525U + 1013904223U
      } else {
        let stop = if pos + step < length { pos + step } else { length }
        acc = @crc32c.crc32c_update(acc, view[pos:stop], simd=simd_b)
        pos = stop
      }
    }
    assert_eq(acc, expected)
  }
}

///|
test "caller input bytes are never mutated by one-shot or continuation calls" {
  let n = 5000
  let fa = FixedArray::make(n + 32, b'\x00')
  for i in 0..<(n + 32) {
    fa[i] = ((i * 37 + 11) & 0xFF).to_byte()
  }
  let backing = fa.unsafe_reinterpret_as_bytes()
  let snapshot = Bytes::makei(backing.length(), i => backing[i])
  assert_eq(backing, snapshot)
  for simd in [false, true] {
    let c1 = @crc32c.crc32c(backing, simd~)
    assert_eq(c1, @crc32c.crc32c_update(0U, backing, simd~))
    let view = backing[13:n + 13]
    let sub = @crc32c.crc32c_update(c1, view, simd~)
    assert_eq(
      sub,
      @crc32c.crc32c_update(
        @crc32c.crc32c(backing, simd=false),
        view,
        simd=false,
      ),
    )
    assert_eq(backing, snapshot)
  }
  assert_eq(backing, snapshot)
}

///|
test "bytes outside view bounds never affect result regardless of sentinel values" {
  let lengths : Array[Int32] = [
    0, 1, 15, 16, 17, 31, 32, 33, 63, 64, 65, 127, 128, 129, 255, 256, 257, 511,
    512, 1023, 1024, 1025, 4095, 4096, 4097,
  ]
  let offsets : Array[Int32] = [0, 1, 2, 3, 7, 15, 16, 31]
  for length in lengths {
    for offset in offsets {
      let total = length + offset + 32
      let zeros_pad = FixedArray::make(total, b'\x00')
      let ff_pad = FixedArray::make(total, b'\xFF')
      for i in 0..<length {
        let byte = vector_pattern_byte(i, 23)
        zeros_pad[offset + i] = byte
        ff_pad[offset + i] = byte
      }
      let b_zero = zeros_pad.unsafe_reinterpret_as_bytes()
      let b_ff = ff_pad.unsafe_reinterpret_as_bytes()
      let vz = b_zero[offset:offset + length]
      let vf = b_ff[offset:offset + length]
      let owned = vz.to_owned()
      let expected = @crc32c.crc32c(owned, simd=false)
      for simd in [false, true] {
        assert_eq(@crc32c.crc32c(vz, simd~), expected)
        assert_eq(@crc32c.crc32c(vf, simd~), expected)
        assert_eq(@crc32c.crc32c(vf.to_owned(), simd~), expected)
      }
    }
  }
}

///|
test "split equivalence around braid block boundaries with mixed modes" {
  let length = 2049
  let backing = vector_canary_backing(length, 1, 41)
  let view = backing[1:1 + length]
  let expected : UInt32 = 0xB783F2CCU
  assert_eq(@crc32c.crc32c(view, simd=false), expected)
  assert_eq(@crc32c.crc32c(view, simd=true), expected)
  let cuts : Array[Int32] = [
    1, 7, 15, 16, 17, 31, 32, 33, 127, 128, 255, 256, 257, 511, 512, 1024, 2048,
  ]
  for cut in cuts {
    let a = view[0:cut]
    let b = view[cut:]
    for sa in [false, true] {
      for sb in [false, true] {
        let acc = @crc32c.crc32c_update(0U, a, simd=sa)
        assert_eq(@crc32c.crc32c_update(acc, b, simd=sb), expected)
      }
    }
  }
}
