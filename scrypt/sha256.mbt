///|
/// Reusable incremental SHA-256 state and fixed workspace buffers.
///
/// Invariant: `used` is always in `0..64`, only `buf[0..used]` holds unconsumed
/// message bytes, `buf_bytes` aliases `buf` (zero-copy `Bytes` view used for
/// compression), and `total` counts every message byte fed since `reset` plus
/// `initial_total` (used to set the FIPS 180-4 64-bit bit-length field on padding).
priv struct Sha256Stream {
  h : FixedArray[UInt32]
  w : FixedArray[UInt32]
  buf : FixedArray[Byte]
  buf_bytes : Bytes
  mut used : Int32
  mut total : UInt64
}

///|
/// Allocates a fresh zeroed `Sha256Stream` (8 state words, 64 schedule words,
/// 64-byte pending block buffer). No bytes of caller input are read here.
fn sha256_stream_new() -> Sha256Stream {
  let buf = FixedArray::make(64, b'\x00')
  let buf_bytes = buf.unsafe_reinterpret_as_bytes()
  {
    h: FixedArray::make(8, 0U),
    w: FixedArray::make(64, 0U),
    buf,
    buf_bytes,
    used: 0,
    total: 0UL,
  }
}

///|
/// Compresses one 64-byte block `block[off..off+64]` into chaining state `state`
/// using caller-owned 64-word schedule scratch `w` (`w.length() >= 64`).
///
/// Preconditions: `state.length() >= 8`, `w.length() >= 64`, `off >= 0`, and
/// `off + 64 <= block.length()`. Performs zero heap allocations.
fn sha256_compress(
  state : FixedArray[UInt32],
  w : FixedArray[UInt32],
  block : Bytes,
  off : Int32,
) -> Unit {
  for i in 0..<16 {
    w.unsafe_set(i, block.unsafe_read_uint32_be(off + i * 4))
  }
  for i in 16..<64 {
    let x15 = w.unsafe_get(i - 15)
    let x2 = w.unsafe_get(i - 2)
    let s0 = rotr32(x15, 7) ^ rotr32(x15, 18) ^ (x15 >> 3)
    let s1 = rotr32(x2, 17) ^ rotr32(x2, 19) ^ (x2 >> 10)
    w.unsafe_set(i, s1 + w.unsafe_get(i - 7) + s0 + w.unsafe_get(i - 16))
  }
  let mut a = state.unsafe_get(0)
  let mut b = state.unsafe_get(1)
  let mut c = state.unsafe_get(2)
  let mut d = state.unsafe_get(3)
  let mut e = state.unsafe_get(4)
  let mut f = state.unsafe_get(5)
  let mut g = state.unsafe_get(6)
  let mut h = state.unsafe_get(7)
  for i in 0..<64 {
    let s1 = rotr32(e, 6) ^ rotr32(e, 11) ^ rotr32(e, 25)
    let ch = (e & f) ^ (e.lnot() & g)
    let t1 = h + s1 + ch + sha256_k_words.unsafe_get(i) + w.unsafe_get(i)
    let s0 = rotr32(a, 2) ^ rotr32(a, 13) ^ rotr32(a, 22)
    let maj = (a & b) ^ (a & c) ^ (b & c)
    let t2 = s0 + maj
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
  }
  state.unsafe_set(0, state.unsafe_get(0) + a)
  state.unsafe_set(1, state.unsafe_get(1) + b)
  state.unsafe_set(2, state.unsafe_get(2) + c)
  state.unsafe_set(3, state.unsafe_get(3) + d)
  state.unsafe_set(4, state.unsafe_get(4) + e)
  state.unsafe_set(5, state.unsafe_get(5) + f)
  state.unsafe_set(6, state.unsafe_get(6) + g)
  state.unsafe_set(7, state.unsafe_get(7) + h)
}

///|
/// Resets `st` to chaining words `init_h` (8 words) with empty pending buffer and
/// logical byte counter `initial_total` (`0UL` for plain SHA-256, `64UL` when the
/// 64-byte HMAC pad block was already compressed into `init_h`).
fn sha256_stream_reset(
  st : Sha256Stream,
  init_h : FixedArray[UInt32],
  initial_total : UInt64,
) -> Unit {
  for i in 0..<8 {
    st.h.unsafe_set(i, init_h.unsafe_get(i))
  }
  st.used = 0
  st.total = initial_total
}

///|
/// Absorbs `src[off..off+len]` into `st`, compressing full 64-byte blocks directly
/// from `src` and buffering only `< 64` tail bytes in `st.buf`.
///
/// Preconditions: `len >= 0`, `off >= 0`, `off + len <= src.length()`.
/// Performs zero heap allocations.
fn sha256_stream_write(
  st : Sha256Stream,
  src : Bytes,
  off : Int32,
  len : Int32,
) -> Unit {
  if len == 0 {
    return
  }
  st.total = st.total + len.to_uint64()
  let mut u = st.used
  let mut i = 0
  if u > 0 {
    let need = 64 - u
    if len < need {
      st.buf.blit_from_bytes(u, src, off, len)
      st.used = u + len
      return
    }
    st.buf.blit_from_bytes(u, src, off, need)
    sha256_compress(st.h, st.w, st.buf_bytes, 0)
    u = 0
    i = need
  }
  while i + 64 <= len {
    sha256_compress(st.h, st.w, src, off + i)
    i += 64
  }
  if i < len {
    st.buf.blit_from_bytes(0, src, off + i, len - i)
    u = len - i
  } else {
    u = 0
  }
  st.used = u
}

///|
/// Applies FIPS 180-4 padding (with bit length `st.total * 8`, since `st.total`
/// already counts all bytes written to `st` including un-compressed pending bytes)
/// and writes the 32-byte big-endian digest into `out[0..32]` (`out.length() >= 32`).
///
/// Padding uses `st.total` (total logical bytes since `reset`) while `st.used`
/// holds only un-compressed bytes; the two agree because every full 64-byte block
/// was compressed and `st.total` advanced by the exact number of bytes fed.
fn sha256_stream_finish(st : Sha256Stream, out : FixedArray[Byte]) -> Unit {
  let bit_len = st.total * 8UL
  st.buf.unsafe_set(st.used, b'\x80')
  let mut u = st.used + 1
  if u > 56 {
    for i in u..<64 {
      st.buf.unsafe_set(i, b'\x00')
    }
    sha256_compress(st.h, st.w, st.buf_bytes, 0)
    u = 0
  }
  for i in u..<56 {
    st.buf.unsafe_set(i, b'\x00')
  }
  st.buf.unsafe_write_uint64_be(56, bit_len)
  sha256_compress(st.h, st.w, st.buf_bytes, 0)
  for i in 0..<8 {
    out.unsafe_write_uint32_be(i * 4, st.h.unsafe_get(i))
  }
  st.used = 0
}

///|
/// Precomputed HMAC-SHA256 inner/outer chaining states (after compressing `ipad`
/// and `opad` blocks) plus fixed 32-byte and 4-byte scratch buffers.
///
/// `u_bytes` aliases `u_buf` and `ctr_bytes` aliases `ctr_buf` (zero-copy views
/// read by `sha256_stream_write` immediately after the matching buffer writes).
priv struct HmacPads {
  inner_h : FixedArray[UInt32]
  outer_h : FixedArray[UInt32]
  u_buf : FixedArray[Byte]
  u_bytes : Bytes
  t_buf : FixedArray[Byte]
  next_u : FixedArray[Byte]
  ctr_buf : FixedArray[Byte]
  ctr_bytes : Bytes
}

///|
/// Builds precomputed HMAC-SHA256 inner/outer states for HMAC key `password`.
///
/// Per RFC 2104, keys longer than 64 bytes are first hashed with SHA-256; shorter
/// keys are zero-padded on the right to 64 bytes. `password` is borrowed read-only
/// and never retained in the returned struct. Allocations happen only here.
fn hmac_pads_new(password : BytesView) -> HmacPads {
  let key_block = FixedArray::make(64, b'\x00')
  let pw_len = password.length()
  if pw_len > 64 {
    let tmp_st = sha256_stream_new()
    sha256_stream_reset(tmp_st, sha256_iv_words, 0UL)
    sha256_stream_write(
      tmp_st,
      password.data(),
      password.start_offset(),
      pw_len,
    )
    let digest_buf = FixedArray::make(32, b'\x00')
    sha256_stream_finish(tmp_st, digest_buf)
    key_block.blit_from_bytes(
      0,
      digest_buf.unsafe_reinterpret_as_bytes(),
      0,
      32,
    )
  } else if pw_len > 0 {
    key_block.blit_from_bytes(
      0,
      password.data(),
      password.start_offset(),
      pw_len,
    )
  }
  let ipad = FixedArray::make(64, b'\x00')
  let opad = FixedArray::make(64, b'\x00')
  for i in 0..<64 {
    let b = key_block.unsafe_get(i).to_int()
    ipad.unsafe_set(i, (b ^ 0x36).to_byte())
    opad.unsafe_set(i, (b ^ 0x5c).to_byte())
  }
  let inner_h = FixedArray::make(8, 0U)
  let outer_h = FixedArray::make(8, 0U)
  for i in 0..<8 {
    inner_h.unsafe_set(i, sha256_iv_words.unsafe_get(i))
    outer_h.unsafe_set(i, sha256_iv_words.unsafe_get(i))
  }
  let w_tmp = FixedArray::make(64, 0U)
  sha256_compress(inner_h, w_tmp, ipad.unsafe_reinterpret_as_bytes(), 0)
  sha256_compress(outer_h, w_tmp, opad.unsafe_reinterpret_as_bytes(), 0)
  let u_buf = FixedArray::make(32, b'\x00')
  let ctr_buf = FixedArray::make(4, b'\x00')
  {
    inner_h,
    outer_h,
    u_buf,
    u_bytes: u_buf.unsafe_reinterpret_as_bytes(),
    t_buf: FixedArray::make(32, b'\x00'),
    next_u: FixedArray::make(32, b'\x00'),
    ctr_buf,
    ctr_bytes: ctr_buf.unsafe_reinterpret_as_bytes(),
  }
}

///|
/// Computes `HMAC-SHA256(key, m1[0..l1] ++ m2[0..l2])` into `out[0..32]` using
/// precomputed pad states `pads` and reusable stream `st`.
///
/// Supports two non-contiguous message slices so PBKDF2 hashes `salt || BE32(i)`
/// without materializing a concatenated buffer. Preconditions: `l1 >= 0`, `l2 >= 0`,
/// `o1 + l1 <= m1.length()`, `o2 + l2 <= m2.length()`, `out.length() >= 32`.
/// Performs zero heap allocations.
fn hmac_sha256_parts_into(
  pads : HmacPads,
  st : Sha256Stream,
  m1 : Bytes,
  o1 : Int32,
  l1 : Int32,
  m2 : Bytes,
  o2 : Int32,
  l2 : Int32,
  out : FixedArray[Byte],
) -> Unit {
  // After pre-compressing the 64-byte ipad block, the logical SHA-256 byte count
  // starts at 64 so `finish` writes `(64 + l1 + l2) * 8` in the length field.
  sha256_stream_reset(st, pads.inner_h, 64UL)
  sha256_stream_write(st, m1, o1, l1)
  if l2 > 0 {
    sha256_stream_write(st, m2, o2, l2)
  }
  sha256_stream_finish(st, pads.u_buf)
  sha256_stream_reset(st, pads.outer_h, 64UL)
  sha256_stream_write(st, pads.u_bytes, 0, 32)
  sha256_stream_finish(st, out)
}

///|
/// Writes `PBKDF2-HMAC-SHA256(key, salt, iterations, dkLen = out.length())` into
/// `out` using precomputed HMAC pad states for `key` and scratch stream `st`.
///
/// Scrypt calls this with `iterations = 1` (RFC 7914), where `T_i = U_{i,1}` and no
/// XOR chain is needed; `iterations > 1` is supported and cross-checked against
/// Python `hashlib.pbkdf2_hmac` in whitebox tests. Preconditions: `iterations >= 1`,
/// `out.length() >= 1` and small enough that `num_blocks` fits positive `Int32`.
/// Performs zero heap allocations.
fn pbkdf2_sha256_into(
  pads : HmacPads,
  st : Sha256Stream,
  salt : BytesView,
  iterations : Int32,
  out : FixedArray[Byte],
) -> Unit {
  let dk_len = out.length()
  let num_blocks = (dk_len + 31) / 32
  let salt_bytes = salt.data()
  let salt_off = salt.start_offset()
  let salt_len = salt.length()
  for i in 0..<num_blocks {
    pads.ctr_buf.unsafe_write_uint32_be(0, (i + 1).reinterpret_as_uint())
    hmac_sha256_parts_into(
      pads,
      st,
      salt_bytes,
      salt_off,
      salt_len,
      pads.ctr_bytes,
      0,
      4,
      pads.u_buf,
    )
    for k in 0..<32 {
      pads.t_buf.unsafe_set(k, pads.u_buf.unsafe_get(k))
    }
    if iterations > 1 {
      for _ in 1..<iterations {
        // U_{j+1} = HMAC(U_j) written into next_u, then folded into t_buf and u_buf.
        hmac_sha256_parts_into(
          pads,
          st,
          pads.u_bytes,
          0,
          32,
          pads.u_bytes,
          0,
          0,
          pads.next_u,
        )
        for k in 0..<32 {
          let nv = pads.next_u.unsafe_get(k)
          pads.u_buf.unsafe_set(k, nv)
          pads.t_buf.unsafe_set(k, pads.t_buf.unsafe_get(k) ^ nv)
        }
      }
    }
    let base = i * 32
    let rem = dk_len - base
    let take = if rem < 32 { rem } else { 32 }
    for k in 0..<take {
      out.unsafe_set(base + k, pads.t_buf.unsafe_get(k))
    }
  }
}
