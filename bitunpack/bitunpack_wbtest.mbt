///|
/// Local bit-by-bit reference packer for whitebox tests (all backends).
fn wb_ref_pack(values : Array[Int64], bit_width : Int32) -> Bytes {
  let count = values.length()
  let nbytes = ((count.to_int64() * bit_width.to_int64() + 7L) / 8L).to_int()
  let out = FixedArray::make(nbytes, b'\x00')
  let mask = (1UL << bit_width) - 1UL
  let mut bit_pos = 0L
  for i in 0..<count {
    let v = values[i].reinterpret_as_uint64() & mask
    for b in 0..<bit_width {
      if ((v >> b) & 1UL) != 0UL {
        let byte_idx = (bit_pos >> 3).to_int()
        let bit_idx = (bit_pos & 7L).to_int()
        let cur = out.unsafe_get(byte_idx).to_int()
        out.unsafe_set(byte_idx, (cur | (1 << bit_idx)).to_byte())
      }
      bit_pos += 1L
    }
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Local deterministic value generator for whitebox tests (`0..=2^w - 1`).
fn wb_make_values(
  bit_width : Int32,
  count : Int32,
  seed : UInt64,
) -> Array[Int64] {
  let out = Array::make(count, 0L)
  if bit_width == 0 {
    return out
  }
  let mask = (1UL << bit_width) - 1UL
  let mut s = if seed == 0UL { 0x2545F4914F6CDD1DUL } else { seed }
  for i in 0..<count {
    s = s ^ (s << 13)
    s = s ^ (s >> 7)
    s = s ^ (s << 17)
    out[i] = (s & mask).reinterpret_as_int64()
  }
  out
}

///|
/// Wraps `packed` with deterministic prefix and suffix bytes in fresh `Bytes`.
fn wb_wrap(packed : Bytes, prefix_len : Int32, suffix_len : Int32) -> Bytes {
  let plen = packed.length()
  let out = FixedArray::make(prefix_len + plen + suffix_len, b'\x00')
  for i in 0..<prefix_len {
    out.unsafe_set(i, ((i * 29 + 0xC3) & 0xFF).to_byte())
  }
  for i in 0..<plen {
    out.unsafe_set(prefix_len + i, packed.unsafe_get(i))
  }
  for i in 0..<suffix_len {
    out.unsafe_set(prefix_len + plen + i, ((i * 71 + 0x3C) & 0xFF).to_byte())
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
test "whitebox read_u64_le matches byte-by-byte assembly at unaligned offsets" {
  let raw = FixedArray::make(160, b'\x00')
  for i in 0..<160 {
    raw.unsafe_set(i, ((i * 73 + 19) & 0xFF).to_byte())
  }
  let bytes = raw.unsafe_reinterpret_as_bytes()
  for off in 0..<140 {
    let mut want = 0UL
    for k in 0..<8 {
      want = want | (bytes.unsafe_get(off + k).to_uint64() << (k * 8))
    }
    assert_eq(read_u64_le(bytes, off), want)
  }
}

///|
test "whitebox extract_bounded matches per-value bit oracle within need" {
  for w in 1..<=32 {
    let mask = (1UL << w) - 1UL
    for count in [1, 2, 3, 7, 8, 9, 15, 16, 17, 31, 33, 64, 65, 129] {
      let values = wb_make_values(
        w,
        count,
        w.to_uint64() * 1000UL + count.to_uint64(),
      )
      let packed = wb_ref_pack(values, w)
      let need = packed.length()
      assert_eq(need, (count * w + 7) / 8)
      for off in [0, 1, 3, 7] {
        for suffix in [0, 13] {
          let backing = wb_wrap(packed, off, suffix)
          let view : BytesView = backing[off:off + need]
          assert_eq(view.length(), need)
          for j in 0..<count {
            let got = extract_bounded(
              backing,
              off,
              need,
              j.to_int64() * w.to_int64(),
              mask,
            )
            assert_eq(got, values[j].reinterpret_as_uint64() & mask)
          }
          assert_eq(unpack_scalar_validated(view, w, count, need), values)
        }
      }
    }
  }
}

///|
test "whitebox scalar validated kernel handles zero count and all widths" {
  let empty_view : BytesView = b""
  for w in 1..<=32 {
    let out = unpack_scalar_validated(empty_view, w, 0, 0)
    assert_eq(out.length(), 0)
  }
}
