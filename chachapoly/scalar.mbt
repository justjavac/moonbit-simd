///|
/// Computes one 64-byte ChaCha20 keystream block into 16 caller-provided words.
///
/// Quarter-round rotation counts (16, 12, 8, 7), constants, column/diagonal
/// indices, and feed-forward addition adapt `run_rounds` from `src/backends/soft.rs`
/// of RustCrypto `chacha20` 0.10.2 and RFC 8439 section 2.3. All arithmetic is
/// `UInt32` and wraps modulo `2^32`. Caller guarantees `words.length() >= 16`;
/// indices `0..15` are statically in range and no allocation occurs.
fn scalar_block_words(
  c : ChaChaPoly,
  counter : UInt32,
  n0 : UInt32,
  n1 : UInt32,
  n2 : UInt32,
  words : FixedArray[UInt32],
) -> Unit {
  let k0 = c.k0
  let k1 = c.k1
  let k2 = c.k2
  let k3 = c.k3
  let k4 = c.k4
  let k5 = c.k5
  let k6 = c.k6
  let k7 = c.k7
  let mut s0 = 0x61707865U
  let mut s1 = 0x3320646eU
  let mut s2 = 0x79622d32U
  let mut s3 = 0x6b206574U
  let mut s4 = k0
  let mut s5 = k1
  let mut s6 = k2
  let mut s7 = k3
  let mut s8 = k4
  let mut s9 = k5
  let mut s10 = k6
  let mut s11 = k7
  let mut s12 = counter
  let mut s13 = n0
  let mut s14 = n1
  let mut s15 = n2
  for _ in 0..<10 {
    s0 = s0 + s4
    s12 = s12 ^ s0
    s12 = (s12 << 16) | (s12 >> 16)
    s8 = s8 + s12
    s4 = s4 ^ s8
    s4 = (s4 << 12) | (s4 >> 20)
    s0 = s0 + s4
    s12 = s12 ^ s0
    s12 = (s12 << 8) | (s12 >> 24)
    s8 = s8 + s12
    s4 = s4 ^ s8
    s4 = (s4 << 7) | (s4 >> 25)
    s1 = s1 + s5
    s13 = s13 ^ s1
    s13 = (s13 << 16) | (s13 >> 16)
    s9 = s9 + s13
    s5 = s5 ^ s9
    s5 = (s5 << 12) | (s5 >> 20)
    s1 = s1 + s5
    s13 = s13 ^ s1
    s13 = (s13 << 8) | (s13 >> 24)
    s9 = s9 + s13
    s5 = s5 ^ s9
    s5 = (s5 << 7) | (s5 >> 25)
    s2 = s2 + s6
    s14 = s14 ^ s2
    s14 = (s14 << 16) | (s14 >> 16)
    s10 = s10 + s14
    s6 = s6 ^ s10
    s6 = (s6 << 12) | (s6 >> 20)
    s2 = s2 + s6
    s14 = s14 ^ s2
    s14 = (s14 << 8) | (s14 >> 24)
    s10 = s10 + s14
    s6 = s6 ^ s10
    s6 = (s6 << 7) | (s6 >> 25)
    s3 = s3 + s7
    s15 = s15 ^ s3
    s15 = (s15 << 16) | (s15 >> 16)
    s11 = s11 + s15
    s7 = s7 ^ s11
    s7 = (s7 << 12) | (s7 >> 20)
    s3 = s3 + s7
    s15 = s15 ^ s3
    s15 = (s15 << 8) | (s15 >> 24)
    s11 = s11 + s15
    s7 = s7 ^ s11
    s7 = (s7 << 7) | (s7 >> 25)
    s0 = s0 + s5
    s15 = s15 ^ s0
    s15 = (s15 << 16) | (s15 >> 16)
    s10 = s10 + s15
    s5 = s5 ^ s10
    s5 = (s5 << 12) | (s5 >> 20)
    s0 = s0 + s5
    s15 = s15 ^ s0
    s15 = (s15 << 8) | (s15 >> 24)
    s10 = s10 + s15
    s5 = s5 ^ s10
    s5 = (s5 << 7) | (s5 >> 25)
    s1 = s1 + s6
    s12 = s12 ^ s1
    s12 = (s12 << 16) | (s12 >> 16)
    s11 = s11 + s12
    s6 = s6 ^ s11
    s6 = (s6 << 12) | (s6 >> 20)
    s1 = s1 + s6
    s12 = s12 ^ s1
    s12 = (s12 << 8) | (s12 >> 24)
    s11 = s11 + s12
    s6 = s6 ^ s11
    s6 = (s6 << 7) | (s6 >> 25)
    s2 = s2 + s7
    s13 = s13 ^ s2
    s13 = (s13 << 16) | (s13 >> 16)
    s8 = s8 + s13
    s7 = s7 ^ s8
    s7 = (s7 << 12) | (s7 >> 20)
    s2 = s2 + s7
    s13 = s13 ^ s2
    s13 = (s13 << 8) | (s13 >> 24)
    s8 = s8 + s13
    s7 = s7 ^ s8
    s7 = (s7 << 7) | (s7 >> 25)
    s3 = s3 + s4
    s14 = s14 ^ s3
    s14 = (s14 << 16) | (s14 >> 16)
    s9 = s9 + s14
    s4 = s4 ^ s9
    s4 = (s4 << 12) | (s4 >> 20)
    s3 = s3 + s4
    s14 = s14 ^ s3
    s14 = (s14 << 8) | (s14 >> 24)
    s9 = s9 + s14
    s4 = s4 ^ s9
    s4 = (s4 << 7) | (s4 >> 25)
  }
  words.unsafe_set(0, s0 + 0x61707865U)
  words.unsafe_set(1, s1 + 0x3320646eU)
  words.unsafe_set(2, s2 + 0x79622d32U)
  words.unsafe_set(3, s3 + 0x6b206574U)
  words.unsafe_set(4, s4 + k0)
  words.unsafe_set(5, s5 + k1)
  words.unsafe_set(6, s6 + k2)
  words.unsafe_set(7, s7 + k3)
  words.unsafe_set(8, s8 + k4)
  words.unsafe_set(9, s9 + k5)
  words.unsafe_set(10, s10 + k6)
  words.unsafe_set(11, s11 + k7)
  words.unsafe_set(12, s12 + counter)
  words.unsafe_set(13, s13 + n0)
  words.unsafe_set(14, s14 + n1)
  words.unsafe_set(15, s15 + n2)
}

///|
/// Writes one 64-byte scalar ChaCha20 keystream block into `out` at `at`.
///
/// Used for block 0 (Poly1305 one-time key derivation) on every backend.
/// Caller guarantees `at >= 0` and `at + 64 <= out.length()`. `words` holds
/// 16 elements so indices `0..15` are in range; `unsafe_write_uint32_le` is
/// byte-wise and imposes no alignment requirement on `out` or `at`.
fn scalar_block_into(
  c : ChaChaPoly,
  counter : UInt32,
  n0 : UInt32,
  n1 : UInt32,
  n2 : UInt32,
  out : FixedArray[Byte],
  at : Int32,
) -> Unit {
  let words = FixedArray::make(16, 0U)
  scalar_block_words(c, counter, n0, n1, n2, words)
  for j in 0..<16 {
    out.unsafe_write_uint32_le(at + j * 4, words.unsafe_get(j))
  }
}

///|
/// XORs `len` bytes of backing `src` starting at backing offset `src_off` with
/// ChaCha20 keystream beginning at block `counter` into `out` at `out_at`.
///
/// Caller guarantees `src_off >= 0`, `len >= 0`, `src_off + len <= src.length()`,
/// and `out_at + len <= out.length()`. `words` is allocated once before the loop
/// and reused for every block (zero heap allocations inside the block loop).
/// Every full-block read lies in `[src_off, src_off + len)` and every write lies
/// in `[out_at, out_at + len)`; the final partial block XORs byte-by-byte from
/// the little-endian words without reading past `len` bytes.
fn scalar_xor_into(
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
) -> Unit {
  if len <= 0 {
    return
  }
  let words = FixedArray::make(16, 0U)
  let mut at = 0
  let mut ctr = counter
  while len - at >= 64 {
    scalar_block_words(c, ctr, n0, n1, n2, words)
    let pos = out_at + at
    let sp = src_off + at
    for j in 0..<16 {
      out.unsafe_write_uint32_le(
        pos + j * 4,
        words.unsafe_get(j) ^ src.unsafe_read_uint32_le(sp + j * 4),
      )
    }
    at += 64
    ctr += 1U
  }
  if at < len {
    scalar_block_words(c, ctr, n0, n1, n2, words)
    for j in at..<len {
      let rel = j - at
      let ks = ((words.unsafe_get(rel >> 2) >> ((rel & 3) * 8)) & 0xFFU).to_byte()
      out.unsafe_set(out_at + j, src.unsafe_get(src_off + j) ^ ks)
    }
  }
}
