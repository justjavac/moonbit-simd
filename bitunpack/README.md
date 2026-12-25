# justjavac/bitunpack

LSB-first packed integer bit unpacking in pure MoonBit with portable `V128`
lanes, adapting the LSB-first word-extraction and period decomposition semantics
of Apache Arrow C++ `bpacking` (`apache-arrow-27.0.0`).

- Pure MoonBit on `moonbitlang/core/simd` and core intrinsics only: no C/C++/Rust
  files, assembly, FFI, native stubs, or third-party dependencies in `moon.mod`.
- Bit format: contiguous LSB-first unsigned bit fields with **no group-of-8 or
  word padding** (Parquet bit-packed run value-stream convention; also matches
  `superbigcup325/colenc/primitives` `bit_unpack` for `bit_width` in `0..=32`).
- Supported `bit_width` range: `0..=32` (`0` returns `count` zeros). Values are
  non-negative `Int64` integers in `0 ..= 2^bit_width - 1` (`bit_width = 32`
  yields up to `4294967295L`, never sign-extended).
- Backends: `native`, `wasm`, `wasm-gc`, and `js` on Windows, Linux, and macOS.

## Bit layout and worked example

The packed stream is a contiguous sequence of `count` bit fields of
`bit_width` bits. Bit `0` of the stream is the **least significant bit of byte 0**
(at `data.start_offset()`), bit `7` is the most significant bit of byte 0, and
bit `8` is the least significant bit of byte 1. Value `j` starts at stream bit
position `j * bit_width` and its least significant bit comes first; subsequent
values follow immediately with no alignment gaps.

```text
Stream bit position:   0    1    2    3    4    5    6    7    8    9 ...
                       |<-- value 0 --->| |<-- value 1 ... (width w each)
Bit in byte:           0    1    2    3    4    5    6    7    0    1 ...
Byte index:            |<----- byte 0 ----->| |<----- byte 1 ...
```

Worked example (`bit_width = 3`, values `[5, 3, 7, 1, 0, 6]`):

```text
Value decimal:          5         3         7         1         0         6
Value binary (MSB->LSB):101       011       111       001       000       110
Bits emitted (LSB first):1 0 1    1 1 0     1 1 1     1 0 0     0 0 0     0 1 1

Stream bit positions:   0 1 2  3 4 5  6 7  8 9 10 11 12 13 14 15 16 17
Byte 0 (pos 0..7):      bits LSB->MSB = 1,0,1, 1,1,0, 1,1  -> 0xDD (11011101)
Byte 1 (pos 8..15):     bits LSB->MSB = 1, 1,0,0, 0,0,0, 0 -> 0x03 (00000011)
Byte 2 (pos 16..23):    bits LSB->MSB = 1,1, 0,0,0,0,0,0   -> 0x03 (00000011,
                                                         6 high pad bits)
```

Packed bytes are `DD 03 03` (3 bytes = `ceil(6 * 3 / 8)` = 3). When the final
byte is only partially used, `unpack` reads that whole byte and masks off all
bits above `bit_width - 1` of the last value (so nonzero garbage in unused high
bits of the last byte never leaks into output values). Bytes past `need =
ceil(count * bit_width / 8)` inside `data` are ignored and never read.

The required packed byte count is `need = (count * bit_width + 7) / 8` (all
benchmark shapes have `count * bit_width` divisible by 8, so `need =
(count * bit_width) / 8`).

## Upstream, provenance, and licenses

Project metadata declares `license = "MIT"` in `moon.mod` and the original
MoonBit implementation in this module is MIT-licensed (`LICENSE`, Copyright
(c) 2026 justjavac). Upstream algorithm and LSB-first layout reference material
comes from Apache Arrow C++ `bpacking`, which is licensed under the Apache
License, Version 2.0. The full Apache-2.0 license text is therefore included
alongside `LICENSE` in `LICENSE-APACHE`, attribution and derivation details are
recorded in `NOTICE`, and the MIT project license is paired with retention of
the upstream Apache-2.0 license and attribution notices for upstream-derived
algorithm/layout portions (Apache-2.0 section 4 notice conditions).

Upstream reference:

- Repository: <https://github.com/apache/arrow>
- Tag / version: `apache-arrow-27.0.0` (`27.0.0`)
- Commit: `c346f5f6a51cc6bf7b902d7d4dfd74050ab0e6ae`
- Directory: `cpp/src/arrow/util`
- Consulted files: `bpacking_internal.h`, `bpacking_scalar_codegen.py`,
  `bpacking_scalar_internal.h`, `bpacking_scalar.cc`,
  `bpacking_simd_kernel_internal.h`, `bpacking_simd_128.cc`, `bpacking.cc`,
  `bpacking_dispatch_internal.h`, `bpacking_simd_internal.h`.

In `bpacking_scalar_codegen.py`, `LoadInt` loads little-endian words and
`print_unpack_k` extracts output element `j` at bit offset `j * bit` via
`firstword = j*bit // out_bit_width`, `firstshift = (j*bit) % out_bit_width`
plus `secondword` when a value straddles a word, masked by `(1 << bit) - 1`.
This confirms value `j` is at stream bit offset `j * bit_width` in LSB-first
order. Offline Python checks verified this Arrow formula against a bit-by-bit
oracle and `colenc`'s `bit_unpack`/`bit_pack` logic for all widths `1..=32` and
non-multiple-of-8 counts.

Arrow's `bpacking_scalar_codegen.py` header states it was modified from
[`lemire/FrameOfReference` `scripts/turbopacking64.py`](https://github.com/lemire/FrameOfReference/blob/146948b6058a976bc7767262ad3a2ce201486b93/scripts/turbopacking64.py)
at revision `146948b6058a976bc7767262ad3a2ce201486b93`; this provenance is also
recorded in `NOTICE`.

No C++ code or xsimd/SSSE3/AVX-512 instructions are copied. Production code is
pure MoonBit. `superbigcup325/colenc/primitives` `0.2.0` (`colenc`) is a
development-only benchmark comparator and cross-check target, never imported by
production code.

## Installation and imports

```sh
moon add justjavac/bitunpack
```

In your package `moon.pkg`:

```text
import {
  "justjavac/bitunpack",
}
```

The package alias is `@bitunpack`. Production `moon.mod` has zero external
module imports. `moonbitlang/core/simd` is imported by the module itself with
`allow-experimental-packages` configured in `bitunpack/moon.pkg`, so consumers
do not need to configure experimental packages themselves.

## Public API

`Int` and `Int32` are aliases on the current toolchain (`moon info` prints
`Int32`). Exact signatures from `pkg.generated.mbti`:

```text
pub fn unpack(BytesView, Int32, Int32, max_values? : Int32, simd? : Bool) -> Array[Int64] raise BitUnpackError
pub(all) suberror BitUnpackError
pub fn BitUnpackError::to_string(Self) -> String
pub impl Show for BitUnpackError
```

Source-level signature:

```moonbit
pub fn unpack(
  data : BytesView,
  bit_width : Int,
  count : Int,
  max_values~ : Int = 16777216,
  simd~ : Bool = true,
) -> Array[Int64] raise BitUnpackError
```

| Parameter | Meaning |
| --- | --- |
| `data` | Borrowed packed input view. Read strictly inside `[data.start_offset(), data.start_offset() + need)`; never mutated or retained. Trailing bytes past `need` are ignored. |
| `bit_width` | Bits per packed value in `0..=32`. Outside this range raises `InvalidBitWidth(width~)` (including `33..=64`). |
| `count` | Number of values to unpack (`>= 0`). Negative raises `InvalidCount(count~)`. |
| `max_values` | Maximum permitted `count`; default `16777216` (`colenc` `DEFAULT_MAX_VALUES`). If `count > max_values`, raises `TooManyValues` before any allocation. A negative `max_values` with non-negative `count` also raises `TooManyValues`. |
| `simd` | `false` always uses the scalar kernel. `true` uses V128 on selected widths/sizes on `native` and `wasm` (see dispatch matrix below). |

`BitUnpackError` derives `Eq` and `Debug`, implements `Show`, and has
`to_string()` promoted via `pub extend BitUnpackError with Show::{to_string}`:

| Variant (all fields labeled) | Condition | Fields |
| --- | --- | --- |
| `InvalidBitWidth(width~ : Int32)` | `bit_width < 0 \|\| bit_width > 32` | `width` is rejected `bit_width` |
| `InvalidCount(count~ : Int32)` | `count < 0` | `count` is rejected `count` |
| `TooManyValues(count~ : Int32, max_values~ : Int32)` | `count > max_values` (after `bit_width` and `count` checks) | requested `count` and effective `max_values` |
| `Truncated(needed~ : Int32, available~ : Int32)` | `need64 > data.length()` (after the three checks above) | required bytes `needed`, view byte count `available` |

## Examples

```moonbit
test "width 12 LSB-first unpack at offset and scalar parity" {
  let backing = b"\x00\xBC\x3A\x12\xFF\x0F\x00\xFF"
  let view = backing[1:7]
  let want = [2748L, 291L, 4095L, 0L]
  assert_eq(try! @bitunpack.unpack(view, 12, 4), want)
  assert_eq(try! @bitunpack.unpack(view, 12, 4, simd=false), want)
  assert_eq(view.start_offset(), 1)
}
```

```moonbit
test "width 32 unsigned max and width zero edge cases" {
  let packed = b"\x00\x00\x00\x00\xFF\xFF\xFF\xFF\x00\x00\x00\x80"
  assert_eq(
    try! @bitunpack.unpack(packed, 32, 3, simd=true),
    [0L, 4294967295L, 2147483648L],
  )
  assert_eq(try! @bitunpack.unpack(b"", 0, 3), [0L, 0L, 0L])
}
```

## Ownership, state, and aliasing

- The API is a pure, one-shot borrowed-input decode with no mutable global or
  type-level state (`BitUnpackError` is an immutable error value). Calls are
  reentrant and safe to run concurrently on distinct inputs.
- `data` is borrowed `BytesView`: never mutated, never retained after return,
  and safe to share or reuse immediately after the call. Subviews at arbitrary
  `start_offset()` (including unaligned offsets `1`, `2`, `3`, `7`, `15`, `16`,
  `31`) are fully supported; no input alignment is required.
- Every call returns a **fresh, independent** `Array[Int64]` of length `count`.
  Two calls never return the same backing array (`!physical_equal(a, b)` for
  non-empty outputs), and outputs never alias `data`.
- Allocation happens once per successful call (`Array::make` for `bit_width == 0`
  or `count == 0`, `Array::unsafe_make_uninit(count)` otherwise). There are zero
  heap allocations inside the unpack loops (no tuple-returning helpers, scratch
  vectors are local `V128` values). On validation error, zero output array bytes
  are allocated.

## Error precedence, edge cases, and limits

Validation runs in this exact order before any allocation or input byte read:

1. `InvalidBitWidth(width=bit_width)` if `bit_width < 0 || bit_width > 32`.
2. `InvalidCount(count=count)` if `count < 0`.
3. `TooManyValues(count=count, max_values=max_values)` if `count > max_values`.
4. `Truncated(needed=needed32, available=data.length())` if
   `need64 = (bit_width * count + 7) / 8` (computed in `Int64`) exceeds
   `data.length()`. On normal inputs within `max_values`, `need64` fits `Int32`
   (`16777216 * 32 / 8 = 67108864`); if a caller passes a huge explicit
   `max_values` so `need64 > 2147483647`, the reported `needed` saturates at
   `2147483647` (`colenc` saturates identically).
5. Only after all checks pass does allocation and decoding occur. `simd=true`
   and `simd=false` raise identical errors on all backends.

Edge cases and limits:

- `bit_width == 0`: `need` is `0`, so any `data` (including empty `b""`) passes
  the length check and returns `Array::make(count, 0L)` (all zeros, fresh array).
  `count` and `max_values` are still validated first (`count > max_values` still
  raises `TooManyValues` at width `0`).
- `count == 0`: `need` is `0`, so even empty `data` passes the length check and
  returns a fresh empty `Array[Int64]` for any valid `bit_width`.
- Widths `33..=64`: `colenc` `bit_unpack` accepts `0..=64`, whereas this module
  deliberately limits `bit_width` to `0..=32` (uint32 lane domain and benchmark
  scope). Widths above `32` raise `InvalidBitWidth` here.
- `Truncated` field shape differs from `colenc`: ours has two labeled byte-count
  fields `(needed~, available~)`; `colenc` `PrimitivesError::Truncated` has three
  positional fields `(offset, needed, available)` with `offset = 0`. For shared
  conditions the `needed` and `available` values and check precedence match.
- Maximum default-decodable input size is bounded by `max_values`: at
  `bit_width = 32` and `count = 16777216`, input is `67108864` bytes and output
  is `16777216` `Int64` elements (128 MiB).
- Only `0..=32`-bit non-negative `Int64` outputs are produced; signed unpacking,
  zigzag decoding, delta decoding, bit-packing (`pack`), and 64-bit widths are
  intentionally outside this module's public API.

## `simd` and backend dispatch matrix

On `native` and `wasm`, `V128` code lives in `simd.mbt`, target-gated to
`["native", "wasm"]` in `moon.pkg`. Scalar fallback lives in
`scalar_fallback.mbt`, target-gated to `["wasm-gc", "js"]`. Shared scalar and
bounded extraction helpers live in `scalar.mbt` on all backends.

The V128 cycle-slot kernel handles the **28 widths**
`{1,2,3,4,5,6,7,9,10,11,12,13,14,15,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31}`
(all widths `1..=32` except `8`, `16`, `32`), when `count >= MIN_SIMD_COUNT` where
`MIN_SIMD_COUNT = 64`. Exact dispatch after validation (`count >= 1` unless
noted):

| Backend | `bit_width` | `simd` | `count` condition | Executed kernel |
| --- | --- | --- | --- | --- |
| All (`native`, `wasm`, `wasm-gc`, `js`) | `0` | `true` or `false` | any (`0 <= count <= max_values`) | `Array::make(count, 0L)` zero fill; zero bytes read |
| All | `1..=32` | `true` or `false` | `count == 0` | Fresh empty `Array[Int64]` |
| `native`, `wasm` | `8`, `16`, `32` | `true` or `false` | `count >= 1` | Specialized scalar fixed-stride loops (`u8` byte load, `unsafe_read_uint16_le`, `unsafe_read_uint32_le`); **no V128 ops** for these widths |
| `native`, `wasm` | The 28 V128 widths | `false` | `count >= 1` | Scalar byte-aligned `u64` window loop + bounded 5-byte tail |
| `native`, `wasm` | The 28 V128 widths | `true` | `1 <= count < 64` | Scalar byte-aligned `u64` window loop + bounded tail (short-input scalar threshold) |
| `native`, `wasm` | The 28 V128 widths | `true` | `count >= 64` | **V128 `i64x2` cycle-slot kernel** on bulk 4-block groups + bounded scalar block/tail cleanup |
| `wasm-gc`, `js` | Any (`0..=32`) | `true` or `false` | `count >= 1` | Scalar kernel (`simd=true` always falls back to scalar; `scalar.mbt` paths) |

Even inside the V128 path, leftover full blocks that do not form a complete
4-block group (and whose windows would not fit inside `need` bytes) and the last
`count % cycle` values run bounded scalar extraction. Thus `own-simd` in
benchmarks runs V128 bulk extraction plus scalar tails on `native` and `wasm`,
byte-aligned stride loops on widths `8` and `32`, and scalar on `wasm-gc`/`js`.

## SIMD kernel design and safety

### Cycle-slot `i64x2` uniform-shift kernel

Portable `V128` has `i64x2_shr_u(v, shift)` (uniform shift across both 64-bit
lanes) but no per-lane variable shift instruction in `core/simd`, and native
baseline SSE2 has no SSSE3 `pshufb` or SSE4.1 variable shifts. To vectorize
general widths without per-lane variable shifts:

1. Choose `cycle = 8 / gcd(bit_width, 8)` from `bit_width & 7`
   (`1, 2, 4, 8` respectively). Then `stride = (cycle * bit_width) / 8` is an
   exact integer number of bytes per block of `cycle` values (`cycle * bit_width`
   is a multiple of 8 bits).
2. Within block `b` (view-relative byte base `b * stride`), slot
   `s` (`0 <= s < cycle`) has value index `j = b * cycle + s` and bit position
   `s * bit_width` relative to the block. Set `byte_s = (s * bit_width) >> 3` and
   `shift_s = (s * bit_width) & 7` (`0..7`). Both `byte_s` and `shift_s` are
   **independent of block `b`**, so all four blocks in a lane group share one
   scalar shift amount.
3. Reading a little-endian `u64` window at byte `b * stride + byte_s` and
   shifting right by `shift_s` then masking by `(1 << bit_width) - 1` extracts
   value `j` because `shift_s + bit_width <= 7 + 32 = 39 <= 64` — the value never
   straddles its `u64` window.
4. Each vector step processes 4 consecutive blocks `b, b+1, b+2, b+3` for fixed
   `s` as two `i64x2` vectors (`i64x2_const` of two `u64` windows each),
   `i64x2_shr_u` by uniform `shift_s`, `v128_and_` with `i64x2_splat(mask)`, and
   four `i64x2_extract_lane` results stored at `out` stride `cycle`.

Example `(cycle, stride)` periods:

| `bit_width` | `cycle` (values/block) | `stride` (bytes/block) |
| --- | --- | --- |
| 1 | 8 | 1 |
| 2 | 4 | 1 |
| 3 | 8 | 3 |
| 4 | 2 | 1 |
| 10 | 4 | 5 |
| 12 | 2 | 3 |
| 13 | 8 | 13 |
| 17 | 8 | 17 |
| 21 | 8 | 21 |
| 24 | 1 | 3 |
| 31 | 8 | 31 |

`cycle <= 8`, so strided `out` stores span at most `32 * 8 = 256` bytes per
4-block group (fits in L1 cache while iterating adjacent slots).

### Native baseline and SSSE3 avoidance

- Uses **only** `i64x2_splat`, `i64x2_const`, `i64x2_shr_u`, `v128_and_`, and
  `i64x2_extract_lane` — all SSE2-baseline on native x86 and native Wasm SIMD
  instructions on `wasm`. Never assumes SSSE3, SSE4.1, AVX2, AVX-512, or BMI2.
- Never calls `@simd.i8x16_shuffle` or `@simd.i8x16_swizzle` on any backend
  (avoiding MoonBit's slow scalar byte-shuffle fallback on native builds without
  SSSE3 and avoiding `pshufb` CPU assumptions).

### Bounds, alignment, and memory safety

- `u64` windows are read via two `unsafe_read_uint32_le` loads at offsets `off`
  and `off + 4` (`Bytes::unsafe_read_uint32_le` has no alignment requirement and
  avoids C `uint64_t*` misaligned-pointer UB on native targets).
- Vector group loop limit `b_vec_end` is precomputed per slot so that for every
  vector iteration `b` (`0 <= b < b_vec_end`, multiple of 4) the last window byte
  index satisfies `(b + 3)*stride + byte_s + 8 <= need`. Therefore **every byte
  read by every V128-path `u64` window lies strictly inside
  `[0, need)`** (view-relative) — never into view slack bytes past `need` and
  never past `view` end into trailing canaries or past the backing allocation.
- Vector store indices satisfy `(b + 3)*cycle + s < count` by the `num_blocks - 4`
  cap in `b_vec_end`, and all loop indices are derived from the pre-validated
  `need` (no `Int32` multiplication overflow on large views).
- Scalar general loop reads `u64` windows only when `need - pos >= 8` (using
  subtraction to avoid `pos + 8` overflow) and otherwise calls bounded
  `extract_bounded`, which reads at most 5 bytes with view-relative indices in
  `[start_byte, min(start_byte + 5, need))`. Byte-aligned widths `8`, `16`, `32`
  read exact-width strides whose last byte is `< need`. All paths therefore
  work on exact-length views at the very end of a `Bytes` backing with zero
  trailing slack bytes.

## Tests and CI benchmarking

Correctness tests and benchmark runs execute on GitHub Actions CI across
Windows, Linux, and macOS and across `native`, `wasm`, `wasm-gc`, and `js`
(release benchmarks run sequentially with `--no-parallelize` via the repository
benchmark collector).

Test coverage in this package:

- 656 Python-generated KAT tuples in `vectors_test.mbt`: every width `0..=32` at
  16 boundary counts (`0,1,2,3,4,7,8,15,16,17,31,32,33,63,64,65`) plus 128 extreme
  pattern vectors (all-zero, all-max, alternating, high-bit) at `count = 67`.
  Expected values come from an independent Python bit-by-bit LSB-first oracle
  (cross-checked against a linear byte accumulator, a big-int packer, an Arrow
  scalar-codegen formula model, and a `colenc` `bit_pack`/`bit_unpack` model).
  Each KAT runs at 8 unaligned offsets `0,1,2,3,7,15,16,31` on slack-padded and
  exact-end backings for both `simd` modes.
- `api_test.mbt`: exact error variants and labeled fields, precedence order,
  `Truncated` exact byte fields, default `max_values = 16777216` verified without
  allocating 128 MiB, width `0` semantics, width `32` unsigned maxima, input
  non-mutation, non-aliasing outputs, `Show`/`to_string`, and large PRNG sweeps
  against an independent accumulator-refill reference.
- `bitunpack_wbtest.mbt` and `simd_wbtest.mbt` (whitebox): private `read_u64_le`,
  `extract_bounded`, scalar kernel, `slot_cycle`/`gcd` properties, and direct
  `unpack_slot_simd` checks on sentinel-filled output arrays across every width
  `1..=32` on `native` and `wasm` with exact-end backing views.
- `benchmarks/bitunpack/crosscheck_wbtest.mbt` (CI differential checks):
  `@colp.bit_pack` (`@buffer.Buffer`) to our `unpack` roundtrips, random packed
  streams with dirty high tail bits, large `count` values up to `262145`, error
  signature and precedence parity with `@colp.bit_unpack` on shared conditions,
  and explicit confirmation that widths `33..=64` succeed in `colenc` but raise
  `InvalidBitWidth` here.

Benchmark adapter (`benchmarks/bitunpack/`):

- Exact 12 `(count, bit_width)` shapes: `(64,12)`, `(64,31)`, `(4096,1)`,
  `(4096,8)`, `(16384,12)`, `(16384,17)`, `(16384,24)`, `(16384,32)`,
  `(65536,10)`, `(65536,21)`, `(262144,13)`, `(262144,32)`; labels
  `["own-scalar", "own-simd", "colenc"]` giving 36 cases named
  `unpack:<label>:<count>:<bit_width>`.
- Packed fixtures are generated from a closed-form `UInt32` avalanche formula
  and packed LSB-first **outside timing** into exact-length `Bytes` viewed at
  `view` offset `0`. Each timed callback only calls its public unpack function
  (`max_values=16777216` passed to all three labels) and keeps the fresh result
  array via a dedicated `@bench.T` keep sink.
- `verify()` runs outside timing (in both the inventory test and before each
  `bench.bench`) and asserts exact array equality across all three labels, every
  element against the closed-form values, and `SHA-256` of the canonical 8-byte
  little-endian output values against precomputed Python `hashlib.sha256` hex.
- Set `BITUNPACK_BENCHMARK_REVERSE=1` to iterate cases in reverse order (case
  names unchanged).
- Units and throughput basis: the two `count = 64` shapes report `ns` per call;
  the other 10 shapes report `GiB/s` computed from **packed input bytes**
  `(count * bit_width) / 8` (not the `count * 8` output bytes). Measured CI
  results and methodology notes belong in `BENCHMARK.md`.

## References

- Apache Arrow `bpacking` source (tag `apache-arrow-27.0.0`): <https://github.com/apache/arrow/tree/c346f5f6a51cc6bf7b902d7d4dfd74050ab0e6ae/cpp/src/arrow/util>
- `bpacking_scalar_codegen.py`: <https://github.com/apache/arrow/blob/c346f5f6a51cc6bf7b902d7d4dfd74050ab0e6ae/cpp/src/arrow/util/bpacking_scalar_codegen.py>
- `lemire/FrameOfReference` `turbopacking64.py` provenance: <https://github.com/lemire/FrameOfReference/blob/146948b6058a976bc7767262ad3a2ce201486b93/scripts/turbopacking64.py>
- `colenc` package (comparator `superbigcup325/colenc/primitives` `0.2.0`): <https://mooncakes.io/docs/superbigcup325/colenc>
- MoonBit SIMD API: <https://mooncakes.io/docs/moonbitlang/core/simd>

## Performance summary (CI snapshot)

All numbers below come from the GitHub Actions CI snapshot (four backends `native`, `wasm`, `wasm-gc`, `js` across Linux, macOS, and Windows; 36 cases per backend, `432` summaries per module). `SIMD/scalar` = `mean(own-scalar)/mean(own-simd)`; `best/ref` = `best-ours vs fastest comparison`. Ratios above 1 mean ours (or SIMD) is faster. Full 12-environment tables, unrounded statistics, and CV markers are in [`BENCHMARK.md`](BENCHMARK.md); complete JSON is in [`BENCHMARK-DATA.json`](BENCHMARK-DATA.json).

- **Fixed-stride widths `8` and `32` win big without SIMD:** widths `8`/`16`/`32` always run specialized scalar loops (`SIMD/scalar` `~1.00`), yet `best/ref` vs `colenc` medians are `6.43` native (up to `7.36`), `6.96` `wasm`, `9.67` on `js` (byte/word direct loads vs `colenc`'s generic bit loop). Do not attribute these wins to V128.
- **V128 works on mid/large non-narrow widths:** on `bit_width` `12/17/24/10/21/13` (`count` `16384..262144`), `SIMD/scalar` per-group 3-OS medians average near `~1.8x` native and `~1.3-1.4x` `wasm`, with `best/ref` vs `colenc` typically `~1.9-2.0x` native and `~2.0x` `wasm`.
- **Weak cases:** `bit_width=1` (`unpack:4096:1`) has `best/ref` `0.94` native / `0.40` `wasm-gc` / `0.57` `js` because the slot kernel touches ~4 bytes of `u64` windows per 1-bit output while `colenc` shifts many bits per word; `count=64` tiny cases pay per-slot `b_vec_end` setup; `wasm-gc` scalar `u64` window fallback trails `colenc` (`best/ref` median `0.80` on non-byte widths); large `2 MiB` output array scatter at `262144` values dilutes SIMD gains.

- Snapshot provenance: one GitHub Actions `workflow_dispatch` run [51841136878](https://github.com/justjavac/moonbit-simd/actions/runs/51841136878) (`run_attempt = 1`, `source_commit = f2970cb37d17bfd21c502bb296fb1c834c8c6fe6`, `working_tree_dirty = false`). All three OS records inside this module share that single `run_id`, commit, and attempt and cover all four backends (`native`, `wasm`, `wasm-gc`, `js`) with all 36 cases each (`3 x 4 x 36 = 432` summaries; core runner calibrated batching with `runs = 10` batch samples). Across the 10 new modules each module's snapshot comes from its own single-library dispatch, so `run_id` differs across modules while `source_commit` and toolchain are shared: CI pinned immutable toolchain `1.0.0-rc3+db98f2bb1-nightly` (`moon 0.1.20261223`), Node `v24.24.0` on all three OSes. Runner CPUs: Linux `Intel(R) Xeon(R) Platinum 8370C CPU @ 2.80GHz`, macOS `Apple M1 (Virtual)` (`arm64`), Windows `AMD EPYC 9V45 96-Core Processor`. Median sample CV (`std_dev_pct`) per backend is native `1.76%`, `wasm` `1.62%`, `wasm-gc` `2.83%`, `js` `4.34%`; `165/432` summaries have CV >= 5% (native `40/108`, `wasm` `39/108`, `wasm-gc` `39/108`, `js` `47/108`). Upstream and comparison package versions, licenses, and adapter descriptions are recorded in the header and JSON of this module's report.
