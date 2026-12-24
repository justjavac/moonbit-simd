///|
/// Counts equal bytes at `src[a..]` and `src[b..]` strictly before `limit` using
/// 16-byte `V128` byte equality and bitmasks (`i8x16_eq` + `i8x16_bitmask`), then
/// 32-bit word and byte tails. Uses only SSE2/Wasm SIMD128 primitives (no byte
/// shuffles). Caller guarantees `0 <= b < a`, `a <= limit`, and
/// `limit <= src.length()`. Returns the exact count in `0..(limit - a)`, equal
/// to `count_match_scalar` on the same arguments.
#cfg(any(target="native", target="wasm"))
#inline
fn count_match_simd(
  src : BytesView,
  a : Int32,
  b : Int32,
  limit : Int32,
) -> Int32 {
  let start = a
  let mut i = a
  let mut j = b
  while limit - i >= 16 {
    let va = src.unsafe_extract_v128_aligned(i)
    let vb = src.unsafe_extract_v128_aligned(j)
    let diff = @simd.i8x16_bitmask(@simd.i8x16_eq(va, vb)) ^ 0xFFFF
    if diff != 0 {
      return i - start + diff.ctz()
    }
    i += 16
    j += 16
  }
  while limit - i >= 4 {
    let diff = src.unsafe_read_uint32_le(i) ^ src.unsafe_read_uint32_le(j)
    if diff != 0 {
      return i - start + (diff.ctz() >> 3)
    }
    i += 4
    j += 4
  }
  while i < limit {
    if src.unsafe_get(i) != src.unsafe_get(j) {
      break
    }
    i += 1
    j += 1
  }
  i - start
}

///|
/// Copies exactly `len` non-overlapping literal bytes from `src` at `src_off`
/// to `dst` at `dst_off` using 16-byte `V128` load/stores while at least 16
/// bytes remain, then 4-byte word copies and a `< 4` byte tail. Caller guarantees
/// `src_off >= 0`,
/// `dst_off >= 0`, `len >= 0`, `src_off + len <= src.length()`, and
/// `dst_off + len <= dst.length()`. Never reads past `src_off + len` and never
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
  let mut i = 0
  while len - i >= 16 {
    let v = src.unsafe_extract_v128_aligned(src_off + i)
    @simd.v128_store(dst, dst_off + i, v)
    i += 16
  }
  while len - i >= 4 {
    dst.unsafe_write_uint32_le(
      dst_off + i,
      src.unsafe_read_uint32_le(src_off + i),
    )
    i += 4
  }
  while i < len {
    dst.unsafe_set(dst_off + i, src.unsafe_get(src_off + i))
    i += 1
  }
}

///|
/// Copies exactly `len` overlap-safe match bytes from `dst` at `dst_off - offset`
/// to `dst` at `dst_off` using bounded `V128` loads/stores for `offset >= 16`
/// (direct 16-byte stride) and `offset == 1` (byte splat), period-aligned vector
/// strides only for long small-offset matches (`2 <= offset < 16` and
/// `len >= 32`), and a direct byte loop for short small-offset matches (no
/// integer division). Caller guarantees `offset >= 1`, `offset <= dst_off`,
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
    let bytes = dst.unsafe_reinterpret_as_bytes()
    let mut i = 0
    while len - i >= 16 {
      let v = @simd.v128_load(dst, src + i)
      @simd.v128_store(dst, dst_off + i, v)
      i += 16
    }
    while len - i >= 4 {
      dst.unsafe_write_uint32_le(
        dst_off + i,
        bytes.unsafe_read_uint32_le(src + i),
      )
      i += 4
    }
    while i < len {
      dst.unsafe_set(dst_off + i, dst.unsafe_get(src + i))
      i += 1
    }
  } else if offset == 1 {
    let b = dst.unsafe_get(dst_off - 1)
    let v = @simd.i8x16_splat(b)
    let w = b.to_int().reinterpret_as_uint() * 0x01010101U
    let mut i = 0
    while len - i >= 16 {
      @simd.v128_store(dst, dst_off + i, v)
      i += 16
    }
    while len - i >= 4 {
      dst.unsafe_write_uint32_le(dst_off + i, w)
      i += 4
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
