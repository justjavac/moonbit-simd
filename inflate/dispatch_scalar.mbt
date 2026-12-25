// Target-gated to `wasm-gc` and `js` via `moon.pkg` `options(targets)`.

///|
/// Dispatches match copying to `copy_match_scalar` on Wasm GC and JavaScript
/// for both `simd=true` and `simd=false` (`simd` does not enable vector kernels
/// on these two backends).
#inline
fn copy_match_dispatch(
  work : FixedArray[Byte],
  dst_off : Int32,
  distance : Int32,
  len : Int32,
  simd : Bool,
) -> Unit {
  let _ = simd
  copy_match_scalar(work, dst_off, distance, len)
}
