///|
/// Canonical unsigned LEB128 octet count of `value` (`UInt64`) in `1..=10`
/// using a plain right-shift loop (`value >> 7` until `< 0x80`). On native MSVC
/// `UInt64::clz` lowers to a non-inlined software runtime call while a simple
/// shift loop stays inline C arithmetic and measures faster end-to-end in
/// `encode_u64s` sizing (see `README.md` performance notes).
#inline
fn leb128_size_loop(value : UInt64) -> Int32 {
  let mut rest = value >> 7
  let mut n = 1
  while rest >= 1UL {
    n += 1
    rest = rest >> 7
  }
  n
}
