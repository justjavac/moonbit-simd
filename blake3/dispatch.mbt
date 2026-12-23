///|
/// Dispatches seven-round pre-feed-forward compression to row SIMD when `simd`
/// is true on native or linear-memory Wasm, and to scalar otherwise.
#cfg(any(target="native", target="wasm"))
fn compress_pre_dispatch(
  cv : FixedArray[UInt32],
  m : FixedArray[UInt32],
  block_len : UInt32,
  counter : UInt64,
  flags : UInt32,
  state : FixedArray[UInt32],
  simd : Bool,
) -> Unit {
  if simd {
    compress_pre_simd(cv, m, block_len, counter, flags, state)
  } else {
    compress_pre_scalar(cv, m, block_len, counter, flags, state)
  }
}

///|
/// Dispatches pre-feed-forward compression to scalar on Wasm GC.
#cfg(target="wasm-gc")
fn compress_pre_dispatch(
  cv : FixedArray[UInt32],
  m : FixedArray[UInt32],
  block_len : UInt32,
  counter : UInt64,
  flags : UInt32,
  state : FixedArray[UInt32],
  simd : Bool,
) -> Unit {
  let _ = simd
  compress_pre_scalar(cv, m, block_len, counter, flags, state)
}

///|
/// Dispatches pre-feed-forward compression to scalar on JavaScript.
#cfg(target="js")
fn compress_pre_dispatch(
  cv : FixedArray[UInt32],
  m : FixedArray[UInt32],
  block_len : UInt32,
  counter : UInt64,
  flags : UInt32,
  state : FixedArray[UInt32],
  simd : Bool,
) -> Unit {
  let _ = simd
  compress_pre_scalar(cv, m, block_len, counter, flags, state)
}

///|
/// Computes the complete 16-word BLAKE3 compression output into `state`.
///
/// Words `state[0..8]` are `pre[i] ^ pre[i+8]` (the chaining value) and words
/// `state[8..16]` are `pre[i+8] ^ cv[i]`, matching upstream `portable.rs`
/// `compress_xof`. Neither `cv` nor `m` is modified.
fn compress_full_into(
  cv : FixedArray[UInt32],
  m : FixedArray[UInt32],
  block_len : UInt32,
  counter : UInt64,
  flags : UInt32,
  state : FixedArray[UInt32],
  simd : Bool,
) -> Unit {
  compress_pre_dispatch(cv, m, block_len, counter, flags, state, simd)
  for i in 0..<8 {
    let a = state[i]
    let b = state[i + 8]
    state[i] = a ^ b
    state[i + 8] = b ^ cv[i]
  }
}

///|
/// Runs one four-chunk SIMD batch producing four 32-byte chunk chaining values
/// at `out[out_off + k*32]` on native or Wasm when `simd` is true. Returns false
/// without touching `out` when SIMD is disabled.
#cfg(any(target="native", target="wasm"))
fn hash4_chunks_cv(
  data : BytesView,
  base : Int32,
  counter : UInt64,
  out : FixedArray[Byte],
  out_off : Int32,
  simd : Bool,
) -> Bool {
  if simd {
    hash4_simd(
      data, base, chunk_len, 16, 64U, iv, counter, true, 0U, flag_chunk_start, flag_chunk_end,
      false, out, out_off,
    )
    true
  } else {
    false
  }
}

///|
/// Wasm GC has no linear-memory SIMD path; four-chunk batches return false.
#cfg(target="wasm-gc")
fn hash4_chunks_cv(
  data : BytesView,
  base : Int32,
  counter : UInt64,
  out : FixedArray[Byte],
  out_off : Int32,
  simd : Bool,
) -> Bool {
  let _ = (data, base, counter, out, out_off, simd)
  false
}

///|
/// JavaScript has no SIMD path here; four-chunk batches return false.
#cfg(target="js")
fn hash4_chunks_cv(
  data : BytesView,
  base : Int32,
  counter : UInt64,
  out : FixedArray[Byte],
  out_off : Int32,
  simd : Bool,
) -> Bool {
  let _ = (data, base, counter, out, out_off, simd)
  false
}

///|
/// Compresses four parent blocks from four adjacent child-CV pairs.
///
/// Parent `p` occupies 64 contiguous bytes at `buf[pair_byte_off + p*64]`
/// because its two child chaining values sit consecutively in `buf`. Writes
/// four 32-byte parent chaining values to `out` at `out_off + p*32`. Returns
/// false without modifying `out` when vector batching is unavailable.
#cfg(any(target="native", target="wasm"))
fn hash4_parents_cv(
  buf : FixedArray[Byte],
  pair_byte_off : Int32,
  out : FixedArray[Byte],
  out_off : Int32,
  simd : Bool,
) -> Bool {
  if simd {
    let b : Bytes = buf.unsafe_reinterpret_as_bytes()
    hash4_simd(
      b[:],
      pair_byte_off,
      block_len_bytes,
      1,
      64U,
      iv,
      0UL,
      false,
      flag_parent,
      0U,
      0U,
      false,
      out,
      out_off,
    )
    true
  } else {
    false
  }
}

///|
/// Wasm GC scalar fallback for four-parent batches.
#cfg(target="wasm-gc")
fn hash4_parents_cv(
  buf : FixedArray[Byte],
  pair_byte_off : Int32,
  out : FixedArray[Byte],
  out_off : Int32,
  simd : Bool,
) -> Bool {
  let _ = (buf, pair_byte_off, out, out_off, simd)
  false
}

///|
/// JavaScript scalar fallback for four-parent batches.
#cfg(target="js")
fn hash4_parents_cv(
  buf : FixedArray[Byte],
  pair_byte_off : Int32,
  out : FixedArray[Byte],
  out_off : Int32,
  simd : Bool,
) -> Bool {
  let _ = (buf, pair_byte_off, out, out_off, simd)
  false
}

///|
/// Compresses four consecutive 64-byte root XOF output blocks in parallel.
///
/// `block_bytes` holds the 64-byte root message block (shared by all four
/// lanes), `cv_init` is the root input chaining value, `block_len` is the root
/// message byte length, and `counter` is the first output block counter. Writes
/// four 64-byte XOF blocks (256 bytes total) to `out` at `out_off`. Returns false
/// without modifying `out` when vector batching is unavailable.
#cfg(any(target="native", target="wasm"))
fn hash4_xof_blocks(
  cv_init : FixedArray[UInt32],
  block_bytes : FixedArray[Byte],
  block_len : UInt32,
  counter : UInt64,
  flags : UInt32,
  out : FixedArray[Byte],
  out_off : Int32,
  simd : Bool,
) -> Bool {
  if simd {
    let b : Bytes = block_bytes.unsafe_reinterpret_as_bytes()
    hash4_simd(
      b[:],
      0,
      0,
      1,
      block_len,
      cv_init,
      counter,
      true,
      flags,
      0U,
      0U,
      true,
      out,
      out_off,
    )
    true
  } else {
    false
  }
}

///|
/// Wasm GC scalar fallback for four-block XOF batches.
#cfg(target="wasm-gc")
fn hash4_xof_blocks(
  cv_init : FixedArray[UInt32],
  block_bytes : FixedArray[Byte],
  block_len : UInt32,
  counter : UInt64,
  flags : UInt32,
  out : FixedArray[Byte],
  out_off : Int32,
  simd : Bool,
) -> Bool {
  let _ = (cv_init, block_bytes, block_len, counter, flags, out, out_off, simd)
  false
}

///|
/// JavaScript scalar fallback for four-block XOF batches.
#cfg(target="js")
fn hash4_xof_blocks(
  cv_init : FixedArray[UInt32],
  block_bytes : FixedArray[Byte],
  block_len : UInt32,
  counter : UInt64,
  flags : UInt32,
  out : FixedArray[Byte],
  out_off : Int32,
  simd : Bool,
) -> Bool {
  let _ = (cv_init, block_bytes, block_len, counter, flags, out, out_off, simd)
  false
}
