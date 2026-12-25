///|
/// Returns whether this compilation target supports the 4-lane `V128` SIMD kernel.
#cfg(any(target="native", target="wasm"))
fn backend_has_simd() -> Bool {
  true
}

///|
/// Returns whether this compilation target supports the 4-lane `V128` SIMD kernel.
#cfg(not(any(target="native", target="wasm")))
fn backend_has_simd() -> Bool {
  false
}

///|
/// Chooses the one-shot `mac` path for `input` byte length `n` and `simd` request.
///
/// On `native`, inputs below 1024 bytes use the scalar kernel (SIMD setup and lane
/// merge cost dominate below 1 KiB on SSE2); inputs of 1024 bytes or more run the
/// 4-lane `V128` kernel on bulk groups. On linear-memory `wasm`, inputs below 128
/// bytes use scalar and larger inputs use the 4-lane `V128` kernel. Both paths are
/// exact Poly1305 and return identical tags.
#cfg(target="native")
fn mac_use_simd_for(n : Int32, simd : Bool) -> Bool {
  simd && n >= 1024
}

///|
/// Chooses the one-shot `mac` path on linear-memory `wasm` (`n >= 128` uses SIMD).
#cfg(target="wasm")
fn mac_use_simd_for(n : Int32, simd : Bool) -> Bool {
  simd && n >= 128
}

///|
/// Chooses the scalar path on `wasm-gc` and `js` where SIMD request falls back.
#cfg(not(any(target="native", target="wasm")))
fn mac_use_simd_for(n : Int32, simd : Bool) -> Bool {
  let _ = n
  let _ = simd
  false
}

///|
/// Absorbs `data` into scalar accumulator `h` using a 16-byte pending buffer (`used < 16`).
///
/// Works for every backend and is used by `simd=false`, scalar-only backends, and
/// short-input scalar paths. Full 16-byte blocks get `hibit = 2^128`; leftover bytes
/// `0..15` stay in `st.buf` for continuation or `digest` final partial handling.
fn write_scalar_impl(st : Poly1305, data : BytesView) -> Unit {
  let n = data.length()
  if n == 0 {
    return
  }
  let src = data.data()
  let base = data.start_offset()
  let mut pos = 0
  if st.used > 0 {
    let room = 16 - st.used
    let left = n - pos
    let take = if room < left { room } else { left }
    st.buf.blit_from_bytes(st.used, src, base + pos, take)
    st.used += take
    pos += take
    if st.used == 16 {
      let bb : Bytes = st.buf.unsafe_reinterpret_as_bytes()
      scalar_absorb_full_blocks(st.h, bb, 0, 1, st.r)
      st.used = 0
    }
    if pos >= n {
      return
    }
  }
  let nfull = (n - pos) / 16
  if nfull > 0 {
    scalar_absorb_full_blocks(st.h, src, base + pos, nfull, st.r)
  }
  pos += nfull * 16
  let rem = n - pos
  if rem > 0 {
    st.buf.blit_from_bytes(0, src, base + pos, rem)
    st.used = rem
  }
}

///|
/// Absorbs `data` into 4-lane SIMD lanes via a 64-byte pending buffer (`used < 64`).
///
/// Complete 64-byte groups are folded into `st.lanes` (from the pending buffer
/// when filled to 64 bytes, otherwise directly from `src` without copying).
/// Remaining `< 64` bytes stay in `st.buf`. `st.h` stays zero on this path; lane
/// state and buffered bytes are combined on a local copy inside `digest`.
#cfg(any(target="native", target="wasm"))
fn write_simd_impl(st : Poly1305, data : BytesView) -> Unit {
  let n = data.length()
  if n == 0 {
    return
  }
  let src = data.data()
  let base = data.start_offset()
  let mut pos = 0
  if st.used > 0 {
    let room = 64 - st.used
    let left = n - pos
    let take = if room < left { room } else { left }
    st.buf.blit_from_bytes(st.used, src, base + pos, take)
    st.used += take
    pos += take
    if st.used == 64 {
      let bb : Bytes = st.buf.unsafe_reinterpret_as_bytes()
      st.initialized = simd_consume_groups(
        st.lanes,
        st.initialized,
        st.mults,
        bb,
        0,
        1,
      )
      st.used = 0
    }
    if pos >= n {
      return
    }
  }
  let nfull64 = (n - pos) / 64
  if nfull64 > 0 {
    st.initialized = simd_consume_groups(
      st.lanes,
      st.initialized,
      st.mults,
      src,
      base + pos,
      nfull64,
    )
  }
  pos += nfull64 * 64
  let rem = n - pos
  if rem > 0 {
    st.buf.blit_from_bytes(0, src, base + pos, rem)
    st.used = rem
  }
}

///|
/// Dispatches `write` to the 4-lane SIMD or scalar absorb path on SIMD backends.
#cfg(any(target="native", target="wasm"))
fn poly_write_dispatch(st : Poly1305, data : BytesView) -> Unit {
  if st.use_simd {
    write_simd_impl(st, data)
  } else {
    write_scalar_impl(st, data)
  }
}

///|
/// Dispatches `write` to the scalar absorb path on scalar-only backends.
#cfg(not(any(target="native", target="wasm")))
fn poly_write_dispatch(st : Poly1305, data : BytesView) -> Unit {
  write_scalar_impl(st, data)
}

///|
/// Overwrites local accumulator `h_copy` with merged SIMD lanes when initialized.
///
/// `st.h` is all zero whenever `st.initialized` is true, so replacing `h_copy`
/// with the merged lane state preserves the scalar accumulator semantics.
/// Never mutates `st.lanes` or any other field of `st`.
#cfg(any(target="native", target="wasm"))
fn poly_digest_merge_dispatch(
  st : Poly1305,
  h_copy : FixedArray[UInt64],
) -> Unit {
  if st.initialized {
    simd_merge_lanes_into(st.lanes, st.mults, h_copy)
  }
}

///|
/// No SIMD lanes can be initialized on `wasm-gc`/`js`; leaves `h_copy` unchanged.
#cfg(not(any(target="native", target="wasm")))
fn poly_digest_merge_dispatch(
  st : Poly1305,
  h_copy : FixedArray[UInt64],
) -> Unit {
  let _ = st
  let _ = h_copy
}
