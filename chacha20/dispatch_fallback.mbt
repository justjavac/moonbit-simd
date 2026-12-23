// Wasm GC and JavaScript scalar fallback dispatch.

///|
/// Wasm GC and JavaScript `simd=true` fall back to the scalar kernel.
fn xor_simd(
  cipher : Cipher,
  data : BytesView,
  n0 : UInt32,
  n1 : UInt32,
  n2 : UInt32,
  counter : UInt32,
) -> Bytes {
  scalar_xor(cipher, data, n0, n1, n2, counter)
}
