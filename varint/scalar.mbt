///|
/// Exact-size single-value canonical LEB128 encoder shared by `encode_u64` on
/// all backends: computes exact octet length with `leb128_size_loop`, allocates
/// ONE exact-length `FixedArray[Byte]`, writes bytes with a direct inline loop
/// (`w` advances only after `w < len` stores so `0 <= w < len == out.length()`
/// always holds), and transfers ownership zero-copy via
/// `unsafe_reinterpret_as_bytes()` (no surviving mutable alias).
fn encode_u64_exact(value : UInt64) -> Bytes {
  let len = leb128_size_loop(value)
  let out = FixedArray::make(len, b'\x00')
  let mut rest = value
  let mut w = 0
  while rest >= 0x80UL {
    out.unsafe_set(w, ((rest & 0x7FUL) | 0x80UL).to_byte())
    rest = rest >> 7
    w += 1
  }
  out.unsafe_set(w, rest.to_byte())
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Checks two-pass bulk encoded byte total against `Int32` maximum byte length
/// (`2147483647UL`); aborts with a clear message on overflow of addressable
/// `FixedArray` length, otherwise returns `total` as `Int`.
fn checked_total_bytes(total : UInt64) -> Int32 {
  if total > 2147483647UL {
    abort("varint: encoded output byte length exceeds Int32 maximum")
  }
  total.to_int()
}

///|
/// Shared pass-2 allocation and direct byte-store loop for `encode_u64s`:
/// caller passes `total` (exact sum of canonical octet counts computed by pass
/// 1 in `UInt64`), which is checked against `Int` maximum byte length. Allocates
/// ONE exact-length `FixedArray[Byte]` (`b""` when `total == 0`) and writes each
/// value's canonical LEB128 octets directly into `out` via inline `unsafe_set`
/// stores using `values.unsafe_get(i)`. Caller invariants: `values` is never
/// mutated and `total` equals `sum(leb128_size_loop(v) for v in values)` and
/// `total <= 2147483647`, so `i` in `0..<n` is `< values.length()` and the write
/// cursor `w` always satisfies `w + remaining_len(v) <= out.length()` at every
/// value boundary (`0 <= w <= out.length()` before each byte store, which writes
/// at `w` before incrementing `w` -> `0 <= w < out.length()` on every store).
/// Returns exact-length `Bytes` via zero-copy ownership transfer.
fn encode_u64s_alloc_and_write(values : Array[UInt64], total : UInt64) -> Bytes {
  let total_int = checked_total_bytes(total)
  if total_int == 0 {
    return b""
  }
  let n = values.length()
  let out = FixedArray::make(total_int, b'\x00')
  let mut w = 0
  for i in 0..<n {
    let mut rest = values.unsafe_get(i)
    while rest >= 0x80UL {
      out.unsafe_set(w, ((rest & 0x7FUL) | 0x80UL).to_byte())
      rest = rest >> 7
      w += 1
    }
    out.unsafe_set(w, rest.to_byte())
    w += 1
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Bulk scalar canonical encode (`encode_u64s(simd=false)` and scalar-backend
/// fallback): pass 1 sums exact octet counts with `leb128_size_loop` in `UInt64`
/// (loop bound `n = values.length()` proves `i` in `0..<n` inside `unsafe_get`),
/// then delegates allocation and inline byte stores to
/// `encode_u64s_alloc_and_write`. Empty `values` returns `b""`.
fn encode_u64s_scalar(values : Array[UInt64]) -> Bytes {
  let n = values.length()
  let mut total = 0UL
  for i in 0..<n {
    total += leb128_size_loop(values.unsafe_get(i)).to_uint64()
  }
  encode_u64s_alloc_and_write(values, total)
}

///|
/// Single-value scalar decode (`decode_u64` `simd=false` path on all backends):
/// self-contained view-bounded byte loop with no per-octet helper calls and
/// exact `Truncated`/`Overflow` view-relative offsets. Entry `at < 0` or
/// `at >= n` raises `Truncated(offset=at)`; inside loop `pos >= n` raises
/// `Truncated(offset=pos)` (`pos == n` since `pos` advances by 1 only after
/// `pos < n`, so `base + pos` is always inside the view's backing range);
/// present 10th octet not `0`/`1` raises `Overflow(offset=pos)` at `at + 9`.
fn decode_u64_scalar(
  input : BytesView,
  at : Int32,
) -> (UInt64, Int32) raise VarIntError {
  let n = input.length()
  if at < 0 || at >= n {
    raise Truncated(offset=at)
  }
  let source = input.data()
  let base = input.start_offset()
  let mut value = 0UL
  let mut pos = at
  let mut used = 0
  for ;; {
    if pos >= n {
      raise Truncated(offset=pos)
    }
    let octet = source.unsafe_get(base + pos).to_int()
    if used == 9 {
      if octet > 1 {
        raise Overflow(offset=pos)
      }
      return (value | ((octet & 1).to_uint64() << 63), 10)
    }
    value = value | ((octet & 0x7F).to_uint64() << (used * 7))
    if (octet & 0x80) == 0 {
      return (value, used + 1)
    }
    pos += 1
    used += 1
  }
}

///|
/// Bulk scalar decode (`decode_u64s(simd=false)` and scalar-backend fallback):
/// decodes exactly `count` values from view-relative offset `0` into a fresh
/// `Array[UInt64]` of length `count` with one inline per-value byte loop (no
/// per-element function call or tuple allocation). Raises `InvalidCount(count)`
/// for `count < 0` and returns `[]` for `count == 0` without inspecting `input`.
/// `pos` only advances by 1 after `pos < n` checks so `0 <= pos <= n` always:
/// `Truncated.offset` is `pos` (`== input.length()` stream position where the
/// next octet was needed) and `Overflow.offset` is `pos` at the 10th octet
/// (`value_start + 9`), identical to `simd=true` on every input.
fn decode_u64s_scalar(
  input : BytesView,
  count : Int32,
) -> Array[UInt64] raise VarIntError {
  if count < 0 {
    raise InvalidCount(count~)
  }
  let out = Array::make(count, 0UL)
  if count == 0 {
    return out
  }
  let source = input.data()
  let base = input.start_offset()
  let n = input.length()
  let mut pos = 0
  for i in 0..<count {
    let mut value = 0UL
    let mut used = 0
    for ;; {
      if pos >= n {
        raise Truncated(offset=pos)
      }
      let octet = source.unsafe_get(base + pos).to_int()
      if used == 9 {
        if octet > 1 {
          raise Overflow(offset=pos)
        }
        value = value | ((octet & 1).to_uint64() << 63)
        pos += 1
        break
      }
      value = value | ((octet & 0x7F).to_uint64() << (used * 7))
      pos += 1
      if (octet & 0x80) == 0 {
        break
      }
      used += 1
    }
    out.unsafe_set(i, value)
  }
  out
}
