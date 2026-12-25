// Whitebox kernel, constant, counter-carry, and SIMD parity tests.

///|
/// Local 32-bit LCG byte generator for whitebox compression tests.
fn wb_lcg_bytes(n : Int32, seed : UInt64) -> Bytes {
  let arr = FixedArray::make(n, b'\x00')
  let mut st = seed & 0xFFFFFFFFUL
  for i in 0..<n {
    st = (st * 1664525UL + 1013904223UL) & 0xFFFFFFFFUL
    arr[i] = (st >> 24).to_byte()
  }
  arr.unsafe_reinterpret_as_bytes()
}

///|
test "rotr64 matches explicit shifts across rotation counts" {
  let samples = [
    0UL, 1UL, 0xFFFFFFFFFFFFFFFFUL, 0x8000000000000000UL, 0x123456789ABCDEF0UL, 0xDEADBEEFCAFEBABEUL,
  ]
  for x in samples {
    for n in 1..<64 {
      let expected = (x >> n) | (x << (64 - n))
      assert_eq(rotr64(x, n), expected)
    }
  }
}

///|
test "scalar sigma, sum, ch, and maj match Python reference values" {
  let rows = [
    (
      0x0000000000000000UL, 0x0000000000000000UL, 0x0000000000000000UL, 0x0000000000000000UL,
      0x0000000000000000UL,
    ),
    (
      0x0000000000000001UL, 0x8100000000000000UL, 0x0000200000000008UL, 0x0000001042000000UL,
      0x0004400000800000UL,
    ),
    (
      0xffffffffffffffffUL, 0x01ffffffffffffffUL, 0x03ffffffffffffffUL, 0xffffffffffffffffUL,
      0xffffffffffffffffUL,
    ),
    (
      0x8000000000000000UL, 0x4180000000000000UL, 0x0200100000000004UL, 0x0000000821000000UL,
      0x0002200000400000UL,
    ),
    (
      0x0000000000000001UL, 0x8100000000000000UL, 0x0000200000000008UL, 0x0000001042000000UL,
      0x0004400000800000UL,
    ),
    (
      0x123456789abcdef0UL, 0xf92c77c6c4f1aa1bUL, 0x0a3460dbbd4317acUL, 0x7c57a100c7ec1abbUL,
      0x7031123334755677UL,
    ),
    (
      0xdeadbeefcafebabeUL, 0xd03529b4d5205e90UL, 0x21409a505f03d643UL, 0x82c1f83720cdda3aUL,
      0x33b1b240cb6b8f9aUL,
    ),
    (
      0xaaaaaaaaaaaaaaaaUL, 0xfeaaaaaaaaaaaaaaUL, 0x02aaaaaaaaaaaaaaUL, 0x5555555555555555UL,
      0x5555555555555555UL,
    ),
    (
      0x5555555555555555UL, 0xff55555555555555UL, 0x0155555555555555UL, 0xaaaaaaaaaaaaaaaaUL,
      0xaaaaaaaaaaaaaaaaUL,
    ),
    (
      0xfedcba9876543210UL, 0x6e6d388393b0e55eUL, 0x735cb9f2442bce85UL, 0x483a85eff3813e54UL,
      0x88fceedcccb8aa98UL,
    ),
    (
      0x0123456789abcdefUL, 0x6f92c77c6c4f1aa1UL, 0x70a3460dbbd4317aUL, 0xb7c57a100c7ec1abUL,
      0x7703112333475567UL,
    ),
    (
      0x7fffffffffffffffUL, 0x407fffffffffffffUL, 0x01ffeffffffffffbUL, 0xfffffff7deffffffUL,
      0xfffddfffffbfffffUL,
    ),
    (
      0xfd93a2815e99974fUL, 0xb0cf65a72caf611eUL, 0xdd82a53285e6f7f1UL, 0xbc822202b9a5e7f0UL,
      0x784345e1c55be411UL,
    ),
    (
      0xaa7206d76123ab60UL, 0x34c79560c932b14dUL, 0x2455ebee1443398cUL, 0x64b01b844ce808ceUL,
      0x2cea12812abd65c5UL,
    ),
    (
      0x8d3a9a202d662574UL, 0x330a02be76c4b8d5UL, 0xaf4eaaceb8c0b69dUL, 0x9d61125f19fd71beUL,
      0x0c99a4b6744e238cUL,
    ),
    (
      0x4d95b2e5be7a29edUL, 0x4b1c67a5f1ff9a8cUL, 0x28a66854d3741002UL, 0x4340e0fc50a56987UL,
      0x5f11582751895cafUL,
    ),
    (
      0x5e49759914e5a11aUL, 0x35c66152214ffe6eUL, 0x4711c2d7edcdbccaUL, 0x394ab2a147b9961cUL,
      0x20a59c67062d3215UL,
    ),
    (
      0xa26ad3204138e1a2UL, 0xf2d3d6e5405f39f3UL, 0x0deb6603d2a7e6b4UL, 0x43425381cb73536aUL,
      0x2ec2bd41291821c4UL,
    ),
    (
      0x8fca7a766e1c2419UL, 0xdf7563b5adbc3660UL, 0xf8efcba3e6179d9fUL, 0x969970d6ac4aad0fUL,
      0xa25752c97b83c6caUL,
    ),
    (
      0x045a3332aa1e7178UL, 0x7a21f7cc02f11a2fUL, 0xeceff1d2dc3da746UL, 0x6e34b73cb4bd0b80UL,
      0xc0eb1f46fc042fe7UL,
    ),
    (
      0x60be69390f33db33UL, 0x83fef627cc88b9f4UL, 0x7f17dc7b50853711UL, 0xc2ef224cb508750cUL,
      0x0686c33ba71a2037UL,
    ),
    (
      0x5ca8040aea1ab366UL, 0x48b1fa096a337666UL, 0xb25e4bd27bfcacbcUL, 0x0ef9afda911311a4UL,
      0x6435e8d3a20746eeUL,
    ),
    (
      0x145b5eb6f9f44479UL, 0xf31142b8a7f03ef0UL, 0x2a04ba467f932de7UL, 0x4ccabe07f28b8a7fUL,
      0x5b86ee5991fc7403UL,
    ),
    (
      0x19b2b7c463b42e85UL, 0x09f38c3a7d7ecb31UL, 0x4823d7ca5ad728e4UL, 0xab688badd774b4d8UL,
      0x5384fab1306c4f66UL,
    ),
  ]
  for (x, s0, s1, b0, b1) in rows {
    assert_eq(sig0(x), s0)
    assert_eq(sig1(x), s1)
    assert_eq(sum0(x), b0)
    assert_eq(sum1(x), b1)
  }
  let bool_rows = [
    (
      0x0000000000000000UL, 0x0000000000000000UL, 0x0000000000000000UL, 0x0000000000000000UL,
      0x0000000000000000UL,
    ),
    (
      0x0000000000000000UL, 0x0000000000000001UL, 0x0000000000000000UL, 0x0000000000000000UL,
      0x0000000000000000UL,
    ),
    (
      0x0000000000000000UL, 0x0000000000000000UL, 0x0000000000000001UL, 0x0000000000000001UL,
      0x0000000000000000UL,
    ),
    (
      0x0000000000000001UL, 0x0000000000000000UL, 0x0000000000000000UL, 0x0000000000000000UL,
      0x0000000000000000UL,
    ),
    (
      0x0000000000000000UL, 0x0000000000000001UL, 0x0000000000000001UL, 0x0000000000000001UL,
      0x0000000000000001UL,
    ),
    (
      0x0000000000000001UL, 0x0000000000000000UL, 0x0000000000000001UL, 0x0000000000000000UL,
      0x0000000000000001UL,
    ),
    (
      0x0000000000000001UL, 0x0000000000000001UL, 0x0000000000000000UL, 0x0000000000000001UL,
      0x0000000000000001UL,
    ),
    (
      0x0000000000000001UL, 0x0000000000000001UL, 0x0000000000000001UL, 0x0000000000000001UL,
      0x0000000000000001UL,
    ),
    (
      0x416a095a174155a7UL, 0xfa68be2a34106a4dUL, 0x330c6910d665cc66UL, 0x726c680ad424c845UL,
      0x7368291a16414c67UL,
    ),
    (
      0x89d4b77c1f787449UL, 0xe7798477da60e854UL, 0x8051f62fa1dbadbaUL, 0x8151c477bae3e9f2UL,
      0x8151b67f9b78ec58UL,
    ),
    (
      0xd0934853db6df51aUL, 0x77ace4245b01ea8dUL, 0xf051f82c7f3ce9b0UL, 0x70c0f02c7f11e8a8UL,
      0xf091e8245b2de998UL,
    ),
    (
      0xa00f5328200cb942UL, 0x35e84c3037c07d90UL, 0xcc5ceda98bd3633cUL, 0x6c58eca1abd37b3cUL,
      0xa44c4d2823c07910UL,
    ),
    (
      0x19d9181e78607aa0UL, 0xaf7df425b4d27f86UL, 0x314e736accca89b1UL, 0x295f7364b4cafb91UL,
      0x395d702efcc27ba0UL,
    ),
    (
      0xb31c5e68325ab9bbUL, 0x30936a28f2fed8a5UL, 0x473ff4b6c967504cUL, 0x7433eabefb7fd8e5UL,
      0x331f7e28f27ed8adUL,
    ),
    (
      0x97ee18c73018b735UL, 0xcb98848a80c85380UL, 0x18f30c0b575cdec9UL, 0x8b99048a474c5bc8UL,
      0x9bfa0c8b1058d781UL,
    ),
    (
      0xb1e1bb519dc5ab6eUL, 0x75579b5d0b77dc77UL, 0x03893b72a517a358UL, 0x33499b7329578876UL,
      0x31c1bb518d57ab7eUL,
    ),
    (
      0x13abbadcbf8c19ddUL, 0xb020f84e47df101eUL, 0xa88c530a69743da1UL, 0xb824f94e47fc343cUL,
      0xb0a8fa4e6fdc199dUL,
    ),
    (
      0xd1dcf15a7d3027fdUL, 0x227d133b2659dc5fUL, 0xe8c69b9a7cc5458aUL, 0x285e1b9a24d5445fUL,
      0xe0dc931a7c5145dfUL,
    ),
    (
      0x831d8a747847676fUL, 0x6f22b14b1ae4e5b8UL, 0x512c29d36c684f86UL, 0x5320a1c31c6c6da8UL,
      0x432ca953786467aeUL,
    ),
    (
      0x9eb5111b2c4a4841UL, 0x3f5aef58177e8526UL, 0x89c50aa8faa5a850UL, 0x1f500bb8d6efa010UL,
      0x9fd50b183e6e8840UL,
    ),
    (
      0xc42a0293e64bce87UL, 0xa0bcbbf6d8c609c3UL, 0x6700225314ada087UL, 0xa32822d2d0e62883UL,
      0xe42822d3d4cf8887UL,
    ),
    (
      0xae54b0f8d83a107cUL, 0x3a707b369778d046UL, 0xab4edfc246df7d36UL, 0x2b5a7f3296fd7d46UL,
      0xaa54fbf2d67a5076UL,
    ),
    (
      0xb7b8bd9edb57f8a1UL, 0xae800d592eb42efaUL, 0x2d27d57b56580cb1UL, 0xae874d790e1c2cb0UL,
      0xafa09d5b5e542cb1UL,
    ),
    (
      0x9725f0090dca5664UL, 0x82919cb2e9d79684UL, 0xd2c6dd4061460e52UL, 0xc2c39d4069c61e16UL,
      0x9285dc0069c61644UL,
    ),
  ]
  for (a, b, c, ce, ma) in bool_rows {
    assert_eq(ch(a, b, c), ce)
    assert_eq(maj(a, b, c), ma)
  }
}

///|
test "iv512 and block/digest constants match FIPS 180-4 values" {
  let expected_iv : FixedArray[UInt64] = [
    0x6a09e667f3bcc908UL, 0xbb67ae8584caa73bUL, 0x3c6ef372fe94f82bUL, 0xa54ff53a5f1d36f1UL,
    0x510e527fade682d1UL, 0x9b05688c2b3e6c1fUL, 0x1f83d9abfb41bd6bUL, 0x5be0cd19137e2179UL,
  ]
  assert_eq(iv512.length(), 8)
  assert_eq(expected_iv.length(), 8)
  assert_eq(iv512, expected_iv)
  assert_eq(block_len_bytes, 128)
  assert_eq(digest_len_bytes, 64)
}

///|
/// Extracts both `i64x2` lanes of `v` into a pair for exact comparisons.
#cfg(any(target="native", target="wasm"))
fn lanes2(v : V128) -> (UInt64, UInt64) {
  (@simd.i64x2_extract_lane(v, 0), @simd.i64x2_extract_lane(v, 1))
}

///|
#cfg(any(target="native", target="wasm"))
test "k_vecs and pair pack round constant pairs in exact order" {
  let expected_k : FixedArray[UInt64] = [
    0x428a2f98d728ae22UL, 0x7137449123ef65cdUL, 0xb5c0fbcfec4d3b2fUL, 0xe9b5dba58189dbbcUL,
    0x3956c25bf348b538UL, 0x59f111f1b605d019UL, 0x923f82a4af194f9bUL, 0xab1c5ed5da6d8118UL,
    0xd807aa98a3030242UL, 0x12835b0145706fbeUL, 0x243185be4ee4b28cUL, 0x550c7dc3d5ffb4e2UL,
    0x72be5d74f27b896fUL, 0x80deb1fe3b1696b1UL, 0x9bdc06a725c71235UL, 0xc19bf174cf692694UL,
    0xe49b69c19ef14ad2UL, 0xefbe4786384f25e3UL, 0x0fc19dc68b8cd5b5UL, 0x240ca1cc77ac9c65UL,
    0x2de92c6f592b0275UL, 0x4a7484aa6ea6e483UL, 0x5cb0a9dcbd41fbd4UL, 0x76f988da831153b5UL,
    0x983e5152ee66dfabUL, 0xa831c66d2db43210UL, 0xb00327c898fb213fUL, 0xbf597fc7beef0ee4UL,
    0xc6e00bf33da88fc2UL, 0xd5a79147930aa725UL, 0x06ca6351e003826fUL, 0x142929670a0e6e70UL,
    0x27b70a8546d22ffcUL, 0x2e1b21385c26c926UL, 0x4d2c6dfc5ac42aedUL, 0x53380d139d95b3dfUL,
    0x650a73548baf63deUL, 0x766a0abb3c77b2a8UL, 0x81c2c92e47edaee6UL, 0x92722c851482353bUL,
    0xa2bfe8a14cf10364UL, 0xa81a664bbc423001UL, 0xc24b8b70d0f89791UL, 0xc76c51a30654be30UL,
    0xd192e819d6ef5218UL, 0xd69906245565a910UL, 0xf40e35855771202aUL, 0x106aa07032bbd1b8UL,
    0x19a4c116b8d2d0c8UL, 0x1e376c085141ab53UL, 0x2748774cdf8eeb99UL, 0x34b0bcb5e19b48a8UL,
    0x391c0cb3c5c95a63UL, 0x4ed8aa4ae3418acbUL, 0x5b9cca4f7763e373UL, 0x682e6ff3d6b2b8a3UL,
    0x748f82ee5defb2fcUL, 0x78a5636f43172f60UL, 0x84c87814a1f0ab72UL, 0x8cc702081a6439ecUL,
    0x90befffa23631e28UL, 0xa4506cebde82bde9UL, 0xbef9a3f7b2c67915UL, 0xc67178f2e372532bUL,
    0xca273eceea26619cUL, 0xd186b8c721c0c207UL, 0xeada7dd6cde0eb1eUL, 0xf57d4f7fee6ed178UL,
    0x06f067aa72176fbaUL, 0x0a637dc5a2c898a6UL, 0x113f9804bef90daeUL, 0x1b710b35131c471bUL,
    0x28db77f523047d84UL, 0x32caab7b40c72493UL, 0x3c9ebe0a15c9bebcUL, 0x431d67c49c100d4cUL,
    0x4cc5d4becb3e42b6UL, 0x597f299cfc657e2aUL, 0x5fcb6fab3ad6faecUL, 0x6c44198c4a475817UL,
  ]
  assert_eq(k_vecs.length(), 40)
  assert_eq(expected_k.length(), 80)
  for g in 0..<40 {
    let (l0, l1) = lanes2(k_vecs.unsafe_get(g))
    assert_eq(l0, expected_k[2 * g])
    assert_eq(l1, expected_k[2 * g + 1])
    assert_eq(lanes2(pair(l0, l1)), (l0, l1))
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "bswap64_v byte-swaps each 64-bit lane from raw little-endian memory" {
  let raw = FixedArray::make(32, b'\x00')
  for i in 0..<32 {
    raw[i] = (i * 13 + 1).to_byte()
  }
  let v0 = bswap64_v(@simd.v128_load(raw, 0))
  let v1 = bswap64_v(@simd.v128_load(raw, 16))
  assert_eq(lanes2(v0), (0x010e1b2835424f5cUL, 0x697683909daab7c4UL))
  assert_eq(lanes2(v1), (0xd1deebf805121f2cUL, 0x394653606d7a8794UL))
  assert_eq(lanes2(bswap64_v(v0)), (0x5c4f4235281b0e01UL, 0xc4b7aa9d90837669UL))
}

///|
#cfg(any(target="native", target="wasm"))
test "compress_simd_blocks and compress_dispatch match scalar on random non-IV states" {
  for
    seed in [
      1UL, 0xDEADBEEFUL, 0xFFFFFFFFFFFFFFFFUL, 42UL, 0x0123456789ABCDEFUL,
    ] {
    let raw = wb_lcg_bytes(128 * 70 + 256, seed)
    for start in [0, 1, 3, 7, 15, 16, 31, 63] {
      for nblocks in [0, 1, 2, 3, 5, 16, 33] {
        let init = FixedArray::make(8, 0UL)
        for i in 0..<8 {
          let idx = (start + nblocks * 13 + i * 11) % (raw.length() - 8)
          init[i] = raw.unsafe_read_uint64_be(idx) ^
            (0x8000000000000000UL * (i + 1).to_uint64())
        }
        let s_simd = init.copy()
        let s_scal = init.copy()
        compress_simd_blocks(s_simd, raw, start, nblocks)
        compress_scalar_blocks(s_scal, raw, start, nblocks)
        assert_eq(s_simd, s_scal)
        if nblocks == 0 {
          assert_eq(s_simd, init)
        }
      }
      for nblocks in [1, 2, 5, 16] {
        let tail_start = raw.length() - nblocks * 128 - start % 2
        let init = FixedArray::make(8, 0UL)
        for i in 0..<8 {
          init[i] = 0x9E3779B97F4A7C15UL * (i + 1).to_uint64() +
            start.to_uint64()
        }
        let s2_simd = init.copy()
        let s2_scal = init.copy()
        compress_simd_blocks(s2_simd, raw, tail_start, nblocks)
        compress_scalar_blocks(s2_scal, raw, tail_start, nblocks)
        assert_eq(s2_simd, s2_scal)
        let flush_start = raw.length() - nblocks * 128
        let s3_simd = init.copy()
        let s3_scal = init.copy()
        compress_simd_blocks(s3_simd, raw, flush_start, nblocks)
        compress_scalar_blocks(s3_scal, raw, flush_start, nblocks)
        assert_eq(s3_simd, s3_scal)
        assert_eq(flush_start + nblocks * 128, raw.length())
        let d_simd = init.copy()
        let d_scal = init.copy()
        compress_dispatch(d_simd, raw, flush_start, nblocks, true)
        compress_dispatch(d_scal, raw, flush_start, nblocks, false)
        assert_eq(d_simd, d_scal)
      }
    }
  }
}

///|
/// Independent reference serialization of the 128-bit bit length and padding
/// for arbitrary byte counters and message tail, compressed with the scalar
/// kernel from a separate local state copy.
fn reference_digest_for_counters(
  base_state : FixedArray[UInt64],
  tail : BytesView,
  n_bytes_hi : UInt64,
  n_bytes_lo : UInt64,
) -> Bytes {
  let tail_len = tail.length()
  let total = if tail_len < 112 { 128 } else { 256 }
  let buf = FixedArray::make(256, b'\x00')
  if tail_len > 0 {
    buf.blit_from_bytes(0, tail.data(), tail.start_offset(), tail_len)
  }
  buf[tail_len] = b'\x80'
  let bit_hi = n_bytes_hi * 8UL + n_bytes_lo / 0x2000000000000000UL
  let bit_lo = n_bytes_lo % 0x2000000000000000UL * 8UL
  for k in 0..<8 {
    buf[total - 16 + k] = ((bit_hi >> (56 - 8 * k)) & 0xFFUL).to_byte()
    buf[total - 8 + k] = ((bit_lo >> (56 - 8 * k)) & 0xFFUL).to_byte()
  }
  let st = base_state.copy()
  compress_scalar_blocks(st, buf.unsafe_reinterpret_as_bytes(), 0, total / 128)
  let out = FixedArray::make(64, b'\x00')
  for i in 0..<8 {
    for k in 0..<8 {
      out[i * 8 + k] = ((st[i] >> (56 - 8 * k)) & 0xFFUL).to_byte()
    }
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
test "byte counter carry past 2^64 increments high word and encodes 128-bit bit length" {
  for simd in [true, false] {
    let h1 = Hasher::new(simd~)
    h1.n_bytes_lo = 0xFFFFFFFFFFFFFF00UL
    h1.n_bytes_hi = 0x123456789ABCDEF0UL
    let chunk1 = wb_lcg_bytes(256, 77UL)
    h1.write(chunk1[:])
    assert_eq(h1.n_bytes_lo, 0UL)
    assert_eq(h1.n_bytes_hi, 0x123456789ABCDEF1UL)
    assert_eq(h1.used, 0)
    assert_eq(
      h1.digest(),
      reference_digest_for_counters(h1.h, b""[:], h1.n_bytes_hi, h1.n_bytes_lo),
    )
    assert_eq(h1.digest(), h1.digest())

    // 100 buffered bytes + 200 written: 28 fill the buffer block, 1 full block
    // is compressed directly from input, and 44 bytes remain buffered.
    let h2 = Hasher::new(simd~)
    let pre = wb_lcg_bytes(100, 123UL)
    h2.write(pre[:])
    assert_eq(h2.used, 100)
    h2.n_bytes_lo = 0xFFFFFFFFFFFFFFFFUL
    h2.n_bytes_hi = 0xFFFFFFFFFFFFFFFFUL
    let add = wb_lcg_bytes(200, 456UL)
    h2.write(add[:])
    assert_eq(h2.n_bytes_lo, 199UL)
    assert_eq(h2.n_bytes_hi, 0UL)
    assert_eq(h2.used, 44)
    let concat = FixedArray::make(300, b'\x00')
    concat.blit_from_bytes(0, pre, 0, 100)
    concat.blit_from_bytes(100, add, 0, 200)
    let exp_state = iv512.copy()
    compress_scalar_blocks(
      exp_state,
      concat.unsafe_reinterpret_as_bytes(),
      0,
      2,
    )
    let tail_arr = FixedArray::make(44, b'\x00')
    for i in 0..<44 {
      tail_arr[i] = concat[256 + i]
    }
    let tail_bytes = tail_arr.unsafe_reinterpret_as_bytes()
    let exp_bytes = reference_digest_for_counters(
      exp_state,
      tail_bytes[:],
      0UL,
      199UL,
    )
    assert_eq(h2.digest(), exp_bytes)
    assert_eq(h2.n_bytes_lo, 199UL)
    assert_eq(h2.n_bytes_hi, 0UL)
    assert_eq(h2.used, 44)

    let h3 = Hasher::new(simd~)
    h3.n_bytes_lo = 0x1FFFFFFFFFFFFFFBUL
    h3.n_bytes_hi = 0x0000000000000005UL
    h3.write(b"carry bits"[:])
    assert_eq(h3.n_bytes_lo, 0x2000000000000005UL)
    assert_eq(h3.n_bytes_hi, 5UL)
    assert_eq(
      h3.digest(),
      reference_digest_for_counters(
        iv512,
        b"carry bits"[:],
        5UL,
        0x2000000000000005UL,
      ),
    )

    let c2 = h2.copy()
    assert_eq(c2.n_bytes_lo, 199UL)
    assert_eq(c2.n_bytes_hi, 0UL)
    assert_eq(c2.used, 44)
    assert_eq(c2.simd, simd)
    assert_eq(c2.digest(), h2.digest())
    h2.write(add[:])
    assert_eq(c2.digest(), exp_bytes)
    assert_true(c2.n_bytes_lo != h2.n_bytes_lo)
    h2.reset()
    assert_eq(h2.n_bytes_lo, 0UL)
    assert_eq(h2.n_bytes_hi, 0UL)
    assert_eq(h2.used, 0)
    assert_eq(h2.simd, simd)
    assert_eq(h2.digest(), hash(b""[:], simd~))
  }
}

///|
test "pad_and_digest direct calls across tail boundaries match reference" {
  for tail_len in [0, 1, 55, 110, 111, 112, 113, 127] {
    let msg = wb_lcg_bytes(tail_len, (tail_len * 17 + 3).to_uint64())
    let pad_buf = FixedArray::make(256, b'\x00')
    if tail_len > 0 {
      pad_buf.blit_from_bytes(0, msg, 0, tail_len)
    }
    let st = iv512.copy()
    let got = pad_and_digest(
      st,
      pad_buf,
      tail_len,
      0UL,
      tail_len.to_uint64(),
      true,
    )
    assert_eq(got, hash(msg[:]))
    assert_eq(
      got,
      reference_digest_for_counters(iv512, msg[:], 0UL, tail_len.to_uint64()),
    )
  }
}
