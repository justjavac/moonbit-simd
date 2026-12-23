///|
/// One prepared one-shot benchmark workload over an unaligned-capable view.
struct OneShotWorkload {
  name : String
  is_xxh32 : Bool
  offset : Int32
  data : BytesView
  seed32 : UInt32
  seed64 : UInt64
  expected32 : UInt32
  expected64 : UInt64
}

///|
/// One prepared streaming workload with pre-sliced chunk views.
struct StreamWorkload {
  name : String
  is_xxh32 : Bool
  chunks : Array[BytesView]
  total_bytes : Int32
  offset : Int32
  seed32 : UInt32
  seed64 : UInt64
  expected32 : UInt32
  expected64 : UInt64
}

///|
/// Builds deterministic pseudo-random input bytes outside timed callbacks.
fn make_input(length : Int32, salt : UInt64) -> Bytes {
  let mut s = 0x243F6A8885A308D3UL ^ salt
  Bytes::makei(length, _ => {
    s = s ^ (s >> 12)
    s = s ^ (s << 25)
    s = s ^ (s >> 27)
    ((s * 2685821657736338717UL) >> 56).to_byte()
  })
}

///|
/// Reads 4 little-endian bytes from a view using byte indexing only.
fn ref_le32(data : BytesView, pos : Int32) -> UInt32 {
  data[pos].to_uint() |
  (data[pos + 1].to_uint() << 8) |
  (data[pos + 2].to_uint() << 16) |
  (data[pos + 3].to_uint() << 24)
}

///|
/// Reads 8 little-endian bytes from a view using byte indexing only.
fn ref_le64(data : BytesView, pos : Int32) -> UInt64 {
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
/// Independent XXH32 reference transcribed from upstream `doc/xxhash_spec.md`.
fn ref_xxh32(data : BytesView, seed : UInt32) -> UInt32 {
  let p1 = 0x9E3779B1U
  let p2 = 0x85EBCA77U
  let p3 = 0xC2B2AE3DU
  let p4 = 0x27D4EB2FU
  let p5 = 0x165667B1U
  let len = data.length()
  let mut pos = 0
  let mut h = 0U
  if len >= 16 {
    let mut a1 = seed + p1 + p2
    let mut a2 = seed + p2
    let mut a3 = seed
    let mut a4 = seed - p1
    while pos + 16 <= len {
      let t1 = a1 + ref_le32(data, pos) * p2
      a1 = ((t1 << 13) | (t1 >> 19)) * p1
      let t2 = a2 + ref_le32(data, pos + 4) * p2
      a2 = ((t2 << 13) | (t2 >> 19)) * p1
      let t3 = a3 + ref_le32(data, pos + 8) * p2
      a3 = ((t3 << 13) | (t3 >> 19)) * p1
      let t4 = a4 + ref_le32(data, pos + 12) * p2
      a4 = ((t4 << 13) | (t4 >> 19)) * p1
      pos = pos + 16
    }
    h = ((a1 << 1) | (a1 >> 31)) +
      ((a2 << 7) | (a2 >> 25)) +
      ((a3 << 12) | (a3 >> 20)) +
      ((a4 << 18) | (a4 >> 14))
  } else {
    h = seed + p5
  }
  h = h + len.reinterpret_as_uint()
  while pos + 4 <= len {
    let t = h + ref_le32(data, pos) * p3
    h = ((t << 17) | (t >> 15)) * p4
    pos = pos + 4
  }
  while pos < len {
    let t = h + data[pos].to_uint() * p5
    h = ((t << 11) | (t >> 21)) * p1
    pos = pos + 1
  }
  h = h ^ (h >> 15)
  h = h * p2
  h = h ^ (h >> 13)
  h = h * p3
  h ^ (h >> 16)
}

///|
/// Independent XXH64 reference transcribed from upstream `doc/xxhash_spec.md`.
fn ref_xxh64(data : BytesView, seed : UInt64) -> UInt64 {
  let p1 = 0x9E3779B185EBCA87UL
  let p2 = 0xC2B2AE3D27D4EB4FUL
  let p3 = 0x165667B19E3779F9UL
  let p4 = 0x85EBCA77C2B2AE63UL
  let p5 = 0x27D4EB2F165667C5UL
  let len = data.length()
  let mut pos = 0
  let mut h = 0UL
  if len >= 32 {
    let mut a1 = seed + p1 + p2
    let mut a2 = seed + p2
    let mut a3 = seed
    let mut a4 = seed - p1
    while pos + 32 <= len {
      let t1 = a1 + ref_le64(data, pos) * p2
      a1 = ((t1 << 31) | (t1 >> 33)) * p1
      let t2 = a2 + ref_le64(data, pos + 8) * p2
      a2 = ((t2 << 31) | (t2 >> 33)) * p1
      let t3 = a3 + ref_le64(data, pos + 16) * p2
      a3 = ((t3 << 31) | (t3 >> 33)) * p1
      let t4 = a4 + ref_le64(data, pos + 24) * p2
      a4 = ((t4 << 31) | (t4 >> 33)) * p1
      pos = pos + 32
    }
    h = ((a1 << 1) | (a1 >> 63)) +
      ((a2 << 7) | (a2 >> 57)) +
      ((a3 << 12) | (a3 >> 52)) +
      ((a4 << 18) | (a4 >> 46))
    for v in [a1, a2, a3, a4] {
      let t = v * p2
      let rv = ((t << 31) | (t >> 33)) * p1
      h = (h ^ rv) * p1 + p4
    }
  } else {
    h = seed + p5
  }
  h = h + len.to_uint64()
  while pos + 8 <= len {
    let t = ref_le64(data, pos) * p2
    let k1 = ((t << 31) | (t >> 33)) * p1
    h = h ^ k1
    h = ((h << 27) | (h >> 37)) * p1 + p4
    pos = pos + 8
  }
  if pos + 4 <= len {
    h = h ^ (ref_le32(data, pos).to_uint64() * p1)
    h = ((h << 23) | (h >> 41)) * p2 + p3
    pos = pos + 4
  }
  while pos < len {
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
/// Concatenates pre-sliced chunk views outside timed callbacks for reference checks.
fn join_chunks(chunks : Array[BytesView]) -> Bytes {
  let mut total = 0
  for c in chunks {
    total = total + c.length()
  }
  let out = FixedArray::make(total, b'\x00')
  let mut pos = 0
  for c in chunks {
    for i in 0..<c.length() {
      out[pos + i] = c[i]
    }
    pos = pos + c.length()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Builds one-shot workloads: 64 B (offset 0 and 3), 4096 B (offset 0 and 1),
/// and 1048576 B (offset 0 and 1) inside guard-padded backing buffers.
fn one_shot_workloads() -> Array[OneShotWorkload] {
  let specs = [
    ("xxh32-short", 64, 0),
    ("xxh32-short-offset", 64, 3),
    ("xxh32-medium", 4096, 0),
    ("xxh32-medium-offset", 4096, 1),
    ("xxh32-bulk", 1048576, 0),
    ("xxh32-bulk-offset", 1048576, 1),
    ("xxh64-short", 64, 0),
    ("xxh64-short-offset", 64, 3),
    ("xxh64-medium", 4096, 0),
    ("xxh64-medium-offset", 4096, 1),
    ("xxh64-bulk", 1048576, 0),
    ("xxh64-bulk-offset", 1048576, 1),
  ]
  let out : Array[OneShotWorkload] = []
  for idx, spec in specs {
    let (name, length, offset) = spec
    let seed32 = 0x9E3779B1U
    let seed64 = 0x9E3779B185EBCA87UL
    let backing = make_input(
      length + offset + 8,
      idx.to_uint64() * 1009UL + 17UL,
    )
    let data = backing[offset:offset + length]
    out.push({
      name,
      is_xxh32: name.has_prefix("xxh32"),
      offset,
      data,
      seed32,
      seed64,
      expected32: ref_xxh32(data, seed32),
      expected64: ref_xxh64(data, seed64),
    })
  }
  out
}

///|
/// Builds streaming workloads with prepared chunk slices of 31 B (over 4096 B,
/// offset 1), 4096 B (over 1 MiB, offset 0), and 65536 B (over 1 MiB, offset 0).
fn stream_workloads() -> Array[StreamWorkload] {
  let specs = [
    ("stream31b-xxh32", 31, 4096, 1),
    ("stream4k-xxh32", 4096, 1048576, 0),
    ("stream64k-xxh32", 65536, 1048576, 0),
    ("stream31b-xxh64", 31, 4096, 1),
    ("stream4k-xxh64", 4096, 1048576, 0),
    ("stream64k-xxh64", 65536, 1048576, 0),
  ]
  let out : Array[StreamWorkload] = []
  for idx, spec in specs {
    let (name, chunk_size, total, offset) = spec
    let seed32 = 0x9E3779B1U
    let seed64 = 0x9E3779B185EBCA87UL
    let backing = make_input(
      total + offset + 8,
      idx.to_uint64() * 7919UL + 31UL,
    )
    let view = backing[offset:offset + total]
    let chunks : Array[BytesView] = []
    let mut pos = 0
    while pos < total {
      let end = (pos + chunk_size).min(total)
      chunks.push(view[pos:end])
      pos = end
    }
    let joined = join_chunks(chunks)
    out.push({
      name,
      is_xxh32: name.has_suffix("xxh32"),
      chunks,
      total_bytes: total,
      offset,
      seed32,
      seed64,
      expected32: ref_xxh32(joined[:], seed32),
      expected64: ref_xxh64(joined[:], seed64),
    })
  }
  out
}

///|
/// Builds timed adapters for one-shot XXH32 workloads. All return `UInt64`
/// (our `UInt32` is widened; `mooncrypt` output is asserted to fit in 32 bits).
/// `tonyfettes` is not part of the XXH32 label set.
fn xxh32_one_shot_adapters(
  w : OneShotWorkload,
) -> Array[(String, () -> UInt64)] {
  [
    (
      "own-scalar",
      () => @xxhash.xxh32(w.data, seed=w.seed32, simd=false).to_uint64(),
    ),
    (
      "own-simd",
      () => @xxhash.xxh32(w.data, seed=w.seed32, simd=true).to_uint64(),
    ),
    (
      "mooncrypt",
      () => {
        @mooncrypt.xxhash(
          w.data,
          kind=@mooncrypt.Kind::Xxh32,
          seed=w.seed32.to_uint64(),
        )
      },
    ),
  ]
}

///|
/// Builds timed adapters for one-shot XXH64 workloads. `tonyfettes` takes owned
/// `Bytes`, so `data.to_owned()` is included inside its timed callback. Every
/// workload view is a strict subview (backing has trailing guard bytes), so
/// `to_owned()` allocates and copies a fresh `Bytes` on every timed call.
fn xxh64_one_shot_adapters(
  w : OneShotWorkload,
) -> Array[(String, () -> UInt64)] {
  [
    ("own-scalar", () => @xxhash.xxh64(w.data, seed=w.seed64, simd=false)),
    ("own-simd", () => @xxhash.xxh64(w.data, seed=w.seed64, simd=true)),
    (
      "mooncrypt",
      () => {
        @mooncrypt.xxhash(w.data, kind=@mooncrypt.Kind::Xxh64, seed=w.seed64)
      },
    ),
    ("tonyfettes", () => @tonyfettes.xxh64(w.data.to_owned(), seed=w.seed64)),
  ]
}

///|
/// Builds timed streaming adapters over prepared chunk slices. Hasher creation,
/// every `update(chunk)` call, and `value()` are inside the timed callback.
fn stream_adapters(
  w : StreamWorkload,
  is_xxh32 : Bool,
) -> Array[(String, () -> UInt64)] {
  if is_xxh32 {
    [
      (
        "own-scalar",
        () => {
          let h = @xxhash.Xxh32::new(seed=w.seed32, simd=false)
          for chunk in w.chunks {
            h.update(chunk)
          }
          h.value().to_uint64()
        },
      ),
      (
        "own-simd",
        () => {
          let h = @xxhash.Xxh32::new(seed=w.seed32, simd=true)
          for chunk in w.chunks {
            h.update(chunk)
          }
          h.value().to_uint64()
        },
      ),
      (
        "mooncrypt",
        () => {
          let h = @mooncrypt.Xxh::new(
            kind=@mooncrypt.Kind::Xxh32,
            seed=w.seed32.to_uint64(),
          )
          for chunk in w.chunks {
            h.update(chunk)
          }
          h.value()
        },
      ),
    ]
  } else {
    [
      (
        "own-scalar",
        () => {
          let h = @xxhash.Xxh64::new(seed=w.seed64, simd=false)
          for chunk in w.chunks {
            h.update(chunk)
          }
          h.value()
        },
      ),
      (
        "own-simd",
        () => {
          let h = @xxhash.Xxh64::new(seed=w.seed64, simd=true)
          for chunk in w.chunks {
            h.update(chunk)
          }
          h.value()
        },
      ),
      (
        "mooncrypt",
        () => {
          let h = @mooncrypt.Xxh::new(
            kind=@mooncrypt.Kind::Xxh64,
            seed=w.seed64,
          )
          for chunk in w.chunks {
            h.update(chunk)
          }
          h.value()
        },
      ),
    ]
  }
}

///|
test "comparison seeds and mooncrypt XXH32 high bits match contract" {
  for seed32 in [0U, 1U, 0x9E3779B1U, 0x7FFFFFFFU] {
    for size in [0, 1, 15, 16, 17, 31, 32, 63, 4096] {
      let backing = make_input(size + 5, seed32.to_uint64() + size.to_uint64())
      let view = backing[3:3 + size]
      let expected_w32 = @xxhash.xxh32(view, seed=seed32).to_uint64()
      assert_eq(ref_xxh32(view, seed32).to_uint64(), expected_w32)
      let mc = @mooncrypt.xxhash(
        view,
        kind=@mooncrypt.Kind::Xxh32,
        seed=seed32.to_uint64(),
      )
      assert_eq(mc >> 32, 0UL)
      assert_eq(mc, expected_w32)
      assert_eq(
        @tonyfettes.xxh64(view.to_owned(), seed=seed32.to_uint64()),
        @xxhash.xxh64(view, seed=seed32.to_uint64()),
      )
    }
  }
}

///|
test "xxhash benchmark adapters agree on all workloads and seeds" {
  for w in one_shot_workloads() {
    for (_, run) in xxh32_one_shot_adapters(w) {
      assert_eq(run(), w.expected32.to_uint64())
      assert_eq(w.expected32, @xxhash.xxh32(w.data, seed=w.seed32, simd=false))
    }
    for (_, run) in xxh64_one_shot_adapters(w) {
      assert_eq(run(), w.expected64)
      assert_eq(w.expected64, @xxhash.xxh64(w.data, seed=w.seed64, simd=false))
    }
  }
  for w in stream_workloads() {
    for (_, run) in stream_adapters(w, w.is_xxh32) {
      if w.is_xxh32 {
        assert_eq(run(), w.expected32.to_uint64())
      } else {
        assert_eq(run(), w.expected64)
      }
    }
  }
}

///|
test "bench xxhash one-shot and streaming public APIs" (bench : @bench.T) {
  let reversed = @env.get_env_var("XXHASH_BENCHMARK_REVERSE") == Some("1")
  for w in one_shot_workloads() {
    if w.is_xxh32 {
      let cases = xxh32_one_shot_adapters(w)
      for i in 0..<cases.length() {
        let index = if reversed { cases.length() - i - 1 } else { i }
        let (implementation, run) = cases[index]
        assert_eq(run(), w.expected32.to_uint64())
        bench.bench(
          name="\{w.name}:\{implementation}:\{w.data.length()}:\{w.offset}",
          () => bench.keep(run()),
        )
      }
    } else {
      let cases = xxh64_one_shot_adapters(w)
      for i in 0..<cases.length() {
        let index = if reversed { cases.length() - i - 1 } else { i }
        let (implementation, run) = cases[index]
        assert_eq(run(), w.expected64)
        bench.bench(
          name="\{w.name}:\{implementation}:\{w.data.length()}:\{w.offset}",
          () => bench.keep(run()),
        )
      }
    }
  }
  for w in stream_workloads() {
    let cases = stream_adapters(w, w.is_xxh32)
    for i in 0..<cases.length() {
      let index = if reversed { cases.length() - i - 1 } else { i }
      let (implementation, run) = cases[index]
      if w.is_xxh32 {
        assert_eq(run(), w.expected32.to_uint64())
      } else {
        assert_eq(run(), w.expected64)
      }
      bench.bench(
        name="\{w.name}:\{implementation}:\{w.total_bytes}:\{w.offset}",
        () => bench.keep(run()),
      )
    }
  }
  println("BENCHMARK_RESULTS " + bench.dump_summaries())
}
