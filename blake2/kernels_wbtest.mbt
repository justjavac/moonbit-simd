///|
/// Deterministic `UInt64` word generator for whitebox state tests.
fn wb_u64_seq(n : Int32, seed : UInt64) -> FixedArray[UInt64] {
  let out = FixedArray::make(n, 0UL)
  let mut s = seed
  for i in 0..<n {
    s = s * 0x9E3779B97F4A7C15UL + 0xBF58476D1CE4E5B9UL
    s = (s ^ (s >> 30)) * 0xBF58476D1CE4E5B9UL
    out[i] = s ^ (s >> 27)
  }
  out
}

///|
/// Deterministic byte buffer generator for whitebox tests.
fn wb_bytes(n : Int32, seed : Int32) -> Bytes {
  let buf = FixedArray::make(n, b'\x00')
  let words = wb_u64_seq(n / 8 + 1, seed.to_uint64())
  for i in 0..<n {
    buf[i] = ((words[i / 8] >> (i % 8 * 8)) & 0xffUL).to_byte()
  }
  buf.unsafe_reinterpret_as_bytes()
}

///|
/// Concatenates two `Bytes` values in a test-owned array.
fn wb_concat(a : Bytes, b : Bytes) -> Bytes {
  let out = FixedArray::make(a.length() + b.length(), b'\x00')
  out.blit_from_bytes(0, a, 0, a.length())
  out.blit_from_bytes(a.length(), b, 0, b.length())
  out.unsafe_reinterpret_as_bytes()
}

///|
test "ByteCounter add after copy and overflow carry rules" {
  let c = ByteCounter::new()
  assert_eq(c.lo, 0UL)
  assert_eq(c.hi, 0UL)
  c.add(128UL)
  assert_eq(c.lo, 128UL)
  assert_eq(c.hi, 0UL)
  c.lo = 0xFFFFFFFFFFFFFF80UL
  c.hi = 10UL
  c.add(128UL)
  assert_eq(c.lo, 0UL)
  assert_eq(c.hi, 11UL)
  c.lo = 0xFFFFFFFFFFFFFFFFUL
  c.hi = 42UL
  c.add(0UL)
  assert_eq(c.lo, 0xFFFFFFFFFFFFFFFFUL)
  assert_eq(c.hi, 42UL)
  let (alo, ahi) = c.after(1UL)
  assert_eq(alo, 0UL)
  assert_eq(ahi, 43UL)
  assert_eq(c.lo, 0xFFFFFFFFFFFFFFFFUL)
  assert_eq(c.hi, 42UL)
  let (blo, bhi) = c.after(0UL)
  assert_eq(blo, 0xFFFFFFFFFFFFFFFFUL)
  assert_eq(bhi, 42UL)
  assert_eq(c.lo, 0xFFFFFFFFFFFFFFFFUL)
  assert_eq(c.hi, 42UL)
  let wrap = ByteCounter::{
    lo: 0xFFFFFFFFFFFFFFFFUL,
    hi: 0xFFFFFFFFFFFFFFFFUL,
  }
  wrap.add(1UL)
  assert_eq(wrap.lo, 0UL)
  assert_eq(wrap.hi, 0UL)
  let cc = wrap.copy()
  cc.lo = 123UL
  cc.hi = 456UL
  assert_eq(wrap.lo, 0UL)
  assert_eq(wrap.hi, 0UL)
  let (wlo, whi) = c.after(0xFFFFFFFFFFFFFFFFUL)
  assert_eq(wlo, 0xFFFFFFFFFFFFFFFEUL)
  assert_eq(whi, 43UL)
}

///|
test "init_h_into and iv_words parameter block encoding" {
  assert_eq(iv_words.length(), 8)
  for key_len in [0, 1, 32, 64] {
    for dl in [1, 32, 64] {
      let h = FixedArray::make(8, 0UL)
      init_h_into(h, dl, key_len)
      for i in 1..<8 {
        assert_eq(h[i], iv_words[i])
      }
      let expected0 = iv_words[0] ^
        (dl.to_uint64() | (key_len.to_uint64() << 8) | 0x01010000UL)
      assert_eq(h[0], expected0)
    }
  }
}

///|
test "serialize_digest writes exact little-endian prefix lengths" {
  let words = wb_u64_seq(8, 12345UL)
  let full_bytes = wb_u64_to_bytes8(words)
  for dl in 1..<=64 {
    let got = serialize_digest(words, dl)
    assert_eq(got.length(), dl)
    assert_eq(got, full_bytes[:dl].to_owned())
  }
}

///|
/// Writes eight `UInt64` words as 64 little-endian bytes (test reference).
fn wb_u64_to_bytes8(words : FixedArray[UInt64]) -> Bytes {
  let out = FixedArray::make(64, b'\x00')
  for i in 0..<8 {
    out.unsafe_write_uint64_le(i * 8, words[i])
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
test "Hasher write full-block deferral internal invariants and non-mutating digest" {
  for simd in [false, true] {
    let msg128 = wb_bytes(128, 1)
    let h = try! Hasher::new(simd~)
    assert_eq(h.used, 0)
    h.write(msg128[:])
    assert_eq(h.used, 128)
    assert_eq(h.counter.lo, 0UL)
    let h_before = FixedArray::make(8, 0UL)
    for i in 0..<8 {
      h_before[i] = h.h[i]
    }
    let buf_before = FixedArray::make(128, b'\x00')
    buf_before.blit_from_bytes(0, h.buf.unsafe_reinterpret_as_bytes(), 0, 128)
    let d1 = h.digest()
    for i in 0..<8 {
      assert_eq(h.h[i], h_before[i])
    }
    for i in 0..<128 {
      assert_eq(h.buf[i], buf_before[i])
    }
    assert_eq(h.used, 128)
    assert_eq(h.counter.lo, 0UL)
    assert_eq(d1, try! hash(msg128[:], simd~))
    let b1 = wb_bytes(1, 2)
    h.write(b1[:])
    assert_eq(h.used, 1)
    assert_eq(h.counter.lo, 128UL)
    assert_eq(h.digest(), try! hash(wb_concat(msg128, b1)[:], simd~))

    let key = wb_bytes(16, 77)
    let hk = try! Hasher::new(length=32, key=key[:], simd~)
    assert_eq(hk.used, 128)
    assert_eq(hk.init_used, 128)
    assert_eq(hk.buf[0], key[0])
    assert_eq(hk.buf[16], b'\x00')
    hk.write(b"")
    assert_eq(hk.used, 128)
    assert_eq(hk.digest(), try! hash(b"", length=32, key=key[:], simd~))
    hk.write(msg128[:])
    assert_eq(hk.counter.lo, 128UL)
    assert_eq(hk.used, 128)
    assert_eq(hk.digest(), try! hash(msg128[:], length=32, key=key[:], simd~))
  }
}

///|
test "Hasher counter carry across 2^64 in write and pending full buffer" {
  let h = try! Hasher::new()
  h.counter.lo = 0xFFFFFFFFFFFFFF00UL
  h.counter.hi = 5UL
  let data = wb_bytes(512, 99)
  h.write(data[:])
  assert_eq(h.counter.lo, 0x80UL)
  assert_eq(h.counter.hi, 6UL)
  assert_eq(h.used, 128)
  let d = h.digest()
  assert_eq(d.length(), 64)
  assert_eq(h.counter.lo, 0x80UL)
  assert_eq(h.counter.hi, 6UL)

  let h2 = try! Hasher::new()
  h2.write(wb_bytes(100, 3)[:])
  assert_eq(h2.used, 100)
  h2.counter.lo = 0xFFFFFFFFFFFFFF80UL
  h2.counter.hi = 0UL
  h2.write(wb_bytes(150, 4)[:])
  assert_eq(h2.used, 122)
  assert_eq(h2.counter.lo, 0UL)
  assert_eq(h2.counter.hi, 1UL)
}

///|
test "compress_block_dispatch parity between simd flag on all backends" {
  for seed in 0..<20 {
    let raw = wb_bytes(256, seed * 31 + 7)
    for off in [0, 1, 3, 7, 15, 32] {
      for last in [false, true] {
        for
          counter in [
            (0UL, 0UL),
            (128UL, 0UL),
            (0xFFFFFFFFFFFFFFFFUL, 0xFFFFFFFFFFFFFFFFUL),
            (0x0123456789ABCDEFUL, 0xFEDCBA9876543210UL),
          ] {
          let (t0, t1) = counter
          let hs = wb_u64_seq(8, seed.to_uint64() + 1UL)
          let hv = wb_u64_seq(8, seed.to_uint64() + 1UL)
          compress_block_dispatch(hs, raw, off, t0, t1, last, false)
          compress_block_dispatch(hv, raw, off, t0, t1, last, true)
          for i in 0..<8 {
            assert_eq(hs[i], hv[i])
          }
        }
      }
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "native and wasm SIMD kernel equals scalar kernel and SIMD helpers work" {
  for seed in 0..<40 {
    let raw = wb_bytes(200, seed * 17 + 5)
    let snapshot = wb_bytes(200, seed * 17 + 5)
    let fb : FixedArray[Byte] = bytes_as_fixedarray(raw)
    for off in [0, 1, 3, 7, 15, 16, 31, 64] {
      for last in [false, true] {
        for
          counter in [
            (0UL, 0UL),
            (128UL, 0UL),
            (0xFFFFFFFFFFFFFFFFUL, 0xFFFFFFFFFFFFFFFFUL),
            (0x0123456789ABCDEFUL, 0xFEDCBA9876543210UL),
          ] {
          let (t0, t1) = counter
          let hs = wb_u64_seq(8, seed.to_uint64() + 11UL)
          let hv = wb_u64_seq(8, seed.to_uint64() + 11UL)
          compress_block_scalar(hs, raw, off, t0, t1, last)
          compress_block_simd(hv, fb, off, t0, t1, last)
          for i in 0..<8 {
            assert_eq(hs[i], hv[i])
          }
        }
      }
    }
    for i in 0..<raw.length() {
      assert_eq(raw[i], snapshot[i])
    }
  }
  let a = 0x1122334455667788UL
  let b = 0x99AABBCCDDEEFF00UL
  let c = 0x0123456789ABCDEFUL
  let d = 0xFEDCBA9876543210UL
  let x = pair_u64(a, b)
  let y = pair_u64(c, d)
  assert_eq(@simd.i64x2_extract_lane(x, 0), a)
  assert_eq(@simd.i64x2_extract_lane(x, 1), b)
  let al = align64x2(x, y)
  assert_eq(@simd.i64x2_extract_lane(al, 0), b)
  assert_eq(@simd.i64x2_extract_lane(al, 1), c)
  let buf = FixedArray::make(64, b'\x00')
  let vals = [a, b, c, d, a ^ c, b ^ d]
  for i in 0..<6 {
    buf.unsafe_write_uint64_le(i * 8 + 1, vals[i])
  }
  let pair_v = load_pair_u64(buf, 1, 1 + 16)
  assert_eq(@simd.i64x2_extract_lane(pair_v, 0), vals[0])
  assert_eq(@simd.i64x2_extract_lane(pair_v, 1), vals[2])
}
