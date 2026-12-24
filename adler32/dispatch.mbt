///|
/// Selects vector or scalar processing on linear-memory SIMD backends.
#cfg(any(target="native", target="wasm"))
fn update_dispatch(adler : UInt32, data : BytesView, simd : Bool) -> UInt32 {
  if simd && data.length() >= 16 {
    adler32_simd(adler, data)
  } else {
    adler32_scalar(adler, data)
  }
}

///|
/// Uses scalar batch processing on `wasm-gc`, `js`, and other non-V128 targets.
#cfg(not(any(target="native", target="wasm")))
fn update_dispatch(adler : UInt32, data : BytesView, _simd : Bool) -> UInt32 {
  adler32_scalar(adler, data)
}
