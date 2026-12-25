# justjavac/inflate

Pure MoonBit **raw RFC 1951 DEFLATE decompression** with bounded output and
`V128` match-copy kernels on `native` and `wasm`, adapted from C `zlib` **1.3.1**
(`inftrees.c`, `inffast.c`, raw block/header state from `inflate.c`).

The module decodes **raw DEFLATE streams only** (`zlib` `windowBits = -15` /
`wbits = -15` semantics): there is **no RFC 1950 zlib 2-byte header or Adler-32
trailer** and **no RFC 1952 gzip header, CRC32, or ISIZE trailer**. Use a wrapper
module or strip the container framing yourself before calling `inflate` when
working with `.zlib` or `.gz` containers.

## Upstream and ported scope

- Upstream reference: `madler/zlib` tag **`v1.3.1`**, commit
  **`51b7f2abdade71cd9bb0e7a373ef2610ec6f9daf`**
  (<https://github.com/madler/zlib/tree/v1.3.1>), zlib license
  (`Copyright (C) 1995-2022 Jean-loup Gailly and Mark Adler`, with
  `inflate 1.3.1 Copyright 1995-2024 Mark Adler` in `inflate.c`/`inftrees.c`).
- Upstream files adapted:
  - `inftrees.c` and `inftrees.h`: `inflate_table` canonical two-level Huffman
    decoding table builder (histogram counts, root bit clamping between `min`
    and `max` code length, Kraft-sum `left` over-subscription and incomplete
    code checks, `max == 0` two-entry invalid-marker table, counting-sort
    symbol order, backwards `huff` bit increment, replicated table fills,
    sub-table size lookahead, `ENOUGH_LENS = 852` / `ENOUGH_DISTS = 592` space
    bounds, incomplete tail marker fill), `lbase`/`lext`/`dbase`/`dext` tables,
    and `(op, bits, val)` entry semantics.
  - `inffast.c`: `dolen`/`dodist` table-driven entry dispatch order and bit
    accumulator model (literal `op == 0`, length/distance base `op & 16`,
    sub-table link `(op & 64) == 0` after literal/base checks, end-of-block
    `op & 32` (`op == 96`), invalid code `else`, `16 + extra` base op packing,
    extra-bit masking/consumption from LSB-first `hold`).
  - `inflate.c` (raw path only): `BFINAL`/`BTYPE` header bits, stored `BYTEBITS`
    alignment, `LEN`/`NLEN` little-endian 16-bit one's-complement validation and
    bulk payload copy (`zmemcpy` -> `FixedArray.blit_from_bytes`), dynamic
    `HLIT`/`HDIST`/`HCLEN` fields with zlib's `nlen > 286 || ndist > 30` limits,
    `order[19]` permutation, 3-bit code-length lengths, repeat symbols `16`
    (`3..6` previous lengths, invalid at length index 0), `17` (`3..10` zeros),
    and `18` (`11..138` zeros) with repeat overflow checks, `lens[256]` EOB
    presence check, and `fixedtables` RFC 1951 §3.2.6 code lengths with root
    bits `9` (literal/length) and `5` (distance).
- Upstream `inffixed.h` was used offline to verify our programmatically built
  fixed tables match entry for entry (under `makefixed()`'s op mapping for
  symbols 286/287). Fixed tables are built once at module initialization by the
  ported `inflate_table` from the RFC closed-form length ranges, so no 512-entry
  or 32-entry hand-transcribed literal table can contain transcription typos.
- Licenses and attribution: `LICENSE` (MIT for original MoonBit contributions),
  `LICENSE-ZLIB` (upstream zlib license, byte-identical to upstream `LICENSE`),
  and `NOTICE` (file-by-file provenance and explicit altered-source notes).
- Pure MoonBit: production code imports only `moonbitlang/core/simd` (and uses
  core `Bytes`/`FixedArray` builtins). No C, C++, Rust, assembly, FFI, or native
  stubs. Tests additionally cross-check against core `compress/flate` in a
  `for "test"` import only (never in production code).

## Installation and imports

Add the module to `moon.mod` with `moon add justjavac/inflate`, then import the
root package in `moon.pkg`:

```text
import {
  "justjavac/inflate",
}
```

The default package alias is `@inflate`. Production `moon.pkg` enables the
experimental `moonbitlang/core/simd` package internally for its own package;
downstream callers do not need to enable experimental packages themselves.

## Public API

Exact interface from `pkg.generated.mbti`:

```text
pub fn inflate(BytesView, max_output~ : Int32, expected_size? : Int32, simd? : Bool) -> Bytes raise InflateError
pub(all) suberror InflateError {
  OutputOverflow(limit~ : Int32)
  LengthMismatch(expected~ : Int32, actual~ : Int32)
  Truncated(offset~ : Int32)
  InvalidBlockType(offset~ : Int32)
  InvalidHuffman(offset~ : Int32)
  InvalidDistance(offset~ : Int32)
}
```

`InflateError` derives `Eq` and `Debug`, implements `Show`, and has
`pub extend InflateError with Show::{to_string}` so `err.to_string()` returns a
human-readable diagnostic string.

Source-level signature (`Int` and `Int32` are the same 32-bit type in MoonBit):

| Item | Signature | Description |
| --- | --- | --- |
| `inflate` | `inflate(data : BytesView, max_output~ : Int, expected_size~ : Int = -1, simd~ : Bool = true) -> Bytes raise InflateError` | Decodes one complete raw DEFLATE stream (`BFINAL=1` block) from `data` into fresh exact-length `Bytes` bounded by `max_output`, with optional exact uncompressed length `expected_size`. |
| `InflateError` | `OutputOverflow(limit~ : Int)`, `LengthMismatch(expected~ : Int, actual~ : Int)`, `Truncated(offset~ : Int)`, `InvalidBlockType(offset~ : Int)`, `InvalidHuffman(offset~ : Int)`, `InvalidDistance(offset~ : Int)` | `pub(all) suberror` with `Eq`, `Debug`, `Show`, and `.to_string()`. |

## Examples

Examples below are checked `mbt check` tests. Expected streams were produced and
verified by Python 3 C `zlib` 1.3.1 with `wbits=-15`.

```mbt check
///|
test "raw inflate hello world fixed and stored with unaligned view" {
  let fixed_hello = b"\xcb\x48\xcd\xc9\xc9\x57\x28\xcf\x2f\xca\x49\x01\x00"
  let stored_hello = b"\x01\x0b\x00\xf4\xff\x68\x65\x6c\x6c\x6f\x20\x77\x6f\x72\x6c\x64"
  assert_eq(try! @inflate.inflate(fixed_hello[:], max_output=32), b"hello world")
  assert_eq(
    try! @inflate.inflate(fixed_hello[:], max_output=11, expected_size=11, simd=false),
    b"hello world",
  )
  let padded = b"\xa5\xcb\x48\xcd\xc9\xc9\x57\x28\xcf\x2f\xca\x49\x01\x00\x5a"
  assert_eq(
    try! @inflate.inflate(padded[1:14], max_output=11, expected_size=11, simd=true),
    b"hello world",
  )
  assert_eq(try! @inflate.inflate(stored_hello[:], max_output=11), b"hello world")
  assert_eq(try! @inflate.inflate(b"\x03\x00"[:], max_output=0), b"")
}
```

```mbt check
///|
test "inflate exact error variants limits and offsets" {
  let fixed_hello = b"\xcb\x48\xcd\xc9\xc9\x57\x28\xcf\x2f\xca\x49\x01\x00"
  let e1 = try @inflate.inflate(fixed_hello[:], max_output=10) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(e1, Some(@inflate.OutputOverflow(limit=10)))
  let e2 = try @inflate.inflate(fixed_hello[:], max_output=32, expected_size=12) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(e2, Some(@inflate.LengthMismatch(expected=12, actual=11)))
  let e3 = try @inflate.inflate(b"\x07"[:], max_output=32) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(e3, Some(@inflate.InvalidBlockType(offset=0)))
  // Trailing whole bytes after the BFINAL block are ignored by this API.
  let with_tail = b"\xcb\x48\xcd\xc9\xc9\x57\x28\xcf\x2f\xca\x49\x01\x00\x99\x88"
  assert_eq(
    try! @inflate.inflate(with_tail[:], max_output=11, expected_size=11),
    b"hello world",
  )
}
```

## RFC 1951 coverage and semantics

- **Blocks**: `BTYPE=0` stored (byte alignment, `LEN`/`NLEN` check, bulk copy),
  `BTYPE=1` fixed Huffman, `BTYPE=2` dynamic Huffman, and `BTYPE=3` rejected with
  `InvalidBlockType`. Multi-block streams decode until a block with `BFINAL=1`
  finishes, including non-final empty stored blocks emitted by `Z_SYNC_FLUSH`.
- **Lengths and distances**: literal/length symbols `0..255` (literals), `256`
  (end-of-block), `257..285` (lengths `3..258`; symbol `285` is base `258` with
  `0` extra bits). Length symbols `286`/`287` (fixed table `op=203`/`77`) and
  distance symbols `30`/`31` (`dext` op `64`) are rejected. Distance codes
  `0..29` cover distances `1..32768` with `0..13` extra bits.
- **LZ77 window and history**: back-references can reach any byte already
  produced in the same stream, **across block boundaries** (the working output
  buffer holds all output from byte 0, so history never needs a separate ring
  buffer). Overlapping matches (`distance < length`) replicate correctly
  (`distance = 1` repeats a single byte).
- **No preset dictionary**: the API has no `dictionary` parameter and raw RFC
  1951 streams without a preset dictionary cannot reference bytes before the
  start of output. Every match checks `distance <= out_pos` (and `distance > 0`),
  raising `InvalidDistance` otherwise. In the benchmark `gaato/deflate` is also
  called without `dictionary`, so both decoders use identical history rules.
- **Dynamic Huffman limits and incomplete codes** (matching zlib `inftrees.c` and
  C `zlib` 1.3.1 behavior):
  - `HLIT` (`257..286`) is accepted for `HLIT <= 286`; `HLIT = 287` is rejected
    (`InvalidHuffman`) matching C `inflate.c` `state->nlen > 286`.
  - `HDIST` header field encodes `# codes - 1` (`0..31` raw, giving `1..32`
    nominal codes), but matching C `zlib` `inflate.c` (`state->ndist > 30`,
    without `PKZIP_BUG_WORKAROUND`), this module rejects `ndist > 30` (`HDIST`
    raw `30` or `31`, i.e. `31` or `32` nominal codes) with `InvalidHuffman`.
    Distance codes `30`/`31` are reserved and unused in valid streams, so every
    stream accepted by Python/C `zlib` 1.3.1 passes this check.
  - `HCLEN` is `4..19` code-length lengths of 3 bits each (`0..7`), in RFC order
    `[16,17,18,0,8,7,9,6,10,5,11,4,12,3,13,2,14,1,15]`.
  - Code-length (`CODES`) trees must be complete (`left == 0`, except `max == 0`
    which builds zlib's dummy `op=64` table and fails immediately when decoding
    code lengths). Literal/length (`LENS`) and distance (`DISTS`) trees allow
    incomplete codes **only** when `max == 1` (a single symbol of code length 1;
    `left > 0` permitted only for `max_len == 1`), and all-zero `DISTS` trees
    (`max == 0`) are allowed as long as no match symbol uses them (matching
    zlib's dummy-table behavior). `LENS` must have `lens[256] != 0` (EOB 256).

## `max_output` and `expected_size` semantics

`max_output` (required label) is a hard uncompressed byte cap. `expected_size`
(default `-1`) is an optional exact-length assertion and preallocation hint:

- Initial working `FixedArray[Byte]` capacity is `expected_size` when
  `expected_size >= 0` (one exact allocation, zero reallocation when the stream's
  uncompressed length equals `expected_size`), and otherwise a small geometric
  initial estimate (`clamp(2 * input_len, 64, 65536)` capped at `max_output`)
  computed without overflow. Reallocation grows geometrically and is always
  capped by `max_output`; it never jumps to `max_output` merely because the
  caller passed a huge limit.
- Every literal, stored block, and match copy checks `n <= max_output - out_pos`
  **before** writing or growing, using subtraction so `out_pos + n` can never
  overflow `Int32`. If violated it raises `OutputOverflow(limit=max_output)`
  before writing any byte of that item.
- When `expected_size >= 0` and the stream finishes cleanly without exceeding
  `max_output`, `out_pos` is compared with `expected_size`: any difference raises
  `LengthMismatch(expected=expected_size, actual=out_pos)`. Because buffer
  capacity can grow up to `max_output` beyond `expected_size`, `expected_size <
  out_pos <= max_output` cleanly reports `LengthMismatch` rather than
  `OutputOverflow`.
- `max_output = 0` (with `expected_size = -1` or `expected_size = 0`) succeeds on
  streams decoding to zero bytes (such as `b"\x03\x00"`) and raises
  `OutputOverflow(limit=0)` on any stream that emits at least one byte.

## Trailing bits and trailing bytes policy

Decoding stops immediately after the end-of-block code of the `BFINAL=1` block
(or after `LEN` bytes of a final stored block). Remaining bits in the last byte
are byte-alignment padding and ignored, and **any whole trailing bytes after the
final block are ignored** (concatenated second raw streams are also ignored after
the first stream's final block).

Comparator note: `gaato/deflate@0.4.1` root `decompress` rejects trailing whole
bytes with its `CodecError` `TrailingData` and clamps a negative `max_output` to
`0`. This module ignores trailing whole bytes (documented above), raises
`OutputOverflow` on negative `max_output`, and stops at the first final block.
Benchmark fixtures and cross-decoder checks always use clean exact raw streams
with **zero trailing whole bytes**, so both decoders accept and produce identical
`Bytes`.

## Error semantics and exact fields

All `offset` fields are **view-relative byte indices** relative to the start of
`data` (`0` is `data[0]` of the view, **not** `data.start_offset()` backing index).
All `limit`, `expected`, and `actual` fields count uncompressed bytes. Identical
`(data, max_output, expected_size, simd)` inputs produce identical `InflateError`
values for `simd=true` and `simd=false` on all four backends.

### Parameter validation precedence (before reading `data` or allocating `work`)

1. `max_output < 0` -> `OutputOverflow(limit=max_output)`.
2. `expected_size < -1` -> `OutputOverflow(limit=expected_size)`.
3. `expected_size > max_output` (implies `max_output >= 0` and `expected_size >= 1`
   here) -> `OutputOverflow(limit=max_output)`.

These run even on `b""` or `b"\x07"` inputs (limit errors beat `Truncated` and
`InvalidBlockType`).

### Stream errors and exact `offset` rules

| Variant | Raised when | `offset` value |
| --- | --- | --- |
| `Truncated` | Input bit/byte view ended before the `BFINAL=1` block completed (header bits, 14 dynamic size bits, 3-bit CL lengths, CL/litlen/dist code bits, extra bits, stored `LEN`/`NLEN` 4 bytes, or stored payload). | Always `data.length()` (view end where more input was required). |
| `InvalidBlockType` | Reserved `BTYPE=3` header. | `block_off`: view-relative byte index containing the block header's first bit (`0` for leading byte `0x07`). |
| `InvalidBlockType` | Stored `(LEN ^ NLEN) != 0xFFFF`. | View-relative byte index of the `LEN` low byte after byte alignment (`1` for leading `01 01 00 00 00 ...`). |
| `InvalidHuffman` | `nlen > 286` or `ndist > 30`, over-subscribed/incomplete trees per rules above, missing EOB `lens[256] == 0`, repeat `16` at `have == 0`, repeat overflowing `HLIT + HDIST`, invalid CL table entry (`op != 0`), invalid in-block `LENS` slot `op == 64` (unused tree hole). | `block_off` (offending block header start byte) for header/tree-build errors; symbol start byte (`sym_off`) for an invalid in-block `LENS` slot `op == 64`. |
| `InvalidDistance` | Reserved length symbols `286`/`287` (`lop` `203`/`77`), invalid distance table entry (`(dop & 16) == 0` after link resolution, covering distance symbols `30`/`31` and unused distance tree slots `op == 64`), or `distance <= 0` / `distance > out_pos`. | `sym_off` (literal/length symbol start byte) for `286`/`287`; `dist_off` (distance code start byte) for distance decode/back-reference errors. |

For stored blocks, checks after byte alignment run in this order: (a) 4 bytes of
`LEN`/`NLEN` present (`Truncated`), (b) complement valid (`InvalidBlockType`),
(c) `s_len <= max_output - out_pos` (`OutputOverflow` and capacity growth), (d)
`s_len` payload bytes present (`Truncated`), (e) block blit.

**Proper prefix property**: for any valid raw DEFLATE stream of uncompressed
length `U` and any `0 <= k < comp.length()`, calling `inflate(comp[0:k], max_output=m)`
with `m >= U` and default `expected_size` (`-1`) raises `Truncated(offset=k)`.
Every bit consumed on a prefix is a prefix of the valid stream's bits, tree
builds only run after all their bits are present, Huffman table replication
ensures zero-padded lookups with `entry_bits <= bits` match only real input bits,
and output never exceeds `U`. All `13,023` proper prefixes of `14` embedded
streams are asserted in CI to equal `Truncated(offset=k)` (and
Python C `zlib` rejects each prefix offline).

### Malformed-input safety (no traps or panics)

- Every input byte fetch from backing `inb` checks view-relative `ip < n` before
  `inb.unsafe_get(ib + ip)` with `ib = data.start_offset()`, `n = data.length()`.
  Since `ib + n <= inb.length()`, no byte outside `data`'s view is ever read.
- Bit accumulator `hold` is `UInt32` holding `bits` valid low bits with zeros
  above (`0 <= bits <= 31`). Refills run only while `bits < 24` (or smaller header
  thresholds) so `bits + 8 <= 31` and no `UInt32` shift ever reaches `32`. Using
  `UInt32` also avoids JavaScript 64-bit `BigInt` arithmetic in the hot loop.
- Fixed and dynamic root lookups use masks `lmask`/`dmask` bounded by table root
  sizes (`< 512` for LENS where `ltab.length()` is `512` fixed or `852` dynamic;
  `< 32` for fixed DISTS of length `32`, `< 64` for dynamic DISTS of length `592`).
  Sub-table offsets come exclusively from our own table builder (never raw
  input) and are still explicitly checked `0 <= sub_idx < table.length()` before
  `unsafe_get`. Builder writes and `lens`/`work` indices are guarded or
  arithmetically bounded so malformed inputs raise `InflateError` rather than
  `IndexOutOfBounds` or abort.
- Every symbol decoded in the inner loop consumes at least 1 bit of compressed
  input (`ebits >= 1` and `debits >= 1` for all table entries), and output growth
  is bounded by `max_output`, so no input can cause an infinite loop or
  unbounded memory growth beyond `max_output`.

## `simd` and backend dispatch matrix

`simd` controls **only LZ77 match copying** (and is a scalar fallback switch on
`wasm-gc`/`js`). Output bytes and error values are identical for `simd=false` and
`simd=true` on every backend.

| Operation / backend | `simd = false` | `simd = true` on `native` / `wasm` | `simd = true` on `wasm-gc` / `js` |
| --- | --- | --- | --- |
| Block header, stored header, dynamic header, Huffman table build | Scalar | Scalar | Scalar |
| Canonical Huffman decode (root/sub-table `UInt32` lookup) and literal byte output | Scalar table lookup + byte store | Scalar table lookup + byte store | Scalar table lookup + byte store |
| Bit-buffer refill (`UInt32` `hold`) | Scalar byte loads (up to `< 24` bits buffered) | Scalar byte loads | Scalar byte loads |
| Stored block payload (`BTYPE=0`) | Core block blit `work.blit_from_bytes` (intrinsic `%fixedarray.copy`) | Same core block blit | Same core block blit |
| Match `distance = 1` (RLE fill) | Scalar byte loop | `V128` `@simd.i8x16_splat` stores for each full 16-byte chunk (requires `len >= 16` for any vector store), byte loop for `< 16` tail | Scalar byte loop (`simd` fallback) |
| Match `distance >= 16` | Scalar 4-byte LE words (`distance >= 4`) + byte tail | `V128` `@simd.v128_load` + `@simd.v128_store` for each full non-overlapping 16-byte chunk (`len >= 16` chunks; `src + i + 16 <= dst_off + i`), scalar byte tail | Scalar word + byte loop (`simd` fallback) |
| Match `2 <= distance <= 15` | Overlap-safe scalar (`u32` words for `distance >= 4`, byte loop for `distance` 2..3) | Delegates to scalar `copy_match_scalar` | Delegates to scalar `copy_match_scalar` |

Exact `V128` execution condition summary: on `native`/`wasm` with `simd=true`, a
`V128` instruction executes **only** for full 16-byte chunks of a match with
`distance = 1` (`i8x16_splat`) or `distance >= 16` (`v128_load`/`v128_store`).
Matches of length `< 16` (minimum DEFLATE match is `3`) with `distance != 1` or
`distance >= 16` and small length still run the scalar tail path for their tail
bytes (e.g. `len = 12` executes zero `v128_store`s). DEFLATE emits one literal
per Huffman code, so there are no multi-byte literal-burst vector copies; stored
blocks use bulk `blit_from_bytes` for both `simd` settings.

File and target gating: `copy_simd.mbt` and `dispatch_simd.mbt` are compiled only
for `["native", "wasm"]` via `options(targets: ...)` in `moon.pkg`, and
`dispatch_scalar.mbt` only for `["wasm-gc", "js"]`. Whitebox tests calling private
`copy_match_simd` are gated with `#cfg(any(target="native", target="wasm"))`.

## SIMD memory, bounds, alignment, and native SSSE3 safety

- **No SSSE3 / `pshufb` dependency**: production code never calls
  `@simd.i8x16_shuffle` or `@simd.i8x16_swizzle` on any backend (not even gated to
  Wasm). Only SSE2-baseline `i8x16_splat`, `v128_load`, and `v128_store` are used,
  which lower to baseline SSE2 on x86_64 (and baseline NEON on ARM64 / SIMD128 on
  Wasm without CPU feature detection).
- **Exact writes (no wild-copy slack)**: match kernels write only full 16-byte
  stores with `i + 16 <= len` followed by byte-exact tail stores. Nothing at or
  beyond `dst_off + len` is ever written, so `work` can have exact capacity
  `expected_size` with zero trailing slack and later matches never read
  speculative unwritten slack bytes. Whitebox canary tests assert whole-buffer
  equality including `0xEE`/`0xA5` sentinel regions after every copy.
- **Overlap safety**: `distance = 1` splat stores read no memory and write the
  repeated byte. `distance >= 16` vector loads at `src + i` end at
  `src + i + 16 <= dst_off + i`, entirely inside already-initialized bytes
  `[0, dst_off + i)` and never overlapping the store `[dst_off + i, dst_off + i + 16)`.
  Short overlaps `2..15` use scalar byte/word loops that only read bytes `< dst_off + i`.
- **Unaligned input views and alignment UB**: all compressed input reads go
  through `inb.unsafe_get(ib + ip)` (byte loads via core `Bytes` intrinsic) after
  `ip < n` checks. No raw `unsafe_read_uint64_le` or unaligned C pointer casts are
  performed on `Bytes`, and no `%identity` cast of caller `Bytes` to mutable
  `FixedArray` is made. `v128_load`/`v128_store` operate only on our own
  `FixedArray[Byte]` `work` buffer at offsets proven within `work.length()`.
- **Ownership, aliasing, and state**: `inflate` is stateless and safe to call
  concurrently from multiple threads/coroutines on shared `data` (all working
  buffers and dynamic tables are per-call allocations; prebuilt fixed tables are
  initialized once and only read afterwards). `data` is never mutated. Each call
  returns freshly allocated exact-length `Bytes`: zero-copy
  `work.unsafe_reinterpret_as_bytes()` when `work.length() == out_pos` (`work` is
  private to that call and never touched again), otherwise `bytes[:out_pos].to_owned()`.
  Returned `Bytes` never alias `data` or another call's result.

## Limits

- Raw RFC 1951 DEFLATE only (no RFC 1950 zlib wrapper, no RFC 1952 gzip wrapper,
  no Adler-32 or CRC32 integrity verification — raw DEFLATE itself has no
  checksum, so bit-flipped inputs can occasionally decode to different bytes
  without raising an error; callers needing integrity must wrap with a
  checksummed container format).
- Maximum LZ77 distance `32768` (inherent to distance codes `0..29`), maximum
  match length `258` (inherent to length codes `257..285`), maximum Huffman code
  length `15`.
- No preset dictionary parameter; `distance` must not exceed bytes already
  produced by this stream.
- Whole-input one-shot API over `BytesView` (no incremental streaming `Reader`
  API); inputs are `Int32`-indexed (`<= 2^31 - 1` bytes), and uncompressed output
  is bounded by caller `max_output` (`Int`, maximum `0x7FFFFFFF`).

## Tests and benchmarking

### Correctness tests (executed on GitHub Actions CI, not claimed from local runs)

Per project policy and CI configuration, tests and benchmarks are run on GitHub
Actions CI across supported OSes and backends (`native`, `wasm`, `wasm-gc`, `js`);
no local test execution or unmeasured pass-rate/coverage numbers are claimed
here. Embedded suites cover:

- **Offline Python C `zlib` 1.3.1 oracle vectors**: `220` clean single-stream raw
  DEFLATE cases (`vec_valid_cases`) from `zlib.compressobj` across levels
  `0, 1, 2, 6, 9` and strategies `Z_DEFAULT_STRATEGY`, `Z_FILTERED`,
  `Z_HUFFMAN_ONLY`, `Z_RLE`, `Z_FIXED`, lengths `0` through `65536` (including
  short sweeps, tail lengths `250..266`, exact crafted `LEN=65535` stored block,
  window distances up to `32768`, and `Z_SYNC_FLUSH`/`Z_FULL_FLUSH` multi-block
  streams). Each vector is checked with `simd=false` and `simd=true` at view
  offsets `0, 1, 7`, `max_output = expected_size = raw_len`, `len` and 32-bit
  FNV-1a checksum (and exact uncompressed hex for `98` small cases), plus
  **full byte equality with core `moonbitlang/core/compress/flate`
  `inflate_exact`** as an independent second decoder.
- **4 crafted RFC-valid exotic streams** (`vec_exotic_valid_cases`), all verified
  offline with `zlib.decompress(raw, -15) == expected`: single-code length-1
  incomplete LENS + all-zero DISTS, single-code length-1 incomplete DISTS used in
  RLE matches, deep sub-table LENS (max code length 14 > root 9) and DISTS (max
  code length 13 > root 6) with extra bits, and exact maximum `distance = 32768`
  from a stored block into a following fixed block.
- **25 crafted malformed streams** (`vec_crafted_errors`) verified to raise
  `zlib.error` in Python C zlib and asserted in MoonBit with exact `InflateError`
  variant and `offset` fields (BTYPE=3 at offset 0 and mid-byte offset 1,
  LEN/NLEN mismatch, `HLIT=287`, `HDIST=31/32`, over-subscribed/incomplete
  `CODES`/`LENS`/`DISTS` trees, all-zero `CODES`, repeat `16` at 0, repeat `17`/`18`/`16`
  overflows (`16`, `17`, and `18` repeats), missing EOB 256, reserved length symbols `286`/`287`, reserved
  distance symbols `30`/`31`, distance too far back at `out_pos = 0` and
  `out_pos = 1`). Trailing zero padding on these malformed streams guarantees
  input exhaustion never preempts the structural error.
- **Exhaustive proper-prefix truncation**: all `13,023` proper byte prefixes of
  `14` diverse valid streams (each prefix verified to fail in Python `zlib`) are
  asserted to raise `Truncated(offset=k)` for both `simd` settings.
- **Limits, precedence, aliasing, canaries**: parameter validation precedence
  before reading input, `OutputOverflow(limit=...)` exact fields (including
  `max_output = raw_len - 1` across all non-empty valid vectors), `LengthMismatch`
  exact fields, `max_output=0`, trailing-byte ignore policy, view offsets
  `0,1,2,3,7,15,16,31` with prefix/suffix canary non-mutation, `Show`/`to_string`,
  `physical_equal` distinct output buffers.
- **Deterministic malformed fuzz**: `5,000` trials of random garbage (including
  forced dynamic headers), bit flips, and view shifts asserting zero traps/panics
  (tests completing to assertion checks proves no trap), `simd` outcome parity
  (`InfOk(Bytes)` or `InfErr(InflateError)` equality), and `max_output` bound on
  decoded outputs.
- **Whitebox tests** (`kernel_wbtest.mbt`): fixed tables vs upstream `inffixed.h`
  packed entries and op distributions, RFC table formula consistency, zlib
  incomplete/all-zero/over-subscribed builder rules, `400` random leaf-splitting
  complete canonical trees walking every symbol's code through root/sub-table
  entries (including verifying `lens` length accounting), exhaustive scalar and
  `#cfg` SIMD match-copy exact-write canary checks across distances and lengths,
  `ensure_out_capacity` growth/limit and `finish_output_bytes` checks.
- **Checked doc examples**: `api.mbt` `mbt check` blocks and `README.mbt.md`
  `mbt check` blocks run under CI doc tests.

### Benchmark adapter (`benchmarks/inflate`)

Three labels in exact forward order: `own-scalar` (`simd=false`), `own-simd`
(`simd=true`), and `gdeflate` (`gaato/deflate@0.4.1` root `decompress`, without
`dictionary`). Twelve `(workload, size, param)` triples yield 36 cases named
`<workload>:<label>:<size>:<param>`. Fixtures are offline Python C `zlib` raw
streams embedded as hex (`level=0` for `d-stored-4k`, `Z_FIXED` level 6 for
`d-fixed-4k`, level 6 for the rest over deterministic closed-form content
classes), with compressed input sliced at view byte offset `param` (`0` or `1`).
Timed calls are `inflate(view, max_output=size, expected_size=size, simd=...)`
(returning fresh `Bytes`) and `@gdef.decompress(view, max_output=size)` on the
same pre-sliced `BytesView` (no timed compression, no timed input materialization,
no timed `to_owned` setup). `size` is uncompressed output bytes, used for GiB/s
throughput on `GiB/s` cases (`d-small-64` and `d-small-256` are reported in ns).
Set `INFLATE_BENCHMARK_REVERSE=1` to iterate cases in reverse order without
changing case names. See `BENCHMARK.md` for CI snapshot results when published.

## References

- [RFC 1951: DEFLATE Compressed Data Format Specification](https://www.rfc-editor.org/rfc/rfc1951)
- [RFC 1950: ZLIB Compressed Data Format Specification](https://www.rfc-editor.org/rfc/rfc1950) (wrapper format explicitly *not* included)
- [zlib 1.3.1 source (`madler/zlib`, commit `51b7f2abdade71cd9bb0e7a373ef2610ec6f9daf`)](https://github.com/madler/zlib/tree/51b7f2abdade71cd9bb0e7a373ef2610ec6f9daf)
- [MoonBit `moonbitlang/core/simd` documentation](https://mooncakes.io/docs/moonbitlang/core/simd)

## Performance summary (CI snapshot)

All numbers below come from the GitHub Actions CI snapshot (four backends `native`, `wasm`, `wasm-gc`, `js` across Linux, macOS, and Windows; 36 cases per backend, `432` summaries per module). `SIMD/scalar` = `mean(own-scalar)/mean(own-simd)`; `best/ref` = `best-ours vs fastest comparison`. Ratios above 1 mean ours (or SIMD) is faster. Full 12-environment tables, unrounded statistics, and CV markers are in [`BENCHMARK.md`](BENCHMARK.md); complete JSON is in [`BENCHMARK-DATA.json`](BENCHMARK-DATA.json).

- **Huge SIMD win on RLE zeros only:** `distance == 1` V128 `i8x16_splat` copies give `SIMD/scalar` `16.7-17.3x` medians on native `d-zeros-*` (`~11-13x` on `wasm`) and `best/ref` vs `gdeflate` of `~18.9x` native / `~14.2x` `wasm`. Elsewhere `SIMD/scalar` is near `1.0` (V128 is match-copy-only, literals/Huffman decode shared scalar).
- **Clear wins vs `gdeflate` outside zeros:** stored `4 KiB` (`~13x` native / `~12x` `wasm` via `blit_from_bytes`), tiny `64/256 B` inputs (`~4-5x` from lower fixed decoder setup), incompressible random (`~3.6-3.8x` on native/`wasm`), and most `js` cases (`js` median `best/ref` `2.49`).
- **Weak vs `gdeflate` on literal-heavy compressed streams on `wasm`/`wasm-gc`:** `d-fixed-4k` `best/ref` is only `0.37` on `wasm` (`0.66` macOS native, `0.89` native median); `text` median is `0.64` on `wasm` and `0.83` on `wasm-gc`; `d-mixed-64k` is `0.41` on `wasm` and `0.75` on `wasm-gc`. Cause: shared scalar two-level Huffman lookup + 32-bit bit-buffer refill + per-byte literal stores costs more per symbol than `gdeflate`'s loop on Wasm, and `HuffWorkspace` setup adds overhead; our V128 match copy cannot help literal-dominated streams.

- Snapshot provenance: one GitHub Actions `workflow_dispatch` run [51836131605](https://github.com/justjavac/moonbit-simd/actions/runs/51836131605) (`run_attempt = 1`, `source_commit = f2970cb37d17bfd21c502bb296fb1c834c8c6fe6`, `working_tree_dirty = false`). All three OS records inside this module share that single `run_id`, commit, and attempt and cover all four backends (`native`, `wasm`, `wasm-gc`, `js`) with all 36 cases each (`3 x 4 x 36 = 432` summaries; core runner calibrated batching with `runs = 10` batch samples). Across the 10 new modules each module's snapshot comes from its own single-library dispatch, so `run_id` differs across modules while `source_commit` and toolchain are shared: CI pinned immutable toolchain `1.0.0-rc3+db98f2bb1-nightly` (`moon 0.1.20261223`), Node `v24.24.0` on all three OSes. Runner CPUs: Linux `AMD EPYC 9V74 80-Core Processor`, macOS `Apple M1 (Virtual)` (`arm64`), Windows `AMD EPYC 9V74 80-Core Processor`. Median sample CV (`std_dev_pct`) per backend is native `2.28%`, `wasm` `0.90%`, `wasm-gc` `3.81%`, `js` `4.02%`; `164/432` summaries have CV >= 5% (native `40/108`, `wasm` `34/108`, `wasm-gc` `46/108`, `js` `44/108`). Upstream and comparison package versions, licenses, and adapter descriptions are recorded in the header and JSON of this module's report.
