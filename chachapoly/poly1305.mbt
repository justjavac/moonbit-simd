///|
/// Two-to-the-26th power minus one mask for 26-bit Poly1305 limbs (`0x3ffffff`).
const LIMB26_MASK : UInt64 = 0x3FFFFFFUL

///|
/// Shared 16-byte all-zero byte string used for `pad16` padding absorption.
///
/// Borrowed read-only by `poly_mac_write` and never retained or mutated.
let poly_zero16 : Bytes = b"\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00"

///|
/// Internal scalar 5x26-bit limb Poly1305 state with a 16-byte pending buffer.
///
/// Invariant: `h.length() == r.length() == 5`, `pad.length() == 4`,
/// `buf.length() == 16`, and `0 <= used < 16` at all function boundaries.
/// Used per `seal`/`open` call only; never shared or retained on `ChaChaPoly`.
priv struct PolyMac {
  r : FixedArray[UInt64]
  pad : FixedArray[UInt64]
  h : FixedArray[UInt64]
  buf : FixedArray[Byte]
  mut used : Int32
}

///|
/// Creates a fresh Poly1305 state from a 32-byte one-time key prefix of `block0`.
///
/// `block0` is ChaCha20 block 0: bytes `0..16` hold `r` (clamped with
/// `0x0ffffffc_0ffffffc_0ffffffc_0fffffff` via upstream 26-bit limb masks) and
/// bytes `16..32` hold additive pad `s`. Caller guarantees `block0.length() >= 32`;
/// all `unsafe_read_uint32_le` offsets (`0,3,6,9,12,16,20,24,28` reading 4 bytes)
/// end at or below byte `32`, inside the caller-proved range.
fn poly_mac_new(block0 : Bytes) -> PolyMac {
  let r = FixedArray::make(5, 0UL)
  r.unsafe_set(0, (block0.unsafe_read_uint32_le(0) & 0x3FFFFFFU).to_uint64())
  r.unsafe_set(
    1,
    ((block0.unsafe_read_uint32_le(3) >> 2) & 0x3FFFF03U).to_uint64(),
  )
  r.unsafe_set(
    2,
    ((block0.unsafe_read_uint32_le(6) >> 4) & 0x3FFC0FFU).to_uint64(),
  )
  r.unsafe_set(
    3,
    ((block0.unsafe_read_uint32_le(9) >> 6) & 0x3F03FFFU).to_uint64(),
  )
  r.unsafe_set(
    4,
    ((block0.unsafe_read_uint32_le(12) >> 8) & 0x00FFFFFU).to_uint64(),
  )
  let pad = FixedArray::make(4, 0UL)
  pad.unsafe_set(0, block0.unsafe_read_uint32_le(16).to_uint64())
  pad.unsafe_set(1, block0.unsafe_read_uint32_le(20).to_uint64())
  pad.unsafe_set(2, block0.unsafe_read_uint32_le(24).to_uint64())
  pad.unsafe_set(3, block0.unsafe_read_uint32_le(28).to_uint64())
  {
    r,
    pad,
    h: FixedArray::make(5, 0UL),
    buf: FixedArray::make(16, b'\x00'),
    used: 0,
  }
}

///|
/// Absorbs `nblocks` full 16-byte blocks from backing `src` at `off0` with `2^128` bit.
///
/// Caller guarantees `off0 >= 0`, `nblocks > 0` (or returns immediately for `<= 0`),
/// `off0 + nblocks * 16 <= src.length()`, `h.length() == 5`, and `r.length() == 5`.
/// Every limb product stays below `2^58` and every `d` sum below `2^60` because
/// reduced `h` limbs are bounded near `2^26` (`h0, h2, h3, h4 < 2^26` and `h1` stays
/// within `2^26 + 64` before `poly_mac_finish_into` re-carries it) and `r` limbs
/// are `< 2^26`, so `UInt64` never overflows. Local `UInt64` variables hold
/// all limbs across the loop and are stored back once; zero heap allocations occur
/// inside the loop. Indices `0..4` are statically proven inside length-5 arrays.
fn poly_absorb_full_blocks(
  h : FixedArray[UInt64],
  src : Bytes,
  off0 : Int32,
  nblocks : Int32,
  r : FixedArray[UInt64],
) -> Unit {
  if nblocks <= 0 {
    return
  }
  let r0 = r.unsafe_get(0)
  let r1 = r.unsafe_get(1)
  let r2 = r.unsafe_get(2)
  let r3 = r.unsafe_get(3)
  let r4 = r.unsafe_get(4)
  let s1 = r1 * 5UL
  let s2 = r2 * 5UL
  let s3 = r3 * 5UL
  let s4 = r4 * 5UL
  let mut h0 = h.unsafe_get(0)
  let mut h1 = h.unsafe_get(1)
  let mut h2 = h.unsafe_get(2)
  let mut h3 = h.unsafe_get(3)
  let mut h4 = h.unsafe_get(4)
  let mut off = off0
  for _ in 0..<nblocks {
    let t0 = h0 + (src.unsafe_read_uint32_le(off) & 0x3FFFFFFU).to_uint64()
    let t1 = h1 +
      ((src.unsafe_read_uint32_le(off + 3) >> 2) & 0x3FFFFFFU).to_uint64()
    let t2 = h2 +
      ((src.unsafe_read_uint32_le(off + 6) >> 4) & 0x3FFFFFFU).to_uint64()
    let t3 = h3 +
      ((src.unsafe_read_uint32_le(off + 9) >> 6) & 0x3FFFFFFU).to_uint64()
    let t4 = h4 +
      (((src.unsafe_read_uint32_le(off + 12) >> 8) & 0x00FFFFFFU) | 0x1000000U).to_uint64()
    let d0 = t0 * r0 + t1 * s4 + t2 * s3 + t3 * s2 + t4 * s1
    let d1 = t0 * r1 + t1 * r0 + t2 * s4 + t3 * s3 + t4 * s2 + (d0 >> 26)
    let ph0 = d0 & LIMB26_MASK
    let d2 = t0 * r2 + t1 * r1 + t2 * r0 + t3 * s4 + t4 * s3 + (d1 >> 26)
    let ph1 = d1 & LIMB26_MASK
    let d3 = t0 * r3 + t1 * r2 + t2 * r1 + t3 * r0 + t4 * s4 + (d2 >> 26)
    let ph2 = d2 & LIMB26_MASK
    let d4 = t0 * r4 + t1 * r3 + t2 * r2 + t3 * r1 + t4 * r0 + (d3 >> 26)
    let ph3 = d3 & LIMB26_MASK
    let ph4 = d4 & LIMB26_MASK
    let c4 = d4 >> 26
    let q0 = ph0 + c4 * 5UL
    h0 = q0 & LIMB26_MASK
    h1 = ph1 + (q0 >> 26)
    h2 = ph2
    h3 = ph3
    h4 = ph4
    off += 16
  }
  h.unsafe_set(0, h0)
  h.unsafe_set(1, h1)
  h.unsafe_set(2, h2)
  h.unsafe_set(3, h3)
  h.unsafe_set(4, h4)
}

///|
/// Absorbs one `0x01`-terminated 16-byte partial block with `hibit = 0`.
///
/// Caller guarantees `tail` is a 16-byte buffer whose byte `rem` (`0 < rem < 16`
/// for partial blocks) is `0x01`, bytes after `rem` are zero, and `h.length() == 5`,
/// `r.length() == 5`. Limb 4 receives no `2^24` (`2^128` block) bit, matching RFC
/// 8439 section 2.5 short-block encoding `int_le(chunk || 0x01)`.
fn poly_absorb_partial_block(
  h : FixedArray[UInt64],
  tail : Bytes,
  r : FixedArray[UInt64],
) -> Unit {
  let r0 = r.unsafe_get(0)
  let r1 = r.unsafe_get(1)
  let r2 = r.unsafe_get(2)
  let r3 = r.unsafe_get(3)
  let r4 = r.unsafe_get(4)
  let s1 = r1 * 5UL
  let s2 = r2 * 5UL
  let s3 = r3 * 5UL
  let s4 = r4 * 5UL
  let t0 = h.unsafe_get(0) +
    (tail.unsafe_read_uint32_le(0) & 0x3FFFFFFU).to_uint64()
  let t1 = h.unsafe_get(1) +
    ((tail.unsafe_read_uint32_le(3) >> 2) & 0x3FFFFFFU).to_uint64()
  let t2 = h.unsafe_get(2) +
    ((tail.unsafe_read_uint32_le(6) >> 4) & 0x3FFFFFFU).to_uint64()
  let t3 = h.unsafe_get(3) +
    ((tail.unsafe_read_uint32_le(9) >> 6) & 0x3FFFFFFU).to_uint64()
  let t4 = h.unsafe_get(4) +
    ((tail.unsafe_read_uint32_le(12) >> 8) & 0x00FFFFFFU).to_uint64()
  let d0 = t0 * r0 + t1 * s4 + t2 * s3 + t3 * s2 + t4 * s1
  let d1 = t0 * r1 + t1 * r0 + t2 * s4 + t3 * s3 + t4 * s2 + (d0 >> 26)
  let ph0 = d0 & LIMB26_MASK
  let d2 = t0 * r2 + t1 * r1 + t2 * r0 + t3 * s4 + t4 * s3 + (d1 >> 26)
  let ph1 = d1 & LIMB26_MASK
  let d3 = t0 * r3 + t1 * r2 + t2 * r1 + t3 * r0 + t4 * s4 + (d2 >> 26)
  let ph2 = d2 & LIMB26_MASK
  let d4 = t0 * r4 + t1 * r3 + t2 * r2 + t3 * r1 + t4 * r0 + (d3 >> 26)
  let ph3 = d3 & LIMB26_MASK
  let ph4 = d4 & LIMB26_MASK
  let c4 = d4 >> 26
  let q0 = ph0 + c4 * 5UL
  h.unsafe_set(0, q0 & LIMB26_MASK)
  h.unsafe_set(1, ph1 + (q0 >> 26))
  h.unsafe_set(2, ph2)
  h.unsafe_set(3, ph3)
  h.unsafe_set(4, ph4)
}

///|
/// Streams `len` bytes from backing `src` starting at backing offset `off` into `st`.
///
/// Caller guarantees `off >= 0`, `len >= 0`, and `off + len <= src.length()`.
/// Full 16-byte blocks are absorbed directly from `src` without intermediate
/// copies or allocations; only `< 16` trailing or gap-filling bytes touch `st.buf`.
/// Preserves the invariant `0 <= st.used < 16`.
fn poly_mac_write(st : PolyMac, src : Bytes, off : Int32, len : Int32) -> Unit {
  if len <= 0 {
    return
  }
  let mut pos = 0
  if st.used > 0 {
    let room = 16 - st.used
    let left = len - pos
    let take = if room < left { room } else { left }
    st.buf.blit_from_bytes(st.used, src, off + pos, take)
    st.used += take
    pos += take
    if st.used == 16 {
      let bb : Bytes = st.buf.unsafe_reinterpret_as_bytes()
      poly_absorb_full_blocks(st.h, bb, 0, 1, st.r)
      st.used = 0
    }
    if pos >= len {
      return
    }
  }
  let nfull = (len - pos) / 16
  if nfull > 0 {
    poly_absorb_full_blocks(st.h, src, off + pos, nfull, st.r)
  }
  pos += nfull * 16
  let rem = len - pos
  if rem > 0 {
    st.buf.blit_from_bytes(0, src, off + pos, rem)
    st.used = rem
  }
}

///|
/// Absorbs `(16 - section_len % 16) % 16` zero pad bytes (`pad16`) into `st`.
///
/// RFC 8439 section 2.8 pads `aad` and `ciphertext` independently to a multiple
/// of 16 bytes with zeros (empty section -> 0 pad bytes). After absorbing a
/// section of `section_len` bytes followed by this pad, the section byte count
/// is a multiple of 16, so `st.used` is restored to `0`. Caller guarantees
/// `section_len >= 0`.
fn poly_mac_pad16(st : PolyMac, section_len : Int32) -> Unit {
  let pad_len = (16 - section_len % 16) % 16
  if pad_len > 0 {
    poly_mac_write(st, poly_zero16, 0, pad_len)
  }
}

///|
/// Absorbs any pending partial block and writes `(h_reduced + pad) mod 2^128` tag.
///
/// Computes full carry propagation on local `h0..h4` copies of `st.h`, computes
/// `g = h + 5` modulo `2^130` with `c` tracking carry out of bit 129, selects `g`
/// branchlessly via mask `0 - c` when `h + 5 >= 2^130` (equivalent to `h >= p`
/// because `h < 2p`), packs the low 128 bits into four little-endian 32-bit words,
/// and adds `pad` (`s`) with 64-bit carry propagation modulo `2^128`. Adapts
/// `State::finalize` from RustCrypto `poly1305` `src/backend/soft/soft32.rs`
/// widened to `UInt64` so intermediate sums cannot wrap. Mutates `st.h` only when
/// absorbing a pending partial block (otherwise reads `st.h` into locals only).
/// Caller guarantees `at >= 0` and `at + 16 <= out.length()` and `st.used` in `0..<16`.
fn poly_mac_finish_into(
  st : PolyMac,
  out : FixedArray[Byte],
  at : Int32,
) -> Unit {
  if st.used > 0 {
    st.buf.unsafe_set(st.used, b'\x01')
    for i in (st.used + 1)..<16 {
      st.buf.unsafe_set(i, b'\x00')
    }
    let bb : Bytes = st.buf.unsafe_reinterpret_as_bytes()
    poly_absorb_partial_block(st.h, bb, st.r)
    st.used = 0
  }
  let mut h0 = st.h.unsafe_get(0)
  let mut h1 = st.h.unsafe_get(1)
  let mut h2 = st.h.unsafe_get(2)
  let mut h3 = st.h.unsafe_get(3)
  let mut h4 = st.h.unsafe_get(4)
  let mut c = h1 >> 26
  h1 = h1 & LIMB26_MASK
  h2 += c
  c = h2 >> 26
  h2 = h2 & LIMB26_MASK
  h3 += c
  c = h3 >> 26
  h3 = h3 & LIMB26_MASK
  h4 += c
  c = h4 >> 26
  h4 = h4 & LIMB26_MASK
  h0 += c * 5UL
  c = h0 >> 26
  h0 = h0 & LIMB26_MASK
  h1 += c
  let t0 = h0 + 5UL
  c = t0 >> 26
  let g0 = t0 & LIMB26_MASK
  let t1 = h1 + c
  c = t1 >> 26
  let g1 = t1 & LIMB26_MASK
  let t2 = h2 + c
  c = t2 >> 26
  let g2 = t2 & LIMB26_MASK
  let t3 = h3 + c
  c = t3 >> 26
  let g3 = t3 & LIMB26_MASK
  let t4 = h4 + c
  c = t4 >> 26
  let g4 = t4 & LIMB26_MASK
  let sel_g = 0UL - c
  let sel_h = sel_g.lnot()
  let v0 = (g0 & sel_g) | (h0 & sel_h)
  let v1 = (g1 & sel_g) | (h1 & sel_h)
  let v2 = (g2 & sel_g) | (h2 & sel_h)
  let v3 = (g3 & sel_g) | (h3 & sel_h)
  let v4 = (g4 & sel_g) | (h4 & sel_h)
  let w0 = (v0 | (v1 << 26)).to_uint()
  let w1 = ((v1 >> 6) | (v2 << 20)).to_uint()
  let w2 = ((v2 >> 12) | (v3 << 14)).to_uint()
  let w3 = ((v3 >> 18) | (v4 << 8)).to_uint()
  let f0 = w0.to_uint64() + st.pad.unsafe_get(0)
  let o0 = f0.to_uint()
  let f1 = w1.to_uint64() + st.pad.unsafe_get(1) + (f0 >> 32)
  let o1 = f1.to_uint()
  let f2 = w2.to_uint64() + st.pad.unsafe_get(2) + (f1 >> 32)
  let o2 = f2.to_uint()
  let f3 = w3.to_uint64() + st.pad.unsafe_get(3) + (f2 >> 32)
  let o3 = f3.to_uint()
  out.unsafe_write_uint32_le(at, o0)
  out.unsafe_write_uint32_le(at + 4, o1)
  out.unsafe_write_uint32_le(at + 8, o2)
  out.unsafe_write_uint32_le(at + 12, o3)
}
