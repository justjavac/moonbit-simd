///|
/// Converts one lowercase ASCII hex code unit to `0..15`; aborts on non-hex input.
fn t_hex_digit(c : UInt16) -> Int32 {
  let v = c.to_int()
  if v >= 48 && v <= 57 {
    v - 48
  } else if v >= 97 && v <= 102 {
    v - 87
  } else {
    abort("invalid lowercase hex digit in test")
  }
}

///|
/// Decodes an even-length lowercase ASCII hex string into freshly allocated `Bytes`.
fn t_hex_bytes(s : String) -> Bytes {
  if s.length() % 2 != 0 {
    abort("odd hex string length in test")
  }
  let n = s.length() / 2
  let out = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    let v = (t_hex_digit(s[i * 2]) << 4) | t_hex_digit(s[i * 2 + 1])
    out.unsafe_set(i, v.to_byte())
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Deterministic closed-form byte `i` for `seed` (matches Python test oracle).
#inline
fn t_pattern_byte(i : Int32, seed : Int32) -> Byte {
  ((i * 131 + (i >> 5) * 17 + seed) & 255).to_byte()
}

///|
/// Builds `n` deterministic pattern bytes with `t_pattern_byte(i, seed)`.
fn t_pattern_bytes(n : Int32, seed : Int32) -> Bytes {
  let arr = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    arr[i] = t_pattern_byte(i, seed)
  }
  arr.unsafe_reinterpret_as_bytes()
}

///|
/// Builds `n` pseudo-random bytes via a wrapping `UInt32` LCG from `seed`.
fn t_lcg_bytes(n : Int32, seed : UInt32) -> Bytes {
  let arr = FixedArray::make(n, b'\x00')
  let mut st = seed
  for i in 0..<n {
    st = st * 1664525U + 1013904223U
    arr[i] = (st >> 24).to_byte()
  }
  arr.unsafe_reinterpret_as_bytes()
}

///|
/// Concatenates two byte sequences into a freshly allocated `Bytes` value.
fn t_concat_bytes(a : Bytes, b : Bytes) -> Bytes {
  let out = FixedArray::make(a.length() + b.length(), b'\x00')
  if a.length() > 0 {
    out.blit_from_bytes(0, a, 0, a.length())
  }
  if b.length() > 0 {
    out.blit_from_bytes(a.length(), b, 0, b.length())
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
test "md5 test helpers decode hex and pattern bytes correctly" {
  assert_eq(t_hex_bytes("900150983cd24fb0d6963f7d28e17f72"), @md5.hash(b"abc"))
  assert_eq(t_hex_bytes("").length(), 0)
  let p = t_pattern_bytes(40, 7)
  assert_eq(p.length(), 40)
  for i in 0..<40 {
    assert_eq(p[i], t_pattern_byte(i, 7))
  }
  let a = t_lcg_bytes(32, 1U)
  let b = t_lcg_bytes(32, 1U)
  assert_eq(a, b)
}
