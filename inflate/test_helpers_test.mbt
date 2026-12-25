///|
/// Decodes an even-length lowercase ASCII hex string into freshly allocated `Bytes`.
fn vec_hex_bytes(s : String) -> Bytes {
  let n = s.length() / 2
  let out : FixedArray[Byte] = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    let hi = s[i * 2].to_int()
    let lo = s[i * 2 + 1].to_int()
    let h = if hi >= 97 { hi - 87 } else { hi - 48 }
    let l = if lo >= 97 { lo - 87 } else { lo - 48 }
    out.unsafe_set(i, ((h << 4) | l).to_byte())
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Computes 32-bit FNV-1a (`0x811C9DC5` offset basis, `0x01000193` prime) of `b`
/// using wrapping `UInt32` arithmetic matching Python `& 0xFFFFFFFF` oracle.
fn vec_fnv1a32(b : Bytes) -> UInt32 {
  let mut h = 0x811C9DC5U
  for i in 0..<b.length() {
    h = (h ^ b.unsafe_get(i).to_uint()) * 0x01000193U
  }
  h
}

///|
/// Non-raising outcome of `@inflate.inflate` for parity and exact-error assertions.
#derive(Eq, Debug)
priv enum InfOutcome {
  InfOk(Bytes)
  InfErr(@inflate.InflateError)
}

///|
/// Non-raising wrapper around `@inflate.inflate` capturing `InflateError` into `InfOutcome`.
fn inf_catch(
  input : BytesView,
  max_output : Int32,
  expected_size : Int32,
  simd : Bool,
) -> InfOutcome {
  try @inflate.inflate(input, max_output~, expected_size~, simd~) catch {
    e => InfErr(e)
  } noraise {
    out => InfOk(out)
  }
}

///|
/// Places `data` into fresh padded backing `Bytes` at byte `offset` with nonzero
/// prefix/suffix canary bytes (`0xA5` and deterministic non-zero values).
fn vec_pad_backing(data : Bytes, offset : Int32, tail_pad : Int32) -> Bytes {
  let total = offset + data.length() + tail_pad
  let out : FixedArray[Byte] = FixedArray::make(total, b'\xA5')
  for i in 0..<offset {
    out.unsafe_set(i, ((0x31 + i * 17) & 0xFF).to_byte())
  }
  if data.length() > 0 {
    out.blit_from_bytes(offset, data, 0, data.length())
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Deterministic xorshift32 step for black-box differential and fuzz tests.
fn test_next_u32(s : UInt32) -> UInt32 {
  let mut x = s
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  x
}
