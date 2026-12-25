///|
/// Rotates a 64-bit word right by `n` bits (`1 <= n <= 63`).
#inline
fn rotr64(x : UInt64, n : Int32) -> UInt64 {
  (x >> n) | (x << (64 - n))
}

///|
/// SHA-512 small sigma 0 (`w` rotated right 1 and 8 XOR logical shift right 7, `soft.rs` `sig0`).
#inline
fn sig0(w : UInt64) -> UInt64 {
  rotr64(w, 1) ^ rotr64(w, 8) ^ (w >> 7)
}

///|
/// SHA-512 small sigma 1 (`w` rotated right 19 and 61 XOR logical shift right 6, `soft.rs` `sig1`).
#inline
fn sig1(w : UInt64) -> UInt64 {
  rotr64(w, 19) ^ rotr64(w, 61) ^ (w >> 6)
}

///|
/// SHA-512 big sigma 0 (`w` rotated right 28, 34, and 39 XORed, `soft.rs` `sum0`).
#inline
fn sum0(w : UInt64) -> UInt64 {
  rotr64(w, 28) ^ rotr64(w, 34) ^ rotr64(w, 39)
}

///|
/// SHA-512 big sigma 1 (`w` rotated right 14, 18, and 41 XORed, `soft.rs` `sum1`).
#inline
fn sum1(w : UInt64) -> UInt64 {
  rotr64(w, 14) ^ rotr64(w, 18) ^ rotr64(w, 41)
}

///|
/// SHA-512 choice function `ch(e, f, g) = (e & f) ^ (!e & g)` (`soft.rs` `ch`).
#inline
fn ch(e : UInt64, f : UInt64, g : UInt64) -> UInt64 {
  (e & f) ^ (e.lnot() & g)
}

///|
/// SHA-512 majority function `maj(a, b, c) = (a & b) ^ (a & c) ^ (b & c)` (`soft.rs` `maj`).
#inline
fn maj(a : UInt64, b : UInt64, c : UInt64) -> UInt64 {
  (a & b) ^ (a & c) ^ (b & c)
}

///|
/// Scalar SHA-512 compression over `nblocks` contiguous 128-byte blocks of `data`
/// starting at absolute byte offset `start`, accumulating into 8-word `UInt64`
/// `state`.
///
/// Caller guarantees `state.length() == 8` (all `state` indices below are
/// compile-time literals in `0..<8`), `nblocks >= 0`, and
/// `start + nblocks * 128 <= data.length()` (so `start + b * 128` never overflows
/// `Int` and every word read stays inside `data`). Allocates one 80-word
/// schedule `FixedArray[UInt64]` per call outside the block loop and reuses it
/// for every block (zero per-block allocations). All 16 big-endian `UInt64`
/// loads, 64 schedule expansions, and 80 rounds are straight-line unrolled with
/// local `a..h` `UInt64` variables; every `w.unsafe_get`/`w.unsafe_set` index is
/// a compile-time literal in `0..<80` because `w.length() == 80`. Round
/// constants are inlined immediates from upstream `SHA512_RK`. Adapted from
/// `src/sha512/soft.rs` and `src/sha512/soft/unroll.rs` (`schedule_round` and
/// `round` with wrapping `u64` arithmetic and feed-forward addition).
fn compress_scalar_blocks(
  state : FixedArray[UInt64],
  data : Bytes,
  start : Int32,
  nblocks : Int32,
) -> Unit {
  let w = FixedArray::make(80, 0UL)
  for b in 0..<nblocks {
    let off = start + b * block_len_bytes
    w.unsafe_set(0, data.unsafe_read_uint64_be(off + 0))
    w.unsafe_set(1, data.unsafe_read_uint64_be(off + 8))
    w.unsafe_set(2, data.unsafe_read_uint64_be(off + 16))
    w.unsafe_set(3, data.unsafe_read_uint64_be(off + 24))
    w.unsafe_set(4, data.unsafe_read_uint64_be(off + 32))
    w.unsafe_set(5, data.unsafe_read_uint64_be(off + 40))
    w.unsafe_set(6, data.unsafe_read_uint64_be(off + 48))
    w.unsafe_set(7, data.unsafe_read_uint64_be(off + 56))
    w.unsafe_set(8, data.unsafe_read_uint64_be(off + 64))
    w.unsafe_set(9, data.unsafe_read_uint64_be(off + 72))
    w.unsafe_set(10, data.unsafe_read_uint64_be(off + 80))
    w.unsafe_set(11, data.unsafe_read_uint64_be(off + 88))
    w.unsafe_set(12, data.unsafe_read_uint64_be(off + 96))
    w.unsafe_set(13, data.unsafe_read_uint64_be(off + 104))
    w.unsafe_set(14, data.unsafe_read_uint64_be(off + 112))
    w.unsafe_set(15, data.unsafe_read_uint64_be(off + 120))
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
    w.unsafe_set(
      64,
      w.unsafe_get(48) +
      sig0(w.unsafe_get(49)) +
      w.unsafe_get(57) +
      sig1(w.unsafe_get(62)),
    )
    w.unsafe_set(
      65,
      w.unsafe_get(49) +
      sig0(w.unsafe_get(50)) +
      w.unsafe_get(58) +
      sig1(w.unsafe_get(63)),
    )
    w.unsafe_set(
      66,
      w.unsafe_get(50) +
      sig0(w.unsafe_get(51)) +
      w.unsafe_get(59) +
      sig1(w.unsafe_get(64)),
    )
    w.unsafe_set(
      67,
      w.unsafe_get(51) +
      sig0(w.unsafe_get(52)) +
      w.unsafe_get(60) +
      sig1(w.unsafe_get(65)),
    )
    w.unsafe_set(
      68,
      w.unsafe_get(52) +
      sig0(w.unsafe_get(53)) +
      w.unsafe_get(61) +
      sig1(w.unsafe_get(66)),
    )
    w.unsafe_set(
      69,
      w.unsafe_get(53) +
      sig0(w.unsafe_get(54)) +
      w.unsafe_get(62) +
      sig1(w.unsafe_get(67)),
    )
    w.unsafe_set(
      70,
      w.unsafe_get(54) +
      sig0(w.unsafe_get(55)) +
      w.unsafe_get(63) +
      sig1(w.unsafe_get(68)),
    )
    w.unsafe_set(
      71,
      w.unsafe_get(55) +
      sig0(w.unsafe_get(56)) +
      w.unsafe_get(64) +
      sig1(w.unsafe_get(69)),
    )
    w.unsafe_set(
      72,
      w.unsafe_get(56) +
      sig0(w.unsafe_get(57)) +
      w.unsafe_get(65) +
      sig1(w.unsafe_get(70)),
    )
    w.unsafe_set(
      73,
      w.unsafe_get(57) +
      sig0(w.unsafe_get(58)) +
      w.unsafe_get(66) +
      sig1(w.unsafe_get(71)),
    )
    w.unsafe_set(
      74,
      w.unsafe_get(58) +
      sig0(w.unsafe_get(59)) +
      w.unsafe_get(67) +
      sig1(w.unsafe_get(72)),
    )
    w.unsafe_set(
      75,
      w.unsafe_get(59) +
      sig0(w.unsafe_get(60)) +
      w.unsafe_get(68) +
      sig1(w.unsafe_get(73)),
    )
    w.unsafe_set(
      76,
      w.unsafe_get(60) +
      sig0(w.unsafe_get(61)) +
      w.unsafe_get(69) +
      sig1(w.unsafe_get(74)),
    )
    w.unsafe_set(
      77,
      w.unsafe_get(61) +
      sig0(w.unsafe_get(62)) +
      w.unsafe_get(70) +
      sig1(w.unsafe_get(75)),
    )
    w.unsafe_set(
      78,
      w.unsafe_get(62) +
      sig0(w.unsafe_get(63)) +
      w.unsafe_get(71) +
      sig1(w.unsafe_get(76)),
    )
    w.unsafe_set(
      79,
      w.unsafe_get(63) +
      sig0(w.unsafe_get(64)) +
      w.unsafe_get(72) +
      sig1(w.unsafe_get(77)),
    )
    let mut a = state.unsafe_get(0)
    let mut b = state.unsafe_get(1)
    let mut c = state.unsafe_get(2)
    let mut d = state.unsafe_get(3)
    let mut e = state.unsafe_get(4)
    let mut f = state.unsafe_get(5)
    let mut g = state.unsafe_get(6)
    let mut h = state.unsafe_get(7)
    let t1 = h + sum1(e) + ch(e, f, g) + 0x428a2f98d728ae22UL + w.unsafe_get(0)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x7137449123ef65cdUL + w.unsafe_get(1)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xb5c0fbcfec4d3b2fUL + w.unsafe_get(2)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xe9b5dba58189dbbcUL + w.unsafe_get(3)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x3956c25bf348b538UL + w.unsafe_get(4)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x59f111f1b605d019UL + w.unsafe_get(5)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x923f82a4af194f9bUL + w.unsafe_get(6)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xab1c5ed5da6d8118UL + w.unsafe_get(7)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xd807aa98a3030242UL + w.unsafe_get(8)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x12835b0145706fbeUL + w.unsafe_get(9)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x243185be4ee4b28cUL + w.unsafe_get(10)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x550c7dc3d5ffb4e2UL + w.unsafe_get(11)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x72be5d74f27b896fUL + w.unsafe_get(12)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x80deb1fe3b1696b1UL + w.unsafe_get(13)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x9bdc06a725c71235UL + w.unsafe_get(14)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xc19bf174cf692694UL + w.unsafe_get(15)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xe49b69c19ef14ad2UL + w.unsafe_get(16)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xefbe4786384f25e3UL + w.unsafe_get(17)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x0fc19dc68b8cd5b5UL + w.unsafe_get(18)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x240ca1cc77ac9c65UL + w.unsafe_get(19)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x2de92c6f592b0275UL + w.unsafe_get(20)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x4a7484aa6ea6e483UL + w.unsafe_get(21)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x5cb0a9dcbd41fbd4UL + w.unsafe_get(22)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x76f988da831153b5UL + w.unsafe_get(23)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x983e5152ee66dfabUL + w.unsafe_get(24)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xa831c66d2db43210UL + w.unsafe_get(25)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xb00327c898fb213fUL + w.unsafe_get(26)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xbf597fc7beef0ee4UL + w.unsafe_get(27)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xc6e00bf33da88fc2UL + w.unsafe_get(28)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xd5a79147930aa725UL + w.unsafe_get(29)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x06ca6351e003826fUL + w.unsafe_get(30)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x142929670a0e6e70UL + w.unsafe_get(31)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x27b70a8546d22ffcUL + w.unsafe_get(32)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x2e1b21385c26c926UL + w.unsafe_get(33)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x4d2c6dfc5ac42aedUL + w.unsafe_get(34)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x53380d139d95b3dfUL + w.unsafe_get(35)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x650a73548baf63deUL + w.unsafe_get(36)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x766a0abb3c77b2a8UL + w.unsafe_get(37)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x81c2c92e47edaee6UL + w.unsafe_get(38)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x92722c851482353bUL + w.unsafe_get(39)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xa2bfe8a14cf10364UL + w.unsafe_get(40)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xa81a664bbc423001UL + w.unsafe_get(41)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xc24b8b70d0f89791UL + w.unsafe_get(42)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xc76c51a30654be30UL + w.unsafe_get(43)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xd192e819d6ef5218UL + w.unsafe_get(44)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xd69906245565a910UL + w.unsafe_get(45)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xf40e35855771202aUL + w.unsafe_get(46)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x106aa07032bbd1b8UL + w.unsafe_get(47)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x19a4c116b8d2d0c8UL + w.unsafe_get(48)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x1e376c085141ab53UL + w.unsafe_get(49)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x2748774cdf8eeb99UL + w.unsafe_get(50)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x34b0bcb5e19b48a8UL + w.unsafe_get(51)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x391c0cb3c5c95a63UL + w.unsafe_get(52)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x4ed8aa4ae3418acbUL + w.unsafe_get(53)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x5b9cca4f7763e373UL + w.unsafe_get(54)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x682e6ff3d6b2b8a3UL + w.unsafe_get(55)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x748f82ee5defb2fcUL + w.unsafe_get(56)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x78a5636f43172f60UL + w.unsafe_get(57)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x84c87814a1f0ab72UL + w.unsafe_get(58)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x8cc702081a6439ecUL + w.unsafe_get(59)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x90befffa23631e28UL + w.unsafe_get(60)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xa4506cebde82bde9UL + w.unsafe_get(61)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xbef9a3f7b2c67915UL + w.unsafe_get(62)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xc67178f2e372532bUL + w.unsafe_get(63)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xca273eceea26619cUL + w.unsafe_get(64)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xd186b8c721c0c207UL + w.unsafe_get(65)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xeada7dd6cde0eb1eUL + w.unsafe_get(66)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0xf57d4f7fee6ed178UL + w.unsafe_get(67)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x06f067aa72176fbaUL + w.unsafe_get(68)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x0a637dc5a2c898a6UL + w.unsafe_get(69)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x113f9804bef90daeUL + w.unsafe_get(70)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x1b710b35131c471bUL + w.unsafe_get(71)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x28db77f523047d84UL + w.unsafe_get(72)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x32caab7b40c72493UL + w.unsafe_get(73)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x3c9ebe0a15c9bebcUL + w.unsafe_get(74)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x431d67c49c100d4cUL + w.unsafe_get(75)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x4cc5d4becb3e42b6UL + w.unsafe_get(76)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x597f299cfc657e2aUL + w.unsafe_get(77)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x5fcb6fab3ad6faecUL + w.unsafe_get(78)
    let t2 = sum0(a) + maj(a, b, c)
    h = g
    g = f
    f = e
    e = d + t1
    d = c
    c = b
    b = a
    a = t1 + t2
    let t1 = h + sum1(e) + ch(e, f, g) + 0x6c44198c4a475817UL + w.unsafe_get(79)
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
