// Backend dispatch between `V128` group kernels and scalar 16-byte group loops.
// `simd=false` always uses the scalar loop on every backend; `simd=true` uses
// `V128` groups on `native`/`wasm` and the scalar loop on `wasm-gc`/`js`.

///|
/// Dispatches `find_bucket` to the `V128` or scalar probe loop on native/wasm.
#cfg(any(target="native", target="wasm"))
#inline
#borrow(self)
fn[K : Eq, V] HashMap::find_bucket_dispatch(
  self : HashMap[K, V],
  key : K,
  tag : Byte,
  home : Int32,
  simd : Bool,
) -> Int32 {
  if simd {
    self.find_bucket_simd(key, tag, home)
  } else {
    self.find_bucket_scalar(key, tag, home)
  }
}

///|
/// Scalar fallback for `find_bucket` on Wasm GC and JavaScript.
#cfg(not(any(target="native", target="wasm")))
#inline
#borrow(self)
fn[K : Eq, V] HashMap::find_bucket_dispatch(
  self : HashMap[K, V],
  key : K,
  tag : Byte,
  home : Int32,
  simd : Bool,
) -> Int32 {
  let _ = simd
  self.find_bucket_scalar(key, tag, home)
}

///|
/// Dispatches `find_or_insert` to the `V128` or scalar probe loop on native/wasm.
#cfg(any(target="native", target="wasm"))
#inline
#borrow(self)
fn[K : Eq, V] HashMap::find_or_insert_dispatch(
  self : HashMap[K, V],
  key : K,
  tag : Byte,
  home : Int32,
  simd : Bool,
) -> Int32 {
  if simd {
    self.find_or_insert_simd(key, tag, home)
  } else {
    self.find_or_insert_scalar(key, tag, home)
  }
}

///|
/// Scalar fallback for `find_or_insert` on Wasm GC and JavaScript.
#cfg(not(any(target="native", target="wasm")))
#inline
#borrow(self)
fn[K : Eq, V] HashMap::find_or_insert_dispatch(
  self : HashMap[K, V],
  key : K,
  tag : Byte,
  home : Int32,
  simd : Bool,
) -> Int32 {
  let _ = simd
  self.find_or_insert_scalar(key, tag, home)
}

///|
/// Dispatches `find_insert_index` on native/wasm (`simd` chooses group matcher).
#cfg(any(target="native", target="wasm"))
#inline
#borrow(self)
fn[K, V] HashMap::find_insert_index_dispatch(
  self : HashMap[K, V],
  home : Int32,
  simd : Bool,
) -> Int32 {
  if simd {
    self.find_insert_index_simd(home)
  } else {
    self.find_insert_index_scalar(home)
  }
}

///|
/// Scalar fallback for `find_insert_index` on Wasm GC and JavaScript.
#cfg(not(any(target="native", target="wasm")))
#inline
#borrow(self)
fn[K, V] HashMap::find_insert_index_dispatch(
  self : HashMap[K, V],
  home : Int32,
  simd : Bool,
) -> Int32 {
  let _ = simd
  self.find_insert_index_scalar(home)
}
