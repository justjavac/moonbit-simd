///|
/// Advances the data-independent address generator for one segment:
/// increments counter word `v[6]` of `input_at` and runs two `G` compressions
/// against the all-zero block at `zero_at` into `address_at` (`ref.c`
/// `next_addresses`). Uses preallocated `work` only; allocates no heap memory.
fn next_addresses_scalar(
  mem : FixedArray[UInt64],
  zero_at : Int32,
  input_at : Int32,
  address_at : Int32,
  work : FixedArray[UInt64],
) -> Unit {
  let counter_idx = input_at * WORDS_PER_BLOCK + 6
  mem.unsafe_set(counter_idx, mem.unsafe_get(counter_idx) + 1UL)
  compress_scalar(
    mem,
    zero_at * WORDS_PER_BLOCK,
    input_at * WORDS_PER_BLOCK,
    address_at * WORDS_PER_BLOCK,
    false,
    work,
  )
  compress_scalar(
    mem,
    zero_at * WORDS_PER_BLOCK,
    address_at * WORDS_PER_BLOCK,
    address_at * WORDS_PER_BLOCK,
    false,
    work,
  )
}

///|
/// Complete scalar Argon2 (version 19) derivation over a `UInt64` word arena.
///
/// Arena has `blocks + 3` blocks of 128 `UInt64` words each; the last three
/// slots (`blocks`, `blocks + 1`, `blocks + 2`) are the permanent zero block,
/// counter/input block, and address block. Passes run `pass -> slice -> lane`
/// sequentially (equivalent to slice-barrier parallel lanes, upstream
/// `fill_memory_blocks_st`). Allocates the arena and all scratch buffers once
/// per call, never per block, and wipes internal memory before returning the
/// fresh `out_len`-byte tag. Caller has already run `validate_params`.
fn hash_scalar(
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
  let mem = FixedArray::make((blocks + 3) * WORDS_PER_BLOCK, 0UL)
  let work = FixedArray::make(2 * WORDS_PER_BLOCK, 0UL)
  let h0_seed = FixedArray::make(72, b'\x00')
  let seed_bytes = FixedArray::make(1024, b'\x00')
  let sb_bytes : Bytes = seed_bytes.unsafe_reinterpret_as_bytes()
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
      let base_w = (lane * lane_length + col) * WORDS_PER_BLOCK
      for w in 0..<WORDS_PER_BLOCK {
        mem.unsafe_set(base_w + w, load_u64_le_bytes(sb_bytes, w * 8))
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
          let ib_w = input_at * WORDS_PER_BLOCK
          for w in 0..<WORDS_PER_BLOCK {
            mem.unsafe_set(ib_w + w, 0UL)
          }
          mem.unsafe_set(ib_w, pass.to_uint64())
          mem.unsafe_set(ib_w + 1, lane.to_uint64())
          mem.unsafe_set(ib_w + 2, slice.to_uint64())
          mem.unsafe_set(ib_w + 3, blocks.to_uint64())
          mem.unsafe_set(ib_w + 4, passes.to_uint64())
          mem.unsafe_set(ib_w + 5, kcode.to_uint64())
        }
        let mut starting_index = 0
        if pass == 0 && slice == 0 {
          starting_index = 2
          if indep {
            next_addresses_scalar(mem, zero_at, input_at, address_at, work)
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
              next_addresses_scalar(mem, zero_at, input_at, address_at, work)
            }
            mem.unsafe_get(address_at * WORDS_PER_BLOCK + i % 128)
          } else {
            mem.unsafe_get(prev_offset * WORDS_PER_BLOCK)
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
          compress_scalar(
            mem,
            prev_offset * WORDS_PER_BLOCK,
            (ref_lane * lane_length + ref_index) * WORDS_PER_BLOCK,
            curr_offset * WORDS_PER_BLOCK,
            pass != 0,
            work,
          )
          curr_offset += 1
          prev_offset += 1
        }
      }
    }
  }
  let first_last = lane_length - 1
  for i in 0..<WORDS_PER_BLOCK {
    work.unsafe_set(i, mem.unsafe_get(first_last * WORDS_PER_BLOCK + i))
  }
  for lane in 1..<lanes {
    let off = (lane * lane_length + lane_length - 1) * WORDS_PER_BLOCK
    for i in 0..<WORDS_PER_BLOCK {
      work.unsafe_set(i, work.unsafe_get(i) ^ mem.unsafe_get(off + i))
    }
  }
  for i in 0..<WORDS_PER_BLOCK {
    store_u64_le_fixed(seed_bytes, i * 8, work.unsafe_get(i))
  }
  let out_arr = FixedArray::make(out_len, b'\x00')
  blake2b_long(seed_bytes, 0, 1024, out_arr, 0, out_len, vbuf1, vbuf2)
  for i in 0..<mem.length() {
    mem.unsafe_set(i, 0UL)
  }
  for i in 0..<work.length() {
    work.unsafe_set(i, 0UL)
  }
  for i in 0..<seed_bytes.length() {
    seed_bytes.unsafe_set(i, b'\x00')
  }
  for i in 0..<h0_seed.length() {
    h0_seed.unsafe_set(i, b'\x00')
  }
  out_arr.unsafe_reinterpret_as_bytes()
}
