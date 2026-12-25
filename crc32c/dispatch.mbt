///|
/// Minimum view byte length for the `V128` braid path when `simd=true` on `native`/`wasm`.
///
/// Below 256 bytes, braid lane setup and end-of-block lane back-shift combine cost
/// more than scalar slice-by-8 saves, so short views use the scalar kernel.
#cfg(any(target="native", target="wasm"))
const SIMD_MIN_LEN : Int32 = 256

///|
/// Selects the `V128` braid raw kernel or scalar slice-by-8 raw kernel on SIMD backends.
///
/// `c_raw` is a raw register state and the return is a raw register state.
/// `simd=true` runs `update_simd_raw` only for `data.length() >= SIMD_MIN_LEN`
/// (256 bytes); shorter views run `update_scalar_raw`. `simd=false` always runs
/// `update_scalar_raw`.
#cfg(any(target="native", target="wasm"))
fn update_dispatch(c_raw : UInt32, data : BytesView, simd : Bool) -> UInt32 {
  if simd && data.length() >= SIMD_MIN_LEN {
    update_simd_raw(c_raw, data)
  } else {
    update_scalar_raw(c_raw, data)
  }
}

///|
/// Runs scalar slice-by-8 on `wasm-gc`, `js`, and non-V128 targets even when `simd=true`.
#cfg(not(any(target="native", target="wasm")))
fn update_dispatch(c_raw : UInt32, data : BytesView, _simd : Bool) -> UInt32 {
  update_scalar_raw(c_raw, data)
}
