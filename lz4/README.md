# justjavac/lz4

Pure MoonBit raw **LZ4 block** compression and decompression with portable
`V128` SIMD kernels on `native` and `wasm`. This module implements the LZ4
Block Format only and interoperates with upstream `liblz4` and `gaato/lz4` raw
block APIs.

## Upstream and ported scope

- Upstream reference: official LZ4 (`https://github.com/lz4/lz4`), release
  **v1.10.0**, revision `ebb370ca83af193212df4dcbadcc5d87bc0de2f0`, BSD-2-Clause
  (`Copyright (c) 2011-2020, Yann Collet`).
- Upstream files adapted: `lib/lz4.c` (`LZ4_compress_generic_validated`,
  `LZ4_compress_fast` acceleration clamping, `LZ4_hash4`, `LZ4_count`,
  `LZ4_decompress_safe` bounds and end-of-block input margins, and overlap copy
  structure), `lib/lz4.h` (`LZ4_COMPRESSBOUND`, `LZ4_MAX_INPUT_SIZE`,
  `LZ4_DISTANCE_MAX`, hash log sizing), and `doc/lz4_Block_format.md`
  (normative token, extension length, offset, and end-of-block rules).
- Provenance and license texts: `NOTICE` and `LICENSE-BSD` (upstream BSD-2-Clause),
  plus `LICENSE` (MIT for original MoonBit contributions).
- In scope: stateless one-shot compression and decompression of **one raw LZ4
  block** over `BytesView` inputs, `acceleration` skip-search tuning, and an
  explicit `simd` kernel selector.
- Out of scope: LZ4 **frame** format (no magic number, FLG/BD header, block
  content-size prefix, XXH32 checksums, skippable frames, or legacy frames),
  linked or external dictionaries, streaming contexts, partial decompression
  (`LZ4_decompress_safe_partial`), in-place decompression, HC (high compression)
  search, and C wildcard buffer overruns. Callers who need framing or size
  metadata must transport uncompressed size and block lengths out of band.

## Installation and import

Add the module to your `moon.mod` with `moon add justjavac/lz4`, then import the
root package in `moon.pkg`:

```text
import {
  "justjavac/lz4",
}
```

The default package alias is `@lz4`. The module is pure MoonBit and imports only
`moonbitlang/core/simd` (experimental package enabled in this package's own
`moon.pkg`; downstream users do not need to enable experimental packages
themselves). It has zero third-party dependencies and no C, Rust, assembly, or
FFI code.

## Public API

| Function / type | Signature | Semantics |
| --- | --- | --- |
| `compress_bound` | `compress_bound(input_size : Int) -> Int` | Maximum worst-case compressed byte count `input_size + input_size / 255 + 16` for `0 <= input_size <= 0x7E000000` (`LZ4_MAX_INPUT_SIZE` = 2,113,929,216), and `0` for negative `input_size` or `input_size > 0x7E000000` (upstream `LZ4_COMPRESSBOUND` / `LZ4_compressBound` rule; never overflows `Int`). |
| `compress` | `compress(input : BytesView, acceleration~ : Int = 1, simd~ : Bool = true) -> Bytes` | Compresses `input` into one spec-valid raw LZ4 block. Non-raising. Clamps `acceleration` to `1..=65537`. Output is byte-identical for `simd=true` and `simd=false` on every backend. Never aliases `input`. |
| `decompress` | `decompress(input : BytesView, max_output~ : Int, expected_size~ : Int = -1, simd~ : Bool = true) -> Bytes raise Lz4Error` | Decodes one complete raw LZ4 block bounded by `max_output` (and `expected_size` when `>= 0`). Never reads outside `input`, never writes past its working buffer, never panics on malformed bytes, and raises only `Lz4Error`. |
| `Lz4Error` | `Truncated(offset~ : Int)`, `Malformed(offset~ : Int)`, `OutputOverflow(limit~ : Int)`, `LengthMismatch(expected~ : Int, actual~ : Int)` | `suberror` with derived `Eq` and `Debug`, plus `Show` and `to_string()`. Offsets are always view-relative byte indices into compressed `input`; `limit`, `expected`, and `actual` count uncompressed output bytes. |

## State, ownership, and aliasing

This package exposes no public struct or class types, so there is no mutable
compression/decompression object to copy (no `copy()` method is needed and there
are no `digest()`/`value()` state observers). Every call is stateless:

- Input `BytesView` values are read-only: `compress` and `decompress` never
  modify `input` or its backing `Bytes`. Both read only view-relative positions
  in `[0, input.length())` (honoring `input.start_offset()` internally), so
  partial subviews at unaligned offsets and views sharing a backing `Bytes`
  work identically to fresh `Bytes`.
- Returned `Bytes` are freshly created per call and never alias `input` or any
  other call's return value. When the exact decoded (or compressed) length
  equals the temporary working buffer length, the result wraps that private
  buffer directly without an extra copy; otherwise an exact-length copy is
  made so `result.length()` is always exact.
- `compress` output blocks are self-contained independent blocks: they never
  reference any dictionary or preceding block's history.

## Error and edge rules

### Compression edges

- `compress(b"", ...)` returns `b"\x00"` (one token byte `0x00` encoding a final
  literals-only sequence with 0 literals, explicitly permitted by the block
  spec). Upstream `LZ4_decompress_safe` and `gaato/lz4` `decompress_block` both
  decode `b"\x00"` to empty output.
- Inputs of length `1..=12` (`< MFLIMIT + 1` = 13) are encoded as one
  literal-only sequence (no match can satisfy the independent-block rule that
  a match start precede input end by at least 12 bytes).
- Whenever a match is emitted, `compress` guarantees:
  - the last sequence is literals-only and ends at exact uncompressed input end;
  - last literals count is `>= 5` (`LASTLITERALS`) whenever uncompressed input
    is `>= 5` bytes;
  - every match starts at least `12` uncompressed bytes before uncompressed end
    (`MFLIMIT`) and has length `>= 4` (`MINMATCH`);
  - the first sequence before the first match has at least one literal (first
    byte of an independent block is always a literal);
  - every match offset is in `1..=65535` and within already-produced output.
- `compress` always produces at most `compress_bound(n)` bytes.
- `acceleration < 1` behaves identically to `acceleration = 1`; values above
  `65537` behave identically to `65537` (matching upstream `LZ4_ACCELERATION_MAX`).
- Inputs longer than `0x7E000000` bytes abort with a diagnostic message (same
  `LZ4_MAX_INPUT_SIZE` ceiling as upstream and `gaato`).

### Decompression limit and capacity rules

Parameter checks run in this exact order **before** reading any `input` byte:

1. `max_output < 0` raises `OutputOverflow(limit=max_output)`.
2. `expected_size < -1` raises `OutputOverflow(limit=expected_size)`.
3. `expected_size >= 0` and `expected_size > max_output` raises
   `OutputOverflow(limit=max_output)`.
4. Otherwise the effective output limit and working buffer capacity `limit` is
   `expected_size` when `expected_size >= 0`, and `max_output` when
   `expected_size == -1`. One `FixedArray[Byte]` of size `limit` is allocated
   once per call (size `0` is valid when `limit == 0`).

### Exact `Lz4Error` mapping and offset definitions

All `offset` fields are **view-relative byte indices into the compressed
`input` `BytesView`** (`0` means the first byte of the view, never
`input.data()[0]`). `Offset` values never exceed `input.length()`.

| Variant | Raised when | Exact `offset` / `limit` / `expected` / `actual` meaning |
| --- | --- | --- |
| `Truncated(offset~)` | Empty compressed view; missing literal-length or match-length `0xFF` chain byte (last byte `255` at input end); literal run longer than remaining input bytes; input ending immediately after a completed match with no final literal-only sequence token | `offset` always equals `input.length()` — the view-relative byte position at which additional input was required |
| `Malformed(offset~)` — bad match offset | Match `offset == 0` or match `offset > produced` (produced output bytes after the sequence's literals) | `offset` is the view-relative index of the **first byte of the 2-byte little-endian offset field** |
| `Malformed(offset~)` — structural sequence margin | A sequence's literals leave `1..=7` input bytes after them without reaching end of input (fewer than the `2 + 1 + 5 = 8` bytes needed for a non-final sequence's offset + final token + `LASTLITERALS` bytes). Also covers trailing garbage after an intended literal-only last sequence when those trailing bytes form such a short incomplete tail | `offset` is `token_pos`, the view-relative index of that sequence's token byte |
| `OutputOverflow(limit~)` | A literal run or match run would produce bytes past effective capacity `limit` (including `expected_size` smaller than the block's decoded size) | `limit` is the effective capacity (`expected_size` if `expected_size >= 0`, else `max_output`); parameter-validation overflows use the rules above |
| `LengthMismatch(expected~, actual~)` | Block decoded cleanly to exact end of `input` with `actual` bytes inside the working capacity `expected_size`, and `actual != expected_size` | `expected` is `expected_size`; `actual` is the decoded byte count (`0 <= actual < expected_size` whenever raised, because capacity `expected_size` was never exceeded) |

Precedence notes:
- Input availability for literal length extension bytes and literal bytes is
  checked before output capacity (`Truncated` wins over `OutputOverflow` for the
  same literal field when input itself runs out). Output capacity for a
  completed literal run or match run is checked before copying it.
- Because non-final sequences require at least `8` input bytes after literals,
  a sequence with `1..=7` bytes left after literals fails with `Malformed`
  rather than reading a partial 2-byte offset. Truncated 2-byte offsets inside a
  non-final sequence cannot occur because `>= 8` bytes are guaranteed present
  before reading the offset.
- With `expected_size >= 0`, capacity is `expected_size` (not `max_output`).
  Therefore a block whose true decoded size exceeds `expected_size` raises
  `OutputOverflow(limit=expected_size)` (given `expected_size <= max_output`),
  while a block whose true decoded size is smaller than `expected_size` decodes
  cleanly and raises `LengthMismatch(expected=expected_size, actual=true_size)`.
  To probe unknown decoded size, pass `expected_size=-1` and a safe `max_output`.

### End-of-block decode strictness

Our decoder enforces full-block structural rules matching
`LZ4_decompress_safe` input margins plus strict offset validation:

- A block decodes successfully only when a literals-only sequence consumes
  `input` to its exact byte length `input.length()` (no trailing unread bytes
  and never ending on a match). An empty compressed view (`b""`) is rejected as
  `Truncated(offset=0)` (same rejection as `LZ4_decompress_safe`; `gaato` also
  rejects `b""`).
- Non-final sequences must leave at least `8` compressed bytes after their
  literals, guaranteeing room for offset, a subsequent final token, and 5 final
  literal bytes (upstream `iend - (2 + 1 + LASTLITERALS)` rule).
- Match offset must be nonzero and `<=` output bytes produced so far (no
  external dictionary, so matches may never read before output index 0).
- Like `gaato/lz4` `decompress_block` and `LZ4_decompress_safe` given a generous
  destination capacity, the decoder does not separately reject a final literal
  run of `< 5` bytes (such as a trailing `0x00` token) when capacity permits.
  Blocks produced by `compress`, upstream `LZ4_compress_fast`, and `gaato`
  `compress_block` always satisfy all normative `LASTLITERALS`/`MFLIMIT` rules.

### Backend `simd` dispatch matrix

Both `native`/`wasm` SIMD paths and scalar fallbacks are pure MoonBit and run on
Windows, Linux, and macOS with toolchain-supported targets.

| Backend target | `compress(..., simd=true)` | `compress(..., simd=false)` | `decompress(..., simd=true)` | `decompress(..., simd=false)` |
| --- | --- | --- | --- | --- |
| `native` (Windows/Linux/macOS) | Scalar hash-table match search + `V128` match-length compare + `V128` literal copy | Scalar match search, 8-byte XOR `ctz` match count, 4-byte word literal/match copy | `V128` literal copy and `V128` overlap-safe match copy | 4-byte word literal/match copy (`offset=1` word splat) |
| `wasm` (Wasm SIMD128) | Same split as `native`, compiled to Wasm SIMD128 `v128` ops | Scalar path (8-byte word count, 4-byte word copy) | `V128` copy paths | Scalar word/byte copy paths |
| `wasm-gc` | Scalar kernels (`simd` flag has no vector effect) | Scalar kernels | Scalar kernels | Scalar kernels |
| `js` | Scalar kernels (`simd` flag has no vector effect; 4-byte word count/copy to avoid `BigInt`) | Scalar kernels | Scalar kernels | Scalar kernels |

Cross-setting guarantees:
- `compress` output is **byte-identical** for `simd=true` vs `simd=false` on
  every backend (and across all four backends for the same input and clamped
  `acceleration`), because match probing, hash function/table size, skip steps,
  catch-up, and match selection never branch on `simd`, and both match-length
  counters compute exact common-byte counts.
- `decompress` produces identical `Bytes` on success and identical `Lz4Error`
  values on failure for `simd=true` and `simd=false`.

## Algorithm and SIMD kernel notes

- **Compressor (`compress.mbt`, adapted from `LZ4_compress_generic_validated`)**:
  single greedy pass over a hash table of 32-bit position indices (`FixedArray[Int]`).
  Small inputs (`< 65547` = `LZ4_64Klimit` bytes) use `hash4` (32-bit LE word
  times `2654435761U`, shifted right by `32 - hash_log`) with `hash_log` scaled
  from `8` (256 buckets) to `13` (8192 buckets, upstream `byU16` hash log) so tiny
  inputs do not pay to zero an 8K table. Larger inputs use `hash_log = 12`
  (4096 buckets, upstream `byU32` size) and enforce `current - candidate <= 65535`
  window distance (in small mode `ip <= 65534` guarantees offset `<= 65534`).
  Initial zero entries act as position `0`, which is pre-inserted and verified
  by 4-byte equality, and stored positions are always strictly earlier than
  `current`, so offsets are always `>= 1` by construction.
- **Skip search**: upstream `LZ4_skipTrigger = 6` progression with
  `search = acceleration << 6` (after clamping `acceleration` to `1..=65537`),
  `step = search >> 6`, `search += 1`, `forward_ip += step`, terminating probes
  at `mflimitPlusOne = n - 11`. Hash and word loads occur only after the
  `forward_ip <= mflimit_plus_one` guard, so all 4-byte reads stay at least 8
  bytes inside the input view.
- **Backward catch-up and next-position chain**: match starts extend backward
  toward the current literal anchor while preceding bytes match (never below
  `match = 0` or `ip = anchor`), capturing adjacent literal bytes. After a match,
  position `ip - 2` is hashed and `ip` is tested immediately for a zero-literal
  chained sequence (upstream `_next_match` fast path), otherwise probing resumes
  at `ip + 1`. Match length counting stops at `matchlimit = n - 5`, leaving at
  least 5 last literals.
- **Match-length SIMD (`count_match_simd`)**: on `native`/`wasm` with `simd=true`,
  compares 16 bytes per step using `@simd.i8x16_eq` and `@simd.i8x16_bitmask`,
  XORs with `0xFFFF` to get a differing-byte mask, and uses `.ctz()` on the
  nonzero mask for the first mismatch byte index. Tail handles `< 16` bytes with
  32-bit words and single bytes. Uses **no `i8x16_shuffle` or `i8x16_swizzle`**
  (which scalarize on non-SSSE3 native baseline), so all SIMD operations map to
  SSE2 on x86 (`pcmpeqb`, `pmovmskb`, `movdqu` loads, `movdqu` stores) and native
  SIMD128 instructions on `wasm`. Input literals and match sources are both read
  from the immutable uncompressed `input` view, so overlap never affects
  match-length counting.
- **Bounded literal and overlap-safe match copies**: every copy writes exactly
  `len` bytes (16-byte vectors only while `len - done >= 16`, then 4-byte
  little-endian word copies while `len - i >= 4` where overlap distance allows,
  then an exact `< 4` byte tail). Nothing is ever written past `dst_off + len`
  (no wild-copy slack is needed) and nothing is ever read past source bounds.
  Scalar paths use `UInt32`/`UInt64` little-endian reads/writes (no host-endian
  assumption and no `BigInt` on `js`), with byte loops only for `< 4` tails and
  `2 <= offset < 4` overlap.
  - Decompress literal copies use non-overlapping `V128` loads from the input
    view (`unsafe_extract_v128_aligned` adds `start_offset()` internally), `V128`
    stores to the working buffer, and 4-byte word tails when `simd=true`.
  - Decompress match copy for `offset == 1` uses `i8x16_splat` of the previous
    byte for 16-byte stores plus 4-byte splat and byte tails.
  - For `2 <= offset < 16`, naive 16-byte load/store would read bytes not yet
    written. Short matches (`len < 32`) run a direct overlap-safe word/byte copy
    with no integer division. Long matches (`len >= 32`) use `copy_match_simd`
    with `S = ceil(16/offset) * offset` seed bytes (`16 <= S < 32`, a multiple of
    `offset`) copied by an overlap-safe byte loop, then 16-byte `V128` chunks from
    `dst_off + done - S` to `dst_off + done` (fixed source distance `S >= 16`, so
    each load reads only already-written bytes of the exact periodic repetition)
    and an exact scalar tail. Length checks are `len - done >= 16` so no store
    ever crosses `dst_off + len`.
  - For `offset >= 16`, direct 16-byte `V128` loads at `src + done` never overlap
    the store at `dst_off + done`, with 4-byte word and byte tails.

## Performance expectations and weak-case caveats

Qualitative expectations (measured cross-platform numbers are published in
[BENCHMARK.md](BENCHMARK.md) and `BENCHMARK-DATA.json` from CI snapshots):

- Expected strengths:
  - `compress` reads `BytesView` directly without materializing a contiguous
    `FixedArray` copy of the input first; some comparison implementations copy
    every input byte into a private array before hashing.
  - `decompress` with exact `expected_size` (or tight `max_output`) allocates one
    exact-sized output buffer once and returns it with zero copy on full fit,
    avoiding repeated buffer doubling and intermediate copies on large RLE or
    highly compressible payloads.
  - On `native` and `wasm`, `simd=true` accelerates long-match counting
    (`repeat-1m` period patterns, zero runs), literal copies, and non-RLE match
    copies with 16-byte vectors and compare bitmasks.
- Honest weak cases:
  - Hash-table probing, hash bucket loads/stores, and greedy branch decisions
    in `compress` are sequential and scalar on all backends; hash probes do not
    vectorize. Consequently `compress` SIMD speedups come mainly from
    match-length counting and literal copying and are modest on small-match
    text and near zero on incompressible random data dominated by skip probing
    and literal byte handling.
  - `simd=true` provides no speedup over scalar on `wasm-gc` and `js` (it falls
    back to the same scalar kernels).
  - On short-match text with many small literal runs (`text-64k`, `offset-1`),
    this decoder deliberately never writes even one byte past each literal or
    match's logical end (`dst_off + len`). That strict exact-length policy keeps
    zero-copy return and tight capacity limits simple and overflow-proof, but it
    means short runs need explicit 4-byte word and byte tail steps instead of a
    single unconditional 16-byte copy. Comparison decoders such as `gaato` copy
    fixed 16-byte stripes into an internal slack-padded window and overwrite the
    tail later, which is faster on dense short-match text sequences while doing
    more speculative memory traffic. `own-scalar` and `own-simd` are therefore
    expected to trail on those short-match text decompression cases, while
    leading on RLE runs, long literals, periodic long matches, and tiny inputs.
  - Tiny inputs below 13 bytes still allocate a fresh exact output buffer (and
    inputs of 13..4095 bytes allocate and zero a 256..4096 bucket hash table per
    call); this module offers a stateless API with no reusable `Stream` state.

## Tests and verification

Run scoped checks from the repository root:

```text
moon check ./lz4 --target all --deny-warn
moon test ./lz4 --target all
moon test ./lz4 --target native --enable-coverage
```

Correctness coverage includes:
- Spec-derived literal-only blocks (`L = 0, 5, 14, 15, 269, 270, 280, 525`),
  exact `0xFF`/`0x00` extension chains, empty block `0x00`, RLE `offset = 1`,
  offsets `1, 2, 3, 4, 5, 7, 8, 15, 16, 17, 31, 255, 256, 4096, 65535`, match
  lengths across extension boundaries, and `2 <= offset < 16` period-stride
  boundaries.
- An **independent spec reference decoder** written directly from
  `lz4_Block_format.md` (byte-by-byte `Array` pushes, sharing no code with the
  implementation) plus an independent end-of-block rule validator, run against
  `compress` outputs across exhaustive lengths `0..=700` and large boundaries
  `1023, 1024, 4095, 4096, 8191, 8192, 65534, 65535, 65536, 65546, 65547, 70000`,
  multiple patterns, view byte offsets `0, 1, 3, 7, 15` inside sentinel-padded
  backing buffers, and accelerations `0, -50, 1, 2, 4, 16, 256, 65537, 100000`.
- Exact `Lz4Error` variant and field checks for all malformed categories,
  limit/expected-size precedence, and negative limits, plus `Lz4Error` `Eq` and
  `Show`/`to_string` tests.
- **50,000** random byte-array fuzz inputs and **4,000** mutated/truncated/extended
  valid compressed blocks through `decompress` with bounded `max_output`,
  asserting no panic, output-limit invariants, error-field invariants, and
  identical outcomes between `simd=true` and `simd=false`.
- Whitebox tests comparing `V128` kernels against scalar kernels and byte
  references across alignments and lengths.
- Cross-package differential tests in `benchmarks/lz4/benchmark_wbtest.mbt`
  (run on `native`, `wasm`, `wasm-gc`, and `js`) decoding every `compress`
  output with `gaato/lz4` `decompress_block`, decoding every `gaato`
  `compress_block` output with our `decompress`, and running 320+ randomized
  cross-decode cases across sizes `0..=5000`, boundary sizes, and random view
  offsets.

## Benchmark methodology

The development-only comparison harness lives in
`benchmarks/lz4/benchmark_wbtest.mbt` and compares three labels:
`own-scalar` (`simd=false`), `own-simd` (`simd=true`), and `gaato`
(`gaato/lz4@0.1.1`, pinned in `benchmarks/moon.mod`). Each of 14 fixed
`(workload, size, param)` shapes produces 3 cases for **42 cases per backend**,
named `"{workload}:{implementation}:{size}:{param}"`:

- `c-*` cases time one raw block compression with `acceleration=1` of a
  `BytesView` of length `<size>` starting at byte offset `<param>` (`0` or `1`)
  inside a prebuilt padded backing `Bytes`. `own` labels return `Bytes` kept via
  `bench.keep`; `gaato` calls `compress_block(view, acceleration=1)`.
- `d-*` cases time decompression of a block pre-compressed once outside timing
  with `compress(orig, acceleration=1, simd=false)`, placed in backing `Bytes`
  at byte offset `<param>` (`0` or `1`). `<size>` is the uncompressed payload
  length `orig.length()` (not compressed size). `own` labels call
  `decompress(comp_view, max_output=size, expected_size=size, simd=...)` and
  `gaato` calls `decompress_block(comp_view, max_output=size)`.
- Workload corpora are deterministic and built once outside timed closures:
  ASCII words (`ascii-4k`), English-like text (`text-64k`, `offset-1` text
  pattern), all zeros (`zero-64k`), xorshift32 PRNG bytes (`random-64k`),
  period-37 pattern (`repeat-1m`), and a 32-byte pattern (`short-32`). Matching
  `c-*` and `d-*` suffixes share identical uncompressed content.
- Before any timing (and in non-benchmark tests), `verify` checks for every case
  that `simd=true` and `simd=false` compressed bytes are equal, that both decode
  via our `decompress` and `gaato` `decompress_block` back to the original
  bytes, and that our `decompress` decodes `gaato`'s `compress_block` output back
  to the original bytes; `d-*` `verify` asserts all three decoded outputs equal
  `orig`.
- Timed runs use release mode with `--no-parallelize`, measure each backend
  sequentially, collect `bench.dump_summaries()` behind the
  `BENCHMARK_RESULTS ` stdout marker, and support `LZ4_BENCHMARK_REVERSE=1` to
  reverse case iteration order for drift control. Reported microseconds per
  call convert to nanoseconds by `* 1000` and throughput as
  `bytes * 1e6 / mean_us / 2^30` GiB/s using uncompressed `<size>` bytes. Only
  complete CI snapshots are published in [BENCHMARK.md](BENCHMARK.md) and
  `BENCHMARK-DATA.json`.


## Performance summary (CI snapshot)

Measured on GitHub Actions across three systems (`linux` x86-64, `macos` ARM64 Apple M1,
`windows` x86-64) and four backends (`native`, `wasm`, `wasm-gc`, `js`), 42 cases per
backend (504 measurements) on source commit
[`c2160bd`](https://github.com/justjavac/moonbit-simd/commit/c2160bd95a413e1f2b3a8b77ed53c73049a985bb)
from [CI run 51629175723](https://github.com/justjavac/moonbit-simd/actions/runs/51629175723)
(attempt 1, all three OS records from this one run). Full tables and all unrounded
statistics are in [BENCHMARK.md](BENCHMARK.md) and
[BENCHMARK-DATA.json](BENCHMARK-DATA.json). Ratios below are medians across the
three systems; ratios above 1 mean ours (or SIMD) is faster. Tables mark CV >= 5%
with `*` (~32-39% of cases on shared runners), so ~1x differences can be noise.

- **Strong:** RLE decompression `d-zero-64k` SIMD speedup over `own-scalar` is **3.11x native** (x86 3.1-3.7x, macOS ARM64 ~1.0x) and **3.42x `wasm`**, and beats `gaato` by **44.7x native / 37.4x `wasm` / 2.45x `wasm-gc` / 8.07x `js`** medians; long literal `d-random-64k` beats `gaato` by **2.20-3.55x** on native/`wasm` (1.90-2.44x on `wasm-gc`/`js`) with **3.34-3.77x** SIMD speedup on `wasm`/x86 native. Tiny `c-short-32` compress beats `gaato` by **2.3-16.6x** and `d-short-32` decompress by **11-20x**.
- **Weak / SIMD not helping:**
  - Short-match text decompress `d-text-64k` trails `gaato` on native (**0.69x**) and `js` (**0.75x**), and `d-offset-1` trails on native (**0.79x**) and `js` (**0.72x**)  -  we write exact lengths without wild-copy slack so short runs execute word/byte tails, while `gaato` uses 16-byte `copy16` wild stripes into slack-padded internal buffers.
  - Text compress `c-text-64k`/`c-offset-1` SIMD speedup is **0.85-0.90x** (SIMD slightly slower than scalar): hash probing/skip search is scalar and short matches make 16-byte compare-bitmask setup cost more than scalar XOR/`ctz`.
  - Incompressible `c-random-64k` compress on `wasm-gc` is **0.37x** of `gaato` (~2.7x slower) and our scalar alone trails on native/`wasm` (**0.72x**): pure probe workloads get no match SIMD benefit and `gaato` probes flat materialized storage.
  - `wasm-gc` and `js` run scalar code for both `simd` settings by design.

## License

This MoonBit module is licensed under **MIT** (see `LICENSE`). Algorithms and
format/compressor/decompressor logic adapted from upstream LZ4 v1.10.0 remain
subject to upstream's **BSD-2-Clause** license (`Copyright (c) 2011-2020, Yann
Collet`); the full upstream license text is included in `LICENSE-BSD` and
attribution details are in `NOTICE`.
