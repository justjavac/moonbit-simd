///|
/// Computes the finalized CRC-32C (Castagnoli, CRC-32/ISCSI) checksum of `data`.
///
/// Parameters and polynomial:
/// - Width 32 bits, normal polynomial `0x1EDC6F41`, reflected polynomial `0x82F63B78`.
/// - Reflected input (`refin=true`) and reflected output (`refout=true`).
/// - Raw initial register `0xFFFFFFFF` and final XOR `0xFFFFFFFF`, so the standard
///   finalized initial state is `0`. Known vectors: `b""` -> `0x00000000` and
///   `b"123456789"` -> `0xE3069283`.
///
/// `data` is borrowed read-only: it is never mutated, retained, or copied by this
/// function, and any subview or byte alignment is hashed exactly over
/// `[data.start_offset(), data.start_offset() + data.length())` without reading
/// neighboring bytes of the backing buffer. Only `UInt32` is returned; there is no
/// output buffer and no aliasing. Never raises and never overflows `UInt32` math
/// (all state operations use fixed-width `UInt32` shifts, masks, and XORs).
///
/// `simd` selects the implementation, never the result:
/// - `simd=false` always uses scalar slice-by-8 with a bytewise tail.
/// - `simd=true` on `native` and linear-memory `wasm` uses the 4-lane `V128` braid
///   kernel for views of at least 256 bytes (below 256 bytes, scalar slice-by-8;
///   the `< 16`-byte tail after the braid block region is also scalar slice-by-8).
/// - `simd=true` on `wasm-gc` and `js` falls back to the scalar slice-by-8 kernel.
///
/// Neither path uses hardware SSE4.2 `crc32`, PCLMULQDQ, or `i8x16_shuffle`/
/// `i8x16_swizzle`, so x86-64 SSE2 baseline, ARM64 NEON, and Wasm SIMD128 are all safe.
///
/// ```mbt check
/// test {
///   assert_eq(@crc32c.crc32c(b""), 0U)
///   assert_eq(@crc32c.crc32c(b"123456789"), 0xE3069283U)
///   assert_eq(@crc32c.crc32c(b"123456789", simd=false), 0xE3069283U)
/// }
/// ```
pub fn crc32c(data : BytesView, simd~ : Bool = true) -> UInt32 {
  crc32c_update(0U, data, simd~)
}

///|
/// Extends a finalized CRC-32C checksum `crc` with `data` and returns the new finalized checksum.
///
/// Continuation convention (identical to `gaato/crc` `crc32c_update` and zlib-style
/// CRC APIs): `crc` is a previously returned finalized checksum, or `0U` to start a
/// fresh standard checksum. Internally this computes raw register
/// `c = crc ^ 0xFFFFFFFF`, folds all bytes of `data` with reflected polynomial
/// `0x82F63B78`, and returns `c ^ 0xFFFFFFFF`.
///
/// Exact identities for every `UInt32` `crc` and all byte strings `a`, `b`:
/// - `crc32c_update(0, data, simd=...) == crc32c(data, simd=...)`
/// - `crc32c_update(crc, b"") == crc` (empty input preserves any nonzero `crc`)
/// - `crc32c_update(crc32c_update(a_crc, a), b) == crc32c_update(a_crc, a + b)`
/// - `crc32c_update(crc32c_update(0, a), b) == crc32c(a + b)` (concatenation law)
///
/// `data` is borrowed read-only (subviews and unaligned offsets supported, no
/// mutation or retention). Returns a fresh `UInt32` value; caller-owned state is
/// just that `UInt32`, so callers manage streaming state explicitly by keeping and
/// passing the returned value. Never raises and works for any input length.
///
/// `simd` follows `crc32c`: `simd=false` is scalar slice-by-8 everywhere;
/// `simd=true` uses the `V128` braid for views of at least 256 bytes on `native`/`wasm` (scalar for
/// smaller chunks and tails) and scalar slice-by-8 on `wasm-gc`/`js`.
///
/// ```mbt check
/// test {
///   let a = @crc32c.crc32c(b"1234")
///   let joined = @crc32c.crc32c_update(a, b"56789")
///   assert_eq(joined, 0xE3069283U)
///   assert_eq(@crc32c.crc32c_update(0xDEADBEEFU, b""), 0xDEADBEEFU)
/// }
/// ```
pub fn crc32c_update(
  crc : UInt32,
  data : BytesView,
  simd~ : Bool = true,
) -> UInt32 {
  update_dispatch(crc ^ crc32c_xor_mask, data, simd) ^ crc32c_xor_mask
}
