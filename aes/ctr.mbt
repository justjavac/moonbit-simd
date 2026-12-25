///|
/// Dispatches encryption to the `V128` kernel on `native`/`wasm`
/// when `simd` is true and at least 8 blocks are present; otherwise uses scalar.
#cfg(any(target="native", target="wasm"))
fn encrypt_blocks_dispatch(
  rk_s : FixedArray[UInt32],
  rk_v : FixedArray[UInt64],
  nr : Int32,
  simd : Bool,
  src : Bytes,
  src_off : Int32,
  out : FixedArray[Byte],
  nblocks : Int32,
) -> Unit {
  if simd && nblocks >= 8 {
    encrypt_blocks_simd(rk_s, rk_v, nr, src, src_off, out, 0, nblocks)
  } else {
    encrypt_u32_blocks(rk_s, nr, src, src_off, out, 0, nblocks)
  }
}

///|
/// Scalar fallback for encryption on `wasm-gc`/`js` (both `simd` values).
#cfg(not(any(target="native", target="wasm")))
fn encrypt_blocks_dispatch(
  rk_s : FixedArray[UInt32],
  rk_v : FixedArray[UInt64],
  nr : Int32,
  simd : Bool,
  src : Bytes,
  src_off : Int32,
  out : FixedArray[Byte],
  nblocks : Int32,
) -> Unit {
  let _ = rk_v
  let _ = simd
  encrypt_u32_blocks(rk_s, nr, src, src_off, out, 0, nblocks)
}

///|
/// Dispatches decryption to the `V128` kernel on `native`/`wasm`
/// when `simd` is true and at least 8 blocks are present; otherwise uses scalar.
#cfg(any(target="native", target="wasm"))
fn decrypt_blocks_dispatch(
  rk_s : FixedArray[UInt32],
  rk_v : FixedArray[UInt64],
  nr : Int32,
  simd : Bool,
  src : Bytes,
  src_off : Int32,
  out : FixedArray[Byte],
  nblocks : Int32,
) -> Unit {
  if simd && nblocks >= 8 {
    decrypt_blocks_simd(rk_s, rk_v, nr, src, src_off, out, 0, nblocks)
  } else {
    decrypt_u32_blocks(rk_s, nr, src, src_off, out, 0, nblocks)
  }
}

///|
/// Scalar fallback for decryption on `wasm-gc`/`js` (both `simd` values).
#cfg(not(any(target="native", target="wasm")))
fn decrypt_blocks_dispatch(
  rk_s : FixedArray[UInt32],
  rk_v : FixedArray[UInt64],
  nr : Int32,
  simd : Bool,
  src : Bytes,
  src_off : Int32,
  out : FixedArray[Byte],
  nblocks : Int32,
) -> Unit {
  let _ = rk_v
  let _ = simd
  decrypt_u32_blocks(rk_s, nr, src, src_off, out, 0, nblocks)
}

///|
/// One-shot stateless AES-CTR XOR using the scalar u32 kernel.
/// Increments the full 128-bit big-endian counter modulo `2^128` per 16-byte block,
/// matching SP 800-38A counter carry and `mooncrypt` `Ctr`. Writes exact `input.length()`
/// bytes into preallocated `out` and never mutates `self`, `iv`, or `input`.
fn ctr_xor_scalar_core(
  rk_s : FixedArray[UInt32],
  nr : Int32,
  iv : BytesView,
  input : BytesView,
  out : FixedArray[Byte],
) -> Unit {
  let n = input.length()
  if n == 0 {
    return
  }
  let mut hi = iv.unsafe_read_uint64_be(0)
  let mut lo = iv.unsafe_read_uint64_be(8)
  let kbuf = FixedArray::make(32, b'\x00')
  let ksbuf = FixedArray::make(32, b'\x00')
  let kb : Bytes = kbuf.unsafe_reinterpret_as_bytes()
  let mut pos = 0
  while pos + 32 <= n {
    kbuf.unsafe_write_uint64_be(0, hi)
    kbuf.unsafe_write_uint64_be(8, lo)
    lo = lo + 1UL
    if lo == 0UL {
      hi = hi + 1UL
    }
    kbuf.unsafe_write_uint64_be(16, hi)
    kbuf.unsafe_write_uint64_be(24, lo)
    lo = lo + 1UL
    if lo == 0UL {
      hi = hi + 1UL
    }
    encrypt_u32_blocks(rk_s, nr, kb, 0, ksbuf, 0, 2)
    for j in 0..<32 {
      out.unsafe_set(pos + j, input.unsafe_get(pos + j) ^ ksbuf.unsafe_get(j))
    }
    pos += 32
  }
  if pos < n {
    let rem = n - pos
    kbuf.unsafe_write_uint64_be(0, hi)
    kbuf.unsafe_write_uint64_be(8, lo)
    lo = lo + 1UL
    if lo == 0UL {
      hi = hi + 1UL
    }
    kbuf.unsafe_write_uint64_be(16, hi)
    kbuf.unsafe_write_uint64_be(24, lo)
    encrypt_u32_blocks(rk_s, nr, kb, 0, ksbuf, 0, 2)
    for j in 0..<rem {
      out.unsafe_set(pos + j, input.unsafe_get(pos + j) ^ ksbuf.unsafe_get(j))
    }
  }
}

///|
/// One-shot stateless AES-CTR XOR using the `V128` `i64x2` 8-block kernel for keystream.
/// Counter blocks are formed directly as `UInt64` big-endian words (`bswap_u64` to
/// little-endian load words) and XORed into `out` word-by-word inside the vector batch;
/// any trailing `1..127` bytes use one final vector pass into a single preallocated
/// 128-byte buffer. Allocates no per-batch memory.
#cfg(any(target="native", target="wasm"))
fn ctr_xor_simd_core(
  rk_v : FixedArray[UInt64],
  nr : Int32,
  iv : BytesView,
  input : BytesView,
  out : FixedArray[Byte],
) -> Unit {
  let n = input.length()
  if n == 0 {
    return
  }
  let mut hi = iv.unsafe_read_uint64_be(0)
  let mut lo = iv.unsafe_read_uint64_be(8)
  let src = input.data()
  let base = input.start_offset()
  let mut pos = 0
  while pos + 128 <= n {
    let chi0 = hi
    let clo0 = lo
    lo = lo + 1UL
    if lo == 0UL {
      hi = hi + 1UL
    }
    let chi1 = hi
    let clo1 = lo
    lo = lo + 1UL
    if lo == 0UL {
      hi = hi + 1UL
    }
    let chi2 = hi
    let clo2 = lo
    lo = lo + 1UL
    if lo == 0UL {
      hi = hi + 1UL
    }
    let chi3 = hi
    let clo3 = lo
    lo = lo + 1UL
    if lo == 0UL {
      hi = hi + 1UL
    }
    let chi4 = hi
    let clo4 = lo
    lo = lo + 1UL
    if lo == 0UL {
      hi = hi + 1UL
    }
    let chi5 = hi
    let clo5 = lo
    lo = lo + 1UL
    if lo == 0UL {
      hi = hi + 1UL
    }
    let chi6 = hi
    let clo6 = lo
    lo = lo + 1UL
    if lo == 0UL {
      hi = hi + 1UL
    }
    let chi7 = hi
    let clo7 = lo
    lo = lo + 1UL
    if lo == 0UL {
      hi = hi + 1UL
    }
    let l0 = bswap_u64(chi0)
    let h0 = bswap_u64(clo0)
    let l1 = bswap_u64(chi1)
    let h1 = bswap_u64(clo1)
    let l2 = bswap_u64(chi2)
    let h2 = bswap_u64(clo2)
    let l3 = bswap_u64(chi3)
    let h3 = bswap_u64(clo3)
    let l4 = bswap_u64(chi4)
    let h4 = bswap_u64(clo4)
    let l5 = bswap_u64(chi5)
    let h5 = bswap_u64(clo5)
    let l6 = bswap_u64(chi6)
    let h6 = bswap_u64(clo6)
    let l7 = bswap_u64(chi7)
    let h7 = bswap_u64(clo7)
    encrypt8_words_simd(
      rk_v,
      nr,
      l0,
      h0,
      l1,
      h1,
      l2,
      h2,
      l3,
      h3,
      l4,
      h4,
      l5,
      h5,
      l6,
      h6,
      l7,
      h7,
      out,
      pos,
      src,
      base + pos,
      true,
    )
    pos += 128
  }
  if pos < n {
    let rem = n - pos
    let ks_buf = FixedArray::make(128, b'\x00')
    let chi0 = hi
    let clo0 = lo
    lo = lo + 1UL
    if lo == 0UL {
      hi = hi + 1UL
    }
    let chi1 = hi
    let clo1 = lo
    lo = lo + 1UL
    if lo == 0UL {
      hi = hi + 1UL
    }
    let chi2 = hi
    let clo2 = lo
    lo = lo + 1UL
    if lo == 0UL {
      hi = hi + 1UL
    }
    let chi3 = hi
    let clo3 = lo
    lo = lo + 1UL
    if lo == 0UL {
      hi = hi + 1UL
    }
    let chi4 = hi
    let clo4 = lo
    lo = lo + 1UL
    if lo == 0UL {
      hi = hi + 1UL
    }
    let chi5 = hi
    let clo5 = lo
    lo = lo + 1UL
    if lo == 0UL {
      hi = hi + 1UL
    }
    let chi6 = hi
    let clo6 = lo
    lo = lo + 1UL
    if lo == 0UL {
      hi = hi + 1UL
    }
    let chi7 = hi
    let clo7 = lo
    lo = lo + 1UL
    if lo == 0UL {
      hi = hi + 1UL
    }
    let l0 = bswap_u64(chi0)
    let h0 = bswap_u64(clo0)
    let l1 = bswap_u64(chi1)
    let h1 = bswap_u64(clo1)
    let l2 = bswap_u64(chi2)
    let h2 = bswap_u64(clo2)
    let l3 = bswap_u64(chi3)
    let h3 = bswap_u64(clo3)
    let l4 = bswap_u64(chi4)
    let h4 = bswap_u64(clo4)
    let l5 = bswap_u64(chi5)
    let h5 = bswap_u64(clo5)
    let l6 = bswap_u64(chi6)
    let h6 = bswap_u64(clo6)
    let l7 = bswap_u64(chi7)
    let h7 = bswap_u64(clo7)
    encrypt8_words_simd(
      rk_v, nr, l0, h0, l1, h1, l2, h2, l3, h3, l4, h4, l5, h5, l6, h6, l7, h7, ks_buf,
      0, b"", 0, false,
    )
    for j in 0..<rem {
      out.unsafe_set(pos + j, input.unsafe_get(pos + j) ^ ks_buf.unsafe_get(j))
    }
  }
}

///|
/// Dispatches CTR keystream generation to SIMD on `native`/`wasm` when `simd` is set.
#cfg(any(target="native", target="wasm"))
fn ctr_xor_dispatch(
  rk_s : FixedArray[UInt32],
  rk_v : FixedArray[UInt64],
  nr : Int32,
  simd : Bool,
  iv : BytesView,
  input : BytesView,
  out : FixedArray[Byte],
) -> Unit {
  if simd {
    ctr_xor_simd_core(rk_v, nr, iv, input, out)
  } else {
    ctr_xor_scalar_core(rk_s, nr, iv, input, out)
  }
}

///|
/// Scalar CTR dispatch fallback for `wasm-gc`/`js` (both `simd` settings).
#cfg(not(any(target="native", target="wasm")))
fn ctr_xor_dispatch(
  rk_s : FixedArray[UInt32],
  rk_v : FixedArray[UInt64],
  nr : Int32,
  simd : Bool,
  iv : BytesView,
  input : BytesView,
  out : FixedArray[Byte],
) -> Unit {
  let _ = rk_v
  let _ = simd
  ctr_xor_scalar_core(rk_s, nr, iv, input, out)
}
