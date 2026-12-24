///|
/// Encodes an unsigned 64-bit integer (`UInt64`) as canonical minimal unsigned
/// LEB128 (protobuf Base-128 Varints / DWARF unsigned LEB128: 7 data bits per
/// octet least-significant group first, continuation bit `0x80` set on every
/// octet except the last).
///
/// Returns a freshly allocated, exact-length `Bytes` of `1..10` octets
/// (`0` -> `b"\x00"`, `300` -> `b"\xAC\x02"`, `UInt64` max -> nine `0xFF` octets
/// followed by `0x01`). Never borrows or mutates caller memory and never
/// returns trailing zero padding. Byte-identical for `simd=true` and
/// `simd=false` on every backend and equal to `@mv.encode` in
/// `moonbitstack/moonvar/leb128` for all `UInt64` values.
///
/// Implementation: exact canonical octet length via `leb128_size_loop`
/// (`value >> 7` count), ONE exact-length `FixedArray[Byte]` allocation, direct
/// inline byte stores, and zero-copy ownership transfer via
/// `unsafe_reinterpret_as_bytes()` (no surviving mutable alias). Both `simd`
/// settings run this exact-size loop kernel on all backends: measurements on
/// native MSVC showed `UInt64::clz` lowering to a non-inlined software call and
/// `pdep`-style butterfly packing plus `V128` pack/store setup losing to a direct
/// byte loop on `1..10`-byte outputs (matching upstream `varint-simd`'s choice of
/// a simple scalar stage-1 path for narrow targets). `simd` is accepted for API
/// uniformity and forward compatibility; `decode_u64`, `encode_u64s`, and
/// `decode_u64s` execute `V128` vector kernels on `native` and `wasm`.
///
/// ```mbt check
/// test {
///   assert_eq(@varint.encode_u64(300UL), b"\xAC\x02")
///   assert_eq(@varint.encode_u64(0UL, simd=false), b"\x00")
/// }
/// ```
pub fn encode_u64(value : UInt64, simd~ : Bool = true) -> Bytes {
  let _ = simd
  encode_u64_exact(value)
}

///|
/// Decodes one unsigned LEB128 `UInt64` from `input` starting at view-relative
/// byte offset `at` (`at` counts bytes inside the supplied `BytesView`, not
/// absolute positions in a backing buffer, and is independent of view start).
///
/// Returns `(value, bytes_consumed)` where `bytes_consumed` is the number of
/// octets consumed from `input` starting at `at` (`1..10`), so the next value
/// begins at view offset `at + bytes_consumed`. Never reads any byte outside
/// `input` (`0 <= index < input.length()` is enforced before every scalar read
/// and 8-/16-byte load guard). Trailing bytes after the terminating octet are
/// ignored and left for subsequent calls. Non-consuming: does not mutate
/// `input` or its backing buffer. Results `(value, bytes_consumed)` and raised
/// errors are identical for `simd=true` and `simd=false` on all backends.
///
/// Overlong (non-minimal) encodings are accepted up to 10 octets provided the
/// value fits `UInt64` and the 10th octet (when the encoding uses 10 octets) is
/// `0x00` or `0x01` -- e.g. `b"\x80\x00"` decodes to `(0UL, 2)` and ten-octet
/// value `0` ending in `0x00` decodes to `(0UL, 10)`.
///
/// Error rules (`VarIntError`), with view bounds checked before each octet read:
/// - `at < 0` or `at >= input.length()` on entry: `Truncated(offset=at)` (so
///   `at = -1` gives `offset = -1`, `at = input.length()` gives `offset =
///   input.length()`, and an empty view at `at = 0` gives `offset = 0`).
/// - View ends after one or more `0x80..0xFF` continuation octets before a
///   terminating octet or before the 10th octet: `Truncated(offset=...)`, where
///   `offset` is the view-relative byte index where the next octet was needed
///   (equal to `input.length()`). In particular nine `0x80` octets ending at
///   view end raise `Truncated`, not `Overflow`.
/// - A 10th octet exists inside the view at `at + 9` and is anything other than
///   `0x00` or `0x01` (`0x02..0x7F` overflow data bits or `0x80..0xFF` with
///   continuation bit set): `Overflow(offset=at + 9)`, even when `at + 10 ==
///   input.length()` (10th octet is present, so `Overflow` wins once read).
///   `moonbitstack/moonvar/leb128.decode` differs here: it silently drops bits
///   above bit 63 for 10th octets `0x02..0x7F` and only raises `Exceeded` on an
///   11th continuation check. This module follows strict `UInt64` overflow like
///   upstream `varint-simd` `Overflow`.
///
/// Backend dispatch: `simd=false` uses the scalar byte loop on all backends.
/// `simd=true` on `native` and linear-memory `wasm` loads a `V128` and computes
/// continuation bitmasks with `i8x16_bitmask` when at least 16 view bytes remain
/// from `at` (extracting `<= 8`-octet values via `pext56` butterfly and handling
/// `9..10`-octet cases inline with strict 10th-octet checks), uses an 8-byte SWAR
/// word (`unsafe_read_uint64_le` + terminator MSB mask) when `8..15` view bytes
/// remain, and uses the scalar byte loop for `< 8` remaining bytes and 8-byte
/// all-continuation prefixes. `wasm-gc` and `js` run the scalar loop for both
/// `simd` values. Vector/SWAR loads only execute when their full width fits
/// inside the view. Note that on native Windows MSVC a raising function
/// returning `(UInt64, Int)` boxes its tuple result inside the C error union, so
/// single-value call times include one small allocation per return.
///
/// ```mbt check
/// test {
///   let wire = b"\x00\xAC\x02\xFF"
///   assert_eq(try! @varint.decode_u64(wire, at=1), (300UL, 2))
/// }
/// ```
pub fn decode_u64(
  input : BytesView,
  at~ : Int32 = 0,
  simd~ : Bool = true,
) -> (UInt64, Int32) raise VarIntError {
  decode_u64_impl(input, at, simd)
}

///|
/// Encodes all `values` in order as concatenated canonical minimal unsigned
/// LEB128 octets into one freshly allocated exact-length `Bytes` (empty array
/// returns `b""`). Output is byte-identical to concatenating `encode_u64(v)` for
/// every element, identical for `simd=true` and `simd=false` on every backend,
/// and never aliases or mutates `values`. Performs zero per-element heap
/// allocation.
///
/// Sizing and ownership: pass 1 sums canonical octet lengths in `UInt64` (which
/// cannot overflow `UInt64` because `values.length()` fits `Int` and each length
/// is at most `10`), checks that the total fits `Int` maximum byte length
/// (`2147483647`), and allocates ONE `FixedArray[Byte]` of that exact total byte
/// length. Pass 2 writes into that single buffer with a direct inline byte loop
/// and returns it via zero-copy `unsafe_reinterpret_as_bytes()` (no mutable
/// alias survives). If the exact byte total exceeds `2147483647` bytes (about
/// 2 GiB), aborts with message `"varint: encoded output byte length exceeds
/// Int32 maximum"`.
///
/// Backend dispatch: pass 2 (allocation + inline byte-store loop) is shared by
/// both `simd` settings on every backend because local release measurements
/// showed direct byte loops beating `pdep56` butterfly 8-/16-byte overlapping
/// stores on native MSVC (MSVC lowering of `pdep56` helper and byte packing).
/// Pass 1 (length sizing) differs: `simd=false` sums lengths with the scalar
/// `leb128_size_loop` loop on all backends; `simd=true` on `native` and linear-memory
/// `wasm` computes lengths for groups of four `u32` values with a `V128` `i32x4`
/// biased-compare kernel (`v128_xor` + `i32x4_gt_s` + `i32x4_sub` producing
/// lengths `1..5` in parallel for four values at once), flushing lane sums every
/// 4096 vectors and falling back to scalar `leb128_size_loop` lengths for groups
/// containing values `>= 2^32` and `< 4` tail values. On `wasm-gc` and `js`
/// `simd=true` uses the scalar pass-1 loop (documented scalar fallback).
///
/// ```mbt check
/// test {
///   assert_eq(@varint.encode_u64s([1UL, 300UL]), b"\x01\xAC\x02")
///   assert_eq(@varint.encode_u64s([]), b"")
/// }
/// ```
pub fn encode_u64s(values : Array[UInt64], simd~ : Bool = true) -> Bytes {
  encode_u64s_impl(values, simd)
}

///|
/// Decodes EXACTLY `count` consecutive unsigned LEB128 `UInt64` values from
/// `input` starting at view-relative byte offset `0` and returns a fresh
/// `Array[UInt64]` of length `count` (no aliasing with `input` or with other
/// calls; `input` is never mutated). Trailing bytes after the `count`-th value
/// are ignored completely (not read or validated). Decoded values and raised
/// errors are identical for `simd=true` and `simd=false` on all backends.
///
/// Error rules (`VarIntError`), all offsets view-relative to `input`:
/// - `count < 0`: raises `InvalidCount(count=count)` before inspecting `input`.
/// - `count == 0`: returns `[]` immediately without reading `input` (even when
///   `input` is empty).
/// - A value is truncated (continuation bit set on last available octet, or
///   view ends before the next value or before the 10th octet): raises
///   `Truncated(offset=...)` with NO partial array returned, where `offset` is
///   the stream byte position where the next octet was needed. Because values
///   are read contiguously from offset `0`, this position equals
///   `input.length()` (the first byte index past the view).
/// - A value has an overflowing 10th octet present in `input`: raises
///   `Overflow(offset=value_start + 9)`, where `value_start` is the stream byte
///   offset of that value's first octet and `value_start + 9` is the view-relative
///   byte index of its 10th octet (any octet `0x02..0xFF` on the 10th octet
///   overflows). Same Truncated-before-Overflow precedence as `decode_u64` when
///   the 10th octet is missing from the view.
///
/// Backend dispatch: `simd=false` decodes `count` elements with one inline
/// scalar byte loop on all backends. `simd=true` on `native` and linear-memory
/// `wasm` runs `decode_u64s_vector_linear`: whenever at least 16 values and at
/// least 16 view bytes remain it loads one 16-byte `V128` and computes
/// `@simd.i8x16_bitmask` continuation bits (`pmovmskb` / `i8x16.bitmask`); blocks
/// with zero continuation bits (`m == 0`, sixteen consecutive 1-octet values)
/// are widened and stored 16-at-a-time via `V128` `i16x8`/`i32x4`/`i64x2`
/// extension chains (measured ~2x faster than scalar on `< 0x80` runs), while
/// mixed blocks decode an inline 16-element span using the same scalar byte
/// loop and remaining `< 16` values use the inline scalar loop one by one.
/// Vector loads only execute when `n - pos >= 16` inside the view. `wasm-gc` and
/// `js` run the scalar loop for both `simd` values. Lookup tables used by the
/// decoder (`mask7_u64`) are fixed module-level tables allocated once at
/// startup, never mutated, with index bounds proven beside every access.
///
/// ```mbt check
/// test {
///   let stream = b"\x01\xAC\x02\x7F"
///   assert_eq(try! @varint.decode_u64s(stream, 2), [1UL, 300UL])
///   assert_eq(try! @varint.decode_u64s(stream, 2, simd=false), [1UL, 300UL])
/// }
/// ```
pub fn decode_u64s(
  input : BytesView,
  count : Int32,
  simd~ : Bool = true,
) -> Array[UInt64] raise VarIntError {
  decode_u64s_impl(input, count, simd)
}
