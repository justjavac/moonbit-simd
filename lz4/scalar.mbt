///|
/// Counts equal bytes at `src[a..]` and `src[b..]` strictly before `limit` using
/// 64-bit little-endian XOR words and trailing-zero counts, then a byte tail.
/// Caller guarantees `0 <= b < a`, `a <= limit`, and `limit <= src.length()`.
/// Returns the exact count in `0..(limit - a)` independent of host endianness.
#cfg(not(target="js"))
#inline
fn count_match_scalar(
  src : BytesView,
  a : Int32,
  b : Int32,
  limit : Int32,
) -> Int32 {
  let start = a
  let mut i = a
  let mut j = b
  while limit - i >= 8 {
    let diff = src.unsafe_read_uint64_le(i) ^ src.unsafe_read_uint64_le(j)
    if diff != 0 {
      return i - start + (diff.ctz() >> 3)
    }
    i += 8
    j += 8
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
/// Counts equal bytes at `src[a..]` and `src[b..]` strictly before `limit` on
/// JavaScript using 32-bit XOR words (avoiding 64-bit BigInt arithmetic) and a
/// byte tail. Same argument guarantees and exact result as the 64-bit variant.
#cfg(target="js")
#inline
fn count_match_scalar(
  src : BytesView,
  a : Int32,
  b : Int32,
  limit : Int32,
) -> Int32 {
  let start = a
  let mut i = a
  let mut j = b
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
/// to `dst` at `dst_off` in 4-byte little-endian words plus exact byte tail.
/// Caller guarantees `src_off >= 0`, `dst_off >= 0`, `len >= 0`,
/// `src_off + len <= src.length()`, and `dst_off + len <= dst.length()`.
/// Never writes past `dst_off + len` and never uses host-endian or 64-bit ops.
#inline
fn copy_literals_scalar(
  src : BytesView,
  src_off : Int32,
  dst : FixedArray[Byte],
  dst_off : Int32,
  len : Int32,
) -> Unit {
  let mut i = 0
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
/// to `dst` at `dst_off`: 4-byte word splat for `offset == 1`, 4-byte words for
/// `offset >= 4` (each load wholly precedes the current write cursor), and a
/// byte-by-byte loop for `2 <= offset < 4`. Caller guarantees `offset >= 1`,
/// `offset <= dst_off`, `len >= 0`, and `dst_off + len <= dst.length()`. Never
/// writes any byte at or past `dst_off + len`.
#inline
fn copy_match_scalar(
  dst : FixedArray[Byte],
  dst_off : Int32,
  offset : Int32,
  len : Int32,
) -> Unit {
  let src = dst_off - offset
  let mut i = 0
  if offset == 1 {
    let b = dst.unsafe_get(src)
    let w = b.to_int().reinterpret_as_uint() * 0x01010101U
    while len - i >= 4 {
      dst.unsafe_write_uint32_le(dst_off + i, w)
      i += 4
    }
  } else if offset >= 4 {
    let bytes = dst.unsafe_reinterpret_as_bytes()
    while len - i >= 4 {
      dst.unsafe_write_uint32_le(
        dst_off + i,
        bytes.unsafe_read_uint32_le(src + i),
      )
      i += 4
    }
  }
  while i < len {
    dst.unsafe_set(dst_off + i, dst.unsafe_get(src + i))
    i += 1
  }
}

///|
/// Returns an exact-length owned `Bytes` view over the first `len` bytes of
/// `buf`, reusing `buf`'s allocation with zero copy when `len == buf.length()`
/// and copying only `buf[:len]` otherwise.
#inline
fn finish_bytes(buf : FixedArray[Byte], len : Int32) -> Bytes {
  let bytes = buf.unsafe_reinterpret_as_bytes()
  if len == bytes.length() {
    bytes
  } else {
    bytes[:len].to_owned()
  }
}
