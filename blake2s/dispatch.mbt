///|
/// Compresses one 64-byte block with the `u32x4` `V128` kernel when `simd` is true
/// and the scalar `UInt32` kernel when `simd` is false, on `native` and `wasm`.
///
/// `b[off..off + 64]` must lie inside `b` and is never mutated. `(t0, t1)` is the
/// 64-bit byte counter low/high word pair and `last` sets the final-block flag.
/// Both paths compute identical BLAKE2s chaining output.
#cfg(any(target="native", target="wasm"))
fn compress_block_dispatch(
  h : FixedArray[UInt32],
  b : Bytes,
  off : Int32,
  t0 : UInt32,
  t1 : UInt32,
  last : Bool,
  simd : Bool,
) -> Unit {
  if simd {
    compress_block_simd(h, b, off, t0, t1, last)
  } else {
    compress_block_scalar(h, b, off, t0, t1, last)
  }
}

///|
/// Compresses one 64-byte block with the scalar `UInt32` kernel on `wasm-gc`/`js`.
///
/// `simd` is accepted and ignored so callers compile uniformly on every backend;
/// `simd=true` on `wasm-gc` and `js` is documented scalar fallback.
#cfg(not(any(target="native", target="wasm")))
fn compress_block_dispatch(
  h : FixedArray[UInt32],
  b : Bytes,
  off : Int32,
  t0 : UInt32,
  t1 : UInt32,
  last : Bool,
  simd : Bool,
) -> Unit {
  let _ = simd
  compress_block_scalar(h, b, off, t0, t1, last)
}

///|
/// Advances the 64-bit block byte counter (`t0` low word, `t1` high word) by 64.
///
/// Uses `UInt32` wrapping addition and explicit unsigned carry (`nt0 < t0`) into
/// `t1`, so no 64-bit arithmetic or JS `BigInt` is needed on any backend.
#inline
fn advance_t64(st : Blake2s) -> Unit {
  let nt0 = st.t0 + 64U
  if nt0 < st.t0 {
    st.t1 = st.t1 + 1U
  }
  st.t0 = nt0
}

///|
/// Absorbs `data` into streaming state `st` while keeping the last block pending.
///
/// Buffer invariant: `st.used` is in `0..=64` and `st.buf[0..st.used]` holds bytes
/// not yet compressed; `st.t0/st.t1` counts bytes already compressed in non-final
/// blocks only. A full 64-byte pending block is compressed non-final ONLY when
/// more input is known to follow (`pos < n`), so an exact-multiple message ending
/// at a block boundary keeps that block for final-flag compression in `digest`.
///
/// Keyed initialization starts with `used = 64` holding the padded key block and
/// `t0 = t1 = 0`: an empty message finalizes the key block itself with counter 64
/// and `f0`, while any non-empty write compresses the key block non-final with
/// counter 64 before absorbing message bytes.
///
/// Views are read only through `blit_from_bytesview` (bounded slices) and direct
/// full-block reads `data.data()[base + pos .. base + pos + 64]` strictly inside
/// the view (`n - pos > 64`), so unaligned views work and no byte outside
/// `[data.start_offset(), data.start_offset() + n)` is ever read. `data` is never
/// retained or mutated.
fn write_dispatch(st : Blake2s, data : BytesView) -> Unit {
  let n = data.length()
  if n == 0 {
    return
  }
  let mut pos = 0
  if st.used > 0 {
    let room = 64 - st.used
    let left = n - pos
    let take = if room < left { room } else { left }
    st.buf.blit_from_bytesview(st.used, data[pos:pos + take])
    st.used += take
    pos += take
    if st.used == 64 && pos < n {
      advance_t64(st)
      let bb : Bytes = st.buf.unsafe_reinterpret_as_bytes()
      compress_block_dispatch(st.h, bb, 0, st.t0, st.t1, false, st.simd)
      st.used = 0
    }
  }
  if pos < n && st.used == 0 {
    while n - pos > 64 {
      advance_t64(st)
      compress_block_dispatch(
        st.h,
        data.data(),
        data.start_offset() + pos,
        st.t0,
        st.t1,
        false,
        st.simd,
      )
      pos += 64
    }
    let rem = n - pos
    st.buf.blit_from_bytesview(0, data[pos:pos + rem])
    st.used = rem
  }
}
