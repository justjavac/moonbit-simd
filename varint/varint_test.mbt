///|
/// Outcome of a fallible test call: returned value or caught typed error.
#derive(Eq, Debug)
enum TestOutcome[T, E] {
  /// Function returned `T` normally.
  Returned(T)
  /// Function raised error `E`.
  RaisedErr(E)
}

///|
/// Captures a single `decode_u64` call into `Result` for exact error/value
/// comparison without raising out of test helpers.
fn cap_one(
  input : BytesView,
  at : Int32,
  simd : Bool,
) -> TestOutcome[(UInt64, Int32), @varint.VarIntError] {
  try @varint.decode_u64(input, at~, simd~) catch {
    e => RaisedErr(e)
  } noraise {
    r => Returned(r)
  }
}

///|
/// Captures a bulk `decode_u64s` call into `Result` for exact comparison.
fn cap_bulk(
  input : BytesView,
  count : Int32,
  simd : Bool,
) -> TestOutcome[Array[UInt64], @varint.VarIntError] {
  try @varint.decode_u64s(input, count, simd~) catch {
    e => RaisedErr(e)
  } noraise {
    r => Returned(r)
  }
}

///|
/// Independent straightforward reference encoder (simple shift loop, no SWAR).
fn ref_encode_u64(value : UInt64) -> Bytes {
  let mut tmp = value
  let mut n = 1
  while tmp >= 0x80UL {
    tmp = tmp >> 7
    n += 1
  }
  let out = FixedArray::make(n, b'\x00')
  let mut rest = value
  for i in 0..<n {
    let b = rest & 0x7FUL
    out[i] = (if i + 1 < n { b | 0x80UL } else { b }).to_byte()
    rest = rest >> 7
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Independent reference decoder implementing the documented specification
/// directly (`at` validation, sequential octet bounds, 10th-octet rule).
fn ref_decode_at(
  input : BytesView,
  at : Int32,
) -> TestOutcome[(UInt64, Int32), @varint.VarIntError] {
  let n = input.length()
  if at < 0 || at >= n {
    return RaisedErr(@varint.VarIntError::Truncated(offset=at))
  }
  let mut value = 0UL
  for i in 0..<10 {
    let pos = at + i
    if pos >= n {
      return RaisedErr(@varint.VarIntError::Truncated(offset=pos))
    }
    let octet = input[pos].to_int()
    if i == 9 {
      if octet != 0 && octet != 1 {
        return RaisedErr(@varint.VarIntError::Overflow(offset=pos))
      }
      return Returned((value | (octet.to_uint64() << 63), 10))
    }
    value = value | ((octet & 0x7F).to_uint64() << (i * 7))
    if (octet & 0x80) == 0 {
      return Returned((value, i + 1))
    }
  }
  RaisedErr(@varint.VarIntError::Truncated(offset=n))
}

///|
/// Independent reference bulk decoder from view start (`count` values).
fn ref_decode_bulk(
  input : BytesView,
  count : Int32,
) -> TestOutcome[Array[UInt64], @varint.VarIntError] {
  if count < 0 {
    return RaisedErr(@varint.VarIntError::InvalidCount(count~))
  }
  let out : Array[UInt64] = []
  let mut pos = 0
  for _ in 0..<count {
    match ref_decode_at(input, pos) {
      Returned((v, used)) => {
        out.push(v)
        pos += used
      }
      RaisedErr(e) => return RaisedErr(e)
    }
  }
  Returned(out)
}

///|
/// Deterministic xorshift64 PRNG closure for tests (fresh state per generator).
fn test_rng(seed : UInt64) -> () -> UInt64 {
  let mut s = if seed == 0UL { 0xD1B54A32D192ED03UL } else { seed }
  () => {
    s = s ^ (s << 13)
    s = s ^ (s >> 7)
    s = s ^ (s << 17)
    s
  }
}

///|
/// Builds valid overlong encoding of `enc` lengthened by `extra` octets
/// (`extra >= 1`, `enc.length() + extra <= 10`) by setting continuation on the
/// last data octet, appending `extra - 1` `0x80` zero groups, and a `0x00` end.
fn make_overlong(enc : Bytes, extra : Int32) -> Bytes {
  let base_len = enc.length()
  let total = base_len + extra
  let out = FixedArray::make(total, b'\x00')
  for j in 0..<(base_len - 1) {
    out.unsafe_set(j, enc[j])
  }
  out.unsafe_set(base_len - 1, (enc[base_len - 1].to_int() | 0x80).to_byte())
  for j in base_len..<(total - 1) {
    out.unsafe_set(j, b'\x80')
  }
  out.unsafe_set(total - 1, b'\x00')
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Concatenates `vals` canonical reference encodings into one fresh `Bytes`.
fn concat_ref(vals : Array[UInt64]) -> Bytes {
  let parts : Array[Bytes] = []
  for v in vals {
    parts.push(ref_encode_u64(v))
  }
  concat_bytes(parts)
}

///|
/// Concatenates `parts` into one freshly allocated exact-length `Bytes`.
fn concat_bytes(parts : Array[Bytes]) -> Bytes {
  let mut total = 0
  for p in parts {
    total += p.length()
  }
  let out = FixedArray::make(total, b'\x00')
  let mut w = 0
  for p in parts {
    for j in 0..<p.length() {
      out.unsafe_set(w, p[j])
      w += 1
    }
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Returns a fresh `Array[UInt64]` containing the first `c` elements of `vals`.
fn take_first(vals : Array[UInt64], c : Int32) -> Array[UInt64] {
  let out : Array[UInt64] = []
  for i in 0..<c {
    out.push(vals[i])
  }
  out
}

///|
test "boundary round trips canonical minimal lengths and independent oracle" {
  let boundaries = [
    0UL, 1UL, 2UL, 0x7EUL, 0x7FUL, 0x80UL, 0x81UL, 0xFFUL, 0x100UL, 300UL, 0x3FFFUL,
    0x4000UL, 0x1FFFFFUL, 0x200000UL, 0xFFFFFFFFUL, 0x100000000UL, 0x7FFFFFFFFFFFFFFFUL,
    0x8000000000000000UL, 0xFFFFFFFFFFFFFFFFUL,
  ]
  for l in 1..<=10 {
    let lo = if l == 1 { 0UL } else { 1UL << (7 * (l - 1)) }
    let hi = if l == 1 {
      127UL
    } else if l <= 9 {
      (1UL << (7 * l)) - 1UL
    } else {
      0xFFFFFFFFFFFFFFFFUL
    }
    for v in [lo, hi] {
      let e1 = @varint.encode_u64(v, simd=false)
      let e2 = @varint.encode_u64(v, simd=true)
      assert_eq(e1, ref_encode_u64(v))
      assert_eq(e2, e1)
      assert_eq(e1.length(), l)
      for simd in [false, true] {
        assert_eq(try! @varint.decode_u64(e1[:], simd~), (v, l))
      }
    }
  }
  for v in boundaries {
    let e = @varint.encode_u64(v)
    assert_eq(e, ref_encode_u64(v))
    assert_eq(try! @varint.decode_u64(e[:]), (v, e.length()))
  }
}

///|
test "overlong non-minimal encodings accepted up to 10 octets with exact used" {
  assert_eq(try! @varint.decode_u64(b"\x80\x00", simd=false), (0UL, 2))
  assert_eq(try! @varint.decode_u64(b"\x80\x00", simd=true), (0UL, 2))
  let ten_zero = FixedArray::make(10, b'\x80')
  ten_zero[9] = b'\x00'
  let ten_zero_bytes = ten_zero.unsafe_reinterpret_as_bytes()
  assert_eq(try! @varint.decode_u64(ten_zero_bytes[:]), (0UL, 10))
  assert_eq(try! @varint.decode_u64(ten_zero_bytes[:], simd=false), (0UL, 10))

  for
    v in [
      0UL,
      1UL,
      5UL,
      127UL,
      128UL,
      300UL,
      0x3FFFUL,
      0x123456789ABCDEFUL,
      (1UL << 63) - 1UL,
      1UL << 63,
      0xFFFFFFFFFFFFFFFFUL,
    ] {
    let canon = ref_encode_u64(v)
    let max_extra = 10 - canon.length()
    for extra in 1..<=max_extra {
      let over = make_overlong(canon, extra)
      let expected_used = canon.length() + extra
      assert_eq(over.length(), expected_used)
      assert_eq(ref_decode_at(over[:], 0), Returned((v, expected_used)))
      for simd in [false, true] {
        assert_eq(cap_one(over[:], 0, simd), Returned((v, expected_used)))
      }
      let backing = FixedArray::make(expected_used + 7, b'\xEE')
      for j in 0..<expected_used {
        backing.unsafe_set(3 + j, over[j])
      }
      let owned = backing.unsafe_reinterpret_as_bytes()
      let view = owned[1:owned.length()]
      for simd in [false, true] {
        assert_eq(cap_one(view, 2, simd), Returned((v, expected_used)))
      }
      assert_eq(cap_bulk(over[:], 1, false), Returned([v]))
      assert_eq(cap_bulk(over[:], 1, true), Returned([v]))
    }
  }
}

///|
test "decode_u64 entry Truncated offsets and view-relative bounds" {
  let empty = b""
  for simd in [false, true] {
    assert_eq(
      cap_one(empty[:], 0, simd),
      RaisedErr(@varint.VarIntError::Truncated(offset=0)),
    )
    assert_eq(
      cap_one(empty[:], -1, simd),
      RaisedErr(@varint.VarIntError::Truncated(offset=-1)),
    )
    assert_eq(
      cap_one(empty[:], 5, simd),
      RaisedErr(@varint.VarIntError::Truncated(offset=5)),
    )
  }
  let backing = b"\xAA\xBB\x81\x01\xCC\xDD"
  let view = backing[2:4]
  assert_eq(view.length(), 2)
  for simd in [false, true] {
    assert_eq(
      cap_one(view, -1, simd),
      RaisedErr(@varint.VarIntError::Truncated(offset=-1)),
    )
    assert_eq(cap_one(view, 0, simd), Returned((129UL, 2)))
    assert_eq(cap_one(view, 1, simd), Returned((1UL, 1)))
    assert_eq(
      cap_one(backing[2:3], 0, simd),
      RaisedErr(@varint.VarIntError::Truncated(offset=1)),
    )
    assert_eq(
      cap_one(view, 2, simd),
      RaisedErr(@varint.VarIntError::Truncated(offset=2)),
    )
    assert_eq(
      cap_one(view, 3, simd),
      RaisedErr(@varint.VarIntError::Truncated(offset=3)),
    )
    assert_eq(
      cap_one(view, 100, simd),
      RaisedErr(@varint.VarIntError::Truncated(offset=100)),
    )
    let view2 = backing[3:5]
    assert_eq(cap_one(view2, 0, simd), Returned((1UL, 1)))
  }
  for k in 1..<=9 {
    let raw = FixedArray::make(20, b'\x80')
    raw[k] = b'\x00'
    let bytes = raw.unsafe_reinterpret_as_bytes()
    let v = bytes[0:k]
    for simd in [false, true] {
      assert_eq(
        cap_one(v, 0, simd),
        RaisedErr(@varint.VarIntError::Truncated(offset=k)),
      )
      assert_eq(
        ref_decode_at(v, 0),
        RaisedErr(@varint.VarIntError::Truncated(offset=k)),
      )
    }
  }
}

///|
test "10th octet exact values Overflow vs Truncated precedence and offsets" {
  let ninth_base = FixedArray::make(10, b'\x80')
  for t in [0, 1, 2, 3, 0x7E, 0x7F, 0x80, 0x81, 0xFF] {
    ninth_base[9] = t.to_byte()
    let owned = ninth_base.unsafe_reinterpret_as_bytes()
    for at in [0, 1, 4] {
      let padded = FixedArray::make(40, b'\x55')
      for j in 0..<10 {
        padded.unsafe_set(at + j, owned[j])
      }
      for j in (at + 10)..<40 {
        padded.unsafe_set(j, b'\x80')
      }
      let backing = padded.unsafe_reinterpret_as_bytes()
      let view10 = backing[:at + 10]
      let expected : TestOutcome[(UInt64, Int32), @varint.VarIntError] = if t ==
        0 {
        Returned((0UL, 10))
      } else if t == 1 {
        Returned((1UL << 63, 10))
      } else {
        RaisedErr(@varint.VarIntError::Overflow(offset=at + 9))
      }
      assert_eq(ref_decode_at(view10, at), expected)
      for simd in [false, true] {
        assert_eq(cap_one(view10, at, simd), expected)
      }
      let view_long = backing[:at + 20]
      for simd in [false, true] {
        assert_eq(cap_one(view_long, at, simd), expected)
      }
      let view9 = backing[:at + 9]
      for simd in [false, true] {
        assert_eq(
          cap_one(view9, at, simd),
          RaisedErr(@varint.VarIntError::Truncated(offset=at + 9)),
        )
      }
    }
  }
  let max_bytes = b"\xFF\xFF\xFF\xFF\xFF\xFF\xFF\xFF\xFF\x01"
  assert_eq(@varint.encode_u64(0xFFFFFFFFFFFFFFFFUL), max_bytes)
  for simd in [false, true] {
    assert_eq(
      cap_one(max_bytes[:], 0, simd),
      Returned((0xFFFFFFFFFFFFFFFFUL, 10)),
    )
  }
  let over63 = b"\xFF\xFF\xFF\xFF\xFF\xFF\xFF\xFF\xFF\x00"
  for simd in [false, true] {
    assert_eq(cap_one(over63[:], 0, simd), Returned(((1UL << 63) - 1UL, 10)))
  }
  let nine_max = b"\xFF\xFF\xFF\xFF\xFF\xFF\xFF\xFF\x7F"
  for simd in [false, true] {
    assert_eq(cap_one(nine_max[:], 0, simd), Returned(((1UL << 63) - 1UL, 9)))
  }
  for p in 0..<10 {
    let v = max_bytes[:p]
    for simd in [false, true] {
      assert_eq(
        cap_one(v, 0, simd),
        RaisedErr(@varint.VarIntError::Truncated(offset=p)),
      )
    }
  }
  let ten_plus = b"\x80\x80\x80\x80\x80\x80\x80\x80\x80\x02\x00\x00\x00\x00\x00\x00"
  for simd in [false, true] {
    assert_eq(
      cap_one(ten_plus[:], 0, simd),
      RaisedErr(@varint.VarIntError::Overflow(offset=9)),
    )
  }
}

///|
test "decode_u64 length sweep 1..40 remaining and all interior terminators" {
  for rem in 1..<=40 {
    for first_term in 0..<=rem {
      for at in [0, 1, 3, 7, 15, 16, 17] {
        let view_len = rem + at
        let raw = FixedArray::make(view_len + 8, b'\xA5')
        for k in 0..<view_len {
          let byte_val = if k >= at && k - at < first_term {
            (0x80 | ((k * 13) & 0x7F)).to_byte()
          } else {
            ((k * 29 + 1) & 0x7F).to_byte()
          }
          raw.unsafe_set(k, byte_val)
        }
        // Ensure bytes between `at` and `at + first_term` are continuation bytes:
        let stop_k = at + first_term
        for k in at..<stop_k {
          raw.unsafe_set(k, (0x80 | (k & 0x7F)).to_byte())
        }
        let owned = raw.unsafe_reinterpret_as_bytes()
        let view = owned[:at + rem]
        let ref_r = ref_decode_at(view, at)
        assert_eq(cap_one(view, at, false), ref_r)
        assert_eq(cap_one(view, at, true), ref_r)
      }
    }
  }
}

///|
test "bulk decode_u64s count rules partial counts trailing garbage ignored" {
  let vals = [
    0UL, 1UL, 127UL, 128UL, 300UL, 0xFFFFFFFFUL, 0x100000000UL, 0x8000000000000000UL,
    0xFFFFFFFFFFFFFFFFUL, 42UL,
  ]
  let stream = @varint.encode_u64s(vals)
  assert_eq(stream, concat_ref(vals))
  for simd in [false, true] {
    assert_eq(
      cap_bulk(b""[:], -1, simd),
      RaisedErr(@varint.VarIntError::InvalidCount(count=-1)),
    )
    assert_eq(
      cap_bulk(stream[:], -7, simd),
      RaisedErr(@varint.VarIntError::InvalidCount(count=-7)),
    )
    assert_eq(cap_bulk(b""[:], 0, simd), Returned(([] : Array[UInt64])))
    assert_eq(cap_bulk(b"\x80\xFF"[:], 0, simd), Returned(([] : Array[UInt64])))
    for c in 0..<=vals.length() {
      assert_eq(cap_bulk(stream[:], c, simd), Returned(take_first(vals, c)))
      assert_eq(ref_decode_bulk(stream[:], c), Returned(take_first(vals, c)))
    }
    let a1 = try! @varint.decode_u64s(stream[:], vals.length(), simd~)
    let a2 = try! @varint.decode_u64s(stream[:], vals.length(), simd~)
    a1[0] = 999UL
    assert_eq(a2[0], 0UL)
    assert_eq(a2, vals)
  }
  let with_garbage = FixedArray::make(stream.length() + 20, b'\xFF')
  for j in 0..<stream.length() {
    with_garbage[j] = stream[j]
  }
  for j in 0..<20 {
    with_garbage[stream.length() + j] = b'\x80'
  }
  let gb = with_garbage.unsafe_reinterpret_as_bytes()
  for simd in [false, true] {
    assert_eq(cap_bulk(gb[:], vals.length(), simd), Returned(vals))
  }
  for c in (vals.length() + 1)..<=(vals.length() + 3) {
    for simd in [false, true] {
      assert_eq(
        cap_bulk(stream[:], c, simd),
        RaisedErr(@varint.VarIntError::Truncated(offset=stream.length())),
      )
    }
  }
  for simd in [false, true] {
    assert_eq(
      cap_bulk(b""[:], 1, simd),
      RaisedErr(@varint.VarIntError::Truncated(offset=0)),
    )
  }
}

///|
test "bulk decode_u64s exact mid-stream error offsets on SIMD and scalar paths" {
  let prefix_vals : Array[UInt64] = []
  for i in 0..<80 {
    prefix_vals.push((i * 37 % 251).to_uint64())
  }
  prefix_vals.push(1UL << 56)
  prefix_vals.push(0xFFFFFFFFFFFFFFFFUL)
  prefix_vals.push(1UL << 60)
  let good_stream = concat_ref(prefix_vals)
  assert_eq(@varint.encode_u64s(prefix_vals, simd=true), good_stream)
  assert_eq(@varint.encode_u64s(prefix_vals, simd=false), good_stream)

  for count_limit in [1, 3, 7, 15, 16, 17, 40, prefix_vals.length()] {
    let good_dec = try! @varint.decode_u64s(good_stream[:], count_limit)
    assert_eq(good_dec, take_first(prefix_vals, count_limit))
  }

  let bad_tail = FixedArray::make(good_stream.length() + 16, b'\x80')
  for j in 0..<good_stream.length() {
    bad_tail[j] = good_stream[j]
  }
  let tail_bytes = bad_tail.unsafe_reinterpret_as_bytes()
  for extra_octets in 0..<=12 {
    let view = tail_bytes[:good_stream.length() + extra_octets]
    let expected : TestOutcome[Array[UInt64], @varint.VarIntError] = if extra_octets <
      10 {
      RaisedErr(@varint.VarIntError::Truncated(offset=view.length()))
    } else {
      RaisedErr(@varint.VarIntError::Overflow(offset=good_stream.length() + 9))
    }
    assert_eq(ref_decode_bulk(view, prefix_vals.length() + 1), expected)
    for simd in [false, true] {
      assert_eq(cap_bulk(view, prefix_vals.length() + 1, simd), expected)
      assert_eq(cap_bulk(view, prefix_vals.length() + 5, simd), expected)
    }
  }

  for lead in [0, 1, 5, 16, 33, 80] {
    let pre = concat_ref(take_first(prefix_vals, lead))
    let boff = pre.length()
    for tenth in [0x02, 0x7F, 0x80, 0xFF] {
      let bad_elem = FixedArray::make(10, b'\x81')
      bad_elem[9] = tenth.to_byte()
      let be = bad_elem.unsafe_reinterpret_as_bytes()
      let suffix = FixedArray::make(20, b'\x00')
      let se = suffix.unsafe_reinterpret_as_bytes()
      let backing = concat_bytes([pre, be, se])
      let expected = RaisedErr(@varint.VarIntError::Overflow(offset=boff + 9))
      for end_extra in [0, 1, 15] {
        let view = backing[:boff + 10 + end_extra]
        assert_eq(ref_decode_bulk(view, lead + 2), expected)
        for simd in [false, true] {
          assert_eq(cap_bulk(view, lead + 2, simd), expected)
          assert_eq(cap_bulk(view, lead + 50, simd), expected)
        }
      }
      let wide = backing[:]
      assert_eq(cap_bulk(wide, lead + 5, false), expected)
      assert_eq(cap_bulk(wide, lead + 5, true), expected)
    }
    // Valid 10th octet `0x00` and `0x01` in 10-octet overlong encoding mid-stream:
    for tenth in [0, 1] {
      let ok10 = FixedArray::make(10, b'\x80')
      ok10[9] = tenth.to_byte()
      let ok10b = ok10.unsafe_reinterpret_as_bytes()
      let post = @varint.encode_u64(777UL)
      let backing = concat_bytes([pre, ok10b, post])
      let v10 = if tenth == 0 { 0UL } else { 1UL << 63 }
      let expected_vals : Array[UInt64] = []
      for i in 0..<lead {
        expected_vals.push(prefix_vals[i])
      }
      expected_vals.push(v10)
      expected_vals.push(777UL)
      for simd in [false, true] {
        assert_eq(cap_bulk(backing[:], lead + 2, simd), Returned(expected_vals))
        assert_eq(
          cap_bulk(backing[:], lead + 3, simd),
          RaisedErr(@varint.VarIntError::Truncated(offset=backing.length())),
        )
      }
    }
  }
}

///|
test "encode_u64s canonical two-pass and wide tail paths across distributions" {
  for simd in [false, true] {
    assert_eq(@varint.encode_u64s([], simd~), b"")
    assert_eq(@varint.encode_u64s([], simd~).length(), 0)
  }
  // Length-specific arrays exercising pass-1 branches and wide-store tails.
  let arrays : Array[Array[UInt64]] = [
    [],
    [0UL],
    [0xFFFFFFFFFFFFFFFFUL],
    [1UL << 56],
    [1UL << 63],
  ]
  for n in [1, 2, 3, 4, 5, 7, 8, 9, 10, 11, 16, 17, 31, 32, 33, 127, 128, 129] {
    let a0 : Array[UInt64] = []
    let a1 : Array[UInt64] = []
    let a2 : Array[UInt64] = []
    let a3 : Array[UInt64] = []
    for i in 0..<n {
      a0.push((i * 53 % 256).to_uint64())
      a1.push(((i * 7919).to_uint64() * 0x12345UL) & 0xFFFFFFFFUL)
      a2.push(
        if i % 4 == 0 {
          i.to_uint64()
        } else if i % 4 == 1 {
          (i + 128).to_uint64()
        } else if i % 4 == 2 {
          0xFFFFFFFFUL - i.to_uint64()
        } else {
          0x8000000000000000UL + i.to_uint64()
        },
      )
      a3.push(
        if i % 3 == 0 {
          (1UL << 56) + i.to_uint64()
        } else {
          0xFFFFFFFFFFFFFFFFUL - i.to_uint64()
        },
      )
    }
    arrays.push(a0)
    arrays.push(a1)
    arrays.push(a2)
    arrays.push(a3)
  }
  // Large array (> 4 * 4096 = 16384 `u32` values) to trigger vector chunk flush.
  let big_u32 : Array[UInt64] = []
  let r = test_rng(0xABCDEF1234567)
  for i in 0..<20003 {
    let x = r()
    let v = match i % 8 {
      0 => x & 0x7FUL
      1 => x & 0x3FFFUL
      2 => x & 0x1FFFFFUL
      3 => x & 0xFFFFFFFUL
      _ => x & 0xFFFFFFFFUL
    }
    big_u32.push(v)
  }
  arrays.push(big_u32)
  // Many 9- and 10-byte values mixed with small values for wide-store 9/10 arms.
  let longs : Array[UInt64] = []
  for i in 0..<300 {
    longs.push(
      if i % 5 == 0 {
        7UL
      } else if i % 5 == 1 {
        (1UL << 56) + i.to_uint64()
      } else if i % 5 == 2 {
        0x7FFFFFFFFFFFFFFFUL
      } else {
        0x8000000000000000UL + (i.to_uint64() << 20)
      },
    )
  }
  arrays.push(longs)

  for vals in arrays {
    let expected = concat_ref(vals)
    let e_scalar = @varint.encode_u64s(vals, simd=false)
    let e_simd = @varint.encode_u64s(vals, simd=true)
    assert_eq(e_scalar, expected)
    assert_eq(e_simd, expected)
    assert_eq(e_simd.length(), expected.length())
    // Round trip and subview offsets `0, 1, 3, 15` with partial counts.
    for off in [0, 1, 3, 15] {
      let pref = FixedArray::make(off, b'\xAA')
      let pref_b = pref.unsafe_reinterpret_as_bytes()
      let full_backing = concat_bytes([pref_b, expected, b"\x00\x00"])
      let view = full_backing[off:off + expected.length()]
      for simd in [false, true] {
        assert_eq(cap_bulk(view, vals.length(), simd), Returned(vals))
        if vals.length() > 0 {
          let c = vals.length() / 2
          assert_eq(cap_bulk(view, c, simd), Returned(take_first(vals, c)))
          assert_eq(cap_bulk(view, c, simd), ref_decode_bulk(view, c))
        }
      }
    }
    for simd in [false, true] {
      assert_eq(cap_bulk(expected[:], vals.length(), simd), Returned(vals))
    }
  }
}

///|
test "decode_u64s bulk kernels on 16-byte continuation-mask patterns" {
  // Exhaustively test all 65536 16-bit continuation-bit patterns `m` by mapping
  // bits `1` -> `0x80` and bits `0` -> `0x00` over >= 24 bytes (16 pattern bytes +
  // 16 extra bytes), for counts 1, 4, 16, 24 and both `simd` flags, comparing
  // against the independent reference bulk decoder and single-element steps.
  for m in 0..<65536 {
    let raw = FixedArray::make(48, b'\x00')
    for k in 0..<16 {
      raw.unsafe_set(k, if ((m >> k) & 1) != 0 { b'\x80' } else { b'\x01' })
    }
    // Fill bytes 16..47 with a mix that creates both valid tails and overflows.
    for k in 16..<48 {
      raw.unsafe_set(k, if k % 3 == 0 { b'\x00' } else { b'\x81' })
    }
    let backing = raw.unsafe_reinterpret_as_bytes()
    for pad in [0, 1] {
      let full = if pad == 0 {
        backing[:]
      } else {
        concat_bytes([b"\xAA", backing])
      }
      let view = if pad == 0 { full[0:40] } else { full[1:41] }
      for count in [1, 4, 16, 24] {
        let expected = ref_decode_bulk(view, count)
        let rs = cap_bulk(view, count, false)
        let rv = cap_bulk(view, count, true)
        assert_eq(rs, expected)
        assert_eq(rv, expected)
        match expected {
          Returned(arr) => {
            // Cross-check every decoded element against per-position `decode_u64`.
            let mut pos = 0
            for i in 0..<count {
              let (sv, used) = try! @varint.decode_u64(view, at=pos, simd=false)
              assert_eq(arr[i], sv)
              let (_, used_default) = try! @varint.decode_u64(view, at=pos)
              assert_eq(used, used_default)
              pos += used
            }
          }
          RaisedErr(_) => ()
        }
      }
    }
  }
}

///|
test "fuzz decode never panics outside VarIntError on 50000 random byte buffers" {
  let next = test_rng(0x5EED123456789AB)
  let mut ok_one = 0
  let mut trunc_one = 0
  let mut ovf_one = 0
  for trial in 0..<50000 {
    let l = match trial % 16 {
      0 => 0
      1 => 1
      2 => 7
      3 => 8
      4 => 9
      5 => 10
      6 => 15
      7 => 16
      _ => (next() % 49UL).to_int()
    }
    let pad = (next() % 18UL).to_int()
    let raw = FixedArray::make(pad + l + 16, b'\x00')
    for j in 0..<(pad + l + 16) {
      let r = next()
      let bval : Byte = if trial % 3 == 0 {
        r.to_byte()
      } else if trial % 3 == 1 {
        if (r & 3UL) != 0UL {
          b'\x80'
        } else {
          (r & 3UL).to_byte()
        }
      } else {
        let pick = r % 6UL
        if pick == 0 {
          b'\x00'
        } else if pick == 1 {
          b'\x01'
        } else if pick == 2 {
          b'\x02'
        } else if pick == 3 {
          b'\x7F'
        } else if pick == 4 {
          b'\x80'
        } else {
          b'\xFF'
        }
      }
      raw.unsafe_set(j, bval)
    }
    let backing = raw.unsafe_reinterpret_as_bytes()
    let view = backing[pad:pad + l]
    for at in [0, 1, l - 1, l, l + 1, -1] {
      let expected = ref_decode_at(view, at)
      let rs = cap_one(view, at, false)
      let rv = cap_one(view, at, true)
      assert_eq(rs, expected)
      assert_eq(rv, expected)
      match rv {
        Returned(_) => ok_one += 1
        RaisedErr(@varint.VarIntError::Truncated(offset~)) => {
          if at < 0 || at >= view.length() {
            assert_eq(offset, at)
          } else {
            assert_eq(offset, view.length())
          }
          trunc_one += 1
        }
        RaisedErr(@varint.VarIntError::Overflow(offset~)) => {
          assert_true(offset == at + 9)
          ovf_one += 1
        }
        RaisedErr(@varint.VarIntError::InvalidCount(count~)) =>
          assert_true(false, msg="unexpected InvalidCount \{count}")
      }
    }
    if trial < 12000 {
      let count = (next() % 45UL).to_int() - 1
      let expected_b = ref_decode_bulk(view, count)
      assert_eq(cap_bulk(view, count, false), expected_b)
      assert_eq(cap_bulk(view, count, true), expected_b)
    }
  }
  assert_true(ok_one > 1000, msg="ok_one=\{ok_one}")
  assert_true(trunc_one > 1000, msg="trunc_one=\{trunc_one}")
  assert_true(ovf_one > 100, msg="ovf_one=\{ovf_one}")
}

///|
test "fuzz random sequences roundtrip across unaligned views and exact errors" {
  let next = test_rng(0x99ABCDEF12345)
  for _ in 0..<3000 {
    let n = (next() % 300UL).to_int()
    let vals : Array[UInt64] = []
    for _i in 0..<n {
      let r = next()
      let v = match next() % 5UL {
        0 => r & 0x7FUL
        1 => r & 0xFFUL
        2 => r & 0xFFFFFFFFUL
        3 => r & 0x7FFFFFFFFFFFFFFFUL
        _ => r
      }
      vals.push(v)
    }
    let expected = concat_ref(vals)
    let e_s = @varint.encode_u64s(vals, simd=false)
    let e_v = @varint.encode_u64s(vals, simd=true)
    assert_eq(e_s, expected)
    assert_eq(e_v, expected)
    for off in [0, 1, 3, 15] {
      let prefix = FixedArray::make(off, b'\x5A')
      let pb = prefix.unsafe_reinterpret_as_bytes()
      let backing = concat_bytes([pb, expected, b"\xDE\xAD\xBE\xEF"])
      let view = backing[off:off + expected.length()]
      for simd in [false, true] {
        let got = try! @varint.decode_u64s(view, n, simd~)
        assert_eq(got, vals)
        // Step-wise single `decode_u64` must consume exactly matching positions.
        let mut pos = 0
        for i in 0..<n {
          let (sv, used) = try! @varint.decode_u64(view, at=pos, simd~)
          assert_eq(sv, got[i])
          pos += used
        }
        assert_true(pos <= view.length())
      }
    }
    // Random corruption / truncation of stream compared with reference oracle.
    if expected.length() > 0 {
      let corrupt = FixedArray::make(expected.length(), b'\x00')
      for j in 0..<expected.length() {
        corrupt[j] = expected[j]
      }
      let flips = 1 + (next() % 4UL).to_int()
      for _k in 0..<flips {
        let idx = (next() % expected.length().to_uint64()).to_int()
        corrupt[idx] = (next() & 0xFFUL).to_byte()
      }
      let cb = corrupt.unsafe_reinterpret_as_bytes()
      let cut = if next() % 2UL == 0 {
        (next() % expected.length().to_uint64()).to_int()
      } else {
        expected.length()
      }
      let view = cb[:cut]
      let count = n + (next() % 3UL).to_int() - 1
      assert_eq(cap_bulk(view, count, true), cap_bulk(view, count, false))
      assert_eq(cap_bulk(view, count, true), ref_decode_bulk(view, count))
    }
  }
}

///|
test "VarIntError Show to_string Eq Debug and derives" {
  let e1 = @varint.VarIntError::Truncated(offset=12)
  let e2 = @varint.VarIntError::Overflow(offset=9)
  let e3 = @varint.VarIntError::InvalidCount(count=-4)
  assert_eq(
    e1.to_string(),
    "varint: truncated input, needed next octet at byte offset 12",
  )
  assert_eq(
    e2.to_string(),
    "varint: UInt64 overflow at 10th octet byte offset 9",
  )
  assert_eq(e3.to_string(), "varint: negative decode count -4")
  assert_true(e1 == @varint.VarIntError::Truncated(offset=12))
  assert_true(e1 != @varint.VarIntError::Truncated(offset=13))
  assert_true(e1 != e2)
  assert_true(e2 != e3)
  assert_true(e1.to_string().contains("varint:"))
}

///|
test "bulk decode_u64s long continuation runs 10..30 inside and outside view" {
  for run_len in 10..<=30 {
    for suffix in [0, 1, 2] {
      let total_len = run_len + suffix + 24
      let raw = FixedArray::make(total_len, b'\x80')
      // Bytes 0..<run_len are 0x80; byte run_len is a terminator 0x01, followed by 0x00 bytes.
      raw[run_len] = b'\x01'
      for j in (run_len + 1)..<total_len {
        raw[j] = b'\x00'
      }
      let owned = raw.unsafe_reinterpret_as_bytes()
      for cut_extra in [0, 1, 3] {
        // View ends before `run_len` bytes when cut inside run (`cut` in 1..run_len+2).
        let cut = (run_len - cut_extra).max(0)
        let view = owned[:cut]
        let expected = ref_decode_bulk(view, 1)
        assert_eq(ref_decode_bulk(view, 1), cap_bulk(view, 1, false))
        assert_eq(cap_bulk(view, 1, false), expected)
        assert_eq(cap_bulk(view, 1, true), expected)
      }
      // Full view contains at least 10 octets from byte 0:
      let full_view = owned[:run_len + suffix + 1]
      let expected_full = ref_decode_bulk(full_view, 1)
      assert_eq(cap_bulk(full_view, 1, false), expected_full)
      assert_eq(cap_bulk(full_view, 1, true), expected_full)
      // Offset stream position with leading valid values then long run:
      let lead = b"\x01\x02\x03\x04"
      let lead_b = concat_bytes([lead, owned])
      let v2 = lead_b[lead.length():lead.length() + run_len + suffix + 1]
      let exp2 = ref_decode_bulk(v2, 5)
      assert_eq(cap_bulk(v2, 5, false), exp2)
      assert_eq(cap_bulk(v2, 5, true), exp2)
    }
  }
}
