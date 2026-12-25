// Whitebox tests for private Huffman table construction, match-copy kernels,
// exact-write canaries, and output-capacity growth helpers.

///|
/// Builds a reference overlap-safe match copy into `ref_buf` (`FixedArray[Byte]`)
/// byte by byte, independent of production copy kernels.
fn wb_ref_match_copy(
  ref_buf : FixedArray[Byte],
  dst_off : Int32,
  distance : Int32,
  len : Int32,
) -> Unit {
  let mut i = 0
  while i < len {
    ref_buf.unsafe_set(dst_off + i, ref_buf.unsafe_get(dst_off + i - distance))
    i = i + 1
  }
}

///|
/// Verifies one match-copy outcome function against reference bytes and checks
/// the whole buffer (prefix, destination, and trailing canaries) matches reference.
fn wb_check_copy_buffer(
  actual : FixedArray[Byte],
  expected : FixedArray[Byte],
) -> Unit raise {
  assert_eq(actual.length(), expected.length())
  for i in 0..<expected.length() {
    assert_eq(actual.unsafe_get(i), expected.unsafe_get(i))
  }
}

///|
/// Deterministic PRNG byte filler for whitebox buffers.
fn wb_fill_random(arr : FixedArray[Byte], seed : UInt32) -> Unit {
  let mut s = seed
  for i in 0..<arr.length() {
    s = s ^ (s << 13)
    s = s ^ (s >> 17)
    s = s ^ (s << 5)
    arr.unsafe_set(i, (s & 0xFFU).to_byte())
  }
}

///|
test "whitebox fixed tables match upstream inffixed.h packed entries and counts" {
  let lt = fixed_ltable.data
  let dt = fixed_dtable.data
  assert_eq(fixed_ltable.root_bits, 9)
  assert_eq(lt.length(), 512)
  assert_eq(fixed_dtable.root_bits, 5)
  assert_eq(dt.length(), 32)

  // Exact `(val << 16) | (op << 4) | bits` values from upstream `inffixed.h`
  // (`lenfix` entries with `makefixed` op=64 checked separately below).
  assert_eq(lt.unsafe_get(0), 1543U)
  assert_eq(lt.unsafe_get(1), 5242888U)
  assert_eq(lt.unsafe_get(2), 1048584U)
  assert_eq(lt.unsafe_get(3), 7536968U)
  assert_eq(lt.unsafe_get(511), 16711689U)
  assert_eq(dt.unsafe_get(0), 65797U)
  assert_eq(dt.unsafe_get(1), 16843125U)
  assert_eq(dt.unsafe_get(30), 12648805U)
  assert_eq(dt.unsafe_get(15), 1029U)
  assert_eq(dt.unsafe_get(31), 1029U)

  // `inftrees.c` `lext` `BUILDFIXED` `inflate_table` op distribution (203/77 at
  // symbols 286/287; `makefixed` maps these four slots to op=64 in `inffixed.h`).
  assert_eq(lt.unsafe_get(99), 3256U)
  assert_eq(lt.unsafe_get(355), 3256U)
  assert_eq(lt.unsafe_get(227), 1240U)
  assert_eq(lt.unsafe_get(483), 1240U)
  let counts = FixedArray::make(256, 0)
  for i in 0..<512 {
    let op = ((lt.unsafe_get(i) >> 4) & 255U).reinterpret_as_int()
    counts.unsafe_set(op, counts.unsafe_get(op) + 1)
  }
  assert_eq(counts.unsafe_get(0), 400)
  assert_eq(counts.unsafe_get(96), 4)
  assert_eq(counts.unsafe_get(203), 2)
  assert_eq(counts.unsafe_get(77), 2)
  assert_eq(counts.unsafe_get(64), 0)
  let dcounts = FixedArray::make(256, 0)
  for i in 0..<32 {
    let op = ((dt.unsafe_get(i) >> 4) & 255U).reinterpret_as_int()
    dcounts.unsafe_set(op, dcounts.unsafe_get(op) + 1)
  }
  assert_eq(dcounts.unsafe_get(64), 2)
  assert_eq(dcounts.unsafe_get(16), 4)
}

///|
test "whitebox RFC constant tables lengths and formula consistency" {
  assert_eq(cl_order.length(), 19)
  assert_eq(cl_order.unsafe_get(0), 16)
  assert_eq(cl_order.unsafe_get(18), 15)
  assert_eq(lbase.length(), 31)
  assert_eq(lext_op.length(), 31)
  assert_eq(dbase.length(), 32)
  assert_eq(dext_op.length(), 32)
  assert_eq(lbase.unsafe_get(0), 3)
  assert_eq(lbase.unsafe_get(28), 258)
  assert_eq(lext_op.unsafe_get(28), 16) // code 285: 0 extra bits
  assert_eq(lext_op.unsafe_get(29), 203)
  assert_eq(lext_op.unsafe_get(30), 77)
  assert_eq(dbase.unsafe_get(0), 1)
  assert_eq(dbase.unsafe_get(29), 24577)
  assert_eq(dext_op.unsafe_get(29), 29) // 16 + 13 extra bits
  assert_eq(dext_op.unsafe_get(30), 64)
  assert_eq(dext_op.unsafe_get(31), 64)
}

///|
test "whitebox build_huffman_table zlib incomplete and invalid rules" {
  let ws = new_huff_workspace()
  // Single code of length 1 in LENS: allowed incomplete, root=1, slot 0 valid, slot 1 invalid op=64.
  let lens1 = FixedArray::make(4, 0)
  lens1.unsafe_set(0, 1)
  let t1 = FixedArray::make(16, 0U)
  let r1 = try! build_huffman_table(KIND_LENS, lens1, 0, 4, 9, t1, ws, 7)
  assert_eq(r1, 1)
  assert_eq(t1.unsafe_get(0), 1U) // op=0, bits=1, val=0
  assert_eq(t1.unsafe_get(1), 1025U) // op=64 (64<<4 = 1024), bits=1

  // Same single code in CODES kind must be rejected as incomplete.
  assert_eq(
    inf_catch_build(KIND_CODES, lens1, 0, 4, 7, 99),
    WbBuildErr(InvalidHuffman(offset=99)),
  )

  // All-zero lengths: max=0 dummy table with two op=64 entries and root=1.
  let lens0 = FixedArray::make(4, 0)
  let t0 = FixedArray::make(16, 0U)
  let r0 = try! build_huffman_table(KIND_DISTS, lens0, 0, 4, 6, t0, ws, 5)
  assert_eq(r0, 1)
  assert_eq(t0.unsafe_get(0), 1025U)
  assert_eq(t0.unsafe_get(1), 1025U)

  // Over-subscribed (three length-1 codes) rejected for all kinds.
  let lens_over = FixedArray::make(4, 1)
  lens_over.unsafe_set(3, 0)
  assert_eq(
    inf_catch_build(KIND_LENS, lens_over, 0, 4, 9, 123),
    WbBuildErr(InvalidHuffman(offset=123)),
  )
  assert_eq(
    inf_catch_build(KIND_DISTS, lens_over, 0, 4, 6, 124),
    WbBuildErr(InvalidHuffman(offset=124)),
  )

  // Incomplete max=2 (two length-2 codes -> Kraft 1/2) rejected for LENS/DISTS/CODES.
  let lens_inc = FixedArray::make(4, 0)
  lens_inc.unsafe_set(1, 2)
  lens_inc.unsafe_set(2, 2)
  assert_eq(
    inf_catch_build(KIND_LENS, lens_inc, 0, 4, 9, 55),
    WbBuildErr(InvalidHuffman(offset=55)),
  )

  // Complete two-code length-1 tree (Kraft = 1) accepted for CODES and LENS.
  let lens_two = FixedArray::make(4, 0)
  lens_two.unsafe_set(1, 1)
  lens_two.unsafe_set(3, 1)
  let t2 = FixedArray::make(128, 0U)
  let r2 = try! build_huffman_table(KIND_CODES, lens_two, 0, 4, 7, t2, ws, 0)
  assert_eq(r2, 1)
  // Symbol 1 at canonical code 0 -> table[0]; symbol 3 at canonical code 1 -> table[1].
  assert_eq(t2.unsafe_get(0), (1U << 16) | 1U)
  assert_eq(t2.unsafe_get(1), (3U << 16) | 1U)
}

///|
/// Outcome of whitebox `build_huffman_table` error checks.
#derive(Eq, Debug)
priv enum WbBuildOutcome {
  WbBuildOk(Int32)
  WbBuildErr(InflateError)
}

///|
/// Non-raising wrapper for `build_huffman_table` error checks in whitebox tests.
fn inf_catch_build(
  kind : Int32,
  lens : FixedArray[Int32],
  lens_off : Int32,
  codes : Int32,
  root_req : Int32,
  err_off : Int32,
) -> WbBuildOutcome {
  let ws = new_huff_workspace()
  let t = FixedArray::make(852, 0U)
  try
    build_huffman_table(kind, lens, lens_off, codes, root_req, t, ws, err_off)
  catch {
    e => WbBuildErr(e)
  } noraise {
    r => WbBuildOk(r)
  }
}

///|
test "whitebox random complete Huffman trees canonical code walk matches symbols" {
  let ws = new_huff_workspace()
  let mut s = 0x12345678U
  let mut trees_checked = 0
  for _ in 0..<400 {
    // Random leaf-splitting complete binary tree -> lengths with Kraft sum == 1 and max <= 14.
    let depths = [0]
    let leaf_count = 3 + trees_checked % 38
    while depths.length() < leaf_count {
      s = s ^ (s << 13)
      s = s ^ (s >> 17)
      s = s ^ (s << 5)
      let pick = (s % depths.length().reinterpret_as_uint()).reinterpret_as_int()
      let d = depths[pick]
      if d < 14 {
        depths[pick] = d + 1
        depths.push(d + 1)
      }
    }
    // Assign depths to distinct symbols in 0..285 (include EOB 256 when possible).
    let lens = FixedArray::make(286, 0)
    let used = FixedArray::make(286, 0)
    let mut assigned = 0
    while assigned < depths.length() {
      s = s ^ (s << 13)
      s = s ^ (s >> 17)
      s = s ^ (s << 5)
      let sym = (s % 286U).reinterpret_as_int()
      if used.unsafe_get(sym) == 0 {
        used.unsafe_set(sym, 1)
        lens.unsafe_set(sym, depths[assigned])
        assigned = assigned + 1
      }
    }
    // Force one leaf's symbol to 256 so EOB branch exercised (swap lengths if needed).
    if lens.unsafe_get(256) == 0 {
      lens.unsafe_set(256, lens.unsafe_get(0))
      lens.unsafe_set(0, 0)
    }
    let table = FixedArray::make(ENOUGH_LENS, 0U)
    let root = try! build_huffman_table(
      KIND_LENS,
      lens,
      0,
      286,
      9,
      table,
      ws,
      0,
    )
    assert_true(root >= 1 && root <= 9)
    let lmask = (1U << root) - 1U

    // Canonical codes from lengths.
    let count = FixedArray::make(16, 0)
    for i in 0..<286 {
      let l = lens.unsafe_get(i)
      if l != 0 {
        count.unsafe_set(l, count.unsafe_get(l) + 1)
      }
    }
    // RFC 1951 canonical code assignment requires `bl_count[0] = 0` (unused symbols
    // with length 0 do not consume code space in `next_code` progression).
    count.unsafe_set(0, 0)
    let next_code = FixedArray::make(16, 0)
    let mut code = 0
    for bits in 1..<16 {
      code = (code + count.unsafe_get(bits - 1)) << 1
      next_code.unsafe_set(bits, code)
    }
    let codes_arr = FixedArray::make(286, 0)
    for sym in 0..<286 {
      let l = lens.unsafe_get(sym)
      if l != 0 {
        codes_arr.unsafe_set(sym, next_code.unsafe_get(l))
        next_code.unsafe_set(l, next_code.unsafe_get(l) + 1)
      }
    }

    // Walk every present symbol's canonical code through built table.
    for sym in 0..<286 {
      let l = lens.unsafe_get(sym)
      if l == 0 {
        continue
      }
      let c = codes_arr.unsafe_get(sym)
      let mut hv = 0U
      for i in 0..<l {
        let bit = (c >> (l - 1 - i)) & 1
        hv = hv | (bit.reinterpret_as_uint() << i)
      }
      let mut cur = hv
      let mut e = table.unsafe_get((cur & lmask).reinterpret_as_int())
      let mut total = (e & 15U).reinterpret_as_int()
      cur = cur >> (e & 15U).reinterpret_as_int()
      let mut opv = ((e >> 4) & 255U).reinterpret_as_int()
      while opv > 0 && opv < 16 {
        let sub_mask = (1U << opv) - 1U
        let sub_off = (e >> 16).reinterpret_as_int()
        let idx = sub_off + (cur & sub_mask).reinterpret_as_int()
        e = table.unsafe_get(idx)
        let eb = (e & 15U).reinterpret_as_int()
        cur = cur >> eb
        total = total + eb
        opv = ((e >> 4) & 255U).reinterpret_as_int()
      }
      assert_eq(total, l)
      let val = (e >> 16).reinterpret_as_int()
      if sym < 256 {
        assert_eq(opv, 0)
        assert_eq(val, sym)
      } else if sym == 256 {
        assert_eq(opv, 96)
      } else {
        assert_eq(opv, lext_op.unsafe_get(sym - 257))
        assert_eq(val, lbase.unsafe_get(sym - 257))
      }
    }
    trees_checked = trees_checked + 1
  }
  assert_eq(trees_checked, 400)
}

///|
test "whitebox scalar match copy exact writes and canary preservation all distances" {
  let total = 1024
  for distance in 1..<40 {
    for
      len in [
        0, 1, 2, 3, 4, 5, 7, 8, 15, 16, 17, 31, 32, 33, 63, 64, 65, 127, 128, 258,
      ] {
      for dst_off in [distance, distance + 16, 300] {
        if dst_off < distance || dst_off + len > total {
          continue
        }
        let actual = FixedArray::make(total, b'\xEE')
        let expected = FixedArray::make(total, b'\xEE')
        // Random initialized prefix [0, dst_off), sentinel 0xEE beyond dst_off.
        wb_fill_random(
          actual,
          (distance * 131 + len * 17 + dst_off).reinterpret_as_uint() | 1U,
        )
        for i in dst_off..<total {
          actual.unsafe_set(i, b'\xEE')
        }
        FixedArray::unsafe_blit(expected, 0, actual, 0, actual.length())
        copy_match_scalar(actual, dst_off, distance, len)
        wb_ref_match_copy(expected, dst_off, distance, len)
        wb_check_copy_buffer(actual, expected)
      }
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "whitebox V128 match copy exact writes and canary preservation on native and wasm" {
  let total = 1024
  for distance in 1..<70 {
    for len in [0, 1, 2, 3, 7, 15, 16, 17, 31, 32, 33, 64, 255, 258] {
      for dst_off in [distance, distance + 16, 300] {
        if dst_off < distance || dst_off + len > total {
          continue
        }
        let actual = FixedArray::make(total, b'\xEE')
        let expected = FixedArray::make(total, b'\xEE')
        wb_fill_random(
          actual,
          (distance * 977 + len * 31 + dst_off).reinterpret_as_uint() | 1U,
        )
        for i in dst_off..<total {
          actual.unsafe_set(i, b'\xEE')
        }
        FixedArray::unsafe_blit(expected, 0, actual, 0, actual.length())
        copy_match_simd(actual, dst_off, distance, len)
        wb_ref_match_copy(expected, dst_off, distance, len)
        wb_check_copy_buffer(actual, expected)
      }
    }
  }
}

///|
test "whitebox match dispatch parity and exact-write canaries on all backends" {
  let total = 600
  for simd in [false, true] {
    for distance in [1, 2, 3, 4, 5, 15, 16, 17, 32, 64] {
      for len in [3, 15, 16, 17, 32, 33, 258] {
        let dst_off = 70
        let actual = FixedArray::make(total, b'\xA5')
        let expected = FixedArray::make(total, b'\xA5')
        wb_fill_random(actual, (distance * 13 + len).reinterpret_as_uint() | 1U)
        for i in dst_off..<total {
          actual.unsafe_set(i, b'\xA5')
        }
        FixedArray::unsafe_blit(expected, 0, actual, 0, actual.length())
        copy_match_dispatch(actual, dst_off, distance, len, simd)
        wb_ref_match_copy(expected, dst_off, distance, len)
        wb_check_copy_buffer(actual, expected)
      }
    }
  }
}

///|
test "whitebox ensure_out_capacity and finish_output_bytes exact and bounded" {
  let small = FixedArray::make(4, b'\x11')
  small.unsafe_set(0, b'\xAA')
  small.unsafe_set(1, b'\xBB')
  // Fits without reallocation: returns identical array reference.
  let same = ensure_out_capacity(small, 1, 3, 10)
  assert_true(physical_equal(small, same))
  // Needs growth: allocates new array preserving initialized bytes and capping to max_output.
  let grown = ensure_out_capacity(small, 2, 10, 20)
  assert_true(grown.length() >= 12)
  assert_true(grown.length() <= 20)
  assert_eq(grown.unsafe_get(0), b'\xAA')
  assert_eq(grown.unsafe_get(1), b'\xBB')
  assert_eq(grown.length(), 20)
  // Over-limit raises OutputOverflow(limit=max_output).
  let over = try ensure_out_capacity(small, 3, 5, 7) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(over, Some(OutputOverflow(limit=7)))

  let buf = FixedArray::make(8, b'\x00')
  buf.unsafe_set(0, b'\x01')
  buf.unsafe_set(1, b'\x02')
  buf.unsafe_set(2, b'\x03')
  let exact_copy = finish_output_bytes(buf, 3)
  assert_eq(exact_copy, b"\x01\x02\x03")
  let exact_full = FixedArray::make(2, b'\x09')
  let zero_copy = finish_output_bytes(exact_full, 2)
  assert_eq(zero_copy.length(), 2)
  assert_true(
    physical_equal(zero_copy, exact_full.unsafe_reinterpret_as_bytes()),
  )
}
