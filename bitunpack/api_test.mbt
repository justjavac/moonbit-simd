///|
/// Captures a raising `unpack` call into `Some(error)` or `None` on success.
fn capture_unpack_error(
  f : () -> Array[Int64] raise @bitunpack.BitUnpackError,
) -> @bitunpack.BitUnpackError? {
  try f() catch {
    err => Some(err)
  } noraise {
    _ => None
  }
}

///|
/// Builds zero-filled `Bytes` of exact length `n` for validation tests.
fn zero_bytes(n : Int32) -> Bytes {
  FixedArray::make(n, b'\x00').unsafe_reinterpret_as_bytes()
}

///|
test "invalid bit_width and count and max_values raise exact variants and fields" {
  let v8 = zero_bytes(8)
  assert_eq(
    capture_unpack_error(() => @bitunpack.unpack(v8, -1, 0)),
    Some(@bitunpack.BitUnpackError::InvalidBitWidth(width=-1)),
  )
  assert_eq(
    capture_unpack_error(() => @bitunpack.unpack(v8, 33, 0)),
    Some(@bitunpack.BitUnpackError::InvalidBitWidth(width=33)),
  )
  assert_eq(
    capture_unpack_error(() => @bitunpack.unpack(v8, 64, 0)),
    Some(@bitunpack.BitUnpackError::InvalidBitWidth(width=64)),
  )
  assert_eq(
    capture_unpack_error(() => @bitunpack.unpack(v8, -100, 5, max_values=-1)),
    Some(@bitunpack.BitUnpackError::InvalidBitWidth(width=-100)),
  )
  assert_eq(
    capture_unpack_error(() => @bitunpack.unpack(v8, 0, -1)),
    Some(@bitunpack.BitUnpackError::InvalidCount(count=-1)),
  )
  assert_eq(
    capture_unpack_error(() => @bitunpack.unpack(v8, 12, -7, max_values=-1)),
    Some(@bitunpack.BitUnpackError::InvalidCount(count=-7)),
  )
  assert_eq(
    capture_unpack_error(() => @bitunpack.unpack(v8, 0, 11, max_values=10)),
    Some(@bitunpack.BitUnpackError::TooManyValues(count=11, max_values=10)),
  )
  assert_eq(
    capture_unpack_error(() => @bitunpack.unpack(v8, 5, 20, max_values=-1)),
    Some(@bitunpack.BitUnpackError::TooManyValues(count=20, max_values=-1)),
  )
  assert_eq(
    capture_unpack_error(() => @bitunpack.unpack(v8, 5, 0, max_values=-1)),
    Some(@bitunpack.BitUnpackError::TooManyValues(count=0, max_values=-1)),
  )
  assert_eq(
    capture_unpack_error(() => @bitunpack.unpack(v8, 5, 1, max_values=0)),
    Some(@bitunpack.BitUnpackError::TooManyValues(count=1, max_values=0)),
  )
}

///|
test "error precedence order matches bit_width then count then cap then length" {
  let empty : BytesView = zero_bytes(0)
  assert_eq(
    capture_unpack_error(() => @bitunpack.unpack(empty, -1, -1, max_values=-5)),
    Some(@bitunpack.BitUnpackError::InvalidBitWidth(width=-1)),
  )
  assert_eq(
    capture_unpack_error(() => @bitunpack.unpack(empty, 33, 5, max_values=1)),
    Some(@bitunpack.BitUnpackError::InvalidBitWidth(width=33)),
  )
  assert_eq(
    capture_unpack_error(() => @bitunpack.unpack(empty, 12, -1, max_values=-5)),
    Some(@bitunpack.BitUnpackError::InvalidCount(count=-1)),
  )
  assert_eq(
    capture_unpack_error(() => @bitunpack.unpack(empty, 0, -1, max_values=-5)),
    Some(@bitunpack.BitUnpackError::InvalidCount(count=-1)),
  )
  assert_eq(
    capture_unpack_error(() => @bitunpack.unpack(empty, 12, 10, max_values=5)),
    Some(@bitunpack.BitUnpackError::TooManyValues(count=10, max_values=5)),
  )
  assert_eq(
    capture_unpack_error(() => @bitunpack.unpack(empty, 12, 10, max_values=20)),
    Some(@bitunpack.BitUnpackError::Truncated(needed=15, available=0)),
  )
  assert_eq(
    capture_unpack_error(() => {
      @bitunpack.unpack(empty, 12, 10, max_values=20, simd=false)
    }),
    Some(@bitunpack.BitUnpackError::Truncated(needed=15, available=0)),
  )
}

///|
test "truncated inputs report exact byte fields on exact and offset views" {
  let backing = kat_wrap_backing(zero_bytes(512), 13, 11)
  let w_list : Array[Int32] = []
  for w in 1..<=32 {
    w_list.push(w)
  }
  let count_list : Array[Int32] = [1, 2, 3, 7, 8, 9, 33, 64, 65, 100]
  for w in w_list {
    for count in count_list {
      let need = (w * count + 7) / 8
      let full_view : BytesView = backing[13:13 + need]
      let r_full = @bitunpack.unpack(full_view, w, count, simd=false)
      assert_eq(r_full.length(), count)
      let short_view : BytesView = backing[13:13 + need - 1]
      assert_eq(short_view.length(), need - 1)
      for simd_mode in [false, true] {
        assert_eq(
          capture_unpack_error(() => {
            @bitunpack.unpack(short_view, w, count, simd=simd_mode)
          }),
          Some(
            @bitunpack.BitUnpackError::Truncated(
              needed=need,
              available=need - 1,
            ),
          ),
        )
      }
      let end_short : BytesView = backing[13 + 1:13 + need]
      assert_eq(end_short.length(), need - 1)
      assert_eq(
        capture_unpack_error(() => @bitunpack.unpack(end_short, w, count)),
        Some(
          @bitunpack.BitUnpackError::Truncated(needed=need, available=need - 1),
        ),
      )
    }
  }
  // Specific hand-checked byte counts.
  let four_bytes : BytesView = zero_bytes(4)
  assert_eq(
    capture_unpack_error(() => @bitunpack.unpack(four_bytes, 12, 3)),
    Some(@bitunpack.BitUnpackError::Truncated(needed=5, available=4)),
  )
  let one_byte : BytesView = zero_bytes(1)
  assert_eq(
    capture_unpack_error(() => @bitunpack.unpack(one_byte, 1, 9)),
    Some(@bitunpack.BitUnpackError::Truncated(needed=2, available=1)),
  )
  assert_eq(
    capture_unpack_error(() => @bitunpack.unpack(one_byte, 32, 1)),
    Some(@bitunpack.BitUnpackError::Truncated(needed=4, available=1)),
  )
}

///|
test "bit_width zero needs zero bytes and max_values defaults to 16777216" {
  let empty : BytesView = zero_bytes(0)
  let zeros = try! @bitunpack.unpack(empty, 0, 50, simd=false)
  assert_eq(zeros, Array::make(50, 0L))
  let zeros_simd = try! @bitunpack.unpack(empty, 0, 50, simd=true)
  assert_eq(zeros_simd, zeros)
  assert_true(!physical_equal(zeros, zeros_simd))
  let ones : BytesView = b"\xFF\xFF\xFF\xFF"
  assert_eq(try! @bitunpack.unpack(ones, 0, 4), [0L, 0L, 0L, 0L])
  assert_eq(try! @bitunpack.unpack(empty, 0, 0), [])
  assert_eq(try! @bitunpack.unpack(empty, 32, 0), [])
  // Default cap is proven by the exact max_values field reported on overflow
  // without allocating a huge output array, and by admitting 20000 values.
  assert_eq(
    capture_unpack_error(() => @bitunpack.unpack(empty, 0, 16777217)),
    Some(
      @bitunpack.BitUnpackError::TooManyValues(
        count=16777217,
        max_values=16777216,
      ),
    ),
  )
  let twenty_k = try! @bitunpack.unpack(empty, 0, 20000)
  assert_eq(twenty_k.length(), 20000)
  assert_eq(twenty_k[0], 0L)
  assert_eq(twenty_k[19999], 0L)
  assert_eq(
    capture_unpack_error(() => {
      @bitunpack.unpack(empty, 0, 20001, max_values=20000)
    }),
    Some(
      @bitunpack.BitUnpackError::TooManyValues(count=20001, max_values=20000),
    ),
  )
}

///|
test "32-bit unsigned extremes stay positive Int64 for all kernels and counts" {
  let patterns : Array[Array[Int64]] = [
    [0L, 4294967295L, 2147483648L, 2147483647L],
    [4294967295L, 4294967295L, 4294967295L, 4294967295L],
  ]
  for values in patterns {
    let packed = test_ref_pack(values, 32)
    assert_eq(packed.length(), values.length() * 4)
    let view : BytesView = packed[0:packed.length()]
    assert_eq(
      try! @bitunpack.unpack(view, 32, values.length(), simd=false),
      values,
    )
    assert_eq(
      try! @bitunpack.unpack(view, 32, values.length(), simd=true),
      values,
    )
  }
  // Larger than MIN_SIMD_COUNT to exercise SIMD dispatch thresholds on native/wasm.
  let big_vals = Array::make(4097, 0L)
  for i in 0..<big_vals.length() {
    big_vals[i] = if i % 3 == 0 {
      4294967295L
    } else if i % 3 == 1 {
      2147483648L
    } else {
      (i.to_int64() * 2654435761L) & 0xFFFFFFFFL
    }
  }
  let packed = test_ref_pack(big_vals, 32)
  let wrapped = kat_wrap_backing(packed, 3, 0)
  let view : BytesView = wrapped[3:3 + packed.length()]
  assert_eq(
    try! @bitunpack.unpack(view, 32, big_vals.length(), simd=false),
    big_vals,
  )
  assert_eq(
    try! @bitunpack.unpack(view, 32, big_vals.length(), simd=true),
    big_vals,
  )
}

///|
test "large differential sweeps across all widths counts offsets match reference" {
  let counts : Array[Int32] = [
    0, 1, 2, 3, 5, 7, 8, 9, 15, 16, 17, 31, 32, 33, 63, 64, 65, 127, 128, 129, 255,
    256, 257, 511, 512, 513, 1000, 1024, 1025, 4096, 4097,
  ]
  let offsets : Array[Int32] = [0, 1, 3, 7, 15, 31]
  for w in 0..<=32 {
    let mask = (1UL << w) - 1UL
    for count in counts {
      let rng = test_rng(
        (w.to_uint64() << 40) ^ (count.to_uint64() + 0x9E3779B97F4A7C15UL),
      )
      let values = Array::make(count, 0L)
      for i in 0..<count {
        values[i] = (rng() & mask).reinterpret_as_int64()
      }
      let packed = test_ref_pack(values, w)
      let need = packed.length()
      assert_eq(need, (count * w + 7) / 8)
      for off in offsets {
        let backing = kat_wrap_backing(packed, off, 23)
        let snapshot = backing
        let view : BytesView = backing[off:off + need]
        assert_eq(test_ref_unpack(view, w, count), values)
        assert_eq(try! @bitunpack.unpack(view, w, count, simd=false), values)
        assert_eq(try! @bitunpack.unpack(view, w, count, simd=true), values)
        assert_eq(backing, snapshot)
        if count == 64 || count == 65 || count == 1025 {
          let exact_backing = kat_wrap_backing(packed, off, 0)
          let exact_view : BytesView = exact_backing[off:off + need]
          assert_eq(
            try! @bitunpack.unpack(exact_view, w, count, simd=false),
            values,
          )
          assert_eq(
            try! @bitunpack.unpack(exact_view, w, count, simd=true),
            values,
          )
        }
      }
    }
  }
}

///|
test "BitUnpackError Show and to_string include diagnostic fields" {
  let e1 = @bitunpack.BitUnpackError::InvalidBitWidth(width=33)
  assert_true(e1.to_string().contains("33"))
  let e2 = @bitunpack.BitUnpackError::InvalidCount(count=-3)
  assert_true(e2.to_string().contains("-3"))
  let e3 = @bitunpack.BitUnpackError::TooManyValues(count=20, max_values=10)
  assert_true(e3.to_string().contains("20") && e3.to_string().contains("10"))
  let e4 = @bitunpack.BitUnpackError::Truncated(needed=9, available=4)
  assert_true(e4.to_string().contains("9") && e4.to_string().contains("4"))
  assert_eq(e4, @bitunpack.BitUnpackError::Truncated(needed=9, available=4))
  assert_true(e4 != e1)
}
