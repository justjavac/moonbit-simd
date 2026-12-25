///|
/// BlaMka mixing function `a + b + 2 * low32(a) * low32(b)` modulo `2^64`.
///
/// Both low 32-bit operands are below `2^32`, so their product is an exact
/// unsigned 64-bit value below `2^64`; doubling and adding wrap modulo `2^64`,
/// which is exact modular arithmetic (`2 * z mod 2^64` congruence). Matches
/// upstream `blamka-round-ref.h` and `ref.c`.
#inline
fn blamka_u64(a : UInt64, b : UInt64) -> UInt64 {
  let low = (a & 0xFFFFFFFFUL) * (b & 0xFFFFFFFFUL)
  a + b + (low << 1)
}

///|
/// One BlaMka `G` step (two halves with rotations 32/24 and 16/63) on four words
/// at indices `a, b, c, d` of `v`. Caller guarantees all indices are in range.
#inline
fn blamka_gb(
  v : FixedArray[UInt64],
  a : Int32,
  b : Int32,
  c : Int32,
  d : Int32,
) -> Unit {
  let mut va = v.unsafe_get(a)
  let mut vb = v.unsafe_get(b)
  let mut vc = v.unsafe_get(c)
  let mut vd = v.unsafe_get(d)
  va = blamka_u64(va, vb)
  vd = rotr64_32(vd ^ va)
  vc = blamka_u64(vc, vd)
  vb = rotr64_24(vb ^ vc)
  va = blamka_u64(va, vb)
  vd = rotr64_16(vd ^ va)
  vc = blamka_u64(vc, vd)
  vb = rotr64_63(vb ^ vc)
  v.unsafe_set(a, va)
  v.unsafe_set(b, vb)
  v.unsafe_set(c, vc)
  v.unsafe_set(d, vd)
}

///|
/// Applies the 16-word permutation `P` to row `row_word_base` (`16*r`, `r` in
/// `0..<8`) of the 8x16 word matrix `v` (`v.length() >= base + 16`).
fn scalar_perm_row(v : FixedArray[UInt64], base : Int32) -> Unit {
  blamka_gb(v, base, base + 4, base + 8, base + 12)
  blamka_gb(v, base + 1, base + 5, base + 9, base + 13)
  blamka_gb(v, base + 2, base + 6, base + 10, base + 14)
  blamka_gb(v, base + 3, base + 7, base + 11, base + 15)
  blamka_gb(v, base, base + 5, base + 10, base + 15)
  blamka_gb(v, base + 1, base + 6, base + 11, base + 12)
  blamka_gb(v, base + 2, base + 7, base + 8, base + 13)
  blamka_gb(v, base + 3, base + 4, base + 9, base + 14)
}

///|
/// Applies the 16-word permutation `P` to column group `col` (`0..<8`) of the
/// 8x16 word matrix `v`: words `(2*col + 16*k, 2*col + 16*k + 1)` for `k` in
/// `0..<8`, matching `ref.c` lines 69-77 (`v.length() >= 128`).
fn scalar_perm_col(v : FixedArray[UInt64], col : Int32) -> Unit {
  let c0 = 2 * col
  let c1 = c0 + 1
  blamka_gb(v, c0, c0 + 32, c0 + 64, c0 + 96)
  blamka_gb(v, c1, c1 + 32, c1 + 64, c1 + 96)
  blamka_gb(v, c0 + 16, c0 + 48, c0 + 80, c0 + 112)
  blamka_gb(v, c1 + 16, c1 + 48, c1 + 80, c1 + 112)
  blamka_gb(v, c0, c1 + 32, c0 + 80, c1 + 112)
  blamka_gb(v, c1, c0 + 48, c1 + 80, c0 + 96)
  blamka_gb(v, c0 + 16, c1 + 48, c0 + 64, c1 + 96)
  blamka_gb(v, c1 + 16, c0 + 32, c1 + 64, c0 + 112)
}

///|
/// Scalar Argon2 block compression `G(prev, ref)` with optional version 19 XOR.
///
/// `prev_w`, `ref_w`, and `target_w` are 64-bit word base offsets into `mem`
/// (each block is 128 words; caller guarantees each base is non-negative and
/// `base + 128 <= mem.length()`). `work` is a preallocated 256-word scratch
/// buffer: `work[0..128]` holds `R = prev ^ ref` then the permuted `R`, and
/// `work[128..256]` holds `held` (`R` or `R ^ target`). All input reads complete
/// before `mem[target_w..target_w + 128]` is written, so `ref_w == target_w` or
/// `prev_w == target_w` aliasing is safe. Allocates zero heap memory per block.
fn compress_scalar(
  mem : FixedArray[UInt64],
  prev_w : Int32,
  ref_w : Int32,
  target_w : Int32,
  with_xor : Bool,
  work : FixedArray[UInt64],
) -> Unit {
  for i in 0..<128 {
    let r = mem.unsafe_get(prev_w + i) ^ mem.unsafe_get(ref_w + i)
    work.unsafe_set(i, r)
    if with_xor {
      work.unsafe_set(128 + i, r ^ mem.unsafe_get(target_w + i))
    } else {
      work.unsafe_set(128 + i, r)
    }
  }
  for row in 0..<8 {
    scalar_perm_row(work, row * 16)
  }
  for col in 0..<8 {
    scalar_perm_col(work, col)
  }
  for i in 0..<128 {
    mem.unsafe_set(target_w + i, work.unsafe_get(i) ^ work.unsafe_get(128 + i))
  }
}
