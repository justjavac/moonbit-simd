///|
/// Reflected CRC-32C (Castagnoli) polynomial, the bit-reversed form of `0x1EDC6F41`.
let crc32c_poly : UInt32 = 0x82F63B78U

///|
/// Initial and final XOR mask: raw register is `0xFFFFFFFF` for standard CRC-32C.
let crc32c_xor_mask : UInt32 = 0xFFFFFFFFU

///|
/// Derives the sixteen zero-byte slicing tables from `0x82F63B78` at startup.
///
/// Entry `slice * 256 + byte` (for `slice` in `0..16`, `byte` in `0..256`) is the
/// raw CRC-32C register after feeding byte `byte` followed by `slice` zero bytes
/// starting from raw register `0`. Slice `0` is the bytewise table; slice `s` is
/// obtained from slice `s - 1` by one zero-byte raw step `(c >> 8) ^ table[c & 0xFF]`.
fn make_slicing_tables() -> FixedArray[UInt32] {
  let table = FixedArray::make(16 * 256, 0U)
  for byte in 0..<256 {
    let mut crc = byte.reinterpret_as_uint()
    for _ in 0..<8 {
      let feedback = if (crc & 1U) == 0U { 0U } else { crc32c_poly }
      crc = (crc >> 1) ^ feedback
    }
    table[byte] = crc
  }
  for slice in 1..<16 {
    for byte in 0..<256 {
      let previous = table[(slice - 1) * 256 + byte]
      table[slice * 256 + byte] = (previous >> 8) ^
        table[(previous & 0xFF).reinterpret_as_int()]
    }
  }
  table
}

///|
/// Immutable 16-slice CRC-32C table built once at module initialization.
///
/// Slices `0..7` serve scalar slice-by-8 and tails; slices `12..15` serve the
/// four-lane braid word fold (slices `15, 14, 13, 12` in byte order `0, 1, 2, 3`).
let slicing_tables : FixedArray[UInt32] = make_slicing_tables()

///|
/// Applies the inverse of one raw zero-byte step `Z(c) = (c >> 8) ^ table[c & 0xFF]`.
///
/// Because the top byte of `table[b]` is a permutation of `0..255` for Castagnoli,
/// `inv_hi[y >> 24]` recovers `b = c & 0xFF` and `((y ^ table[b]) << 8) | b` restores `c`.
/// Every `inv_hi` entry is a byte in `0..255` and `y >> 24` is in `0..255`, so all
/// indices stay inside the 256-entry `inv_hi` and `tab` slice `0`.
#cfg(any(target="native", target="wasm"))
fn zero_byte_step_inv(
  y : UInt32,
  tab : FixedArray[UInt32],
  inv_hi : FixedArray[Int32],
) -> UInt32 {
  let b = inv_hi[(y >> 24).reinterpret_as_int()]
  ((y ^ tab[b]) << 8) | b.reinterpret_as_uint()
}

///|
/// Derives lane back-shift tables for combining four braid partial registers.
///
/// For braid lane `j` in `1, 2, 3`, lane `j`'s partial register must be advanced
/// by `-4 * j` zero bytes (inverse of `Z^(4*j)`) relative to lane `0`'s alignment
/// before XORing into the combined raw register. This builds a 4-slice table per
/// lane (`1024` entries each, `3072` total) such that four lookups apply `Z^(-4*j)`.
#cfg(any(target="native", target="wasm"))
fn make_braid_combine_tables(tab : FixedArray[UInt32]) -> FixedArray[UInt32] {
  let inv_hi = FixedArray::make(256, 0)
  for b in 0..<256 {
    inv_hi[(tab[b] >> 24).reinterpret_as_int()] = b
  }
  let out = FixedArray::make(3 * 1024, 0U)
  for lane in 0..<3 {
    let steps = 4 * (lane + 1)
    for s in 0..<4 {
      for b in 0..<256 {
        let mut value = b.reinterpret_as_uint() << (8 * s)
        for _ in 0..<steps {
          value = zero_byte_step_inv(value, tab, inv_hi)
        }
        out[lane * 1024 + s * 256 + b] = value
      }
    }
  }
  out
}

///|
/// Immutable lane back-shift tables for braid lanes `1`, `2`, `3` (bases `0, 1024, 2048`).
#cfg(any(target="native", target="wasm"))
let braid_combine_tables : FixedArray[UInt32] = make_braid_combine_tables(
  slicing_tables,
)
