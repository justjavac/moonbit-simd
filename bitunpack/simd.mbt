// Target-gated to `native` and `wasm` via `moon.pkg` `options(targets)`.

///|
/// Minimum `count` for which `simd=true` selects the V128 slot kernel on
/// `native` and `wasm` (for non-byte-aligned-eligible widths). Below 64 values
/// per-call vector setup and lane scatter overhead dominate.
const MIN_SIMD_COUNT : Int32 = 64

///|
/// Number of values per bit-alignment period (`cycle = 8 / gcd(bit_width, 8)`):
/// smallest `cycle` such that `cycle * bit_width` is a whole number of bytes.
///
/// - `bit_width % 8 == 0` -> `cycle = 1` (every value starts on a byte)
/// - `bit_width % 8 == 4` -> `cycle = 2` (`2 * bit_width` divisible by 8)
/// - `bit_width % 8` in `{2, 6}` -> `cycle = 4`
/// - `bit_width` odd -> `cycle = 8` (`cycle <= 8` so scatter stride stays small)
#inline
fn slot_cycle(bit_width : Int32) -> Int32 {
  match bit_width & 7 {
    0 => 1
    4 => 2
    2 | 6 => 4
    _ => 8
  }
}

///|
/// V128 cycle-slot unpacking kernel for `bit_width` in `1..=32` (caller passes
/// non-`{8,16,32}` widths from `unpack_impl`, though correct for all `1..=32`).
///
/// Ports Arrow `bpacking` LSB-first word extraction semantics into portable
/// SSE2/Wasm-baseline `V128` operations without SSSE3/AVX shuffle or per-lane
/// variable shifts. Each block of `cycle` values spans exactly `stride =
/// cycle * bit_width / 8` whole bytes. For slot `s` (`0 <= s < cycle`) within
/// block `b` (byte base `b * stride` relative to view start), the value sits at
/// bit `s * bit_width` inside the block: byte offset `byte_s = (s*bit_width)>>3`
/// and shift `shift_s = (s*bit_width)&7` in `0..7`, BOTH constant across all
/// blocks `b`. Thus lanes represent 4 consecutive blocks `b, b+1, b+2, b+3`
/// (`i64x2` pairs `v0` for lanes 0..1 and `v1` for lanes 2..3), all shifted by
/// the SAME uniform scalar `shift_s` via `i64x2_shr_u` and masked by `mask_vec`.
/// A byte-aligned `u64` window needs at most `shift_s + bit_width <= 39` bits,
/// so the value never straddles its `u64` window.
///
/// Vector loop guard proof (per slot `s`): `b` starts at 0, steps by 4, and stops
/// at `b == b_vec_end` (a multiple of 4). For non-zero `b_vec_end`, `cap_b >= 0`
/// and `b` only takes values in `0, 4, ..., (cap_b/4)*4 <= cap_b`. `cap_b <=
/// last_b_start = avail/stride - 3` with `avail = need - byte_s - 8 >= 0` implies
/// `(b + 3)*stride + byte_s + 8 <= need`, so all four `u64` windows at backing
/// positions `view_base + (b+l)*stride + byte_s` (`l = 0..3`) read only bytes
/// strictly inside `[view_base, view_base + need)`. Also `cap_b <= num_blocks - 4`
/// implies `out_base + 3*cycle = (b+3)*cycle + s < num_blocks*cycle <= count`,
/// proving every `out.unsafe_set` index is in `0 ..< count` and disjoint across
/// slots. Leftover full blocks (`b` in `b_vec_end ..< num_blocks` for slot `s`)
/// and the final partial block (`j` in `tail_start ..< count`) run bounded
/// scalar extraction, so together with the vector body every output index
/// `0 ..< count` is written exactly once and zero bytes outside `[0, need)` are
/// ever read.
fn unpack_slot_simd(
  data : BytesView,
  bit_width : Int32,
  count : Int32,
  need : Int32,
  out : Array[Int64],
) -> Unit {
  let src = data.data()
  let view_base = data.start_offset()
  let cycle = slot_cycle(bit_width)
  let stride = (cycle * bit_width) >> 3
  let num_blocks = count / cycle
  let tail_start = num_blocks * cycle
  let mask = (1UL << bit_width) - 1UL
  let mask_vec = @simd.i64x2_splat(mask)
  let w64 = bit_width.to_int64()
  for s in 0..<cycle {
    let bit_in_block = s * bit_width
    let byte_s = bit_in_block >> 3
    let shift_s = bit_in_block & 7
    let avail = need - byte_s - 8
    let b_vec_end = if avail < 3 * stride {
      0
    } else {
      let last_b_start = avail / stride - 3
      let nb_cap = num_blocks - 4
      let cap_b = if last_b_start < nb_cap { last_b_start } else { nb_cap }
      if cap_b < 0 {
        0
      } else {
        (cap_b / 4 + 1) * 4
      }
    }
    let mut b = 0
    let mut pos = view_base + byte_s
    let pos_step = 4 * stride
    let mut out_base = s
    let out_step = 4 * cycle
    while b < b_vec_end {
      let w0a = read_u64_le(src, pos)
      let w0b = read_u64_le(src, pos + stride)
      let w1a = read_u64_le(src, pos + 2 * stride)
      let w1b = read_u64_le(src, pos + 3 * stride)
      let v0 = @simd.v128_and_(
        @simd.i64x2_shr_u(@simd.i64x2_const(w0a, w0b), shift_s),
        mask_vec,
      )
      let v1 = @simd.v128_and_(
        @simd.i64x2_shr_u(@simd.i64x2_const(w1a, w1b), shift_s),
        mask_vec,
      )
      out.unsafe_set(
        out_base,
        @simd.i64x2_extract_lane(v0, 0).reinterpret_as_int64(),
      )
      out.unsafe_set(
        out_base + cycle,
        @simd.i64x2_extract_lane(v0, 1).reinterpret_as_int64(),
      )
      out.unsafe_set(
        out_base + 2 * cycle,
        @simd.i64x2_extract_lane(v1, 0).reinterpret_as_int64(),
      )
      out.unsafe_set(
        out_base + 3 * cycle,
        @simd.i64x2_extract_lane(v1, 1).reinterpret_as_int64(),
      )
      b += 4
      pos += pos_step
      out_base += out_step
    }
    while b < num_blocks {
      let j = b * cycle + s
      out.unsafe_set(
        j,
        extract_bounded(src, view_base, need, j.to_int64() * w64, mask).reinterpret_as_int64(),
      )
      b += 1
    }
  }
  for j in tail_start..<count {
    out.unsafe_set(
      j,
      extract_bounded(src, view_base, need, j.to_int64() * w64, mask).reinterpret_as_int64(),
    )
  }
}

///|
/// `native`/`wasm` `unpack` implementation after argument/length validation:
/// `simd=true` with `count >= 64` and `bit_width` outside `{0, 8, 16, 32}` runs
/// the V128 cycle-slot kernel; all other combinations run the scalar kernel.
fn unpack_impl(
  data : BytesView,
  bit_width : Int32,
  count : Int32,
  need : Int32,
  simd : Bool,
) -> Array[Int64] {
  if simd &&
    count >= MIN_SIMD_COUNT &&
    bit_width != 8 &&
    bit_width != 16 &&
    bit_width != 32 {
    let out = Array::unsafe_make_uninit(count)
    unpack_slot_simd(data, bit_width, count, need, out)
    out
  } else {
    unpack_scalar_validated(data, bit_width, count, need)
  }
}
