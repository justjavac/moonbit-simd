///|
/// Unpacks `count` unsigned integers of `bit_width` bits each from the start of
/// borrowed view `data` and returns them in a freshly allocated `Array[Int64]`
/// of length `count`.
///
/// Bit layout (Arrow `bpacking` / Parquet bit-packed value run / `colenc`
/// `bit_unpack` compatible, for `bit_width` in `0..=32`):
/// - Contiguous LSB-first bit packing with NO group-of-8 or word padding.
/// - Value `j` (`0 <= j < count`) starts at stream bit offset `j * bit_width`,
///   where bit `0` of the stream is the least significant bit of byte `0`
///   (the byte at `data.start_offset()`). Bits of value `j` are ordered from
///   least significant to most significant along increasing stream bit offsets.
/// - Values are non-negative `Int64` integers in `0 ..= (2^bit_width - 1)`; at
///   `bit_width == 32` the maximum returned value is `0xFFFFFFFF` (`4294967295L`,
///   never sign-extended to a negative `Int64`).
/// - Exactly `need = ceil(count * bit_width / 8)` bytes are required. Trailing
///   bytes in `data` past `need` are ignored and never read. At `bit_width == 0`,
///   `need` is `0` and `unpack` returns a fresh array of `count` zeros without
///   reading `data` (even when `data` is empty).
///
/// Parameters:
/// - `data`: borrowed packed input view; never mutated or retained. Reads stay
///   strictly inside `[data.start_offset(), data.start_offset() + need)` even
///   though SIMD kernels use overlapping 64-bit windows on bulk blocks.
/// - `bit_width`: bits per packed value in `0..=32` (widths `33..=64` accepted by
///   some codecs are intentionally outside this module's `0..=32` contract).
/// - `count`: number of values to unpack (`>= 0`).
/// - `max_values`: caller allocation ceiling; defaults to `16777216`
///   (`colenc` `DEFAULT_MAX_VALUES`). Checked before `need` and before any
///   allocation.
/// - `simd`: when `false`, always uses the scalar kernel. When `true` on
///   `native` and linear-memory `wasm`, widths other than `0`, `8`, `16`, `32`
///   with `count >= 64` run the 4-block `i64x2` V128 cycle-slot kernel; widths
///   `0`, `8`, `16`, `32` (any `count`) and `count < 64` run specialized scalar
///   loops (byte-aligned strides are load/store-bound and `bit_width == 0`
///   needs only zero fill). On `wasm-gc` and `js`, `simd=true` always falls
///   back to the scalar kernel. All modes return identical arrays.
///
/// Errors (all raised before allocating the output array or reading input):
/// - `InvalidBitWidth(width=bit_width)` if `bit_width < 0 || bit_width > 32`.
/// - `InvalidCount(count=count)` if `count < 0`.
/// - `TooManyValues(count=count, max_values=max_values)` if `count > max_values`
///   (including `max_values < 0` with non-negative `count`).
/// - `Truncated(needed=need32, available=data.length())` if `need` exceeds
///   `data.length()` (`need32` saturates at `2147483647` on extreme inputs).
///
/// Returned array ownership: every call allocates a fresh independent
/// `Array[Int64]` (`Array::make` for zero width/count, `Array::unsafe_make_uninit`
/// fully populated before return otherwise). No two calls share backing storage.
///
/// ```mbt check
/// test {
///   let packed = b"\xBC\x3A\x12\xFF\x0F\x00"
///   let want = [2748L, 291L, 4095L, 0L]
///   assert_eq(try! @bitunpack.unpack(packed, 12, 4), want)
///   assert_eq(try! @bitunpack.unpack(packed, 12, 4, simd=false), want)
/// }
/// ```
///
/// ```mbt check
/// test {
///   let packed = b"\x00\x00\x00\x00\xFF\xFF\xFF\xFF\x00\x00\x00\x80"
///   assert_eq(try! @bitunpack.unpack(packed, 32, 3), [
///     0L, 4294967295L, 2147483648L,
///   ])
/// }
/// ```
pub fn unpack(
  data : BytesView,
  bit_width : Int32,
  count : Int32,
  max_values~ : Int32 = 16777216,
  simd~ : Bool = true,
) -> Array[Int64] raise BitUnpackError {
  if bit_width < 0 || bit_width > 32 {
    raise InvalidBitWidth(width=bit_width)
  }
  if count < 0 {
    raise InvalidCount(count~)
  }
  if count > max_values {
    raise TooManyValues(count~, max_values~)
  }
  let need64 = (bit_width.to_int64() * count.to_int64() + 7L) / 8L
  if need64 > data.length().to_int64() {
    let needed = if need64 > 2147483647L { 2147483647 } else { need64.to_int() }
    raise Truncated(needed~, available=data.length())
  }
  if bit_width == 0 || count == 0 {
    return Array::make(count, 0L)
  }
  unpack_impl(data, bit_width, count, need64.to_int(), simd)
}
