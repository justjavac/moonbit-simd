///|
/// Fills `out` with SHA3-256 digests of `inputs` using dual `times2` SIMD pair hashing
/// when `simd` is true on `native`/`wasm`, and scalar hashing otherwise.
#cfg(any(target="native", target="wasm"))
fn hash_many_fill(
  inputs : Array[BytesView],
  out : Array[Bytes],
  simd : Bool,
) -> Unit {
  if !simd {
    hash_many_scalar_fill(inputs, out)
    return
  }
  let n = inputs.length()
  let zero = @simd.i64x2_splat(0UL)
  let sv = FixedArray::make(25, zero)
  let st_a = FixedArray::make(25, 0UL)
  let st_b = FixedArray::make(25, 0UL)
  let pairs = n / 2
  for p in 0..<pairs {
    hash_pair_simd_into(
      inputs[2 * p],
      inputs[2 * p + 1],
      sv,
      st_a,
      st_b,
      out,
      2 * p,
    )
  }
  if (n & 1) != 0 {
    out[n - 1] = hash_with_scratch(st_a, inputs[n - 1])
  }
}

///|
/// Fills `out` with scalar SHA3-256 digests on `wasm-gc` and `js` (`simd` unused).
#cfg(any(target="wasm-gc", target="js"))
fn hash_many_fill(
  inputs : Array[BytesView],
  out : Array[Bytes],
  simd : Bool,
) -> Unit {
  let _ = simd
  hash_many_scalar_fill(inputs, out)
}
