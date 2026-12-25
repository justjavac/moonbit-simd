///|
/// Reads one big-endian `UInt32` from `buf` at byte offset `off`.
///
/// Caller guarantees `0 <= off` and `off + 4 <= buf.length()`; callers below pass
/// constant or loop-bounded offsets inside fixed 64/128-byte buffers.
#inline
fn read_be_u32(buf : FixedArray[Byte], off : Int32) -> UInt32 {
  (buf.unsafe_get(off).to_uint() << 24) |
  (buf.unsafe_get(off + 1).to_uint() << 16) |
  (buf.unsafe_get(off + 2).to_uint() << 8) |
  buf.unsafe_get(off + 3).to_uint()
}

///|
/// Rotates a `UInt32` right by `n` bits (`1 <= n <= 31`).
#inline
fn rotr32(x : UInt32, n : Int32) -> UInt32 {
  (x >> n) | (x << (32 - n))
}

///|
/// SHA-256 small sigma 0 (`rotr 7 ^ rotr 18 ^ shr 3`).
#inline
fn ssig0(x : UInt32) -> UInt32 {
  rotr32(x, 7) ^ rotr32(x, 18) ^ (x >> 3)
}

///|
/// SHA-256 small sigma 1 (`rotr 17 ^ rotr 19 ^ shr 10`).
#inline
fn ssig1(x : UInt32) -> UInt32 {
  rotr32(x, 17) ^ rotr32(x, 19) ^ (x >> 10)
}

///|
/// SHA-256 big sigma 0 (`rotr 2 ^ rotr 13 ^ rotr 22`).
#inline
fn bsig0(x : UInt32) -> UInt32 {
  rotr32(x, 2) ^ rotr32(x, 13) ^ rotr32(x, 22)
}

///|
/// SHA-256 big sigma 1 (`rotr 6 ^ rotr 11 ^ rotr 25`).
#inline
fn bsig1(x : UInt32) -> UInt32 {
  rotr32(x, 6) ^ rotr32(x, 11) ^ rotr32(x, 25)
}

///|
/// Compresses one 64-byte SHA-256 block from chaining state `base` into `out`.
///
/// `base` and `out` must have length `>= 8` and `w` length `>= 64`. `s0..s7` are
/// copied from `base` into locals before any `out` write, so `out` may alias
/// `base` (in-place chaining update). `w` must not alias `base` or `out`.
/// Only `w[16..64]` and `out[0..8]` are written: `w[0..16]` and `w` slots `8..16`
/// outside that range stay untouched (`w[8..16]` padding survives when `w` is
/// reused for a 32-byte block template). No heap allocations occur inside.
fn sha256_compress_block_s(
  base : FixedArray[UInt32],
  w : FixedArray[UInt32],
  out : FixedArray[UInt32],
) -> Unit {
  let s0 = base.unsafe_get(0)
  let s1 = base.unsafe_get(1)
  let s2 = base.unsafe_get(2)
  let s3 = base.unsafe_get(3)
  let s4 = base.unsafe_get(4)
  let s5 = base.unsafe_get(5)
  let s6 = base.unsafe_get(6)
  let s7 = base.unsafe_get(7)
  for t in 16..<64 {
    // SAFETY: `t` in `16..<64`; all offsets `t`, `t-2`, `t-7`, `t-15`, `t-16` are in `0..<64` and `w.length() == 64`.
    w.unsafe_set(
      t,
      ssig1(w.unsafe_get(t - 2)) +
      w.unsafe_get(t - 7) +
      ssig0(w.unsafe_get(t - 15)) +
      w.unsafe_get(t - 16),
    )
  }
  let mut a = s0
  let mut b = s1
  let mut c = s2
  let mut d = s3
  let mut e = s4
  let mut f = s5
  let mut g = s6
  let mut h = s7
  for t in 0..<64 {
    // SAFETY: `t` in `0..<64`, `w.length() == 64`, and `sha256_k.length() == 64`.
    let wt = w.unsafe_get(t)
    let kt = sha256_k.unsafe_get(t)
    let t1 = h + bsig1(e) + ((e & f) ^ (e.lnot() & g)) + kt + wt
    let t2 = bsig0(a) + ((a & b) ^ (a & c) ^ (b & c))
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
  }
  out.unsafe_set(0, s0 + a)
  out.unsafe_set(1, s1 + b)
  out.unsafe_set(2, s2 + c)
  out.unsafe_set(3, s3 + d)
  out.unsafe_set(4, s4 + e)
  out.unsafe_set(5, s5 + f)
  out.unsafe_set(6, s6 + g)
  out.unsafe_set(7, s7 + h)
}

///|
/// Copies the first 8 words of `src` to `dst` (both length `>= 8`, non-aliasing here).
#inline
fn copy8_u32(src : FixedArray[UInt32], dst : FixedArray[UInt32]) -> Unit {
  dst.unsafe_set(0, src.unsafe_get(0))
  dst.unsafe_set(1, src.unsafe_get(1))
  dst.unsafe_set(2, src.unsafe_get(2))
  dst.unsafe_set(3, src.unsafe_get(3))
  dst.unsafe_set(4, src.unsafe_get(4))
  dst.unsafe_set(5, src.unsafe_get(5))
  dst.unsafe_set(6, src.unsafe_get(6))
  dst.unsafe_set(7, src.unsafe_get(7))
}

///|
/// Reads one big-endian `UInt32` word from `data` at `off` with 4-byte alignment guard.
///
/// Caller proves `0 <= off` and `off + 4 <= data.length()`. Aligned offsets use
/// `Bytes::unsafe_read_uint32_be`; unaligned offsets assemble from four byte loads
/// to avoid C pointer alignment UB on native targets.
#inline
fn read_u32_be_aligned(data : Bytes, off : Int32) -> UInt32 {
  if (off & 3) == 0 {
    data.unsafe_read_uint32_be(off)
  } else {
    (data.unsafe_get(off).to_uint() << 24) |
    (data.unsafe_get(off + 1).to_uint() << 16) |
    (data.unsafe_get(off + 2).to_uint() << 8) |
    data.unsafe_get(off + 3).to_uint()
  }
}

///|
/// Computes the SHA-256 digest of `data` into `out[0..32]` (caller passes `out.length() >= 32`).
///
/// Used once per derivation when `password.length() > 64` for the HMAC key
/// prehash, and directly by whitebox tests against Python `hashlib.sha256`.
/// Supports unaligned `BytesView` offsets and allocates only fixed local scratch.
fn sha256_sum_into(data : BytesView, out : FixedArray[Byte]) -> Unit {
  let state = FixedArray::make(8, 0U)
  for i in 0..<8 {
    state.unsafe_set(i, sha256_iv.unsafe_get(i))
  }
  let w = FixedArray::make(64, 0U)
  let n = data.length()
  let nfull = n / 64
  let backing = data.data()
  let start = data.start_offset()
  for b in 0..<nfull {
    let off = start + b * 64
    // SAFETY: `b < nfull = n / 64` so `off + 60 + 4 <= start + n <= backing.length()`; `w` has 64 slots.
    for t in 0..<16 {
      w.unsafe_set(t, read_u32_be_aligned(backing, off + t * 4))
    }
    sha256_compress_block_s(state, w, state)
  }
  let rem = n - nfull * 64
  let tail = FixedArray::make(128, b'\x00')
  if rem > 0 {
    tail.blit_from_bytes(0, backing, start + nfull * 64, rem)
  }
  tail.unsafe_set(rem, b'\x80')
  let tail_blocks = if rem < 56 { 1 } else { 2 }
  let bit_len = n.to_uint64() * 8UL
  let len_off = (tail_blocks - 1) * 64 + 56
  tail.unsafe_write_uint32_be(len_off, (bit_len >> 32).to_uint())
  tail.unsafe_write_uint32_be(len_off + 4, bit_len.to_uint())
  for tb in 0..<tail_blocks {
    let base = tb * 64
    for t in 0..<16 {
      w.unsafe_set(t, read_be_u32(tail, base + t * 4))
    }
    sha256_compress_block_s(state, w, state)
  }
  for j in 0..<8 {
    out.unsafe_write_uint32_be(j * 4, state.unsafe_get(j))
  }
}

///|
/// Precomputed HMAC-SHA256 inner/outer chaining states after absorbing `ipad`/`opad`.
///
/// Private per-derivation value; `inner_base` and `outer_base` are freshly
/// allocated 8-word arrays never shared with any caller or other `key` call.
priv struct HmacBase {
  inner_base : FixedArray[UInt32]
  outer_base : FixedArray[UInt32]
  u1_nblocks : Int32
  total_inner_bits : UInt64
}

///|
/// Prehashes `password` if longer than 64 bytes and absorbs HMAC `ipad`/`opad` once.
///
/// After `inner_base` (64 bytes already absorbed), `U_1` inner message is
/// `salt || BE32(i)` of `salt_len + 4` bytes: total SHA-256 input length is
/// `salt_len + 68` bytes (`(salt_len + 68) * 8` bits) and padding needs
/// `((salt_len + 4) + 9 + 63) / 64 = (salt_len + 76) / 64` 64-byte blocks.
/// `salt_len` is only used in `Int64` arithmetic here to avoid overflow.
fn make_hmac_base(password : BytesView, salt_len : Int32) -> HmacBase {
  let key_block = FixedArray::make(64, b'\x00')
  if password.length() > 64 {
    sha256_sum_into(password, key_block)
  } else {
    let plen = password.length()
    if plen > 0 {
      key_block.blit_from_bytes(
        0,
        password.data(),
        password.start_offset(),
        plen,
      )
    }
  }
  let ipad = FixedArray::make(64, b'\x00')
  let opad = FixedArray::make(64, b'\x00')
  for i in 0..<64 {
    let kb = key_block.unsafe_get(i)
    ipad.unsafe_set(i, kb ^ b'\x36')
    opad.unsafe_set(i, kb ^ b'\x5c')
  }
  let w = FixedArray::make(64, 0U)
  let inner_base = FixedArray::make(8, 0U)
  let outer_base = FixedArray::make(8, 0U)
  for i in 0..<8 {
    inner_base.unsafe_set(i, sha256_iv.unsafe_get(i))
    outer_base.unsafe_set(i, sha256_iv.unsafe_get(i))
  }
  for t in 0..<16 {
    w.unsafe_set(t, read_be_u32(ipad, t * 4))
  }
  sha256_compress_block_s(inner_base, w, inner_base)
  for t in 0..<16 {
    w.unsafe_set(t, read_be_u32(opad, t * 4))
  }
  sha256_compress_block_s(outer_base, w, outer_base)
  key_block.fill(b'\x00')
  ipad.fill(b'\x00')
  opad.fill(b'\x00')
  let sl64 = salt_len.to_int64()
  let u1_nblocks = ((sl64 + 76L) / 64L).to_int()
  let total_inner_bits = (sl64 + 68L).reinterpret_as_uint64() * 8UL
  { inner_base, outer_base, u1_nblocks, total_inner_bits, }
}

///|
/// Fills one 64-byte padded `U_1` inner-message block at `buf[dst_off..dst_off+64]`.
///
/// The stream being hashed after `inner_base` is `salt || BE32(block_num)`:
/// bytes `[0, salt_len)` are salt, `[salt_len, salt_len + 4)` are the big-endian
/// block index, byte `salt_len + 4` is `0x80`, zeros follow, and the final 8
/// bytes of the final block (`is_last`) hold `total_bits` big-endian.
/// Caller guarantees `dst_off + 64 <= buf.length()`, `salt.length() == salt_len`,
/// and `stream_off` is a multiple of 64 (`block_index * 64`) of a valid block.
fn fill_u1_block(
  buf : FixedArray[Byte],
  dst_off : Int32,
  stream_off : Int32,
  salt : BytesView,
  salt_len : Int32,
  block_num : UInt32,
  total_bits : UInt64,
  is_last : Bool,
) -> Unit {
  for j in 0..<64 {
    buf.unsafe_set(dst_off + j, b'\x00')
  }
  let lo = if stream_off > 0 { stream_off } else { 0 }
  let hi = if stream_off + 64 < salt_len { stream_off + 64 } else { salt_len }
  if hi > lo {
    buf.blit_from_bytes(
      dst_off + lo - stream_off,
      salt.data(),
      salt.start_offset() + lo,
      hi - lo,
    )
  }
  let lo2 = if salt_len > stream_off { salt_len } else { stream_off }
  let hi2 = if salt_len + 4 < stream_off + 64 {
    salt_len + 4
  } else {
    stream_off + 64
  }
  for p in lo2..<hi2 {
    let shift = (salt_len + 3 - p) * 8
    let b = ((block_num >> shift) & 0xFFU).to_byte()
    buf.unsafe_set(dst_off + p - stream_off, b)
  }
  let pad_pos = salt_len + 4
  if pad_pos >= stream_off && pad_pos < stream_off + 64 {
    buf.unsafe_set(dst_off + pad_pos - stream_off, b'\x80')
  }
  if is_last {
    buf.unsafe_write_uint32_be(dst_off + 56, (total_bits >> 32).to_uint())
    buf.unsafe_write_uint32_be(dst_off + 60, total_bits.to_uint())
  }
}

///|
/// Writes `take` (`1..32`) bytes of the big-endian words `words[0..8]` into `out` at `out_off`.
///
/// Caller guarantees `out_off + take <= out.length()` and `words.length() >= 8`.
fn write_words_be_partial(
  out : FixedArray[Byte],
  out_off : Int32,
  take : Int32,
  words : FixedArray[UInt32],
) -> Unit {
  let full_words = take / 4
  for j in 0..<full_words {
    out.unsafe_write_uint32_be(out_off + j * 4, words.unsafe_get(j))
  }
  let rem = take % 4
  if rem > 0 {
    // SAFETY: `rem > 0` and `take <= 32` imply `full_words <= 7`, so index is in `0..<8`.
    let last_w = words.unsafe_get(full_words)
    let base = out_off + full_words * 4
    out.unsafe_set(base, (last_w >> 24).to_byte())
    if rem > 1 {
      out.unsafe_set(base + 1, (last_w >> 16).to_byte())
    }
    if rem > 2 {
      out.unsafe_set(base + 2, (last_w >> 8).to_byte())
    }
  }
}

///|
/// Derives `count_blocks` PBKDF2 blocks starting at 0-based block index `first_block`.
///
/// Writes block `idx` (1-based BE32 index `idx + 1`) into `out[idx * 32 ..]`
/// truncated to `min(32, key_len - idx * 32)` bytes. Used both for full scalar
/// derivations and for `nblocks % 4` scalar tail blocks after the 4-lane SIMD
/// groups. Allocates scratch once per call; zero heap allocations in block and
/// `iter` loops (`w[8..16]` fixed padding is set once per block and preserved by
/// `sha256_compress_block_s` across all `U_{k>=2}` iterations).
fn derive_range_scalar(
  base : HmacBase,
  salt : BytesView,
  iter : Int32,
  first_block : Int32,
  count_blocks : Int32,
  out : FixedArray[Byte],
  key_len : Int32,
) -> Unit {
  let w = FixedArray::make(64, 0U)
  let d = FixedArray::make(8, 0U)
  let u = FixedArray::make(8, 0U)
  let blk = FixedArray::make(64, b'\x00')
  let salt_len = salt.length()
  for idx in first_block..<(first_block + count_blocks) {
    let out_off = idx * 32
    let rem = key_len - out_off
    let take = if rem < 32 { rem } else { 32 }
    let block_num = (idx + 1).reinterpret_as_uint()
    fill_u1_block(
      blk,
      0,
      0,
      salt,
      salt_len,
      block_num,
      base.total_inner_bits,
      base.u1_nblocks == 1,
    )
    for t in 0..<16 {
      w.unsafe_set(t, read_be_u32(blk, t * 4))
    }
    sha256_compress_block_s(base.inner_base, w, d)
    for b in 1..<base.u1_nblocks {
      fill_u1_block(
        blk,
        0,
        b * 64,
        salt,
        salt_len,
        block_num,
        base.total_inner_bits,
        b == base.u1_nblocks - 1,
      )
      for t in 0..<16 {
        w.unsafe_set(t, read_be_u32(blk, t * 4))
      }
      sha256_compress_block_s(d, w, d)
    }
    copy8_u32(d, w)
    w.unsafe_set(8, 0x80000000U)
    for t in 9..<15 {
      w.unsafe_set(t, 0U)
    }
    w.unsafe_set(15, 0x300U)
    sha256_compress_block_s(base.outer_base, w, u)
    let mut t0 = u.unsafe_get(0)
    let mut t1 = u.unsafe_get(1)
    let mut t2 = u.unsafe_get(2)
    let mut t3 = u.unsafe_get(3)
    let mut t4 = u.unsafe_get(4)
    let mut t5 = u.unsafe_get(5)
    let mut t6 = u.unsafe_get(6)
    let mut t7 = u.unsafe_get(7)
    for _ in 1..<iter {
      copy8_u32(u, w)
      sha256_compress_block_s(base.inner_base, w, d)
      copy8_u32(d, w)
      sha256_compress_block_s(base.outer_base, w, u)
      t0 = t0 ^ u.unsafe_get(0)
      t1 = t1 ^ u.unsafe_get(1)
      t2 = t2 ^ u.unsafe_get(2)
      t3 = t3 ^ u.unsafe_get(3)
      t4 = t4 ^ u.unsafe_get(4)
      t5 = t5 ^ u.unsafe_get(5)
      t6 = t6 ^ u.unsafe_get(6)
      t7 = t7 ^ u.unsafe_get(7)
    }
    u.unsafe_set(0, t0)
    u.unsafe_set(1, t1)
    u.unsafe_set(2, t2)
    u.unsafe_set(3, t3)
    u.unsafe_set(4, t4)
    u.unsafe_set(5, t5)
    u.unsafe_set(6, t6)
    u.unsafe_set(7, t7)
    write_words_be_partial(out, out_off, take, u)
  }
}
