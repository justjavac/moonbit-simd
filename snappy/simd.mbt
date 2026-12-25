///|
/// Counts equal bytes at `src[a..]` and `src[b..]` strictly before `limit` using
/// 16-byte `V128` byte equality and bitmasks (`i8x16_eq` + `i8x16_bitmask`) with
/// `V128` vectors built from backing-`Bytes` 64-bit intrinsic loads (inlined to
/// SSE2/Wasm SIMD128 loads without `BytesView` wrapper calls), then a byte tail.
/// Uses only SSE2/Wasm SIMD128 primitives (no byte shuffles). Caller guarantees
/// `0 <= b < a`, `a <= limit`, and `limit <= src.length()`. Returns the exact
/// count in `0..(limit - a)`, equal to `count_match_scalar` on the same arguments.
#cfg(any(target="native", target="wasm"))
#inline
fn count_match_simd(
  src : BytesView,
  a : Int32,
  b : Int32,
  limit : Int32,
) -> Int32 {
  let buf = src.data()
  let base = src.start_offset()
  let mut i = a
  let mut j = b
  while limit - i >= 16 {
    let va = @simd.i64x2_replace_lane(
      @simd.i64x2_splat(buf.unsafe_read_uint64_le(base + i)),
      buf.unsafe_read_uint64_le(base + i + 8),
      1,
    )
    let vb = @simd.i64x2_replace_lane(
      @simd.i64x2_splat(buf.unsafe_read_uint64_le(base + j)),
      buf.unsafe_read_uint64_le(base + j + 8),
      1,
    )
    let diff = @simd.i8x16_bitmask(@simd.i8x16_eq(va, vb)) ^ 0xFFFF
    if diff != 0 {
      return i - a + diff.ctz()
    }
    i += 16
    j += 16
  }
  while limit - i >= 8 {
    let diff = buf.unsafe_read_uint64_le(base + i) ^
      buf.unsafe_read_uint64_le(base + j)
    if diff != 0UL {
      return i - a + (diff.ctz() >> 3)
    }
    i += 8
    j += 8
  }
  while i < limit {
    if buf.unsafe_get(base + i) != buf.unsafe_get(base + j) {
      break
    }
    i += 1
    j += 1
  }
  i - a
}

///|
/// Copies exactly `len` non-overlapping literal bytes from `src` at `src_off`
/// to `dst` at `dst_off` using 16-byte `V128` stores (vectors built from
/// backing-`Bytes` 64-bit intrinsic loads) while at least 16 bytes remain, then
/// an optional 8-byte word copy and `< 8` byte tail. Caller guarantees
/// `src_off >= 0`, `dst_off >= 0`, `len >= 0`, `src_off + len <= src.length()`,
/// and `dst_off + len <= dst.length()`. Never reads past `src_off + len` and never
/// writes past `dst_off + len`.
#cfg(any(target="native", target="wasm"))
#inline
fn copy_literals_simd(
  src : BytesView,
  src_off : Int32,
  dst : FixedArray[Byte],
  dst_off : Int32,
  len : Int32,
) -> Unit {
  let buf = src.data()
  let base = src.start_offset()
  let mut i = 0
  while len - i >= 16 {
    let v = @simd.i64x2_replace_lane(
      @simd.i64x2_splat(buf.unsafe_read_uint64_le(base + src_off + i)),
      buf.unsafe_read_uint64_le(base + src_off + i + 8),
      1,
    )
    @simd.v128_store(dst, dst_off + i, v)
    i += 16
  }
  if len - i >= 8 {
    dst.unsafe_write_uint64_le(
      dst_off + i,
      buf.unsafe_read_uint64_le(base + src_off + i),
    )
    i += 8
  }
  while i < len {
    dst.unsafe_set(dst_off + i, buf.unsafe_get(base + src_off + i))
    i += 1
  }
}

///|
/// Copies exactly `len` overlap-safe match bytes from `dst` at `dst_off - offset`
/// to `dst` at `dst_off` using bounded `V128` loads/stores for `offset >= 16`
/// (direct 16-byte stride) and `offset == 1` (byte splat), period-aligned vector
/// strides for `2 <= offset < 16` with `len >= 32`, and scalar copy below 32 bytes
/// for small offsets. Caller guarantees `offset >= 1`, `offset <= dst_off`,
/// `len >= 0`, and `dst_off + len <= dst.length()`. Never reads unwritten match
/// bytes and never writes any byte at or past `dst_off + len`.
#cfg(any(target="native", target="wasm"))
#inline
fn copy_match_simd(
  dst : FixedArray[Byte],
  dst_off : Int32,
  offset : Int32,
  len : Int32,
) -> Unit {
  if offset >= 16 {
    let src = dst_off - offset
    let wb = dst.unsafe_reinterpret_as_bytes()
    let mut i = 0
    while len - i >= 16 {
      let v = @simd.v128_load(dst, src + i)
      @simd.v128_store(dst, dst_off + i, v)
      i += 16
    }
    if len - i >= 8 {
      dst.unsafe_write_uint64_le(dst_off + i, wb.unsafe_read_uint64_le(src + i))
      i += 8
    }
    while i < len {
      dst.unsafe_set(dst_off + i, wb.unsafe_get(src + i))
      i += 1
    }
  } else if offset == 1 {
    let b = dst.unsafe_get(dst_off - 1)
    let v = @simd.i8x16_splat(b)
    let mut i = 0
    while len - i >= 16 {
      @simd.v128_store(dst, dst_off + i, v)
      i += 16
    }
    while i < len {
      dst.unsafe_set(dst_off + i, b)
      i += 1
    }
  } else if len < 32 {
    copy_match_scalar(dst, dst_off, offset, len)
  } else {
    let period_bytes = (16 + offset - 1) / offset * offset
    for i in 0..<period_bytes {
      dst.unsafe_set(dst_off + i, dst.unsafe_get(dst_off - offset + i))
    }
    let mut done = period_bytes
    while len - done >= 16 {
      let v = @simd.v128_load(dst, dst_off + done - period_bytes)
      @simd.v128_store(dst, dst_off + done, v)
      done += 16
    }
    while done < len {
      dst.unsafe_set(
        dst_off + done,
        dst.unsafe_get(dst_off + done - period_bytes),
      )
      done += 1
    }
  }
}
