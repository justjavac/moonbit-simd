///|
/// Wasm GC / JS common-prefix dispatch: scalar comparison (`simd` ignored).
fn common_prefix_dispatch(
  a : StringView,
  b : StringView,
  limit : Int32,
  simd : Bool,
) -> Int32 {
  let _ = simd
  common_prefix_scalar(a, b, limit)
}

///|
/// Wasm GC / JS common-suffix dispatch: scalar comparison (`simd` ignored).
fn common_suffix_dispatch(
  a : StringView,
  b : StringView,
  p : Int32,
  simd : Bool,
) -> Int32 {
  let _ = simd
  common_suffix_scalar(a, b, p)
}

///|
/// Wasm GC / JS multi-word dispatch: scalar `UInt64` Myers (`simd` ignored).
fn myers_multi_dispatch(
  pat : StringView,
  text : StringView,
  simd : Bool,
) -> Int32 {
  let _ = simd
  multi_scalar_entry(pat, text)
}
