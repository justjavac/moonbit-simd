///|
/// Rounded memory geometry for a validated Argon2 parameter set:
/// `blocks` (`m' = 4 * lanes * floor(memory / (4 * lanes))`), `lane_length`
/// (blocks per lane `q = m' / lanes`), and `segment_length` (blocks per slice
/// `seg = lane_length / 4`).
priv struct Geometry {
  blocks : Int32
  lane_length : Int32
  segment_length : Int32
}

///|
/// Validates all caller parameters in the documented precedence order without
/// allocating any arena or reading any input byte:
/// `lanes` -> `passes` -> `out_len` -> `memory` -> `salt`.
///
/// `memory` (in KiB) must satisfy `8 * lanes <= memory <= 1048576`; the
/// `8 * lanes` product is computed in `Int64` so hostile values never overflow
/// `Int32`. `lanes` must be in `1..=16777215`, `passes` in `1..=16777216`,
/// `out_len` in `4..=16777216`, and `salt_len >= 8`.
fn validate_params(
  memory : Int32,
  passes : Int32,
  lanes : Int32,
  out_len : Int32,
  salt_len : Int32,
) -> Unit raise Argon2Error {
  if lanes < 1 || lanes > MAX_LANES {
    raise InvalidLanes(lanes~)
  }
  if passes < 1 || passes > MAX_PASSES {
    raise InvalidPasses(passes~)
  }
  if out_len < 4 || out_len > MAX_OUT_LEN {
    raise InvalidOutputLength(length=out_len)
  }
  let memory64 = memory.to_int64()
  if memory64 < 8L * lanes.to_int64() || memory64 > MAX_MEMORY_KIB.to_int64() {
    raise InvalidMemory(memory~)
  }
  if salt_len < MIN_SALT_LENGTH {
    raise InvalidSaltLength(length=salt_len)
  }
}

///|
/// Computes the rounded memory geometry after `validate_params` has succeeded.
///
/// All divisions/multiplications use `Int64` so no intermediate overflows
/// `Int32`; since `memory <= MAX_MEMORY_KIB` (`2^20` KiB), `blocks <= memory`
/// and `(blocks + 3) * 128` words fit comfortably in `Int`.
fn geometry_of(memory : Int32, lanes : Int32) -> Geometry {
  let seg64 = memory.to_int64() / (4L * lanes.to_int64())
  let seg = seg64.to_int()
  let lane_length = seg * 4
  { blocks: lane_length * lanes, lane_length, segment_length: seg, }
}

///|
/// Computes the 64-byte initial hash `H0` (BLAKE2b-512, RFC 9106 §3.2) into
/// `h0_out[0..64]` from the requested (pre-rounding) `memory` in KiB.
///
/// Field order (all 32-bit fields little-endian): `lanes`, `out_len`, requested
/// `memory`, `passes`, version (`19`), kind code (`0`/`1`/`2`), then
/// `LE32(len) || bytes` for `password`, `salt`, `secret`, and `ad` in that order.
/// `h0_out.length()` must be at least 64. Never mutates any input view.
fn compute_h0(
  h0_out : FixedArray[Byte],
  lanes : Int32,
  out_len : Int32,
  memory : Int32,
  passes : Int32,
  kind_code : Int32,
  password : BytesView,
  salt : BytesView,
  secret : BytesView,
  ad : BytesView,
) -> Unit {
  let st = blake2b_new(64)
  let le = FixedArray::make(4, b'\x00')
  put_le32_fixed(le, 0, lanes)
  blake2b_write_fixed(st, le, 0, 4)
  put_le32_fixed(le, 0, out_len)
  blake2b_write_fixed(st, le, 0, 4)
  put_le32_fixed(le, 0, memory)
  blake2b_write_fixed(st, le, 0, 4)
  put_le32_fixed(le, 0, passes)
  blake2b_write_fixed(st, le, 0, 4)
  put_le32_fixed(le, 0, ARGON2_VERSION)
  blake2b_write_fixed(st, le, 0, 4)
  put_le32_fixed(le, 0, kind_code)
  blake2b_write_fixed(st, le, 0, 4)
  put_le32_fixed(le, 0, password.length())
  blake2b_write_fixed(st, le, 0, 4)
  blake2b_write_view(st, password)
  put_le32_fixed(le, 0, salt.length())
  blake2b_write_fixed(st, le, 0, 4)
  blake2b_write_view(st, salt)
  put_le32_fixed(le, 0, secret.length())
  blake2b_write_fixed(st, le, 0, 4)
  blake2b_write_view(st, secret)
  put_le32_fixed(le, 0, ad.length())
  blake2b_write_fixed(st, le, 0, 4)
  blake2b_write_view(st, ad)
  blake2b_final(st, h0_out, 0)
}
