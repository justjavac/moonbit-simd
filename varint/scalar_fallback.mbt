///|
/// `wasm-gc`/`js` `decode_u64` dispatch: scalar view-bounded loop with shared
/// `Truncated`/`Overflow` offsets for both `simd` values (no `V128` on GC/JS).
fn decode_u64_impl(
  input : BytesView,
  at : Int32,
  simd : Bool,
) -> (UInt64, Int32) raise VarIntError {
  let _ = simd
  decode_u64_scalar(input, at)
}

///|
/// `wasm-gc`/`js` `encode_u64s` dispatch: two-pass exact scalar encode for both
/// `simd` values (`V128` `i32x4` length sizing kernel runs only on `native`/`wasm`).
fn encode_u64s_impl(values : Array[UInt64], simd : Bool) -> Bytes {
  let _ = simd
  encode_u64s_scalar(values)
}

///|
/// `wasm-gc`/`js` `decode_u64s` dispatch: exact-count scalar decode for both
/// `simd` values (validates `count` and handles `count == 0` without reading).
fn decode_u64s_impl(
  input : BytesView,
  count : Int32,
  simd : Bool,
) -> Array[UInt64] raise VarIntError {
  let _ = simd
  decode_u64s_scalar(input, count)
}
