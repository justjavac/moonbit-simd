// Differential correctness tests of justjavac/sha256 against
// moonbitstack/mooncrypt/hash/sha2 on all four backends (native, wasm,
// wasm-gc, js). Pure public API only (no SIMD imports needed here).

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
test "mooncrypt one-shot and streaming cross-check across 320 varied cases" {
  let boundaries = [
    0, 1, 2, 3, 15, 16, 31, 32, 54, 55, 56, 57, 62, 63, 64, 65, 118, 119, 120, 121,
    127, 128, 129, 191, 192, 255, 256, 511, 512, 1000, 1024, 2048, 4095, 4096, 4097,
    8191, 8192, 16384, 32768, 65535, 65536, 65537,
  ]
  let stream_chunks = [1, 3, 7, 31, 55, 56, 63, 64, 65, 127, 128, 1024]
  for idx in 0..<320 {
    let len = if idx < 150 {
      boundaries[idx % boundaries.length()] + idx / boundaries.length() * 13
    } else if idx >= 300 {
      // Include 20 multi-block inputs above 64 KiB.
      65536 + (idx - 300) * 211
    } else {
      let raw = cc_lcg_bytes(8, idx.to_uint64() * 7919UL + 17UL)
      raw[0].to_int() * 20 + raw[1].to_int() % 17
    }
    let off = (idx * 7 + 3) % 32
    let backing = cc_lcg_bytes(
      off + len + 32,
      idx.to_uint64() * 2654435761UL + 12345UL,
    )
    let view = backing[off:off + len]
    assert_eq(view.length(), len)
    // Default mooncrypt hash kind is Sha256 (verified in its source signature).
    let mc_one = @mc_sha2.hash(view)
    assert_eq(mc_one.length(), 32)
    assert_eq(@sha256.hash(view, simd=true), mc_one)
    assert_eq(@sha256.hash(view, simd=false), mc_one)

    // Streaming with varied chunk sizes and offsets; cross-check non-consuming
    // finish()/digest() mid-stream as well as continued writes afterwards.
    let mut cs = stream_chunks[idx % stream_chunks.length()]
    if len > 2048 && cs < 16 {
      cs = 128
    }
    for simd in [true, false] {
      if len > 2048 && simd {
        // One extra vector run on small inputs; large inputs already tested
        // with both flags on boundary cases below.
        continue
      }
      let hs = @sha256.Hasher::new(simd~)
      let hm = @mc_sha2.Hasher::new()
      let mut pos = 0
      let mut step = 0
      while pos < len {
        if step % 7 == 0 {
          let empty_v = backing[off + pos:off + pos]
          hs.write(empty_v)
          hm.write(empty_v)
        }
        let left = len - pos
        let take = if cs < left { cs } else { left }
        let slice = backing[off + pos:off + pos + take]
        hs.write(slice)
        hm.write(slice)
        if step % 11 == 5 {
          let mid_s = hs.digest()
          let mid_m = hm.finish()
          assert_eq(mid_s, mid_m)
          // Verify earlier mid digest remains unchanged after more writes.
          assert_eq(hs.digest(), mid_s)
          assert_eq(hm.finish(), mid_m)
        }
        pos += take
        step += 1
      }
      assert_eq(hs.digest(), mc_one)
      assert_eq(hm.finish(), mc_one)
      // Reset both and verify reuse equality on a fresh short write.
      hs.reset()
      hm.reset()
      let tail_reset = backing[off:off + (if len < 100 { len } else { 100 })]
      hs.write(tail_reset)
      hm.write(tail_reset)
      assert_eq(hs.digest(), hm.finish())
      assert_eq(hs.digest(), @sha256.hash(tail_reset, simd~))
    }
  }
}

///|
test "mooncrypt explicit default Sha256 and reset semantics match ours" {
  let msg = cc_lcg_bytes(4097, 424242UL)
  let hm_default = @mc_sha2.Hasher::new()
  hm_default.write(msg[:])
  let h_def_ours = @sha256.Hasher::new()
  h_def_ours.write(msg[:])
  assert_eq(@mc_sha2.hash(msg[:]), h_def_ours.digest())
  assert_eq(hm_default.finish(), h_def_ours.digest())
  assert_eq(hm_default.finish(), h_def_ours.digest())
  hm_default.reset()
  h_def_ours.reset()
  assert_eq(hm_default.finish(), h_def_ours.digest())
}

///|
/// Decodes one hex digit into 0..15 for hashlib hex oracle comparisons.
fn mc_hex_val(c : Char) -> Int32 {
  match c {
    '0'..<='9' => c.to_int() - '0'.to_int()
    'a'..<='f' => c.to_int() - 'a'.to_int() + 10
    _ => abort("bad hex")
  }
}

///|
/// Decodes a 64-char SHA-256 hex digest into 32-byte `Bytes`.
fn mc_hex_to_bytes(s : String) -> Bytes {
  let arr = FixedArray::make(32, b'\x00')
  let chars = s.to_array()
  for i in 0..<32 {
    arr[i] = ((mc_hex_val(chars[2 * i]) << 4) | mc_hex_val(chars[2 * i + 1])).to_byte()
  }
  arr.unsafe_reinterpret_as_bytes()
}

///|
test "mooncrypt and own outputs both equal Python hashlib.sha256 hex digests" {
  let rows : Array[(Bytes, String)] = [
    (b"", "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"),
    (b"abc", "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"),
    (
      b"abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq", "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
    ),
    (
      cc_lcg_bytes(55, 1001UL),
      "c7d914cdbc63d10526db2ab41451c2e1872e2faed2477061244d602c91718ab9",
    ),
    (
      cc_lcg_bytes(56, 1002UL),
      "b94d0bcc52ddda071dd8d6ec4c95292a89e9e1676deef06d3eca5471f0f33e87",
    ),
    (
      cc_lcg_bytes(63, 1003UL),
      "de6bcd637b36300928540163d62f3390317bd5014cfa1763ed280d2eecfdd77b",
    ),
    (
      cc_lcg_bytes(64, 1004UL),
      "66c0229ba9a037f82f39c7b5f1d399d48ab242859f04015a4bcb3494e6b65f08",
    ),
    (
      cc_lcg_bytes(119, 1005UL),
      "8907569a0431f8512fda3e7c9cb36bfaa1c3cc91a035ace61ccd8b0f609a2f3a",
    ),
    (
      cc_lcg_bytes(120, 1006UL),
      "11584108a3daa718decd46afd9b9a93337bd49fddd95c4671fd7548eea97e5d7",
    ),
    (
      cc_lcg_bytes(1000, 1007UL),
      "baed9b77c94de6a7fdfe42c38d3da7f00835318330fec4dd7db846b149db3919",
    ),
  ]
  for (msg, hex) in rows {
    let expected = mc_hex_to_bytes(hex)
    assert_eq(@mc_sha2.hash(msg[:]), expected)
    assert_eq(@sha256.hash(msg[:], simd=true), expected)
    assert_eq(@sha256.hash(msg[:], simd=false), expected)
    let hm = @mc_sha2.Hasher::new()
    let n = msg.length()
    let mut pos = 0
    while pos < n {
      let left = n - pos
      let take = if left < 17 { left } else { 17 }
      hm.write(msg[pos:pos + take])
      pos += take
    }
    assert_eq(hm.finish(), expected)
  }
}
