///|
/// Outcome of a fallible call in whitebox tests on linear-memory SIMD targets.
#derive(Eq, Debug)
enum WbOutcome[T, E] {
  /// Call returned `T` normally.
  WbOk(T)
  /// Call raised error `E`.
  WbErr(E)
}

///|
/// Simple per-byte reference extractor for `pext56` parity checks.
fn wb_pext_ref(w : UInt64) -> UInt64 {
  let mut out = 0UL
  for j in 0..<8 {
    out = out | (((w >> (8 * j)) & 0x7FUL) << (7 * j))
  }
  out
}

///|
test "wb mask7 table and pext56 exact on every bit and random words" {
  assert_eq(mask7_u64.length(), 9)
  for k in 0..<9 {
    let expected_mask = if k == 0 { 0UL } else { (1UL << (7 * k)) - 1UL }
    assert_eq(mask7_u64[k], expected_mask)
  }
  for b in 0..<64 {
    let w = 1UL << b
    let byte_idx = b / 8
    let bit_in_byte = b % 8
    let expected_pext = if bit_in_byte < 7 {
      1UL << (7 * byte_idx + bit_in_byte)
    } else {
      0UL
    }
    assert_eq(pext56(w), expected_pext)
    assert_eq(pext56(w), wb_pext_ref(w))
  }
  let next = wb_rng(99991UL)
  for _ in 0..<50000 {
    let w = next()
    assert_eq(pext56(w), wb_pext_ref(w))
  }
}

///|
test "wb encode_u64s_size_vector and encode_u64s_impl match scalar sums" {
  let next = wb_rng(7777777UL)
  for round in 0..<120 {
    let n = if round < 50 {
      round
    } else if round < 100 {
      16375 + (round - 50)
    } else {
      (next() % 70000UL).to_int()
    }
    let mode = round % 5
    let vals : Array[UInt64] = []
    for i in 0..<n {
      let r = next()
      let v = match mode {
        0 => r & 0xFFUL
        1 => r & 0xFFFFFFFFUL
        2 => if i % 7 == 0 { r } else { r & 0xFFFFFFFFUL }
        3 => r | 0x100000000UL
        _ => if i % 3 == 0 { 1UL << 63 } else { r & 0xFFUL }
      }
      vals.push(v)
    }
    let mut sum_ref = 0UL
    for v in vals {
      sum_ref += wb_iter_size(v).to_uint64()
    }
    assert_eq(encode_u64s_size_vector(vals), sum_ref)
    let expected = encode_u64s_scalar(vals)
    assert_eq(encode_u64s_impl(vals, true), expected)
    assert_eq(encode_u64s_impl(vals, false), expected)
  }
  // Explicit `chunks == 0` flush-before-else then chunks == 0 after loop coverage.
  let all_big = Array::make(8, 0x100000000UL)
  assert_eq(encode_u64s_size_vector(all_big), 8UL * 5UL)
  let mixed_flush = [
    1UL, 2UL, 3UL, 4UL, 0xFFFFFFFFFFFFFFFFUL, 1UL, 2UL, 3UL, 4UL,
  ]
  let mut exp_mf = 0UL
  for v in mixed_flush {
    exp_mf += wb_iter_size(v).to_uint64()
  }
  assert_eq(encode_u64s_size_vector(mixed_flush), exp_mf)
}

///|
test "wb store_sixteen_u8_as_u64 widens all byte values without touching neighbors" {
  for b in 0..<256 {
    let bytes = FixedArray::make(16, b.to_byte())
    let raw = bytes.unsafe_reinterpret_as_bytes()
    let v = raw.unsafe_extract_v128_aligned(0)
    for start_idx in [0, 1, 7, 24] {
      let out = Array::make(40, 999UL)
      store_sixteen_u8_as_u64(v, out, start_idx)
      for j in 0..<40 {
        if j >= start_idx && j < start_idx + 16 {
          assert_eq(out[j], b.to_uint64())
        } else {
          assert_eq(out[j], 999UL)
        }
      }
    }
  }
  let next = wb_rng(424242UL)
  for _ in 0..<1000 {
    let raw = FixedArray::make(16, b'\x00')
    for j in 0..<16 {
      raw[j] = next().to_byte()
    }
    let v = raw.unsafe_reinterpret_as_bytes().unsafe_extract_v128_aligned(0)
    let out = Array::make(20, 0UL)
    store_sixteen_u8_as_u64(v, out, 2)
    for j in 0..<16 {
      assert_eq(out[j + 2], raw[j].to_uint64())
    }
  }
}

///|
test "wb decode_u64_vector and decode_uleb_scalar direct parity" {
  let next = wb_rng(31415926UL)
  for trial in 0..<80000 {
    let n = if trial % 5 == 0 {
      16 + (next() % 20UL).to_int()
    } else {
      (next() % 24UL).to_int()
    }
    let pad = (next() % 7UL).to_int()
    let raw = FixedArray::make(pad + n + 20, b'\x80')
    for j in 0..<raw.length() {
      let r = next()
      raw[j] = if trial % 4 == 0 {
        r.to_byte()
      } else if trial % 4 == 1 {
        if j < pad + n - 2 {
          b'\x80'
        } else {
          (r & 0x3UL).to_byte()
        }
      } else {
        (r & 0xFFUL).to_byte()
      }
    }
    if trial % 3 == 0 {
      let v = next() >> (next() % 64UL).to_int()
      let enc = encode_u64_exact(v)
      let start = pad + (next() % (n.to_uint64() + 1UL)).to_int()
      let room = (pad + n - start).min(enc.length())
      for j in 0..<room {
        raw[start + j] = enc[j]
      }
    }
    let owned = raw.unsafe_reinterpret_as_bytes()
    let view = owned[pad:pad + n]
    let at = if trial % 7 == 0 {
      -1
    } else if trial % 7 == 1 {
      n
    } else {
      (next() % (n.to_uint64() + 1UL)).to_int() - 1
    }
    let expected : WbOutcome[(UInt64, Int32), VarIntError] = try
      decode_uleb_scalar(owned, view.start_offset(), n, at)
    catch {
      e => WbErr(e)
    } noraise {
      r => WbOk(r)
    }
    let got_vec : WbOutcome[(UInt64, Int32), VarIntError] = try
      decode_u64_vector(view, at)
    catch {
      e => WbErr(e)
    } noraise {
      r => WbOk(r)
    }
    assert_eq(got_vec, expected)
  }
}

///|
test "wb decode_u64s_vector_linear direct count edges and m == 0 runs" {
  let empty = b""
  assert_eq(decode_u64s_vector_linear(empty[:], 0), [])
  assert_eq(decode_u64s_vector_linear(b"\x01\x02"[:], 0), [])
  let e1 : WbOutcome[Array[UInt64], VarIntError] = try
    decode_u64s_vector_linear(empty[:], -3)
  catch {
    e => WbErr(e)
  } noraise {
    r => WbOk(r)
  }
  assert_eq(e1, WbErr(InvalidCount(count=-3)))
  let small_stream = FixedArray::make(80, b'\x07').unsafe_reinterpret_as_bytes()
  for count in [1, 5, 15, 16, 17, 64, 80, 81] {
    let expected : WbOutcome[Array[UInt64], VarIntError] = try
      decode_u64s_scalar(small_stream[:], count)
    catch {
      e => WbErr(e)
    } noraise {
      r => WbOk(r)
    }
    let got : WbOutcome[Array[UInt64], VarIntError] = try
      decode_u64s_vector_linear(small_stream[:], count)
    catch {
      e => WbErr(e)
    } noraise {
      r => WbOk(r)
    }
    assert_eq(got, expected)
  }
}
