// Target-gated to `native` and `wasm` via `moon.pkg` `options(targets)`.

///|
/// Selects `copy_match_simd` when `simd` is true and `copy_match_scalar` when
/// `simd` is false. Both write exactly `len` overlap-safe bytes and produce
/// identical `work` bytes.
#inline
fn copy_match_dispatch(
  work : FixedArray[Byte],
  dst_off : Int32,
  distance : Int32,
  len : Int32,
  simd : Bool,
) -> Unit {
  if simd {
    copy_match_simd(work, dst_off, distance, len)
  } else {
    copy_match_scalar(work, dst_off, distance, len)
  }
}
