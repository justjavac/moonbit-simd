///|
/// Largest prime below 65536; the modulus for both Adler-32 component sums.
const MOD_ADLER : UInt32 = 65521U

///|
/// `UInt64` form of `MOD_ADLER` for batch accumulators and modulo reductions.
const MOD_ADLER64 : UInt64 = 65521UL

///|
/// Maximum bytes accumulated between modulo reductions, matching zlib's `NMAX`.
///
/// Proof (`BASE = 65521`, maximum byte `255`, starting sums `s1_0 <= BASE - 1`
/// and `s2_0 <= BASE - 1`): after `n` bytes, exact integer sums satisfy
/// `s1 = s1_0 + sum(b_j) <= (BASE - 1) + 255*n` and
/// `s2 = s2_0 + n*s1_0 + sum((n - j + 1)*b_j) <= (n + 1)*(BASE - 1) + 255*n*(n + 1)/2`.
/// At `n = 5552` this gives `s1 <= 1481280` and `s2 <= 4294690200`, which is below
/// `2^32 - 1 = 4294967295` (margin `277095`). At `n = 5553` the `s2` bound is
/// `4296171735 > 2^32 - 1`, so `5552` is the largest safe `UInt32` deferral count.
/// Batch sums are also held in `UInt64` locals, adding a further ~4.3e9 factor of
/// headroom above `s2_max`, so accumulators can never wrap before `% BASE`.
const NMAX : Int32 = 5552

///|
/// Reduces both 16-bit halves of a zlib-style packed initial checksum modulo
/// `65521` and returns the canonical packed `(s2 << 16) | s1` with halves `< BASE`.
fn normalize_initial(initial : UInt32) -> UInt32 {
  let s1 = (initial & 0xFFFFU) % MOD_ADLER
  let s2 = (initial >> 16) % MOD_ADLER
  (s2 << 16) | s1
}

///|
/// Computes Adler-32 of `data` starting from packed checksum `initial` using
/// `UInt64` batch accumulators over batches of at most `NMAX` bytes.
///
/// Each 16-bit half of `initial` is reduced modulo `65521` before accumulation,
/// so an empty `data` returns `normalize_initial(initial)`. Every batch ends
/// with reduced sums `< 65521`, making the returned value always finalized.
fn adler32_scalar(initial : UInt32, data : BytesView) -> UInt32 {
  let init = normalize_initial(initial)
  let mut s1 = (init & 0xFFFFU).to_uint64()
  let mut s2 = (init >> 16).to_uint64()
  let len = data.length()
  if len == 0 {
    return init
  }
  let buffer = data.data()
  let base = data.start_offset()
  let mut pos = 0
  while pos < len {
    let rem = len - pos
    let n = if rem < NMAX { rem } else { NMAX }
    let end = pos + n
    // Unrolled 4-byte steps hide loop overhead inside the NMAX-bounded batch.
    let mut i = pos
    let unroll_end = pos + n / 4 * 4
    while i < unroll_end {
      s1 += buffer.unsafe_get(base + i).to_uint64()
      s2 += s1
      s1 += buffer.unsafe_get(base + i + 1).to_uint64()
      s2 += s1
      s1 += buffer.unsafe_get(base + i + 2).to_uint64()
      s2 += s1
      s1 += buffer.unsafe_get(base + i + 3).to_uint64()
      s2 += s1
      i += 4
    }
    while i < end {
      s1 += buffer.unsafe_get(base + i).to_uint64()
      s2 += s1
      i += 1
    }
    s1 = s1 % MOD_ADLER64
    s2 = s2 % MOD_ADLER64
    pos = end
  }
  (s2 << 16).to_uint() | s1.to_uint()
}
