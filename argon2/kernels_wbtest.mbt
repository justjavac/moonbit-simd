///|
/// Decodes an even-length hex string to `Bytes` for whitebox kernel tests.
fn wb_unhex(s : String) -> Bytes {
  let n = s.length() / 2
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    let hi = s[i * 2].to_int()
    let lo = s[i * 2 + 1].to_int()
    let hv = if hi >= 97 { hi - 87 } else { hi - 48 }
    let lv = if lo >= 97 { lo - 87 } else { lo - 48 }
    out.unsafe_set(i, ((hv << 4) | lv).to_byte())
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Serializes `words` as 64-bit little-endian bytes and returns BLAKE2b-512 hex.
fn wb_words_blake2b_hex(words : FixedArray[UInt64], count : Int32) -> Bytes {
  let bytes = FixedArray::make(count * 8, b'\x00')
  for i in 0..<count {
    store_u64_le_fixed(bytes, i * 8, words.unsafe_get(i))
  }
  let st = blake2b_new(64)
  blake2b_write_fixed(st, bytes, 0, count * 8)
  let out = FixedArray::make(64, b'\x00')
  blake2b_final(st, out, 0)
  out.unsafe_reinterpret_as_bytes()
}

///|
test "BLAKE2b streaming matches Python hashlib digests across chunk splits" {
  assert_eq(
    {
      let st = blake2b_new(64)
      blake2b_write_view(st, b""[:])
      let out = FixedArray::make(64, b'\x00')
      blake2b_final(st, out, 0)
      out.unsafe_reinterpret_as_bytes()
    },
    wb_unhex(
      "786a02f742015903c6c6fd852552d272912f4740e15847618a86e217f71f5419d25e1031afee585313896444934eb04b903a685b1448b755d56f701afe9be2ce",
    ),
  )
  // Exact 128-byte block boundaries and multi-block inputs via chunk splits.
  let full = FixedArray::make(300, b'\x00')
  for i in 0..<300 {
    full.unsafe_set(i, ((i * 31 + 17) & 255).to_byte())
  }
  let full_bytes : Bytes = full.unsafe_reinterpret_as_bytes()
  let st64 = blake2b_new(64)
  blake2b_write_view(st64, full_bytes[0:128])
  blake2b_write_view(st64, b""[:])
  blake2b_write_view(st64, full_bytes[128:256])
  blake2b_write_view(st64, full_bytes[256:300])
  let o64 = FixedArray::make(64, b'\x00')
  blake2b_final(st64, o64, 0)
  assert_eq(
    o64.unsafe_reinterpret_as_bytes(),
    wb_unhex(
      "7901ca59e7846123007aa642b88780c62ac61738976619af951aa8af3d51578e158644e938a36199861d79d467de88d67c9c608c35cadc434c1819cd8da92c81",
    ),
  )
  // Variable digest length 20 uses BLAKE2b parameter block digest_length=20.
  let st20 = blake2b_new(20)
  blake2b_write_fixed(st20, full, 0, 300)
  let o20 = FixedArray::make(20, b'\x00')
  blake2b_final(st20, o20, 0)
  assert_eq(
    o20.unsafe_reinterpret_as_bytes(),
    wb_unhex("067b2bb5a9ab5ede1dc92a5f2fd905b88bf342e5"),
  )
  // Exact 128-byte input stays buffered until final (counter = 128 on last block).
  let st128 = blake2b_new(32)
  let one28 = FixedArray::make(128, b'\x00')
  for i in 0..<128 {
    one28.unsafe_set(i, ((i * 13 + 1) & 255).to_byte())
  }
  blake2b_write_fixed(st128, one28, 0, 128)
  assert_eq(st128.buflen, 128)
  let o128 = FixedArray::make(32, b'\x00')
  blake2b_final(st128, o128, 0)
  assert_eq(
    o128.unsafe_reinterpret_as_bytes(),
    wb_unhex("5793c37b09d82cee2c686f7e0a062129a42234f3085d00741b7e381d05a31425"),
  )
  let st_ref = blake2b_new(32)
  blake2b_write_view(st_ref, b"abc"[:])
  let o32 = FixedArray::make(32, b'\x00')
  blake2b_final(st_ref, o32, 0)
  assert_eq(
    o32.unsafe_reinterpret_as_bytes(),
    wb_unhex("bddd813c634239723171ef3fee98579b94964e3bb1cb3e427262c8c068d52319"),
  )
}

///|
test "blake2b_long H-prime matches oracle at 64/65 and chaining boundaries" {
  let input = FixedArray::make(72, b'\x00')
  for i in 0..<72 {
    input.unsafe_set(i, ((i * 13 + 5) & 255).to_byte())
  }
  let vbuf1 = FixedArray::make(64, b'\x00')
  let vbuf2 = FixedArray::make(64, b'\x00')
  let cases : Array[(Int32, String)] = [
    (4, "44bf6279"),
    (32, "f6008427b72b1c79fa54b12d629f6b3d3d2afea2125598340d20b42a1813c4eb"),
    (
      64, "c72608cb707cf79f712ab030293ca23f598a8a43641ca18aa77d2c6895e975e1f92b8b52ec6ccddf76c5d4f1d0bf103a6ae943a5148a03e1a60f7f51eb02a400",
    ),
    (
      65, "bd073e3520a3e803c9e33e72527060b8b22628d7df5990a96415c21d5cd790ab1914d676d2da7e6c6764435d25320c8a52f5f2219ed732afaa36cf5cb4caa40a28",
    ),
    (
      96, "2e8c14c9497cb6ba238629c9c9b47ab28b0653eac5d51dcd542ff71f5352d5140d3e54301d3d4aeac1fda7e3ddd180522d49bed3d1f09a3c6c8c3ed48bb7affb4250b387b7df73822fc0aaaed5645f921032165bcb88d71e5a615abaaf872ec1",
    ),
    (
      97, "147e19560e2756d50877cf35871b118e15168b16d42aa6176c37ec935d3d14c0c45694f285dd2a56a2e1fcc9b73b84973a344f2c06756b64b2c18812f9b6db5757b7b8b78416cb713499572ec1a9f7899e236cf39279f8bd8e08fd7dbde85d62cd",
    ),
    (
      128, "e3bd6529149725a00982b7a4789ed7b08c4959532c89d6c7df712290b7e556740b29dd5750984feebd16fb3e284459310b5ef6cbb2583c22dc7dbf6c5b127c6a848b71a427b80c8d86f002d9c1799094b54ac6dc864aae1b5d7dca1a9b105e682071a20116fae25641a1e161b39fd152eaf091e9e7ccf32d2fbcbfed0e47b686",
    ),
  ]
  for pair in cases {
    let (n, hex_want) = pair
    let out = FixedArray::make(n, b'\x00')
    blake2b_long(input, 0, 72, out, 0, n, vbuf1, vbuf2)
    assert_eq(out.unsafe_reinterpret_as_bytes(), wb_unhex(hex_want))
  }
  // 1024-byte H' output checked via BLAKE2b-256 digest of all 1024 bytes.
  let big = FixedArray::make(1024, b'\x00')
  blake2b_long(input, 0, 72, big, 0, 1024, vbuf1, vbuf2)
  let st = blake2b_new(32)
  blake2b_write_fixed(st, big, 0, 1024)
  let d = FixedArray::make(32, b'\x00')
  blake2b_final(st, d, 0)
  assert_eq(
    d.unsafe_reinterpret_as_bytes(),
    wb_unhex("e4058e13f9c4e379354c42744f204c4a9df352e9a8ff1dce0ed1d80c8fee0750"),
  )
}

///|
test "scalar compress matches Python ref.c block oracle including with_xor" {
  let prev = FixedArray::make(128, 0UL)
  let rf = FixedArray::make(128, 0UL)
  let nxt = FixedArray::make(128, 0UL)
  for i in 0..<128 {
    prev.unsafe_set(
      i,
      i.to_uint64() * 0x9E3779B97F4A7C15UL + 0x123456789ABCDEF0UL,
    )
    rf.unsafe_set(
      i,
      (i.to_uint64() * 0xBF58476D1CE4E5B9UL) ^ 0xFEDCBA9876543210UL,
    )
    nxt.unsafe_set(
      i,
      i.to_uint64() * 0x94D049BB133111EBUL + 0x5555555555555555UL,
    )
  }
  for with_xor in [false, true] {
    let mem = FixedArray::make(384, 0UL)
    for i in 0..<128 {
      mem.unsafe_set(i, prev.unsafe_get(i))
      mem.unsafe_set(128 + i, rf.unsafe_get(i))
      mem.unsafe_set(256 + i, nxt.unsafe_get(i))
    }
    let work = FixedArray::make(256, 0UL)
    compress_scalar(mem, 0, 128, 256, with_xor, work)
    // All non-target blocks unchanged (canary invariant).
    for i in 0..<128 {
      assert_eq(mem.unsafe_get(i), prev.unsafe_get(i))
      assert_eq(mem.unsafe_get(128 + i), rf.unsafe_get(i))
    }
    let target_words = FixedArray::make(128, 0UL)
    for i in 0..<128 {
      target_words.unsafe_set(i, mem.unsafe_get(256 + i))
    }
    let digest = wb_words_blake2b_hex(target_words, 128)
    let want = if with_xor {
      "650de90e015f90182d856b3637f7cac54adad5665c5f745b84d9613a7bc50452b1b86a9528c8b6f97dc188000d988f3d8681d3380e38058cc25369da6feb0741"
    } else {
      "87fc6e93c41aa14b1a913a6219e6ee54e158138936506a259062d2d210ceba37b1651e557f550d38e4b6f2d7a82b7a5e20dd786d08a358d58a889516353d74e1"
    }
    assert_eq(digest, wb_unhex(want))
  }
}

///|
test "index_alpha_ref stays inside lane and honors window boundaries" {
  let j_values : Array[UInt64] = [
    0UL, 1UL, 0x7FFFFFFFUL, 0x80000000UL, 0xFFFFFFFFUL, 0x12345678UL,
  ]
  for lane_length in [8, 12, 16, 32, 64] {
    let segment_length = lane_length / 4
    for pass in 0..<3 {
      for slice in 0..<4 {
        let start_i = if pass == 0 && slice == 0 { 2 } else { 0 }
        for i in start_i..<segment_length {
          for same_lane in [false, true] {
            // Skip unreachable lane-reference combinations that cannot occur.
            if pass == 0 && slice == 0 && !same_lane {
              continue
            }
            for j in j_values {
              let pseudo = (j << 32) | (j & 0xFFFFFFFFUL)
              let idx = index_alpha_ref(
                pass, slice, i, pseudo, same_lane, lane_length, segment_length,
              )
              assert_true(idx >= 0 && idx < lane_length)
              // In pass 0, reference must already be written in target lane or
              // in a prior slice of another lane.
              if pass == 0 && same_lane {
                let window_limit = slice * segment_length + i
                assert_true(idx < window_limit)
              }
            }
          }
        }
      }
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "V128 compress_simd matches scalar compress_scalar on random blocks and aliasing" {
  let nblocks = 20
  let mem_u = FixedArray::make(nblocks * 128, 0UL)
  let mem_v = FixedArray::make(nblocks * 64, @simd.i64x2_splat(0UL))
  let mut seed = 0x9E3779B97F4A7C15UL
  for i in 0..<mem_u.length() {
    seed = seed ^ (seed << 13)
    seed = seed ^ (seed >> 7)
    seed = seed ^ (seed << 17)
    let w = if i % 17 == 0 {
      0xFFFFFFFFFFFFFFFFUL
    } else if i % 19 == 0 {
      0xFFFFFFFFUL
    } else if i % 23 == 0 {
      0x100000000UL
    } else {
      seed
    }
    mem_u.unsafe_set(i, w)
  }
  for k in 0..<(nblocks * 64) {
    mem_v.unsafe_set(
      k,
      pair_u64_v(mem_u.unsafe_get(2 * k), mem_u.unsafe_get(2 * k + 1)),
    )
  }
  let work_u = FixedArray::make(256, 0UL)
  let work_v = FixedArray::make(128, @simd.i64x2_splat(0UL))
  let triples : Array[(Int32, Int32, Int32, Bool)] = [
    (0, 5, 9, false),
    (1, 6, 9, true),
    (2, 8, 8, false),
    (3, 10, 10, false),
    (4, 11, 3, true),
    (7, 0, 7, false),
    (15, 2, 16, true),
    (19, 18, 17, false),
  ]
  for t in triples {
    let (p, r, d, wx) = t
    compress_scalar(mem_u, p * 128, r * 128, d * 128, wx, work_u)
    compress_simd(mem_v, p * 64, r * 64, d * 64, wx, work_v)
    for w in 0..<(nblocks * 128) {
      let vv = mem_v.unsafe_get(w >> 1)
      let got = if (w & 1) == 0 {
        @simd.i64x2_extract_lane(vv, 0)
      } else {
        @simd.i64x2_extract_lane(vv, 1)
      }
      assert_eq(mem_u.unsafe_get(w), got)
    }
  }
  // permute16_simd preserves slots outside its 8-vector window and matches scalar.
  let s_words = FixedArray::make(256, 0UL)
  let s_vecs = FixedArray::make(128, @simd.i64x2_splat(0UL))
  for i in 0..<256 {
    s_words.unsafe_set(i, mem_u.unsafe_get(i) ^ 0x5555AAAA5555AAAAUL)
  }
  for k in 0..<128 {
    s_vecs.unsafe_set(
      k,
      pair_u64_v(s_words.unsafe_get(2 * k), s_words.unsafe_get(2 * k + 1)),
    )
  }
  for r in 0..<8 {
    scalar_perm_row(s_words, r * 16)
    permute16_simd(s_vecs, r * 8, 1)
  }
  for c in 0..<8 {
    scalar_perm_col(s_words, c)
    permute16_simd(s_vecs, c, 8)
  }
  for w in 0..<256 {
    let vv = s_vecs.unsafe_get(w >> 1)
    let got = if (w & 1) == 0 {
      @simd.i64x2_extract_lane(vv, 0)
    } else {
      @simd.i64x2_extract_lane(vv, 1)
    }
    assert_eq(s_words.unsafe_get(w), got)
  }
}
