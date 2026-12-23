///|
/// Rotates a 32-bit word right by `n` bits (`n` must be between 1 and 31).
#inline
fn rotr32(x : UInt32, n : Int32) -> UInt32 {
  (x >> n) | (x << (32 - n))
}

///|
/// Applies one BLAKE3 G mixing function in place to four state words.
#inline
fn g_scalar(
  s : FixedArray[UInt32],
  a : Int32,
  b : Int32,
  c : Int32,
  d : Int32,
  x : UInt32,
  y : UInt32,
) -> Unit {
  s[a] = s[a] + s[b] + x
  s[d] = rotr32(s[d] ^ s[a], 16)
  s[c] = s[c] + s[d]
  s[b] = rotr32(s[b] ^ s[c], 12)
  s[a] = s[a] + s[b] + y
  s[d] = rotr32(s[d] ^ s[a], 8)
  s[c] = s[c] + s[d]
  s[b] = rotr32(s[b] ^ s[c], 7)
}

///|
/// Runs one BLAKE3 round (four column G calls then four diagonal G calls) using
/// message schedule indices `s0..s15` supplied as call-site constants.
#inline
fn round_scalar(
  s : FixedArray[UInt32],
  m : FixedArray[UInt32],
  s0 : Int32,
  s1 : Int32,
  s2 : Int32,
  s3 : Int32,
  s4 : Int32,
  s5 : Int32,
  s6 : Int32,
  s7 : Int32,
  s8 : Int32,
  s9 : Int32,
  s10 : Int32,
  s11 : Int32,
  s12 : Int32,
  s13 : Int32,
  s14 : Int32,
  s15 : Int32,
) -> Unit {
  g_scalar(s, 0, 4, 8, 12, m[s0], m[s1])
  g_scalar(s, 1, 5, 9, 13, m[s2], m[s3])
  g_scalar(s, 2, 6, 10, 14, m[s4], m[s5])
  g_scalar(s, 3, 7, 11, 15, m[s6], m[s7])
  g_scalar(s, 0, 5, 10, 15, m[s8], m[s9])
  g_scalar(s, 1, 6, 11, 12, m[s10], m[s11])
  g_scalar(s, 2, 7, 8, 13, m[s12], m[s13])
  g_scalar(s, 3, 4, 9, 14, m[s14], m[s15])
}

///|
/// Computes the seven-round BLAKE3 pre-feed-forward state into `state` (16 words).
///
/// `cv` supplies words 0..7, words 8..11 are `iv[0..4]`, and words 12..15 are the
/// low/high counter words, message byte length, and flags. Neither `cv` nor `m`
/// is modified. This mirrors upstream `portable.rs` `compress_pre`.
fn compress_pre_scalar(
  cv : FixedArray[UInt32],
  m : FixedArray[UInt32],
  block_len : UInt32,
  counter : UInt64,
  flags : UInt32,
  state : FixedArray[UInt32],
) -> Unit {
  for i in 0..<8 {
    state[i] = cv[i]
  }
  for i in 0..<4 {
    state[i + 8] = iv[i]
  }
  state[12] = counter.to_uint()
  state[13] = (counter >> 32).to_uint()
  state[14] = block_len
  state[15] = flags
  round_scalar(state, m, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15)
  round_scalar(state, m, 2, 6, 3, 10, 7, 0, 4, 13, 1, 11, 12, 5, 9, 14, 15, 8)
  round_scalar(state, m, 3, 4, 10, 12, 13, 2, 7, 14, 6, 5, 9, 0, 11, 15, 8, 1)
  round_scalar(state, m, 10, 7, 12, 9, 14, 3, 13, 15, 4, 0, 11, 2, 5, 8, 1, 6)
  round_scalar(state, m, 12, 13, 9, 11, 15, 10, 14, 8, 7, 2, 5, 3, 0, 1, 6, 4)
  round_scalar(state, m, 9, 14, 11, 5, 8, 12, 15, 1, 13, 3, 0, 10, 2, 6, 4, 7)
  round_scalar(state, m, 11, 15, 5, 0, 1, 9, 8, 6, 14, 10, 2, 12, 3, 4, 7, 13)
}

///|
/// Loads 16 little-endian 32-bit words from `data` starting at `byte_off` into `m`.
///
/// The caller must guarantee `byte_off >= 0` and `byte_off + 64 <= data.length()`.
fn words_from_view(
  data : BytesView,
  byte_off : Int32,
  m : FixedArray[UInt32],
) -> Unit {
  let b = data.data()
  let start = data.start_offset() + byte_off
  for i in 0..<16 {
    m[i] = b.unsafe_read_uint32_le(start + i * 4)
  }
}

///|
/// Loads 16 little-endian words from `buf` starting at `byte_off` into `m`.
///
/// The caller must guarantee `byte_off + 64 <= buf.length()`.
fn words_from_fixed_bytes(
  buf : FixedArray[Byte],
  byte_off : Int32,
  m : FixedArray[UInt32],
) -> Unit {
  let b : Bytes = buf.unsafe_reinterpret_as_bytes()
  for i in 0..<16 {
    m[i] = b.unsafe_read_uint32_le(byte_off + i * 4)
  }
}

///|
/// Builds 16 little-endian message words from the first `valid` bytes of `buf`,
/// padding every byte from `valid` through byte 63 with zero regardless of any
/// stale bytes later in `buf`. `valid` must satisfy `0 <= valid <= 64`.
fn words_from_partial_buf(
  buf : FixedArray[Byte],
  valid : Int32,
  m : FixedArray[UInt32],
) -> Unit {
  if valid == block_len_bytes {
    words_from_fixed_bytes(buf, 0, m)
    return
  }
  for i in 0..<16 {
    let base = i * 4
    let mut w = 0U
    for j in 0..<4 {
      if base + j < valid {
        w = w | (buf[base + j].to_uint() << (j * 8))
      }
    }
    m[i] = w
  }
}

///|
/// Writes eight 32-bit words as 32 little-endian bytes into `out` at `out_off`.
/// The caller must guarantee `out_off + 32 <= out.length()`.
fn words8_to_bytes32(
  words : FixedArray[UInt32],
  out : FixedArray[Byte],
  out_off : Int32,
) -> Unit {
  for i in 0..<8 {
    out.unsafe_write_uint32_le(out_off + i * 4, words[i])
  }
}

///|
/// Reads eight 32-bit words from 32 little-endian bytes of `buf` at `byte_off`.
/// The caller must guarantee `byte_off + 32 <= buf.length()`.
fn bytes32_to_words8(
  buf : FixedArray[Byte],
  byte_off : Int32,
  out : FixedArray[UInt32],
) -> Unit {
  let b : Bytes = buf.unsafe_reinterpret_as_bytes()
  for i in 0..<8 {
    out[i] = b.unsafe_read_uint32_le(byte_off + i * 4)
  }
}

///|
/// Copies `count` bytes from `data` starting at `src_off` into `dst` at `dst_off`.
/// The caller must guarantee both ranges lie inside their arrays.
fn copy_bytes_into(
  dst : FixedArray[Byte],
  dst_off : Int32,
  data : BytesView,
  src_off : Int32,
  count : Int32,
) -> Unit {
  for i in 0..<count {
    dst[dst_off + i] = data[src_off + i]
  }
}
