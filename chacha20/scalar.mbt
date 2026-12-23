///|
/// Computes one 64-byte ChaCha20 keystream block into 16 caller-provided words.
///
/// Quarter-round rotation counts, constants, and column/diagonal indices adapt
/// `quarter_round` from `src/lib.rs` and `run_rounds` from `src/backends/soft.rs`
/// in RustCrypto chacha20 0.10.2.
#cfg(any(target="native", target="wasm"))
fn scalar_block_words(
  cipher : Cipher,
  counter : UInt32,
  n0 : UInt32,
  n1 : UInt32,
  n2 : UInt32,
  words : FixedArray[UInt32],
) -> Unit {
  let k0 = cipher.k0
  let k1 = cipher.k1
  let k2 = cipher.k2
  let k3 = cipher.k3
  let k4 = cipher.k4
  let k5 = cipher.k5
  let k6 = cipher.k6
  let k7 = cipher.k7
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
  words[0] = s0 + 0x61707865U
  words[1] = s1 + 0x3320646eU
  words[2] = s2 + 0x79622d32U
  words[3] = s3 + 0x6b206574U
  words[4] = s4 + k0
  words[5] = s5 + k1
  words[6] = s6 + k2
  words[7] = s7 + k3
  words[8] = s8 + k4
  words[9] = s9 + k5
  words[10] = s10 + k6
  words[11] = s11 + k7
  words[12] = s12 + counter
  words[13] = s13 + n0
  words[14] = s14 + n1
  words[15] = s15 + n2
}

///|
/// Writes one 64-byte keystream block into `out` at byte offset `at`.
///
/// The caller guarantees `at + 64 <= out.length()`.
fn scalar_block_into(
  cipher : Cipher,
  counter : UInt32,
  n0 : UInt32,
  n1 : UInt32,
  n2 : UInt32,
  out : FixedArray[Byte],
  at : Int32,
) -> Unit {
  let k0 = cipher.k0
  let k1 = cipher.k1
  let k2 = cipher.k2
  let k3 = cipher.k3
  let k4 = cipher.k4
  let k5 = cipher.k5
  let k6 = cipher.k6
  let k7 = cipher.k7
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
  out.unsafe_write_uint32_le(at + 0, s0 + 0x61707865U)
  out.unsafe_write_uint32_le(at + 4, s1 + 0x3320646eU)
  out.unsafe_write_uint32_le(at + 8, s2 + 0x79622d32U)
  out.unsafe_write_uint32_le(at + 12, s3 + 0x6b206574U)
  out.unsafe_write_uint32_le(at + 16, s4 + k0)
  out.unsafe_write_uint32_le(at + 20, s5 + k1)
  out.unsafe_write_uint32_le(at + 24, s6 + k2)
  out.unsafe_write_uint32_le(at + 28, s7 + k3)
  out.unsafe_write_uint32_le(at + 32, s8 + k4)
  out.unsafe_write_uint32_le(at + 36, s9 + k5)
  out.unsafe_write_uint32_le(at + 40, s10 + k6)
  out.unsafe_write_uint32_le(at + 44, s11 + k7)
  out.unsafe_write_uint32_le(at + 48, s12 + counter)
  out.unsafe_write_uint32_le(at + 52, s13 + n0)
  out.unsafe_write_uint32_le(at + 56, s14 + n1)
  out.unsafe_write_uint32_le(at + 60, s15 + n2)
}

///|
/// XORs `data` with scalar ChaCha20 keystream starting at block `counter`.
///
/// The caller must have validated nonce length and counter range already.
fn scalar_xor(
  cipher : Cipher,
  data : BytesView,
  n0 : UInt32,
  n1 : UInt32,
  n2 : UInt32,
  counter : UInt32,
) -> Bytes {
  let length = data.length()
  let out = FixedArray::make(length, b'\x00')
  let buf = data.data()
  let dbase = data.start_offset()
  let k0 = cipher.k0
  let k1 = cipher.k1
  let k2 = cipher.k2
  let k3 = cipher.k3
  let k4 = cipher.k4
  let k5 = cipher.k5
  let k6 = cipher.k6
  let k7 = cipher.k7
  let mut at = 0
  let mut ctr = counter
  while length - at >= 64 {
    let counter = ctr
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
    out.unsafe_write_uint32_le(
      at + 0,
      (s0 + 0x61707865U) ^ buf.unsafe_read_uint32_le(dbase + at + 0),
    )
    out.unsafe_write_uint32_le(
      at + 4,
      (s1 + 0x3320646eU) ^ buf.unsafe_read_uint32_le(dbase + at + 4),
    )
    out.unsafe_write_uint32_le(
      at + 8,
      (s2 + 0x79622d32U) ^ buf.unsafe_read_uint32_le(dbase + at + 8),
    )
    out.unsafe_write_uint32_le(
      at + 12,
      (s3 + 0x6b206574U) ^ buf.unsafe_read_uint32_le(dbase + at + 12),
    )
    out.unsafe_write_uint32_le(
      at + 16,
      (s4 + k0) ^ buf.unsafe_read_uint32_le(dbase + at + 16),
    )
    out.unsafe_write_uint32_le(
      at + 20,
      (s5 + k1) ^ buf.unsafe_read_uint32_le(dbase + at + 20),
    )
    out.unsafe_write_uint32_le(
      at + 24,
      (s6 + k2) ^ buf.unsafe_read_uint32_le(dbase + at + 24),
    )
    out.unsafe_write_uint32_le(
      at + 28,
      (s7 + k3) ^ buf.unsafe_read_uint32_le(dbase + at + 28),
    )
    out.unsafe_write_uint32_le(
      at + 32,
      (s8 + k4) ^ buf.unsafe_read_uint32_le(dbase + at + 32),
    )
    out.unsafe_write_uint32_le(
      at + 36,
      (s9 + k5) ^ buf.unsafe_read_uint32_le(dbase + at + 36),
    )
    out.unsafe_write_uint32_le(
      at + 40,
      (s10 + k6) ^ buf.unsafe_read_uint32_le(dbase + at + 40),
    )
    out.unsafe_write_uint32_le(
      at + 44,
      (s11 + k7) ^ buf.unsafe_read_uint32_le(dbase + at + 44),
    )
    out.unsafe_write_uint32_le(
      at + 48,
      (s12 + counter) ^ buf.unsafe_read_uint32_le(dbase + at + 48),
    )
    out.unsafe_write_uint32_le(
      at + 52,
      (s13 + n0) ^ buf.unsafe_read_uint32_le(dbase + at + 52),
    )
    out.unsafe_write_uint32_le(
      at + 56,
      (s14 + n1) ^ buf.unsafe_read_uint32_le(dbase + at + 56),
    )
    out.unsafe_write_uint32_le(
      at + 60,
      (s15 + n2) ^ buf.unsafe_read_uint32_le(dbase + at + 60),
    )
    at += 64
    ctr += 1U
  }
  if at < length {
    let tail = FixedArray::make(64, b'\x00')
    scalar_block_into(cipher, ctr, n0, n1, n2, tail, 0)
    for j in at..<length {
      out[j] = data[j] ^ tail[j - at]
    }
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// XORs the tail of `data` starting at `start_at` directly into `out`.
///
/// Callers pass `0 <= start_at <= data.length()`, `start_at % 64 == 0` (or `start_at == data.length()` for a no-op), and a pre-checked block counter `ctr` corresponding to `start_at`.
#cfg(any(target="native", target="wasm"))
fn xor_tail_into(
  cipher : Cipher,
  data : BytesView,
  n0 : UInt32,
  n1 : UInt32,
  n2 : UInt32,
  ctr : UInt32,
  start_at : Int32,
  out : FixedArray[Byte],
) -> Unit {
  let length = data.length()
  let buf = data.data()
  let dbase = data.start_offset()
  let words = FixedArray::make(16, 0U)
  let mut at = start_at
  let mut c = ctr
  while length - at >= 64 {
    scalar_block_words(cipher, c, n0, n1, n2, words)
    for j in 0..<16 {
      let pos = at + j * 4
      out.unsafe_write_uint32_le(
        pos,
        words[j] ^ buf.unsafe_read_uint32_le(dbase + pos),
      )
    }
    at += 64
    c += 1U
  }
  if at < length {
    scalar_block_words(cipher, c, n0, n1, n2, words)
    for j in at..<length {
      let rel = j - at
      let b = ((words[rel >> 2] >> ((rel & 3) * 8)) & 0xFFU).to_byte()
      out[j] = data[j] ^ b
    }
  }
}
