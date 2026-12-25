// Cross-package differential and KAT checks for justjavac/aes vs mooncrypt.
// Runs on all 4 backends via `moon -C benchmarks test --target all aes`.
// Imports (from benchmarks/aes/moon.pkg): @aes, @mc_aes, @mc_mode, @bench, @env.
// No @spec imports are used; mooncrypt key rejection is tested via catch-all.

///|
/// Decodes lowercase hex into fresh `Bytes` for cross-check KAT vectors.
fn cross_unhex(s : String) -> Bytes {
  let n = s.length() / 2
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    let hi = s[i * 2].to_int()
    let lo = s[i * 2 + 1].to_int()
    let h = if hi >= 'a'.to_int() {
      hi - 'a'.to_int() + 10
    } else {
      hi - '0'.to_int()
    }
    let l = if lo >= 'a'.to_int() {
      lo - 'a'.to_int() + 10
    } else {
      lo - '0'.to_int()
    }
    out.unsafe_set(i, ((h << 4) | l).to_byte())
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Deterministic LCG byte buffer with fresh state per call.
fn cross_prng(n : Int32, seed : UInt32) -> Bytes {
  let mut st = seed
  Bytes::makei(n, _ => {
    st = st * 1103515245U + 12345U
    ((st >> 24) & 0xFFU).to_byte()
  })
}

///|
/// Returns `true` iff `mooncrypt` accepts `key` length without raising.
fn mc_key_accepted(key : BytesView) -> Bool {
  try {
    let c = @mc_aes.Cipher::new(key)
    assert_eq(c.block(), 16)
    true
  } catch {
    _ => false
  }
}

///|
/// FIPS-197 and NESSIE block KATs `(key_hex, pt_hex, ct_hex)` verified on both libraries.
let cross_block_kats : Array[(String, String, String)] = [
  (
    "2b7e151628aed2a6abf7158809cf4f3c", "3243f6a8885a308d313198a2e0370734", "3925841d02dc09fbdc118597196a0b32",
  ),
  (
    "000102030405060708090a0b0c0d0e0f", "00112233445566778899aabbccddeeff", "69c4e0d86a7b0430d8cdb78070b4c55a",
  ),
  (
    "000102030405060708090a0b0c0d0e0f1011121314151617", "00112233445566778899aabbccddeeff",
    "dda97ca4864cdfe06eaf70a0ec0d7191",
  ),
  (
    "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f", "00112233445566778899aabbccddeeff",
    "8ea2b7ca516745bfeafc49904b496089",
  ),
  (
    "00000000000000000000000000000000", "00000000000000000000000000000000", "66e94bd4ef8a2c3b884cfa59ca342b2e",
  ),
  (
    "000000000000000000000000000000000000000000000000", "00000000000000000000000000000000",
    "aae06992acbf52a3e8f4a96ec9300bd7",
  ),
  (
    "0000000000000000000000000000000000000000000000000000000000000000", "00000000000000000000000000000000",
    "dc95c078a2408989ad48a21492842087",
  ),
  (
    "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", "ffffffffffffffffffffffffffffffff",
    "d5f93d6d3311cb309f23621b02fbd5e2",
  ),
  (
    "2b7e151628aed2a6abf7158809cf4f3c", "6bc1bee22e409f96e93d7e117393172a", "3ad77bb40d7a3660a89ecaf32466ef97",
  ),
  (
    "2b7e151628aed2a6abf7158809cf4f3c", "ae2d8a571e03ac9c9eb76fac45af8e51", "f5d3d58503b9699de785895a96fdbaaf",
  ),
  (
    "2b7e151628aed2a6abf7158809cf4f3c", "30c81c46a35ce411e5fbc1191a0a52ef", "43b1cd7f598ece23881b00e3ed030688",
  ),
  (
    "2b7e151628aed2a6abf7158809cf4f3c", "f69f2445df4f9b17ad2b417be66c3710", "7b0c785e27e8ad3f8223207104725dd4",
  ),
  (
    "8e73b0f7da0e6452c810f32b809079e562f8ead2522c6b7b", "6bc1bee22e409f96e93d7e117393172a",
    "bd334f1d6e45f25ff712a214571fa5cc",
  ),
  (
    "603deb1015ca71be2b73aef0857d77811f352c073b6108d72d9810a30914dff4", "6bc1bee22e409f96e93d7e117393172a",
    "f3eed1bdb5d2a03c064b5a7e3db181f8",
  ),
  (
    "80000000000000000000000000000000", "00000000000000000000000000000000", "0edd33d3c621e546455bd8ba1418bec8",
  ),
  (
    "00000000000000000000000004000000", "00000000000000000000000000000000", "c2852879a34d5184e478ec918b993fee",
  ),
  (
    "00000000000000000000000000400000", "00000000000000000000000000000000", "37a7be002856c5a59a6e03eafce7729a",
  ),
  (
    "00000000000000000000000000040000", "00000000000000000000000000000000", "61b9e6b579dbf6070c351a1440dd85ff",
  ),
  (
    "00000000000000000000000000008000", "00000000000000000000000000000000", "da3fdc38da1d374fa4802cda1a1c6b0f",
  ),
  (
    "00000000000000000000000000000800", "00000000000000000000000000000000", "ef09da5c12b376e458b9b8670032498e",
  ),
  (
    "00080000000000000000000000000000", "00000000000000000000000000000000", "6e9985252126ee344d26ae369d2327e3",
  ),
  (
    "00000000000000000000000000000010", "00000000000000000000000000000000", "2f91c984b9a4839f30001b9f430493b4",
  ),
  (
    "00000000000000000000000000000001", "00000000000000000000000000000000", "0545aad56da2a97c3663d1432a3d1c84",
  ),
  (
    "00008000000000000000000000000000", "00000000000000000000000000000000", "89704bcb8e69f846259eb0accbc7f8a2",
  ),
  (
    "20000000000000000000000000000000", "00000000000000000000000000000000", "2f0b4b71bc77851b9ca56d42eb8ff080",
  ),
  (
    "00000100000000000000000000000000", "00000000000000000000000000000000", "6bfe5945e715c9662609770f8846087a",
  ),
  (
    "00000010000000000000000000000000", "00000000000000000000000000000000", "872e827c70887c80749f7b8bb1847c7e",
  ),
  (
    "00000002000000000000000000000000", "00000000000000000000000000000000", "925ad528e852e329b2091cd3f1c2bcee",
  ),
  (
    "00000000200000000000000000000000", "00000000000000000000000000000000", "e4fc8d8bca06425bdf94afa40fcc14ba",
  ),
  (
    "800000000000000000000000000000000000000000000000", "00000000000000000000000000000000",
    "de885dc87f5a92594082d02cc1e1b42c",
  ),
  (
    "000000000000000000000000040000000000000000000000", "00000000000000000000000000000000",
    "74e57dcd12a21d26ef8adafa5e60469a",
  ),
  (
    "000000000000000000000000004000000000000000000000", "00000000000000000000000000000000",
    "076fb95d5f536c78cbed3181bccf3cf1",
  ),
  (
    "000000000000000000000000000400000000000000000000", "00000000000000000000000000000000",
    "3dfcf2d882afe75d3a191193013a84b5",
  ),
  (
    "000000000000000000000000000080000000000000000000", "00000000000000000000000000000000",
    "7975f401fc10637bb33ea2db058ff6ec",
  ),
  (
    "000000000000000000000000000008000000000000000000", "00000000000000000000000000000000",
    "4d835e4abdd4bdc6b88316a6e931a07f",
  ),
  (
    "000800000000000000000000000000000000000000000000", "00000000000000000000000000000000",
    "e74ede82b1254714f0c7b4b243108655",
  ),
  (
    "000000000000000000000000000000100000000000000000", "00000000000000000000000000000000",
    "10dd445e87686eb46ea9b1abc49257f0",
  ),
  (
    "000000000000000000000000000000010000000000000000", "00000000000000000000000000000000",
    "f2741bfbfb81663b9136802fb9c3126a",
  ),
  (
    "000000000000000000000000000000002000000000000000", "00000000000000000000000000000000",
    "d4deef4bfc36aaa579496e6935f8f98e",
  ),
  (
    "000000000000000000000000000000000200000000000000", "00000000000000000000000000000000",
    "5d989e122b78c758921edbeeb827f0c0",
  ),
  (
    "000000000000000000000000000000000020000000000000", "00000000000000000000000000000000",
    "f121799eefe8432423176a3ccf6462bb",
  ),
  (
    "000000000000000000000000000000000004000000000000", "00000000000000000000000000000000",
    "f48f9e0de8de7ad944a207809335d9b1",
  ),
  (
    "000000000000000000000000000000000000400000000000", "00000000000000000000000000000000",
    "b68377d98aae6044938a7457f6c649d9",
  ),
  (
    "000000000000000000000000000000000000040000000000", "00000000000000000000000000000000",
    "0a47531de88dd8ae5c23eae4f7d1f2d5",
  ),
  (
    "8000000000000000000000000000000000000000000000000000000000000000", "00000000000000000000000000000000",
    "e35a6dcb19b201a01ebcfa8aa22b5759",
  ),
  (
    "0000000000000000000000000400000000000000000000000000000000000000", "00000000000000000000000000000000",
    "11341f56c0d6d1008d28741daa7679ce",
  ),
  (
    "0000000000000000000000000040000000000000000000000000000000000000", "00000000000000000000000000000000",
    "19a1c252a613fe2860a4ae6d75ce6fa3",
  ),
  (
    "0000000000000000000000000004000000000000000000000000000000000000", "00000000000000000000000000000000",
    "ea6c4bcf425291679fdffd26a424fbcc",
  ),
  (
    "0000000000000000000000000000800000000000000000000000000000000000", "00000000000000000000000000000000",
    "dff4f096cea211d4bbdaca033d0ec7d1",
  ),
  (
    "0000000000000000000000000000080000000000000000000000000000000000", "00000000000000000000000000000000",
    "632a9dda730dab67593c5d08d8ac1059",
  ),
  (
    "0008000000000000000000000000000000000000000000000000000000000000", "00000000000000000000000000000000",
    "34c4f345f5466215a037f443635d6f75",
  ),
  (
    "0000000000000000000000000000001000000000000000000000000000000000", "00000000000000000000000000000000",
    "ad84cc8255adb39dfca23f92761ae7e9",
  ),
  (
    "0000000000000000000000000000000100000000000000000000000000000000", "00000000000000000000000000000000",
    "9a3e66eebc21bc0bd9430b341ef465fa",
  ),
  (
    "0000000000000000000000000000000020000000000000000000000000000000", "00000000000000000000000000000000",
    "068fa75a30be443171af3f6feb1a20d2",
  ),
  (
    "0000000000000000000000000000000002000000000000000000000000000000", "00000000000000000000000000000000",
    "a987d4bc12e1de9f4b6df43567c34a8b",
  ),
  (
    "0000000000000000000000000000000000200000000000000000000000000000", "00000000000000000000000000000000",
    "032465f6c0ce34d41962f561692a1aff",
  ),
  (
    "0000000000000000000000000000000000040000000000000000000000000000", "00000000000000000000000000000000",
    "0fd8575e87706f561343d7b3a41e044a",
  ),
  (
    "0000000000000000000000000000000000004000000000000000000000000000", "00000000000000000000000000000000",
    "4639741b6f84b135ad118c8249b64ed0",
  ),
  (
    "0000000000000000000000000000000000000400000000000000000000000000", "00000000000000000000000000000000",
    "b5a2d3cd206653c6402f34fb0ae3613d",
  ),
]

///|
/// Full 4-block SP 800-38A ECB multi-block KATs `(key_hex, pt_hex, ct_hex)`.
let cross_multi_ecb_kats : Array[(String, String, String)] = [
  (
    "2b7e151628aed2a6abf7158809cf4f3c", "6bc1bee22e409f96e93d7e117393172aae2d8a571e03ac9c9eb76fac45af8e5130c81c46a35ce411e5fbc1191a0a52eff69f2445df4f9b17ad2b417be66c3710",
    "3ad77bb40d7a3660a89ecaf32466ef97f5d3d58503b9699de785895a96fdbaaf43b1cd7f598ece23881b00e3ed0306887b0c785e27e8ad3f8223207104725dd4",
  ),
  (
    "8e73b0f7da0e6452c810f32b809079e562f8ead2522c6b7b", "6bc1bee22e409f96e93d7e117393172aae2d8a571e03ac9c9eb76fac45af8e5130c81c46a35ce411e5fbc1191a0a52eff69f2445df4f9b17ad2b417be66c3710",
    "bd334f1d6e45f25ff712a214571fa5cc974104846d0ad3ad7734ecb3ecee4eefef7afd2270e2e60adce0ba2face6444e9a4b41ba738d6c72fb16691603c18e0e",
  ),
  (
    "603deb1015ca71be2b73aef0857d77811f352c073b6108d72d9810a30914dff4", "6bc1bee22e409f96e93d7e117393172aae2d8a571e03ac9c9eb76fac45af8e5130c81c46a35ce411e5fbc1191a0a52eff69f2445df4f9b17ad2b417be66c3710",
    "f3eed1bdb5d2a03c064b5a7e3db181f8591ccb10d410ed26dc5ba74a31362870b6ed21b99ca6f4f9f153e7b1beafed1d23304b7a39f9f3ff067d8d8f9e24ecc7",
  ),
]

///|
/// SP 800-38A and Go wrap CTR KATs `(key_hex, iv_hex, pt_hex, ct_hex)`.
let cross_ctr_kats : Array[(String, String, String, String)] = [
  (
    "2b7e151628aed2a6abf7158809cf4f3c", "f0f1f2f3f4f5f6f7f8f9fafbfcfdfeff", "6bc1bee22e409f96e93d7e117393172aae2d8a571e03ac9c9eb76fac45af8e5130c81c46a35ce411e5fbc1191a0a52eff69f2445df4f9b17ad2b417be66c3710",
    "874d6191b620e3261bef6864990db6ce9806f66b7970fdff8617187bb9fffdff5ae4df3edbd5d35e5b4f09020db03eab1e031dda2fbe03d1792170a0f3009cee",
  ),
  (
    "8e73b0f7da0e6452c810f32b809079e562f8ead2522c6b7b", "f0f1f2f3f4f5f6f7f8f9fafbfcfdfeff",
    "6bc1bee22e409f96e93d7e117393172aae2d8a571e03ac9c9eb76fac45af8e5130c81c46a35ce411e5fbc1191a0a52eff69f2445df4f9b17ad2b417be66c3710",
    "1abc932417521ca24f2b0459fe7e6e0b090339ec0aa6faefd5ccc2c6f4ce8e941e36b26bd1ebc670d1bd1d665620abf74f78a7f6d29809585a97daec58c6b050",
  ),
  (
    "603deb1015ca71be2b73aef0857d77811f352c073b6108d72d9810a30914dff4", "f0f1f2f3f4f5f6f7f8f9fafbfcfdfeff",
    "6bc1bee22e409f96e93d7e117393172aae2d8a571e03ac9c9eb76fac45af8e5130c81c46a35ce411e5fbc1191a0a52eff69f2445df4f9b17ad2b417be66c3710",
    "601ec313775789a5b7a7f504bbf3d228f443e3ca4d62b59aca84e990cacaf5c52b0930daa23de94ce87017ba2d84988ddfc9c58db67aada613c2dd08457941a6",
  ),
  (
    "2b7e151628aed2a6abf7158809cf4f3c", "ffffffffffffffffffffffffffffffff", "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f",
    "8af3840246f280f3013976113373a4a36de6791f0ead8fa4265bea5ca5064a7077335f631094989886dd4c92eb5f41e9",
  ),
]

///|
test "mooncrypt key lengths and NIST/NESSIE KATs agree with ours on all backends" {
  for n in [16, 24, 32] {
    let k = cross_prng(n, 0x55AAU + n.reinterpret_as_uint())
    assert_true(mc_key_accepted(k))
    let mc = try! @mc_aes.Cipher::new(k)
    assert_eq(mc.size(), n)
    assert_eq(mc.block(), 16)
  }
  for n in [0, 1, 15, 17, 23, 25, 31, 33, 64] {
    assert_true(!mc_key_accepted(Bytes::make(n, b'\x00')))
  }
  for row in cross_block_kats {
    let (kh, ph, ch) = row
    let key = cross_unhex(kh)
    let pt = cross_unhex(ph)
    let ct = cross_unhex(ch)
    let mc = try! @mc_aes.Cipher::new(key)
    // mooncrypt matches ground-truth KATs on every backend
    assert_eq(mc.encrypt(pt), ct)
    assert_eq(mc.decrypt(ct), pt)
    assert_eq(mc.encrypt_blocks(pt), ct)
    assert_eq(mc.decrypt_blocks(ct), pt)
    // ours matches ground truth and mooncrypt for both simd settings
    for simd in [false, true] {
      let c = try! @aes.Cipher::new(key, simd~)
      assert_eq(try! c.encrypt_block(pt), ct)
      assert_eq(try! c.decrypt_block(ct), pt)
      assert_eq(try! c.encrypt_blocks(pt), mc.encrypt_blocks(pt))
      assert_eq(try! c.decrypt_blocks(ct), mc.decrypt_blocks(ct))
    }
  }
  for row in cross_multi_ecb_kats {
    let (kh, ph, ch) = row
    let key = cross_unhex(kh)
    let pt = cross_unhex(ph)
    let ct = cross_unhex(ch)
    let mc = try! @mc_aes.Cipher::new(key)
    assert_eq(mc.encrypt_blocks(pt), ct)
    assert_eq(mc.decrypt_blocks(ct), pt)
    for simd in [false, true] {
      let c = try! @aes.Cipher::new(key, simd~)
      assert_eq(try! c.encrypt_blocks(pt), ct)
      assert_eq(try! c.decrypt_blocks(ct), pt)
    }
  }
  for row in cross_ctr_kats {
    let (kh, ivh, ph, ch) = row
    let key = cross_unhex(kh)
    let iv = cross_unhex(ivh)
    let pt = cross_unhex(ph)
    let ct = cross_unhex(ch)
    let mc = try! @mc_aes.Cipher::new(key)
    let ctr = try! @mc_mode.Ctr::new(mc, iv)
    assert_eq(ctr.apply(pt), ct)
    let ctr_dec = try! @mc_mode.Ctr::new(mc, iv)
    assert_eq(ctr_dec.apply(ct), pt)
    for simd in [false, true] {
      let c = try! @aes.Cipher::new(key, simd~)
      assert_eq(try! c.ctr_xor(iv, pt), ct)
      assert_eq(try! c.ctr_xor(iv, ct), pt)
    }
  }
}

///|
test "cross-check ECB batches vs mooncrypt across 360 random keys, offsets, and counts" {
  let counts = [
    0, 1, 2, 3, 4, 5, 7, 8, 9, 15, 16, 17, 31, 32, 33, 63, 64, 65, 100, 127, 128,
    129, 130,
  ]
  for k in 0..<360 {
    let klen = [16, 24, 32][k % 3]
    let koff = k % 16
    let off = k / 16 % 16
    let nblocks = if k < counts.length() * 3 {
      counts[k % counts.length()]
    } else {
      (k * 37 + 11) % 131
    }
    let nbytes = nblocks * 16
    let kraw = cross_prng(
      koff + klen + 19,
      0x10000U + k.reinterpret_as_uint() * 17U,
    )
    let kbuf = FixedArray::make(koff + klen + 19, b'\x00')
    kbuf.blit_from_bytes(0, kraw, 0, kraw.length())
    let kview = kbuf.unsafe_reinterpret_as_bytes()[koff:koff + klen]
    let rbuf = FixedArray::make(off + nbytes + 23, b'\xA5')
    rbuf.blit_from_bytes(
      off,
      cross_prng(nbytes, 0x20000U + k.reinterpret_as_uint() * 31U),
      0,
      nbytes,
    )
    let rback = rbuf.unsafe_reinterpret_as_bytes()
    let view = rback[off:off + nbytes]
    let mc = try! @mc_aes.Cipher::new(kview)
    let want_enc = mc.encrypt_blocks(view)
    let want_dec = mc.decrypt_blocks(want_enc)
    assert_eq(want_dec, view.to_owned())
    for simd in [false, true] {
      let c = try! @aes.Cipher::new(kview, simd~)
      assert_eq(try! c.encrypt_blocks(view), want_enc)
      assert_eq(try! c.decrypt_blocks(want_enc), want_dec)
      assert_eq(try! c.decrypt_blocks(want_enc), view.to_owned())
      if nblocks > 0 {
        assert_eq(try! c.encrypt_block(view[0:16]), mc.encrypt(view[0:16]))
        assert_eq(
          try! c.decrypt_block(want_enc[0:16]),
          mc.decrypt(want_enc[0:16]),
        )
      }
    }
    for j in 0..<off {
      assert_eq(rbuf[j], b'\xA5')
    }
    for j in (off + nbytes)..<rbuf.length() {
      assert_eq(rbuf[j], b'\xA5')
    }
  }
}

///|
test "cross-check ctr_xor vs fresh mooncrypt Ctr on 360 random/wrap cases and chunk streams" {
  let special_ivs = [
    "ffffffffffffffffffffffffffffffff", "fffffffffffffffffffffffffffffffe", "0000000000000000fffffffffffffffe",
    "000000000000000000000000000000ff", "ffffffffffffffff00000000000000ff", "00000000000000000000000000000000",
    "00000000ffffffff00000000ffffffff",
  ]
  let offsets = [0, 1, 2, 3, 5, 7, 8, 11, 13, 15]
  let big_lens = [
    0, 1, 15, 16, 17, 31, 32, 33, 511, 512, 513, 1000, 4095, 4096, 4097, 65537,
  ]
  for k in 0..<360 {
    let klen = [16, 24, 32][k % 3]
    let key = cross_prng(klen, 0x30000U + k.reinterpret_as_uint() * 13U)
    let mc = try! @mc_aes.Cipher::new(key)
    let iv_raw = if k < special_ivs.length() {
      cross_unhex(special_ivs[k])
    } else {
      cross_prng(16, 0x40000U + k.reinterpret_as_uint() * 19U)
    }
    let iv_off = offsets[k % offsets.length()]
    let ivbuf = FixedArray::make(iv_off + 16 + 5, b'\x6B')
    ivbuf.blit_from_bytes(iv_off, iv_raw, 0, 16)
    let ivb = ivbuf.unsafe_reinterpret_as_bytes()
    let iv = ivb[iv_off:iv_off + 16]
    let n = if k < big_lens.length() * 3 {
      big_lens[k % big_lens.length()]
    } else {
      (k * 29 + 7) % 301
    }
    let in_off = offsets[(k * 7 + 3) % offsets.length()]
    let inbuf = FixedArray::make(in_off + n + 11, b'\x4D')
    inbuf.blit_from_bytes(
      in_off,
      cross_prng(n, 0x50000U + k.reinterpret_as_uint() * 23U),
      0,
      n,
    )
    let inb = inbuf.unsafe_reinterpret_as_bytes()
    let view = inb[in_off:in_off + n]
    let ctr = try! @mc_mode.Ctr::new(mc, iv)
    let want = ctr.apply(view)
    assert_eq(want.length(), n)
    for simd in [false, true] {
      let c = try! @aes.Cipher::new(key, simd~)
      assert_eq(try! c.ctr_xor(iv, view), want)
      assert_eq(try! c.ctr_xor(iv, want), view.to_owned())
    }
    // mooncrypt streaming continuation across irregular chunks equals our one-shot keystream
    if k % 3 == 0 {
      let stream = try! @mc_mode.Ctr::new(mc, iv)
      let joined = FixedArray::make(n, b'\x00')
      let mut pos = 0
      let mut step_idx = 0
      let steps = [1, 7, 16, 3, 32, 5, 48, 13]
      while pos < n {
        let step = steps[step_idx % steps.length()]
        let take = if n - pos < step { n - pos } else { step }
        let part = stream.apply(view[pos:pos + take])
        joined.blit_from_bytes(pos, part, 0, take)
        pos += take
        step_idx += 1
      }
      assert_eq(joined.unsafe_reinterpret_as_bytes(), want)
      assert_eq(try! @aes.Cipher::new(key, simd=true).ctr_xor(iv, view), want)
    }
    // Also verify mooncrypt Ctr rejects non-16-byte nonces
    if k < 4 {
      let bad_iv_len = [0, 12, 15, 17][k]
      let bad_iv = Bytes::make(bad_iv_len, b'\x00')
      let rejected = try {
        ignore(@mc_mode.Ctr::new(mc, bad_iv))
        false
      } catch {
        _ => true
      }
      assert_true(rejected)
    }
  }
}
