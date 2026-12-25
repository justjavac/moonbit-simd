///|
/// Dispatches payload ChaCha20 XOR into caller-provided `out` by `simd` flag.
///
/// Caller guarantees `src_off >= 0`, `len >= 0`, `src_off + len <= src.length()`,
/// and `out_at + len <= out.length()`, and that `counter` is the initial ChaCha20
/// block counter (`1U` for RFC 8439 payload). Never mutates `src` or `c`.
fn xor_dispatch(
  c : ChaChaPoly,
  src : Bytes,
  src_off : Int32,
  len : Int32,
  n0 : UInt32,
  n1 : UInt32,
  n2 : UInt32,
  counter : UInt32,
  out : FixedArray[Byte],
  out_at : Int32,
  simd : Bool,
) -> Unit {
  if simd {
    xor_simd(c, src, src_off, len, n0, n1, n2, counter, out, out_at)
  } else {
    scalar_xor_into(c, src, src_off, len, n0, n1, n2, counter, out, out_at)
  }
}

///|
/// Computes the RFC 8439 AEAD tag over `aad` and ciphertext section into `out`.
///
/// Derives the one-time key from scalar ChaCha20 block 0 (`block0[0:32]`: `r`
/// clamped in bytes `0..16`, `s` in bytes `16..32`) and streams `aad`, `pad16(aad)`,
/// ciphertext slice `ct_src[ct_off .. ct_off + ct_len]`, `pad16(ct)`, and
/// `le64(aad_len) || le64(ct_len)` into a local scalar Poly1305 state with O(1)
/// memory overhead and no concatenated MAC buffer. After AAD and ciphertext are
/// each zero-padded to multiples of 16 bytes, `st.used == 0` holds (their absorbed
/// byte counts are multiples of 16), so the final 16-byte length block starts
/// aligned and leaves `st.used == 0` at `poly_mac_finish_into`.
/// Caller guarantees `ct_off >= 0`, `ct_len >= 0`, `ct_off + ct_len <= ct_src.length()`,
/// `at + 16 <= out.length()`, and nonce length 12 already validated (so `n0, n1, n2`
/// are the three little-endian nonce words).
fn compute_tag_into(
  c : ChaChaPoly,
  n0 : UInt32,
  n1 : UInt32,
  n2 : UInt32,
  aad : BytesView,
  ct_src : Bytes,
  ct_off : Int32,
  ct_len : Int32,
  out : FixedArray[Byte],
  at : Int32,
) -> Unit {
  let b0 = FixedArray::make(64, b'\x00')
  scalar_block_into(c, 0U, n0, n1, n2, b0, 0)
  let st = poly_mac_new(b0.unsafe_reinterpret_as_bytes())
  let aad_len = aad.length()
  poly_mac_write(st, aad.data(), aad.start_offset(), aad_len)
  poly_mac_pad16(st, aad_len)
  poly_mac_write(st, ct_src, ct_off, ct_len)
  poly_mac_pad16(st, ct_len)
  let lbuf = FixedArray::make(16, b'\x00')
  // Lengths are non-negative Int32 (< 2^31), so LE64 high 32-bit words are zero.
  lbuf.unsafe_write_uint32_le(0, aad_len.reinterpret_as_uint())
  lbuf.unsafe_write_uint32_le(4, 0U)
  lbuf.unsafe_write_uint32_le(8, ct_len.reinterpret_as_uint())
  lbuf.unsafe_write_uint32_le(12, 0U)
  poly_mac_write(st, lbuf.unsafe_reinterpret_as_bytes(), 0, 16)
  poly_mac_finish_into(st, out, at)
}
