///|
/// Builds an `i32x4` vector from four runtime `UInt32` lane values using only
/// inline hardware splat/replace-lane operations (no `v128.const` fallback call).
#cfg(any(target="native", target="wasm"))
#inline
fn vec4(a0 : UInt32, a1 : UInt32, a2 : UInt32, a3 : UInt32) -> V128 {
  let v = @simd.i32x4_splat(a0)
  let v = @simd.i32x4_replace_lane(v, a1, 1)
  let v = @simd.i32x4_replace_lane(v, a2, 2)
  @simd.i32x4_replace_lane(v, a3, 3)
}

///|
/// Rotates 32-bit lanes right by 16 bits using shifts on native targets.
#cfg(target="native")
#inline
fn rot16_v(a : V128) -> V128 {
  @simd.v128_or_(@simd.i32x4_shr_u(a, 16), @simd.i32x4_shl(a, 16))
}

///|
/// Rotates 32-bit lanes right by 16 bits using one byte shuffle on Wasm SIMD.
#cfg(target="wasm")
#inline
fn rot16_v(a : V128) -> V128 {
  @simd.i8x16_shuffle(
    a, a, 2, 3, 0, 1, 6, 7, 4, 5, 10, 11, 8, 9, 14, 15, 12, 13,
  )
}

///|
/// Rotates 32-bit lanes right by 12 bits using shifts.
#cfg(any(target="native", target="wasm"))
#inline
fn rot12_v(a : V128) -> V128 {
  @simd.v128_or_(@simd.i32x4_shr_u(a, 12), @simd.i32x4_shl(a, 20))
}

///|
/// Rotates 32-bit lanes right by 8 bits using shifts on native targets.
#cfg(target="native")
#inline
fn rot8_v(a : V128) -> V128 {
  @simd.v128_or_(@simd.i32x4_shr_u(a, 8), @simd.i32x4_shl(a, 24))
}

///|
/// Rotates 32-bit lanes right by 8 bits using one byte shuffle on Wasm SIMD.
#cfg(target="wasm")
#inline
fn rot8_v(a : V128) -> V128 {
  @simd.i8x16_shuffle(
    a, a, 1, 2, 3, 0, 5, 6, 7, 4, 9, 10, 11, 8, 13, 14, 15, 12,
  )
}

///|
/// Rotates 32-bit lanes right by 7 bits using shifts.
#cfg(any(target="native", target="wasm"))
#inline
fn rot7_v(a : V128) -> V128 {
  @simd.v128_or_(@simd.i32x4_shr_u(a, 7), @simd.i32x4_shl(a, 25))
}

///|
/// Rotates 32-bit lanes left by one lane using store/load forwarding on native
/// (avoids non-SSSE3 byte-shuffle scalar fallback).
#cfg(target="native")
#inline
fn lane_rotl1_v(v : V128, scratch : FixedArray[Byte]) -> V128 {
  @simd.v128_store(scratch, 0, v)
  @simd.v128_store(scratch, 16, v)
  @simd.v128_load(scratch, 4)
}

///|
/// Rotates 32-bit lanes left by one lane with one Wasm shuffle.
#cfg(target="wasm")
#inline
fn lane_rotl1_v(v : V128, scratch : FixedArray[Byte]) -> V128 {
  let _ = scratch
  @simd.i8x16_shuffle(
    v, v, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 0, 1, 2, 3,
  )
}

///|
/// Rotates 32-bit lanes left by two lanes on native targets.
#cfg(target="native")
#inline
fn lane_rotl2_v(v : V128, scratch : FixedArray[Byte]) -> V128 {
  @simd.v128_store(scratch, 0, v)
  @simd.v128_store(scratch, 16, v)
  @simd.v128_load(scratch, 8)
}

///|
/// Rotates 32-bit lanes left by two lanes with one Wasm shuffle.
#cfg(target="wasm")
#inline
fn lane_rotl2_v(v : V128, scratch : FixedArray[Byte]) -> V128 {
  let _ = scratch
  @simd.i8x16_shuffle(
    v, v, 8, 9, 10, 11, 12, 13, 14, 15, 0, 1, 2, 3, 4, 5, 6, 7,
  )
}

///|
/// Rotates 32-bit lanes left by three lanes on native targets.
#cfg(target="native")
#inline
fn lane_rotl3_v(v : V128, scratch : FixedArray[Byte]) -> V128 {
  @simd.v128_store(scratch, 0, v)
  @simd.v128_store(scratch, 16, v)
  @simd.v128_load(scratch, 12)
}

///|
/// Rotates 32-bit lanes left by three lanes with one Wasm shuffle.
#cfg(target="wasm")
#inline
fn lane_rotl3_v(v : V128, scratch : FixedArray[Byte]) -> V128 {
  let _ = scratch
  @simd.i8x16_shuffle(
    v, v, 12, 13, 14, 15, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11,
  )
}

///|
/// Flattens BLAKE3's seven 16-word message schedules for the row-SIMD loop.
#cfg(any(target="native", target="wasm"))
let msg_schedule_flat : FixedArray[Int32] = [
  0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 2, 6, 3, 10, 7, 0, 4, 13,
  1, 11, 12, 5, 9, 14, 15, 8, 3, 4, 10, 12, 13, 2, 7, 14, 6, 5, 9, 0, 11, 15, 8,
  1, 10, 7, 12, 9, 14, 3, 13, 15, 4, 0, 11, 2, 5, 8, 1, 6, 12, 13, 9, 11, 15, 10,
  14, 8, 7, 2, 5, 3, 0, 1, 6, 4, 9, 14, 11, 5, 8, 12, 15, 1, 13, 3, 0, 10, 2, 6,
  4, 7, 11, 15, 5, 0, 1, 9, 8, 6, 14, 10, 2, 12, 3, 4, 7, 13,
]

///|
/// Row-SIMD seven-round compression into pre-feed-forward `state` (16 words).
///
/// Layout: local `V128` registers `r0..r3` hold `state[0..4]`, `state[4..8]`,
/// `state[8..12]`, and `state[12..16]` (`i32x4` lanes), so each G mixing step
/// processes four columns (or, after rotating rows 1..3 left by 1..3 lanes,
/// four diagonals) of one compression in parallel. All mixing variables stay
/// in local `V128` values with no tuple or closure allocations. `cv` and `m`
/// are read-only and never modified. Adapted from upstream `rust_sse2.rs` and
/// `wasm32_simd.rs` `compress_pre` semantics.
#cfg(any(target="native", target="wasm"))
fn compress_pre_simd(
  cv : FixedArray[UInt32],
  m : FixedArray[UInt32],
  block_len : UInt32,
  counter : UInt64,
  flags : UInt32,
  state : FixedArray[UInt32],
) -> Unit {
  let scratch = FixedArray::make(32, b'\x00')
  let mut r0 = vec4(cv[0], cv[1], cv[2], cv[3])
  let mut r1 = vec4(cv[4], cv[5], cv[6], cv[7])
  let mut r2 = vec4(iv[0], iv[1], iv[2], iv[3])
  let mut r3 = vec4(
    counter.to_uint(),
    (counter >> 32).to_uint(),
    block_len,
    flags,
  )
  for round in 0..<7 {
    let base = round * 16
    let mx = vec4(
      m[msg_schedule_flat[base]],
      m[msg_schedule_flat[base + 2]],
      m[msg_schedule_flat[base + 4]],
      m[msg_schedule_flat[base + 6]],
    )
    let my = vec4(
      m[msg_schedule_flat[base + 1]],
      m[msg_schedule_flat[base + 3]],
      m[msg_schedule_flat[base + 5]],
      m[msg_schedule_flat[base + 7]],
    )
    r0 = @simd.i32x4_add(@simd.i32x4_add(r0, r1), mx)
    r3 = rot16_v(@simd.v128_xor(r3, r0))
    r2 = @simd.i32x4_add(r2, r3)
    r1 = rot12_v(@simd.v128_xor(r1, r2))
    r0 = @simd.i32x4_add(@simd.i32x4_add(r0, r1), my)
    r3 = rot8_v(@simd.v128_xor(r3, r0))
    r2 = @simd.i32x4_add(r2, r3)
    r1 = rot7_v(@simd.v128_xor(r1, r2))
    r1 = lane_rotl1_v(r1, scratch)
    r2 = lane_rotl2_v(r2, scratch)
    r3 = lane_rotl3_v(r3, scratch)
    let dx = vec4(
      m[msg_schedule_flat[base + 8]],
      m[msg_schedule_flat[base + 10]],
      m[msg_schedule_flat[base + 12]],
      m[msg_schedule_flat[base + 14]],
    )
    let dy = vec4(
      m[msg_schedule_flat[base + 9]],
      m[msg_schedule_flat[base + 11]],
      m[msg_schedule_flat[base + 13]],
      m[msg_schedule_flat[base + 15]],
    )
    r0 = @simd.i32x4_add(@simd.i32x4_add(r0, r1), dx)
    r3 = rot16_v(@simd.v128_xor(r3, r0))
    r2 = @simd.i32x4_add(r2, r3)
    r1 = rot12_v(@simd.v128_xor(r1, r2))
    r0 = @simd.i32x4_add(@simd.i32x4_add(r0, r1), dy)
    r3 = rot8_v(@simd.v128_xor(r3, r0))
    r2 = @simd.i32x4_add(r2, r3)
    r1 = rot7_v(@simd.v128_xor(r1, r2))
    r1 = lane_rotl3_v(r1, scratch)
    r2 = lane_rotl2_v(r2, scratch)
    r3 = lane_rotl1_v(r3, scratch)
  }
  state[0] = @simd.i32x4_extract_lane(r0, 0)
  state[1] = @simd.i32x4_extract_lane(r0, 1)
  state[2] = @simd.i32x4_extract_lane(r0, 2)
  state[3] = @simd.i32x4_extract_lane(r0, 3)
  state[4] = @simd.i32x4_extract_lane(r1, 0)
  state[5] = @simd.i32x4_extract_lane(r1, 1)
  state[6] = @simd.i32x4_extract_lane(r1, 2)
  state[7] = @simd.i32x4_extract_lane(r1, 3)
  state[8] = @simd.i32x4_extract_lane(r2, 0)
  state[9] = @simd.i32x4_extract_lane(r2, 1)
  state[10] = @simd.i32x4_extract_lane(r2, 2)
  state[11] = @simd.i32x4_extract_lane(r2, 3)
  state[12] = @simd.i32x4_extract_lane(r3, 0)
  state[13] = @simd.i32x4_extract_lane(r3, 1)
  state[14] = @simd.i32x4_extract_lane(r3, 2)
  state[15] = @simd.i32x4_extract_lane(r3, 3)
}

///|
/// Applies one G mixing function at fixed indices `a,b,c,d` of a 16-vector state
/// where each `i32x4` lane belongs to an independent compression instance.
#cfg(any(target="native", target="wasm"))
#inline
fn g4(
  v : FixedArray[V128],
  a : Int32,
  b : Int32,
  c : Int32,
  d : Int32,
  x : V128,
  y : V128,
) -> Unit {
  v[a] = @simd.i32x4_add(@simd.i32x4_add(v[a], v[b]), x)
  v[d] = rot16_v(@simd.v128_xor(v[d], v[a]))
  v[c] = @simd.i32x4_add(v[c], v[d])
  v[b] = rot12_v(@simd.v128_xor(v[b], v[c]))
  v[a] = @simd.i32x4_add(@simd.i32x4_add(v[a], v[b]), y)
  v[d] = rot8_v(@simd.v128_xor(v[d], v[a]))
  v[c] = @simd.i32x4_add(v[c], v[d])
  v[b] = rot7_v(@simd.v128_xor(v[b], v[c]))
}

///|
/// Runs one transposed-layout BLAKE3 round on `v` using transposed message `m`
/// and constant schedule indices `s0..s15`.
#cfg(any(target="native", target="wasm"))
#inline
fn round4(
  v : FixedArray[V128],
  m : FixedArray[V128],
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
  g4(v, 0, 4, 8, 12, m[s0], m[s1])
  g4(v, 1, 5, 9, 13, m[s2], m[s3])
  g4(v, 2, 6, 10, 14, m[s4], m[s5])
  g4(v, 3, 7, 11, 15, m[s6], m[s7])
  g4(v, 0, 5, 10, 15, m[s8], m[s9])
  g4(v, 1, 6, 11, 12, m[s10], m[s11])
  g4(v, 2, 7, 8, 13, m[s12], m[s13])
  g4(v, 3, 4, 9, 14, m[s14], m[s15])
}

///|
/// Four-way parallel BLAKE3 compression adapted from upstream `hash4`.
///
/// Each `i32x4` lane `k` (0..3) belongs to instance `k` and `m[w]` holds word `w`
/// of all four instances in lanes 0..3 (built directly by four little-endian
/// word loads per message word rather than shuffle-based transpose, avoiding
/// non-SSSE3 byte-shuffle fallbacks on native). Instance `k` reads its `blocks`
/// message blocks of `block_len` bytes (stored at 64-byte spacing) at
/// `base + k * stride + b * 64` inside `data` (caller guarantees every 4-byte
/// word load lies inside `data.length()` and `blocks >= 1`).
///
/// `cv_init` supplies the 8 starting chaining-value words for all four lanes;
/// words 8..11 of compression state use `iv[0..4]`. Lane `k` uses counter
/// `counter + k` when `increment_counter` is true and `counter` otherwise; that
/// counter stays fixed across all `blocks` blocks. When `xof` is false, writes
/// four 32-byte chaining values at `out[out_off + k*32]` and updates chaining
/// values between blocks. When `xof` is true, writes four full 64-byte XOF
/// output blocks at `out[out_off + k*64]` using all 16 feed-forward words with
/// `cv_init` as input CV. Caller guarantees sufficient `out` capacity.
#cfg(any(target="native", target="wasm"))
fn hash4_simd(
  data : BytesView,
  base : Int32,
  stride : Int32,
  blocks : Int32,
  block_len : UInt32,
  cv_init : FixedArray[UInt32],
  counter : UInt64,
  increment_counter : Bool,
  flags : UInt32,
  flags_start : UInt32,
  flags_end : UInt32,
  xof : Bool,
  out : FixedArray[Byte],
  out_off : Int32,
) -> Unit {
  let zero = @simd.i32x4_splat(0U)
  let m : FixedArray[V128] = FixedArray::make(16, zero)
  let v : FixedArray[V128] = FixedArray::make(16, zero)
  let h : FixedArray[V128] = FixedArray::make(8, zero)
  for i in 0..<8 {
    h[i] = @simd.i32x4_splat(cv_init[i])
  }
  let buf : Bytes = data.data()
  let origin = data.start_offset() + base
  let c0 = counter
  let c1 = counter + 1UL
  let c2 = counter + 2UL
  let c3 = counter + 3UL
  let counter_lo = if increment_counter {
    vec4(c0.to_uint(), c1.to_uint(), c2.to_uint(), c3.to_uint())
  } else {
    @simd.i32x4_splat(c0.to_uint())
  }
  let counter_hi = if increment_counter {
    vec4(
      (c0 >> 32).to_uint(),
      (c1 >> 32).to_uint(),
      (c2 >> 32).to_uint(),
      (c3 >> 32).to_uint(),
    )
  } else {
    @simd.i32x4_splat((c0 >> 32).to_uint())
  }
  let block_len_vec = @simd.i32x4_splat(block_len)
  for b in 0..<blocks {
    let mut block_flags = flags
    if b == 0 {
      block_flags = block_flags | flags_start
    }
    if b + 1 == blocks {
      block_flags = block_flags | flags_end
    }
    let block_off = origin + b * block_len_bytes
    if stride == 0 {
      for w in 0..<16 {
        m[w] = @simd.i32x4_splat(buf.unsafe_read_uint32_le(block_off + w * 4))
      }
    } else {
      for w in 0..<16 {
        let off = block_off + w * 4
        m[w] = vec4(
          buf.unsafe_read_uint32_le(off),
          buf.unsafe_read_uint32_le(off + stride),
          buf.unsafe_read_uint32_le(off + stride * 2),
          buf.unsafe_read_uint32_le(off + stride * 3),
        )
      }
    }
    for i in 0..<8 {
      v[i] = h[i]
    }
    v[8] = @simd.i32x4_splat(iv[0])
    v[9] = @simd.i32x4_splat(iv[1])
    v[10] = @simd.i32x4_splat(iv[2])
    v[11] = @simd.i32x4_splat(iv[3])
    v[12] = counter_lo
    v[13] = counter_hi
    v[14] = block_len_vec
    v[15] = @simd.i32x4_splat(block_flags)
    round4(v, m, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15)
    round4(v, m, 2, 6, 3, 10, 7, 0, 4, 13, 1, 11, 12, 5, 9, 14, 15, 8)
    round4(v, m, 3, 4, 10, 12, 13, 2, 7, 14, 6, 5, 9, 0, 11, 15, 8, 1)
    round4(v, m, 10, 7, 12, 9, 14, 3, 13, 15, 4, 0, 11, 2, 5, 8, 1, 6)
    round4(v, m, 12, 13, 9, 11, 15, 10, 14, 8, 7, 2, 5, 3, 0, 1, 6, 4)
    round4(v, m, 9, 14, 11, 5, 8, 12, 15, 1, 13, 3, 0, 10, 2, 6, 4, 7)
    round4(v, m, 11, 15, 5, 0, 1, 9, 8, 6, 14, 10, 2, 12, 3, 4, 7, 13)
    if !xof {
      for i in 0..<8 {
        h[i] = @simd.v128_xor(v[i], v[i + 8])
      }
    }
  }
  if xof {
    for i in 0..<8 {
      m[i] = @simd.v128_xor(v[i], v[i + 8])
      m[i + 8] = @simd.v128_xor(v[i + 8], h[i])
    }
    let tmp = FixedArray::make(16 * 16, b'\x00')
    for w in 0..<16 {
      @simd.v128_store(tmp, w * 16, m[w])
    }
    let tb : Bytes = tmp.unsafe_reinterpret_as_bytes()
    for k in 0..<4 {
      for w in 0..<16 {
        out.unsafe_write_uint32_le(
          out_off + k * 64 + w * 4,
          tb.unsafe_read_uint32_le(w * 16 + k * 4),
        )
      }
    }
  } else {
    let tmp = FixedArray::make(8 * 16, b'\x00')
    for w in 0..<8 {
      @simd.v128_store(tmp, w * 16, h[w])
    }
    let tb : Bytes = tmp.unsafe_reinterpret_as_bytes()
    for k in 0..<4 {
      for w in 0..<8 {
        out.unsafe_write_uint32_le(
          out_off + k * 32 + w * 4,
          tb.unsafe_read_uint32_le(w * 16 + k * 4),
        )
      }
    }
  }
}
