///|
/// Wasm-GC and JavaScript `simd=true` ChaCha20 XOR falls back to scalar rounds.
///
/// Both `simd=false` and `simd=true` execute `scalar_xor_into` on `wasm-gc` and
/// `js`. Caller invariants match `scalar_xor_into`: `src_off >= 0`, `len >= 0`,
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
  scalar_xor_into(c, src, src_off, len, n0, n1, n2, counter, out, out_at)
}
