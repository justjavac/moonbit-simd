///|
/// Independent per-byte Adler-32 oracle reducing modulo `65521` after every byte.
fn ref_adler32(data : BytesView, initial : UInt32) -> UInt32 {
  let mut s1 = (initial & 0xFFFFU) % 65521U
  let mut s2 = (initial >> 16) % 65521U
  for i in 0..<data.length() {
    s1 = (s1 + data[i].to_uint()) % 65521U
    s2 = (s2 + s1) % 65521U
  }
  (s2 << 16) | s1
}

///|
/// Deterministic xorshift32 step returning `(next_state, byte)` without shared state.
fn next_prng_byte(state : UInt32) -> (UInt32, Byte) {
  let mut x = state
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  (x, ((x >> 11) & 0xFFU).to_byte())
}

///|
/// Builds a deterministic pseudorandom `Bytes` of `length` bytes from `seed`.
fn prng_bytes(length : Int32, seed : UInt32) -> Bytes {
  let mut state = if seed == 0U { 0x9E3779B9U } else { seed }
  Bytes::makei(length, _ => {
    let (next, b) = next_prng_byte(state)
    state = next
    b
  })
}

///|
/// Concatenates two `Bytes` into a fresh `Bytes` for continuation checks.
fn concat_bytes(a : Bytes, b : Bytes) -> Bytes {
  Bytes::makei(a.length() + b.length(), i => {
    if i < a.length() {
      a[i]
    } else {
      b[i - a.length()]
    }
  })
}

///|
test "independent per-byte oracle agrees with Python matrix subset" {
  for row_idx in [0, 5, 16, 17, 21, 33, 66, 87] {
    let (length, pattern, expected_row) = zlib_expected_matrix[row_idx]
    let data = make_vector_input(length, pattern)
    for i in 0..<vector_initials.length() {
      assert_eq(ref_adler32(data[:], vector_initials[i]), expected_row[i])
    }
  }
}

///|
test "tail lengths, offsets, and boundary lengths are bit-identical across modes" {
  let lengths : Array[Int32] = []
  for n in 0..<600 {
    lengths.push(n)
  }
  for
    n in [
      1023, 1024, 1025, 4095, 4096, 4097, 5535, 5536, 5537, 5551, 5552, 5553, 5554,
      11007, 11008, 11009, 11104, 65535, 65536, 65537, 131071, 131072,
    ] {
    lengths.push(n)
  }
  let initials : Array[UInt32] = [
    1U, 0U, 0xFFFFFFFFU, 0xFFFF0000U, 0x0000FFFFU, 0x12345678U, 65520U, 65521U, 65522U,
    0x80000000U,
  ]
  let raw = prng_bytes(65600, 0xABCDEF01U)
  let all_ff = Bytes::make(65600, b'\xFF')
  let mut case_no = 0
  for n in lengths {
    for off in [0, 1, 3, 7, 15] {
      let view = raw[off:off + n]
      let ff_view = all_ff[off:off + n]
      let initial = initials[case_no % initials.length()]
      let expected = ref_adler32(view, initial)
      assert_eq(@adler32.adler32(view, initial~, simd=false), expected)
      assert_eq(@adler32.adler32(view, initial~, simd=true), expected)
      let ff_expected = ref_adler32(ff_view, initial)
      assert_eq(@adler32.adler32(ff_view, initial~, simd=false), ff_expected)
      assert_eq(@adler32.adler32(ff_view, initial~, simd=true), ff_expected)
      case_no += 1
    }
  }
  for n in [1048575, 1048576, 1048577] {
    let big = prng_bytes(n + 16, n.reinterpret_as_uint())
    let view = big[15:15 + n]
    let initial = initials[n % initials.length()]
    assert_eq(
      @adler32.adler32(view, initial~, simd=false),
      ref_adler32(view, initial),
    )
    assert_eq(
      @adler32.adler32(view, initial~, simd=true),
      @adler32.adler32(view, initial~, simd=false),
    )
  }
}

///|
test "continuation law holds for arbitrary initials and splits" {
  let mut state = 0xC0FFEE11U
  for trial in 0..<300 {
    let len_a = trial * 73 % 17000
    let len_b = trial * 131 % 17000
    state = state * 1664525U + 1013904223U
    let init = if trial % 5 == 0 { state } else { state % 65521U }
    let a = prng_bytes(len_a, state ^ 0x11111111U)
    let b = prng_bytes(len_b, state ^ 0x22222222U)
    let whole = concat_bytes(a, b)
    for simd in [false, true] {
      let pre = @adler32.adler32(a, initial=init, simd~)
      let joined = @adler32.adler32(whole, initial=init, simd~)
      let cont = @adler32.adler32(b, initial=pre, simd~)
      assert_eq(cont, joined)
      assert_eq(cont, ref_adler32(whole[:], init))
    }
  }
}

///|
test "streaming with fixed chunk sizes matches one-shot across lengths and offsets" {
  let chunk_sizes = [1, 2, 3, 15, 16, 17, 64, 5536, 5552, 5553, 10000]
  let lengths = [
    0, 1, 2, 15, 16, 17, 63, 64, 65, 255, 256, 257, 4096, 5535, 5536, 5551, 5552,
    5553, 11104, 65536,
  ]
  let initials : Array[UInt32] = [1U, 0U, 0xFFFFFFFFU, 0x12345678U]
  let max_len = 65536 + 32
  let raw = prng_bytes(max_len, 0x51515151U)
  for n in lengths {
    for off in [0, 1, 3, 7, 15] {
      let view = raw[off:off + n]
      for init in initials {
        let expected = @adler32.adler32(view, initial=init, simd=false)
        for simd in [false, true] {
          for chunk in chunk_sizes {
            let h = @adler32.Adler32::new(initial=init, simd~)
            let mut at = 0
            while at < n {
              let rem = n - at
              let take = if rem < chunk { rem } else { chunk }
              h.update(view[at:at + take])
              // Empty updates interleaved must never change `value()`.
              h.update(view[at:at])
              at += take
            }
            assert_eq(h.value(), expected)
          }
        }
      }
    }
  }
  // Large inputs up to 250000 bytes with medium and large streaming chunks.
  let big = prng_bytes(250000 + 16, 0x77777777U)
  for n in [131072, 249999, 250000] {
    for off in [0, 1, 15] {
      let view = big[off:off + n]
      for chunk in [64, 1024, 5536, 5552, 5553, 16384] {
        for simd in [false, true] {
          let h = @adler32.Adler32::new(simd~)
          let mut at = 0
          while at < n {
            let rem = n - at
            let take = if rem < chunk { rem } else { chunk }
            h.update(view[at:at + take])
            at += take
          }
          assert_eq(h.value(), @adler32.adler32(view, simd~))
        }
      }
    }
  }
}

///|
test "streaming with random chunk sizes in 1..7000 matches reference" {
  let raw = prng_bytes(250016, 0x2468ACE0U)
  let mut state = 0x13579BDFU
  for _ in 0..<100 {
    state = state * 1664525U + 1013904223U
    let n = (state % 250001U).reinterpret_as_int()
    state = state * 1664525U + 1013904223U
    let off = (state % 16U).reinterpret_as_int()
    state = state * 1664525U + 1013904223U
    let init = if state % 3U == 0U { state } else { 1U }
    let view = raw[off:off + n]
    let expected = ref_adler32(view, init)
    for simd in [false, true] {
      let h = @adler32.Adler32::new(initial=init, simd~)
      let mut at = 0
      while at < n {
        state = state * 1664525U + 1013904223U
        let chunk = (state % 7000U).reinterpret_as_int() + 1
        let rem = n - at
        let take = if rem < chunk { rem } else { chunk }
        h.update(view[at:at + take])
        at += take
      }
      assert_eq(h.value(), expected)
      assert_eq(h.value(), @adler32.adler32(view, initial=init, simd~))
    }
  }
  // Byte-at-a-time across two NMAX batches to stress minimal streaming splits.
  let view = raw[3:3 + 11105]
  for simd in [false, true] {
    let h = @adler32.Adler32::new(initial=0xFFFFFFFFU, simd~)
    for i in 0..<view.length() {
      h.update(view[i:i + 1])
      if i % 1024 == 0 || i > 11090 {
        assert_eq(h.value(), ref_adler32(view[:i + 1], 0xFFFFFFFFU))
      }
    }
    assert_eq(
      h.value(),
      @adler32.adler32(view, initial=0xFFFFFFFFU, simd=false),
    )
  }
}

///|
test "value is non-consuming and reference aliasing is observable" {
  let data = prng_bytes(30000, 0x99999999U)
  for simd in [false, true] {
    let h = @adler32.Adler32::new(initial=0x12345678U, simd~)
    assert_eq(h.value(), @adler32.adler32(b"", initial=0x12345678U))
    h.update(data[0:7000])
    let v1 = h.value()
    assert_eq(h.value(), v1)
    assert_eq(h.value(), v1)
    h.update(data[7000:7001])
    assert_eq(
      h.value(),
      @adler32.adler32(data[0:7001], initial=0x12345678U, simd~),
    )
    // Assignment aliases the same reference.
    let alias_h = h
    alias_h.update(data[7001:12000])
    assert_eq(h.value(), alias_h.value())
    assert_eq(
      h.value(),
      @adler32.adler32(data[0:12000], initial=0x12345678U, simd~),
    )
    // Reading value() does not affect further updates.
    assert_eq(h.value(), alias_h.value())
  }
}

///|
test "copy creates independent state and reset preserves simd policy" {
  let data = prng_bytes(40000, 0xABCDEF11U)
  for simd in [false, true] {
    let base = @adler32.Adler32::new(initial=1U, simd~)
    base.update(data[0:12345])
    let snapshot = base.value()
    assert_true(physical_equal(base, base))
    assert_true(!physical_equal(base, base.copy()))
    let branch = base.copy()
    branch.update(data[12345:20000])
    assert_eq(base.value(), snapshot)
    assert_eq(
      branch.value(),
      @adler32.adler32(data[0:20000], initial=1U, simd=false),
    )
    base.update(data[12345:13000])
    assert_eq(base.value(), @adler32.adler32(data[0:13000], initial=1U))
    assert_eq(branch.value(), @adler32.adler32(data[0:20000], initial=1U))

    // Reset on copy does not reset original; reset preserves simd selection.
    branch.reset(initial=0xFFFFFFFFU)
    assert_eq(branch.value(), 0x000E000EU)
    assert_eq(base.value(), @adler32.adler32(data[0:13000], initial=1U))
    branch.update(data[30000:35000])
    assert_eq(
      branch.value(),
      @adler32.adler32(data[30000:35000], initial=0xFFFFFFFFU, simd~),
    )

    // Reset on original with default initial and custom initials.
    base.reset()
    assert_eq(base.value(), 1U)
    base.update(data[20000:25000])
    assert_eq(base.value(), @adler32.adler32(data[20000:25000], simd~))
    base.reset(initial=65521U)
    assert_eq(base.value(), 0U)
    base.reset(initial=65520U)
    assert_eq(base.value(), 65520U)
  }
}

///|
test "subviews ending exactly at backing buffer end never over-read" {
  let lengths = [0, 1, 15, 16, 17, 31, 32, 33, 255, 256, 257, 5551, 5552, 5553]
  for n in lengths {
    // Backing length is n + odd offset so view start is unaligned and end is exact.
    let backing = prng_bytes(n + 7, (n * 7919 + 13).reinterpret_as_uint())
    let view = backing[7:n + 7]
    assert_eq(view.length(), n)
    assert_eq(view.start_offset(), 7)
    for initial in [1U, 0xFFFFFFFFU, 0x12345678U] {
      assert_eq(
        @adler32.adler32(view, initial~, simd=false),
        ref_adler32(view, initial),
      )
      assert_eq(
        @adler32.adler32(view, initial~, simd=true),
        ref_adler32(view, initial),
      )
    }
  }
}
