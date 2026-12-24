///|
test "rotr32 matches explicit shifts and known rotation vectors" {
  assert_eq(rotr32(0x12345678U, 4), 0x81234567U)
  assert_eq(rotr32(0x80000001U, 31), 0x00000003U)
  assert_eq(rotr32(0x80000000U, 1), 0x40000000U)
  let samples = [0U, 1U, 0xFFFFFFFFU, 0x80000000U, 0x12345678U, 0xDEADBEEFU]
  for x in samples {
    for n in 1..<32 {
      let expected = (x >> n) | (x << (32 - n))
      assert_eq(rotr32(x, n), expected)
    }
  }
}

///|
test "scalar sigma, sum, ch, and maj match independent reference values" {
  let rows = [
    (0x00000000U, 0x00000000U, 0x00000000U, 0x00000000U, 0x00000000U),
    (0x00000001U, 0x02004000U, 0x0000a000U, 0x40080400U, 0x04200080U),
    (0xffffffffU, 0x1fffffffU, 0x003fffffU, 0xffffffffU, 0xffffffffU),
    (0x80000000U, 0x11002000U, 0x00205000U, 0x20040200U, 0x02100040U),
    (0x80000001U, 0x13006000U, 0x0020f000U, 0x600c0600U, 0x063000c0U),
    (0x7fffffffU, 0x0effdfffU, 0x001fafffU, 0xdffbfdffU, 0xfdefffbfU),
    (0x12345678U, 0xe7fce6eeU, 0xa1f78649U, 0x66146474U, 0x3561abdaU),
    (0xdeadbeefU, 0xabd31b0bU, 0x689dbfecU, 0xb62e25acU, 0x345e14a3U),
    (0x1d50750fU, 0x00d3691fU, 0x3421391fU, 0x2ef8cbb5U, 0x35ac6c54U),
    (0xf5d10f87U, 0x52b07e9bU, 0xa60e7011U, 0xc575f2beU, 0x07ae3de5U),
    (0x6486a929U, 0xf4138156U, 0x81a8bf79U, 0x0ace2bedU, 0xc3ea1ec3U),
    (0xdb3bdf60U, 0x2d093a9cU, 0x946ab80dU, 0x22b5ad6aU, 0xf298386bU),
    (0xfc34e72cU, 0x7fb5ca26U, 0xef4ceca5U, 0xd5f66b9cU, 0x4c1cc37eU),
    (0xc22ae652U, 0x0455b98cU, 0x2fd3b3e9U, 0x2985e3cbU, 0x9423c7a4U),
    (0x7e635bf8U, 0x29ceb250U, 0xc69ca82bU, 0x4d34c41dU, 0xaf5bbd3bU),
    (0x9a16b781U, 0xbd969d1aU, 0x8d167be4U, 0x80577b3dU, 0xfd00d8c5U),
    (0x842ac221U, 0xe3056ccaU, 0x3975f820U, 0xdb0e17ceU, 0xd7413e92U),
    (0x469435e2U, 0xc1273f72U, 0x9c5cce95U, 0x6e60b0c3U, 0x7f487372U),
    (0x07de3d91U, 0xad903a3eU, 0xd97b549bU, 0xd589f58aU, 0x19214bb2U),
    (0x501a3472U, 0x63bfe6e0U, 0x5ca36483U, 0x5f45c48dU, 0x4a1052bfU),
  ]
  for (x, s0, s1, b0, b1) in rows {
    assert_eq(sig0(x), s0)
    assert_eq(sig1(x), s1)
    assert_eq(sum0(x), b0)
    assert_eq(sum1(x), b1)
  }
  let bool_rows = [
    (0U, 0U, 0U, 0U, 0U),
    (0U, 0U, 1U, 1U, 0U),
    (0U, 1U, 0U, 0U, 0U),
    (0U, 1U, 1U, 1U, 1U),
    (1U, 0U, 0U, 0U, 0U),
    (1U, 0U, 1U, 0U, 1U),
    (1U, 1U, 0U, 1U, 1U),
    (1U, 1U, 1U, 1U, 1U),
    (0xdbb032ddU, 0xae4e8234U, 0xbdd89f1eU, 0xae488f16U, 0xbfd8921cU),
    (0x849ffc54U, 0x2b72e3bbU, 0x00f63d53U, 0x0072e113U, 0x00f6fd53U),
    (0x8fe14ee0U, 0xdde56f0fU, 0x0000f66aU, 0x8de1fe0aU, 0x8de16e6aU),
    (0x3480e6f7U, 0x1521ab2aU, 0xdea9feafU, 0xde29ba2aU, 0x14a1eeafU),
    (0xf99a4911U, 0x3b1383b3U, 0xb8c41c42U, 0x39561553U, 0xb9920913U),
    (0xfa709fdcU, 0xb2f6f30eU, 0x4e4cd245U, 0xb67cd30dU, 0xfa74d34cU),
    (0xe76a23d6U, 0x4dbd9c2dU, 0x80caca22U, 0x45a8c824U, 0xc5ea8a26U),
    (0x3421ab87U, 0xf7e883bfU, 0xccb7827bU, 0xfcb683ffU, 0xf4a183bfU),
    (0xa382e8c3U, 0x998d20b5U, 0xf2b4db88U, 0xd1b43389U, 0xb384e881U),
    (0x8ca1351fU, 0x3b730a20U, 0xbd492b03U, 0x39690a00U, 0xbd612b03U),
    (0x227d6b14U, 0x6ff0d92eU, 0x5248d139U, 0x7270d92dU, 0x6278d93cU),
    (0x20265209U, 0xa8c709d5U, 0x214fa82dU, 0x214fa825U, 0x2047080dU),
    (0x75ba2eefU, 0x9ffa0ffcU, 0x8559e459U, 0x95fbcefcU, 0x95fa2efdU),
    (0x9b8989feU, 0x095beea2U, 0x229e389cU, 0x291fb8a2U, 0x0b9ba8beU),
    (0x512a8f3aU, 0xddc2a288U, 0x897e6df1U, 0xd956e2c9U, 0xd96aafb8U),
    (0x0b608d10U, 0xfeb787ebU, 0x3f25c1f8U, 0x3e25c5e8U, 0x3f2585f8U),
  ]
  for (a, b, c, ce, ma) in bool_rows {
    assert_eq(ch(a, b, c), ce)
    assert_eq(maj(a, b, c), ma)
  }
}

///|
test "iv256 and block/digest constants have expected values" {
  assert_eq(iv256.length(), 8)
  assert_eq(block_len_bytes, 64)
  assert_eq(digest_len_bytes, 32)
  assert_eq(iv256[0], 0x6a09e667U)
  assert_eq(iv256[7], 0x5be0cd19U)
}

///|
/// Local 32-bit LCG byte generator for whitebox SIMD tests.
#cfg(any(target="native", target="wasm"))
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
/// Extracts all four `i32x4` lanes of `v` into a tuple for exact comparisons.
#cfg(any(target="native", target="wasm"))
fn lanes_of(v : V128) -> (UInt32, UInt32, UInt32, UInt32) {
  (
    @simd.i32x4_extract_lane(v, 0),
    @simd.i32x4_extract_lane(v, 1),
    @simd.i32x4_extract_lane(v, 2),
    @simd.i32x4_extract_lane(v, 3),
  )
}

///|
#cfg(any(target="native", target="wasm"))
test "k_vecs packs round constants in exact lane and group order" {
  let expected_k : FixedArray[UInt32] = [
    0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U, 0x3956c25bU, 0x59f111f1U,
    0x923f82a4U, 0xab1c5ed5U, 0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U,
    0x72be5d74U, 0x80deb1feU, 0x9bdc06a7U, 0xc19bf174U, 0xe49b69c1U, 0xefbe4786U,
    0x0fc19dc6U, 0x240ca1ccU, 0x2de92c6fU, 0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU,
    0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U, 0xc6e00bf3U, 0xd5a79147U,
    0x06ca6351U, 0x14292967U, 0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU, 0x53380d13U,
    0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U, 0xa2bfe8a1U, 0xa81a664bU,
    0xc24b8b70U, 0xc76c51a3U, 0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U,
    0x19a4c116U, 0x1e376c08U, 0x2748774cU, 0x34b0bcb5U, 0x391c0cb3U, 0x4ed8aa4aU,
    0x5b9cca4fU, 0x682e6ff3U, 0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U,
    0x90befffaU, 0xa4506cebU, 0xbef9a3f7U, 0xc67178f2U,
  ]
  assert_eq(k_vecs.length(), 16)
  assert_eq(expected_k.length(), 64)
  for g in 0..<16 {
    let (a, b, c, d) = lanes_of(k_vecs.unsafe_get(g))
    assert_eq(a, expected_k[4 * g])
    assert_eq(b, expected_k[4 * g + 1])
    assert_eq(c, expected_k[4 * g + 2])
    assert_eq(d, expected_k[4 * g + 3])
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "bswap32_v byte-swaps each 32-bit lane without shuffles on native" {
  let v = vec4(0x01020304U, 0xAABBCCDDU, 0x00000000U, 0xFFFFFFFFU)
  assert_eq(
    lanes_of(bswap32_v(v)),
    (0x04030201U, 0xDDCCBBAAU, 0x00000000U, 0xFFFFFFFFU),
  )
  assert_eq(
    lanes_of(
      bswap32_v(vec4(0x80FF7F01U, 0x000000FFU, 0xFF000000U, 0x12345678U)),
    ),
    (0x017FFF80U, 0xFF000000U, 0x000000FFU, 0x78563412U),
  )
}

///|
#cfg(any(target="native", target="wasm"))
test "cross-lane permute helpers and vector sigmas match lane specifications" {
  let wbuf = FixedArray::make(256, b'\x00')
  let scratch = FixedArray::make(128, b'\x00')
  let zero = @simd.i32x4_splat(0U)
  assert_eq(lanes_of(zero), (0U, 0U, 0U, 0U))
  @simd.v128_store(scratch, 32, zero)
  @simd.v128_store(scratch, 48, zero)
  let a = vec4(10U, 20U, 30U, 40U)
  let b = vec4(50U, 60U, 70U, 80U)
  let c = vec4(90U, 100U, 110U, 120U)
  let d = vec4(130U, 140U, 150U, 160U)
  store_wg(wbuf, 0, a)
  store_wg(wbuf, 16, b)
  store_wg(wbuf, 32, c)
  store_wg(wbuf, 48, d)
  assert_eq(lanes_of(sched_t0(a, b, wbuf, 0)), (20U, 30U, 40U, 50U))
  assert_eq(lanes_of(sched_t3(c, d, wbuf, 0)), (100U, 110U, 120U, 130U))
  assert_eq(lanes_of(shift23_to_01(a, zero, scratch)), (30U, 40U, 0U, 0U))
  assert_eq(lanes_of(shift01_to_23(a, zero, scratch)), (0U, 0U, 10U, 20U))
  for _ in 0..<8 {
    assert_eq(lanes_of(shift23_to_01(b, zero, scratch)), (70U, 80U, 0U, 0U))
    assert_eq(lanes_of(shift01_to_23(b, zero, scratch)), (0U, 0U, 50U, 60U))
    assert_eq(lanes_of(sched_t0(a, b, wbuf, 0)), (20U, 30U, 40U, 50U))
  }
  for i in 0..<16 {
    let v = vec4(
      0x12345678U + i.reinterpret_as_uint() * 0x11111111U,
      0x9ABCDEF0U - i.reinterpret_as_uint() * 0x01010101U,
      0x80000001U + i.reinterpret_as_uint() * 0x7F7F7F7FU,
      0xFFFFFFFFU - i.reinterpret_as_uint() * 0x13579BDFU,
    )
    let (x0, x1, x2, x3) = lanes_of(v)
    assert_eq(lanes_of(sig0_v(v)), (sig0(x0), sig0(x1), sig0(x2), sig0(x3)))
    assert_eq(lanes_of(sig1_v(v)), (sig1(x0), sig1(x1), sig1(x2), sig1(x3)))
    assert_eq(
      lanes_of(rotr32_v(v, 7)),
      (rotr32(x0, 7), rotr32(x1, 7), rotr32(x2, 7), rotr32(x3, 7)),
    )
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "compress_simd_blocks matches scalar compression for random initial states" {
  for seed in [1UL, 0xDEADBEEFUL, 0xFFFFFFFFFFFFFFFFUL, 42UL] {
    let raw = wb_lcg_bytes(64 * 70 + 128, seed)
    for start in [0, 1, 3, 7, 15, 16, 31, 63] {
      for nblocks in [0, 1, 2, 3, 5, 16, 33] {
        let init = FixedArray::make(8, 0U)
        for i in 0..<8 {
          let idx = (start + nblocks * 13 + i * 7) % (raw.length() - 4)
          init[i] = raw.unsafe_read_uint32_be(idx) ^
            (0x80000000U * (i + 1).reinterpret_as_uint())
        }
        let s_simd = init.copy()
        let s_scal = init.copy()
        compress_simd_blocks(s_simd, raw, start, nblocks)
        compress_scalar_blocks(s_scal, raw, start, nblocks)
        assert_eq(s_simd, s_scal)
      }
      for nblocks in [1, 2, 5, 16] {
        let tail_start = raw.length() - nblocks * 64
        let init = FixedArray::make(8, 0U)
        for i in 0..<8 {
          init[i] = 0x9E3779B9U * (i + 1).reinterpret_as_uint() +
            start.reinterpret_as_uint()
        }
        let s2_simd = init.copy()
        let s2_scal = init.copy()
        compress_simd_blocks(s2_simd, raw, tail_start, nblocks)
        compress_scalar_blocks(s2_scal, raw, tail_start, nblocks)
        assert_eq(s2_simd, s2_scal)
        assert_eq(tail_start + nblocks * 64, raw.length())
      }
    }
  }
}
