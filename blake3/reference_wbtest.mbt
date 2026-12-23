///|
/// Independent textbook BLAKE3 IV for the spec reference in tests.
let ref_iv_words : Array[UInt32] = [
  0x6A09E667U, 0xBB67AE85U, 0x3C6EF372U, 0xA54FF53AU, 0x510E527FU, 0x9B05688CU, 0x1F83D9ABU,
  0x5BE0CD19U,
]

///|
/// Single-step message permutation from the BLAKE3 specification.
let ref_perm : Array[Int32] = [
  2, 6, 3, 10, 7, 0, 4, 13, 1, 11, 12, 5, 9, 14, 15, 8,
]

///|
/// Independent rotate-right written directly from the spec definition.
fn ref_rotr(x : UInt32, bits : Int32) -> UInt32 {
  (x >> bits) | (x << (32 - bits))
}

///|
/// Independent spec G function over `Array[UInt32]` state.
fn ref_g(
  s : Array[UInt32],
  a : Int32,
  b : Int32,
  c : Int32,
  d : Int32,
  mx : UInt32,
  my : UInt32,
) -> Unit {
  s[a] = s[a] + s[b] + mx
  s[d] = ref_rotr(s[d] ^ s[a], 16)
  s[c] = s[c] + s[d]
  s[b] = ref_rotr(s[b] ^ s[c], 12)
  s[a] = s[a] + s[b] + my
  s[d] = ref_rotr(s[d] ^ s[a], 8)
  s[c] = s[c] + s[d]
  s[b] = ref_rotr(s[b] ^ s[c], 7)
}

///|
/// Independent textbook pre-feed-forward compression over a 64-byte array.
/// Returns the 16 state words after seven rounds (before feed-forward XOR).
fn ref_compress_pre_words(
  cv : Array[UInt32],
  block : FixedArray[Byte],
  block_len : UInt32,
  counter : UInt64,
  flags : UInt32,
) -> Array[UInt32] {
  let m : Array[UInt32] = Array::make(16, 0U)
  for i in 0..<16 {
    m[i] = block[i * 4].to_uint() |
      (block[i * 4 + 1].to_uint() << 8) |
      (block[i * 4 + 2].to_uint() << 16) |
      (block[i * 4 + 3].to_uint() << 24)
  }
  let s : Array[UInt32] = [
    cv[0],
    cv[1],
    cv[2],
    cv[3],
    cv[4],
    cv[5],
    cv[6],
    cv[7],
    ref_iv_words[0],
    ref_iv_words[1],
    ref_iv_words[2],
    ref_iv_words[3],
    counter.to_uint(),
    (counter >> 32).to_uint(),
    block_len,
    flags,
  ]
  let schedule : Array[Int32] = [
    0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15,
  ]
  let next_schedule : Array[Int32] = Array::make(16, 0)
  for _r in 0..<7 {
    ref_g(s, 0, 4, 8, 12, m[schedule[0]], m[schedule[1]])
    ref_g(s, 1, 5, 9, 13, m[schedule[2]], m[schedule[3]])
    ref_g(s, 2, 6, 10, 14, m[schedule[4]], m[schedule[5]])
    ref_g(s, 3, 7, 11, 15, m[schedule[6]], m[schedule[7]])
    ref_g(s, 0, 5, 10, 15, m[schedule[8]], m[schedule[9]])
    ref_g(s, 1, 6, 11, 12, m[schedule[10]], m[schedule[11]])
    ref_g(s, 2, 7, 8, 13, m[schedule[12]], m[schedule[13]])
    ref_g(s, 3, 4, 9, 14, m[schedule[14]], m[schedule[15]])
    for i in 0..<16 {
      next_schedule[i] = schedule[ref_perm[i]]
    }
    for i in 0..<16 {
      schedule[i] = next_schedule[i]
    }
  }
  s
}

///|
/// Verifies schedule recurrence direction used by `ref_compress_pre_words`.
test "reference message schedule matches BLAKE3 specification rounds" {
  let block = FixedArray::make(64, b'\x00')
  for i in 0..<64 {
    block[i] = i.to_byte()
  }
  let cv : Array[UInt32] = []
  for i in 0..<8 {
    cv.push((i + 1).reinterpret_as_uint() * 0x01010101U)
  }
  // Round 1 (index 1) uses schedule [2,6,3,10,7,0,4,13,1,11,12,5,9,14,15,8];
  // check via full pre-state equality against compress_pre_scalar on random input.
  let state = FixedArray::make(16, 0U)
  let m_words = FixedArray::make(16, 0U)
  words_from_fixed_bytes(block, 0, m_words)
  let cv_fixed = FixedArray::make(8, 0U)
  for i in 0..<8 {
    cv_fixed[i] = cv[i]
  }
  compress_pre_scalar(cv_fixed, m_words, 64U, 7UL, 3U, state)
  let expected = ref_compress_pre_words(cv, block, 64U, 7UL, 3U)
  for i in 0..<16 {
    assert_eq(state[i], expected[i])
  }
}

///|
/// Applies BLAKE3 feed-forward to a 16-word pre-state given input `cv`.
fn ref_feed_forward(cv : Array[UInt32], pre : Array[UInt32]) -> Array[UInt32] {
  let out : Array[UInt32] = Array::make(16, 0U)
  for i in 0..<8 {
    out[i] = pre[i] ^ pre[i + 8]
    out[i + 8] = pre[i + 8] ^ cv[i]
  }
  out
}

///|
/// Independent full 16-word compression from a 64-byte block buffer.
fn ref_compress_block(
  cv : Array[UInt32],
  block : FixedArray[Byte],
  block_len : UInt32,
  counter : UInt64,
  flags : UInt32,
) -> Array[UInt32] {
  ref_feed_forward(
    cv,
    ref_compress_pre_words(cv, block, block_len, counter, flags),
  )
}

///|
/// Reference root/node state prior to choosing chaining value or XOF output.
priv struct RefOut {
  cv : Array[UInt32]
  block : FixedArray[Byte]
  block_len : UInt32
  counter : UInt64
  flags : UInt32
}

///|
/// Independent non-root chaining value from a reference `RefOut`.
fn ref_cv_bytes(o : RefOut) -> FixedArray[Byte] {
  let words = ref_compress_block(o.cv, o.block, o.block_len, o.counter, o.flags)
  let out = FixedArray::make(32, b'\x00')
  for i in 0..<8 {
    out[i * 4] = words[i].to_byte()
    out[i * 4 + 1] = (words[i] >> 8).to_byte()
    out[i * 4 + 2] = (words[i] >> 16).to_byte()
    out[i * 4 + 3] = (words[i] >> 24).to_byte()
  }
  out
}

///|
/// Builds a reference parent node output from two child CV byte arrays.
fn ref_parent_out(left : FixedArray[Byte], right : FixedArray[Byte]) -> RefOut {
  let block = FixedArray::make(64, b'\x00')
  for i in 0..<32 {
    block[i] = left[i]
    block[i + 32] = right[i]
  }
  { cv: ref_iv_words.copy(), block, block_len: 64U, counter: 0UL, flags: 4U, }
}

///|
/// Independent single-chunk reference node for `input.length() <= 1024`.
fn ref_chunk_out(input : BytesView, chunk_counter : UInt64) -> RefOut {
  let mut cv = ref_iv_words.copy()
  let mut pos = 0
  let mut blocks = 0
  while input.length() - pos > 64 {
    let block = FixedArray::make(64, b'\x00')
    for i in 0..<64 {
      block[i] = input[pos + i]
    }
    let flags = if blocks == 0 { 1U } else { 0U }
    let full = ref_compress_block(cv, block, 64U, chunk_counter, flags)
    let next_cv : Array[UInt32] = Array::make(8, 0U)
    for i in 0..<8 {
      next_cv[i] = full[i]
    }
    cv = next_cv
    blocks += 1
    pos += 64
  }
  let block = FixedArray::make(64, b'\x00')
  let rem = input.length() - pos
  for i in 0..<rem {
    block[i] = input[pos + i]
  }
  {
    cv,
    block,
    block_len: rem.reinterpret_as_uint(),
    counter: chunk_counter,
    flags: (if blocks == 0 { 1U } else { 0U }) | 2U,
  }
}

///|
/// Independent `left_subtree_len` in bytes from the BLAKE3 spec.
fn ref_left_subtree_bytes(len : Int32) -> Int32 {
  let target = (len.to_uint64() + 1UL) / 2UL
  let mut p = 1UL
  while p < target {
    p = p << 1
  }
  if p % 1024UL != 0UL || p >= len.to_uint64() {
    abort("left_subtree_len invariant failed")
  }
  p.to_uint().reinterpret_as_int()
}

///|
/// Independent recursive subtree chaining value via canonical `left_subtree_len`.
fn ref_subtree_cv(
  input : BytesView,
  chunk_counter : UInt64,
) -> FixedArray[Byte] {
  if input.length() <= 1024 {
    return ref_cv_bytes(ref_chunk_out(input, chunk_counter))
  }
  let left_len = ref_left_subtree_bytes(input.length())
  let left_cv = ref_subtree_cv(input[:left_len], chunk_counter)
  let right_cv = ref_subtree_cv(
    input[left_len:],
    chunk_counter + (left_len / 1024).to_uint64(),
  )
  ref_cv_bytes(ref_parent_out(left_cv, right_cv))
}

///|
/// Independent canonical root `RefOut` of an arbitrary message via recursion.
fn ref_root_out(input : BytesView) -> RefOut {
  if input.length() <= 1024 {
    return ref_chunk_out(input, 0UL)
  }
  let left_len = ref_left_subtree_bytes(input.length())
  let left_cv = ref_subtree_cv(input[:left_len], 0UL)
  let right_cv = ref_subtree_cv(input[left_len:], (left_len / 1024).to_uint64())
  ref_parent_out(left_cv, right_cv)
}

///|
/// Independent spec XOF bytes for an unkeyed message (from byte offset 0).
fn ref_hash_xof(input : BytesView, length : Int32) -> Bytes {
  if length <= 0 {
    return b""
  }
  let o = ref_root_out(input)
  let out = FixedArray::make(length, b'\x00')
  let mut written = 0
  let mut counter = 0UL
  while written < length {
    let words = ref_compress_block(
      o.cv,
      o.block,
      o.block_len,
      counter,
      o.flags | 8U,
    )
    let block = FixedArray::make(64, b'\x00')
    for i in 0..<16 {
      block[i * 4] = words[i].to_byte()
      block[i * 4 + 1] = (words[i] >> 8).to_byte()
      block[i * 4 + 2] = (words[i] >> 16).to_byte()
      block[i * 4 + 3] = (words[i] >> 24).to_byte()
    }
    let mut take = 64
    if length - written < take {
      take = length - written
    }
    for j in 0..<take {
      out[written + j] = block[j]
    }
    written += take
    counter += 1UL
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Deterministic SplitMix64 generator for reproducible randomized tests.
priv struct TestRng {
  mut state : UInt64
}

///|
/// Creates a deterministic generator from `seed`.
fn TestRng::new(seed : UInt64) -> TestRng {
  { state: seed, }
}

///|
/// Advances the generator and returns the next 64 random bits.
fn TestRng::next_u64(self : TestRng) -> UInt64 {
  self.state += 0x9E3779B97F4A7C15UL
  let mut z = self.state
  z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL
  z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL
  z ^ (z >> 31)
}

///|
/// Returns a random integer in `0..<bound` (`bound` must be positive).
fn TestRng::below(self : TestRng, bound : Int32) -> Int32 {
  (self.next_u64() % bound.to_uint64()).to_uint().reinterpret_as_int()
}

///|
/// Returns a `UInt32` from the generator for word-level kernel fuzzing.
fn TestRng::next_u32(self : TestRng) -> UInt32 {
  self.next_u64().to_uint()
}

///|
/// Builds deterministic pseudo-random test bytes of `length` bytes.
fn random_bytes(rng : TestRng, length : Int32) -> Bytes {
  Bytes::makei(length, _i => (rng.next_u64() & 0xFFUL).to_uint().to_byte())
}

///|
test "scalar and row SIMD compression match independent spec on fuzzed words" {
  let rng = TestRng::new(0xB1A3E5UL)
  let counters : Array[UInt64] = [
    0UL, 1UL, 255UL, 256UL, 65535UL, 65536UL, 0xFFFFFFFFUL, 0x100000000UL, 0x100000001UL,
    0x123456789ABCDEF0UL, 0xFFFFFFFFFFFFFFFEUL,
  ]
  for iter in 0..<600 {
    let block = FixedArray::make(64, b'\x00')
    for i in 0..<64 {
      block[i] = (rng.next_u64() & 0xFFUL).to_uint().to_byte()
    }
    let m_words = FixedArray::make(16, 0U)
    words_from_fixed_bytes(block, 0, m_words)
    let cv_words = FixedArray::make(8, 0U)
    let cv_arr : Array[UInt32] = Array::make(8, 0U)
    for i in 0..<8 {
      let w = if iter % 3 == 0 { ref_iv_words[i] } else { rng.next_u32() }
      cv_words[i] = w
      cv_arr[i] = w
    }
    let block_len = if iter < 65 { iter } else { rng.below(65) }
    let counter = counters[iter % counters.length()] + rng.below(3).to_uint64()
    let flag_choices : Array[UInt32] = [
      0U, 1U, 2U, 3U, 4U, 8U, 9U, 11U, 12U, 15U, 16U, 32U, 64U, 255U,
    ]
    let flags = flag_choices[iter % flag_choices.length()]
    let state_s = FixedArray::make(16, 0U)
    compress_pre_scalar(
      cv_words,
      m_words,
      block_len.reinterpret_as_uint(),
      counter,
      flags,
      state_s,
    )
    let expected_pre = ref_compress_pre_words(
      cv_arr,
      block,
      block_len.reinterpret_as_uint(),
      counter,
      flags,
    )
    for i in 0..<16 {
      assert_eq(state_s[i], expected_pre[i])
    }
    for simd in [false, true] {
      let full = FixedArray::make(16, 0U)
      compress_full_into(
        cv_words,
        m_words,
        block_len.reinterpret_as_uint(),
        counter,
        flags,
        full,
        simd,
      )
      let expected_full = ref_compress_block(
        cv_arr,
        block,
        block_len.reinterpret_as_uint(),
        counter,
        flags,
      )
      for i in 0..<16 {
        assert_eq(full[i], expected_full[i])
      }
    }
  }
}

///|
test "hash and XOF match independent spec across exhaustive short lengths" {
  let max_len = 1200
  let input = random_bytes(TestRng::new(42UL), max_len)
  for len in 0..<=max_len {
    let view = input[0:len]
    let expected32 = ref_hash_xof(view, 32)
    assert_eq(hash(view, simd=false), expected32)
    assert_eq(hash(view, simd=true), expected32)
    assert_eq(hash_xof(view, length=32, simd=false), expected32)
    assert_eq(hash_xof(view, length=32, simd=true), expected32)
    if len % 7 == 0 || len < 70 {
      for xlen in [0, 1, 31, 32, 33, 63, 64, 65, 127, 128, 131, 256, 257] {
        let expected = ref_hash_xof(view, xlen)
        assert_eq(hash_xof(view, length=xlen, simd=false), expected)
        assert_eq(hash_xof(view, length=xlen, simd=true), expected)
      }
    }
  }
}

///|
test "hash and XOF match independent spec around tree boundaries and unaligned views" {
  let rng = TestRng::new(0x12345678UL)
  let lengths : Array[Int32] = []
  for k in 1..<=70 {
    let base = k * 1024
    for d in [-2, -1, 0, 1, 2, 63, 64, 65, 1023] {
      let n = base + d
      if n >= 0 {
        lengths.push(n)
      }
    }
  }
  for pow in [1, 2, 3, 4, 5, 6, 7, 8, 9] {
    let b = 1 << pow
    for n in [b * 1024 - 1, b * 1024, b * 1024 + 1, b * 1024 + 1024] {
      lengths.push(n)
    }
  }
  for _ in 0..<450 {
    lengths.push(rng.below(96 * 1024))
  }
  assert_true(lengths.length() > 1000)
  let offsets : Array[Int32] = [0, 1, 3, 7, 15]
  for idx in 0..<lengths.length() {
    let len = lengths[idx]
    let offset = offsets[idx % offsets.length()]
    let storage = Bytes::makei(len + offset + 3, i => {
      if i < offset || i >= offset + len {
        b'\xA5'
      } else {
        ((i * 7 + 13) % 251).to_byte()
      }
    })
    let view = storage[offset:offset + len]
    let expected32 = ref_hash_xof(view, 32)
    assert_eq(hash(view, simd=false), expected32)
    assert_eq(hash(view, simd=true), expected32)
    if idx % 9 == 0 {
      let full_ref = ref_hash_xof(view, 4097)
      for xlen in [1, 64, 65, 255, 256, 257, 384, 513, 1025, 4097] {
        let expected = full_ref[:xlen].to_owned()
        assert_eq(hash_xof(view, length=xlen, simd=false), expected)
        assert_eq(hash_xof(view, length=xlen, simd=true), expected)
      }
      // Also check reference prefix property directly for two lengths.
      assert_eq(ref_hash_xof(view, 65), full_ref[:65].to_owned())
      assert_eq(ref_hash_xof(view, 257), full_ref[:257].to_owned())
    }
    for i in 0..<offset {
      assert_eq(storage[i], b'\xA5')
    }
    for i in (offset + len)..<(offset + len + 3) {
      assert_eq(storage[i], b'\xA5')
    }
  }
}

///|
test "long XOF streams match independent spec well past official vectors" {
  let lengths_in : Array[Int32] = [0, 1, 63, 64, 65, 1023, 1024, 1025, 16385]
  let out_lengths : Array[Int32] = [
    0, 1, 32, 63, 64, 65, 191, 192, 193, 255, 256, 257, 511, 512, 513, 1000, 2047,
    2048, 2049, 4096, 4097, 10000,
  ]
  for len in lengths_in {
    let input = random_bytes(TestRng::new(len.to_uint64() + 99UL), len)
    for xlen in out_lengths {
      assert_eq(
        hash_xof(input, length=xlen, simd=false),
        ref_hash_xof(input, xlen),
      )
      assert_eq(
        hash_xof(input, length=xlen, simd=true),
        ref_hash_xof(input, xlen),
      )
    }
  }
}

///|
test "subtree_pair_bytes returns exact canonical top two child CVs" {
  let rng = TestRng::new(0x98765UL)
  let lengths : Array[Int32] = [
    1025, 2048, 2049, 3072, 3073, 4096, 4097, 5120, 6144, 7168, 8192, 8193, 12289,
    16384, 32768, 65536,
  ]
  for len in lengths {
    let data = random_bytes(rng, len)
    let left_len = ref_left_subtree_bytes(len)
    for cc in [0UL, 5UL, 1024UL, 0x100000001UL] {
      let expected_left = ref_subtree_cv(data[:left_len], cc)
      let expected_right = ref_subtree_cv(
        data[left_len:],
        cc + (left_len / 1024).to_uint64(),
      )
      for simd in [false, true] {
        let pair = FixedArray::make(64, b'\x00')
        subtree_pair_bytes(data, cc, pair, 0, simd)
        for i in 0..<32 {
          assert_eq(pair[i], expected_left[i])
          assert_eq(pair[32 + i], expected_right[i])
        }
      }
    }
  }
}

///|
test "Hasher random schedules match spec and one-shot across tree boundaries" {
  let rng = TestRng::new(0xDEADBEEFUL)
  let explicit_lengths : Array[Int32] = [
    100 * 1024 + 333,
    100 * 1024,
    131072 + 123,
    65536,
    32768 + 1,
    2048 + 1024,
    4097,
    1025,
    513,
    1,
    3072 + 17,
    4096 + 63,
  ]
  let total_cases = 72
  for case_idx in 0..<total_cases {
    let len = if case_idx < explicit_lengths.length() {
      explicit_lengths[case_idx]
    } else {
      rng.below(100 * 1024 + 512)
    }
    let storage = Bytes::makei(len + 11, i => {
      if i < 3 || i >= 3 + len {
        b'\x7B'
      } else {
        (i * 13 % 256).to_byte()
      }
    })
    let input = storage[3:3 + len]
    let expected32 = ref_hash_xof(input, 32)
    let expected_xof = ref_hash_xof(input, 333)
    for simd in [true, false] {
      let h = Hasher::new(simd~)
      let mut pos = 0
      let mut iter = 0
      while pos < len {
        let step = if case_idx == 10 {
          1
        } else if case_idx == 11 {
          3
        } else {
          // Weighted mix of tiny, block, chunk, and multi-chunk write sizes.
          let choices = [
            1, 3, 7, 63, 64, 65, 511, 1023, 1024, 1025, 2048, 4096, 8192, 12000,
            16384,
          ]
          choices[rng.below(choices.length())]
        }
        let mut end = pos + step
        if end > len {
          end = len
        }
        h.write(input[pos:end])
        pos = end
        iter += 1
        // Bounded number of intermediate reference checks per stream.
        if pos == len || (iter % 400 == 0 && pos < 40000) {
          assert_eq(h.digest(), hash(input[:pos], simd~))
          assert_eq(h.digest(), ref_hash_xof(input[:pos], 32))
        }
      }
      h.write(b"")
      assert_eq(h.digest(), expected32)
      assert_eq(h.digest(), hash(input, simd~))
      assert_eq(h.xof(length=333), expected_xof)
      assert_eq(h.xof(length=333), hash_xof(input, length=333, simd~))
      assert_eq(h.xof(length=32), expected32)
      // Input view guard bytes untouched.
      assert_eq(storage[2], b'\x7B')
      assert_eq(storage[3 + len], b'\x7B')
    }
  }
}
