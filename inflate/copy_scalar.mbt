///|
/// Overlap-safe scalar LZ77 match copy writing EXACTLY `len` bytes into
/// `work[dst_off .. dst_off + len)` from `work[dst_off - distance ..]`.
///
/// Caller guarantees `work` capacity `dst_off + len <= work.length()`, initialized
/// history `1 <= distance <= dst_off` (so `dst_off - distance >= 0`), and `len >= 0`.
/// Never writes any byte at or beyond `dst_off + len`, so the destination buffer
/// needs zero slack and later matches never read speculative slack bytes.
/// For `distance >= 4` copies 4-byte little-endian words (reads of each word lie
/// entirely below the current write position `dst_off + i`, so every source byte
/// is already initialized); for `distance` 1..3 uses a byte-by-byte loop.
fn copy_match_scalar(
  work : FixedArray[Byte],
  dst_off : Int32,
  distance : Int32,
  len : Int32,
) -> Unit {
  let src = dst_off - distance
  let mut i = 0
  if distance >= 4 {
    let wb = work.unsafe_reinterpret_as_bytes()
    while i + 4 <= len {
      work.unsafe_write_uint32_le(
        dst_off + i,
        wb.unsafe_read_uint32_le(src + i),
      )
      i = i + 4
    }
  }
  while i < len {
    work.unsafe_set(dst_off + i, work.unsafe_get(src + i))
    i = i + 1
  }
}
