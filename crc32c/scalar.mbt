///|
/// Advances a raw (uncomplemented) CRC-32C register with slice-by-8 and a byte tail.
///
/// `c_raw` is the internal reflected register state (standard one-shot starts from
/// `0xFFFFFFFF`), and the return value is also a raw register state without the
/// final `0xFFFFFFFF` XOR, so callers can chain continuations or combine states
/// without re-inverting. `data` is borrowed read-only and may be any `BytesView`.
///
/// Bounds: every `unsafe_read_uint32_le` runs only while `n - pos >= 8`, so
/// `base + pos + 7 < base + n <= buffer.length()`; every table index is a fixed
/// slice base in `0, 256, ..., 1792` plus a masked byte in `0..255`, hence in
/// `0..2047` inside the `4096`-entry `slicing_tables`. Tail byte indices are
/// masked to `0..255`. Performs no heap allocation.
fn update_scalar_raw(c_raw : UInt32, data : BytesView) -> UInt32 {
  let n = data.length()
  let mut c = c_raw
  let mut pos = 0
  let buffer = data.data()
  let base = data.start_offset()
  let tab = slicing_tables
  while n - pos >= 8 {
    // Safe: n - pos >= 8 implies base + pos + 7 < base + n <= buffer.length().
    let lo = buffer.unsafe_read_uint32_le(base + pos)
    let hi = buffer.unsafe_read_uint32_le(base + pos + 4)
    let word = c ^ lo
    c = tab.unsafe_get(7 * 256 + (word & 0xFF).reinterpret_as_int()) ^
      tab.unsafe_get(6 * 256 + ((word >> 8) & 0xFF).reinterpret_as_int()) ^
      tab.unsafe_get(5 * 256 + ((word >> 16) & 0xFF).reinterpret_as_int()) ^
      tab.unsafe_get(4 * 256 + (word >> 24).reinterpret_as_int()) ^
      tab.unsafe_get(3 * 256 + (hi & 0xFF).reinterpret_as_int()) ^
      tab.unsafe_get(2 * 256 + ((hi >> 8) & 0xFF).reinterpret_as_int()) ^
      tab.unsafe_get(256 + ((hi >> 16) & 0xFF).reinterpret_as_int()) ^
      tab.unsafe_get((hi >> 24).reinterpret_as_int())
    pos += 8
  }
  while pos < n {
    // Safe: pos < n is inside the view; index is masked to 0..255 in slice 0.
    c = (c >> 8) ^
      tab.unsafe_get(
        ((c ^ data.unsafe_get(pos).to_uint()) & 0xFF).reinterpret_as_int(),
      )
    pos += 1
  }
  c
}
