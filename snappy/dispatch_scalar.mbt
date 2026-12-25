// Target-gated to `wasm-gc` and `js` via `moon.pkg` `options(targets)`.

///|
/// Dispatches match-length counting to scalar kernels on Wasm GC and JavaScript
/// (where `simd` does not enable vector execution).
#inline
fn count_match_dispatch(
  src : BytesView,
  a : Int32,
  b : Int32,
  limit : Int32,
  simd : Bool,
) -> Int32 {
  let _ = simd
  count_match_scalar(src, a, b, limit)
}

///|
/// Dispatches literal copying to scalar kernels on Wasm GC and JavaScript.
#inline
fn copy_literals_dispatch(
  src : BytesView,
  src_off : Int32,
  dst : FixedArray[Byte],
  dst_off : Int32,
  len : Int32,
  simd : Bool,
) -> Unit {
  let _ = simd
  copy_literals_scalar(src, src_off, dst, dst_off, len)
}

///|
/// Dispatches match copying to scalar kernels on Wasm GC and JavaScript.
#inline
fn copy_match_dispatch(
  dst : FixedArray[Byte],
  dst_off : Int32,
  offset : Int32,
  len : Int32,
  simd : Bool,
) -> Unit {
  let _ = simd
  copy_match_scalar(dst, dst_off, offset, len)
}
