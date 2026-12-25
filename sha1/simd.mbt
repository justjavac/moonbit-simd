///|
/// Rotates four `i32x4` lanes left by 1 bit (`pslld`/`psrld`/`por` on SSE2,
/// `i32x4.shl`/`i32x4.shr_u`/`v128.or` on Wasm; no cross-lane shuffle).
#cfg(any(target="native", target="wasm"))
#inline
fn rotl1_v(v : V128) -> V128 {
  @simd.v128_or_(@simd.i32x4_shl(v, 1), @simd.i32x4_shr_u(v, 31))
}

///|
/// Rotates four `i32x4` lanes left by 5 bits (`rotl5(a)` in every SHA-1 round).
#cfg(any(target="native", target="wasm"))
#inline
fn rotl5_v(v : V128) -> V128 {
  @simd.v128_or_(@simd.i32x4_shl(v, 5), @simd.i32x4_shr_u(v, 27))
}

///|
/// Rotates four `i32x4` lanes left by 30 bits (`rotl30(b)` = `rotr2(b)` in SHA-1).
#cfg(any(target="native", target="wasm"))
#inline
fn rotl30_v(v : V128) -> V128 {
  @simd.v128_or_(@simd.i32x4_shl(v, 30), @simd.i32x4_shr_u(v, 2))
}

///|
/// Lane-local SHA-1 choice `d ^ (b & (c ^ d))` on `i32x4` state vectors.
#cfg(any(target="native", target="wasm"))
#inline
fn ch_v(b : V128, c : V128, d : V128) -> V128 {
  @simd.v128_xor(d, @simd.v128_and_(b, @simd.v128_xor(c, d)))
}

///|
/// Lane-local SHA-1 majority `(b & c) | (d & (b | c))` on `i32x4` state vectors.
#cfg(any(target="native", target="wasm"))
#inline
fn maj_v(b : V128, c : V128, d : V128) -> V128 {
  @simd.v128_or_(
    @simd.v128_and_(b, c),
    @simd.v128_and_(d, @simd.v128_or_(b, c)),
  )
}

///|
/// Builds an `i32x4` vector `[a0, a1, a2, a3]` using splat and constant-lane
/// replace (SSE2 `movd`/`pshufd` or immediate lane moves on native, `replace_lane`
/// on Wasm — never byte shuffle).
#cfg(any(target="native", target="wasm"))
fn vec4_u32(a0 : UInt32, a1 : UInt32, a2 : UInt32, a3 : UInt32) -> V128 {
  let v = @simd.i32x4_splat(a0)
  let v = @simd.i32x4_replace_lane(v, a1, 1)
  let v = @simd.i32x4_replace_lane(v, a2, 2)
  @simd.i32x4_replace_lane(v, a3, 3)
}

///|
/// Reads a little-endian `UInt32` from `buf` at byte offset `off` via four byte
/// loads (`v128_load` uses little-endian lane byte order, so words packed in
/// `wbuf`/`hbuf` are read back exactly on every host and alignment).
/// Caller guarantees `0 <= off` and `off + 4 <= buf.length()`.
#cfg(any(target="native", target="wasm"))
#inline
fn read_u32_le_fa(buf : FixedArray[Byte], off : Int32) -> UInt32 {
  buf.unsafe_get(off).to_uint() |
  (buf.unsafe_get(off + 1).to_uint() << 8) |
  (buf.unsafe_get(off + 2).to_uint() << 16) |
  (buf.unsafe_get(off + 3).to_uint() << 24)
}

///|
/// Reads a big-endian `UInt32` from `buf` at byte offset `off` via four byte
/// loads (alignment-independent). Caller guarantees `0 <= off` and
/// `off + 4 <= buf.length()`.
#cfg(any(target="native", target="wasm"))
#inline
fn read_u32_be_fa(buf : FixedArray[Byte], off : Int32) -> UInt32 {
  (buf.unsafe_get(off).to_uint() << 24) |
  (buf.unsafe_get(off + 1).to_uint() << 16) |
  (buf.unsafe_get(off + 2).to_uint() << 8) |
  buf.unsafe_get(off + 3).to_uint()
}

///|
/// Expands the 80-word SHA-1 schedule into `wbuf` in little-endian byte order
/// (so `@simd.v128_load` lane `i` and `read_u32_le_fa(wbuf, t*4)` yield exact
/// `UInt32` schedule words independent of host endianness).
///
/// Words `0..<16` are loaded big-endian from `data[offset..offset+64]` and stored
/// little-endian at `wbuf[t*4]`. For each group of 4 new words starting at
/// `s = 16, 20, ..., 76`, lanes `0..2` of `v128_load` windows compute
/// `ROTL1(W[s-16] ^ W[s-14] ^ W[s-8] ^ W[s-3])` (lanes 0..2 = `W[s..s+3]`) without any byte
/// shuffle; lane 3 of `tmp` is then replaced in `wbuf` by the scalar exact
/// `W[s+3] = ROTL1(W[s] ^ W[s-5] ^ W[s-11] ^ W[s-13])` (using the `W[s]` lane 0
/// just stored). Caller guarantees `wbuf.length() >= 336`, `offset >= 0`, and
/// `offset + 64 <= data.length()`; max byte access is `[292, 320)` inside `wbuf`.
#cfg(any(target="native", target="wasm"))
fn fill_schedule_simd(
  wbuf : FixedArray[Byte],
  data : Bytes,
  offset : Int32,
) -> Unit {
  for t in 0..<16 {
    wbuf.unsafe_write_uint32_le(
      t * 4,
      data.unsafe_read_uint32_be(offset + t * 4),
    )
  }
  for g in 4..<20 {
    let s = g * 4
    let x = @simd.v128_load(wbuf, (s - 16) * 4)
    let y = @simd.v128_load(wbuf, (s - 14) * 4)
    let z = @simd.v128_load(wbuf, (s - 8) * 4)
    let u = @simd.v128_load(wbuf, (s - 3) * 4)
    let tmp = rotl1_v(
      @simd.v128_xor(@simd.v128_xor(x, y), @simd.v128_xor(z, u)),
    )
    @simd.v128_store(wbuf, s * 4, tmp)
    let w_s3 = rotl32(
      read_u32_le_fa(wbuf, s * 4) ^
      read_u32_le_fa(wbuf, (s - 5) * 4) ^
      read_u32_le_fa(wbuf, (s - 11) * 4) ^
      read_u32_le_fa(wbuf, (s - 13) * 4),
      1,
    )
    wbuf.unsafe_write_uint32_le((s + 3) * 4, w_s3)
  }
}

///|
/// Executes 80 scalar `UInt32` rounds on words stored little-endian in
/// `wbuf[0..<320]` over chaining state `state[0..<5]` and writes feed-forward
/// results back into `state`. Caller guarantees `wbuf.length() >= 336` and
/// `state.length() == 5` (all indices in `0..<320` / `0..<5`). No allocation.
#cfg(any(target="native", target="wasm"))
fn rounds80_from_wbuf(
  state : FixedArray[UInt32],
  wbuf : FixedArray[Byte],
) -> Unit {
  let h0 = state.unsafe_get(0)
  let h1 = state.unsafe_get(1)
  let h2 = state.unsafe_get(2)
  let h3 = state.unsafe_get(3)
  let h4 = state.unsafe_get(4)
  let mut a = h0
  let mut b = h1
  let mut c = h2
  let mut d = h3
  let mut e = h4
  for i in 0..<20 {
    let t = rotl32(a, 5) + ch(b, c, d) + e + read_u32_le_fa(wbuf, i * 4) + K0
    e = d
    d = c
    c = rotl32(b, 30)
    b = a
    a = t
  }
  for i in 20..<40 {
    let t = rotl32(a, 5) +
      parity(b, c, d) +
      e +
      read_u32_le_fa(wbuf, i * 4) +
      K1
    e = d
    d = c
    c = rotl32(b, 30)
    b = a
    a = t
  }
  for i in 40..<60 {
    let t = rotl32(a, 5) + maj(b, c, d) + e + read_u32_le_fa(wbuf, i * 4) + K2
    e = d
    d = c
    c = rotl32(b, 30)
    b = a
    a = t
  }
  for i in 60..<80 {
    let t = rotl32(a, 5) +
      parity(b, c, d) +
      e +
      read_u32_le_fa(wbuf, i * 4) +
      K3
    e = d
    d = c
    c = rotl32(b, 30)
    b = a
    a = t
  }
  state.unsafe_set(0, h0 + a)
  state.unsafe_set(1, h1 + b)
  state.unsafe_set(2, h2 + c)
  state.unsafe_set(3, h3 + d)
  state.unsafe_set(4, h4 + e)
}

///|
/// Compresses one 64-byte block at `data[offset..offset+64]` into `state` using
/// the `V128` schedule and scalar `UInt32` rounds, reusing caller `wbuf`.
/// Caller guarantees `state.length() == 5`, `wbuf.length() >= 336`, `offset >= 0`,
/// and `offset + 64 <= data.length()`. Does not mutate `data` or allocate.
#cfg(any(target="native", target="wasm"))
fn compress_simd_schedule_block(
  state : FixedArray[UInt32],
  data : Bytes,
  offset : Int32,
  wbuf : FixedArray[Byte],
) -> Unit {
  fill_schedule_simd(wbuf, data, offset)
  rounds80_from_wbuf(state, wbuf)
}

///|
/// Compresses `nblocks` contiguous 64-byte blocks of `data` starting at `start`
/// into `state` with the `V128` `i32x4` 4-word schedule kernel and scalar `UInt32`
/// rounds. Caller guarantees `state.length() == 5`, `start >= 0`, `nblocks >= 0`,
/// and `start + nblocks * block_len_bytes <= data.length()`. Allocates `wbuf`
/// once before the block loop and never mutates `data`.
#cfg(any(target="native", target="wasm"))
fn compress_simd_blocks(
  state : FixedArray[UInt32],
  data : Bytes,
  start : Int32,
  nblocks : Int32,
) -> Unit {
  let wbuf = FixedArray::make(336, b'\x00')
  for b in 0..<nblocks {
    compress_simd_schedule_block(state, data, start + b * block_len_bytes, wbuf)
  }
}

///|
/// Multi-buffer 4-lane SHA-1 over `inputs` into preallocated `out` (native/wasm).
///
/// Every group of 4 consecutive messages `inputs[base_idx + l]` (`l = 0..<4`)
/// hashes independently in lane `l` of five `i32x4` chaining vectors `va..ve`
/// (`[lane0, lane1, lane2, lane3]` layout: all round ops are lane-local shifts,
/// XORs, ANDs, ORs, adds — no cross-lane shuffles in rounds). Padded blocks for
/// block index `b` are assembled into per-lane 64-byte slots of `stage` (filled
/// completely on every block for every lane; inactive lanes `b >= lane_nblocks[l]`
/// get zeroed 64-byte slots and zero words), packed 4 words at a time through
/// `pack` + `@simd.v128_load` into `w[0..16]` and expanded vectorially into
/// `w[16..80]`.
///
/// Unequal lengths are handled by masked feed-forward: `mask` has all-ones lane
/// `l` iff `b < lane_nblocks[l]` (`i32x4_lt_s`), and after feed-forward
/// `v128_bitselect(next, old, mask)` keeps `old` for lanes that have already
/// finished all `lane_nblocks[l]` blocks. All lanes therefore hold their exact
/// final chaining state after `max(lane_nblocks)` blocks. Only lanes `0..<4` of
/// complete groups write digests (`base_idx` runs over `0..<inputs.length()/4*4`);
/// the last `inputs.length() % 4` messages are hashed scalarly via `hash`.
///
/// Caller guarantees `out.length() == inputs.length()`. All scratch arrays are
/// allocated once outside the group/block loops. Inputs are never mutated and
/// all loads stay within `[lane_base[l], lane_base[l] + lane_len[l])` and within
/// `stage`/`pack`/`hbuf`/`w` bounds as proven by `l` in `0..<4`, `t` in
/// `0..<16`, `k` in `0..<5`, and `b < lane_nblocks[l]` guards.
#cfg(any(target="native", target="wasm"))
fn hash_many_simd4(inputs : Array[BytesView], out : Array[Bytes]) -> Unit {
  let n = inputs.length()
  let zero_v = @simd.i32x4_splat(0U)
  let w : FixedArray[V128] = FixedArray::make(80, zero_v)
  let stage = FixedArray::make(256, b'\x00')
  let pack = FixedArray::make(16, b'\x00')
  let hbuf = FixedArray::make(80, b'\x00')
  let lane_data = FixedArray::make(4, b"")
  let lane_base = FixedArray::make(4, 0)
  let lane_len = FixedArray::make(4, 0)
  let lane_nblocks = FixedArray::make(4, 0)
  let k0v = @simd.i32x4_splat(K0)
  let k1v = @simd.i32x4_splat(K1)
  let k2v = @simd.i32x4_splat(K2)
  let k3v = @simd.i32x4_splat(K3)
  let iv0v = @simd.i32x4_splat(iv.unsafe_get(0))
  let iv1v = @simd.i32x4_splat(iv.unsafe_get(1))
  let iv2v = @simd.i32x4_splat(iv.unsafe_get(2))
  let iv3v = @simd.i32x4_splat(iv.unsafe_get(3))
  let iv4v = @simd.i32x4_splat(iv.unsafe_get(4))
  for gi in 0..<(n / 4) {
    let base_idx = gi * 4
    let mut max_nb = 0
    for l in 0..<4 {
      let v = inputs[base_idx + l]
      let ln = v.length()
      let nb = ln / block_len_bytes +
        (if ln % block_len_bytes < 56 { 1 } else { 2 })
      lane_data.unsafe_set(l, v.data())
      lane_base.unsafe_set(l, v.start_offset())
      lane_len.unsafe_set(l, ln)
      lane_nblocks.unsafe_set(l, nb)
      if nb > max_nb {
        max_nb = nb
      }
    }
    let nblocks_vec = vec4_u32(
      lane_nblocks.unsafe_get(0).reinterpret_as_uint(),
      lane_nblocks.unsafe_get(1).reinterpret_as_uint(),
      lane_nblocks.unsafe_get(2).reinterpret_as_uint(),
      lane_nblocks.unsafe_get(3).reinterpret_as_uint(),
    )
    let mut va = iv0v
    let mut vb = iv1v
    let mut vc = iv2v
    let mut vd = iv3v
    let mut ve = iv4v
    for b in 0..<max_nb {
      let mask = @simd.i32x4_lt_s(
        @simd.i32x4_splat(b.reinterpret_as_uint()),
        nblocks_vec,
      )
      for l in 0..<4 {
        let s_off = l * 64
        if b < lane_nblocks.unsafe_get(l) {
          let bp = b.to_int64() * 64L
          let ln64 = lane_len.unsafe_get(l).to_int64()
          let ld = lane_data.unsafe_get(l)
          if bp + 64L <= ln64 {
            // SAFETY: full 64-byte block lies inside `lane_base .. lane_base + ln`.
            stage.blit_from_bytes(
              s_off,
              ld,
              lane_base.unsafe_get(l) + bp.to_int(),
              64,
            )
          } else {
            stage.fill(b'\x00', start=s_off, end=s_off + 64)
            let tail_rem = if bp < ln64 { (ln64 - bp).to_int() } else { 0 }
            if tail_rem > 0 {
              // SAFETY: `bp < ln64` and `bp + tail_rem == ln64 <= ld.length() - lane_base`.
              stage.blit_from_bytes(
                s_off,
                ld,
                lane_base.unsafe_get(l) + bp.to_int(),
                tail_rem,
              )
            }
            if bp <= ln64 {
              // SAFETY: `0 <= tail_rem <= 63`, `s_off + tail_rem` inside lane slot.
              stage.unsafe_set(s_off + tail_rem, b'\x80')
            }
            if b == lane_nblocks.unsafe_get(l) - 1 {
              stage.unsafe_write_uint64_be(
                s_off + 56,
                lane_len.unsafe_get(l).to_uint64() * 8UL,
              )
            }
          }
        } else {
          stage.fill(b'\x00', start=s_off, end=s_off + 64)
        }
      }
      for t in 0..<16 {
        for l in 0..<4 {
          // SAFETY: `l` in `0..<4`, `t` in `0..<16` -> offsets inside `pack` (16 B) and `stage` (256 B).
          pack.unsafe_write_uint32_le(
            l * 4,
            read_u32_be_fa(stage, l * 64 + t * 4),
          )
        }
        w.unsafe_set(t, @simd.v128_load(pack, 0))
      }
      for t in 16..<80 {
        let x = @simd.v128_xor(
          @simd.v128_xor(w.unsafe_get(t - 3), w.unsafe_get(t - 8)),
          @simd.v128_xor(w.unsafe_get(t - 14), w.unsafe_get(t - 16)),
        )
        w.unsafe_set(t, rotl1_v(x))
      }
      let oa = va
      let ob = vb
      let oc = vc
      let od = vd
      let oe = ve
      for i in 0..<20 {
        let tmp = @simd.i32x4_add(
          @simd.i32x4_add(@simd.i32x4_add(rotl5_v(va), ch_v(vb, vc, vd)), ve),
          @simd.i32x4_add(w.unsafe_get(i), k0v),
        )
        ve = vd
        vd = vc
        vc = rotl30_v(vb)
        vb = va
        va = tmp
      }
      for i in 20..<40 {
        let tmp = @simd.i32x4_add(
          @simd.i32x4_add(
            @simd.i32x4_add(
              rotl5_v(va),
              @simd.v128_xor(@simd.v128_xor(vb, vc), vd),
            ),
            ve,
          ),
          @simd.i32x4_add(w.unsafe_get(i), k1v),
        )
        ve = vd
        vd = vc
        vc = rotl30_v(vb)
        vb = va
        va = tmp
      }
      for i in 40..<60 {
        let tmp = @simd.i32x4_add(
          @simd.i32x4_add(@simd.i32x4_add(rotl5_v(va), maj_v(vb, vc, vd)), ve),
          @simd.i32x4_add(w.unsafe_get(i), k2v),
        )
        ve = vd
        vd = vc
        vc = rotl30_v(vb)
        vb = va
        va = tmp
      }
      for i in 60..<80 {
        let tmp = @simd.i32x4_add(
          @simd.i32x4_add(
            @simd.i32x4_add(
              rotl5_v(va),
              @simd.v128_xor(@simd.v128_xor(vb, vc), vd),
            ),
            ve,
          ),
          @simd.i32x4_add(w.unsafe_get(i), k3v),
        )
        ve = vd
        vd = vc
        vc = rotl30_v(vb)
        vb = va
        va = tmp
      }
      va = @simd.v128_bitselect(@simd.i32x4_add(va, oa), oa, mask)
      vb = @simd.v128_bitselect(@simd.i32x4_add(vb, ob), ob, mask)
      vc = @simd.v128_bitselect(@simd.i32x4_add(vc, oc), oc, mask)
      vd = @simd.v128_bitselect(@simd.i32x4_add(vd, od), od, mask)
      ve = @simd.v128_bitselect(@simd.i32x4_add(ve, oe), oe, mask)
    }
    @simd.v128_store(hbuf, 0, va)
    @simd.v128_store(hbuf, 16, vb)
    @simd.v128_store(hbuf, 32, vc)
    @simd.v128_store(hbuf, 48, vd)
    @simd.v128_store(hbuf, 64, ve)
    for l in 0..<4 {
      let dbuf = FixedArray::make(digest_len_bytes, b'\x00')
      for k in 0..<5 {
        // SAFETY: `k` in `0..<5`, `l` in `0..<4` -> byte offset in `0..=76`, reads 4 B in 80 B `hbuf`.
        dbuf.unsafe_write_uint32_be(k * 4, read_u32_le_fa(hbuf, k * 16 + l * 4))
      }
      out[base_idx + l] = dbuf.unsafe_reinterpret_as_bytes()
    }
  }
  for j in (n / 4 * 4)..<n {
    out[j] = hash(inputs[j], simd=false)
  }
}
