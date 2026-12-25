///|
/// Builds an `i32x4` vector from four `UInt32` lane values using splat and
/// constant-lane replacement (SSE2 `movd`/`pshufd`/`pinsrw` on x86, no byte shuffle).
///
/// Lane indices passed to `i32x4_replace_lane` are literal `1`, `2`, `3` because
/// Wasm `i32x4.replace_lane` requires an immediate lane operand.
#cfg(any(target="native", target="wasm"))
#inline
fn vec4(a0 : UInt32, a1 : UInt32, a2 : UInt32, a3 : UInt32) -> V128 {
  let v = @simd.i32x4_splat(a0)
  let v = @simd.i32x4_replace_lane(v, a1, 1)
  let v = @simd.i32x4_replace_lane(v, a2, 2)
  @simd.i32x4_replace_lane(v, a3, 3)
}

///|
/// Rotates all four 32-bit lanes of `x` left by `s` bits (`1 <= s <= 31`).
///
/// Uses lane-local `i32x4_shl`, `i32x4_shr_u`, and `v128_or_` (pure SSE2 on
/// native, `i32x4.shl`/`shr_u` on Wasm SIMD); never crosses lane boundaries.
#cfg(any(target="native", target="wasm"))
#inline
fn rotl_v(x : V128, s : Int32) -> V128 {
  @simd.v128_or_(@simd.i32x4_shl(x, s), @simd.i32x4_shr_u(x, 32 - s))
}

///|
/// Vectorized 4-lane MD5 `FF` round step across four independent messages.
///
/// Each lane computes ``F(v, w, z) = z ^ (v & (w ^ z))`` independently and returns
/// `v + rotl_v(u + bool + m + splat(k), s)` as a single `V128` value with
/// `#inline`. Pure lane-local `i32x4` arithmetic/bitwise operations: no
/// cross-lane shuffles, no `i8x16_shuffle`/`swizzle`, no heap allocation.
#cfg(any(target="native", target="wasm"))
#inline
fn op_fv(
  u : V128,
  v : V128,
  w : V128,
  z : V128,
  m : V128,
  k : UInt32,
  s : Int32,
) -> V128 {
  let t = @simd.i32x4_add(
    u,
    @simd.i32x4_add(
      @simd.v128_xor(z, @simd.v128_and_(v, @simd.v128_xor(w, z))),
      @simd.i32x4_add(m, @simd.i32x4_splat(k)),
    ),
  )
  @simd.i32x4_add(v, rotl_v(t, s))
}

///|
/// Vectorized 4-lane MD5 `GG` round step across four independent messages.
///
/// Each lane computes ``G(v, w, z) = w ^ (z & (v ^ w))`` independently and returns
/// `v + rotl_v(u + bool + m + splat(k), s)` as a single `V128` value with
/// `#inline`. Pure lane-local `i32x4` arithmetic/bitwise operations: no
/// cross-lane shuffles, no `i8x16_shuffle`/`swizzle`, no heap allocation.
#cfg(any(target="native", target="wasm"))
#inline
fn op_gv(
  u : V128,
  v : V128,
  w : V128,
  z : V128,
  m : V128,
  k : UInt32,
  s : Int32,
) -> V128 {
  let t = @simd.i32x4_add(
    u,
    @simd.i32x4_add(
      @simd.v128_xor(w, @simd.v128_and_(z, @simd.v128_xor(v, w))),
      @simd.i32x4_add(m, @simd.i32x4_splat(k)),
    ),
  )
  @simd.i32x4_add(v, rotl_v(t, s))
}

///|
/// Vectorized 4-lane MD5 `HH` round step across four independent messages.
///
/// Each lane computes ``H(v, w, z) = v ^ w ^ z`` independently and returns
/// `v + rotl_v(u + bool + m + splat(k), s)` as a single `V128` value with
/// `#inline`. Pure lane-local `i32x4` arithmetic/bitwise operations: no
/// cross-lane shuffles, no `i8x16_shuffle`/`swizzle`, no heap allocation.
#cfg(any(target="native", target="wasm"))
#inline
fn op_hv(
  u : V128,
  v : V128,
  w : V128,
  z : V128,
  m : V128,
  k : UInt32,
  s : Int32,
) -> V128 {
  let t = @simd.i32x4_add(
    u,
    @simd.i32x4_add(
      @simd.v128_xor(@simd.v128_xor(v, w), z),
      @simd.i32x4_add(m, @simd.i32x4_splat(k)),
    ),
  )
  @simd.i32x4_add(v, rotl_v(t, s))
}

///|
/// Vectorized 4-lane MD5 `II` round step across four independent messages.
///
/// Each lane computes ``I(v, w, z) = w ^ (v | ~z)`` independently and returns
/// `v + rotl_v(u + bool + m + splat(k), s)` as a single `V128` value with
/// `#inline`. Pure lane-local `i32x4` arithmetic/bitwise operations: no
/// cross-lane shuffles, no `i8x16_shuffle`/`swizzle`, no heap allocation.
#cfg(any(target="native", target="wasm"))
#inline
fn op_iv(
  u : V128,
  v : V128,
  w : V128,
  z : V128,
  m : V128,
  k : UInt32,
  s : Int32,
) -> V128 {
  let t = @simd.i32x4_add(
    u,
    @simd.i32x4_add(
      @simd.v128_xor(w, @simd.v128_or_(v, @simd.v128_not(z))),
      @simd.i32x4_add(m, @simd.i32x4_splat(k)),
    ),
  )
  @simd.i32x4_add(v, rotl_v(t, s))
}

///|
/// Compresses one 64-byte block for four independent MD5 streams in parallel
/// using vertical `i32x4` lanes and writes back `(st + working)` feed-forward.
///
/// Lane organization ported from `ashbob999/md5-simd` (`md5-simd.h` `state[4]`
/// and `md5-simd.cpp` `transform`/`decode`): this is structure-of-arrays across
/// messages, where `st[0]` holds the four `a` states, `st[1]` the four `b`
/// states, `st[2]` the four `c` states, `st[3]` the four `d` states, and
/// `xs[k]` holds little-endian message word `k` of the four messages in lanes
/// `0..3` (`xs[k]` lane `l` = `m_l[k]`). Lane `l` of the result is the 16-byte
/// digest state `(st[0][l], st[1][l], st[2][l], st[3][l])`.
///
/// All 64 rounds are fully unrolled over local `V128` values and `FixedArray`
/// slots. Zero heap allocations occur in this function. Caller guarantees
/// `st.length() == 4` and `xs.length() == 16`. Any initial `st` (including
/// non-IV states) is accepted.
#cfg(any(target="native", target="wasm"))
fn compress4_simd_into(st : FixedArray[V128], xs : FixedArray[V128]) -> Unit {
  let x0 = xs.unsafe_get(0)
  let x1 = xs.unsafe_get(1)
  let x2 = xs.unsafe_get(2)
  let x3 = xs.unsafe_get(3)
  let x4 = xs.unsafe_get(4)
  let x5 = xs.unsafe_get(5)
  let x6 = xs.unsafe_get(6)
  let x7 = xs.unsafe_get(7)
  let x8 = xs.unsafe_get(8)
  let x9 = xs.unsafe_get(9)
  let x10 = xs.unsafe_get(10)
  let x11 = xs.unsafe_get(11)
  let x12 = xs.unsafe_get(12)
  let x13 = xs.unsafe_get(13)
  let x14 = xs.unsafe_get(14)
  let x15 = xs.unsafe_get(15)
  let s0 = st.unsafe_get(0)
  let s1 = st.unsafe_get(1)
  let s2 = st.unsafe_get(2)
  let s3 = st.unsafe_get(3)
  let mut a = s0
  let mut b = s1
  let mut c = s2
  let mut d = s3
  a = op_fv(a, b, c, d, x0, 0xd76aa478U, 7)
  d = op_fv(d, a, b, c, x1, 0xe8c7b756U, 12)
  c = op_fv(c, d, a, b, x2, 0x242070dbU, 17)
  b = op_fv(b, c, d, a, x3, 0xc1bdceeeU, 22)
  a = op_fv(a, b, c, d, x4, 0xf57c0fafU, 7)
  d = op_fv(d, a, b, c, x5, 0x4787c62aU, 12)
  c = op_fv(c, d, a, b, x6, 0xa8304613U, 17)
  b = op_fv(b, c, d, a, x7, 0xfd469501U, 22)
  a = op_fv(a, b, c, d, x8, 0x698098d8U, 7)
  d = op_fv(d, a, b, c, x9, 0x8b44f7afU, 12)
  c = op_fv(c, d, a, b, x10, 0xffff5bb1U, 17)
  b = op_fv(b, c, d, a, x11, 0x895cd7beU, 22)
  a = op_fv(a, b, c, d, x12, 0x6b901122U, 7)
  d = op_fv(d, a, b, c, x13, 0xfd987193U, 12)
  c = op_fv(c, d, a, b, x14, 0xa679438eU, 17)
  b = op_fv(b, c, d, a, x15, 0x49b40821U, 22)
  a = op_gv(a, b, c, d, x1, 0xf61e2562U, 5)
  d = op_gv(d, a, b, c, x6, 0xc040b340U, 9)
  c = op_gv(c, d, a, b, x11, 0x265e5a51U, 14)
  b = op_gv(b, c, d, a, x0, 0xe9b6c7aaU, 20)
  a = op_gv(a, b, c, d, x5, 0xd62f105dU, 5)
  d = op_gv(d, a, b, c, x10, 0x02441453U, 9)
  c = op_gv(c, d, a, b, x15, 0xd8a1e681U, 14)
  b = op_gv(b, c, d, a, x4, 0xe7d3fbc8U, 20)
  a = op_gv(a, b, c, d, x9, 0x21e1cde6U, 5)
  d = op_gv(d, a, b, c, x14, 0xc33707d6U, 9)
  c = op_gv(c, d, a, b, x3, 0xf4d50d87U, 14)
  b = op_gv(b, c, d, a, x8, 0x455a14edU, 20)
  a = op_gv(a, b, c, d, x13, 0xa9e3e905U, 5)
  d = op_gv(d, a, b, c, x2, 0xfcefa3f8U, 9)
  c = op_gv(c, d, a, b, x7, 0x676f02d9U, 14)
  b = op_gv(b, c, d, a, x12, 0x8d2a4c8aU, 20)
  a = op_hv(a, b, c, d, x5, 0xfffa3942U, 4)
  d = op_hv(d, a, b, c, x8, 0x8771f681U, 11)
  c = op_hv(c, d, a, b, x11, 0x6d9d6122U, 16)
  b = op_hv(b, c, d, a, x14, 0xfde5380cU, 23)
  a = op_hv(a, b, c, d, x1, 0xa4beea44U, 4)
  d = op_hv(d, a, b, c, x4, 0x4bdecfa9U, 11)
  c = op_hv(c, d, a, b, x7, 0xf6bb4b60U, 16)
  b = op_hv(b, c, d, a, x10, 0xbebfbc70U, 23)
  a = op_hv(a, b, c, d, x13, 0x289b7ec6U, 4)
  d = op_hv(d, a, b, c, x0, 0xeaa127faU, 11)
  c = op_hv(c, d, a, b, x3, 0xd4ef3085U, 16)
  b = op_hv(b, c, d, a, x6, 0x04881d05U, 23)
  a = op_hv(a, b, c, d, x9, 0xd9d4d039U, 4)
  d = op_hv(d, a, b, c, x12, 0xe6db99e5U, 11)
  c = op_hv(c, d, a, b, x15, 0x1fa27cf8U, 16)
  b = op_hv(b, c, d, a, x2, 0xc4ac5665U, 23)
  a = op_iv(a, b, c, d, x0, 0xf4292244U, 6)
  d = op_iv(d, a, b, c, x7, 0x432aff97U, 10)
  c = op_iv(c, d, a, b, x14, 0xab9423a7U, 15)
  b = op_iv(b, c, d, a, x5, 0xfc93a039U, 21)
  a = op_iv(a, b, c, d, x12, 0x655b59c3U, 6)
  d = op_iv(d, a, b, c, x3, 0x8f0ccc92U, 10)
  c = op_iv(c, d, a, b, x10, 0xffeff47dU, 15)
  b = op_iv(b, c, d, a, x1, 0x85845dd1U, 21)
  a = op_iv(a, b, c, d, x8, 0x6fa87e4fU, 6)
  d = op_iv(d, a, b, c, x15, 0xfe2ce6e0U, 10)
  c = op_iv(c, d, a, b, x6, 0xa3014314U, 15)
  b = op_iv(b, c, d, a, x13, 0x4e0811a1U, 21)
  a = op_iv(a, b, c, d, x4, 0xf7537e82U, 6)
  d = op_iv(d, a, b, c, x11, 0xbd3af235U, 10)
  c = op_iv(c, d, a, b, x2, 0x2ad7d2bbU, 15)
  b = op_iv(b, c, d, a, x9, 0xeb86d391U, 21)
  st.unsafe_set(0, @simd.i32x4_add(s0, a))
  st.unsafe_set(1, @simd.i32x4_add(s1, b))
  st.unsafe_set(2, @simd.i32x4_add(s2, c))
  st.unsafe_set(3, @simd.i32x4_add(s3, d))
}

///|
/// Fills `out` with MD5 digests of `inputs` using 4-lane `V128` multi-buffer
/// hashing for full groups of 4 messages and scalar hashing for the remainder.
///
/// Caller guarantees `out.length() == inputs.length()` and `native`/`wasm`
/// target. Consecutive group `g` packs `inputs[4*g + l]` into lane `l` for
/// `l = 0, 1, 2, 3` (the upstream `HASH_COUNT = 4` SSE lane order). Messages
/// may have arbitrary unequal byte lengths and unaligned view offsets.
///
/// Unequal-length and padding handling:
/// - Per lane `l`, `fl_l = len_l / 64`, `rem_l = len_l % 64`, and padded block
///   count `nb_l = fl_l + 1` when `rem_l < 56` else `fl_l + 2`.
/// - Common full data blocks `b < min_full` load 16 words directly from the four
///   borrowed views via `vec4(read_u32_le_bytes(...))` and use unmasked
///   feed-forward (all lanes are active because `b < min_full < min_nb`).
/// - Remaining blocks `min_full <= b < max_nb` stage each active lane's 16 words
///   into `xbuf` at byte offsets `k*16 + l*4` (full data blocks read directly
///   from the view; first/second padding blocks are built in `pad_block` with
///   `0x80` at `rem_l`, zero fill, and the 64-bit little-endian bit length at
///   bytes `56..64` when that block holds the length field). `xs[k]` is then
///   loaded with `v128_load(xbuf, k*16)`. Inactive lanes (`b >= nb_l`) are
///   skipped during staging and their post-compression values discarded by
///   `v128_bitselect(new, prev, mask)` with `mask = i32x4_lt_s(splat(b),
///   nblocks_vec)`, which freezes their chaining state exactly.
///
/// Bounds and allocation safety:
/// - Every view word read has `b < fulls[l]` (so `b*64 + k*4 + 4 <= lens[l]`)
///   and therefore stays inside `[start_offset(), start_offset() + length())`
///   of that view's backing `Bytes`.
/// - `xbuf` is 256 bytes and all `unsafe_write_uint32_le` offsets
///   `k*16 + l*4` and `v128_load` offsets `k*16` with `0 <= k < 16`,
///   `0 <= l < 4` stay inside `0..<256` and are multiples of 4.
/// - `pad_block` is 64 bytes, `rem` is in `0..<64` so byte `rem` is valid, and
///   bit-length writes at `56` and `60` are in bounds.
/// - All scratch arrays are allocated once before the group loop. The block
///   loop performs zero heap allocations and no tuple-returning calls; the
///   only allocation after each group's block loop is one fresh 16-byte
///   `FixedArray[Byte]` per output digest (`lane_digest_bytes` reinterprets that
///   single array as `Bytes` without a second buffer copy).
///   The final `n % 4` inputs are hashed scalarly into `out`.
#cfg(any(target="native", target="wasm"))
fn hash_many_simd_fill(inputs : Array[BytesView], out : Array[Bytes]) -> Unit {
  let n = inputs.length()
  let groups = n / 4
  let zero_v = @simd.i32x4_splat(0U)
  let xs = FixedArray::make(16, zero_v)
  let st = FixedArray::make(4, zero_v)
  let xbuf = FixedArray::make(256, b'\x00')
  let pad_block = FixedArray::make(BLOCK_BYTES, b'\x00')
  let pad_bytes = pad_block.unsafe_reinterpret_as_bytes()
  let srcs = FixedArray::make(4, b"")
  let starts = FixedArray::make(4, 0)
  let lens = FixedArray::make(4, 0)
  let fulls = FixedArray::make(4, 0)
  let rems = FixedArray::make(4, 0)
  let nblocks = FixedArray::make(4, 0)
  for g in 0..<groups {
    let base_idx = g * 4
    for l in 0..<4 {
      let v = inputs[base_idx + l]
      let ln = v.length()
      let fl = ln / BLOCK_BYTES
      let rm = ln - fl * BLOCK_BYTES
      srcs.unsafe_set(l, v.data())
      starts.unsafe_set(l, v.start_offset())
      lens.unsafe_set(l, ln)
      fulls.unsafe_set(l, fl)
      rems.unsafe_set(l, rm)
      nblocks.unsafe_set(l, fl + (if rm < 56 { 1 } else { 2 }))
    }
    let mut min_full = fulls.unsafe_get(0)
    let mut min_nb = nblocks.unsafe_get(0)
    let mut max_nb = min_nb
    for l in 1..<4 {
      let fl = fulls.unsafe_get(l)
      if fl < min_full {
        min_full = fl
      }
      let nb = nblocks.unsafe_get(l)
      if nb < min_nb {
        min_nb = nb
      }
      if nb > max_nb {
        max_nb = nb
      }
    }
    let nblocks_vec = vec4(
      nblocks.unsafe_get(0).reinterpret_as_uint(),
      nblocks.unsafe_get(1).reinterpret_as_uint(),
      nblocks.unsafe_get(2).reinterpret_as_uint(),
      nblocks.unsafe_get(3).reinterpret_as_uint(),
    )
    st.unsafe_set(0, @simd.i32x4_splat(IV_A))
    st.unsafe_set(1, @simd.i32x4_splat(IV_B))
    st.unsafe_set(2, @simd.i32x4_splat(IV_C))
    st.unsafe_set(3, @simd.i32x4_splat(IV_D))
    for b in 0..<max_nb {
      if b < min_full {
        // SAFETY: `b < min_full <= fulls[l]` so `b*64 + k*4 + 4 <= lens[l]`
        // and `starts[l] + lens[l] <= srcs[l].length()`.
        let o0 = starts.unsafe_get(0) + b * BLOCK_BYTES
        let o1 = starts.unsafe_get(1) + b * BLOCK_BYTES
        let o2 = starts.unsafe_get(2) + b * BLOCK_BYTES
        let o3 = starts.unsafe_get(3) + b * BLOCK_BYTES
        let s0 = srcs.unsafe_get(0)
        let s1 = srcs.unsafe_get(1)
        let s2 = srcs.unsafe_get(2)
        let s3 = srcs.unsafe_get(3)
        for k in 0..<16 {
          let ko = k * 4
          xs.unsafe_set(
            k,
            vec4(
              read_u32_le_bytes(s0, o0 + ko),
              read_u32_le_bytes(s1, o1 + ko),
              read_u32_le_bytes(s2, o2 + ko),
              read_u32_le_bytes(s3, o3 + ko),
            ),
          )
        }
        compress4_simd_into(st, xs)
      } else {
        for l in 0..<4 {
          if b < nblocks.unsafe_get(l) {
            let fl = fulls.unsafe_get(l)
            if b < fl {
              // SAFETY: `b < fl` implies `b*64 + k*4 + 4 <= lens[l]` for `k < 16`.
              let src = srcs.unsafe_get(l)
              let base_off = starts.unsafe_get(l) + b * BLOCK_BYTES
              for k in 0..<16 {
                xbuf.unsafe_write_uint32_le(
                  k * 16 + l * 4,
                  read_u32_le_bytes(src, base_off + k * 4),
                )
              }
            } else {
              pad_block.fill(b'\x00')
              let u = lens.unsafe_get(l).reinterpret_as_uint()
              if b == fl {
                let rm = rems.unsafe_get(l)
                // SAFETY: `0 <= rm < 64` and `fl*64 + rm == ln`, so the copy
                // stays within `[start_offset(), start_offset() + ln)` and
                // `pad_block[0..<64]`, with `rm` a valid byte index.
                if rm > 0 {
                  pad_block.blit_from_bytes(
                    0,
                    srcs.unsafe_get(l),
                    starts.unsafe_get(l) + fl * BLOCK_BYTES,
                    rm,
                  )
                }
                pad_block.unsafe_set(rm, b'\x80')
                if rm < 56 {
                  pad_block.unsafe_write_uint32_le(56, u << 3)
                  pad_block.unsafe_write_uint32_le(60, u >> 29)
                }
              } else {
                pad_block.unsafe_write_uint32_le(56, u << 3)
                pad_block.unsafe_write_uint32_le(60, u >> 29)
              }
              for k in 0..<16 {
                xbuf.unsafe_write_uint32_le(
                  k * 16 + l * 4,
                  read_u32_le_bytes(pad_bytes, k * 4),
                )
              }
            }
          }
        }
        for k in 0..<16 {
          xs.unsafe_set(k, @simd.v128_load(xbuf, k * 16))
        }
        let pa = st.unsafe_get(0)
        let pb = st.unsafe_get(1)
        let pc = st.unsafe_get(2)
        let pd = st.unsafe_get(3)
        compress4_simd_into(st, xs)
        if b >= min_nb {
          let mask = @simd.i32x4_lt_s(
            @simd.i32x4_splat(b.reinterpret_as_uint()),
            nblocks_vec,
          )
          st.unsafe_set(0, @simd.v128_bitselect(st.unsafe_get(0), pa, mask))
          st.unsafe_set(1, @simd.v128_bitselect(st.unsafe_get(1), pb, mask))
          st.unsafe_set(2, @simd.v128_bitselect(st.unsafe_get(2), pc, mask))
          st.unsafe_set(3, @simd.v128_bitselect(st.unsafe_get(3), pd, mask))
        }
      }
    }
    out[base_idx] = lane_digest_bytes(
      @simd.i32x4_extract_lane(st.unsafe_get(0), 0),
      @simd.i32x4_extract_lane(st.unsafe_get(1), 0),
      @simd.i32x4_extract_lane(st.unsafe_get(2), 0),
      @simd.i32x4_extract_lane(st.unsafe_get(3), 0),
    )
    out[base_idx + 1] = lane_digest_bytes(
      @simd.i32x4_extract_lane(st.unsafe_get(0), 1),
      @simd.i32x4_extract_lane(st.unsafe_get(1), 1),
      @simd.i32x4_extract_lane(st.unsafe_get(2), 1),
      @simd.i32x4_extract_lane(st.unsafe_get(3), 1),
    )
    out[base_idx + 2] = lane_digest_bytes(
      @simd.i32x4_extract_lane(st.unsafe_get(0), 2),
      @simd.i32x4_extract_lane(st.unsafe_get(1), 2),
      @simd.i32x4_extract_lane(st.unsafe_get(2), 2),
      @simd.i32x4_extract_lane(st.unsafe_get(3), 2),
    )
    out[base_idx + 3] = lane_digest_bytes(
      @simd.i32x4_extract_lane(st.unsafe_get(0), 3),
      @simd.i32x4_extract_lane(st.unsafe_get(1), 3),
      @simd.i32x4_extract_lane(st.unsafe_get(2), 3),
      @simd.i32x4_extract_lane(st.unsafe_get(3), 3),
    )
  }
  for i in (groups * 4)..<n {
    out[i] = hash_scalar_one(inputs[i])
  }
}
