///|
/// Decodes lowercase hex for whitebox ground-truth vectors.
fn wb_unhex(s : String) -> Bytes {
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
/// Deterministic byte generator for whitebox tests.
fn wb_bytes(n : Int32, seed : UInt32) -> Bytes {
  let mut st = seed
  Bytes::makei(n, _ => {
    st = st * 22695477U + 1U
    ((st >> 24) & 0xFFU).to_byte()
  })
}

///|
/// Independent bit-loop reference for `double_bits_16_to_32`.
fn wb_double_bits_ref(x : UInt32) -> UInt32 {
  let mut out = 0U
  for bit in 0..<16 {
    let b = (x >> bit) & 1U
    out = out | (b << (bit * 2)) | (b << (bit * 2 + 1))
  }
  out
}

///|
/// Independent bit-loop reference for `quad_bits_16_to_64`.
fn wb_quad_bits_ref(x : UInt32) -> UInt64 {
  let mut out = 0UL
  let xu = x.to_uint64()
  for bit in 0..<16 {
    let b = (xu >> bit) & 1UL
    out = out |
      (b << (bit * 4)) |
      (b << (bit * 4 + 1)) |
      (b << (bit * 4 + 2)) |
      (b << (bit * 4 + 3))
  }
  out
}

///|
test "u16 fixsliced key schedules match Python ground-truth words" {
  assert_eq(wb_double_bits_ref(0xFFFFU), 0xFFFFFFFFU)
  assert_eq(wb_double_bits_ref(0U), 0U)
  assert_eq(wb_quad_bits_ref(0xFFFFU), 0xFFFFFFFFFFFFFFFFUL)
  {
    let key = wb_unhex("000102030405060708090a0b0c0d0e0f")
    let kb = FixedArray::make(key.length(), b'\x00')
    kb.blit_from_bytes(0, key, 0, key.length())
    let rk16 = key_schedule_u16(kb)
    let expected : FixedArray[UInt32] = [
      0xF0F0U, 0xFF00U, 0xAAAAU, 0xCCCCU, 0x0000U, 0x0000U, 0x0000U, 0x0000U, 0x5FAFU,
      0xA500U, 0xC6C9U, 0xD174U, 0xFF0FU, 0x000FU, 0x00F0U, 0xF0FFU, 0x306FU, 0x96AAU,
      0x2787U, 0x639CU, 0xAAF5U, 0x5550U, 0x5AF5U, 0xAF55U, 0x251FU, 0x1D6CU, 0xE78DU,
      0xEBE4U, 0xC6A3U, 0x393AU, 0xC309U, 0xCA93U, 0x5640U, 0xD8EEU, 0xDBFBU, 0xDA4CU,
      0xD73EU, 0x2883U, 0x7EA2U, 0xD91EU, 0xC235U, 0x880FU, 0x2959U, 0xD96BU, 0x28D5U,
      0x2844U, 0x4F6BU, 0xDDFAU, 0x8289U, 0x5450U, 0xCD97U, 0x6D49U, 0xCE53U, 0x9B19U,
      0x8FECU, 0x92A6U, 0x7E2DU, 0xC6C5U, 0xD11DU, 0xE1F8U, 0x2591U, 0xE33DU, 0x7061U,
      0x4BC2U, 0xCC6EU, 0x7226U, 0x53EBU, 0x2CA8U, 0xFCE0U, 0x8171U, 0x35EAU, 0xE58EU,
      0x741FU, 0xB177U, 0x6B59U, 0x7138U, 0xAEAFU, 0xEAE5U, 0x26FCU, 0xA3EAU, 0x0A20U,
      0x8938U, 0xB568U, 0x5388U, 0x3935U, 0xE379U, 0x6DF1U, 0xC426U,
    ]
    assert_eq(rk16, expected)
    let rk32 = broadcast_rk32(rk16)
    let rk64 = broadcast_rk64(rk16)
    assert_eq(rk32.length(), expected.length())
    assert_eq(rk64.length(), expected.length())
    for i in 0..<expected.length() {
      assert_eq(rk32[i], wb_double_bits_ref(expected[i]))
      assert_eq(rk64[i], wb_quad_bits_ref(expected[i]))
    }
  }
  {
    let key = wb_unhex("000102030405060708090a0b0c0d0e0f1011121314151617")
    let kb = FixedArray::make(key.length(), b'\x00')
    kb.blit_from_bytes(0, key, 0, key.length())
    let rk16 = key_schedule_u16(kb)
    let expected : FixedArray[UInt32] = [
      0xF0F0U, 0xFF00U, 0xAAAAU, 0xCCCCU, 0x0000U, 0x0000U, 0x0000U, 0x0000U, 0x4F8FU,
      0x226FU, 0x5ACAU, 0x600CU, 0xFF6FU, 0x9CFFU, 0x9C63U, 0x6300U, 0xAF5FU, 0x5A0FU,
      0x6999U, 0xB14EU, 0xEB1BU, 0x00FFU, 0x0000U, 0xFF00U, 0x903FU, 0xCCAFU, 0x4842U,
      0xCC96U, 0xAAFAU, 0x550FU, 0xAA5AU, 0xAAF0U, 0x882FU, 0xEF93U, 0xA6C6U, 0x9845U,
      0x2545U, 0xE983U, 0x9E22U, 0x1670U, 0xDA4FU, 0xEB30U, 0xB228U, 0x6F03U, 0xB822U,
      0x6650U, 0xC363U, 0x99A0U, 0xFC80U, 0x23D5U, 0xAF8FU, 0xBA04U, 0xE837U, 0x17CAU,
      0x2B4EU, 0x173FU, 0x9184U, 0x73F5U, 0x8525U, 0xC900U, 0x8FF4U, 0x8CF2U, 0x8CAEU,
      0x9E0BU, 0xB495U, 0x0A16U, 0xED0DU, 0x960FU, 0xE5AFU, 0xAEE3U, 0xBF93U, 0x041AU,
      0xF536U, 0xD31DU, 0x4CF3U, 0x9DFBU, 0x483BU, 0xE791U, 0x84C0U, 0x8B99U, 0x3A1EU,
      0x8495U, 0x89E9U, 0xA7EAU, 0xBB4AU, 0x1BD5U, 0xE4C9U, 0x08FDU, 0x77DDU, 0x6198U,
      0xCC53U, 0xEE59U, 0x3E19U, 0x8F09U, 0xD576U, 0x0B5DU, 0x07E7U, 0xEAE5U, 0x8A95U,
      0xAB62U, 0xDA72U, 0xAF56U, 0x39D3U, 0x069DU,
    ]
    assert_eq(rk16, expected)
    let rk32 = broadcast_rk32(rk16)
    let rk64 = broadcast_rk64(rk16)
    assert_eq(rk32.length(), expected.length())
    assert_eq(rk64.length(), expected.length())
    for i in 0..<expected.length() {
      assert_eq(rk32[i], wb_double_bits_ref(expected[i]))
      assert_eq(rk64[i], wb_quad_bits_ref(expected[i]))
    }
  }
  let key = wb_unhex(
    "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f",
  )
  let kb = FixedArray::make(key.length(), b'\x00')
  kb.blit_from_bytes(0, key, 0, key.length())
  let rk16 = key_schedule_u16(kb)
  let expected : FixedArray[UInt32] = [
    0xF0F0U, 0xFF00U, 0xAAAAU, 0xCCCCU, 0x0000U, 0x0000U, 0x0000U, 0x0000U, 0x0F0FU,
    0x00FFU, 0x5A5AU, 0x639CU, 0xFFFFU, 0xFFFFU, 0xFFFFU, 0x0000U, 0xAFA0U, 0xAA0FU,
    0x6699U, 0xE414U, 0xF0F0U, 0xFF00U, 0xF00FU, 0xFF0FU, 0x5F5FU, 0xA5F0U, 0x3939U,
    0x7E24U, 0x5AA5U, 0xF0FFU, 0x0F0FU, 0xFF00U, 0x30C5U, 0x3CA0U, 0x8DD7U, 0x63C3U,
    0x5FA0U, 0x0F5AU, 0x0A5FU, 0x55F5U, 0x9090U, 0xC6F5U, 0x4847U, 0xC993U, 0x369CU,
    0xFA00U, 0x5050U, 0x55F0U, 0x1549U, 0x1E3AU, 0xD4EDU, 0x7E1EU, 0xCA60U, 0xAF63U,
    0xA390U, 0x33A3U, 0x858AU, 0xB809U, 0xEB7DU, 0x1721U, 0xBD2BU, 0x035AU, 0x9565U,
    0xC3A0U, 0x6952U, 0x6F1CU, 0xDC94U, 0xBA35U, 0x1970U, 0x3FDBU, 0xCB85U, 0x419EU,
    0xC65CU, 0x81ADU, 0x15ABU, 0x4190U, 0x2866U, 0x5B93U, 0x76D6U, 0x1E60U, 0xD29BU,
    0xD0A1U, 0xEBD3U, 0x6643U, 0xF78FU, 0xE04CU, 0x4C86U, 0x3FDAU, 0xB791U, 0x5931U,
    0x2366U, 0xECD0U, 0x648DU, 0x9084U, 0x08F8U, 0x267FU, 0x8B8CU, 0x7A35U, 0x6921U,
    0x8D0EU, 0x5DEAU, 0xCA5EU, 0xAE47U, 0x4526U, 0x7475U, 0x921AU, 0x0E8DU, 0xEB3FU,
    0x80F4U, 0x8AA9U, 0xA102U, 0xF25AU, 0xDCD1U, 0x73B9U, 0xD81FU, 0x7BFAU, 0xCB56U,
    0x1C60U, 0xC067U, 0x3C12U,
  ]
  assert_eq(rk16, expected)
  let rk32 = broadcast_rk32(rk16)
  let rk64 = broadcast_rk64(rk16)
  assert_eq(rk32.length(), expected.length())
  assert_eq(rk64.length(), expected.length())
  for i in 0..<expected.length() {
    assert_eq(rk32[i], wb_double_bits_ref(expected[i]))
    assert_eq(rk64[i], wb_quad_bits_ref(expected[i]))
  }
}

///|
test "bitslice_key_u16 plane words match independent Python bit permutation" {
  let inputs = [
    "00000000000000000000000000000000", "ffffffffffffffffffffffffffffffff", "000102030405060708090a0b0c0d0e0f",
    "00112233445566778899aabbccddeeff",
  ]
  let expected : Array[FixedArray[UInt32]] = [
    [0x0000U, 0x0000U, 0x0000U, 0x0000U, 0x0000U, 0x0000U, 0x0000U, 0x0000U],
    [0xFFFFU, 0xFFFFU, 0xFFFFU, 0xFFFFU, 0xFFFFU, 0xFFFFU, 0xFFFFU, 0xFFFFU],
    [0xF0F0U, 0xFF00U, 0xAAAAU, 0xCCCCU, 0x0000U, 0x0000U, 0x0000U, 0x0000U],
    [0xF0F0U, 0xFF00U, 0xAAAAU, 0xCCCCU, 0xF0F0U, 0xFF00U, 0xAAAAU, 0xCCCCU],
  ]
  for idx in 0..<inputs.length() {
    let b = wb_unhex(inputs[idx])
    let kb = FixedArray::make(16, b'\x00')
    kb.blit_from_bytes(0, b, 0, 16)
    let planes = bitslice_key_u16(kb, 0)
    let want : FixedArray[UInt32] = expected[idx]
    assert_eq(planes, want)
  }
}

///|
test "scalar u32 kernels preserve dst canaries on odd and empty block counts" {
  for klen in [16, 24, 32] {
    let key = wb_bytes(klen, 0x77U + klen.reinterpret_as_uint())
    let c_vec = try! Cipher::new(key, simd=true)
    let kb = FixedArray::make(klen, b'\x00')
    kb.blit_from_bytes(0, key, 0, klen)
    let rk16 = key_schedule_u16(kb)
    let rk32 = broadcast_rk32(rk16)
    let nr = klen / 4 + 6
    let src = wb_bytes(32 * 16 + 19, 0x1234U)
    for nblocks in 0..<33 {
      for src_off in [0, 1, 15] {
        let dst = FixedArray::make(nblocks * 16 + 40, b'\xA5')
        encrypt_u32_blocks(rk32, nr, src, src_off, dst, 7, nblocks)
        let dec_dst = FixedArray::make(nblocks * 16 + 40, b'\xA5')
        decrypt_u32_blocks(rk32, nr, src, src_off, dec_dst, 7, nblocks)
        for j in 0..<7 {
          assert_eq(dst[j], b'\xA5')
          assert_eq(dec_dst[j], b'\xA5')
        }
        for j in (7 + nblocks * 16)..<dst.length() {
          assert_eq(dst[j], b'\xA5')
          assert_eq(dec_dst[j], b'\xA5')
        }
        let dst_b : Bytes = dst.unsafe_reinterpret_as_bytes()
        let dec_b : Bytes = dec_dst.unsafe_reinterpret_as_bytes()
        assert_eq(
          try! c_vec.encrypt_blocks(src[src_off:src_off + nblocks * 16]),
          dst_b[7:7 + nblocks * 16].to_owned(),
        )
        assert_eq(
          try! c_vec.decrypt_blocks(src[src_off:src_off + nblocks * 16]),
          dec_b[7:7 + nblocks * 16].to_owned(),
        )
      }
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "V128 8-block kernels match scalar across lanes with canary and XOR checks" {
  for klen in [16, 24, 32] {
    let key = wb_bytes(klen, 0xABC0U + klen.reinterpret_as_uint())
    let kb = FixedArray::make(klen, b'\x00')
    kb.blit_from_bytes(0, key, 0, klen)
    let rk16 = key_schedule_u16(kb)
    let rk32 = broadcast_rk32(rk16)
    let rk64 = broadcast_rk64(rk16)
    let nr = klen / 4 + 6
    for pat in 0..<8 {
      let src = if pat == 0 {
        Bytes::make(128, b'\x00')
      } else if pat == 1 {
        Bytes::make(128, b'\xFF')
      } else {
        wb_bytes(
          128,
          0x55550000U +
          pat.reinterpret_as_uint() * 97U +
          klen.reinterpret_as_uint(),
        )
      }
      let l0 = src.unsafe_read_uint64_le(0)
      let h0 = src.unsafe_read_uint64_le(8)
      let l1 = src.unsafe_read_uint64_le(16)
      let h1 = src.unsafe_read_uint64_le(24)
      let l2 = src.unsafe_read_uint64_le(32)
      let h2 = src.unsafe_read_uint64_le(40)
      let l3 = src.unsafe_read_uint64_le(48)
      let h3 = src.unsafe_read_uint64_le(56)
      let l4 = src.unsafe_read_uint64_le(64)
      let h4 = src.unsafe_read_uint64_le(72)
      let l5 = src.unsafe_read_uint64_le(80)
      let h5 = src.unsafe_read_uint64_le(88)
      let l6 = src.unsafe_read_uint64_le(96)
      let h6 = src.unsafe_read_uint64_le(104)
      let l7 = src.unsafe_read_uint64_le(112)
      let h7 = src.unsafe_read_uint64_le(120)
      let scalar_enc = FixedArray::make(128, b'\x00')
      encrypt_u32_blocks(rk32, nr, src, 0, scalar_enc, 0, 8)
      let scalar_bytes : Bytes = scalar_enc.unsafe_reinterpret_as_bytes()
      for out_off in [0, 1, 7, 16, 33] {
        let out = FixedArray::make(out_off + 128 + 23, b'\xA5')
        encrypt8_words_simd(
          rk64, nr, l0, h0, l1, h1, l2, h2, l3, h3, l4, h4, l5, h5, l6, h6, l7, h7,
          out, out_off, b"", 0, false,
        )
        let out_bytes : Bytes = out.unsafe_reinterpret_as_bytes()
        assert_eq(out_bytes[out_off:out_off + 128].to_owned(), scalar_bytes)
        for j in 0..<out_off {
          assert_eq(out[j], b'\xA5')
        }
        for j in (out_off + 128)..<out.length() {
          assert_eq(out[j], b'\xA5')
        }
        let d0 = out_bytes.unsafe_read_uint64_le(out_off)
        let dh0 = out_bytes.unsafe_read_uint64_le(out_off + 8)
        let d1 = out_bytes.unsafe_read_uint64_le(out_off + 16)
        let dh1 = out_bytes.unsafe_read_uint64_le(out_off + 24)
        let d2 = out_bytes.unsafe_read_uint64_le(out_off + 32)
        let dh2 = out_bytes.unsafe_read_uint64_le(out_off + 40)
        let d3 = out_bytes.unsafe_read_uint64_le(out_off + 48)
        let dh3 = out_bytes.unsafe_read_uint64_le(out_off + 56)
        let d4 = out_bytes.unsafe_read_uint64_le(out_off + 64)
        let dh4 = out_bytes.unsafe_read_uint64_le(out_off + 72)
        let d5 = out_bytes.unsafe_read_uint64_le(out_off + 80)
        let dh5 = out_bytes.unsafe_read_uint64_le(out_off + 88)
        let d6 = out_bytes.unsafe_read_uint64_le(out_off + 96)
        let dh6 = out_bytes.unsafe_read_uint64_le(out_off + 104)
        let d7 = out_bytes.unsafe_read_uint64_le(out_off + 112)
        let dh7 = out_bytes.unsafe_read_uint64_le(out_off + 120)
        let dec_out = FixedArray::make(out_off + 128 + 23, b'\xA5')
        decrypt8_words_simd(
          rk64, nr, d0, dh0, d1, dh1, d2, dh2, d3, dh3, d4, dh4, d5, dh5, d6, dh6,
          d7, dh7, dec_out, out_off,
        )
        let dec_bytes : Bytes = dec_out.unsafe_reinterpret_as_bytes()
        assert_eq(dec_bytes[out_off:out_off + 128].to_owned(), src)
        for j in 0..<out_off {
          assert_eq(dec_out[j], b'\xA5')
        }
        for j in (out_off + 128)..<dec_out.length() {
          assert_eq(dec_out[j], b'\xA5')
        }
        let in_off = 3 + out_off
        let in_buf = FixedArray::make(in_off + 128 + 19, b'\xEE')
        in_buf.blit_from_bytes(in_off, src, 0, 128)
        let in_bytes : Bytes = in_buf.unsafe_reinterpret_as_bytes()
        let xored = FixedArray::make(out_off + 128 + 11, b'\x5A')
        encrypt8_words_simd(
          rk64, nr, l0, h0, l1, h1, l2, h2, l3, h3, l4, h4, l5, h5, l6, h6, l7, h7,
          xored, out_off, in_bytes, in_off, true,
        )
        for k in 0..<128 {
          assert_eq(xored[out_off + k], scalar_enc[k] ^ in_buf[in_off + k])
          assert_eq(in_buf[in_off + k], src[k])
        }
        for j in 0..<out_off {
          assert_eq(xored[j], b'\x5A')
        }
        for j in (out_off + 128)..<xored.length() {
          assert_eq(xored[j], b'\x5A')
        }
      }
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "SIMD batch drivers and private CTR cores respect all bounds and remainders" {
  for klen in [16, 24, 32] {
    let key = wb_bytes(klen, 0xBCD0U + klen.reinterpret_as_uint())
    let c_pub_v = try! Cipher::new(key, simd=true)
    let c_pub_s = try! Cipher::new(key, simd=false)
    let kb = FixedArray::make(klen, b'\x00')
    kb.blit_from_bytes(0, key, 0, klen)
    let rk16 = key_schedule_u16(kb)
    let rk32 = broadcast_rk32(rk16)
    let rk64 = broadcast_rk64(rk16)
    let nr = klen / 4 + 6
    for nblocks in 0..<=25 {
      let src_off = nblocks * 7 % 16
      let dst_off = nblocks * 11 % 19
      let nbytes = nblocks * 16
      let sbuf = FixedArray::make(src_off + nbytes + 32, b'\x11')
      sbuf.blit_from_bytes(
        0,
        wb_bytes(src_off + nbytes + 32, 0x9000U + nblocks.reinterpret_as_uint()),
        0,
        src_off + nbytes + 32,
      )
      let sbytes : Bytes = sbuf.unsafe_reinterpret_as_bytes()
      let dst_e = FixedArray::make(dst_off + nbytes + 37, b'\xA5')
      encrypt_blocks_simd(
        rk32, rk64, nr, sbytes, src_off, dst_e, dst_off, nblocks,
      )
      let dst_eb : Bytes = dst_e.unsafe_reinterpret_as_bytes()
      assert_eq(
        dst_eb[dst_off:dst_off + nbytes].to_owned(),
        try! c_pub_v.encrypt_blocks(sbytes[src_off:src_off + nbytes]),
      )
      for j in 0..<dst_off {
        assert_eq(dst_e[j], b'\xA5')
      }
      for j in (dst_off + nbytes)..<dst_e.length() {
        assert_eq(dst_e[j], b'\xA5')
      }
      let dst_d = FixedArray::make(dst_off + nbytes + 37, b'\xA5')
      decrypt_blocks_simd(
        rk32, rk64, nr, sbytes, src_off, dst_d, dst_off, nblocks,
      )
      let dst_db : Bytes = dst_d.unsafe_reinterpret_as_bytes()
      assert_eq(
        dst_db[dst_off:dst_off + nbytes].to_owned(),
        try! c_pub_s.decrypt_blocks(sbytes[src_off:src_off + nbytes]),
      )
      for j in 0..<dst_off {
        assert_eq(dst_d[j], b'\xA5')
      }
      for j in (dst_off + nbytes)..<dst_d.length() {
        assert_eq(dst_d[j], b'\xA5')
      }
    }
    let ivb = wb_bytes(16 + 7, 0xABCDU)
    let iv = ivb[7:23]
    for empty_core in [0, 1] {
      let out_guard = FixedArray::make(48, b'\xA5')
      if empty_core == 0 {
        ctr_xor_scalar_core(rk32, nr, iv, b"", out_guard)
      } else {
        ctr_xor_simd_core(rk64, nr, iv, b"", out_guard)
      }
      for j in 0..<out_guard.length() {
        assert_eq(out_guard[j], b'\xA5')
      }
    }
    for n in [1, 15, 16, 17, 31, 32, 33, 127, 128, 129, 255, 256] {
      let msg = wb_bytes(n + 9, n.reinterpret_as_uint())
      let view = msg[9:n + 9]
      for core_sel in [0, 1] {
        let out_guard = FixedArray::make(n + 29, b'\xA5')
        if core_sel == 0 {
          ctr_xor_scalar_core(rk32, nr, iv, view, out_guard)
        } else {
          ctr_xor_simd_core(rk64, nr, iv, view, out_guard)
        }
        let ob : Bytes = out_guard.unsafe_reinterpret_as_bytes()
        assert_eq(ob[0:n].to_owned(), try! c_pub_v.ctr_xor(iv, view))
        for j in n..<out_guard.length() {
          assert_eq(out_guard[j], b'\xA5')
        }
      }
    }
  }
}
