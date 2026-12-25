///|
/// Dispatches compression of `nblocks` 128-byte blocks of `data` from `start` to
/// the `V128` SIMD kernel when `simd` is true on `native` or `wasm`, and to the
/// scalar kernel otherwise.
#cfg(any(target="native", target="wasm"))
fn compress_dispatch(
  state : FixedArray[UInt64],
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
  state : FixedArray[UInt64],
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
  state : FixedArray[UInt64],
  data : Bytes,
  start : Int32,
  nblocks : Int32,
  simd : Bool,
) -> Unit {
  let _ = simd
  compress_scalar_blocks(state, data, start, nblocks)
}
