///|
/// Wasm GC / JS dispatch for `structural_positions`: `simd` is ignored and the
/// scalar byte-by-byte state machine runs on all input lengths.
#cfg(any(target="wasm-gc", target="js"))
fn structural_dispatch(
  data : BytesView,
  simd : Bool,
) -> Array[Int32] raise ScanError {
  let _ = simd
  structural_positions_scalar(data)
}

///|
/// Wasm GC / JS dispatch for whitespace skipping from clamped index `s`:
/// `simd` is ignored and the scalar loop runs on all input lengths.
#cfg(any(target="wasm-gc", target="js"))
fn skip_ws_dispatch(data : BytesView, s : Int32, simd : Bool) -> Int32 {
  let _ = simd
  skip_whitespace_scalar(data, s)
}

///|
/// Wasm GC dispatch for `unescape`: `simd` is ignored and the scalar direct-UTF-16
/// code-unit unescape loop runs on all input lengths.
#cfg(target="wasm-gc")
fn unescape_dispatch(
  input : BytesView,
  simd : Bool,
) -> String raise UnescapeError {
  let _ = simd
  unescape_u16_scalar(input)
}

///|
/// JS dispatch for `unescape`: `simd` is ignored and the scalar byte unescape
/// loop runs with one `@utf8.decode` (native JS `TextDecoder`) pass.
#cfg(target="js")
fn unescape_dispatch(
  input : BytesView,
  simd : Bool,
) -> String raise UnescapeError {
  let _ = simd
  unescape_scalar(input)
}
