///|
/// Iterative loop octet-count oracle independent from `leb128_size_loop`
/// (`while rest >= 0x80` condition vs `rest >= 1` after pre-shift).
fn wb_iter_size(value : UInt64) -> Int32 {
  let mut rest = value
  let mut n = 1
  while rest >= 0x80UL {
    rest = rest >> 7
    n += 1
  }
  n
}

///|
/// Deterministic xorshift64 source shared by whitebox property tests on all
/// targets (defined in this all-target file so linear-memory whitebox files can
/// also reuse it on `native` and `wasm`).
fn wb_rng(seed : UInt64) -> () -> UInt64 {
  let mut s = if seed == 0UL { 0x2545F4914F6CDD1DUL } else { seed }
  () => {
    s = s ^ (s << 13)
    s = s ^ (s >> 7)
    s = s ^ (s << 17)
    s
  }
}

///|
test "wb leb128_size_loop matches independent iterative oracle" {
  let check_vals : Array[UInt64] = [
    0UL, 1UL, 0x7FUL, 0x80UL, 0x3FFFUL, 0x4000UL, 0x7FFFFFFFFFFFFFFFUL, 0x8000000000000000UL,
    0xFFFFFFFFFFFFFFFFUL,
  ]
  for k in 0..<64 {
    check_vals.push(1UL << k)
    if k > 0 {
      check_vals.push((1UL << k) - 1UL)
    }
    if k < 63 {
      check_vals.push((1UL << k) + 1UL)
    }
  }
  for v in check_vals {
    assert_eq(leb128_size_loop(v), wb_iter_size(v))
  }
  let next = wb_rng(12345UL)
  for _ in 0..<100000 {
    let v = next()
    assert_eq(leb128_size_loop(v), wb_iter_size(v))
  }
}
