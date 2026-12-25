///|
/// Decodes one lowercase hex character code into `0..15` for whitebox oracles.
fn wb_hex_digit(c : UInt16) -> Int32 {
  let v = c.to_int()
  if v >= 97 {
    v - 87
  } else {
    v - 48
  }
}

///|
/// Decodes an even-length lowercase hex string into fresh `Bytes` for whitebox tests.
fn wb_unhex(s : String) -> Bytes {
  let n = s.length() / 2
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    let v = (wb_hex_digit(s[i * 2]) << 4) | wb_hex_digit(s[i * 2 + 1])
    out.unsafe_set(i, v.to_byte())
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Deterministic message bytes `((i * 29 + 7 + (i % 5) * 3) & 0xFF)` matching Python `hashlib.sha256` table.
fn wb_sha_msg(n : Int32) -> Bytes {
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    out.unsafe_set(i, ((i * 29 + 7 + i % 5 * 3) & 0xFF).to_byte())
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Deterministic byte pattern for arbitrary seed (whitebox salt/scratch inputs).
fn wb_bytes(n : Int32, seed : Int32) -> Bytes {
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    out.unsafe_set(i, ((i * 53 + seed * 29 + i % 13 * 5) & 0xFF).to_byte())
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Python `hashlib.sha256` `(input_len, digest_hex)` pairs for `wb_sha_msg(input_len)`.
let wb_sha256_expected : Array[(Int32, String)] = [
  (0, "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"),
  (1, "ca358758f6d27e6cf45272937977a748fd88391db679ceda7dc7bf1f005ee879"),
  (2, "56f90335a09a3444a55bd9fcf60f31e556b52754c8b60c73afc1c823c397e60b"),
  (3, "76df4b9337f06371039940aa4831c53a24a8388d4b45cbc40344a7964fcd9dae"),
  (31, "150dee9b4ae48a341e5f1b24996f43ab4dd86cd82bbee1a14aac7d8aaf6810d4"),
  (32, "595599b838740c8793edb0dfa56d31f4f70fc41a342a8177e1eac02bd9c72076"),
  (55, "a0686d9cff59679b806bdb154ed73aa0c75740eea223ea2cc5ecf7ff534c6f87"),
  (56, "49fd0cdfba1265c8bd75ff696b7f9935cbf4e713304caf0bc98ba7aef2a2c4bf"),
  (57, "611f976501927d401b38827a2ff99cde39f8d244ca8132c0f0150364588b7332"),
  (63, "d63fd8202a4e3b22ba3eed151df8931a6c3661a1569e38aa2c06c3b5c6836d39"),
  (64, "279088c3906ba771308c79a4d4b4b0ee120e3cce8eeef4562ff6c64c2f46b439"),
  (65, "c5461da15cc288c6589fea75898e86f97d03fc289fadc65f373e91bc96c25f82"),
  (119, "bdcdb253f68557e65df994c7d3d0c84c894d3d7580a423966dd01ce4edb20919"),
  (120, "5a128cf4a999d54fa6455403853a1e8ab02568b43eee82e9566cd23a667fc4df"),
  (127, "26fabd6a58f89d48c581a08cc9378979d74d65af0c9d26708ea5ad79b1328010"),
  (128, "d28dc758537bb0a33f5219e62e75189ca7e55dac8246941ce27b2b09948fc47c"),
  (129, "cbcab48f671f84ac1dcd6d8ecf5a4e8847ce1478036dd84701b02806f60ab4c1"),
  (255, "f162471798a7736fa1208ee42b1eae0b1b4f83f9ad5b49e70ada0d57e89bbfd8"),
  (256, "27cf4c0035b3ca6e5f4d17b08ecb2c07bbf9fe3a7cd42986aa1ab9df1fe21a22"),
  (257, "0b66a888f74c12c1a319df5407a23355e684ab80952fad081f47cefea7cac3fb"),
  (1000, "fe9642ee7cc3da4a12924615c6b57aa332e5ab1b92bbc3c63fe36a85ed3da731"),
]

///|
test "whitebox sha256_sum_into matches Python hashlib.sha256 aligned and unaligned" {
  assert_eq(sha256_k.length(), 64)
  assert_eq(sha256_iv.length(), 8)
  for row in wb_sha256_expected {
    let (n, hex) = row
    let want = wb_unhex(hex)
    let msg = wb_sha_msg(n)
    let out = FixedArray::make(32, b'\x00')
    sha256_sum_into(msg, out)
    let got : Bytes = out.unsafe_reinterpret_as_bytes()
    assert_eq(got, want)
    for off in [0, 1, 3, 7, 15] {
      let backing_arr = FixedArray::make(n + off + 11, b'\xA5')
      backing_arr.blit_from_bytes(off, msg, 0, n)
      let backing : Bytes = backing_arr.unsafe_reinterpret_as_bytes()
      let view = backing[off:off + n]
      let out2 = FixedArray::make(40, b'\x00')
      sha256_sum_into(view, out2)
      let got2_bytes : Bytes = out2.unsafe_reinterpret_as_bytes()
      assert_eq(got2_bytes[:32].to_owned(), want)
      assert_eq(got2_bytes[32:40].to_owned(), wb_unhex("0000000000000000"))
    }
  }
}

///|
test "whitebox sha256_compress_block_s preserves w[0..16] and supports in-place chaining" {
  let w = FixedArray::make(64, 0xDEADBEEFU)
  for t in 0..<16 {
    w.unsafe_set(t, 0U)
  }
  w.unsafe_set(0, 0x80000000U)
  let iv_copy = FixedArray::make(8, 0U)
  for i in 0..<8 {
    iv_copy.unsafe_set(i, sha256_iv.unsafe_get(i))
  }
  let out = FixedArray::make(8, 0U)
  sha256_compress_block_s(iv_copy, w, out)
  assert_eq(out.unsafe_get(0), 0xE3B0C442U)
  assert_eq(out.unsafe_get(1), 0x98FC1C14U)
  assert_eq(out.unsafe_get(7), 0x7852B855U)
  assert_eq(w.unsafe_get(0), 0x80000000U)
  for t in 1..<16 {
    assert_eq(w.unsafe_get(t), 0U)
  }
  let st = FixedArray::make(8, 0U)
  for i in 0..<8 {
    st.unsafe_set(i, sha256_iv.unsafe_get(i))
  }
  let w2 = FixedArray::make(64, 0x12345678U)
  for t in 0..<16 {
    w2.unsafe_set(t, 0U)
  }
  w2.unsafe_set(0, 0x80000000U)
  sha256_compress_block_s(st, w2, st)
  for i in 0..<8 {
    assert_eq(st.unsafe_get(i), out.unsafe_get(i))
  }
  assert_eq(w2.unsafe_get(0), 0x80000000U)
  assert_eq(w2.unsafe_get(8), 0U)
}

///|
test "whitebox fill_u1_block independent SHA-256 padding layout invariants" {
  let salt_lengths = [
    0, 1, 3, 51, 52, 55, 56, 63, 64, 115, 116, 119, 120, 130, 200,
  ]
  let block_num = 0x01020304U
  for salt_len in salt_lengths {
    let salt = wb_bytes(salt_len, 7)
    let u1_nblocks = (salt_len + 76) / 64
    assert_true(u1_nblocks >= 1)
    assert_true(u1_nblocks * 64 >= salt_len + 4 + 9)
    assert_true(u1_nblocks * 64 < salt_len + 4 + 9 + 64)
    let total_bits = (salt_len.to_int64() + 68L).reinterpret_as_uint64() * 8UL
    let padded = FixedArray::make(u1_nblocks * 64, b'\xFF')
    for b in 0..<u1_nblocks {
      fill_u1_block(
        padded,
        b * 64,
        b * 64,
        salt,
        salt_len,
        block_num,
        total_bits,
        b == u1_nblocks - 1,
      )
    }
    for i in 0..<salt_len {
      assert_eq(padded.unsafe_get(i), salt.unsafe_get(i))
    }
    assert_eq(padded.unsafe_get(salt_len), b'\x01')
    assert_eq(padded.unsafe_get(salt_len + 1), b'\x02')
    assert_eq(padded.unsafe_get(salt_len + 2), b'\x03')
    assert_eq(padded.unsafe_get(salt_len + 3), b'\x04')
    assert_eq(padded.unsafe_get(salt_len + 4), b'\x80')
    for p in (salt_len + 5)..<(u1_nblocks * 64 - 8) {
      assert_eq(padded.unsafe_get(p), b'\x00')
    }
    let hi = read_be_u32(padded, u1_nblocks * 64 - 8).to_uint64()
    let lo = read_be_u32(padded, u1_nblocks * 64 - 4).to_uint64()
    assert_eq((hi << 32) | lo, total_bits)
  }
}

///|
test "whitebox write_words_be_partial exact byte prefix and canary preservation" {
  let expected_bytes = FixedArray::make(32, b'\x00')
  for b in 0..<32 {
    expected_bytes.unsafe_set(b, (b + 1).to_byte())
  }
  let words = FixedArray::make(8, 0U)
  for j in 0..<8 {
    words.unsafe_set(j, read_be_u32(expected_bytes, j * 4))
  }
  for take in 1..<=32 {
    let out = FixedArray::make(take + 10, b'\xEE')
    write_words_be_partial(out, 3, take, words)
    for i in 0..<3 {
      assert_eq(out.unsafe_get(i), b'\xEE')
    }
    for i in 0..<take {
      assert_eq(out.unsafe_get(3 + i), expected_bytes.unsafe_get(i))
    }
    for i in (3 + take)..<out.length() {
      assert_eq(out.unsafe_get(i), b'\xEE')
    }
  }
}

///|
/// Fills `lane` of a 4-lane `V128` array (`dst` length 8) from scalar `src` (`src` length `>= 8`).
#cfg(any(target="native", target="wasm"))
#inline
fn wb_set_lane8(
  dst : FixedArray[V128],
  lane : Int32,
  src : FixedArray[UInt32],
) -> Unit {
  for j in 0..<8 {
    let cur = dst.unsafe_get(j)
    dst.unsafe_set(j, @simd.i32x4_replace_lane(cur, src.unsafe_get(j), lane))
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "whitebox sha256_k_vec splats match scalar sha256_k on all four lanes" {
  assert_eq(sha256_k_vec.length(), 64)
  for t in 0..<64 {
    let kv = sha256_k_vec.unsafe_get(t)
    let want = sha256_k.unsafe_get(t)
    for l in 0..<4 {
      assert_eq(@simd.i32x4_extract_lane(kv, l), want)
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "whitebox sha256_compress_block4 random non-initial states match per-lane scalar" {
  let mut st = 0x9E3779B9U
  for trial in 0..<24 {
    let base_words : Array[FixedArray[UInt32]] = []
    let msg_words : Array[FixedArray[UInt32]] = []
    for l in 0..<4 {
      let bs = FixedArray::make(8, 0U)
      let ms = FixedArray::make(16, 0U)
      for j in 0..<8 {
        st = st * 1664525U + 1013904223U
        bs.unsafe_set(j, st ^ (trial.reinterpret_as_uint() * 0x01010101U))
      }
      for j in 0..<16 {
        st = st * 1664525U + 1013904223U
        ms.unsafe_set(j, st + l.reinterpret_as_uint())
      }
      base_words.push(bs)
      msg_words.push(ms)
    }
    let base_v = FixedArray::make(8, @simd.i32x4_splat(0U))
    for l in 0..<4 {
      wb_set_lane8(base_v, l, base_words[l])
    }
    let w = FixedArray::make(64, @simd.i32x4_splat(0xDEADBEEFU))
    for t in 0..<16 {
      let v0 = msg_words[0].unsafe_get(t)
      let v1 = msg_words[1].unsafe_get(t)
      let v2 = msg_words[2].unsafe_get(t)
      let v3 = msg_words[3].unsafe_get(t)
      w.unsafe_set(t, vec4(v0, v1, v2, v3))
    }
    let out_v = FixedArray::make(8, @simd.i32x4_splat(0U))
    sha256_compress_block4(base_v, w, out_v)
    for l in 0..<4 {
      let bs = base_words[l]
      let ws = FixedArray::make(64, 0x55555555U)
      for t in 0..<16 {
        ws.unsafe_set(t, msg_words[l].unsafe_get(t))
      }
      let os = FixedArray::make(8, 0U)
      sha256_compress_block_s(bs, ws, os)
      for j in 0..<8 {
        assert_eq(
          @simd.i32x4_extract_lane(out_v.unsafe_get(j), l),
          os.unsafe_get(j),
        )
      }
    }
    // In-place chaining `base == out` matches separate output.
    let in_place = FixedArray::make(8, @simd.i32x4_splat(0U))
    for j in 0..<8 {
      in_place.unsafe_set(j, base_v.unsafe_get(j))
    }
    let w2 = FixedArray::make(64, @simd.i32x4_splat(0x11111111U))
    for t in 0..<16 {
      w2.unsafe_set(t, w.unsafe_get(t))
    }
    sha256_compress_block4(in_place, w2, in_place)
    for j in 0..<8 {
      assert_eq(in_place.unsafe_get(j), out_v.unsafe_get(j))
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "whitebox derive_simd_groups lane packing, partial byte counts, and canaries" {
  for salt_len in [0, 1, 16, 51, 52, 56, 120, 130] {
    let salt = wb_bytes(salt_len, 11)
    let pw = wb_bytes(salt_len * 3 % 100, 19)
    let base = make_hmac_base(pw, salt_len)
    for iter in [1, 2, 5] {
      let ref_arr = FixedArray::make(384, b'\x00')
      // Reference 12 full blocks (4 groups * 4 blocks * 32 bytes = 384 bytes).
      derive_range_scalar(base, salt, iter, 0, 12, ref_arr, 384)
      let ref_bytes : Bytes = ref_arr.unsafe_reinterpret_as_bytes()
      for
        key_len in [1, 31, 32, 33, 127, 128, 129, 130, 255, 256, 257, 383, 384] {
        let out = FixedArray::make(512, b'\xEE')
        derive_simd_groups(base, salt, iter, 3, out, key_len)
        let out_bytes : Bytes = out.unsafe_reinterpret_as_bytes()
        let written = if key_len < 384 { key_len } else { 384 }
        assert_eq(
          out_bytes[:written].to_owned(),
          ref_bytes[:written].to_owned(),
        )
        for i in written..<512 {
          assert_eq(out.unsafe_get(i), b'\xEE')
        }
      }
    }
  }
}
