///|
/// Minimum input byte length for `simd=true` to enter the 64-byte vector block
/// loop on native and linear-memory Wasm. Shorter inputs use the scalar pass.
#cfg(any(target="native", target="wasm"))
const SIMD_MIN_LEN : Int32 = 128

///|
/// Packs the high-bit lane comparison mask of four 16-byte `V128` vectors into
/// one 64-bit mask whose bit `k` corresponds to byte `k` of the 64-byte block.
/// Each `i8x16_bitmask` result occupies bits `0..15` and is masked before shift.
#cfg(any(target="native", target="wasm"))
#inline
fn cmp_mask_against_input(
  v0 : V128,
  v1 : V128,
  v2 : V128,
  v3 : V128,
  needle : V128,
) -> UInt64 {
  let b0 = @simd.i8x16_bitmask(@simd.i8x16_eq(v0, needle)).to_uint64() &
    0xFFFFUL
  let b1 = @simd.i8x16_bitmask(@simd.i8x16_eq(v1, needle)).to_uint64() &
    0xFFFFUL
  let b2 = @simd.i8x16_bitmask(@simd.i8x16_eq(v2, needle)).to_uint64() &
    0xFFFFUL
  let b3 = @simd.i8x16_bitmask(@simd.i8x16_eq(v3, needle)).to_uint64() &
    0xFFFFUL
  b0 | (b1 << 16) | (b2 << 32) | (b3 << 48)
}

///|
/// Flattens set bits of `bits` (a 64-byte block mask) into ascending positions
/// `base + bit_index` in `out`, using trailing-zero count and clearing the
/// lowest set bit (`m & (m - 1)`), as in upstream `flatten_bits`.
#cfg(any(target="native", target="wasm"))
#inline
fn flatten_bits(out : Array[Int32], base : Int32, bits : UInt64) -> Unit {
  if bits == 0UL {
    return
  }
  let mut m = bits
  while m != 0UL {
    out.push(base + m.ctz())
    m = m & (m - 1UL)
  }
}

///|
/// Vectorized stage-1 separator pass for native and linear-memory Wasm. Handles
/// any input length with a 64-byte `V128` block loop (four 16-byte loads per
/// block on backing `Bytes`, carried parity via `UInt64` loop state, and inline
/// prefix XOR instead of a tuple-returning block call that heap-allocates) plus
/// an exact-parity scalar tail for `len % 64` remaining bytes.
#cfg(any(target="native", target="wasm"))
fn find_separators_vector(data : BytesView, delimiter : Byte) -> Array[Int32] {
  let len = data.length()
  let out : Array[Int32] = Array(capacity=len / 10)
  let buf = data.data()
  let base = data.start_offset()
  let delim_vec = @simd.i8x16_splat(delimiter)
  let nl_vec = @simd.i8x16_splat(b'\n')
  let quote_vec = @simd.i8x16_splat(b'"')
  // Loop state (idx, carry) and unboxed UInt64 arithmetic avoid per-block heap
  // allocations; caller loop bound guarantees all four loads stay in the view.
  let state = for idx = 0, carry = 0UL; idx <= len - 64; {
    let abs = base + idx
    let b0 = buf.unsafe_extract_v128_aligned(abs)
    let b1 = buf.unsafe_extract_v128_aligned(abs + 16)
    let b2 = buf.unsafe_extract_v128_aligned(abs + 32)
    let b3 = buf.unsafe_extract_v128_aligned(abs + 48)
    let q = cmp_mask_against_input(b0, b1, b2, b3, quote_vec)
    // Inclusive prefix XOR sets opening-quote bit and returns to 0 on closing
    // quote; non-quote bytes strictly inside carry bit 1. Only non-quote
    // delimiter/newline positions are selected, so quote-bit convention never
    // affects results and `""` pairs cancel on their adjacent quote bytes.
    let inside = prefix_xor64(q) ^ carry
    let sep = (
        cmp_mask_against_input(b0, b1, b2, b3, delim_vec) |
        cmp_mask_against_input(b0, b1, b2, b3, nl_vec)
      ) &
      inside.lnot()
    flatten_bits(out, idx, sep)
    continue idx + 64, (inside >> 63) * 0xFFFFFFFFFFFFFFFFUL
  } nobreak {
    (idx, carry)
  }
  let (next_idx, next_carry) = state
  process_tail_scalar(data, next_idx, delimiter, next_carry != 0UL, out)
  out
}

///|
/// Native and linear-memory Wasm `simd=true` path: vector blocks at or above
/// `SIMD_MIN_LEN`, scalar pass for shorter views.
#cfg(any(target="native", target="wasm"))
fn separators_fast(data : BytesView, delimiter : Byte) -> Array[Int32] {
  if data.length() >= SIMD_MIN_LEN {
    find_separators_vector(data, delimiter)
  } else {
    find_separators_scalar(data, delimiter)
  }
}
