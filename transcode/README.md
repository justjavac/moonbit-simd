# justjavac/transcode

SIMD UTF-8 <-> UTF-16LE byte transcoding, UTF-16LE well-formedness validation,
and UTF-8 byte-length sizing in pure MoonBit, adapted from C++
[`simdutf`](https://github.com/simdutf/simdutf) **v9.6.0**, pinned revision
[`5b8b4cbc3993e6f5b4064bc61dea3939a627387a`](https://github.com/simdutf/simdutf/tree/5b8b4cbc3993e6f5b4064bc61dea3939a627387a).
Upstream is dual-licensed `Apache-2.0 OR MIT`; this module chooses the **MIT**
option and preserves simdutf copyright attribution in [`LICENSE`](LICENSE).

All functions convert directly between raw UTF-8 `Bytes`/`BytesView` and raw
UTF-16LE `Bytes`/`BytesView` **without emitting or stripping a byte-order mark**
and **without going through a `String`** on our own paths. There is no mutable
state object and no incremental streaming API.

## Scope and distinction from `justjavac/utf8`

- `justjavac/utf8` (this repository's sibling module) validates UTF-8, tracks
  incremental decoding state (`Validator`), and decodes UTF-8 into MoonBit
  `String` values.
- `justjavac/transcode` ports `simdutf`'s raw encoding-to-encoding conversion
  family: `convert_utf8_to_utf16le`, `convert_utf16le_to_utf8`,
  `validate_utf16le`, and `utf8_length_from_utf16le`. It produces raw byte
  arrays in a chosen fixed byte order (little-endian), never builds a `String`,
  and sizes UTF-8 output length without allocating UTF-8 output.

## Upstream files and algorithms ported

| Module functionality | Upstream source files and functions |
| --- | --- |
| UTF-8 -> UTF-16 scalar reference loop, strict range checks, surrogate pair assembly | `include/simdutf/scalar/utf8_to_utf16/utf8_to_utf16.h` (`convert`, `convert_with_errors`) |
| UTF-8 -> UTF-16 block dispatch, ASCII block widening, 1/2-byte block packing | `src/generic/utf8_to_utf16/utf8_to_utf16.h` (`validating_transcoder::convert*`, `is_1_2_byte_utf8_block`, `check_special_cases`), `src/generic/utf8_to_utf16/valid_utf8_to_utf16.h` (`convert_valid`), `src/westmere/sse_convert_utf8_to_utf16.cpp` (`convert_1_2_byte_utf8_to_utf16_16`), `src/tables/utf8_to_latin1_tables.h` (`pack_8` compaction layout) |
| UTF-8 SIMD validation on Wasm (lookup4) | `src/generic/utf8_validation/utf8_lookup4_algorithm.h` (`check_special_cases`, `check_multibyte_lengths`), `src/westmere/implementation.cpp` (`must_be_2_3_continuation`) |
| UTF-16 -> UTF-8 ASCII narrowing, 2-/3-byte classes, surrogate-pair scalar loop | `src/westmere/sse_convert_utf16_to_utf8.cpp` (`sse_convert_utf16_to_utf8`, `sse_convert_utf16_to_utf8_with_errors`), `include/simdutf/scalar/utf16_to_utf8/utf16_to_utf8.h` (`convert`, `convert_with_errors`) |
| UTF-16LE UTF-8 byte-length sizing without output allocation | `src/generic/utf16/utf8_length_from_utf16.h` (`utf8_length_from_utf16`), `src/generic/utf16/utf8_length_from_utf16_bytemask.h` (`utf8_length_from_utf16_bytemask` cost identity), `include/simdutf/scalar/utf16.h` (`utf8_length_from_utf16` per-unit weights) |
| UTF-16 surrogate pairing validation (SWAR and vector bitmasks) | `src/generic/validate_utf16.h` (`validate_utf16_with_errors` mask ideas), `src/generic/utf16/validate_utf16_blocks.h` (surrogate screening), `include/simdutf/scalar/utf16.h` (`surrogate_mask_4`, `valid_prefix` shift-carry relation, `validate`) |

Intentional adaptations from upstream:

- Only little-endian byte order is exposed (`utf8_to_utf16le`, `utf16le_to_utf8`,
  `is_valid_utf16le`, `utf8_length_from_utf16le`). Endianness swapping and
  Latin-1/UTF-32/replacement-character APIs are out of scope.
- Offsets are reported in **view-relative bytes** (`Int32`), not code-unit
  indices, with Unicode `valid_up_to`-style start-of-sequence positions.
  Conversion never returns a partial buffer on error; it raises `TranscodeError`.
- `utf8_to_utf16le` converts in one writing pass into an exact-size buffer
  pre-sized by a non-validating unit-count identity (validated while writing);
  `utf16le_to_utf8` validates and sizes in a first pass, then converts in a
  second pass into an exact-size buffer. Both return `FixedArray[Byte]`
  reinterpreted zero-copy as `Bytes` on success and discard partial internal
  buffers on error. Upstream C++ writes into caller-provided output buffers.

## Installation

```bash
moon add justjavac/transcode
```

Import in `moon.pkg`:

```text
import {
  "justjavac/transcode",
}
```

```mbt nocheck
// Inside a package or source file:
let u16le = @transcode.utf8_to_utf16le(b"Hello \xC3\xA9", simd=true)
let u8 = @transcode.utf16le_to_utf8(u16le, simd=true)
```

## Public API

| Declaration | Result / errors | Semantics |
| --- | --- | --- |
| `utf8_to_utf16le(input : BytesView, simd~ : Bool = true) -> Bytes raise TranscodeError` | UTF-16LE `Bytes` without BOM; raises `InvalidUtf8(Int32)` | Strict Unicode well-formed UTF-8 to UTF-16LE bytes. Non-BMP code points (`> U+FFFF`) become surrogate pairs (`4` output bytes). |
| `utf16le_to_utf8(input : BytesView, simd~ : Bool = true) -> Bytes raise TranscodeError` | UTF-8 `Bytes` without BOM; raises `OddByteLength` or `InvalidUtf16(Int32)` | Strict UTF-16LE to UTF-8. High+low surrogate pair -> 4 UTF-8 bytes; BMP non-surrogate -> 1, 2, or 3 UTF-8 bytes. |
| `is_valid_utf16le(input : BytesView, simd~ : Bool = true) -> Bool` | `Bool` (never raises) | `true` iff `utf16le_to_utf8(input)` would succeed: even byte length and valid surrogate pairing. Non-allocating on every path. |
| `utf8_length_from_utf16le(input : BytesView, simd~ : Bool = true) -> Int32 raise TranscodeError` | UTF-8 byte count `Int32`; raises `OddByteLength` or `InvalidUtf16(Int32)` | Exact number of UTF-8 bytes needed to encode the UTF-16LE content without allocating UTF-8 output. Raises the same errors at the same offsets as `utf16le_to_utf8` for the same `simd` flag. |
| `TranscodeError` (`pub(all) suberror`) | `InvalidUtf8(Int32)`, `OddByteLength`, `InvalidUtf16(Int32)` | Derives `Eq` and `Debug`, and implements `Show` (`err.to_string()`). |

See `README.mbt.md` and the doc-comment examples on each function for checked
assertion examples.

## Endianness, lane layout, and BOM policy

### UTF-16LE byte order

A code unit `0xHHLL` is stored as two bytes `[LL, HH]` in memory (low byte first).
Each 16-byte vector load (`unsafe_extract_v128_aligned`) produces a `V128` whose
`i16x8` lane `k` equals `byte[2*k] | (byte[2*k + 1] << 8)` on **both** native and
linear-memory Wasm (the underlying `v128.load` intrinsic builds lanes from
little-endian 64-bit words). A white-box test asserts lane 0 equals `0x0302` on
bytes `01 02 03 ...` at odd view offsets on all vector backends. This means the
vector kernels work directly on UTF-16LE bytes with zero byte-swap shuffles and
also on views whose backing-buffer start offset is odd (unaligned).

### BOM policy (`bom=false`, `ignore_bom=false`)

- **No BOM is ever prepended** to UTF-16LE or UTF-8 output (`bom=false`).
- **A leading BOM is never stripped** (`ignore_bom=false`): a leading UTF-8 BOM
  `EF BB BF` is decoded as the ordinary code point `U+FEFF` and encoded as
  `FF FE` in UTF-16LE. A leading UTF-16LE code unit `U+FEFF` (bytes `FF FE`) is
  encoded as ordinary 3-byte UTF-8 `EF BB BF` and counts as `3` bytes in
  `utf8_length_from_utf16le`.
- A second `U+FEFF` (or any interior `U+FEFF`) is treated identically to any
  other code unit.
- Noncharacters such as `U+FFFE` and `U+FFFF` **are accepted** in both
  directions and by `is_valid_utf16le` — this is standard UTF-16/UTF-8
  well-formedness, not Unicode scalar-value normalization.
- This matches core's `ignore_bom=false` convention (`core/encoding/utf8` and
  `core/encoding/utf16` only strip a BOM when `ignore_bom=true`).

## Error types and exact offset rules

All offsets are zero-based **byte offsets relative to the start of the passed
`BytesView`** (never absolute positions inside a larger backing `Bytes`).
Errors are identical for `simd=false` and `simd=true` on every backend:

- `InvalidUtf8(offset)` — `offset` is the first byte of the first malformed
  UTF-8 sequence (`valid_up_to` semantics, matching Rust `Utf8Error::valid_up_to`
  and the start offset of core's `Malformed` view):
  - Stray continuation bytes (`0x80..0xBF`) or invalid lead bytes (`0xC0`, `0xC1`,
    `0xF5..0xFF`): offset of that byte itself.
  - Overlong 2/3/4-byte encodings (e.g. `C0 AF`, `E0 80 80`, `F0 80 80 80`):
    offset of the sequence's lead byte.
  - UTF-8-encoded surrogates (`ED A0 80` .. `ED BF BF`): offset of `ED`.
  - Code points above `U+10FFFF` (`F4 90 80 80` and above): offset of lead byte.
  - Bad continuation byte at position `k` within a sequence, or truncated
    sequence at end of view: offset of that sequence's **lead byte** (not `k`),
    matching core `utf8.decode` failure positions.
- `OddByteLength` — raised by `utf16le_to_utf8` and `utf8_length_from_utf16le`
  when `input.length()` is odd. Carries no field and is checked **first**,
  before content inspection and before the input-size abort guard. For odd
  inputs `is_valid_utf16le` returns `false` (never raises).
- `InvalidUtf16(byte_offset)` — `byte_offset = 2 * code_unit_index` is the
  **byte offset** of the first unpaired/misordered code unit:
  - High surrogate (`0xD800..0xDBFF`) at end of input or followed by a
    non-low-surrogate (ASCII, BMP, high surrogate, etc.): reports that **high
    surrogate's** byte offset.
  - Low surrogate (`0xDC00..0xDFFF`) not immediately preceded by a high
    surrogate: reports that **low surrogate's** byte offset.
  - These match the byte offsets of core's `utf16.decode(..., ignore_bom=false,
    endianness=Little)` failure positions.

Agreement invariants verified by tests:

- `is_valid_utf16le(input, simd~)` equals `true` iff `utf16le_to_utf8(input,
  simd~)` returns without raising, and equals whether core
  `@core_utf16.decode(input, ignore_bom=false, endianness=Little)` succeeds.
- `utf8_length_from_utf16le(input, simd~)` raises the same variant and offset
  as `utf16le_to_utf8(input, simd~)` on every invalid input, and equals
  `utf16le_to_utf8(input).length()` on every valid input.

## Edge cases, ownership, and size limits

- **Empty input**: `utf8_to_utf16le(b"")` returns `b""`; `utf16le_to_utf8(b"")`
  returns `b""`; `is_valid_utf16le(b"")` returns `true`;
  `utf8_length_from_utf16le(b"")` returns `0`.
- **Unaligned subviews and guards**: every `BytesView` offset is accepted
  (offsets `0..15` and all alignments mod 8 are tested). Vector loads are only
  issued when a full 16-byte block fits inside the view (or, on Wasm lookup4
  helper loads at `i-1`, `i-2`, `i-3`, within the already-validated view prefix
  `[start, i + 16)`), and remaining tail bytes are read scalarly. No input byte
  outside the view is read by vector kernels, and input is never mutated.
- **Ownership and aliasing**: functions are stateless pure operations. `input`
  is borrowed immutably only during the call and never retained. The returned
  `Bytes` is a fresh allocation (`FixedArray[Byte]` converted without copying
  via `unsafe_reinterpret_as_bytes()` once its exact length is known) and shares
  no storage with `input` or with any later call's result. There are no mutable
  structs, so there are no shared-mutation or copy-independence concerns.
- **Input-size and overflow limits**:
  - `utf8_to_utf16le` aborts cleanly if `input.length() > 0x1FFF_FFF0`
    (536,870,896 bytes, ~512 MiB). Below that limit the pre-scan estimate
    `est_units <= 2 * input.length()` and output byte size `2 * est_units` both
    fit safely in `Int32`.
  - `utf16le_to_utf8` raises `OddByteLength` on odd length first, then aborts
    cleanly if `input.length() > 0x2AAA_AA90` (715,827,856 bytes, ~682.5 MiB),
    keeping `3 * (length / 2)` comfortably inside `Int32`.
  - `utf8_length_from_utf16le` accumulates costs in `Int64` (never overflowing
    for any allocatable `BytesView`) and aborts cleanly if the exact UTF-8 byte
    length exceeds `Int32::MAX` (`2,147,483,647` bytes) before converting to
    `Int32`.

## SIMD kernels and backend dispatch

All four public functions take `simd~ : Bool = true`:

- **`simd=false`**: always uses the scalar/SWAR paths below, regardless of
  backend or input length:
  - `utf8_to_utf16le`: scalar unit-count estimator with 8-byte SWAR ASCII skip,
    then a scalar span loop with 8-byte SWAR ASCII widening stores, branchless
    SWAR 4-Latin-pair blocks (`latin4`), SWAR 4-CJK-character blocks (`cjk4`),
    and SWAR 2-emoji-pair blocks (`emoji2`).
  - `utf16le_to_utf8`: scalar per-unit byte-length estimator plus one strictly
    validating scalar conversion loop with SWAR/byte stores.
  - `is_valid_utf16le`: non-allocating SWAR 4-code-unit surrogate pairing
    (`surrogate_mask_4le` + shift-carry relation from `simdutf` `valid_prefix`)
    with a scalar tail.
  - `utf8_length_from_utf16le`: non-allocating SWAR surrogate-free block skip
    plus scalar pairing validation summing per-unit costs in `Int64`.
- **`simd=true` on `native` and linear-memory `wasm`** (above the thresholds
  below):
  - `utf8_to_utf16le` (`>= 32` input bytes):
    - Pre-size pass uses `utf8_to_utf16_units_estimate_vector` (16-byte loads,
      continuation and `0xF0`-nibble masks, `pmovmskb` + `popcnt`).
    - `native` conversion pass (`utf8_to_utf16_vector_into`) is
      **shuffle-free** because MSVC baseline is SSE2 without `__SSSE3__`
      (`i8x16_swizzle` and `i8x16_shuffle` fall back to scalar heap-allocating
      loops on this toolchain). It uses 16/32-byte ASCII checks via `V128` masks
      and zero-extension widening (`i16x8_extend_low/high_i8x16_u`), a cheap
      continuation-position mask gate (`== 0xAAAA`) before 2-byte pair lane
      composition (`i16x8` shifts/masks -> one `V128` store for 8 code units),
      gated SWAR `cjk4` blocks, and bounded 12-byte validating scalar spans.
    - `wasm` conversion pass (`utf8_to_utf16_wasm_into`) uses native Wasm
      SIMD128 instructions: 16/32-byte ASCII widening, 2-byte lane composition,
      lookup4 validation (`check_special_cases` via native `i8x16.swizzle`
      nibble LUTs, `must_be_2_3_continuation` via `i8x16_sub_sat_u`, XOR of
      `must23_80` with `sc`) followed by `swizzle`/`shuffle` 1/2-byte packing
      (`convert_1_2_utf8_16_wasm`, porting `convert_1_2_byte_utf8_to_utf16_16`
      with derived `pack8` shuffle tables allocated once at module startup),
      plus `cjk4` SWAR and scalar spans.
  - `utf16le_to_utf8` (`>= 32` input bytes): pass 1 runs
    `utf16le_length_and_validate_vector` (surrogate/high-surrogate bitmasks +
    exact UTF-8 byte-length class sums in the same pass; allocates nothing);
    pass 2 runs `utf16le_to_utf8_vector_into` (32-unit/16-unit ASCII narrowing
    via `i8x16_narrow_i16x8_u` = SSE2 `packuswb` / native Wasm narrowing, pure
    2-byte `0x80..0x7FF` 16-bit-lane pair packing, pure 3-byte non-surrogate
    `i32x4` lane packing with overlapping 32-bit stores + exact last-lane
    3-byte stores, and scalar whole-pair spans for surrogate/mixed blocks and
    tails) into the exact-size `output`.
  - `is_valid_utf16le` (`>= 32` input bytes): `is_valid_utf16le_vector` scans
    16 bytes (8 code units) per iteration computing `sur_mask` from
    `(u & 0xF800) == 0xD800` and `high_mask` from `(u & 0xFC00) == 0xD800`
    (`i16x8_bitmask` = `pmovmskb` on SSE2). With `low_mask = sur_mask ^ high_mask`
    and incoming carry `prev_high`, validity is the single comparison
    `low_mask == (((high_mask << 1) | carry_bit) & 0xFF)`, carrying
    `(high_mask & 0x80) != 0` to the next block. Surrogate-free blocks skip all
    mask math in one branch; `< 16` remaining bytes and any pending carry are
    checked by the scalar tail without allocating.
  - `utf8_length_from_utf16le` (`>= 32` input bytes): one non-allocating pass
    (`utf16le_length_and_validate_vector`) combining the surrogate pairing
    check with the `simdutf` bytemask per-unit cost identity implemented with
    SSE2 `pand`/`pcmpeqw`/`paddw`/`psubw` (`c0 + c1 + is_surrogate_mask` deltas
    over base `1` per unit, so surrogates add `1 + 1 - 1 = 1` delta = `2` total
    bytes per code unit = `4` per pair) and `v128_any_true` ASCII block skips.
    `i16x8` accumulators flush every 4096 vectors to prevent lane overflow and
    sum into `Int64`.
- **Short inputs below 32 bytes on `native`/`wasm`**: run the scalar/SWAR paths
  listed under `simd=false` (except `utf16le_to_utf8` below threshold uses the
  scalar estimator + scalar checked span, and `utf8_to_utf16le` below threshold
  uses the scalar estimator + scalar span).
- **`wasm-gc` and `js`**: run the scalar/SWAR paths on **all** input lengths and
  `simd` is accepted for API parity but ignored (no `V128` kernels compiled
  into these targets).

Thresholds are constants `SIMD_U8_TO_U16_MIN`, `SIMD_U16_TO_U8_MIN`,
`SIMD_VALIDATE_MIN`, and `SIMD_LENGTH_MIN` (all `32` bytes in the current
implementation). They were chosen to keep vector setup worthwhile on small
inputs while avoiding overlap/span overhead; backend differences are tested
on all four supported targets.

## Benchmark comparison notes

Benchmarks live in `benchmarks/transcode/benchmark_wbtest.mbt` and compare
`own-scalar` (`simd=false`), `own-simd` (`simd=true`), and `core` per workload
(`<workload>:<implementation>:<size>:<param>` with `<size>` = view byte length
`view.length()` and `<param>` = view byte offset `0` or `1` in the backing
buffer). All inputs and subviews are prepared outside timing and all adapters
are asserted byte-identical before timing and in a non-benchmark `test` on all
four backends. Setting `TRANSCODE_BENCHMARK_REVERSE=1` reverses the
implementation order per workload without changing case names.

`core` adapter differences (because core lacks direct byte-to-byte APIs):

- `u8-to-u16` `core` composes `core/utf8.decode(view, ignore_bom=false)` ->
  `String` and `core/utf16.encode(..., bom=false, endianness=Little)` -> `Bytes`
  inside the timed callback (allocates an intermediate `String` plus output).
- `u16-to-u8` `core` composes `core/utf16.decode(..., ignore_bom=false,
  endianness=Little)` -> `String` and `core/utf8.encode(..., bom=false)` ->
  `Bytes` inside the timed callback.
- `validate-16le` `core` decodes to an allocated `String` via
  `core/utf16.decode` and returns whether it succeeded (`core` has no public
  non-allocating validator); ours returns `Bool` with zero allocations.
- `u16-utf8-len` `core` performs full `core/utf16.decode` + `core/utf8.encode`
  allocations and takes `.length()` (`core` has no length-only API); ours
  allocates no output buffer.

Qualitative local findings on native SSE2: SIMD excels on `u16-to-u8` ASCII,
Latin, CJK, and mixed text, on all length-only sizing and surrogate-heavy
validation workloads, and on ASCII, Latin-1, CJK, and mixed `u8-to-u16`.
Pure ASCII `u8-to-u16` output is twice the input byte size, so bulk ASCII
conversion is dominated by fresh 2x-size `FixedArray` zero-allocation and memory
writes rather than arithmetic. Surrogate-heavy `u16-to-u8` emoji workloads spend
pass 2 mostly in scalar whole-pair spans (already fast single-store 4-byte pair
writes) after vector pass-1 validation/sizing, so `own-simd` there is close to
(or locally slightly slower than) `own-scalar` while still several times faster
than the allocating `core` adapter. `is_valid_utf16le` on short or pure-ASCII
inputs is close to core because core's ASCII decoder path reinterprets a
surrogate-free buffer as a `String` without per-code-unit encoding work. See
[`BENCHMARK.md`](BENCHMARK.md) for verified CI snapshot tables once published.

## Verification

Tests and coverage checks run on all four targets:

```bash
moon check ./transcode --target all --deny-warn
moon test ./transcode --target all
moon test ./transcode --target native --enable-coverage
moon info ./transcode
moon fmt ./transcode
moon -C benchmarks check transcode --target all --deny-warn
moon -C benchmarks test transcode --target all
moon -C benchmarks bench --target native --release --no-parallelize -p justjavac/benchmarks/transcode
```

Coverage sources emitted by native coverage runs include
`_build/native/debug/test/justjavac/transcode/transcode.trace.source` and
`_build/native/debug/test/justjavac/transcode/transcode.whitebox_test.trace.source`.

Test oracles and differential coverage:

- Bundled `core` cross-checks using non-deprecated APIs with explicit
  `ignore_bom=false` / `bom=false` and `endianness=Little`:
  `@core_utf16.encode`, `@core_utf8.encode`, `@core_utf8.decode`,
  `@core_utf16.decode`.
- Thousands (3,000 random + boundary suites) of random Unicode strings over
  ASCII, Latin-1, Greek, CJK, emoji/astral (`> U+FFFF`), mixed text, and boundary
  code points `U+007F, U+0080, U+07FF, U+0800, U+D7FF, U+E000, U+FFFD, U+10000,
  U+10FFFF` plus noncharacters and BOM code units, tested at unaligned offsets
  `0..7` with sentinel guard bytes and round trips.
- **50,000** random and adversarial UTF-8 byte sequences compared against an
  independent Unicode Table 3-7 grammar validator (exact `InvalidUtf8` offsets)
  for both `simd` flags, with **10,000** additional core `utf8.decode` success
  and `utf16.encode` byte cross-checks and periodic standalone-view comparisons
  against poison guard bytes.
- **50,000** random `UInt16` sequences (both pure random `u16` words and
  structured valid-pair/lone-surrogate mixes, plus odd-length variants and
  unaligned odd/even view offsets) compared against core `utf16.decode` success
  and exact `TranscodeError` offsets on `utf16le_to_utf8` and
  `utf8_length_from_utf16le`.
- Exhaustive surrogate-mask math over all `3^8 * 2 = 13,122` lane-class/carry
  combinations, all `3^4 * 2` SWAR 4-unit words, vector-boundary surrogate
  pairs at lane 7 / lane 15 / lane 31 with view offsets `0..15`, exact kernel
  parity at non-zero destination offsets, and large inputs crossing the 4096
  vector accumulator flush boundary. Measured local native line coverage is
  `612/621` lines (~`98.55%` via `moon coverage report`); the remaining few
  lines are defensive size/overflow aborts or unreachable fallback raises.

## Performance summary (CI snapshot)

Measured across three OSes and four backends on CI (60 cases per backend, 720 measurements,
attempt 1 on source commit `e5dcc96`). Ours converts directly from UTF-8/UTF-16LE `BytesView`
to fresh `Bytes` (or Bool/Int for validation/sizing) with no intermediate `String`. Core has
no public direct byte-to-byte transcode, so `core` composes `core/encoding/utf8` and
`utf16` codecs allocating an intermediate `String` inside timing (and for `u16-utf8-len`
runs a full decode+encode just to read `.length()`). Read `BENCHMARK.md` and
`BENCHMARK-DATA.json` for exact tables and run URLs.

**Strengths on native and linear-memory `wasm`:**
- `utf16le_to_utf8` bulk ASCII is a strong vector case (`packuswb` narrowing after ASCII
  bitmask check): 1 MiB ASCII `SIMD/scalar` **~8.9x native / ~5.1x `wasm`** and `best-ours`
  vs `core` ~2.1–5.9x. `utf8_to_utf16le` ASCII 4 KiB reaches ~2.0x native / ~2.7x `wasm`
  `SIMD/scalar` (~5–8x over `core`).
- Zero-allocation `is_valid_utf16le` beats `core`'s decode-and-catch validator on all
  backends (which allocates a `String` on valid input): `SIMD/scalar` ~3.4x native / ~2.0x
  `wasm` on 8 KiB ASCII, `best-ours` vs `core` ~1.2–1.8x. `utf8_length_from_utf16le` reports
  large `best-ours` ratios (~6.5x median on mixed 64 KiB) — that gap reflects both vector
  sizing and the API difference that `core` has no length-only public API, so those cases are
  not pure encoding-throughput comparisons.

**Weak cases and why:**
- **`utf16le_to_utf8` emoji surrogate pairs (`u16-to-u8-emoji-8k`):** weakest SIMD case —
  cross-backend `SIMD/scalar` median **~0.99x** (**~0.90x on `wasm`**, below scalar; native
  ~1.25x). `simd=true` runs a vector validation/length pre-pass and then a conversion pass
  whose surrogate blocks still use scalar pair spans, while `own-scalar` validates and emits
  each pair's 4 UTF-8 bytes in one store in a single pass. Two passes without vectorized pair
  encoding do not pay off on `wasm` (and hover near parity on native).
- **3-byte CJK `utf8_to_utf16le` (`u8-to-u16-cjk-4k`) trails `core` on native and `js`:**
  `best-ours` vs `core` medians are **~0.40x on native** (range ~0.33–1.72 across native runs)
  and **~0.19x on `js`**, despite native `SIMD/scalar` ~1.4x and `wasm` `best-ours` ~2.1x.
  On native SSE2 without SSSE3, byte `swizzle` scalarizes so 3-byte/4-byte gathering uses SWAR
  helpers shared with scalar code rather than vector gather, limiting our margin; on `js`
  ours falls back to a pure MoonBit scalar byte loop whereas `core` `utf8.decode` calls V8's
  native `TextDecoder` — native C++ transcoding our scalar JS path cannot match.
- **Allocation/bandwidth and fallback backends:** bulk 1 MiB ASCII `utf8_to_utf16le` produces
  2 MiB of output, so allocation/zeroing and store traffic temper `SIMD/scalar` ratios
  (~1.18x cross-backend median). `wasm-gc` and `js` run scalar fallback for `simd=true`
  (`SIMD/scalar` ~1.0x on those backends).

## License

MIT (`license = "MIT"` in `moon.mod`). Contains `Copyright (c) 2026 justjavac`
and `Copyright 2021 The simdutf authors`. Algorithms and data layouts are
adapted from `simdutf` v9.6.0 (`https://github.com/simdutf/simdutf`), revision
`5b8b4cbc3993e6f5b4064bc61dea3939a627387a`, originally licensed under
`Apache-2.0 OR MIT`; the MIT option is chosen here. The full MIT license text,
upstream attribution, and the exact list of adapted upstream files are in
[`LICENSE`](LICENSE).
