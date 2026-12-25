///|
/// Incremental unkeyed BLAKE2b state with variable digest length `1..64` bytes.
///
/// All working arrays (`h`, `buf`, `m`, `v`) are allocated once per state and
/// reused across chained hashes via `blake2b_reset`. Only `t0`/`t1` (128-bit
/// byte counter), `f0` (final block flag; `last_node` is always false so `f1`
/// stays zero), and `buflen` mutate. Ported from upstream `blake2b.c`.
priv struct Blake2bState {
  h : FixedArray[UInt64]
  buf : FixedArray[Byte]
  m : FixedArray[UInt64]
  v : FixedArray[UInt64]
  mut t0 : UInt64
  mut t1 : UInt64
  mut f0 : UInt64
  mut buflen : Int32
  mut outlen : Int32
}

///|
/// Resets `st` for a fresh unkeyed BLAKE2b digest of `outlen` bytes (`1..64`).
///
/// Parameter block word 0 is `0x01010000 ^ outlen` (digest_length = `outlen`,
/// key_length = 0, fanout = 1, depth = 1, all other parameter bytes zero).
fn blake2b_reset(st : Blake2bState, outlen : Int32) -> Unit {
  for i in 0..<8 {
    st.h.unsafe_set(i, blake2b_iv.unsafe_get(i))
  }
  st.h.unsafe_set(0, st.h.unsafe_get(0) ^ (0x01010000UL | outlen.to_uint64()))
  st.t0 = 0UL
  st.t1 = 0UL
  st.f0 = 0UL
  st.buflen = 0
  st.outlen = outlen
}

///|
/// Allocates a fresh BLAKE2b state initialized for `outlen` output bytes.
fn blake2b_new(outlen : Int32) -> Blake2bState {
  let st : Blake2bState = {
    h: FixedArray::make(8, 0UL),
    buf: FixedArray::make(128, b'\x00'),
    m: FixedArray::make(16, 0UL),
    v: FixedArray::make(16, 0UL),
    t0: 0UL,
    t1: 0UL,
    f0: 0UL,
    buflen: 0,
    outlen,
  }
  blake2b_reset(st, outlen)
  st
}

///|
/// Adds `inc` to the 128-bit little-endian byte counter `(t1, t0)` in `st`.
#inline
fn blake2b_increment(st : Blake2bState, inc : UInt64) -> Unit {
  let old = st.t0
  st.t0 = st.t0 + inc
  if st.t0 < old {
    st.t1 = st.t1 + 1UL
  }
}

///|
/// One BLAKE2b mixing `G` function on four `UInt64` words of `st.v` (plain
/// wrapping addition, rotations 32, 24, 16, 63; message words `x` and `y`).
/// Indices `a, b, c, d` lie in `0..<16` (`st.v.length() == 16`).
#inline
fn blake2b_g(
  st : Blake2bState,
  a : Int32,
  b : Int32,
  c : Int32,
  d : Int32,
  x : UInt64,
  y : UInt64,
) -> Unit {
  let v = st.v
  let mut va = v.unsafe_get(a)
  let mut vb = v.unsafe_get(b)
  let mut vc = v.unsafe_get(c)
  let mut vd = v.unsafe_get(d)
  va = va + vb + x
  vd = rotr64_32(vd ^ va)
  vc = vc + vd
  vb = rotr64_24(vb ^ vc)
  va = va + vb + y
  vd = rotr64_16(vd ^ va)
  vc = vc + vd
  vb = rotr64_63(vb ^ vc)
  v.unsafe_set(a, va)
  v.unsafe_set(b, vb)
  v.unsafe_set(c, vc)
  v.unsafe_set(d, vd)
}

///|
/// Compresses the full 128-byte block currently in `st.buf` into `st.h`.
///
/// Sigma indices are `blake2b_sigma[r * 16 + k]` for `r in 0..<12`, so every
/// table index lies in `0..<192` and every message index in `0..<16`.
fn blake2b_compress(st : Blake2bState) -> Unit {
  let bs : Bytes = st.buf.unsafe_reinterpret_as_bytes()
  for i in 0..<16 {
    st.m.unsafe_set(i, load_u64_le_bytes(bs, i * 8))
  }
  let v = st.v
  for i in 0..<8 {
    v.unsafe_set(i, st.h.unsafe_get(i))
    v.unsafe_set(8 + i, blake2b_iv.unsafe_get(i))
  }
  v.unsafe_set(12, v.unsafe_get(12) ^ st.t0)
  v.unsafe_set(13, v.unsafe_get(13) ^ st.t1)
  v.unsafe_set(14, v.unsafe_get(14) ^ st.f0)
  let m = st.m
  let sig = blake2b_sigma
  for r in 0..<12 {
    let s = r * 16
    blake2b_g(
      st,
      0,
      4,
      8,
      12,
      m.unsafe_get(sig.unsafe_get(s)),
      m.unsafe_get(sig.unsafe_get(s + 1)),
    )
    blake2b_g(
      st,
      1,
      5,
      9,
      13,
      m.unsafe_get(sig.unsafe_get(s + 2)),
      m.unsafe_get(sig.unsafe_get(s + 3)),
    )
    blake2b_g(
      st,
      2,
      6,
      10,
      14,
      m.unsafe_get(sig.unsafe_get(s + 4)),
      m.unsafe_get(sig.unsafe_get(s + 5)),
    )
    blake2b_g(
      st,
      3,
      7,
      11,
      15,
      m.unsafe_get(sig.unsafe_get(s + 6)),
      m.unsafe_get(sig.unsafe_get(s + 7)),
    )
    blake2b_g(
      st,
      0,
      5,
      10,
      15,
      m.unsafe_get(sig.unsafe_get(s + 8)),
      m.unsafe_get(sig.unsafe_get(s + 9)),
    )
    blake2b_g(
      st,
      1,
      6,
      11,
      12,
      m.unsafe_get(sig.unsafe_get(s + 10)),
      m.unsafe_get(sig.unsafe_get(s + 11)),
    )
    blake2b_g(
      st,
      2,
      7,
      8,
      13,
      m.unsafe_get(sig.unsafe_get(s + 12)),
      m.unsafe_get(sig.unsafe_get(s + 13)),
    )
    blake2b_g(
      st,
      3,
      4,
      9,
      14,
      m.unsafe_get(sig.unsafe_get(s + 14)),
      m.unsafe_get(sig.unsafe_get(s + 15)),
    )
  }
  for i in 0..<8 {
    st.h.unsafe_set(
      i,
      st.h.unsafe_get(i) ^ v.unsafe_get(i) ^ v.unsafe_get(i + 8),
    )
  }
}

///|
/// Absorbs `len` bytes of `src` starting at backing offset `start` into `st`.
///
/// Keeps `1..128` bytes in `st.buf` (never compressing the final full block
/// until `blake2b_final` sets the final flag), matching `blake2b_update`.
/// Caller guarantees `start >= 0`, `len >= 0`, and `start + len <= src.length()`.
fn blake2b_write_bytes(
  st : Blake2bState,
  src : Bytes,
  start : Int32,
  len : Int32,
) -> Unit {
  if len == 0 {
    return
  }
  let mut pos = start
  let mut remaining = len
  if st.buflen + len > 128 {
    let fill = 128 - st.buflen
    st.buf.blit_from_bytes(st.buflen, src, pos, fill)
    blake2b_increment(st, 128UL)
    blake2b_compress(st)
    st.buflen = 0
    pos += fill
    remaining -= fill
    while remaining > 128 {
      st.buf.blit_from_bytes(0, src, pos, 128)
      blake2b_increment(st, 128UL)
      blake2b_compress(st)
      pos += 128
      remaining -= 128
    }
  }
  st.buf.blit_from_bytes(st.buflen, src, pos, remaining)
  st.buflen += remaining
}

///|
/// Absorbs all bytes of borrowed view `v` (honoring `start_offset`) into `st`.
fn blake2b_write_view(st : Blake2bState, v : BytesView) -> Unit {
  blake2b_write_bytes(st, v.data(), v.start_offset(), v.length())
}

///|
/// Absorbs `len` bytes of `data` starting at `in_off` into `st`.
fn blake2b_write_fixed(
  st : Blake2bState,
  data : FixedArray[Byte],
  in_off : Int32,
  len : Int32,
) -> Unit {
  let bs : Bytes = data.unsafe_reinterpret_as_bytes()
  blake2b_write_bytes(st, bs, in_off, len)
}

///|
/// Finalizes `st` and writes `st.outlen` bytes at `out_off` of `out`.
///
/// Pads `st.buf[st.buflen..128]` with zeros, sets the final-block flag `f0`,
/// compresses once, and truncates the 64-byte state serialization to `outlen`.
fn blake2b_final(
  st : Blake2bState,
  out : FixedArray[Byte],
  out_off : Int32,
) -> Unit {
  blake2b_increment(st, st.buflen.to_uint64())
  st.f0 = 0xFFFFFFFFFFFFFFFFUL
  for i in st.buflen..<128 {
    st.buf.unsafe_set(i, b'\x00')
  }
  blake2b_compress(st)
  for i in 0..<st.outlen {
    let w = st.h.unsafe_get(i >> 3)
    out.unsafe_set(out_off + i, ((w >> ((i & 7) * 8)) & 0xFFUL).to_byte())
  }
}

///|
/// Variable-length Argon2 hash `H'` (`blake2b_long`, RFC 9106 §3.3) over
/// `input[in_off..in_off + in_len]`, writing `outlen` bytes at `out_off` of `out`.
///
/// Prepends `LE32(outlen)` to the message. For `outlen <= 64` it runs one BLAKE2b
/// instance with parameter `digest_length = outlen` (not truncated BLAKE2b-512).
/// For `outlen > 64` it chains 64-byte BLAKE2b digests, emitting 32-byte halves
/// and hashing the last 64-byte state with `digest_length = remaining` (`33..64`).
/// `vbuf1` and `vbuf2` are caller-provided 64-byte scratch buffers so no 64-byte
/// buffer is allocated per chaining round; one `Blake2bState` is reused via reset.
fn blake2b_long(
  input : FixedArray[Byte],
  in_off : Int32,
  in_len : Int32,
  out : FixedArray[Byte],
  out_off : Int32,
  outlen : Int32,
  vbuf1 : FixedArray[Byte],
  vbuf2 : FixedArray[Byte],
) -> Unit {
  let st = blake2b_new(64)
  let pre = FixedArray::make(4, b'\x00')
  put_le32_fixed(pre, 0, outlen)
  if outlen <= 64 {
    blake2b_reset(st, outlen)
    blake2b_write_fixed(st, pre, 0, 4)
    blake2b_write_fixed(st, input, in_off, in_len)
    blake2b_final(st, out, out_off)
    return
  }
  blake2b_reset(st, 64)
  blake2b_write_fixed(st, pre, 0, 4)
  blake2b_write_fixed(st, input, in_off, in_len)
  blake2b_final(st, vbuf1, 0)
  for i in 0..<32 {
    out.unsafe_set(out_off + i, vbuf1.unsafe_get(i))
  }
  let mut toproduce = outlen - 32
  let mut pos = out_off + 32
  let mut current_is_first = true
  while toproduce > 64 {
    blake2b_reset(st, 64)
    let prev_buf = if current_is_first { vbuf1 } else { vbuf2 }
    let next_buf = if current_is_first { vbuf2 } else { vbuf1 }
    blake2b_write_fixed(st, prev_buf, 0, 64)
    blake2b_final(st, next_buf, 0)
    for i in 0..<32 {
      out.unsafe_set(pos + i, next_buf.unsafe_get(i))
    }
    pos += 32
    toproduce -= 32
    current_is_first = !current_is_first
  }
  blake2b_reset(st, toproduce)
  let final_in = if current_is_first { vbuf1 } else { vbuf2 }
  blake2b_write_fixed(st, final_in, 0, 64)
  blake2b_final(st, out, pos)
}
