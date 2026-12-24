///|
/// Builds a valid overlong encoding of canonical `enc` with `extra` additional
/// octets (`extra >= 1`, `enc.length() + extra <= 10`) that ends in `0x00`, so
/// its value is unchanged and both `decode_u64` and `@mv.decode` agree exactly.
fn cross_overlong(enc : Bytes, extra : Int32) -> Bytes {
  let base_len = enc.length()
  let total = base_len + extra
  let out = FixedArray::make(total, b'\x00')
  for j in 0..<(base_len - 1) {
    out[j] = enc[j]
  }
  out[base_len - 1] = (enc[base_len - 1].to_int() | 0x80).to_byte()
  for j in base_len..<(total - 1) {
    out[j] = b'\x80'
  }
  out[total - 1] = b'\x00'
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Concatenates `parts` into a fresh exact-length `Bytes` via core `Buffer`.
fn cross_concat_parts(parts : Array[Bytes]) -> Bytes {
  let buf = @core_buf.Buffer()
  for p in parts {
    buf.write_bytesview(p[:])
  }
  buf.to_bytes()
}

///|
test "cross-check encode_u64 size and decode_u64 vs moonvar on 60000 values" {
  let vals : Array[UInt64] = [
    0UL, 1UL, 127UL, 128UL, 129UL, 255UL, 300UL, 16383UL, 16384UL, 2097151UL, 2097152UL,
    4294967295UL, 4294967296UL, 0x7FFFFFFFFFFFFFFFUL, 0x8000000000000000UL, 0xFFFFFFFFFFFFFFFFUL,
  ]
  for k in 0..<64 {
    vals.push(1UL << k)
    if k > 0 {
      vals.push((1UL << k) - 1UL)
    }
  }
  let next = make_xorshift64(0x112233445566UL)
  for _ in 0..<60000 {
    let r = next()
    let v = match next() % 6UL {
      0 => r & 0x7FUL
      1 => r & 0xFFUL
      2 => r & 0x3FFFUL
      3 => r & 0xFFFFFFFFUL
      4 => r & 0x7FFFFFFFFFFFFFFFUL
      _ => r
    }
    vals.push(v)
  }
  for v in vals {
    let mv_enc = @mv.encode(v)
    let e_s = @varint.encode_u64(v, simd=false)
    let e_v = @varint.encode_u64(v, simd=true)
    assert_eq(e_s, mv_enc)
    assert_eq(e_v, mv_enc)
    assert_eq(@mv.size(v), e_v.length())
    for simd in [false, true] {
      assert_eq(try! @varint.decode_u64(e_v[:], simd~), (v, e_v.length()))
    }
    assert_eq(try! @mv.decode(mv_enc[:]), (v, e_v.length()))
  }
}

///|
test "cross-check overlong valid encodings with 10th octet 0 or 1 vs moonvar" {
  let next = make_xorshift64(0xABCDEF001122UL)
  for _ in 0..<20000 {
    let v = next()
    let canon = @varint.encode_u64(v)
    let max_extra = 10 - canon.length()
    if max_extra > 0 {
      let extra = 1 + (next() % max_extra.to_uint64()).to_int()
      let over = cross_overlong(canon, extra)
      let used_exp = canon.length() + extra
      assert_eq(over.length(), used_exp)
      for simd in [false, true] {
        assert_eq(try! @varint.decode_u64(over[:], simd~), (v, used_exp))
      }
      assert_eq(try! @mv.decode(over[:]), (v, used_exp))
      assert_eq(
        try! @mv.decode(over[:]),
        try! @varint.decode_u64(over[:], simd=false),
      )
    }
    // Random 10-octet encoding with 10th octet `0` or `1` (fits u64 by definition).
    let raw = FixedArray::make(10, b'\x80')
    for j in 0..<9 {
      raw[j] = (next() | 0x80UL).to_byte()
    }
    raw[9] = if next() % 2UL == 0 { b'\x00' } else { b'\x01' }
    let ten = raw.unsafe_reinterpret_as_bytes()
    for simd in [false, true] {
      assert_eq(try! @varint.decode_u64(ten[:], simd~), try! @mv.decode(ten[:]))
    }
  }
}

///|
test "cross-check decode_u64 at offsets and bulk decode_u64s on canonical streams vs moonvar" {
  for n in [0, 1, 2, 7, 16, 31, 64, 257] {
    for param in [0, 1, 2] {
      let vals = seq_values(n, param)
      // Mix in full u64 values and explicit boundaries for streams beyond param.
      let mixed : Array[UInt64] = []
      for i in 0..<vals.length() {
        if i % 9 == 0 {
          mixed.push(0xFFFFFFFFFFFFFFFFUL - vals[i])
        } else if i % 9 == 4 {
          mixed.push(1UL << (i % 64))
        } else {
          mixed.push(vals[i])
        }
      }
      let stream = moonvar_encode_seq(mixed)
      assert_eq(stream, @varint.encode_u64s(mixed, simd=false))
      assert_eq(stream, @varint.encode_u64s(mixed, simd=true))
      for off in [0, 1, 3, 15] {
        let backing = cross_concat_parts([
          FixedArray::make(off, b'\x5A').unsafe_reinterpret_as_bytes(),
          stream,
          b"\xEE\xEE",
        ])
        let view = backing[off:off + stream.length()]
        for simd in [false, true] {
          // `decode_u64s` returns exact `count` values and agrees with moonvar loop.
          let got = try! @varint.decode_u64s(view, n, simd~)
          assert_eq(got, mixed)
          assert_eq(got, moonvar_decode_seq(view, n))
          // Partial counts 0, n/3, n (and n-1 when n > 0) ignore trailing values.
          for c in [0, n / 3, if n > 0 { n - 1 } else { 0 }, n] {
            let part_own = try! @varint.decode_u64s(view, c, simd~)
            assert_eq(part_own, moonvar_decode_seq(view, c))
          }
        }
        // `decode_u64` at value-start offsets tracks `moonvar` `(value, used)` progression.
        let mut at_own = 0
        let mut at_mv = 0
        for expected_v in mixed {
          let (v_s, u_s) = try! @varint.decode_u64(view, at=at_own, simd=false)
          let (v_v, u_v) = try! @varint.decode_u64(view, at=at_own, simd=true)
          let (mv_v, mv_u) = try! @mv.decode(view, at=at_mv)
          assert_eq((v_s, u_s), (v_v, u_v))
          assert_eq((v_s, u_s), (mv_v, mv_u))
          assert_eq(v_s, expected_v)
          at_own += u_s
          at_mv += mv_u
        }
        assert_eq(at_own, stream.length())
        assert_eq(at_mv, stream.length())
      }
    }
  }
}

///|
test "documented semantic differences vs moonvar on strict u64 overflow" {
  // 10th octet `0x02` (data bits above bit 63, MSB clear):
  // ours raises `Overflow(offset=9)`; moonvar shifts `(0x02 & 0x7f) << 63` dropping bits.
  let ten_02 = b"\x80\x80\x80\x80\x80\x80\x80\x80\x80\x02"
  for simd in [false, true] {
    let own : Result[(UInt64, Int32), @varint.VarIntError] = try
      @varint.decode_u64(ten_02[:], simd~)
    catch {
      e => Err(e)
    } noraise {
      r => Ok(r)
    }
    assert_eq(own, Err(@varint.VarIntError::Overflow(offset=9)))
  }
  let mv_on_02 : Result[(UInt64, Int32), @mv.Refused] = try
    @mv.decode(ten_02[:])
  catch {
    e => Err(e)
  } noraise {
    r => Ok(r)
  }
  match mv_on_02 {
    Ok((mv_v, mv_used)) => {
      assert_eq(mv_used, 10)
      assert_eq(mv_v, 0UL)
    }
    Err(_) =>
      assert_true(
        false,
        msg="moonvar expected to return wrapped value for 10th octet 0x02",
      )
  }
  // 10 continuation octets (`0x80` x 10): ours raises `Overflow(offset=9)`
  // (10th octet present and not 0/1), while moonvar raises `Exceeded` on 11th-octet check.
  let ten_cont = b"\x80\x80\x80\x80\x80\x80\x80\x80\x80\x80"
  for simd in [false, true] {
    let own : Result[(UInt64, Int32), @varint.VarIntError] = try
      @varint.decode_u64(ten_cont[:], simd~)
    catch {
      e => Err(e)
    } noraise {
      r => Ok(r)
    }
    assert_eq(own, Err(@varint.VarIntError::Overflow(offset=9)))
  }
  let mv_on_cont : Result[(UInt64, Int32), @mv.Refused] = try
    @mv.decode(ten_cont[:])
  catch {
    e => Err(e)
  } noraise {
    r => Ok(r)
  }
  match mv_on_cont {
    Err(@mv.Refused::Exceeded(..)) => ()
    _ =>
      assert_true(
        false,
        msg="moonvar expected to raise Exceeded on 10 continuation octets",
      )
  }
  // Bulk `decode_u64s` also raises strict `Overflow(offset=9)` where moonvar loop
  // would wrap value 0 silently.
  let bulk_own : Result[Array[UInt64], @varint.VarIntError] = try
    @varint.decode_u64s(ten_02[:], 1, simd=true)
  catch {
    e => Err(e)
  } noraise {
    r => Ok(r)
  }
  assert_eq(bulk_own, Err(@varint.VarIntError::Overflow(offset=9)))
}
