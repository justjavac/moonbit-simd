// Four-backend cross-checks between `justjavac/snappy` (`@snappy`) and
// `gaato/snappy` (`@snappycmp`) raw APIs, using only imports declared in
// `benchmarks/snappy/moon.pkg` (no `gaato/codec` import or error type names).

///|
/// Deterministic xorshift32 step for cross-check input generation.
fn cx_next_u32(s : UInt32) -> UInt32 {
  let mut x = s
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  x
}

///|
/// Pads `data` into a fresh backing buffer at `voff` with sentinel prefix/suffix.
fn cx_pad(data : Bytes, voff : Int32, tail_pad : Int32) -> Bytes {
  let arr : FixedArray[Byte] = FixedArray::make(
    voff + data.length() + tail_pad,
    b'\x5A',
  )
  for i in 0..<data.length() {
    arr[voff + i] = data[i]
  }
  arr.unsafe_reinterpret_as_bytes()
}

///|
/// Decodes with `gaato` `decompress_raw` or fails with a recoverable `Failure`
/// (never names `@codec.CodecError`).
fn cx_expect_gaato(
  input : BytesView,
  max_output : Int32,
) -> Bytes raise Failure {
  try @snappycmp.decompress_raw(input, max_output~) catch {
    _ => fail("gaato decompress_raw failed unexpectedly")
  } noraise {
    out => out
  }
}

///|
/// Decodes with `@snappy.decompress` or fails with a recoverable `Failure`.
fn cx_expect_own(
  input : BytesView,
  max_output : Int32,
  expected_size : Int32,
  simd : Bool,
) -> Bytes raise Failure {
  try @snappy.decompress(input, max_output~, expected_size~, simd~) catch {
    e => fail("own decompress failed unexpectedly: \{e.to_string()}")
  } noraise {
    out => out
  }
}

///|
/// Returns `true` iff `gaato` `decompress_raw` raises on `input`.
fn cx_gaato_fails(input : BytesView, max_output : Int32) -> Bool {
  try @snappycmp.decompress_raw(input, max_output~) catch {
    _ => true
  } noraise {
    _ => false
  }
}

///|
/// Returns `true` iff `@snappy.decompress` raises `SnappyError` on `input`.
fn cx_own_fails(
  input : BytesView,
  max_output : Int32,
  expected_size : Int32,
  simd : Bool,
) -> Bool {
  try {
    @snappy.decompress(input, max_output~, expected_size~, simd~) |> ignore
    false
  } catch {
    _ => true
  } noraise {
    _ => false
  }
}

///|
/// Cross-checks one uncompressed `orig` and its view `view` (`view` slice of
/// `orig` bytes at offset `voff`) in both directions with `gaato` across both
/// `simd` settings, asserting exact byte equality with `orig`.
fn cx_cross_one(view : BytesView, orig : Bytes, voff : Int32) -> Unit raise {
  let n = orig.length()
  assert_eq(view.length(), n)
  assert_eq(view.start_offset(), voff)
  assert_eq(view.to_owned(), orig)
  for simd in [false, true] {
    let co = @snappy.compress(view, simd~)
    assert_eq(co, @snappy.compress(view, simd=false))
    assert_true(co.length() <= @snappy.compress_bound(n))
    assert_true(
      co.length().to_int64() <= @snappycmp.raw_compress_bound(n.to_int64()),
    )
    assert_eq(cx_expect_gaato(co[:], n), orig)
    assert_eq(cx_expect_gaato(co[:], n + 32), orig)
    assert_eq(cx_expect_own(co[:], n, n, simd), orig)
    assert_eq(cx_expect_own(co[:], n + 32, -1, simd), orig)
  }
  let cg = @snappycmp.compress_raw(view)
  assert_eq(cx_expect_gaato(cg[:], n), orig)
  for simd in [false, true] {
    assert_eq(cx_expect_own(cg[:], n, n, simd), orig)
    assert_eq(cx_expect_own(cg[:], n + 64, -1, simd), orig)
  }
  // Also compress `orig` via padded view at `voff` to ensure offset independence.
  let ob = cx_pad(orig, voff, 11)
  let ov = ob[voff:voff + n]
  assert_eq(
    @snappy.compress(ov, simd=true),
    @snappy.compress(orig[:], simd=false),
  )
}

///|
test "cross-checks with gaato across 300 random inputs and view offsets 0..15" {
  let mut s = 0x51A7C0DEU
  for i in 0..<300 {
    s = cx_next_u32(s)
    let n = if i < 60 { i } else { (s % 6001U).reinterpret_as_int() }
    let voff = ((s >> 8) & 0xFU).reinterpret_as_int()
    let period = ((s >> 16) & 0x3FU).reinterpret_as_int() + 1
    let kind = i % 6
    let orig = Bytes::makei(n, idx => {
      match kind {
        0 => {
          s = cx_next_u32(s)
          (s & 0xFFU).to_byte()
        }
        1 => b'\x00'
        2 => (idx % period * 19 + 5).to_byte()
        3 => {
          let words = b"snappy raw crosscheck words "
          words[(idx + idx / 17) % 26]
        }
        4 => if idx % 64 < 56 { b'\x7F' } else { (idx & 0xFF).to_byte() }
        _ => {
          s = cx_next_u32(s)
          if s % 4U == 0U {
            (s & 0xFFU).to_byte()
          } else {
            (idx % period * 3).to_byte()
          }
        }
      }
    })
    let backing = cx_pad(orig, voff, 13)
    let view = backing[voff:voff + n]
    cx_cross_one(view, orig, voff)
  }
}

///|
test "cross-checks with gaato at 64 KiB fragment and hash window boundaries" {
  let sizes = [
    15, 16, 60, 61, 255, 256, 257, 2047, 2048, 32767, 32768, 32769, 65534, 65535,
    65536, 65537, 65550, 65551, 65552, 131071, 131072, 131073, 262144,
  ]
  for n in sizes {
    for kind in 0..<4 {
      let voff = kind % 8 * 2 + 1
      let orig = Bytes::makei(n, idx => {
        match kind {
          0 => (idx % 251 * 7).to_byte()
          1 => {
            let w = b"the stream of snappy copies and literals "
            w[idx % w.length()]
          }
          2 => if idx % 4093 < 4080 { b'\x00' } else { (idx % 251).to_byte() }
          _ => (((idx * 1103515245 + 12345) >> 16) & 0xFF).to_byte()
        }
      })
      let backing = cx_pad(orig, voff, 16)
      let view = backing[voff:voff + n]
      cx_cross_one(view, orig, voff)
    }
  }
  // Large 2 MiB periodic and mixed stream crosses many 64 KiB fragments.
  for n in [2097152, 2097153] {
    let orig = Bytes::makei(n, idx => {
      ((idx * 13 + idx / 65536) & 0xFF).to_byte()
    })
    let voff = 3
    let backing = cx_pad(orig, voff, 16)
    cx_cross_one(backing[voff:voff + n], orig, voff)
  }
}

///|
test "compress_bound agrees with gaato raw_compress_bound on non-negative sizes" {
  for
    n in [
      0, 1, 2, 3, 5, 6, 7, 15, 60, 61, 255, 256, 1024, 4096, 32767, 32768, 65535,
      65536, 65537, 1048576, 10000000, 1840700242,
    ] {
    assert_eq(
      @snappy.compress_bound(n).to_int64(),
      @snappycmp.raw_compress_bound(n.to_int64()),
    )
  }
  assert_eq(@snappy.compress_bound(-1), 0)
  assert_eq(@snappy.compress_bound(1840700243), 0)
}

///|
test "max_output limits and empty streams agree in accept and reject behavior with gaato" {
  // Empty raw stream b"\x00" accepted by both with max_output=0 and rejected by ours below 0.
  assert_eq(cx_expect_own(b"\x00", 0, -1, true), b"")
  assert_eq(cx_expect_own(b"\x00", 0, -1, false), b"")
  assert_eq(try! @snappycmp.decompress_raw(b"\x00", max_output=0), b"")
  assert_true(cx_gaato_fails(b"", 100))
  assert_true(cx_own_fails(b"", 100, -1, false))
  assert_true(cx_own_fails(b"", 100, -1, true))
  assert_true(cx_gaato_fails(b"\x00", 0) == false)
  // Non-empty stream exceeding max_output raises in both.
  for n in [1, 16, 100, 4096, 70000] {
    let orig = Bytes::makei(n, i => (i % 17).to_byte())
    let co = @snappy.compress(orig[:])
    let cg = @snappycmp.compress_raw(orig[:])
    assert_true(cx_own_fails(co[:], n - 1, -1, false))
    assert_true(cx_own_fails(co[:], n - 1, -1, true))
    assert_true(cx_gaato_fails(co[:], n - 1))
    assert_true(cx_gaato_fails(cg[:], n - 1))
    assert_eq(cx_expect_gaato(co[:], n), orig)
    assert_eq(cx_expect_own(cg[:], n, n, true), orig)
    // expected_size mismatch raises in ours (LengthMismatch) and exact capacity check.
    assert_true(cx_own_fails(co[:], n + 10, n + 1, true))
    assert_true(cx_own_fails(co[:], n + 10, n - 1, false))
  }
  // gaato compress_raw(b"") equals ours b"\x00" and cross-decodes to empty.
  assert_eq(@snappycmp.compress_raw(b""), b"\x00")
  assert_eq(@snappycmp.compress_raw(b""[:]), @snappy.compress(b""[:]))
}
