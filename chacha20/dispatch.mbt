// Shared scalar/SIMD operation dispatch.

///|
/// Computes one keystream block into `out` at byte offset `at` via `simd` or scalar path.
fn block_into_dispatch(
  cipher : Cipher,
  counter : UInt32,
  n0 : UInt32,
  n1 : UInt32,
  n2 : UInt32,
  out : FixedArray[Byte],
  at : Int32,
  simd~ : Bool,
) -> Unit {
  if simd {
    block_simd(cipher, counter, n0, n1, n2, out, at)
  } else {
    scalar_block_into(cipher, counter, n0, n1, n2, out, at)
  }
}

///|
/// Single-block path on native and non-vector backends uses scalar words.
#cfg(any(target="native", target="wasm-gc", target="js"))
fn block_simd(
  cipher : Cipher,
  counter : UInt32,
  n0 : UInt32,
  n1 : UInt32,
  n2 : UInt32,
  out : FixedArray[Byte],
  at : Int32,
) -> Unit {
  scalar_block_into(cipher, counter, n0, n1, n2, out, at)
}

///|
/// XORs `data` with ChaCha20 keystream into freshly allocated bytes.
fn xor_dispatch(
  cipher : Cipher,
  data : BytesView,
  n0 : UInt32,
  n1 : UInt32,
  n2 : UInt32,
  counter : UInt32,
  simd~ : Bool,
) -> Bytes {
  if simd {
    xor_simd(cipher, data, n0, n1, n2, counter)
  } else {
    scalar_xor(cipher, data, n0, n1, n2, counter)
  }
}
