///|
/// Fills `out` with MD5 digests of `inputs` using the 4-lane `V128` multi-buffer
/// kernel on full groups of 4 when `simd` is true on `native`/`wasm` (with a
/// scalar tail for `inputs.length() % 4` messages), and the scalar loop when
/// `simd` is false.
#cfg(any(target="native", target="wasm"))
fn hash_many_fill(
  inputs : Array[BytesView],
  out : Array[Bytes],
  simd : Bool,
) -> Unit {
  if simd {
    hash_many_simd_fill(inputs, out)
  } else {
    hash_many_scalar_fill(inputs, out)
  }
}

///|
/// Fills `out` with scalar MD5 digests on `wasm-gc` (`simd` flag ignored).
#cfg(target="wasm-gc")
fn hash_many_fill(
  inputs : Array[BytesView],
  out : Array[Bytes],
  simd : Bool,
) -> Unit {
  let _ = simd
  hash_many_scalar_fill(inputs, out)
}

///|
/// Fills `out` with scalar MD5 digests on `js` (`simd` flag ignored).
#cfg(target="js")
fn hash_many_fill(
  inputs : Array[BytesView],
  out : Array[Bytes],
  simd : Bool,
) -> Unit {
  let _ = simd
  hash_many_scalar_fill(inputs, out)
}
