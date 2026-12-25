///|
/// Dispatches validated derivation to SIMD `fill_block` or scalar BlaMka on
/// `native` and linear-memory `wasm`: `simd=true` uses the `V128` `i64x2` BlaMka
/// kernel for all segment fills and address blocks; `simd=false` always uses
/// the scalar `UInt64` BlaMka kernel. Both return identical `out_len` bytes.
#cfg(any(target="native", target="wasm"))
fn hash_dispatch(
  password : BytesView,
  salt : BytesView,
  kind : Argon2Kind,
  geom : Geometry,
  memory : Int32,
  passes : Int32,
  lanes : Int32,
  out_len : Int32,
  secret : BytesView,
  ad : BytesView,
  simd : Bool,
) -> Bytes {
  if simd {
    hash_simd(
      password, salt, kind, geom, memory, passes, lanes, out_len, secret, ad,
    )
  } else {
    hash_scalar(
      password, salt, kind, geom, memory, passes, lanes, out_len, secret, ad,
    )
  }
}

///|
/// Dispatches validated derivation on `wasm-gc` and `js`, where `simd=true`
/// falls back to the scalar `UInt64` BlaMka kernel (no `V128` target).
#cfg(not(any(target="native", target="wasm")))
fn hash_dispatch(
  password : BytesView,
  salt : BytesView,
  kind : Argon2Kind,
  geom : Geometry,
  memory : Int32,
  passes : Int32,
  lanes : Int32,
  out_len : Int32,
  secret : BytesView,
  ad : BytesView,
  simd : Bool,
) -> Bytes {
  let _ = simd
  hash_scalar(
    password, salt, kind, geom, memory, passes, lanes, out_len, secret, ad,
  )
}
