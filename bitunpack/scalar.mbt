///|
/// Reads a little-endian `UInt64` from `src` at backing byte offset `off` using
/// two `unsafe_read_uint32_le` compiler intrinsics.
///
/// Splitting into `u32` halves avoids C `uint64_t*` alignment UB on native
/// targets at arbitrary `Bytes`/`FixedArray` byte offsets (byte literals only
/// guarantee 4-byte alignment in C); the compiler still folds adjacent `u32`
/// loads on little-endian targets. Caller invariant: `0 <= off` and
/// `off + 8 <= src.length()`.
#inline
fn read_u64_le(src : Bytes, off : Int32) -> UInt64 {
  src.unsafe_read_uint32_le(off).to_uint64() |
  (src.unsafe_read_uint32_le(off + 4).to_uint64() << 32)
}

///|
/// Extracts one `bit_width`-bit unsigned value (masked by `mask`) starting at
/// view-relative bit offset `bit_off` from `src` beginning at view start `base`,
/// reading at most 5 bytes strictly inside `[base, base + need)`.
///
/// Safety and exactness invariant: caller guarantees `bit_width` in `1..=32`,
/// `0 <= bit_off`, `(bit_off + bit_width) <= need.to_int64() * 8L`, and `mask ==
/// (1UL << bit_width) - 1UL`. Because `bit_off + bit_width - 1 <= need * 8 - 1`,
/// the value's last bit lies inside byte `need - 1`, so `start_byte < need`.
/// Within the value's byte span, bits above `shift + bit_width` are discarded by
/// `& mask`; with `shift <= 7` and `bit_width <= 32`, `shift + bit_width - 1 <= 38`,
/// which fits inside at most 5 bytes (40 bits) starting at `start_byte`. Hence
/// `limit = min(start_byte + 5, need)` (written overflow-free below) always
/// covers every bit of the value and never reaches byte `need` or beyond.
fn extract_bounded(
  src : Bytes,
  base : Int32,
  need : Int32,
  bit_off : Int64,
  mask : UInt64,
) -> UInt64 {
  let start_byte = (bit_off >> 3).to_int()
  let shift = (bit_off & 7L).to_int()
  let limit = if start_byte > need - 5 { need } else { start_byte + 5 }
  let mut acc = 0UL
  let mut k = start_byte
  while k < limit {
    acc = acc | (src.unsafe_get(base + k).to_uint64() << ((k - start_byte) * 8))
    k += 1
  }
  (acc >> shift) & mask
}

///|
/// Unpacks `count` values of `bit_width` bits (`1..=32`, nonzero) from `data`
/// using the scalar kernel into a freshly allocated `Array[Int64]` of length
/// `count`.
///
/// Caller invariants established by `unpack` before calling: `1 <= bit_width <=
/// 32`, `count >= 1`, and `need == ceil(count * bit_width / 8) <= data.length()`.
/// Byte-aligned widths `8`, `16`, `32` use direct fixed-stride `u8`/`u16`/`u32`
/// loads (all reads lie strictly inside `need` bytes, zero slack required).
/// Other widths read byte-aligned `u64` windows only while `need - pos >= 8`
/// (every window byte inside `[0, need)`), and finish the last `< 8` bytes via
/// `extract_bounded` (at most 5 byte reads per value, all `< need`). Positional
/// invariant: at loop iteration `i`, `pos == (i * bit_width) >> 3` and `shift ==
/// (i * bit_width) & 7` by induction, so `pos < need` always holds.
fn unpack_scalar_validated(
  data : BytesView,
  bit_width : Int32,
  count : Int32,
  need : Int32,
) -> Array[Int64] {
  let out = Array::unsafe_make_uninit(count)
  if count == 0 {
    return out
  }
  let src = data.data()
  let base = data.start_offset()
  if bit_width == 8 {
    for i in 0..<count {
      out.unsafe_set(
        i,
        src.unsafe_get(base + i).to_uint64().reinterpret_as_int64(),
      )
    }
    return out
  }
  if bit_width == 16 {
    for i in 0..<count {
      out.unsafe_set(
        i,
        src
        .unsafe_read_uint16_le(base + i * 2)
        .to_uint64()
        .reinterpret_as_int64(),
      )
    }
    return out
  }
  if bit_width == 32 {
    for i in 0..<count {
      out.unsafe_set(
        i,
        src
        .unsafe_read_uint32_le(base + i * 4)
        .to_uint64()
        .reinterpret_as_int64(),
      )
    }
    return out
  }
  let mask = (1UL << bit_width) - 1UL
  let w64 = bit_width.to_int64()
  let mut pos = 0
  let mut shift = 0
  for i in 0..<count {
    if need - pos >= 8 {
      let w = read_u64_le(src, base + pos) >> shift
      out.unsafe_set(i, (w & mask).reinterpret_as_int64())
    } else {
      let bit_off = i.to_int64() * w64
      out.unsafe_set(
        i,
        extract_bounded(src, base, need, bit_off, mask).reinterpret_as_int64(),
      )
    }
    shift += bit_width
    if shift >= 8 {
      pos += shift >> 3
      shift = shift & 7
    }
  }
  out
}
