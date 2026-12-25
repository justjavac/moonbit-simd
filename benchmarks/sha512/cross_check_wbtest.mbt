// Differential correctness tests of justjavac/sha512 against
// moonbitstack/mooncrypt/hash/sha2 with explicit `kind = @mc_sha2.Sha512` on all
// four backends (native, wasm, wasm-gc, js). Public API only.

///|
/// Deterministic LCG bytes with fixed 32-bit arithmetic (overflow-safe on all backends).
fn cc_lcg_bytes(n : Int32, seed : UInt64) -> Bytes {
  let arr = FixedArray::make(n, b'\x00')
  let mut st = seed & 0xFFFFFFFFUL
  for i in 0..<n {
    st = (st * 1664525UL + 1013904223UL) & 0xFFFFFFFFUL
    arr[i] = (st >> 24).to_byte()
  }
  arr.unsafe_reinterpret_as_bytes()
}

///|
/// Decodes one lowercase hex digit `c` into `0..15` for hashlib hex vectors.
fn mc_hex_val(c : Char) -> Int32 {
  match c {
    '0'..<='9' => c.to_int() - '0'.to_int()
    'a'..<='f' => c.to_int() - 'a'.to_int() + 10
    _ => abort("bad hex")
  }
}

///|
/// Decodes a 128-char SHA-512 hex digest into 64-byte `Bytes`.
fn mc_hex_to_bytes(s : String) -> Bytes {
  let arr = FixedArray::make(64, b'\x00')
  let chars = s.to_array()
  for i in 0..<64 {
    arr[i] = ((mc_hex_val(chars[2 * i]) << 4) | mc_hex_val(chars[2 * i + 1])).to_byte()
  }
  arr.unsafe_reinterpret_as_bytes()
}

///|
test "mooncrypt Sha512 one-shot and streaming cross-check across 320 varied cases" {
  let boundary_lens = [
    0, 1, 2, 3, 7, 15, 16, 31, 32, 55, 63, 64, 65, 110, 111, 112, 113, 126, 127,
    128, 129, 191, 192, 223, 224, 225, 255, 256, 257, 511, 512,
  ]
  let large_lens = [
    1023, 1024, 1025, 2047, 2048, 4095, 4096, 4097, 8191, 8192, 10000, 16384, 32768,
    65535, 65536, 65537, 70000, 131072, 131073, 200000,
  ]
  let stream_chunks = [1, 3, 7, 31, 63, 64, 111, 112, 127, 128, 129, 255, 1024]
  for idx in 0..<320 {
    let len = if idx < 64 {
      boundary_lens[idx % boundary_lens.length()] +
      idx / boundary_lens.length() * 0
    } else if idx < 300 {
      (idx * 137 + 29) % 601
    } else {
      large_lens[idx - 300]
    }
    let off = idx % 16
    let backing = cc_lcg_bytes(
      off + len + 32,
      idx.to_uint64() * 2654435761UL + 12345UL,
    )
    let view = backing[off:off + len]
    assert_eq(view.length(), len)
    assert_eq(view.start_offset(), off)
    let mc_one = @mc_sha2.hash(view, kind=@mc_sha2.Sha512)
    assert_eq(mc_one.length(), 64)
    assert_eq(@sha512.hash(view, simd=true), mc_one)
    assert_eq(@sha512.hash(view, simd=false), mc_one)

    let mut cs = stream_chunks[idx % stream_chunks.length()]
    if len > 2048 && cs < 64 {
      cs = 128
    }
    for simd in [true, false] {
      if len > 2048 && simd {
        continue
      }
      let hs = @sha512.Hasher::new(simd~)
      let hm = @mc_sha2.Hasher::new(kind=@mc_sha2.Sha512)
      let mut pos = 0
      let mut step = 0
      while pos < len {
        if step % 5 == 0 {
          let empty_v = backing[off + pos:off + pos]
          hs.write(empty_v)
          hm.write(empty_v)
        }
        let left = len - pos
        // Deterministic pseudo-random jitter on some iterations, fixed cs on others.
        let want = if step % 3 == 1 {
          cs + (step * 13 + idx) % 17 - 8
        } else {
          cs
        }
        let want_pos = if want < 1 { 1 } else { want }
        let take = if want_pos < left { want_pos } else { left }
        let slice = backing[off + pos:off + pos + take]
        hs.write(slice)
        hm.write(slice)
        if step % 11 == 5 {
          let mid_s = hs.digest()
          let mid_m = hm.finish()
          assert_eq(mid_s, mid_m)
          // mooncrypt finish() must be non-consuming too.
          assert_eq(hm.finish(), hm.finish())
          assert_eq(hs.digest(), mid_s)
        }
        pos += take
        step += 1
      }
      assert_eq(hs.digest(), mc_one)
      assert_eq(hm.finish(), mc_one)
      assert_eq(hm.finish(), hm.finish())
      // Reset both and verify reuse equality on a fresh short write.
      hs.reset()
      hm.reset()
      let rlen = if len < 100 { len } else { 100 }
      let tail_reset = backing[off:off + rlen]
      hs.write(tail_reset)
      hm.write(tail_reset)
      assert_eq(hs.digest(), hm.finish())
      assert_eq(hs.digest(), @sha512.hash(tail_reset, simd~))
    }
  }
}

///|
test "mooncrypt Sha512 explicit kind and reset semantics match ours" {
  let msg = cc_lcg_bytes(4097, 424242UL)
  let hm = @mc_sha2.Hasher::new(kind=@mc_sha2.Sha512)
  hm.write(msg[:])
  let h_ours = @sha512.Hasher::new()
  h_ours.write(msg[:])
  assert_eq(@mc_sha2.hash(msg[:], kind=@mc_sha2.Sha512), h_ours.digest())
  assert_eq(hm.finish(), h_ours.digest())
  assert_eq(hm.finish(), h_ours.digest())
  hm.reset()
  h_ours.reset()
  assert_eq(hm.finish(), h_ours.digest())
  assert_eq(hm.finish().length(), 64)
}

///|
test "mooncrypt Sha512 and own outputs both equal 10 Python hashlib.sha512 vectors" {
  let rows : Array[(Bytes, String)] = [
    (
      b"", "cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e",
    ),
    (
      b"\x61\x62\x63", "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f",
    ),
    (
      b"\x61\x62\x63\x64\x62\x63\x64\x65\x63\x64\x65\x66\x64\x65\x66\x67\x65\x66\x67\x68\x66\x67\x68\x69\x67\x68\x69\x6a\x68\x69\x6a\x6b\x69\x6a\x6b\x6c\x6a\x6b\x6c\x6d\x6b\x6c\x6d\x6e\x6c\x6d\x6e\x6f\x6d\x6e\x6f\x70\x6e\x6f\x70\x71",
      "204a8fc6dda82f0a0ced7beb8e08a41657c16ef468b228a8279be331a703c33596fd15c13b1b07f9aa1d3bea57789ca031ad85c7a71dd70354ec631238ca3445",
    ),
    (
      cc_lcg_bytes(111, 1001UL),
      "6bfba55a1ad14582934b3089d703f0510b29449df2e6c5ea2888df343bc65440e0eb9e02dba285cd7bdafdb11b7801e524f1690637076020414a934ea7dfa97b",
    ),
    (
      cc_lcg_bytes(112, 1002UL),
      "08c94029d1c6c4ca5b6df533c08ea65d8f5f924f79803dd9423488e963fddc530965d36f61dd10a6547ae0ff52fea3e33d72fa6e548a2d72ef89adb799726b2e",
    ),
    (
      cc_lcg_bytes(127, 1003UL),
      "49cebb6d444b4674a7ae4deded5b58753366ca03a0c6670bb8e26ebbdfa024243c069b38331336240982dae7563bdc8ef2b3b62180f16e3467947f13e86b2fc4",
    ),
    (
      cc_lcg_bytes(128, 1004UL),
      "05e39465703fd1704f0f40e73f6913647a4073f1da38e1073b8b5924842ff24cb11b9738bc7e433580056c05e374fb63b19cb1fe89d73c3ba47f4800f9dc5f72",
    ),
    (
      cc_lcg_bytes(224, 1005UL),
      "488d85359e5e3d1d0f678bc9fded759775b6ad3f7c262591766831e6d78a84e2c798fc5692805553e9c819409735bbc1205b93698bfc083a1f237eae5068a97a",
    ),
    (
      cc_lcg_bytes(1024, 1006UL),
      "234a302dbeaab4a37387423765e2d4104f5fce048869e71f24fcf060ed6444387d869fd2dd8597ead58b34cd46c4e9c7ca928764c416cec31f177012366502be",
    ),
    (
      cc_lcg_bytes(4097, 1007UL),
      "d970570ff2879f9365ab8385d923462bfd65a8e6fa2b2110e172b0150fa2fe17f9a23714674a3a29f3157780eac58af639eaf90e24f953d435d06cd2f5036412",
    ),
  ]
  for (msg, hex) in rows {
    let expected = mc_hex_to_bytes(hex)
    assert_eq(@mc_sha2.hash(msg[:], kind=@mc_sha2.Sha512), expected)
    assert_eq(@sha512.hash(msg[:], simd=true), expected)
    assert_eq(@sha512.hash(msg[:], simd=false), expected)
    let hm = @mc_sha2.Hasher::new(kind=@mc_sha2.Sha512)
    let n = msg.length()
    let mut pos = 0
    while pos < n {
      let left = n - pos
      let take = if left < 17 { left } else { 17 }
      hm.write(msg[pos:pos + take])
      pos += take
    }
    assert_eq(hm.finish(), expected)
    assert_eq(hm.finish(), hm.finish())
  }
}
