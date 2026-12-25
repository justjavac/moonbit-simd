///|
/// Advances the data-independent address generator for one segment using the
/// `V128` BlaMka block kernel (`ref.c`/`opt.c` `next_addresses`).
///
/// `input_at`, `zero_at`, and `address_at` are block indices in the `V128`
/// arena `mem` (64 vectors per block); `work` is a preallocated 128-vector
/// scratch array. Counter `v[6]` is 64-bit lane 0 of vector slot `3` (words
/// `v[6]` and `v[7]`). Allocates no heap memory.
#cfg(any(target="native", target="wasm"))
fn next_addresses_simd(
  mem : FixedArray[V128],
  zero_at : Int32,
  input_at : Int32,
  address_at : Int32,
  work : FixedArray[V128],
) -> Unit {
  let coff = input_at * VECS_PER_BLOCK + 3
  let cur = mem.unsafe_get(coff)
  mem.unsafe_set(
    coff,
    @simd.i64x2_replace_lane(cur, @simd.i64x2_extract_lane(cur, 0) + 1UL, 0),
  )
  compress_simd(
    mem,
    zero_at * VECS_PER_BLOCK,
    input_at * VECS_PER_BLOCK,
    address_at * VECS_PER_BLOCK,
    false,
    work,
  )
  compress_simd(
    mem,
    zero_at * VECS_PER_BLOCK,
    address_at * VECS_PER_BLOCK,
    address_at * VECS_PER_BLOCK,
    false,
    work,
  )
}

///|
/// Reads `u64` word `w` (`0 <= w < 128`) from block at vector base `block_v`
/// using constant-index lane extracts (no byte shuffle, no memory spill).
#cfg(any(target="native", target="wasm"))
#inline
fn block_word_simd(
  mem : FixedArray[V128],
  block_v : Int32,
  w : Int32,
) -> UInt64 {
  let vec = mem.unsafe_get(block_v + (w >> 1))
  if (w & 1) == 0 {
    @simd.i64x2_extract_lane(vec, 0)
  } else {
    @simd.i64x2_extract_lane(vec, 1)
  }
}

///|
/// Complete Argon2 (version 19) derivation using the `V128` `i64x2` BlaMka
/// block compression kernel on `native` and linear-memory `wasm`.
///
/// Parallel structure: lanes are visited sequentially inside each slice
/// (`pass -> slice -> lane`), matching upstream `fill_memory_blocks_st` and
/// the deterministic slice-barrier semantics of RFC 9106 (all lanes in a slice
/// may read blocks from earlier slices and completed positions of their own
/// lane, never mid-slice positions of other lanes). Within each 1 KiB block,
/// `compress_simd` vectorizes the BlaMka permutation across two `i64` lanes per
/// `V128` register. Arena and scratch arrays are allocated once per call and
/// wiped before returning the fresh tag.
#cfg(any(target="native", target="wasm"))
fn hash_simd(
  password : BytesView,
  salt : BytesView,
  kind : Argon2Kind,
  geom : Geometry,
  memory : Int32,
  passes : Int32,
  lanes : Int32,
  out_len : Int32,
  secret : BytesView,
  ad : BytesView,
) -> Bytes {
  let blocks = geom.blocks
  let lane_length = geom.lane_length
  let segment_length = geom.segment_length
  let zero_at = blocks
  let input_at = blocks + 1
  let address_at = blocks + 2
  let zero_vec = @simd.i64x2_splat(0UL)
  let mem = FixedArray::make((blocks + 3) * VECS_PER_BLOCK, zero_vec)
  let work = FixedArray::make(2 * VECS_PER_BLOCK, zero_vec)
  let h0_seed = FixedArray::make(72, b'\x00')
  let seed_bytes = FixedArray::make(1024, b'\x00')
  let vbuf1 = FixedArray::make(64, b'\x00')
  let vbuf2 = FixedArray::make(64, b'\x00')
  let kcode = kind_code(kind)
  compute_h0(
    h0_seed, lanes, out_len, memory, passes, kcode, password, salt, secret, ad,
  )
  for lane in 0..<lanes {
    for col in 0..<2 {
      put_le32_fixed(h0_seed, 64, col)
      put_le32_fixed(h0_seed, 68, lane)
      blake2b_long(h0_seed, 0, 72, seed_bytes, 0, 1024, vbuf1, vbuf2)
      let base_v = (lane * lane_length + col) * VECS_PER_BLOCK
      for i in 0..<VECS_PER_BLOCK {
        mem.unsafe_set(base_v + i, @simd.v128_load(seed_bytes, i * 16))
      }
    }
  }
  let lanes_u = lanes.to_uint64()
  for pass in 0..<passes {
    for slice in 0..<SYNC_POINTS {
      for lane in 0..<lanes {
        let indep = kind == Argon2i ||
          (kind == Argon2id && pass == 0 && slice < 2)
        if indep {
          let ib_v = input_at * VECS_PER_BLOCK
          for i in 0..<VECS_PER_BLOCK {
            mem.unsafe_set(ib_v + i, zero_vec)
          }
          mem.unsafe_set(ib_v, pair_u64_v(pass.to_uint64(), lane.to_uint64()))
          mem.unsafe_set(
            ib_v + 1,
            pair_u64_v(slice.to_uint64(), blocks.to_uint64()),
          )
          mem.unsafe_set(
            ib_v + 2,
            pair_u64_v(passes.to_uint64(), kcode.to_uint64()),
          )
        }
        let mut starting_index = 0
        if pass == 0 && slice == 0 {
          starting_index = 2
          if indep {
            next_addresses_simd(mem, zero_at, input_at, address_at, work)
          }
        }
        let mut curr_offset = lane * lane_length +
          slice * segment_length +
          starting_index
        let mut prev_offset = if curr_offset % lane_length == 0 {
          curr_offset + lane_length - 1
        } else {
          curr_offset - 1
        }
        for i in starting_index..<segment_length {
          if curr_offset % lane_length == 1 {
            prev_offset = curr_offset - 1
          }
          let pseudo = if indep {
            if i % 128 == 0 {
              next_addresses_simd(mem, zero_at, input_at, address_at, work)
            }
            block_word_simd(mem, address_at * VECS_PER_BLOCK, i % 128)
          } else {
            block_word_simd(mem, prev_offset * VECS_PER_BLOCK, 0)
          }
          let ref_lane = if pass == 0 && slice == 0 {
            lane
          } else {
            ((pseudo >> 32) % lanes_u).to_int()
          }
          let ref_index = index_alpha_ref(
            pass,
            slice,
            i,
            pseudo,
            ref_lane == lane,
            lane_length,
            segment_length,
          )
          compress_simd(
            mem,
            prev_offset * VECS_PER_BLOCK,
            (ref_lane * lane_length + ref_index) * VECS_PER_BLOCK,
            curr_offset * VECS_PER_BLOCK,
            pass != 0,
            work,
          )
          curr_offset += 1
          prev_offset += 1
        }
      }
    }
  }
  let first_last = (lane_length - 1) * VECS_PER_BLOCK
  for i in 0..<VECS_PER_BLOCK {
    work.unsafe_set(i, mem.unsafe_get(first_last + i))
  }
  for lane in 1..<lanes {
    let off = (lane * lane_length + lane_length - 1) * VECS_PER_BLOCK
    for i in 0..<VECS_PER_BLOCK {
      work.unsafe_set(
        i,
        @simd.v128_xor(work.unsafe_get(i), mem.unsafe_get(off + i)),
      )
    }
  }
  for i in 0..<VECS_PER_BLOCK {
    let v = work.unsafe_get(i)
    store_u64_le_fixed(seed_bytes, i * 16, @simd.i64x2_extract_lane(v, 0))
    store_u64_le_fixed(seed_bytes, i * 16 + 8, @simd.i64x2_extract_lane(v, 1))
  }
  let out_arr = FixedArray::make(out_len, b'\x00')
  blake2b_long(seed_bytes, 0, 1024, out_arr, 0, out_len, vbuf1, vbuf2)
  for i in 0..<mem.length() {
    mem.unsafe_set(i, zero_vec)
  }
  for i in 0..<work.length() {
    work.unsafe_set(i, zero_vec)
  }
  for i in 0..<seed_bytes.length() {
    seed_bytes.unsafe_set(i, b'\x00')
  }
  for i in 0..<h0_seed.length() {
    h0_seed.unsafe_set(i, b'\x00')
  }
  out_arr.unsafe_reinterpret_as_bytes()
}
