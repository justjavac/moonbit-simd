///|
/// Deterministic pseudo-random bytes for tests (LCG over `UInt64`).
fn test_bytes(length : Int32, salt : UInt64) -> Bytes {
  let mut state = 0x9E3779B97F4A7C15UL ^ salt
  Bytes::makei(length, i => {
    state = state * 6364136223846793005UL + 1442695040888963407UL
    ((state >> 56) ^ i.to_uint64()).to_byte()
  })
}

///|
/// Reads 4 little-endian bytes using view indexing and shifts (spec transcription).
fn spec_le32(data : BytesView, pos : Int32) -> UInt32 {
  data[pos].to_uint() |
  (data[pos + 1].to_uint() << 8) |
  (data[pos + 2].to_uint() << 16) |
  (data[pos + 3].to_uint() << 24)
}

///|
/// Reads 8 little-endian bytes using view indexing and shifts (spec transcription).
fn spec_le64(data : BytesView, pos : Int32) -> UInt64 {
  data[pos].to_uint64() |
  (data[pos + 1].to_uint64() << 8) |
  (data[pos + 2].to_uint64() << 16) |
  (data[pos + 3].to_uint64() << 24) |
  (data[pos + 4].to_uint64() << 32) |
  (data[pos + 5].to_uint64() << 40) |
  (data[pos + 6].to_uint64() << 48) |
  (data[pos + 7].to_uint64() << 56)
}

///|
/// Independent transcription of `doc/xxhash_spec.md` XXH32 algorithm (steps 1-6).
fn spec_xxh32(data : BytesView, seed : UInt32) -> UInt32 {
  let p1 = 0x9E3779B1U
  let p2 = 0x85EBCA77U
  let p3 = 0xC2B2AE3DU
  let p4 = 0x27D4EB2FU
  let p5 = 0x165667B1U
  let length = data.length()
  let mut pos = 0
  let mut acc = if length >= 16 {
    let a1 = seed + p1 + p2
    let a2 = seed + p2
    let a3 = seed
    let a4 = seed - p1
    let v1 = for p = pos, x1 = a1, x2 = a2, x3 = a3, x4 = a4; p + 16 <= length; {
      let t1 = x1 + spec_le32(data, p) * p2
      let r1 = ((t1 << 13) | (t1 >> 19)) * p1
      let t2 = x2 + spec_le32(data, p + 4) * p2
      let r2 = ((t2 << 13) | (t2 >> 19)) * p1
      let t3 = x3 + spec_le32(data, p + 8) * p2
      let r3 = ((t3 << 13) | (t3 >> 19)) * p1
      let t4 = x4 + spec_le32(data, p + 12) * p2
      let r4 = ((t4 << 13) | (t4 >> 19)) * p1
      continue p + 16, r1, r2, r3, r4
    } nobreak {
      (x1, x2, x3, x4, p)
    }
    pos = v1.4
    let r1 = (v1.0 << 1) | (v1.0 >> 31)
    let r2 = (v1.1 << 7) | (v1.1 >> 25)
    let r3 = (v1.2 << 12) | (v1.2 >> 20)
    let r4 = (v1.3 << 18) | (v1.3 >> 14)
    r1 + r2 + r3 + r4
  } else {
    seed + p5
  }
  acc = acc + length.reinterpret_as_uint()
  while pos + 4 <= length {
    let t = acc + spec_le32(data, pos) * p3
    acc = ((t << 17) | (t >> 15)) * p4
    pos = pos + 4
  }
  while pos < length {
    let t = acc + data[pos].to_uint() * p5
    acc = ((t << 11) | (t >> 21)) * p1
    pos = pos + 1
  }
  acc = acc ^ (acc >> 15)
  acc = acc * p2
  acc = acc ^ (acc >> 13)
  acc = acc * p3
  acc ^ (acc >> 16)
}

///|
/// Independent transcription of `doc/xxhash_spec.md` XXH64 algorithm (steps 1-6).
fn spec_xxh64(data : BytesView, seed : UInt64) -> UInt64 {
  let p1 = 0x9E3779B185EBCA87UL
  let p2 = 0xC2B2AE3D27D4EB4FUL
  let p3 = 0x165667B19E3779F9UL
  let p4 = 0x85EBCA77C2B2AE63UL
  let p5 = 0x27D4EB2F165667C5UL
  let round : (UInt64, UInt64) -> UInt64 = (acc, lane) => {
    let t = acc + lane * p2
    ((t << 31) | (t >> 33)) * p1
  }
  let length = data.length()
  let mut pos = 0
  let mut h = if length >= 32 {
    let next = for p = pos, x1 = seed + p1 + p2, x2 = seed + p2, x3 = seed, x4 = seed -
                     p1; p + 32 <= length; {
      continue p + 32,
        round(x1, spec_le64(data, p)),
        round(x2, spec_le64(data, p + 8)),
        round(x3, spec_le64(data, p + 16)),
        round(x4, spec_le64(data, p + 24))
    } nobreak {
      (x1, x2, x3, x4, p)
    }
    pos = next.4
    let a1 = next.0
    let a2 = next.1
    let a3 = next.2
    let a4 = next.3
    let mut m = ((a1 << 1) | (a1 >> 63)) +
      ((a2 << 7) | (a2 >> 57)) +
      ((a3 << 12) | (a3 >> 52)) +
      ((a4 << 18) | (a4 >> 46))
    for v in [a1, a2, a3, a4] {
      m = (m ^ round(0UL, v)) * p1 + p4
    }
    m
  } else {
    seed + p5
  }
  h = h + length.to_uint64()
  while pos + 8 <= length {
    h = h ^ round(0UL, spec_le64(data, pos))
    h = ((h << 27) | (h >> 37)) * p1 + p4
    pos = pos + 8
  }
  if pos + 4 <= length {
    h = h ^ (spec_le32(data, pos).to_uint64() * p1)
    h = ((h << 23) | (h >> 41)) * p2 + p3
    pos = pos + 4
  }
  while pos < length {
    h = h ^ (data[pos].to_uint64() * p5)
    h = ((h << 11) | (h >> 53)) * p1
    pos = pos + 1
  }
  h = h ^ (h >> 33)
  h = h * p2
  h = h ^ (h >> 29)
  h = h * p3
  h ^ (h >> 32)
}

///|
/// Upstream `fillTestBuffer` from `tests/sanity_test.c` (PRIME32 seed, PRIME64 step).
fn upstream_sanity_buffer(length : Int32) -> Bytes {
  let out = FixedArray::make(length, b'\x00')
  let mut gen : UInt64 = 2654435761UL
  for i in 0..<length {
    out[i] = (gen >> 56).to_byte()
    gen = gen * 11400714785074694797UL
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
test "published known-answer vectors match exactly" {
  assert_eq(@xxhash.xxh32(b""), 0x02CC5D05U)
  assert_eq(@xxhash.xxh32(b"a"), 0x550D7456U)
  assert_eq(@xxhash.xxh32(b"abc"), 0x32D153FFU)
  assert_eq(@xxhash.xxh32(b"message digest"), 0x7C948494U)
  assert_eq(@xxhash.xxh32(b"abcdefghijklmnopqrstuvwxyz"), 0x63A14D5FU)
  assert_eq(
    @xxhash.xxh32(
      b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789",
    ),
    0x9C285E64U,
  )
  assert_eq(
    @xxhash.xxh32(
      b"12345678901234567890123456789012345678901234567890123456789012345678901234567890",
    ),
    0x9C05F475U,
  )
  assert_eq(@xxhash.xxh32(b"\x00"), 0xCF65B03EU)
  assert_eq(@xxhash.xxh32(b"\xff\xff\xff\xff\xff\xff\xff\xff"), 0xC182C6D9U)
  assert_eq(@xxhash.xxh32(b"", seed=0x9E3779B1U), 0x36B78AE7U)
  assert_eq(@xxhash.xxh32(b"abc", seed=1U), 0xAA3DA8FFU)
  assert_eq(@xxhash.xxh64(b""), 0xEF46DB3751D8E999UL)
  assert_eq(@xxhash.xxh64(b"a"), 0xD24EC4F1A98C6E5BUL)
  assert_eq(@xxhash.xxh64(b"abc"), 0x44BC2CF5AD770999UL)
  assert_eq(@xxhash.xxh64(b"message digest"), 0x066ED728FCEEB3BEUL)
  assert_eq(@xxhash.xxh64(b"abcdefghijklmnopqrstuvwxyz"), 0xCFE1F278FA89835CUL)
  assert_eq(@xxhash.xxh64(b"\x00"), 0xE934A84ADB052768UL)
  assert_eq(
    @xxhash.xxh64(b"\xff\xff\xff\xff\xff\xff\xff\xff"),
    0x85D136ADB773C6C9UL,
  )
  assert_eq(@xxhash.xxh64(b"", seed=0x9E3779B185EBCA87UL), 0x6EC6D05F61C7E7A7UL)
  assert_eq(@xxhash.xxh64(b"abc", seed=1UL), 0xBEA9CA8199328908UL)
}

///|
test "official upstream sanity vectors pass for one-shot and streaming on subviews" {
  let buf = upstream_sanity_buffer(4200)
  for (len, seed, expected) in official_xxh32_vectors {
    let backing = Bytes::makei(len + 9, i => {
      if i >= 4 && i < 4 + len {
        buf[i - 4]
      } else {
        0xA5
      }
    })
    let view = backing[4:4 + len]
    assert_eq(@xxhash.xxh32(view, seed~, simd=false), expected)
    assert_eq(@xxhash.xxh32(view, seed~, simd=true), expected)
    assert_eq(@xxhash.xxh32(view, seed~, simd=false), spec_xxh32(view, seed))
    for chunk in [1, 7, 16, 64] {
      let h = @xxhash.Xxh32::new(seed~, simd=false)
      let mut pos = 0
      while pos < len {
        let end = (pos + chunk).min(len)
        h.update(backing[pos + 4:end + 4])
        pos = end
      }
      assert_eq(h.value(), expected)
    }
  }
  for (len, seed, expected) in official_xxh64_vectors {
    let backing = Bytes::makei(len + 9, i => {
      if i >= 4 && i < 4 + len {
        buf[i - 4]
      } else {
        0x5A
      }
    })
    let view = backing[4:4 + len]
    assert_eq(@xxhash.xxh64(view, seed~, simd=false), expected)
    assert_eq(@xxhash.xxh64(view, seed~, simd=true), expected)
    assert_eq(@xxhash.xxh64(view, seed~, simd=false), spec_xxh64(view, seed))
    for chunk in [1, 7, 32, 100] {
      let h = @xxhash.Xxh64::new(seed~, simd=false)
      let mut pos = 0
      while pos < len {
        let end = (pos + chunk).min(len)
        h.update(backing[pos + 4:end + 4])
        pos = end
      }
      assert_eq(h.value(), expected)
    }
  }
}

///|
test "lengths 0..100, stripe boundaries, seeds, and unaligned guarded views" {
  let sizes = Array::makei(101, i => i) +
    [127, 128, 129, 255, 256, 257, 511, 512, 513, 1023, 1024, 1025]
  let seeds32 : Array[UInt32] = [
    0U, 1U, 0x9E3779B1U, 0xFFFFFFFFU, 0x7FFFFFFFU, 0x80000000U,
  ]
  let seeds64 : Array[UInt64] = [
    0UL, 1UL, 0x9E3779B1UL, 0xFFFFFFFFFFFFFFFFUL, 0x7FFFFFFFFFFFFFFFUL, 0x8000000000000000UL,
  ]
  for size in sizes {
    let raw = test_bytes(size + 32, size.to_uint64() * 17UL + 3UL)
    let standalone = raw[7:7 + size]
    for offset in [0, 1, 3, 7, 15] {
      // Embed the exact standalone slice inside two different guard patterns.
      let prefix = Bytes::makei(offset, i => ((i * 31 + 0x11) & 0xFF).to_byte())
      let suffix = Bytes::makei(5, i => ((i * 47 + 0xC3) & 0xFF).to_byte())
      let guarded = prefix + standalone.to_owned() + suffix
      let view = guarded[offset:offset + size]
      assert_eq(view, standalone)
      for seed in seeds32 {
        let expected = spec_xxh32(standalone, seed)
        assert_eq(@xxhash.xxh32(view, seed~, simd=false), expected)
        assert_eq(@xxhash.xxh32(view, seed~, simd=true), expected)
      }
      for seed in seeds64 {
        let expected = spec_xxh64(standalone, seed)
        assert_eq(@xxhash.xxh64(view, seed~, simd=false), expected)
        assert_eq(@xxhash.xxh64(view, seed~, simd=true), expected)
      }
    }
  }
}

///|
test "streaming matches one-shot across fixed chunk sizes and random schedules" {
  let large32 = test_bytes(1024 * 100 + 64, 0xABCDEFUL)
  let large64 = test_bytes(1024 * 100 + 64, 0x123456UL)
  for seed32 in [0U, 1U, 0x9E3779B1U, 0xFFFFFFFFU] {
    for simd in [false, true] {
      for chunk in [1, 2, 3, 7, 16, 31, 64, 100] {
        let h = @xxhash.Xxh32::new(seed=seed32, simd~)
        let view = large32[5:5 + 100 * 1024]
        let mut pos = 0
        while pos < view.length() {
          let end = (pos + chunk).min(view.length())
          h.update(view[pos:end])
          pos = end
        }
        assert_eq(h.value(), @xxhash.xxh32(view, seed=seed32, simd~))
      }
    }
  }
  for seed64 in [0UL, 1UL, 0x9E3779B1UL, 0xFFFFFFFFFFFFFFFFUL] {
    for simd in [false, true] {
      for chunk in [1, 2, 3, 7, 16, 31, 64, 100] {
        let h = @xxhash.Xxh64::new(seed=seed64, simd~)
        let view = large64[3:3 + 100 * 1024]
        let mut pos = 0
        while pos < view.length() {
          let end = (pos + chunk).min(view.length())
          h.update(view[pos:end])
          pos = end
        }
        assert_eq(h.value(), @xxhash.xxh64(view, seed=seed64, simd~))
      }
    }
  }
  // Random chunk schedules with occasional empty updates on a 100 KiB input.
  let mut rng = 0x123456789ABCDEF0UL
  for seed32 in [0U, 0xFFFFFFFFU] {
    for simd in [false, true] {
      rng = rng * 6364136223846793005UL + 1UL
      let h32 = @xxhash.Xxh32::new(seed=seed32, simd~)
      let mut rng64 = rng ^ 0x5555AAAAUL
      let h64 = @xxhash.Xxh64::new(seed=0x9E3779B185EBCA87UL, simd~)
      let view = large32[1:1 + 100 * 1024]
      let view64 = large64[7:7 + 100 * 1024]
      let mut pos = 0
      while pos < view.length() {
        rng = rng * 6364136223846793005UL + 1442695040888963407UL
        let step = ((rng >> 32) % 4097UL).to_int()
        let end = (pos + step).min(view.length())
        h32.update(view[pos:end])
        assert_eq(h32.value(), spec_xxh32(view[0:end], seed32))
        pos = end
      }
      pos = 0
      while pos < view64.length() {
        rng64 = rng64 * 2862933555777941757UL + 3037000493UL
        let step = ((rng64 >> 33) % 4097UL).to_int()
        let end = (pos + step).min(view64.length())
        h64.update(view64[pos:end])
        assert_eq(h64.value(), spec_xxh64(view64[0:end], 0x9E3779B185EBCA87UL))
        pos = end
      }
      assert_eq(h32.value(), spec_xxh32(view, seed32))
      assert_eq(h64.value(), spec_xxh64(view64, 0x9E3779B185EBCA87UL))
    }
  }
}

///|
test "value is non-mutating and preserves subsequent update results" {
  let data = test_bytes(5000, 42UL)
  for seed32 in [0U, 0xDEADBEEFU] {
    for simd in [false, true] {
      let h = @xxhash.Xxh32::new(seed=seed32, simd~)
      let empty_v1 = h.value()
      let empty_v2 = h.value()
      assert_eq(empty_v1, @xxhash.xxh32(b"", seed=seed32))
      assert_eq(empty_v2, empty_v1)
      h.update(data[0:5])
      let v1 = h.value()
      let v2 = h.value()
      assert_eq(v1, @xxhash.xxh32(data[0:5], seed=seed32))
      assert_eq(v2, v1)
      h.update(data[5:123])
      assert_eq(h.value(), @xxhash.xxh32(data[0:123], seed=seed32))
      assert_eq(@xxhash.xxh32(data[0:5], seed=seed32), v1)
      h.update(data[123:4096])
      assert_eq(h.value(), @xxhash.xxh32(data[0:4096], seed=seed32))
    }
  }
  for seed64 in [0UL, 0xDEADBEEFCAFEBABEUL] {
    for simd in [false, true] {
      let h = @xxhash.Xxh64::new(seed=seed64, simd~)
      assert_eq(h.value(), @xxhash.xxh64(b"", seed=seed64))
      h.update(data[0:17])
      let v1 = h.value()
      let v2 = h.value()
      assert_eq(v1, @xxhash.xxh64(data[0:17], seed=seed64))
      assert_eq(v2, v1)
      h.update(data[17:95])
      assert_eq(h.value(), @xxhash.xxh64(data[0:95], seed=seed64))
      h.update(data[95:5000])
      assert_eq(h.value(), @xxhash.xxh64(data[0:5000], seed=seed64))
    }
  }
}

///|
test "copy is an independent deep copy of accumulators and buffered bytes" {
  let data = test_bytes(4096, 777UL)
  for cut in [0, 3, 15, 16, 17, 29, 31, 32, 33, 63, 64, 100, 1023] {
    for simd in [false, true] {
      let a32 = @xxhash.Xxh32::new(seed=0x12345678U, simd~)
      a32.update(data[0:cut])
      let b32 = a32.copy()
      assert_eq(a32.value(), b32.value())
      a32.update(data[cut:cut + 503])
      b32.update(data[cut:cut + 1100])
      assert_eq(
        a32.value(),
        @xxhash.xxh32(data[0:cut + 503], seed=0x12345678U, simd~),
      )
      assert_eq(
        b32.value(),
        @xxhash.xxh32(data[0:cut + 1100], seed=0x12345678U, simd~),
      )
      a32.reset()
      assert_eq(
        b32.value(),
        @xxhash.xxh32(data[0:cut + 1100], seed=0x12345678U, simd~),
      )
      assert_eq(b32.copy().value(), b32.value())

      let a64 = @xxhash.Xxh64::new(seed=0x123456789ABCDEF0UL, simd~)
      a64.update(data[0:cut])
      let b64 = a64.copy()
      assert_eq(a64.value(), b64.value())
      a64.update(data[cut:cut + 503])
      b64.update(data[cut:cut + 1100])
      assert_eq(
        a64.value(),
        @xxhash.xxh64(data[0:cut + 503], seed=0x123456789ABCDEF0UL, simd~),
      )
      assert_eq(
        b64.value(),
        @xxhash.xxh64(data[0:cut + 1100], seed=0x123456789ABCDEF0UL, simd~),
      )
      b64.reset()
      assert_eq(
        a64.value(),
        @xxhash.xxh64(data[0:cut + 503], seed=0x123456789ABCDEF0UL, simd~),
      )
      assert_eq(a64.copy().value(), a64.value())
    }
  }
}

///|
test "reset restores original seed state and struct assignment aliases state" {
  let data = test_bytes(2048, 99UL)
  for seed32 in [0U, 0x9E3779B1U, 0xFFFFFFFFU] {
    let h = @xxhash.Xxh32::new(seed=seed32)
    h.update(data[0:100])
    h.reset()
    assert_eq(h.value(), @xxhash.xxh32(b"", seed=seed32))
    h.update(data[100:1300])
    assert_eq(h.value(), @xxhash.xxh32(data[100:1300], seed=seed32))
    h.reset()
    h.update(data[100:1300])
    assert_eq(h.value(), @xxhash.xxh32(data[100:1300], seed=seed32))
  }
  for seed64 in [0UL, 0x9E3779B185EBCA87UL, 0xFFFFFFFFFFFFFFFFUL] {
    let h = @xxhash.Xxh64::new(seed=seed64)
    h.update(data[0:200])
    h.reset()
    assert_eq(h.value(), @xxhash.xxh64(b"", seed=seed64))
    h.update(data[200:1700])
    assert_eq(h.value(), @xxhash.xxh64(data[200:1700], seed=seed64))
  }
  // Reference semantics: aliases share mutable state, unlike copy().
  let shared = @xxhash.Xxh64::new(seed=7UL)
  let other_ref = shared
  other_ref.update(b"abc")
  assert_eq(shared.value(), @xxhash.xxh64(b"abc", seed=7UL))
  shared.update(b"defg")
  assert_eq(other_ref.value(), @xxhash.xxh64(b"abcdefg", seed=7UL))
}

///|
test "empty updates and exact stripe completions around boundaries" {
  let data = test_bytes(256, 12345UL)
  for pre in [0, 1, 15, 16, 17, 31, 32, 33] {
    for add in [0, 1, 15, 16, 17, 31, 32, 33, 64] {
      let h32 = @xxhash.Xxh32::new(seed=3U, simd=true)
      h32.update(data[0:pre])
      h32.update(b"")
      h32.update(data[pre:pre + add])
      h32.update(data[0:0])
      assert_eq(h32.value(), @xxhash.xxh32(data[0:pre + add], seed=3U))
      let h64 = @xxhash.Xxh64::new(seed=3UL, simd=true)
      h64.update(data[0:pre])
      h64.update(b"")
      h64.update(data[pre:pre + add])
      h64.update(data[0:0])
      assert_eq(h64.value(), @xxhash.xxh64(data[0:pre + add], seed=3UL))
    }
  }
}
