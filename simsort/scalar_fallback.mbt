///|
/// Wasm GC / JS `sort` dispatch: linear-memory `V128` kernels are not used;
/// `simd=true` runs the same scalar merge sort as `simd=false`.
fn sort_i32_dispatch(data : Array[Int32], simd : Bool) -> Unit {
  let _ = simd
  scalar_sort_i32(data)
}

///|
/// Wasm GC / JS `sort_u32` dispatch: scalar unsigned merge sort on all sizes.
fn sort_u32_dispatch(data : Array[UInt32], simd : Bool) -> Unit {
  let _ = simd
  scalar_sort_u32(data)
}
