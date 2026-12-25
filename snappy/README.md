# justjavac/snappy

Pure MoonBit **Snappy raw block** compression and bounded decompression with
portable `V128` SIMD kernels on `native` and `wasm`. This module implements the
Snappy raw format from `format_description.txt` (no framing, no CRC) and
interoperates with upstream Google Snappy (`snappy::Compress` / `snappy::Uncompress`),
Go `golang/snappy` raw blocks, and `gaato/snappy` `compress_raw` / `decompress_raw`.

## Upstream and ported scope

- Upstream reference: official Google Snappy
  (`https://github.com/google/snappy`), release **1.2.2**, revision
  `6af9287fbdb913f0794d0148c6aa43b58e63c8e3`, BSD-3-Clause
  (`Copyright 2011, Google Inc.`).
- Upstream files adapted: `snappy.cc` (`MaxCompressedLength`, `TableEntry`
  Knuth hash and `uint16_t` mask indexing, `EmitLiteral`, `EmitCopyAtMost64`,
  `EmitCopy`, `CalculateTableSize`, `CompressFragment` probe/skip/match-chain
  structure, `Compress` fragment loop, `ReadUncompressedLength`, and
  `SnappyArrayWriter` exact-capacity/exact-exhaustion checks), `snappy.h`
  (`kBlockSize = 65536`, `kMinHashTableBits = 8`, `kMaxHashTableBits = 15`),
  `snappy-stubs-internal.h` (`Varint` 32-bit little-endian base-128 encoding,
  5-byte maximum and `2^32 - 1` ceiling), `snappy-internal.h` (`FindMatchLength`
  word comparison and `IncrementalCopy` overlap semantics), and
  `format_description.txt` (normative tag, literal, copy, and preamble rules).
- Provenance and license texts: `NOTICE` and `LICENSE-BSD` (upstream BSD-3-Clause),
  plus `LICENSE` (MIT for original MoonBit contributions).
- In scope: stateless one-shot compression and bounded decompression of **raw
  Snappy block streams** over `BytesView` inputs and an explicit `simd` kernel
  selector.
- Out of scope: Snappy **framing** format (stream identifier `ff060000734e61507059`,
  chunk types, masked CRC32C checksums, skippable/unskippable chunks), level-2
  double-hash compression (`CompressFragmentDoubleHash`), streaming
  `Source`/`Sink`/`ByteArraySource` interfaces, IOVec compression, linked or
  external dictionaries, and C/C++ wild-copy overruns. Callers needing framing or
  checksums must use a framing layer on top.

## Installation and import

Add the module to your `moon.mod` with `moon add justjavac/snappy`, then import the
root package in `moon.pkg`:

```text
import {
  "justjavac/snappy",
}
```

The default package alias is `@snappy`. The module is pure MoonBit and imports only
`moonbitlang/core/simd` in production (experimental package enabled in this
package's own `moon.pkg`; downstream users do not need to enable experimental
packages themselves). It has zero third-party dependencies and no C, C++, Rust,
assembly, or FFI code.

## Public API

| Function / type | Signature | Semantics |
| --- | --- | --- |
| `compress_bound` | `compress_bound(input_size : Int) -> Int` | Maximum worst-case compressed byte count `32 + input_size + input_size / 6` for `0 <= input_size <= 1840700242` (`0x6DB6DB52`), and `0` for `input_size < 0` or `input_size > 1840700242` (upstream `MaxCompressedLength`; never overflows `Int`). |
| `compress` | `compress(input : BytesView, simd~ : Bool = true) -> Bytes` | Compresses `input` into a complete raw Snappy stream: varint32 length preamble plus independent 64 KiB fragments. Non-raising (aborts only above `MAX_INPUT_SIZE` = 1,840,700,242 bytes, where `compress_bound` would exceed `2^31 - 1`). Byte-identical for `simd=true` and `simd=false` on every backend. Never aliases `input`. |
| `decompress` | `decompress(input : BytesView, max_output~ : Int, expected_size~ : Int = -1, simd~ : Bool = true) -> Bytes raise SnappyError` | Decodes one complete raw Snappy stream bounded by `max_output` (and `expected_size` when `>= 0`). Never reads outside `input`, never writes past its working buffer, never panics on untrusted bytes, raises only `SnappyError`. Returns exact-length `Bytes` never aliasing `input`. |
| `SnappyError` | `Truncated(offset~ : Int)`, `Corrupt(offset~ : Int)`, `OutputOverflow(limit~ : Int)`, `LengthMismatch(expected~ : Int, actual~ : Int)` | `suberror` with derived `Eq` and `Debug`, plus `Show` and `to_string()`. Offsets are view-relative byte indices into compressed `input`; `limit`, `expected`, and `actual` count uncompressed bytes. |

### Raw Snappy format summary

Each raw stream is:

1. **Preamble**: uncompressed byte length `0..=2^32 - 1` as a base-128
   little-endian varint of `1..=5` bytes (low 7 bits data, bit 7 continuation).
   Empty output is `b"\x00"`.
2. **Elements** until the exact end of `input`, producing exactly the declared
   length. Each element starts with a tag byte whose low 2 bits select the type:
   - `00` **literal**: if `code = tag >> 2` is `< 60`, length is `code + 1`; if
     `code` is `60..=63`, `code - 59` (`1..=4`) little-endian bytes follow giving
     `len - 1` (`len` up to `2^32` before bounds checks), then `len` literal bytes.
     Consecutive literals and non-minimal extended literal lengths are permitted.
   - `01` **copy-1**: length `4 + ((tag >> 2) & 7)` (`4..=11`), offset `((tag >> 5) << 8) | next_byte`
     (`0..=2047` encodable, `1..=2047` legal; 2 bytes total).
   - `10` **copy-2**: length `1 + (tag >> 2)` (`1..=64`), 2-byte little-endian
     offset (`0..=65535` encodable, `>= 1` legal; 3 bytes total).
   - `11` **copy-4**: length `1 + (tag >> 2)` (`1..=64`), 4-byte little-endian
     offset (`0..=2^32 - 1` encodable, `>= 1` and `<= produced` legal; 5 bytes total).
   - Copy offset `0` is illegal; offset `> produced` (before output start) is
     illegal. Length may exceed offset (overlap / RLE forward copy semantics).
     There is **no** LZ4 `LASTLITERALS` or `MFLIMIT` end-of-block margin: streams
     may end on a copy, and literals need no trailing minimum.

## State, ownership, and aliasing

This package exposes no public struct or class types; every call is stateless:

- Input `BytesView` values are read-only. Only view-relative bytes
  `[0, input.length())` are accessed (`input.start_offset()` is respected
  internally), so subviews at unaligned offsets inside a larger backing `Bytes`
  work identically to freshly allocated buffers and never read prefix/suffix
  sentinel bytes outside the view.
- Returned `Bytes` are freshly created per call and never alias `input` or any
  other call's result. On decode the working `FixedArray[Byte]` has exact length
  `declared` and clean decode produces exactly `declared` bytes, so `finish_bytes`
  returns it zero-copy via `unsafe_reinterpret_as_bytes()`. On compress the
  temporary buffer has `compress_bound(n)` capacity and `finish_bytes` reuses it
  without copying when exact or copies `[:p]` to an exact-length `Bytes` otherwise.

## Error and edge rules

### Compression edges

- `compress(b"", ...)` returns `b"\x00"` (1-byte varint length `0`, no elements).
  Cross-checked with `gaato` `compress_raw(b"")` and `decompress_raw(b"\x00")`.
- Compression works on `kBlockSize = 65536` uncompressed fragments: each fragment
  is compressed independently with a cleared hash table and offsets within that
  fragment (`1..=65535`), so emitted matches never cross fragment boundaries.
  Offsets in emitted copies are `< 65536` (copy-1 or copy-2 tags; `compress` never
  needs copy-4 tags, which remain fully supported on decode).
- `compress` output is at most `compress_bound(input.length())` bytes and always
  decodes back to `input` in our decoder, `gaato` `decompress_raw`, and independent
  spec reference decoders.

### Decompression limit and header precedence

Parameter checks run in this exact order **before** reading any `input` byte:

1. `max_output < 0` raises `OutputOverflow(limit=max_output)`.
2. `expected_size < -1` raises `OutputOverflow(limit=expected_size)`.
3. `expected_size >= 0 && expected_size > max_output` raises
   `OutputOverflow(limit=max_output)`.

The preamble varint is then read (accumulating into `UInt64`, never overflowing
`Int32` or `UInt64`). On malformed preamble bytes:

- Input ending before a terminating varint byte (including `b""`) raises
  `Truncated(offset=input.length())`.
- Five bytes all with continuation bit set, or a 5-byte value `> 0xFFFFFFFF`
  (`2^32 - 1`), raises `Corrupt(offset=0)`. Non-minimal varints of `<= 5` bytes
  whose value is `<= 0xFFFFFFFF` are accepted (same as upstream
  `ReadUncompressedLength` and `gaato` `read_length`).

After a valid varint `declared` (`0..=2^32 - 1`) occupying `used` bytes, checks run
in this exact order **before allocating any output buffer**:

4. `declared > max_output` raises `OutputOverflow(limit=max_output)`. Since
   `max_output` is `Int` (`Int32`), this also caps `declared` at `2^31 - 1`.
5. `expected_size >= 0 && declared != expected_size` raises
   `LengthMismatch(expected=expected_size, actual=declared)`. When `declared >
   max_output` and `declared != expected_size` both hold, `OutputOverflow` wins.
   `LengthMismatch` is raised only here (header vs `expected_size`), so `actual`
   (`declared`) may be greater than or smaller than `expected`.
6. `declared > 22 * (input.length() - used)` raises `Corrupt(offset=0)`. No valid
   Snappy stream can exceed `64/3 = 21.33x` expansion per element byte, so this
   rejects impossible length declarations from tiny inputs without rejecting any
   valid stream and prevents large speculative allocations.

Only after all six checks pass is one `FixedArray[Byte]` of exact length `out_len =
declared` allocated (`max_output=0` on `b"\x00"` succeeds and returns `b""`).

### Exact `SnappyError` mapping and offset definitions

All `offset` fields are **view-relative byte indices into the compressed `input`
`BytesView`** (`0` is the first byte of the view, never `input.data()[0]`), and
never exceed `input.length()`.

| Variant | Raised when | Exact field meaning |
| --- | --- | --- |
| `Truncated(offset~)` | Input ends inside preamble varint; or (after pre-allocation header checks 4–7 pass) input ends inside literal length-extension bytes (`1..4` bytes) or before all literal payload bytes are present, inside copy-1 (`< 1` remaining), copy-2 (`< 2`), or copy-4 (`< 4`) offset bytes, or cleanly after complete elements with `produced < declared` | `offset` always equals `input.length()` — the view-relative index where additional input bytes were required |
| `Corrupt(offset~)` — header | Preamble varint has 5 continuation bytes or value `> 2^32 - 1`; or `declared > 22 * remaining_input_bytes` | `offset` is `0` (start of the preamble varint field) |
| `Corrupt(offset~)` — literal length exceeds output | `len` exceeds remaining declared output `out_len - produced` (input availability is checked first, so truncated literal payload reports `Truncated` instead) | `offset` is `tag_pos`, the view-relative index of the literal's tag byte |
| `Corrupt(offset~)` — bad copy offset or copy length | Copy `offset == 0`, copy `offset > produced` (including copy-4 offsets `>= 2^31` via unsigned comparison), or copy `len > out_len - produced` | `offset` is `tag_pos`, the view-relative index of the copy's tag byte |
| `OutputOverflow(limit~)` | Invalid `max_output`/`expected_size` parameter rules (steps 1–3), or `declared > max_output` (step 4) | `limit` equals `max_output` for steps 1, 3, 4 and `expected_size` for step 2 |
| `LengthMismatch(expected~, actual~)` | `expected_size >= 0` and `declared != expected_size` after step 4 passes | `expected = expected_size`, `actual = declared` (`0 <= actual <= max_output`, `0 <= expected <= max_output`, and `actual != expected`) |

### Full-input exhaustion and trailing bytes

Decoding succeeds only when the element loop reaches `ip == input.length()` with
`op == declared`. There is no separate "stop once `declared` bytes are produced"
early exit: extra bytes after the declared output has already been produced are
parsed as another tag and fail because they either lack input bytes for their
length/offset/payload (`Truncated(offset=input.length())`) or would exceed the
zero remaining output capacity / invalid offset (`Corrupt(offset=tag_pos)`). This
matches upstream `InternalUncompressAllTags` returning
`decompressor->eof() && writer->CheckLength()` and `gaato` `decompress_raw`
(decoding `while ip < n` and checking `op == end`).

### Offset window rules

- Decoder: accepts any copy offset in `1..=produced` regardless of distance from
  64 KiB fragment boundaries and regardless of the 32 KiB historical compressor
  window (explicitly required by `format_description.txt` and upstream
  `AppendFromSelf`). Copy-4 offsets `>= 65536` are tested including offsets
  `> 32768` and `> 65535`.
- Compressor: emits matches only within each 64 KiB fragment with offsets in
  `1..=65535`, matching upstream `CompressFragment` `kBlockSize` behavior.

### Backend `simd` dispatch matrix

Both `native`/`wasm` SIMD paths and scalar fallbacks are pure MoonBit and run on
Windows, Linux, and macOS with toolchain-supported targets.

| Backend target | `compress(..., simd=true)` | `compress(..., simd=false)` | `decompress(..., simd=true)` | `decompress(..., simd=false)` |
| --- | --- | --- | --- | --- |
| `native` (Windows/Linux/macOS) | Scalar hash-table match search + `V128` match-length compare + `V128` literal copy | Scalar match search, 8-byte XOR `ctz` match count, 8-byte word literal copy | Inline short-literal/`offset >= 16`/`offset >= 8` 64-bit word loops + `V128` `offset == 1` splat (`decode_simd.mbt`); `copy_*_dispatch` on remaining paths | Inline 64-bit word short-literal/match loops + `u64` `offset == 1` splat (`decode_simd.mbt`); `copy_*_dispatch` (`simd=false`) on remaining paths |
| `wasm` (Wasm SIMD128) | Same split as `native`, compiled to Wasm SIMD128 `v128` ops | Scalar path (8-byte word count, 8-byte word literal copy) | Same `decode_simd.mbt` inline loop with Wasm `v128` splat | Same `decode_simd.mbt` inline loop (scalar branch of `offset == 1`) |
| `wasm-gc` | Scalar kernels (`simd` flag has no vector effect) | Scalar kernels | `decode_gc.mbt` scalar loop (32-bit inline short-literal copy + scalar dispatch match copy) | Same as `simd=true` |
| `js` | Scalar kernels (`simd` flag has no vector effect; 4-byte word count/copy avoids `BigInt`) | Scalar kernels | `decode_js.mbt` scalar 32-bit word loops (no 64-bit BigInt copy loops) | Same as `simd=true` |

Target-specific decode and dispatch files (`decode_simd.mbt`, `decode_gc.mbt`,
`decode_js.mbt`, `dispatch_simd.mbt`, `dispatch_scalar.mbt`) are selected by
`moon.pkg` `options(targets: ...)` rather than large per-file `#cfg` blocks, so
only target-compiled code is built and traced on each backend.

Cross-setting guarantees:
- `compress` output is **byte-identical** for `simd=true` vs `simd=false` on
  every backend (and across all four backends for the same input), because match
  probing, hash table sizing, skip steps, and match selection never branch on
  `simd`, and both match-length counters compute exact common-byte counts.
- `decompress` produces identical `Bytes` on success and identical `SnappyError`
  values on failure for `simd=true` and `simd=false`.

## Algorithm and SIMD kernel notes

- **Compressor (`compress.mbt`, adapted from `snappy.cc` `CompressFragment`)**:
  per-fragment `calculate_table_size(fragment_size)` (`256..=32768` power of two,
  identical to upstream `2 << Log2Floor(input_size - 1)` clamped to `kMin`/`kMax`).
  Hash index uses upstream `TableEntry` semantics for a `uint16_t` table:
  `((bytes * 0x1E35A7BD) >> 17) & (table_size - 1)`. The 15-bit shift from the top
  of the product and masking by `table_size - 1` is algebraically identical to
  upstream's byte-offset `hash16 & (2 * (table_size - 1))` pointer arithmetic.
  `table` is allocated once per `compress` call (maximum fragment table size)
  and its `0..<table_size` prefix is cleared per fragment; all reads/writes use
  `unsafe_get`/`unsafe_set` guarded by the `hash_index` mask proof.
- **Probe loop**: starts at fragment-relative `ip = 1` (table zeros act as
  candidate position `0`, always strictly `< ip`), `skip = 32` with `step = skip >> 5`,
  `skip += step`, `next_ip = ip + step`, aborting match search when `next_ip >
  ip_limit` (`end - 15`, `kInputMarginBytes = 15`). Every `4`-byte load and
  `uint32` read is guarded so indices never exceed `ip_limit + 4 < end`. On a
  4-byte match it emits the pending literal `[next_emit, ip)`, extends the match
  to `end`, emits copies via upstream `EmitCopy` 64/60 chunking, then tests hashes
  at `ip - 1` and `ip` to chain immediate adjacent matches before advancing `ip`
  by 1 to resume scanning. None of Snappy's format rules depend on LZ4's
  `LASTLITERALS`/`MFLIMIT` margins: the only margin is the compressor's own
  15-byte probe search limit, and trailing bytes after a match are emitted as one
  final literal (or nothing when `ip == end`).
- **Match-length SIMD (`count_match_simd`)**: compares 16 bytes per step using
  `V128` vectors built from two backing-`Bytes` 64-bit intrinsic loads
  (`buf.unsafe_read_uint64_le(base + i)` -> `i64x2_splat` + `i64x2_replace_lane`)
  fed into `@simd.i8x16_eq` and `@simd.i8x16_bitmask`, XORs the mask with
  `0xFFFF`, and uses `.ctz()` on the nonzero mask. Tails use 64-bit XOR `ctz`
  words and bytes. On this toolchain `BytesView` `unsafe_read_uint64_le` and
  `unsafe_extract_v128_aligned` lack `#inline` and compile to per-call C
  wrappers taking `BytesView` by value; reading through the hoisted backing
  `Bytes` (`input.data()` + `input.start_offset()` hoisted once) inlines to
  direct `READ_UINT64_LE` word loads with zero wrapper calls. Uses **no
  `i8x16_shuffle` or `i8x16_swizzle`** (which scalarize on non-SSSE3 native
  baseline), mapping to SSE2 on x86 (`pcmpeqb`, `pmovmskb`) and native SIMD128
  on `wasm`. Both compared positions lie in immutable `input` (`b < a` and
  `limit - a >= 16` ensures `b + 16 <= limit`), so overlap never affects counting.
- **Inline decode loop (`decode_simd.mbt` on `native`/`wasm`)**: writes hot copy
  steps directly in the loop body (because `moonc` native codegen emits large
  `#inline` helpers as out-of-line C calls):
  - Short literals (`len <= 16` with `n - ip >= 16` and `out_len - op >= 16`) use
    two 64-bit intrinsic loads/stores inline. The extra bytes beyond `len` land
    strictly inside `work` (`op + 16 <= out_len`) and are overwritten by the next
    elements' real output because contiguous decoding fills `[0, out_len)` before
    returning (upstream `SnappyArrayWriter::TryFastAppend` `space_left >= 16`
    invariant). When `n - ip < 16` or `out_len - op < 16`, calls
    `copy_literals_dispatch` (exact `len` writes).
  - Longer literals (`len > 16` outside the short fast path) call
    `copy_literals_dispatch` (`copy_literals_simd` 16-byte `V128` stores + 8-byte
    + byte exact tails for `simd=true`, `copy_literals_scalar` 8-byte words + 4-byte
    + byte tails for `simd=false` on non-JS).
  - Match copies with `offset >= 16` (16-byte or 8-byte word strides; `V128` or
    2x64-bit loop) never read bytes written by the same match before they are
    stored because source ends at or before the store cursor. `offset == 1` uses
    `i8x16_splat` 16-byte stores (`simd=true`) or 64-bit word splat (`simd=false`).
    `8 <= offset < 16` uses overlap-safe 64-bit word strides (each 8-byte load ends
    at or before the write cursor) plus `< 8` byte tail. `2 <= offset < 8` calls
    `copy_match_dispatch` (scalar or period-strided `copy_match_simd` fallback).
  - Private `copy_literals_*` and `copy_match_*` kernels themselves always write
    exact `len` bytes (verified with sentinel guards in `snappy_wbtest.mbt`), and
    scalar kernels avoid `UInt64` copy loops on `js` (`u32` loops / splats).
  - `decode_gc.mbt` (`wasm-gc`) and `decode_js.mbt` (`js`) run scalar 32-bit word
    loops (32-bit inline short-literal slack copies of 4 words inside `out_len`
    capacity, dispatch match copies) for both `simd` values.

## Limits and performance expectations

- Maximum input to `compress` / maximum non-zero `compress_bound` argument:
  `MAX_INPUT_SIZE = 1,840,700,242` (`0x6DB6DB52`) bytes, where
  `compress_bound(n) = 32 + n + n/6` reaches `2^31 - 1` (the largest positive
  `Int32` / MoonBit array length). Above this, `compress_bound` returns `0` and
  `compress` aborts. Inputs above `2^32 - 1` are also excluded by the Snappy
  varint32 preamble spec.
- `decompress` bounds output by `max_output` (`Int`, at most `2^31 - 1`) before
  allocating and checks the input-derived `22x` expansion sanity bound before
  allocating, so hostile varints cannot trigger multi-gigabyte allocations.
- Expected strengths: zero input materialization (hashing and match counting run
  directly on `BytesView` backing bytes), one output allocation per call and one
  hash table allocation per `compress` call, inline short-literal/short-match
  decode loops (avoiding per-element C helper calls on native), fast `offset == 1`
  `V128` splat decompression, and upstream skip progression on incompressible data.
- Expected weak cases: hash probing and hash table updates are scalar (portable
  `V128` has no gather), so compression gains from `simd=true` are modest and
  short-match text compression can be slightly slower than `simd=false` (matches
  shorter than 16 bytes never enter the 16-byte compare loop and pay extra branch
  checks; `V128` lane assembly for literal loads adds instructions over plain
  64-bit copies). On `wasm-gc`/`js` `simd=true` is an explicit scalar fallback
  and provides no vector speedup.

### Local Windows `native` release observations (local machine, not a CI snapshot)

Measured locally with `moon -C benchmarks bench --target native --release
--no-parallelize -p justjavac/benchmarks/snappy` (`--no-parallelize`, core runner
10 batches, `SNAPPY_BENCHMARK_REVERSE=0` and `=1` checked in the same session;
labels `own-scalar` = `simd=false`, `own-simd` = `simd=true`, `gaato` =
`gaato/snappy@0.1.1`). These are local development-machine numbers for orientation
only — authoritative cross-OS snapshots are published by CI in
[BENCHMARK.md](BENCHMARK.md) and `BENCHMARK-DATA.json`. Means below are forward-run
microseconds (CV `< 5%` except a few `own-scalar`/`own-simd` `random`/`repeat`
entries at `5%..8%`, which are possible noise per project rules):

| Workload | `own-scalar` | `own-simd` | `gaato` | Observation |
| --- | --- | --- | --- | --- |
| `c-ascii-4k` (compress 4 KiB) | 0.895 us | 0.840 us | 6.320 us | Ours ~7x faster than `gaato` (~4.5 GiB/s). |
| `c-text-64k` (compress 64 KiB words) | 142.3 us | 174.3 us | 235.6 us | Ours ~1.4x faster than `gaato`; `own-scalar` beats `own-simd` (short matches rarely fill a 16-byte vector). |
| `c-zero-64k` (compress 64 KiB zeros) | 8.35 us | 8.98 us | 72.95 us | Ours ~8x faster than `gaato`. |
| `c-random-64k` (compress 64 KiB noise) | 11.20 us | 10.29 us | 10.12 us | Roughly tied with `gaato` (~10 us, near CV ~6% noise band); dominated by scalar hash probes. |
| `c-repeat-1m` (compress 1 MiB period 37) | 409.7 us | 418.4 us | 1401.5 us | Ours ~3.4x faster than `gaato` (~2.4 GiB/s). |
| `c-offset-1` (compress 32 KiB unaligned text) | 73.0 us | 83.1 us | 108.6 us | Ours ~1.4x faster than `gaato` from unaligned view offset 1. |
| `d-ascii-4k` (decompress 4 KiB) | 0.359 us | 0.371 us | 0.585 us | Ours ~1.6x faster than `gaato` (~10.5 GiB/s). |
| `d-text-64k` (decompress 64 KiB text) | 41.2 us | 41.0 us | 38.7 us | Close (~1.5 GiB/s); `gaato` ~6% faster (within small-run variance). |
| `d-zero-64k` (decompress 64 KiB zeros) | 5.72 us | 5.22 us | 75.0 us | Ours ~14x faster than `gaato` (~11.7 GiB/s with `V128` splat). |
| `d-random-64k` (decompress 64 KiB literal) | 3.67 us | 2.74 us | 2.43 us | `gaato` ~11% faster than `own-simd` (~25 GiB/s vs ~22 GiB/s): `gaato` uses direct 16-byte loads/`memmove` paths while our `V128` literal loads assemble vectors from two 64-bit words. |
| `d-repeat-1m` (decompress 1 MiB period 37) | 439 us | 449 us | 431 us | Near parity (~2.2 GiB/s): `offset=37` matches repeatedly load bytes just written by the same copy, incurring partial store-to-load forwarding stalls in all three decoders. |
| `d-short-32` (decompress 32 B) | 0.081 us | 0.083 us | 0.163 us | Ours ~2x faster than `gaato` (~81 ns). |

## Tests and verification

- Black-box `snappy_test.mbt` and `vectors_test.mbt` tests cover all tag types
  (short and 1..4-byte literal length codes `60..63`, copy-1, copy-2, copy-4),
  offsets (`1, 2, 3, 4, 7, 8, 15, 16, 17, 255, 256, 2047, 2048, 32767, 32768, 65535`
  plus copy-4 offsets `> 65535`), lengths around `60/61` and `65535/65536/65537`,
  multi-fragment boundaries (`65535`, `65536`, `65537`, `131072`, `1048576`),
  unaligned subviews (`0,1,2,3,7,15` byte offsets with sentinels), corpus slices
  from upstream `testdata/` verified by SHA-256, Rust `snap` reference crate raw
  golden crosscheck streams (from `gaato/snappy` vectors), Google `FourByteOffset`
  unit-test streams, upstream
  `baddata1..3.snappy` malformed streams, exhaustive error mapping/precedence
  checks, and tens of thousands of fuzz and mutation inputs checked for
  `simd=true`/`false` parity (identical `Bytes` or identical `SnappyError`).
- White-box `snappy_wbtest.mbt` tests check private copy and match-count kernels
  against independent byte-by-byte oracles with sentinel guards around
  destination slices (offsets `1..=40` x lengths `0..=160` exhaustive, plus
  boundary lengths and alignments).
- Comparison cross-checks against `gaato/snappy` (`@snappycmp`) on all four
  backends (`native`, `wasm`, `wasm-gc`, `js`) live in
  `benchmarks/snappy/*_wbtest.mbt` alongside the 36-case benchmark harness.

## Performance summary (CI snapshot)

All ratios below come from CI (`workflow_dispatch` [run 51722215242](https://github.com/justjavac/moonbit-simd/actions/runs/51722215242), `run_attempt=1`, source commit [`1e3deb5`](https://github.com/justjavac/moonbit-simd/commit/1e3deb5cf2f1bd126645176ae8787510bf4b91ae)) covering 3 OSes x 4 backends x 36 cases per backend. Full tables, per-case means, CVs, and unrounded JSON are in [BENCHMARK.md](BENCHMARK.md) and [BENCHMARK-DATA.json](BENCHMARK-DATA.json). Within this module all three OS records share one `run_id`, attempt, and source commit; the five batch-6 modules were measured in separate per-module runs, so `run_id` differs across those modules.

Runners: Linux x86-64 (Intel Xeon Platinum 8573C), macOS ARM64 (`Apple M1 (Virtual)`), Windows x86-64 (AMD EPYC 9V45). Shared-runner CV >= 5% occurs on 39/108 native, 35/108 wasm, 44/108 wasm-gc, and 56/108 js summaries (mostly macOS VM).

Ratios below use `best-ours vs gaato` = `gaato` time / best `own-*` time and `SIMD/scalar` = `own-scalar` time / `own-simd` time (above 1 = ours or SIMD faster, 3-OS medians of mean-time ratios):

- **Strong vs `gaato`**: `d-zero-64k` RLE (`offset=1`) decode is **19.08x native / 14.32x wasm / 2.58x wasm-gc / 2.82x js** faster (`gaato` `@blit.forward` copies `offset=1` matches byte-by-byte; ours splats into `u64`/`V128` stores). Compress `c-repeat-1m` **5.69x native / 5.27x wasm**, `c-ascii-4k` **4.32x / 3.21x**, `c-zero-64k` **4.19x / 5.03x**.
- **Weak SIMD on text compression (real, low-CV on x86)**: `c-text-64k` `SIMD/scalar` is **0.91 Linux / 0.87 Windows native** (CV <= 1.8%) and `c-offset-1` **0.91 Linux / 0.89 Windows** (CV <= 0.9%). `count_match_simd` builds vectors with `splat`+`replace_lane` from 4 scalar loads and uses `i8x16_bitmask`, which loses to scalar `u64` XOR + `ctz` on short text matches. Use `simd=false` for mixed text on x86 native/wasm.
- **Weak literal-copy cases vs `gaato`**: `c-random-64k` `best-ours` is **0.84 native / 0.27 wasm / 0.11 wasm-gc** (~3.7x slower on `wasm`, ~9x slower on `wasm-gc`); `d-random-64k` (one ~64 KiB literal) is **0.66 native / 0.38 wasm / 0.07 wasm-gc**; `d-ascii-4k` on `wasm-gc` is **0.27x**. Cause: our long-literal loop copies `u64` words or `splat`/`replace_lane` vectors into `FixedArray[Byte]` (synthesized byte-wise GC array stores on `wasm-gc`), whereas `gaato` uses one bulk `blit` (`memory.copy` on `wasm`, `array.copy`/`memcpy` block move on `wasm-gc`).

## References

- Upstream repository: <https://github.com/google/snappy> (v1.2.2, commit
  `6af9287fbdb913f0794d0148c6aa43b58e63c8e3`).
- Raw format specification: `format_description.txt` in upstream Snappy.
- Framing format (out of scope here): `framing_format.txt` in upstream Snappy.
- Comparison package: `gaato/snappy` v0.1.1 (`compress_raw`, `decompress_raw`,
  `raw_compress_bound`, Apache-2.0).
- Benchmark comparison and methodology guide: [BENCHMARK.md](BENCHMARK.md) and
  repository `AGENTS.md`.
