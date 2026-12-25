///|
/// Rotates 32-bit word `x` left by `n` bits (`n` in `1..=31` at all call sites).
#inline
fn rotl32(x : UInt32, n : Int32) -> UInt32 {
  (x << n) | (x >> (32 - n))
}

///|
/// SHA-1 choice function `Ch(b, c, d) = (b & c) ^ (!b & d)` in the equivalent
/// `d ^ (b & (c ^ d))` form (FIPS 180-4 `Ch`, RustCrypto `soft.rs` `bool3ary_202`).
#inline
fn ch(b : UInt32, c : UInt32, d : UInt32) -> UInt32 {
  d ^ (b & (c ^ d))
}

///|
/// SHA-1 majority function `Maj(b, c, d) = (b & c) ^ (b & d) ^ (c & d)` written
/// as `(b & c) | (d & (b | c))` (FIPS 180-4 `Maj`, RustCrypto `soft.rs` `bool3ary_232`).
#inline
fn maj(b : UInt32, c : UInt32, d : UInt32) -> UInt32 {
  (b & c) | (d & (b | c))
}

///|
/// SHA-1 parity function `b ^ c ^ d` used in rounds `20..<40` and `60..<80`.
#inline
fn parity(b : UInt32, c : UInt32, d : UInt32) -> UInt32 {
  b ^ c ^ d
}

///|
/// Builds the 80-word SHA-1 message schedule into `w` for the 64-byte block at
/// `data[offset..offset+64]` using big-endian word loads and `W[t] = ROTL1(W[t-3]
/// ^ W[t-8] ^ W[t-14] ^ W[t-16])` for `t` in `16..<80`.
///
/// Caller guarantees `w.length() == 80`, `offset >= 0`, and
/// `offset + 64 <= data.length()`, so every `unsafe_set`/`unsafe_get` index is in
/// `0..<80` (`t - 16 >= 0` for `t >= 16`) and every 4-byte load is inside `data`.
fn fill_schedule_scalar(
  w : FixedArray[UInt32],
  data : Bytes,
  offset : Int32,
) -> Unit {
  for t in 0..<16 {
    w.unsafe_set(t, data.unsafe_read_uint32_be(offset + t * 4))
  }
  for t in 16..<80 {
    let v = w.unsafe_get(t - 3) ^
      w.unsafe_get(t - 8) ^
      w.unsafe_get(t - 14) ^
      w.unsafe_get(t - 16)
    w.unsafe_set(t, rotl32(v, 1))
  }
}

///|
/// Executes the 80 SHA-1 rounds over the precomputed schedule `w[0..<80]` on
/// chaining words `h[0..<5]` and writes the feed-forward state back into `h`.
///
/// `UInt32` addition wraps modulo `2^32` by language semantics. Caller
/// guarantees `h.length() == 5` and `w.length() == 80`, so all constant and
/// loop-bounded indices below are inside both arrays (`60 + 19 = 79 < 80`).
/// Performs no allocation and mutates no state other than `h`.
fn rounds80_scalar(h : FixedArray[UInt32], w : FixedArray[UInt32]) -> Unit {
  let h0 = h.unsafe_get(0)
  let h1 = h.unsafe_get(1)
  let h2 = h.unsafe_get(2)
  let h3 = h.unsafe_get(3)
  let h4 = h.unsafe_get(4)
  let mut a = h0
  let mut b = h1
  let mut c = h2
  let mut d = h3
  let mut e = h4
  for i in 0..<20 {
    let t = rotl32(a, 5) + ch(b, c, d) + e + w.unsafe_get(i) + K0
    e = d
    d = c
    c = rotl32(b, 30)
    b = a
    a = t
  }
  for i in 20..<40 {
    let t = rotl32(a, 5) + parity(b, c, d) + e + w.unsafe_get(i) + K1
    e = d
    d = c
    c = rotl32(b, 30)
    b = a
    a = t
  }
  for i in 40..<60 {
    let t = rotl32(a, 5) + maj(b, c, d) + e + w.unsafe_get(i) + K2
    e = d
    d = c
    c = rotl32(b, 30)
    b = a
    a = t
  }
  for i in 60..<80 {
    let t = rotl32(a, 5) + parity(b, c, d) + e + w.unsafe_get(i) + K3
    e = d
    d = c
    c = rotl32(b, 30)
    b = a
    a = t
  }
  h.unsafe_set(0, h0 + a)
  h.unsafe_set(1, h1 + b)
  h.unsafe_set(2, h2 + c)
  h.unsafe_set(3, h3 + d)
  h.unsafe_set(4, h4 + e)
}

///|
/// Compresses `nblocks` contiguous 64-byte blocks of `data` starting at absolute
/// byte offset `start` into 5-word chaining state `state` using the scalar
/// schedule and scalar `UInt32` rounds on every backend.
///
/// Caller guarantees `state.length() == 5`, `start >= 0`, `nblocks >= 0`, and
/// `start + nblocks * block_len_bytes <= data.length()`. Allocates one 80-word
/// schedule `FixedArray[UInt32]` before the block loop and reuses it for every
/// block (zero heap allocations inside the block loop). `data` is never mutated.
fn compress_scalar_blocks(
  state : FixedArray[UInt32],
  data : Bytes,
  start : Int32,
  nblocks : Int32,
) -> Unit {
  let w = FixedArray::make(80, 0U)
  for b in 0..<nblocks {
    fill_schedule_scalar(w, data, start + b * block_len_bytes)
    rounds80_scalar(state, w)
  }
}
