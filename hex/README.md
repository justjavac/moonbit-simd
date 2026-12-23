# justjavac/hex

SIMD hexadecimal encoding, strict decoding, and validation in pure MoonBit,
ported from Rust `hex-simd` 0.8.0 and its hex kernels in `vsimd` 0.8.0.

## Upstream and ported scope

Upstream packages (both MIT, `Copyright (c) 2021 Nugine`):

- `hex-simd` 0.8.0 — monorepo `https://github.com/Nugine/simd`
  (`path_in_vcs = "crates/hex-simd"`).
- `vsimd` 0.8.0 — repository `https://github.com/Nugine/simd`
  (`path_in_vcs = "crates/vsimd"`).
- Pinned revision for both:
  [`d74c030d9dc4f3cae02146d1f497ff62726ef09a`](https://github.com/Nugine/simd/tree/d74c030d9dc4f3cae02146d1f497ff62726ef09a).

Ported source files and functions:

- `hex-simd/src/encode.rs`: `encode_simd_sse2` / `encode_simd_v128` block loops,
  `encode_short` scalar tail structure, lowercase/uppercase alphabet selection.
- `hex-simd/src/decode.rs`: `decode_simd_v128` block loop shape (32-hex-byte
  main blocks, one 16-hex-byte block, scalar remainder), `decode_short` /
  `decode_long` flag-OR accumulation (`flag == 0xff` iff any byte invalid).
- `hex-simd/src/check.rs`: character-content scanning and scalar tails, extended
  to enforce even length parity (`is_valid` matches upstream `decode(...).is_ok()`
  rather than upstream `check`, which ignores parity).
- `hex-simd/src/lib.rs` and `heap.rs`: strict decode semantics (`src.len() % 2 == 0`
  checked before digit content, case-insensitive hex digits, `2 * n` encoded
  length, `n / 2` decoded length, owned result allocation). Upstream in-place
  decoding is adapted to `decode_into` on `FixedArray[Byte]` with explicit bounds
  checking and full prevalidation so malformed input never mutates the caller's
  buffer.
- `hex-simd/src/error.rs`: upstream reports one opaque `Error` without offset or
  reason. This port intentionally provides structured `HexError` variants with
  odd length, exact first-invalid-byte offset and byte value, and destination
  range details.
- `vsimd/src/hex.rs` (`src/alsw.rs`, `src/algorithm.rs` analyzed): `sse2::encode16`
  nibble-to-ASCII mapping, `sse2::decode_nibbles` (0x80.pl Algorithm 3 saturating
  arithmetic), `sse2::merge_bits` + `packus` nibble merging, `check_xn` sign-biased
  hex classification, `parse_hex` / `unhex` table semantics.

Intentional adaptations for MoonBit and this toolchain:

- `V128` is portable 128-bit SIMD (16 bytes per block), so `AVX2`/`V256`
  multi-register variants and CPU feature-detection multiversioning are replaced
  by `#cfg` backend dispatch and length thresholds.
- On native x86, this toolchain compiles C without `__SSSE3__`, so `i8x16_swizzle`
  and `i8x16_shuffle` in `core/simd` lack native SSE2 C macros and lower to
  non-inlined scalar per-lane loops. Our native encoders therefore map nibbles to
  ASCII with SSE2 arithmetic (`paddb`/`pcmpgtb`/`pand`) and interleave nibbles via
  unsigned byte-to-word widening (`punpcklbw`/`punpckhbw` + `psllw`/`por`) instead
  of byte swizzles or shuffles. Loop bodies are inlined arithmetic with single-`V128`
  helpers and no tuple returns, avoiding heap-allocated tuple blocks per block.
- On linear-memory Wasm, `i8x16.swizzle` and `i8x16.shuffle` are native single
  Wasm SIMD instructions, so Wasm encoders use the `vsimd` swizzle-LUT alphabet
  mapping plus constant shuffles (corresponding to generic `encode_bytes16`),
  widened to UTF-16LE code units for `encode`.
- `encode` writes UTF-16LE code units directly into a staging byte array and
  converts with `to_unchecked_string()`, like core's SIMD hex encoder, rather than
  allocating ASCII bytes and running a UTF-8 decode pass. Allocation and the
  final linear copy into `String` storage are documented below and included in
  benchmarks of `encode`.

## Installation

```text
moon add justjavac/hex
```

Import in `moon.pkg` (experimental `moonbitlang/core/simd` only needs to be
imported by this package itself, not by callers):

```text
import {
  "justjavac/hex",
}
```

## Public API

| Declaration | Signature | Semantics |
| --- | --- | --- |
| `encode` | `(data : BytesView, uppercase~ : Bool = false, simd~ : Bool = true) -> String` | Lowercase (`0-9a-f`) or uppercase (`0-9A-F`) ASCII hex `String` of `2 * data.length()` code units. Empty input -> `""`. Cannot fail on content. |
| `encode_bytes` | `(data : BytesView, uppercase~ : Bool = false, simd~ : Bool = true) -> Bytes` | Raw ASCII hex `Bytes` of length `2 * data.length()`, identical content to `encode` before `String` construction. Empty input -> `b""`. |
| `decode` | `(text : BytesView, simd~ : Bool = true) -> Bytes raise HexError` | Strict even-length hex decode; accepts `0-9`, `a-f`, `A-F` mixed freely. Raises `HexError`. |
| `is_valid` | `(text : BytesView, simd~ : Bool = true) -> Bool` | `true` iff `text` is valid even-length ASCII hex — true exactly when `decode(text, simd~)` succeeds. Allocation-free. |
| `decode_into` | `(text : BytesView, output : FixedArray[Byte], offset~ : Int32 = 0, simd~ : Bool = true) -> Int32 raise HexError` | Decodes `text` into `output[offset, offset + n/2)` and returns `n/2` bytes written. Every error leaves `output` completely unchanged. |

`HexError` is a `pub(all) suberror` with `Eq`, `Debug`, and `Show` (and a promoted
`to_string()` method):

- `OddLength(length~ : Int32)` — `text.length()` is odd. Carries the byte length.
- `InvalidByte(offset~ : Int32, byte~ : Byte)` — offending byte value `byte`
  (`0..=255`) at zero-based `offset` **relative to the start of `text` view**
  (never the absolute index in the backing `Bytes`).
- `InvalidBuffer(offset~ : Int32, required~ : Int32, length~ : Int32)` — `decode_into`
  destination offset or capacity cannot hold `required` decoded bytes in an
  array of `length` elements.

Import in a caller package's `moon.pkg`:

```mbt nocheck
import {
  "justjavac/hex",
}
```

Usage examples:

```mbt nocheck
let data = b"foobar"
let s = @hex.encode(data) // "666f6f626172"
let upper = @hex.encode(data, uppercase=true) // "666F6F626172"
let bytes = @hex.decode(b"666F6f626172") // b"foobar"
let ok1 = @hex.is_valid(b"abc") // false: odd length
let ok2 = @hex.is_valid(b"") // true: length 0 is even and has no bad digits
let out = FixedArray::make(10, b'\x00')
let n = @hex.decode_into(b"cafe", out, offset=2) // writes 2 bytes at indices 2..3
ignore((s, upper, bytes, ok1, ok2, n, out))
```

## State, ownership, and aliasing

- All inputs (`data : BytesView`, `text : BytesView`) are borrowed immutably and
  never retained. Subviews at any byte offset (including unaligned offsets
  `1..15`) are accepted and never read outside the view.
- Returned `String` and `Bytes` values own immutable storage independent of the
  input. `encode_bytes` converts its freshly allocated `FixedArray[Byte]` with
  `unsafe_reinterpret_as_bytes()` without copying and retains no mutable alias
  to it. `decode` likewise returns exclusively owned `Bytes` (or shared `b""`).
- `HexError` is a pure value-style suberror with no mutable state.
- `decode_into` mutates the caller's `output` in place (`FixedArray` has reference
  semantics). It never retains `output`. Bounds checks and a full content
  prevalidation run before the first write, so on `OddLength`, `InvalidByte`, or
  `InvalidBuffer` **no element of `output` changes**. On success, only
  `[offset, offset + required)` is modified; guard elements before and after are
  preserved. No output buffer is allocated by `decode_into` itself.

## Error, edge, and conversion semantics

- **Strict alphabet**: every character must be ASCII `0-9`, `a-f`, or `A-F`. Hex
  digit case is independent per character. `0x` prefixes, whitespace, newlines,
  colons, separators, and non-ASCII bytes are rejected (matching upstream
  `hex-simd` strict decoding and RFC 4648 §8 base16 without padding).
- **Parity before content**: odd `text.length()` always produces
  `OddLength(length~)` in `decode` and `decode_into` before any byte is inspected
  (even if byte 0 is invalid), and returns `false` immediately in `is_valid`.
  This matches upstream `decode` (`lib.rs` checks `src.len() % 2 == 0` before
  calling `decode` kernels). It differs deliberately from upstream `check()`
  (`check.rs` ignores parity); `is_valid` corresponds to upstream
  `decode(data, dst).is_ok()`.
- **Empty input**: `encode(b"") == ""`, `encode_bytes(b"") == b""`,
  `decode(b"") == b""`, `is_valid(b"") == true`, and `decode_into(b"", out)`
  returns `0` writing nothing (`offset == out.length()` is valid when
  `required == 0`).
- **Exact first invalid byte**: for even-length malformed input, `decode` and
  `decode_into` always report the smallest invalid index in `[0, text.length())`
  as `InvalidByte.offset`. Vector kernels detect errors a block at a time and
  rescan only the failing block scalarly to locate the exact byte, so
  `simd=false` and `simd=true` return identical results or raise `Eq`-equal
  `HexError` values on every backend.
- **Bounds checking order in `decode_into`**: (1) `OddLength`, then (2)
  `InvalidBuffer` using overflow-safe checks `offset >= 0 && offset <=
  output.length() - required` (no `offset + required` addition overflow), then
  (3) `is_valid` content prevalidation (`InvalidByte`), then (4) decode writes.
- **Allocation and ASCII/`String` conversion cost**:
  - `encode` allocates a `4 * data.length()` byte staging array holding UTF-16LE
    code units (two bytes per code unit, two code units per input byte). Native
    vector kernels widen ASCII vectors directly to `i16x8` UTF-16LE lanes and
    store 64 bytes per 16 input bytes; scalar kernels store precomputed 32-bit
    `[hi, 0, lo, 0]` pair words (endian-safe explicit little-endian stores).
    `to_unchecked_string()` then performs one linear copy of those `4 * n` bytes
    into the returned `String` (MoonBit `String` storage is UTF-16LE code units on
    all supported backends). It never runs a UTF-8 decode pass. Encoding to
    `Bytes` with `encode_bytes` avoids both the 4x UTF-16 staging size and the
    final `String` copy when raw ASCII hex bytes suffice.
  - `decode` allocates `text.length() / 2` bytes for the result. `is_valid`
    allocates nothing.
- **Extreme size limits**: `encode` aborts if `data.length() > 0x1FFFFFF0`
  (`536,870,896` binary bytes, where the `4 * n` byte staging length would exceed
  `Int32` array capacity); `encode_bytes` aborts if `data.length() > 0x3FFFFFF0`
  (`1,073,741,808` bytes, where `2 * n` output length would exceed `Int32`). Both
  limits are far above typical inputs and are stated explicitly for completeness.

## Backend portability and SIMD dispatch

`simd` defaults to `true` on every public function that accepts it. `simd=false`
always forces the scalar path on every backend. `simd=true` requests vectors on
`native` and linear-memory `wasm` at or above the measured thresholds below and
uses scalar/SWAR-style table kernels on short inputs, `wasm-gc`, and `js`.

| Backend | `encode` / `encode_bytes` (`simd=true`) | `decode` (`simd=true`) | `is_valid` (`simd=true`) |
| --- | --- | --- | --- |
| `native` | `V128` from **32 binary input bytes**. Shuffle-free SSE2 arithmetic nibble mapping; for `encode_bytes` widening interleave (`psrlw`/`pand` + `punpck` + `psllw`/`por`, two 16-byte stores per 16 input bytes); for `encode` `i16x8` widening + four stores per 16 input bytes. Scalar pair-word tail for `< 16` bytes. | `V128` from **32 hex input bytes** (`vsimd` SSE2 saturating arithmetic `decode_nibbles`, Algorithm 3, + `merge_bits`/`packus` via `i8x16_narrow_i16x8_u`). Main loop 32 hex bytes -> 16-byte store; one optional 16-hex-byte block -> 8-byte store; scalar tail `< 16` hex bytes. | `V128` from **32 hex input bytes** (`vsimd` `check_xn` biased `psubb` + signed `pcmpgtb` masks). 64-byte `and`-accumulated batches (one `pmovmskb` check per 64 bytes), 16-byte blocks, scalar `< 16` byte tail. |
| `wasm` (linear-memory) | `V128` from **32 binary input bytes** (`vsimd` swizzle-LUT `i8x16.swizzle` alphabet + native `i8x16.shuffle` interleave; `i16x8` widening for `encode`). Scalar pair-word tail `< 16` bytes. | Same `V128` saturating-arithmetic decoder as native (`i8x16.sub_sat_u`, `add_sat_u`, `min_u`, `i16x8.shl/shr_u`, `narrow_i16x8_u`, `bitmask` are all native Wasm SIMD instructions); same 32/16/tail block structure and 32-hex-byte threshold. | Same `check_xn` lane masks (native Wasm `i8x16.sub`, `and`, `lt_s`, `or`, `bitmask`); same 64/16/tail structure and 32-hex-byte threshold. |
| `wasm-gc` | Scalar on all lengths: `encode_bytes` uses 256-entry `UInt16` pair-word table stores; `encode` uses 256-entry `UInt32` UTF-16LE pair-word stores into `4*n` staging. `simd` parameter is ignored. | Scalar `unhex` 256-entry table (`0xff` sentinel) in 16-char flag-OR blocks with packed `UInt32` output stores plus scalar tail. `simd` ignored. | Parity check plus scalar `unhex` table scan. `simd` ignored. |
| `js` | Same scalar tables as `wasm-gc` (pure MoonBit, no JS FFI or `extern "js"` shortcuts). `simd` ignored. | Same scalar `unhex` table decode as `wasm-gc`. `simd` ignored. | Same scalar table validator as `wasm-gc`. `simd` ignored. |
| Any backend, `simd=false` | Scalar pair-word path on all lengths. | Scalar `unhex` table path on all lengths. | Scalar parity + table path on all lengths. |

Short-input scalar tails are exact and never read or write outside the input view
or requested output span. Thresholds (`32` input bytes for encode/encode_bytes and
`32` hex input bytes for decode/is_valid) were measured from native release
crossover runs comparing scalar and vector kernels at lengths around 8..256 bytes
and verified on whole public operations. On native, avoiding `i8x16_swizzle` and
`i8x16_shuffle` matters substantially: without SSSE3 enabled in `cl.exe`, those
intrinsics fall back to scalar per-lane loops and lose badly to scalar table loops.
Measured benchmark results and comparisons are recorded in [BENCHMARK.md](BENCHMARK.md).

## Correctness verification

Black-box tests in `hex_test.mbt` and white-box tests in `kernels_wbtest.mbt` cover
RFC 4648 §8 official vectors, all 256 byte values, all 256 byte values at every
lane position against an independent spec classifier, lengths `0..70` and vector
block boundaries, unaligned views at offsets `1..15` with guard bytes and
out-of-view invalid guard bytes, first-invalid-byte selection with multiple
errors, parity-first error priority, `decode_into` no-mutation prevalidation and
overflow-safe offset bounds, thousands of randomized differential round-trip and
malformed-input mutations, cross-checks against `moonbitlang/core/encoding/hex`,
and `HexError` equality and formatting on `native`, `wasm`, `wasm-gc`, and `js`.

Run from the workspace root:

```text
moon check ./hex --target all --deny-warn
moon test ./hex --target all
moon test ./hex --target native --enable-coverage
```

## Performance summary (CI snapshot)

Measured on GitHub-hosted CI runners across Windows, Linux, and macOS on `native`, `wasm`,
`wasm-gc`, and `js` (112 cases per backend, 1,344 measurements, attempt 1 of CI runs on
source commit `e5dcc96`). Full tables, unrounded statistics, and exact per-module run links
are in [BENCHMARK.md](BENCHMARK.md) and `BENCHMARK-DATA.json`. All ratios below use unrounded
mean latencies within each OS/backend (`best-ours` = fastest `own-*` label).

**Strengths (native and linear-memory `wasm`):**
- Validation (`is_valid`) is a standout SIMD win: `SIMD/scalar` median **~13.0x on native**
  and **~14.3x on `wasm`**, and `best-ours` reaches **~13.9x / ~35x** over the independent
  scalar `reference` on 8 KiB inputs.
- `encode_bytes` at 4 KiB reaches `SIMD/scalar` ~3.6x (native) / ~4.5x (`wasm`) and `best-ours`
  ~24–37x over `moonbase` byte encoding. Bulk `decode` at 8 KiB reaches `SIMD/scalar` ~2.8x
  (native) / ~4.6x (`wasm`).

**Where performance is weak and why:**
- **`encode` to `String` at 1 MiB** is roughly tied with the fastest comparison (`core` /
  `moonbase`): `best-ours` median ~1.00x on native and ~0.96x on `wasm`. Encoding hex digits
  is SIMD-fast, but producing a UTF-16 `String` writes and copies multi-megabyte staging
  buffers, so allocation and memory copies bound end-to-end time (`encode_bytes` avoids
  that `String` representation step and scales much better).
- **Tiny inputs** (`encode` at 16 bytes, `decode` at 32 bytes): `encode` 16-byte `best-ours`
  medians are ~0.86–0.95x on native/`wasm`/`js` with `SIMD/scalar` ~0.91–0.97x — per-call
  output allocation and dispatch overhead dominate over SIMD arithmetic.
- **`wasm-gc` and `js` scalar fallback:** SIMD hex kernels run on `native` and `wasm`; on
  `wasm-gc` and `js` `simd=true` executes the scalar path, so `SIMD/scalar` is ~1.0x there
  (cross-backend summary medians blend these scalar-fallback backends with SIMD backends).

## License and attribution

Licensed under MIT (`LICENSE`): `Copyright (c) 2026 justjavac` and
`Copyright (c) 2021 Nugine`. Incorporates algorithms adapted from `hex-simd` 0.8.0
and `vsimd` 0.8.0 (`https://github.com/Nugine/simd`, revision
`d74c030d9dc4f3cae02146d1f497ff62726ef09a`), originally MIT.

Benchmark results: [BENCHMARK.md](BENCHMARK.md).
