///|
/// Native `simd=true` ChaCha20 XOR: 4-lane `V128` for 256-byte groups, scalar tail.
///
/// Payload runs of `>= 256` bytes use `simd_xor_4_native` (four `i32x4` lane-parallel
/// blocks per pass, SSE2 lane ops only); remaining `< 256` bytes use
/// `scalar_xor_into` starting at block `counter + at / 64` (computed in `UInt64`
/// then narrowed to wrapping `UInt32`, exact for all `Int32` view lengths).
/// Caller invariants match `scalar_xor_into`: `src_off >= 0`, `len >= 0`,
/// `src_off + len <= src.length()`, and `out_at + len <= out.length()`.
fn xor_simd(
  c : ChaChaPoly,
  src : Bytes,
  src_off : Int32,
  len : Int32,
  n0 : UInt32,
  n1 : UInt32,
  n2 : UInt32,
  counter : UInt32,
  out : FixedArray[Byte],
  out_at : Int32,
) -> Unit {
  if len < 256 {
    scalar_xor_into(c, src, src_off, len, n0, n1, n2, counter, out, out_at)
    return
  }
  let mut at = 0
  let mut ctr = counter.to_uint64()
  while len - at >= 256 {
    simd_xor_4_native(
      c,
      ctr.to_uint(),
      n0,
      n1,
      n2,
      src,
      src_off + at,
      out,
      out_at + at,
    )
    at += 256
    ctr += 4UL
  }
  if at < len {
    scalar_xor_into(
      c,
      src,
      src_off + at,
      len - at,
      n0,
      n1,
      n2,
      ctr.to_uint(),
      out,
      out_at + at,
    )
  }
}
