///|
/// Counts equal bytes at `src[a..]` and `src[b..]` strictly before `limit` using
/// 64-bit little-endian XOR words and trailing-zero counts, then a byte tail.
/// Reads through the backing `Bytes` intrinsic so native/wasm loops inline to
/// unaligned word loads rather than `BytesView` wrapper calls.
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
  let buf = src.data()
  let base = src.start_offset()
  let mut i = a
  let mut j = b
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
  let buf = src.data()
  let base = src.start_offset()
  let mut i = a
  let mut j = b
  while limit - i >= 4 {
    let diff = buf.unsafe_read_uint32_le(base + i) ^
      buf.unsafe_read_uint32_le(base + j)
    if diff != 0U {
      return i - a + (diff.ctz() >> 3)
    }
    i += 4
    j += 4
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
/// to `dst` at `dst_off` in 8-byte little-endian words plus a 4-byte and byte tail.
/// Caller guarantees `src_off >= 0`, `dst_off >= 0`, `len >= 0`,
/// `src_off + len <= src.length()`, and `dst_off + len <= dst.length()`.
/// Never writes past `dst_off + len`.
#cfg(not(target="js"))
#inline
fn copy_literals_scalar(
  src : BytesView,
  src_off : Int32,
  dst : FixedArray[Byte],
  dst_off : Int32,
  len : Int32,
) -> Unit {
  let buf = src.data()
  let base = src.start_offset()
  let mut i = 0
  while len - i >= 8 {
    dst.unsafe_write_uint64_le(
      dst_off + i,
      buf.unsafe_read_uint64_le(base + src_off + i),
    )
    i += 8
  }
  if len - i >= 4 {
    dst.unsafe_write_uint32_le(
      dst_off + i,
      buf.unsafe_read_uint32_le(base + src_off + i),
    )
    i += 4
  }
  while i < len {
    dst.unsafe_set(dst_off + i, buf.unsafe_get(base + src_off + i))
    i += 1
  }
}

///|
/// JavaScript literal copy kernel using 32-bit little-endian words (no 64-bit
/// BigInt arithmetic) and an exact byte tail. Same caller guarantees as the
/// 64-bit variant; never writes past `dst_off + len`.
#cfg(target="js")
#inline
fn copy_literals_scalar(
  src : BytesView,
  src_off : Int32,
  dst : FixedArray[Byte],
  dst_off : Int32,
  len : Int32,
) -> Unit {
  let buf = src.data()
  let base = src.start_offset()
  let mut i = 0
  while len - i >= 4 {
    dst.unsafe_write_uint32_le(
      dst_off + i,
      buf.unsafe_read_uint32_le(base + src_off + i),
    )
    i += 4
  }
  while i < len {
    dst.unsafe_set(dst_off + i, buf.unsafe_get(base + src_off + i))
    i += 1
  }
}

///|
/// Copies exactly `len` overlap-safe match bytes from `dst` at `dst_off - offset`
/// to `dst` at `dst_off`: 4-byte word splat for `offset == 1`, 4-byte words for
/// `offset >= 4` (each load wholly precedes the current write cursor), and a
/// byte-by-byte loop for `2 <= offset < 4` and tails. Caller guarantees
/// `offset >= 1`, `offset <= dst_off`, `len >= 0`, and
/// `dst_off + len <= dst.length()`. Never writes any byte at or past `dst_off + len`.
#inline
fn copy_match_scalar(
  dst : FixedArray[Byte],
  dst_off : Int32,
  offset : Int32,
  len : Int32,
) -> Unit {
  let src = dst_off - offset
  let wb = dst.unsafe_reinterpret_as_bytes()
  let mut i = 0
  if offset == 1 {
    let w = wb.unsafe_get(src).to_uint() * 0x01010101U
    while len - i >= 4 {
      dst.unsafe_write_uint32_le(dst_off + i, w)
      i += 4
    }
  } else if offset >= 4 {
    while len - i >= 4 {
      dst.unsafe_write_uint32_le(dst_off + i, wb.unsafe_read_uint32_le(src + i))
      i += 4
    }
  }
  while i < len {
    dst.unsafe_set(dst_off + i, wb.unsafe_get(src + i))
    i += 1
  }
}

///|
/// Returns an exact-length owned `Bytes` value over the first `len` bytes of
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
