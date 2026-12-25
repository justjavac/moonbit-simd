///|
/// Bit-by-bit reflected CRC-32C byte step using literal polynomial `0x82F63B78`.
///
/// Independent of all module tables and `crc32c_poly` so table and constant bugs
/// cannot mask each other in whitebox checks.
fn wb_bit_step_byte(c_raw : UInt32, byte : Byte) -> UInt32 {
  let mut c = c_raw ^ byte.to_uint()
  for _ in 0..<8 {
    c = if (c & 1U) == 1U { (c >> 1) ^ 0x82F63B78U } else { c >> 1 }
  }
  c
}

///|
/// Pure bitwise raw-register reference over a view (no tables, no pre/post XOR).
fn wb_bitwise_raw(c_raw : UInt32, data : BytesView) -> UInt32 {
  let mut c = c_raw
  for i in 0..<data.length() {
    c = wb_bit_step_byte(c, data.unsafe_get(i))
  }
  c
}

///|
/// Advances a raw register through `count` zero bytes using pure bitwise steps.
#cfg(any(target="native", target="wasm"))
fn wb_bitwise_zero_bytes(c_raw : UInt32, count : Int32) -> UInt32 {
  let mut c = c_raw
  for _ in 0..<count {
    c = wb_bit_step_byte(c, b'\x00')
  }
  c
}

///|
/// Deterministic `UInt32` LCG step for random raw state and message generation.
fn wb_next_rand(state : UInt32) -> UInt32 {
  state * 1664525U + 1013904223U
}

///|
test "module polynomial and mask constants equal Castagnoli parameters" {
  assert_eq(crc32c_poly, 0x82F63B78U)
  assert_eq(crc32c_xor_mask, 0xFFFFFFFFU)
}

///|
test "slicing tables match bitwise byte plus zero-byte derivation for all 4096 entries" {
  assert_eq(slicing_tables.length(), 4096)
  for slice in 0..<16 {
    for byte in 0..<256 {
      let mut want = wb_bit_step_byte(0U, byte.to_byte())
      for _ in 0..<slice {
        want = wb_bit_step_byte(want, b'\x00')
      }
      assert_eq(slicing_tables[slice * 256 + byte], want)
    }
  }
}

///|
test "scalar raw kernel matches pure bitwise oracle on random states and tails" {
  let mut state = 0x12345678U
  let backing = FixedArray::make(5200, b'\x00')
  for i in 0..<backing.length() {
    state = wb_next_rand(state)
    backing[i] = (state >> 24).to_byte()
  }
  let bytes = backing.unsafe_reinterpret_as_bytes()
  for len in 0..<65 {
    for off in [0, 1, 3, 7, 15, 16, 31] {
      let view = bytes[off:off + len]
      state = wb_next_rand(state)
      let c_raw = state
      let want = wb_bitwise_raw(c_raw, view)
      assert_eq(update_scalar_raw(c_raw, view), want)
      assert_eq(update_dispatch(c_raw, view, false), want)
      assert_eq(update_dispatch(c_raw, view, true), want)
    }
  }
  for
    n in [127, 128, 129, 255, 256, 257, 511, 512, 1023, 1024, 4095, 4096, 5000] {
    for off in [0, 1, 5, 15] {
      let view = bytes[off:off + n]
      for c_raw in [0U, 1U, 0x80000000U, 0xFFFFFFFFU] {
        let want = wb_bitwise_raw(c_raw, view)
        assert_eq(update_scalar_raw(c_raw, view), want)
        assert_eq(update_dispatch(c_raw, view, true), want)
      }
    }
  }
}

///|
test "public wrapper final XOR matches bitwise finalized CRC for random initial crc" {
  let bytes = Bytes::makei(1030, i => ((i * 91 + 37) & 0xFF).to_byte())
  let mut state = 0xCAFEBABEU
  for n in [0, 1, 7, 8, 15, 16, 17, 63, 64, 255, 256, 257, 511, 512, 1024, 1030] {
    for off in [0, 1, 7] {
      let view = bytes[off:off + n]
      state = wb_next_rand(state)
      let init = state
      let want = wb_bitwise_raw(init ^ 0xFFFFFFFFU, view) ^ 0xFFFFFFFFU
      assert_eq(crc32c_update(init, view, simd=false), want)
      assert_eq(crc32c_update(init, view, simd=true), want)
      assert_eq(
        crc32c(view, simd=true),
        wb_bitwise_raw(0xFFFFFFFFU, view) ^ 0xFFFFFFFFU,
      )
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "SIMD_MIN_LEN dispatch threshold constant is 256" {
  assert_eq(SIMD_MIN_LEN, 256)
}

///|
#cfg(any(target="native", target="wasm"))
test "braid fold4 equals sixteen zero-byte bitwise advance on random words" {
  let mut state = 0x31415926U
  let specials : Array[UInt32] = [
    0U, 1U, 0xFFU, 0x80000000U, 0xFFFFFFFFU, 0x12345678U,
  ]
  for x in specials {
    assert_eq(braid_fold4(x), wb_bitwise_zero_bytes(x, 16))
  }
  for _ in 0..<2000 {
    state = wb_next_rand(state)
    assert_eq(braid_fold4(state), wb_bitwise_zero_bytes(state, 16))
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "braid combine back-shift tables are exact inverses of positive zero-byte shifts" {
  assert_eq(braid_combine_tables.length(), 3072)
  let mut state = 0x27182818U
  for lane in 0..<3 {
    let base = lane * 1024
    let forward_zeros = 4 * (lane + 1)
    for unit in 0..<32 {
      let c = 1U << unit
      let back = braid_back_shift(braid_combine_tables, base, c)
      assert_eq(wb_bitwise_zero_bytes(back, forward_zeros), c)
    }
    for _ in 0..<1000 {
      state = wb_next_rand(state)
      let back = braid_back_shift(braid_combine_tables, base, state)
      assert_eq(wb_bitwise_zero_bytes(back, forward_zeros), state)
      // Also forward into back must return original (two-sided inverse on raw states).
      let fwd = wb_bitwise_zero_bytes(state, forward_zeros)
      assert_eq(braid_back_shift(braid_combine_tables, base, fwd), state)
    }
    assert_eq(braid_back_shift(braid_combine_tables, base, 0U), 0U)
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "direct V128 braid raw kernel matches bitwise oracle on all lengths and raw states" {
  let backing = FixedArray::make(70000, b'\x00')
  let mut state = 0xBADC0FFEU
  for i in 0..<backing.length() {
    state = wb_next_rand(state)
    backing[i] = (state >> 24).to_byte()
  }
  let bytes = backing.unsafe_reinterpret_as_bytes()
  for len in 0..<600 {
    for off in [0, 1, 3, 15, 16] {
      let view = bytes[off:off + len]
      state = wb_next_rand(state)
      let c_raw = state
      let want = wb_bitwise_raw(c_raw, view)
      assert_eq(update_simd_raw(c_raw, view), want)
      assert_eq(update_scalar_raw(c_raw, view), want)
    }
  }
  let lengths : Array[Int32] = [
    1023, 1024, 1025, 4095, 4096, 4097, 65535, 65536,
  ]
  for n in lengths {
    for off in [0, 1, 7, 31] {
      let view = bytes[off:off + n]
      for c_raw in [0U, 0xFFFFFFFFU, 0x12345678U] {
        let want = wb_bitwise_raw(c_raw, view)
        assert_eq(update_simd_raw(c_raw, view), want)
        assert_eq(update_dispatch(c_raw, view, true), want)
      }
    }
  }
}
