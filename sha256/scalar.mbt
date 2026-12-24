///|
/// Rotates a 32-bit word right by `n` bits (`1 <= n <= 31` for rotation semantics).
#inline
fn rotr32(x : UInt32, n : Int32) -> UInt32 {
  (x >> n) | (x << (32 - n))
}

///|
/// SHA-256 small sigma 0 (`w` rotated right 7 and 18 XOR logical shift right 3).
#inline
fn sig0(w : UInt32) -> UInt32 {
  rotr32(w, 7) ^ rotr32(w, 18) ^ (w >> 3)
}

///|
/// SHA-256 small sigma 1 (`w` rotated right 17 and 19 XOR logical shift right 10).
#inline
fn sig1(w : UInt32) -> UInt32 {
  rotr32(w, 17) ^ rotr32(w, 19) ^ (w >> 10)
}

///|
/// SHA-256 big sigma 0 (`w` rotated right 2, 13, and 22 XORed).
#inline
fn sum0(w : UInt32) -> UInt32 {
  rotr32(w, 2) ^ rotr32(w, 13) ^ rotr32(w, 22)
}

///|
/// SHA-256 big sigma 1 (`w` rotated right 6, 11, and 25 XORed).
#inline
fn sum1(w : UInt32) -> UInt32 {
  rotr32(w, 6) ^ rotr32(w, 11) ^ rotr32(w, 25)
}

///|
/// SHA-256 choice function `ch(e, f, g) = (e & f) ^ (!e & g)`.
#inline
fn ch(e : UInt32, f : UInt32, g : UInt32) -> UInt32 {
  (e & f) ^ (e.lnot() & g)
}

///|
/// SHA-256 majority function `maj(a, b, c) = (a & b) ^ (a & c) ^ (b & c)`.
#inline
fn maj(a : UInt32, b : UInt32, c : UInt32) -> UInt32 {
  (a & b) ^ (a & c) ^ (b & c)
}

///|
/// Scalar SHA-256 compression over `nblocks` contiguous 64-byte blocks of `data`
/// starting at absolute byte offset `start`, accumulating into 8-word `state`.
///
/// Caller guarantees `state.length() == 8` (all `state` indices below are
/// compile-time literals in `0..<8`), `nblocks >= 0`, and
/// `start + nblocks * 64 <= data.length()` (so `start + b * 64` never overflows
/// `Int` and every word read stays inside `data`). Allocates one 64-word
/// schedule `FixedArray[UInt32]` per call outside the block loop and reuses it
/// for every block (zero per-block allocations). All 16 big-endian word loads,
/// 48 schedule expansions, and 64 rounds are straight-line unrolled with local
/// `a..h` `UInt32` variables; every `w.unsafe_get`/`w.unsafe_set` index is a
/// compile-time literal in `0..<64` because `w.length() == 64`. Round constants
/// are inlined immediates from upstream `SHA256_RK`. Adapted from
/// `src/sha256/soft.rs` and `src/sha256/soft/compact.rs` (round form matching
/// `soft/unroll.rs` `round`).
fn compress_scalar_blocks(
  state : FixedArray[UInt32],
  data : Bytes,
  start : Int32,
  nblocks : Int32,
) -> Unit {
  let w = FixedArray::make(64, 0U)
  for b in 0..<nblocks {
    let off = start + b * block_len_bytes
    w.unsafe_set(0, data.unsafe_read_uint32_be(off + 0))
    w.unsafe_set(1, data.unsafe_read_uint32_be(off + 4))
    w.unsafe_set(2, data.unsafe_read_uint32_be(off + 8))
    w.unsafe_set(3, data.unsafe_read_uint32_be(off + 12))
    w.unsafe_set(4, data.unsafe_read_uint32_be(off + 16))
    w.unsafe_set(5, data.unsafe_read_uint32_be(off + 20))
    w.unsafe_set(6, data.unsafe_read_uint32_be(off + 24))
    w.unsafe_set(7, data.unsafe_read_uint32_be(off + 28))
    w.unsafe_set(8, data.unsafe_read_uint32_be(off + 32))
    w.unsafe_set(9, data.unsafe_read_uint32_be(off + 36))
    w.unsafe_set(10, data.unsafe_read_uint32_be(off + 40))
    w.unsafe_set(11, data.unsafe_read_uint32_be(off + 44))
    w.unsafe_set(12, data.unsafe_read_uint32_be(off + 48))
    w.unsafe_set(13, data.unsafe_read_uint32_be(off + 52))
    w.unsafe_set(14, data.unsafe_read_uint32_be(off + 56))
    w.unsafe_set(15, data.unsafe_read_uint32_be(off + 60))
    w.unsafe_set(
      16,
      w.unsafe_get(0) +
      sig0(w.unsafe_get(1)) +
      w.unsafe_get(9) +
      sig1(w.unsafe_get(14)),
    )
    w.unsafe_set(
      17,
      w.unsafe_get(1) +
      sig0(w.unsafe_get(2)) +
      w.unsafe_get(10) +
      sig1(w.unsafe_get(15)),
    )
    w.unsafe_set(
      18,
      w.unsafe_get(2) +
      sig0(w.unsafe_get(3)) +
      w.unsafe_get(11) +
      sig1(w.unsafe_get(16)),
    )
    w.unsafe_set(
      19,
      w.unsafe_get(3) +
      sig0(w.unsafe_get(4)) +
      w.unsafe_get(12) +
      sig1(w.unsafe_get(17)),
    )
    w.unsafe_set(
      20,
      w.unsafe_get(4) +
      sig0(w.unsafe_get(5)) +
      w.unsafe_get(13) +
      sig1(w.unsafe_get(18)),
    )
    w.unsafe_set(
      21,
      w.unsafe_get(5) +
      sig0(w.unsafe_get(6)) +
      w.unsafe_get(14) +
      sig1(w.unsafe_get(19)),
    )
    w.unsafe_set(
      22,
      w.unsafe_get(6) +
      sig0(w.unsafe_get(7)) +
      w.unsafe_get(15) +
      sig1(w.unsafe_get(20)),
    )
    w.unsafe_set(
      23,
      w.unsafe_get(7) +
      sig0(w.unsafe_get(8)) +
      w.unsafe_get(16) +
      sig1(w.unsafe_get(21)),
    )
    w.unsafe_set(
      24,
      w.unsafe_get(8) +
      sig0(w.unsafe_get(9)) +
      w.unsafe_get(17) +
      sig1(w.unsafe_get(22)),
    )
    w.unsafe_set(
      25,
      w.unsafe_get(9) +
      sig0(w.unsafe_get(10)) +
      w.unsafe_get(18) +
      sig1(w.unsafe_get(23)),
    )
    w.unsafe_set(
      26,
      w.unsafe_get(10) +
      sig0(w.unsafe_get(11)) +
      w.unsafe_get(19) +
      sig1(w.unsafe_get(24)),
    )
    w.unsafe_set(
      27,
      w.unsafe_get(11) +
      sig0(w.unsafe_get(12)) +
      w.unsafe_get(20) +
      sig1(w.unsafe_get(25)),
    )
    w.unsafe_set(
      28,
      w.unsafe_get(12) +
      sig0(w.unsafe_get(13)) +
      w.unsafe_get(21) +
      sig1(w.unsafe_get(26)),
    )
    w.unsafe_set(
      29,
      w.unsafe_get(13) +
      sig0(w.unsafe_get(14)) +
      w.unsafe_get(22) +
      sig1(w.unsafe_get(27)),
    )
    w.unsafe_set(
      30,
      w.unsafe_get(14) +
      sig0(w.unsafe_get(15)) +
      w.unsafe_get(23) +
      sig1(w.unsafe_get(28)),
    )
    w.unsafe_set(
      31,
      w.unsafe_get(15) +
      sig0(w.unsafe_get(16)) +
      w.unsafe_get(24) +
      sig1(w.unsafe_get(29)),
    )
    w.unsafe_set(
      32,
      w.unsafe_get(16) +
      sig0(w.unsafe_get(17)) +
      w.unsafe_get(25) +
      sig1(w.unsafe_get(30)),
    )
    w.unsafe_set(
      33,
      w.unsafe_get(17) +
      sig0(w.unsafe_get(18)) +
      w.unsafe_get(26) +
      sig1(w.unsafe_get(31)),
    )
    w.unsafe_set(
      34,
      w.unsafe_get(18) +
      sig0(w.unsafe_get(19)) +
      w.unsafe_get(27) +
      sig1(w.unsafe_get(32)),
    )
    w.unsafe_set(
      35,
      w.unsafe_get(19) +
      sig0(w.unsafe_get(20)) +
      w.unsafe_get(28) +
      sig1(w.unsafe_get(33)),
    )
    w.unsafe_set(
      36,
      w.unsafe_get(20) +
      sig0(w.unsafe_get(21)) +
      w.unsafe_get(29) +
      sig1(w.unsafe_get(34)),
    )
    w.unsafe_set(
      37,
      w.unsafe_get(21) +
      sig0(w.unsafe_get(22)) +
      w.unsafe_get(30) +
      sig1(w.unsafe_get(35)),
    )
    w.unsafe_set(
      38,
      w.unsafe_get(22) +
      sig0(w.unsafe_get(23)) +
      w.unsafe_get(31) +
      sig1(w.unsafe_get(36)),
    )
    w.unsafe_set(
      39,
      w.unsafe_get(23) +
      sig0(w.unsafe_get(24)) +
      w.unsafe_get(32) +
      sig1(w.unsafe_get(37)),
    )
    w.unsafe_set(
      40,
      w.unsafe_get(24) +
      sig0(w.unsafe_get(25)) +
      w.unsafe_get(33) +
      sig1(w.unsafe_get(38)),
    )
    w.unsafe_set(
      41,
      w.unsafe_get(25) +
      sig0(w.unsafe_get(26)) +
      w.unsafe_get(34) +
      sig1(w.unsafe_get(39)),
    )
    w.unsafe_set(
      42,
      w.unsafe_get(26) +
      sig0(w.unsafe_get(27)) +
      w.unsafe_get(35) +
      sig1(w.unsafe_get(40)),
    )
    w.unsafe_set(
      43,
      w.unsafe_get(27) +
      sig0(w.unsafe_get(28)) +
      w.unsafe_get(36) +
      sig1(w.unsafe_get(41)),
    )
    w.unsafe_set(
      44,
      w.unsafe_get(28) +
      sig0(w.unsafe_get(29)) +
      w.unsafe_get(37) +
      sig1(w.unsafe_get(42)),
    )
    w.unsafe_set(
      45,
      w.unsafe_get(29) +
      sig0(w.unsafe_get(30)) +
      w.unsafe_get(38) +
      sig1(w.unsafe_get(43)),
    )
    w.unsafe_set(
      46,
      w.unsafe_get(30) +
      sig0(w.unsafe_get(31)) +
      w.unsafe_get(39) +
      sig1(w.unsafe_get(44)),
    )
    w.unsafe_set(
      47,
      w.unsafe_get(31) +
      sig0(w.unsafe_get(32)) +
      w.unsafe_get(40) +
      sig1(w.unsafe_get(45)),
    )
    w.unsafe_set(
      48,
      w.unsafe_get(32) +
      sig0(w.unsafe_get(33)) +
      w.unsafe_get(41) +
      sig1(w.unsafe_get(46)),
    )
    w.unsafe_set(
      49,
      w.unsafe_get(33) +
      sig0(w.unsafe_get(34)) +
      w.unsafe_get(42) +
      sig1(w.unsafe_get(47)),
    )
    w.unsafe_set(
      50,
      w.unsafe_get(34) +
      sig0(w.unsafe_get(35)) +
      w.unsafe_get(43) +
      sig1(w.unsafe_get(48)),
    )
    w.unsafe_set(
      51,
      w.unsafe_get(35) +
      sig0(w.unsafe_get(36)) +
      w.unsafe_get(44) +
      sig1(w.unsafe_get(49)),
    )
    w.unsafe_set(
      52,
      w.unsafe_get(36) +
      sig0(w.unsafe_get(37)) +
      w.unsafe_get(45) +
      sig1(w.unsafe_get(50)),
    )
    w.unsafe_set(
      53,
      w.unsafe_get(37) +
      sig0(w.unsafe_get(38)) +
      w.unsafe_get(46) +
      sig1(w.unsafe_get(51)),
    )
    w.unsafe_set(
      54,
      w.unsafe_get(38) +
      sig0(w.unsafe_get(39)) +
      w.unsafe_get(47) +
      sig1(w.unsafe_get(52)),
    )
    w.unsafe_set(
      55,
      w.unsafe_get(39) +
      sig0(w.unsafe_get(40)) +
      w.unsafe_get(48) +
      sig1(w.unsafe_get(53)),
    )
    w.unsafe_set(
      56,
      w.unsafe_get(40) +
      sig0(w.unsafe_get(41)) +
      w.unsafe_get(49) +
      sig1(w.unsafe_get(54)),
    )
    w.unsafe_set(
      57,
      w.unsafe_get(41) +
      sig0(w.unsafe_get(42)) +
      w.unsafe_get(50) +
      sig1(w.unsafe_get(55)),
    )
    w.unsafe_set(
      58,
      w.unsafe_get(42) +
      sig0(w.unsafe_get(43)) +
      w.unsafe_get(51) +
      sig1(w.unsafe_get(56)),
    )
    w.unsafe_set(
      59,
      w.unsafe_get(43) +
      sig0(w.unsafe_get(44)) +
      w.unsafe_get(52) +
      sig1(w.unsafe_get(57)),
    )
    w.unsafe_set(
      60,
      w.unsafe_get(44) +
      sig0(w.unsafe_get(45)) +
      w.unsafe_get(53) +
      sig1(w.unsafe_get(58)),
    )
    w.unsafe_set(
      61,
      w.unsafe_get(45) +
      sig0(w.unsafe_get(46)) +
      w.unsafe_get(54) +
      sig1(w.unsafe_get(59)),
    )
    w.unsafe_set(
      62,
      w.unsafe_get(46) +
      sig0(w.unsafe_get(47)) +
      w.unsafe_get(55) +
      sig1(w.unsafe_get(60)),
    )
    w.unsafe_set(
      63,
      w.unsafe_get(47) +
      sig0(w.unsafe_get(48)) +
      w.unsafe_get(56) +
      sig1(w.unsafe_get(61)),
    )
    let mut a = state.unsafe_get(0)
    let mut b = state.unsafe_get(1)
    let mut c = state.unsafe_get(2)
    let mut d = state.unsafe_get(3)
    let mut e = state.unsafe_get(4)
    let mut f = state.unsafe_get(5)
    let mut g = state.unsafe_get(6)
    let mut h = state.unsafe_get(7)
    let t1 = h + sum1(e) + ch(e, f, g) + 0x428a2f98U + w.unsafe_get(0)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x71374491U + w.unsafe_get(1)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xb5c0fbcfU + w.unsafe_get(2)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xe9b5dba5U + w.unsafe_get(3)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x3956c25bU + w.unsafe_get(4)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x59f111f1U + w.unsafe_get(5)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x923f82a4U + w.unsafe_get(6)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xab1c5ed5U + w.unsafe_get(7)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xd807aa98U + w.unsafe_get(8)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x12835b01U + w.unsafe_get(9)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x243185beU + w.unsafe_get(10)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x550c7dc3U + w.unsafe_get(11)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x72be5d74U + w.unsafe_get(12)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x80deb1feU + w.unsafe_get(13)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x9bdc06a7U + w.unsafe_get(14)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xc19bf174U + w.unsafe_get(15)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xe49b69c1U + w.unsafe_get(16)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xefbe4786U + w.unsafe_get(17)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x0fc19dc6U + w.unsafe_get(18)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x240ca1ccU + w.unsafe_get(19)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x2de92c6fU + w.unsafe_get(20)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x4a7484aaU + w.unsafe_get(21)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x5cb0a9dcU + w.unsafe_get(22)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x76f988daU + w.unsafe_get(23)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x983e5152U + w.unsafe_get(24)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xa831c66dU + w.unsafe_get(25)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xb00327c8U + w.unsafe_get(26)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xbf597fc7U + w.unsafe_get(27)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xc6e00bf3U + w.unsafe_get(28)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xd5a79147U + w.unsafe_get(29)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x06ca6351U + w.unsafe_get(30)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x14292967U + w.unsafe_get(31)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x27b70a85U + w.unsafe_get(32)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x2e1b2138U + w.unsafe_get(33)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x4d2c6dfcU + w.unsafe_get(34)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x53380d13U + w.unsafe_get(35)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x650a7354U + w.unsafe_get(36)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x766a0abbU + w.unsafe_get(37)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x81c2c92eU + w.unsafe_get(38)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x92722c85U + w.unsafe_get(39)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xa2bfe8a1U + w.unsafe_get(40)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xa81a664bU + w.unsafe_get(41)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xc24b8b70U + w.unsafe_get(42)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xc76c51a3U + w.unsafe_get(43)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xd192e819U + w.unsafe_get(44)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xd6990624U + w.unsafe_get(45)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xf40e3585U + w.unsafe_get(46)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x106aa070U + w.unsafe_get(47)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x19a4c116U + w.unsafe_get(48)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x1e376c08U + w.unsafe_get(49)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x2748774cU + w.unsafe_get(50)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x34b0bcb5U + w.unsafe_get(51)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x391c0cb3U + w.unsafe_get(52)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x4ed8aa4aU + w.unsafe_get(53)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x5b9cca4fU + w.unsafe_get(54)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x682e6ff3U + w.unsafe_get(55)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x748f82eeU + w.unsafe_get(56)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x78a5636fU + w.unsafe_get(57)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x84c87814U + w.unsafe_get(58)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x8cc70208U + w.unsafe_get(59)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x90befffaU + w.unsafe_get(60)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xa4506cebU + w.unsafe_get(61)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xbef9a3f7U + w.unsafe_get(62)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xc67178f2U + w.unsafe_get(63)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    state.unsafe_set(0, state.unsafe_get(0) + a)
    state.unsafe_set(1, state.unsafe_get(1) + b)
    state.unsafe_set(2, state.unsafe_get(2) + c)
    state.unsafe_set(3, state.unsafe_get(3) + d)
    state.unsafe_set(4, state.unsafe_get(4) + e)
    state.unsafe_set(5, state.unsafe_get(5) + f)
    state.unsafe_set(6, state.unsafe_get(6) + g)
    state.unsafe_set(7, state.unsafe_get(7) + h)
  }
}
