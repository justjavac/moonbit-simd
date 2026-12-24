///|
/// Dispatches match-length counting to `count_match_simd` when `simd` is true
/// on `native` or `wasm`, and to `count_match_scalar` otherwise. Both paths
/// return identical byte counts.
#inline
#cfg(any(target="native", target="wasm"))
fn count_match_dispatch(
  src : BytesView,
  a : Int32,
  b : Int32,
  limit : Int32,
  simd : Bool,
) -> Int32 {
  if simd {
    count_match_simd(src, a, b, limit)
  } else {
    count_match_scalar(src, a, b, limit)
  }
}

///|
/// Dispatches match-length counting to scalar on Wasm GC.
#inline
#cfg(target="wasm-gc")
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
/// Dispatches match-length counting to scalar on JavaScript.
#inline
#cfg(target="js")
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
/// Dispatches literal copying to bounded `V128` copy when `simd` is true on
/// `native` or `wasm`, and to `copy_literals_scalar` otherwise.
#inline
#cfg(any(target="native", target="wasm"))
fn copy_literals_dispatch(
  src : BytesView,
  src_off : Int32,
  dst : FixedArray[Byte],
  dst_off : Int32,
  len : Int32,
  simd : Bool,
) -> Unit {
  if simd {
    copy_literals_simd(src, src_off, dst, dst_off, len)
  } else {
    copy_literals_scalar(src, src_off, dst, dst_off, len)
  }
}

///|
/// Dispatches literal copying to scalar on Wasm GC.
#inline
#cfg(target="wasm-gc")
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
/// Dispatches literal copying to scalar on JavaScript.
#inline
#cfg(target="js")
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
/// Dispatches overlap-safe match copying to `copy_match_simd` when `simd` is
/// true on `native` or `wasm`, and to `copy_match_scalar` otherwise.
#inline
#cfg(any(target="native", target="wasm"))
fn copy_match_dispatch(
  dst : FixedArray[Byte],
  dst_off : Int32,
  offset : Int32,
  len : Int32,
  simd : Bool,
) -> Unit {
  if simd {
    copy_match_simd(dst, dst_off, offset, len)
  } else {
    copy_match_scalar(dst, dst_off, offset, len)
  }
}

///|
/// Dispatches match copying to scalar on Wasm GC.
#inline
#cfg(target="wasm-gc")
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

///|
/// Dispatches match copying to scalar on JavaScript.
#inline
#cfg(target="js")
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
