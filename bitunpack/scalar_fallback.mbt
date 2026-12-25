///|
/// `wasm-gc`/`js` `unpack` implementation after argument/length validation:
/// `simd` is accepted for API parity but always uses the scalar kernel because
/// portable `V128` kernels are gated to `native` and `wasm` in this module.
fn unpack_impl(
  data : BytesView,
  bit_width : Int32,
  count : Int32,
  need : Int32,
  simd : Bool,
) -> Array[Int64] {
  let _ = simd
  unpack_scalar_validated(data, bit_width, count, need)
}
