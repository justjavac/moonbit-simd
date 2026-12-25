///|
/// Rotates a 64-bit word left by `n` bits; callers pass `1 <= n <= 63`.
#inline
fn rotl64(x : UInt64, n : Int32) -> UInt64 {
  (x << n) | (x >> (64 - n))
}

///|
/// Permutes the 25 little-endian Keccak lanes `s[0..25]` in place with Keccak-f[1600] (24 rounds).
fn keccak_f_scalar(s : FixedArray[UInt64]) -> Unit {
  let mut a0 = s.unsafe_get(0)
  let mut a1 = s.unsafe_get(1)
  let mut a2 = s.unsafe_get(2)
  let mut a3 = s.unsafe_get(3)
  let mut a4 = s.unsafe_get(4)
  let mut a5 = s.unsafe_get(5)
  let mut a6 = s.unsafe_get(6)
  let mut a7 = s.unsafe_get(7)
  let mut a8 = s.unsafe_get(8)
  let mut a9 = s.unsafe_get(9)
  let mut a10 = s.unsafe_get(10)
  let mut a11 = s.unsafe_get(11)
  let mut a12 = s.unsafe_get(12)
  let mut a13 = s.unsafe_get(13)
  let mut a14 = s.unsafe_get(14)
  let mut a15 = s.unsafe_get(15)
  let mut a16 = s.unsafe_get(16)
  let mut a17 = s.unsafe_get(17)
  let mut a18 = s.unsafe_get(18)
  let mut a19 = s.unsafe_get(19)
  let mut a20 = s.unsafe_get(20)
  let mut a21 = s.unsafe_get(21)
  let mut a22 = s.unsafe_get(22)
  let mut a23 = s.unsafe_get(23)
  let mut a24 = s.unsafe_get(24)
  for r in 0..<24 {
    let c0 = a0 ^ a5 ^ a10 ^ a15 ^ a20
    let c1 = a1 ^ a6 ^ a11 ^ a16 ^ a21
    let c2 = a2 ^ a7 ^ a12 ^ a17 ^ a22
    let c3 = a3 ^ a8 ^ a13 ^ a18 ^ a23
    let c4 = a4 ^ a9 ^ a14 ^ a19 ^ a24
    let d0 = c4 ^ rotl64(c1, 1)
    let d1 = c0 ^ rotl64(c2, 1)
    let d2 = c1 ^ rotl64(c3, 1)
    let d3 = c2 ^ rotl64(c4, 1)
    let d4 = c3 ^ rotl64(c0, 1)
    let b0 = a0 ^ d0
    let b1 = rotl64(a6 ^ d1, 44)
    let b2 = rotl64(a12 ^ d2, 43)
    let b3 = rotl64(a18 ^ d3, 21)
    let b4 = rotl64(a24 ^ d4, 14)
    let b5 = rotl64(a3 ^ d3, 28)
    let b6 = rotl64(a9 ^ d4, 20)
    let b7 = rotl64(a10 ^ d0, 3)
    let b8 = rotl64(a16 ^ d1, 45)
    let b9 = rotl64(a22 ^ d2, 61)
    let b10 = rotl64(a1 ^ d1, 1)
    let b11 = rotl64(a7 ^ d2, 6)
    let b12 = rotl64(a13 ^ d3, 25)
    let b13 = rotl64(a19 ^ d4, 8)
    let b14 = rotl64(a20 ^ d0, 18)
    let b15 = rotl64(a4 ^ d4, 27)
    let b16 = rotl64(a5 ^ d0, 36)
    let b17 = rotl64(a11 ^ d1, 10)
    let b18 = rotl64(a17 ^ d2, 15)
    let b19 = rotl64(a23 ^ d3, 56)
    let b20 = rotl64(a2 ^ d2, 62)
    let b21 = rotl64(a8 ^ d3, 55)
    let b22 = rotl64(a14 ^ d4, 39)
    let b23 = rotl64(a15 ^ d0, 41)
    let b24 = rotl64(a21 ^ d1, 2)
    a0 = b0 ^ (b1.lnot() & b2) ^ keccak_rc.unsafe_get(r)
    a1 = b1 ^ (b2.lnot() & b3)
    a2 = b2 ^ (b3.lnot() & b4)
    a3 = b3 ^ (b4.lnot() & b0)
    a4 = b4 ^ (b0.lnot() & b1)
    a5 = b5 ^ (b6.lnot() & b7)
    a6 = b6 ^ (b7.lnot() & b8)
    a7 = b7 ^ (b8.lnot() & b9)
    a8 = b8 ^ (b9.lnot() & b5)
    a9 = b9 ^ (b5.lnot() & b6)
    a10 = b10 ^ (b11.lnot() & b12)
    a11 = b11 ^ (b12.lnot() & b13)
    a12 = b12 ^ (b13.lnot() & b14)
    a13 = b13 ^ (b14.lnot() & b10)
    a14 = b14 ^ (b10.lnot() & b11)
    a15 = b15 ^ (b16.lnot() & b17)
    a16 = b16 ^ (b17.lnot() & b18)
    a17 = b17 ^ (b18.lnot() & b19)
    a18 = b18 ^ (b19.lnot() & b15)
    a19 = b19 ^ (b15.lnot() & b16)
    a20 = b20 ^ (b21.lnot() & b22)
    a21 = b21 ^ (b22.lnot() & b23)
    a22 = b22 ^ (b23.lnot() & b24)
    a23 = b23 ^ (b24.lnot() & b20)
    a24 = b24 ^ (b20.lnot() & b21)
  }
  s.unsafe_set(0, a0)
  s.unsafe_set(1, a1)
  s.unsafe_set(2, a2)
  s.unsafe_set(3, a3)
  s.unsafe_set(4, a4)
  s.unsafe_set(5, a5)
  s.unsafe_set(6, a6)
  s.unsafe_set(7, a7)
  s.unsafe_set(8, a8)
  s.unsafe_set(9, a9)
  s.unsafe_set(10, a10)
  s.unsafe_set(11, a11)
  s.unsafe_set(12, a12)
  s.unsafe_set(13, a13)
  s.unsafe_set(14, a14)
  s.unsafe_set(15, a15)
  s.unsafe_set(16, a16)
  s.unsafe_set(17, a17)
  s.unsafe_set(18, a18)
  s.unsafe_set(19, a19)
  s.unsafe_set(20, a20)
  s.unsafe_set(21, a21)
  s.unsafe_set(22, a22)
  s.unsafe_set(23, a23)
  s.unsafe_set(24, a24)
}

///|
/// Reads a little-endian `u64` on `native` bytewise to avoid native C pointer
/// alignment UB (`Bytes` literals only guarantee 4-byte alignment while the
/// runtime `READ_UINT64` fast path dereferences `uint64_t*`, matching core
/// `crypto/sha3` `read_u64_le`). Caller proves `0 <= offset` and
/// `offset + 8 <= bytes.length()`.
#cfg(target="native")
#inline
fn read_u64_le(bytes : Bytes, offset : Int32) -> UInt64 {
  bytes.unsafe_get(offset).to_uint64() |
  (bytes.unsafe_get(offset + 1).to_uint64() << 8) |
  (bytes.unsafe_get(offset + 2).to_uint64() << 16) |
  (bytes.unsafe_get(offset + 3).to_uint64() << 24) |
  (bytes.unsafe_get(offset + 4).to_uint64() << 32) |
  (bytes.unsafe_get(offset + 5).to_uint64() << 40) |
  (bytes.unsafe_get(offset + 6).to_uint64() << 48) |
  (bytes.unsafe_get(offset + 7).to_uint64() << 56)
}

///|
/// Reads a little-endian `u64` on non-native targets via `unsafe_read_uint64_le`
/// (safe at any byte offset there). Caller proves `offset + 8 <= bytes.length()`.
#cfg(not(target="native"))
#inline
fn read_u64_le(bytes : Bytes, offset : Int32) -> UInt64 {
  bytes.unsafe_read_uint64_le(offset)
}

///|
/// XORs 17 little-endian rate words at backing-relative `off` into `s[0..17]`.
/// Callers prove `off >= 0 && off + RATE_BYTES <= src.length()` and `s.length() == 25`.
#inline
fn xor_rate_block(s : FixedArray[UInt64], src : Bytes, off : Int32) -> Unit {
  for j in 0..<17 {
    s.unsafe_set(j, s.unsafe_get(j) ^ read_u64_le(src, off + j * 8))
  }
}

///|
/// XORs `tail` (`0..135`) tail bytes from backing offset `off` of `src` into `s`,
/// then XORs domain byte `0x06` at byte `tail` and final bit `0x80` at rate byte 135.
/// Both pad bits use XOR, so `tail == 135` combines to `0x86` in byte 135 in one step.
fn xor_tail_and_pad(
  s : FixedArray[UInt64],
  src : Bytes,
  off : Int32,
  tail : Int32,
) -> Unit {
  let full_w = tail >> 3
  for k in 0..<full_w {
    // SAFETY: `k < full_w <= 16 < 25` and `off + k*8 + 8 <= off + tail <= src.length()`.
    s.unsafe_set(k, s.unsafe_get(k) ^ read_u64_le(src, off + k * 8))
  }
  let rem = tail & 7
  let base_lane = tail >> 3
  let boff = off + full_w * 8
  let mut word = 0UL
  for j in 0..<rem {
    // SAFETY: `boff + j < off + full_w*8 + rem == off + tail <= src.length()`.
    word = word | (src.unsafe_get(boff + j).to_uint64() << (j * 8))
  }
  // SAFETY: `0 <= tail < 136` implies `base_lane` is in `0..16 < 25`.
  s.unsafe_set(
    base_lane,
    s.unsafe_get(base_lane) ^ word ^ (0x06UL << (rem * 8)),
  )
  s.unsafe_set(16, s.unsafe_get(16) ^ 0x8000000000000000UL)
}

///|
/// Serializes rate lanes `s[0..4]` little-endian into a fresh 32-byte `Bytes`.
fn squeeze32(s : FixedArray[UInt64]) -> Bytes {
  let out = FixedArray::make(32, b'\x00')
  for j in 0..<4 {
    out.unsafe_write_uint64_le(j * 8, s.unsafe_get(j))
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Hashes one view using caller-provided 25-word scratch `st` (fully overwritten).
fn hash_with_scratch(st : FixedArray[UInt64], input : BytesView) -> Bytes {
  for i in 0..<25 {
    st.unsafe_set(i, 0UL)
  }
  let src = input.data()
  let mut p = input.start_offset()
  let end = p + input.length()
  while end - p >= RATE_BYTES {
    // SAFETY: `end <= src.length()` and `end - p >= 136` gives `p + 136 <= src.length()`.
    xor_rate_block(st, src, p)
    keccak_f_scalar(st)
    p += RATE_BYTES
  }
  xor_tail_and_pad(st, src, p, end - p)
  keccak_f_scalar(st)
  squeeze32(st)
}

///|
/// Fills `out[0..inputs.length()]` with scalar SHA3-256 digests reusing one scratch array.
fn hash_many_scalar_fill(inputs : Array[BytesView], out : Array[Bytes]) -> Unit {
  let st = FixedArray::make(25, 0UL)
  for i in 0..<inputs.length() {
    out[i] = hash_with_scratch(st, inputs[i])
  }
}
