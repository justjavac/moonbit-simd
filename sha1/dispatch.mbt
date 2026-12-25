///|
/// Dispatches compression of `nblocks` 64-byte blocks of `data` from `start` to
/// the `V128` schedule kernel when `simd` is true on `native` or `wasm`, and to
/// the scalar kernel when `simd` is false. All `simd=true` full blocks on these
/// backends run the `V128` 4-word schedule with scalar `UInt32` rounds.
#cfg(any(target="native", target="wasm"))
fn compress_dispatch(
  state : FixedArray[UInt32],
  data : Bytes,
  start : Int32,
  nblocks : Int32,
  simd : Bool,
) -> Unit {
  if simd {
    compress_simd_blocks(state, data, start, nblocks)
  } else {
    compress_scalar_blocks(state, data, start, nblocks)
  }
}

///|
/// Dispatches compression to the scalar kernel on `wasm-gc` (`simd` ignored).
#cfg(target="wasm-gc")
fn compress_dispatch(
  state : FixedArray[UInt32],
  data : Bytes,
  start : Int32,
  nblocks : Int32,
  simd : Bool,
) -> Unit {
  let _ = simd
  compress_scalar_blocks(state, data, start, nblocks)
}

///|
/// Dispatches compression to the scalar kernel on `js` (`simd` ignored).
#cfg(target="js")
fn compress_dispatch(
  state : FixedArray[UInt32],
  data : Bytes,
  start : Int32,
  nblocks : Int32,
  simd : Bool,
) -> Unit {
  let _ = simd
  compress_scalar_blocks(state, data, start, nblocks)
}

///|
/// Fills preallocated result array `out` (`out.length() == inputs.length()`) with
/// independent 20-byte digests on `native` and `wasm`: when `simd` is true, the
/// first `inputs.length() / 4 * 4` messages run in 4-lane `V128` multi-buffer
/// groups and the remaining `inputs.length() % 4` messages run scalar; when
/// `simd` is false, every message runs scalar `hash(..., simd=false)`.
#cfg(any(target="native", target="wasm"))
fn hash_many_fill(
  inputs : Array[BytesView],
  out : Array[Bytes],
  simd : Bool,
) -> Unit {
  if simd {
    hash_many_simd4(inputs, out)
  } else {
    for i in 0..<inputs.length() {
      out[i] = hash(inputs[i], simd=false)
    }
  }
}

///|
/// Fills `out` using scalar `hash(..., simd=false)` on `wasm-gc` and `js` where
/// `simd=true` falls back to scalar for every batch size.
#cfg(not(any(target="native", target="wasm")))
fn hash_many_fill(
  inputs : Array[BytesView],
  out : Array[Bytes],
  simd : Bool,
) -> Unit {
  let _ = simd
  for i in 0..<inputs.length() {
    out[i] = hash(inputs[i], simd=false)
  }
}
