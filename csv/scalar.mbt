///|
/// Inclusive prefix XOR over all 64 bits of `bits`: output bit `i` is the XOR of
/// input bits `0` through `i` inclusive. Six shift-fold stages replace the
/// carry-less multiplication by all-ones in upstream `find_quote_mask`.
#cfg(any(target="native", target="wasm"))
#inline
fn prefix_xor64(bits : UInt64) -> UInt64 {
  let mut p = bits
  p = p ^ (p << 1)
  p = p ^ (p << 2)
  p = p ^ (p << 4)
  p = p ^ (p << 8)
  p = p ^ (p << 16)
  p = p ^ (p << 32)
  p
}

///|
/// Scans bytes from view-relative offset `start` to the end of `data`, appending
/// positions of unquoted `delimiter` and `\n` bytes to `out` in ascending order.
/// `in_quote_start` carries the exact quote-parity state at `start`, and quotes
/// themselves are never pushed because every set `delimiter` or `\n` position
/// with `delimiter != '"'` is a non-quote byte. Shared by the scalar pass and
/// the vector loop's tail.
#inline
fn process_tail_scalar(
  data : BytesView,
  start : Int32,
  delimiter : Byte,
  in_quote_start : Bool,
  out : Array[Int32],
) -> Unit {
  let buffer = data.data()
  let base = data.start_offset()
  let end = data.length()
  let mut in_quote = in_quote_start
  for i = start; i < end; i = i + 1 {
    let b = buffer.unsafe_get(base + i)
    if b == b'"' {
      in_quote = !in_quote
    } else if !in_quote && (b == delimiter || b == b'\n') {
      out.push(i)
    }
  }
}

///|
/// Pure scalar stage-1 separator pass on every backend. Mirrors upstream
/// `find_indexes_fallback` and `process_tail_scalar` with a configurable
/// `delimiter` byte. Complexity is O(n) time with a freshly allocated array.
fn find_separators_scalar(data : BytesView, delimiter : Byte) -> Array[Int32] {
  let out : Array[Int32] = Array(capacity=data.length() / 10)
  process_tail_scalar(data, 0, delimiter, false, out)
  out
}

///|
/// Returns the view-relative index of the first `"` in `data[start:end]`, or
/// `-1` when absent. Uses exact 8-byte zero-byte SWAR word detection on non-JS
/// backends and a byte loop on JS (where `UInt64` uses BigInt arithmetic).
/// Every 8-byte read satisfies `i + 8 <= end <= data.length()` within the view.
#cfg(not(target="js"))
#inline
fn find_quote_in_range(data : BytesView, start : Int32, end : Int32) -> Int32 {
  let ones = 0x0101010101010101UL
  let high = 0x8080808080808080UL
  let quote_word = 0x2222222222222222UL // ASCII `"` = 0x22 replicated per byte
  let mut i = start
  while i <= end - 8 {
    let x = data.unsafe_read_uint64_le(i) ^ quote_word
    if ((x - ones) & x.lnot() & high) != 0UL {
      // Classic SWAR zero-byte detector: high bits indicate zero bytes of x
      // (i.e. `"` bytes), and borrow can only ever set extra high bits above an
      // already-zero byte, never invent a hit in a quote-free word. Therefore
      // a `"` is guaranteed inside [i, i + 8); scan to its first position.
      let mut k = i
      while data[k] != b'"' {
        k += 1
      }
      return k
    }
    i += 8
  }
  while i < end {
    if data[i] == b'"' {
      return i
    }
    i += 1
  }
  -1
}

///|
/// JavaScript byte-loop variant of `find_quote_in_range` avoiding BigInt SWAR.
#cfg(target="js")
#inline
fn find_quote_in_range(data : BytesView, start : Int32, end : Int32) -> Int32 {
  for i = start; i < end; i = i + 1 {
    if data[i] == b'"' {
      return i
    }
  }
  -1
}

///|
/// Scalar-only fast-path dispatch for Wasm GC and JavaScript, where portable
/// `V128` SIMD is not enabled in this package.
#cfg(any(target="wasm-gc", target="js"))
fn separators_fast(data : BytesView, delimiter : Byte) -> Array[Int32] {
  find_separators_scalar(data, delimiter)
}

///|
/// Dispatches stage-1 separator indexing to the scalar pass (`simd=false`) or
/// the backend's requested SIMD path (`simd=true`). Callers validate `delimiter`.
fn separators_select(
  data : BytesView,
  delimiter : Byte,
  simd : Bool,
) -> Array[Int32] {
  if simd {
    separators_fast(data, delimiter)
  } else {
    find_separators_scalar(data, delimiter)
  }
}
