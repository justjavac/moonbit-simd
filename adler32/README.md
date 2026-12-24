# justjavac/adler32

Adler-32 checksum with one-shot and incremental streaming APIs in pure
MoonBit, adapted from `zlib-ng` and accelerated with portable `V128` integer
lane intrinsics. There is no C/FFI code, no third-party production dependency,
and no external crate/module dependency in `moon.mod`.

- Modulus: `MOD_ADLER = 65521` (`BASE`), the largest prime below `65536`.
- Initial state: `s1 = 1`, `s2 = 0`, so empty input hashes to `1` by default.
- Packed result: `(s2 << 16) | s1` as `UInt32`, big-endian 16-bit halves in the
  numeric value (`s2` in bits `16..31`, `s1` in bits `0..15`). Adler-32 is a
  byte-oriented arithmetic checksum, not a polynomial CRC: it has no polynomial,
  no reflection, no initial/final XOR, and no byte-wise bit shifts.
- Batch deferral: at most `NMAX = 5552` bytes between modulo reductions.

## Upstream and ported scope

- Upstream package: `zlib-ng`
  (`https://github.com/zlib-ng/zlib-ng`, `path_in_vcs = "."`)
- Version: `2.4.0-dev (ZLIBNG_VERSION 2.4.0)`
- Revision: `36f1c6299900b4268d95c62cd764e68f1d1b7810`
- Upstream license: `Zlib` (full verbatim text in `LICENSE-zlib`; see `NOTICE`
  for copyright headers and the exact list of adapted upstream files).
- Chosen license: original MoonBit code under MIT (`LICENSE`), adapted upstream
  portions under the Zlib License (`LICENSE-zlib`, `NOTICE`).

In scope: one-shot `adler32()` with optional prior `initial` checksum and
incremental `Adler32` (`new`, `update`, `value`, `reset`, `copy`) following the
zlib finalized-state convention.

Out of scope: upstream `adler32_combine`, `adler32_copy` (compressor buffer-copy
fusion), 64-bit SWAR helpers (`adler32_swar`), and upstream runtime CPU-feature
dispatch to x86 SSSE3/SSE4.2/AVX2/AVX-512/VNNI or ARM NEON kernels. This module
uses one portable `V128` kernel on `native` and `wasm` instead of per-CPU C
kernels.

## Installation and imports

Install with Mooncakes:

```sh
moon add justjavac/adler32
```

Declare the package in your `moon.pkg` (no experimental flag is needed in the
consuming package; `moonbitlang/core/simd` is encapsulated inside this module):

```text
import {
  "justjavac/adler32",
}
```

Use `@adler32.adler32` and `@adler32.Adler32` (or alias the import in `moon.pkg`
if you prefer another qualifier).

## Public API

| Declaration | Signature | Summary |
| --- | --- | --- |
| `adler32` | `(data : BytesView, initial~ : UInt32 = 1U, simd~ : Bool = true) -> UInt32` | One-shot Adler-32 over `data` starting at packed `initial` |
| `Adler32::new` | `(initial~ : UInt32 = 1U, simd~ : Bool = true) -> Adler32` | Fresh mutable incremental state starting at `initial` |
| `Adler32::update` | `(self : Adler32, data : BytesView) -> Unit` | Append `data` to `self` in place; empty input is a no-op |
| `Adler32::value` | `(self : Adler32) -> UInt32` | Non-consuming finalized checksum `(s2 << 16) \| s1` |
| `Adler32::reset` | `(self : Adler32, initial~ : UInt32 = 1U) -> Unit` | Reset state to `initial`, keeping the constructor's `simd` flag |
| `Adler32::copy` | `(self : Adler32) -> Adler32` | New independent struct reference with copied state and `simd` flag |

### Exact `initial` convention and decomposition

`initial` is a **prior finalized checksum**, packed as `(s2 << 16) | s1` (the
value `adler32()` or `value()` returns), not an unfinalized internal register.
Both 16-bit halves are reduced modulo `65521` before any byte is processed:

```text
s1 = (initial & 0xFFFF) % 65521
s2 = (initial >> 16) % 65521
```

Consequences:

- Default `initial = 1U` gives `s1 = 1`, `s2 = 0` and empty-input checksum `1`.
- Canonical prior checksums (whose halves are already `< 65521`, which is every
  checksum this module or zlib produces) are unchanged.
- Non-canonical halves (`65521..65535`) are reduced immediately, even when
  `data` is empty: for example `adler32(b"", initial=0xFFFFFFFFU) ==
  0x000E000EU` (`14` and `14`), and `adler32(b"", initial=65521U) == 0U`.
  This matches Python's `zlib.adler32(data, initial)` **bit-for-bit** for every
  `UInt32` `initial`. (C `zlib-ng`'s internal `adler32_c` skips `% BASE` on a
  zero-length call, which would return unreduced halves only for empty input;
  we intentionally follow Python `zlib.adler32` and keep the continuation law
  exact for all inputs, including empty ones.)
- The continuation law holds exactly for all `initial`, all byte sequences `a`
  and `b`, and both `simd` modes:

  ```text
  adler32(b, initial=adler32(a, initial=initial)) == adler32(a ++ b, initial=initial)
  ```

- Streaming `Adler32::new(initial~)` followed by any sequence of `update()`
  calls and `value()` produces exactly `adler32(concatenation, initial~)`.

## State, ownership, and aliasing

`Adler32` is an opaque struct with private fields (`s1`, `s2` always kept `< 65521`
between public operations, plus immutable `use_simd`). MoonBit structs have
reference semantics:

- `let b = a` and passing `a` to a function **alias** the same mutable object:
  updating or resetting `b` also changes `a` and is observed by every alias.
- `a.copy()` allocates a **new, independent** `Adler32` reference with the
  current `s1`, `s2`, and `use_simd`. Mutating or resetting the copy never
  changes the original and vice versa (`physical_equal(a, a.copy())` is false).
- `value()` is **non-consuming and non-mutating**: it computes
  `(self.s2 << 16) | self.s1` without writing any field. Repeated calls return
  the same value, and subsequent `update()` calls continue from the unchanged
  state. This matches `mooncrypt`'s `Adler32::value()` non-consuming behavior.
- `reset(initial~)` mutates the referenced object in place (all aliases see the
  reset), restores the reduced `initial` sums, and preserves `use_simd`.

## Edge cases, offsets, and error rules

- The API is **non-raising**: no function throws or returns `Result`/`Option`,
  and there are no invalid byte inputs because Adler-32 accepts arbitrary bytes.
- All `BytesView` values are accepted: empty views, 1-byte views, partial
  subviews, and unaligned views at odd byte offsets (`1`, `3`, `7`, `15`, ...).
- Offsets are **byte offsets** (`Int`/`Int32`), never UTF-16 code units.
  `data.start_offset()` is the view's first byte index within its backing
  `Bytes`; view byte `i` is backing byte `start_offset() + i`. Every 16-byte
  vector load and scalar read is bounded by `[start_offset(), start_offset() +
  data.length())`, so bytes before or after the view never affect the checksum.
- Inputs are read without mutation or retention: `Adler32` does not hold a
  reference to `data` after `update()` returns, and caller buffers can be reused
  or mutated immediately afterward.
- Empty `update(b"")` (or an empty slice of a non-empty buffer) never changes
  `value()` on a state whose sums are already reduced (`< 65521`), which is
  always true for this type. Note that `adler32(b"", initial=raw)` normalizes
  non-canonical halves of `raw`, whereas `Adler32::new(initial=raw).value()`
  also normalizes them at construction — both agree with Python `zlib.adler32`.
- Comparison oracle: for `initial = 1U`, `adler32(data)` and streaming
  `Adler32` match `moonbitstack/mooncrypt` `sum/adler32@0.5.2`
  (`@mc_adler.adler32(data)` and `@mc_adler.Adler32` `update`/`value`) bit-for-bit
  on all four backends (verified in `benchmarks/adler32` tests). `mooncrypt`
  does not expose a custom `initial` seed, so non-1 `initial` values are verified
  against offline Python `zlib.adler32(data, initial)` vectors and the
  continuation law instead.

## Backend portability and `simd` dispatch matrix

Supported on Windows, Linux, and macOS across `native`, `wasm`, `wasm-gc`, and
`js`. Checksums are exact integers and are **bit-identical across all backends,
all `simd` settings, and all vector/scalar internal paths** for every input and
every `initial`.

What `simd=true` does on each target (same behavior on Windows, Linux, macOS):

| Target | `simd=false` | `simd=true` (length `< 16` bytes) | `simd=true` (length `>= 16` bytes) |
| --- | --- | --- | --- |
| `native` | Scalar `UInt64` `NMAX`-batched loop | Scalar path | Portable `V128` `i16x8`/`i32x4` vector kernel (`adler32_simd`) |
| `wasm` | Scalar `UInt64` `NMAX`-batched loop | Scalar path | Portable `V128` `i16x8`/`i32x4` vector kernel (`adler32_simd`) |
| `wasm-gc` | Scalar `UInt64` `NMAX`-batched loop | Scalar path | Scalar path (no `V128` kernel compiled on `wasm-gc`) |
| `js` | Scalar `UInt64` `NMAX`-batched loop | Scalar path | Scalar path (no `V128` kernel compiled on `js`) |

Notes:

- On `native` x86, vector lowering requires only SSE2 instructions (no SSSE3
  `pshufb` or SSE4.1-only intrinsic; on SSE2 baselines `_u` zero-extends lower
  to unpack-with-zero `punpcklbw`/`punpcklwd`/`punpckhwd` and `i16x8` multiply
  lowers to `pmullw`). On `wasm`, the same portable `V128` intrinsics map to
  WebAssembly `v128` SIMD128 instructions.
- `simd` is an implementation request only. Requesting `simd=true` never
  guarantees vector instructions ran (short inputs `< 16` bytes and `wasm-gc`/
  `js` use scalar code) and never changes the returned `UInt32`.
- All vector loads are little-endian byte loads via
  `unsafe_extract_v128_aligned` (unaligned-safe memory load; byte offset inside
  the view is explicitly checked against view length before each load). Lane
  `k` of `i8x16` corresponds to input byte `k`, independent of host endianness.

## Algorithm and SIMD kernel design

### Scalar kernel (`scalar.mbt`)

`adler32_scalar` reduces `initial` halves modulo `65521`, then processes
`n <= NMAX` bytes per batch in local `UInt64` accumulators `s1_acc` and `s2_acc`,
unrolled 4 bytes per step. After each batch it reduces both sums modulo `65521`
and stores them as `UInt32` (`< 65521`), so `Adler32` fields always stay reduced
and `value()` needs only `(s2 << 16) | s1`.

Overflow proof for `BASE = 65521`, bytes `0 <= b_j <= 255`, starting sums
`s1_0 <= BASE - 1` and `s2_0 <= BASE - 1`, and batch length `n <= 5552`:

- Exact recurrence after `n` bytes:
  `s1 = s1_0 + sum_{j=1..n} b_j` and
  `s2 = s2_0 + sum_{j=1..n} (s1_0 + sum_{i=1..j} b_i) = s2_0 + n*s1_0 + sum_{j=1..n} (n - j + 1)*b_j`.
- Maximum `s1` is `(BASE - 1) + 255*n`, which at `n = 5552` is `1,481,280`.
- Maximum `s2` is `(n + 1)*(BASE - 1) + 255*n*(n + 1)/2` — upstream's exact
  `NMAX` formula from `adler32_p.h`. At `n = 5552` this equals
  `4,294,690,200` (`0xFFFB C598`), which is below `2^32 - 1 = 4,294,967,295` by
  `277,095`. At `n = 5553` it equals `4,296,171,735`, which **exceeds** `2^32 - 1`,
  proving `5552` is the tight `UInt32` deferral bound.
- Using `UInt64` for `s1_acc`/`s2_acc` adds a further ~4.3 billion-fold margin
  above `4.295 * 10^9` (capacity `~1.84 * 10^19`), so `UInt32` wrap is impossible
  before `% MOD_ADLER64`.

### Vector kernel (`simd.mbt`)

Upstream x86 SSSE3/SSE4.2 kernels (`adler32_ssse3.c`, `adler32_sse42.c`) use
`psadbw` (byte sums), `maddubs`/`pmaddwd` (weighted byte products), and `pshufb`
lane shuffles. Portable `V128` on this toolchain cannot use `pmaddwd`/`psadbw`/
`maddubs` directly, and `i8x16_swizzle`/`i8x16_shuffle` scalarize into per-byte
loops on native SSE2 baselines (`AGENTS.md` portability rule). Our kernel maps
the same deferred-modulo batch idea (`NMAX` batches, `s2 += n * s1_old` once per
span, vector accumulators starting at zero) onto pure SSE2-friendly `i16x8` and
`i32x4` lane arithmetic with **no byte shuffles, no `pmaddwd`, and no allocations
inside loops**.

Within each `NMAX` (5552-byte) batch, we process vector groups of `G` full
16-byte vectors (`1 <= G <= 16`, so at most `256` bytes per group). For vector
`t` (`0 <= t < G`), let `lo` (`i16x8` zero-extended bytes `0..7`) and `hi`
(`i16x8` zero-extended bytes `8..15`) be its widened halves. Per vector we run:

```text
vs1_lo += lo        vs1_hi += hi        (i16x8_add)
vs2_lo += vs1_lo    vs2_hi += vs1_hi    (i16x8_add, after vs1 update)
```

That is only 2 zero-extends and 4 `i16x8` adds plus 1 load per 16 bytes.
At group flush, `vs1` lane `j` holds `S1_j = sum_{t=0..G-1} b_{t, pos(j)}` and
`vs2` lane `j` holds `S2_j = sum_{i=0..G-1} sum_{t=0..i} b_{t, pos(j)} =
sum_{t=0..G-1} (G - t) * b_{t, pos(j)}` because `b_t` is added into `vs1` at step
`t` and then included in `vs2` for steps `t, t+1, ..., G-1` (`G - t` times).

For byte offset `p = 16*t + k` in the group (`k = j` for `lo` lane `j`, `k = 8+j`
for `hi` lane `j`), its scalar `s2` byte weight is `N - p` where `N = 16*G`:
`N - p = 16*(G - t) - k`. Hence the exact identity:

```text
W_group = sum_{p=0..N-1} (N - p) * byte_p
        = 16 * (sum(vs2_lo lanes) + sum(vs2_hi lanes))
          - sum_{j=0..7} j * S1_lo[j]
          - sum_{j=0..7} (8 + j) * S1_hi[j]
```

Notice `G` does **not** appear explicitly in the formula — `vs2` already
encodes the exact `(G - t)` repetition count — so the same flush code handles
full 16-vector groups and partial groups of `1..15` vectors without special
cases. The group update on scalar `UInt64` batch accumulators is:

```text
s2_acc += (16*G) * s1_acc + W_group
s1_acc += sum(vs1_lo lanes) + sum(vs1_hi lanes)
```

where `sum_bytes` uses one `i16x8_add(vs1_lo, vs1_hi)` (lane sum `<= 8160`,
fits `u16`) before horizontal summing. Weighted correction terms use
`i16x8_mul` by constant vectors `[0..7]` and `[8..15]` built once outside all
loops with `i16x8_const`, then `sum_u16x8` zero-extends to `i32x4` before
summing. Fewer than `16` trailing bytes in each `NMAX` batch are processed
scalarly into the same `UInt64` `s1_acc`/`s2_acc` before one `% 65521` reduction
per batch, so the scalar `NMAX` bound covers vector bytes and scalar tail bytes
together.

Per-lane bounds proof for `G <= SIMD_GROUP_VECTORS = 16` (bytes `<= 255`):

| Quantity | Formula | Max value at `G = 16` | Limit |
| --- | --- | --- | --- |
| `vs1` lane | `255*G` | `4,080` | `< 65,536` (`u16`) |
| `vs1_lo + vs1_hi` lane | `510*G` | `8,160` | `< 65,536` (`u16`) |
| `vs2` lane | `255*G*(G+1)/2 = 255*136` | `34,680` | `< 65,536` (`u16`) |
| `i16x8_mul(vs1_hi, [8..15])` lane | `15*255*G` | `61,200` | `< 65,536` (`u16`) |
| `i16x8_mul(vs1_lo, [0..7])` lane | `7*255*G` | `28,560` | `< 65,536` (`u16`) |

Every `i16x8` lane stays strictly below `65536` for all `G <= 16`, so unsigned
16-bit addition and low-16-bit `pmullw` multiplication never wrap. Note
`61,200 > 32,767` (signed `i16` max): we always widen with **unsigned**
`i32x4_extend_low_i16x8_u` / `i32x4_extend_high_i16x8_u` (zero-extension), never
sign-extending (`_s`), so lane `61,200` widens to `61,200`. Inside `sum_u16x8`,
each widened `i32` lane is `< 65,536`, pairwise `lo + hi` lanes are `< 131,072`
(here `< 69,360`), and summing four lanes into `UInt64` stays below `277,440` —
nowhere near `i32`/`UInt32` overflow. In `W_group`, every term `16*(G - t) - k >=
16*1 - 15 = 1 > 0`, so `16*s2_lanes >= wsum_lo + wsum_hi` and the `UInt64`
subtraction never underflows.

## Performance expectations and honest weak cases

Measured CI comparisons and tables are recorded in `BENCHMARK.md` from
`BENCHMARK-DATA.json` (qualitative expectations only here):

- Expected strengths: on `native` and `wasm` bulk inputs (`64 KiB`, `1 MiB`) the
  vector kernel processes 16 bytes per iteration using wide integer lane adds
  instead of `mooncrypt`'s scalar byte-by-byte loop with per-byte bounds checks
  and `UInt32` state stores. Our scalar path also avoids per-byte bounds checks
  and defers `% 65521` to once per 5552 bytes (like `mooncrypt`'s 5552 batching,
  but with `UInt64` locals and 4x unrolling and no per-byte bounds check).
- Weak case: very short inputs (`< 64` bytes, especially `< 16` bytes).
  Inputs `< 16` bytes always run scalar code even when `simd=true`. Between `16`
  and `255` bytes, the vector loop runs only 1–15 vectors before paying the
  group-flush cost (5 horizontal sums via `i32x4` widening and lane extracts plus
  `%` reduction). Callers with tiny fixed-size buffers may prefer benchmarking
  `simd=false` vs `simd=true` on their target; results are identical either way.
- Weak case: 1-byte or tiny-chunk streaming (`update()` called thousands of times
  on tiny views). Each `Adler32::update` call packs/unpacks state and runs
  dispatch; the continuation structure still matches one-shot exactly, but
  per-call overhead dominates until chunks reach a few KiB.
- Architecture ceiling: this is a portable 128-bit `V128` kernel. Native x86
  SSSE3/AVX2 code that can use `psadbw`, `maddubs`, and `pmaddwd` (or 256-bit
  vectors) can reduce horizontal sums less frequently or process 32–64 bytes per
  step; on CPUs with fast AVX2 and tuned C zlib-ng, upstream native C `adler32_avx2`
  may exceed this portable 128-bit kernel. Conversely, our kernel deliberately
  avoids shuffles that scalarize on default native compiler baselines.

## Tests and verification

Production tests (`adler32/*_test.mbt`, `adler32/*_wbtest.mbt`, and `mbt check`
examples in doc comments and `README.mbt.md`) cover:

- 704 offline expected checksums generated by Python stdlib
  `zlib.adler32(data, initial)` across 22 lengths (`0..200000`, straddling `16`,
  `5536`, and `5552` boundaries), 4 patterns (all `0xFF`, all zero, ramp
  `0..255`, LCG PRNG), and 8 initial values (`1`, `0`, `0xFFFFFFFF`, `0xFFFF`,
  `0x12345678`, `0x10000`, `65520`, `65521`), each tested with `simd=false`,
  `simd=true`, and unaligned subviews at offsets `1`, `3`, `7`, `15` padded with
  `0xA5` sentinels on both sides (proving loads never cross view bounds).
- Exhaustive lengths `0..<600` plus vector/`NMAX`/1 MiB boundaries at multiple
  offsets against an independent per-byte `% 65521` reference oracle.
- Continuation law for 300 arbitrary `(prefix, suffix, initial)` combinations
  with random non-canonical initials, and `initial` extremes including `0U`,
  `0xFFFFFFFFU`, `65520U`, `65521U`, `65522U`.
- Streaming chunk sizes `[1, 2, 3, 15, 16, 17, 64, 5536, 5552, 5553, 10000]`,
  random chunk sizes in `1..7000`, byte-at-a-time across two `NMAX` batches,
  inputs up to `250000` bytes, interleaved empty updates, `value()`
  non-consuming repeated reads, reference aliasing semantics, `reset()` and
  `reset(initial~)` (`simd` flag preserved), `copy()` reference independence
  and `physical_equal` checks, and private `s1 < 65521`, `s2 < 65521` invariants.
- Whitebox `adler32_simd` vs `adler32_scalar` direct parity on `native` and `wasm`
  (including direct calls on lengths `0..<16` to exercise SIMD-function scalar
  fallback branches) and `sum_u16x8` unsigned extension tests with lanes
  `> 32767` up to `65535`.
- Cross-package tests in `benchmarks/adler32/benchmark_wbtest.mbt` compare
  `mooncrypt` one-shot and streaming `Adler32` against `own-scalar` and
  `own-simd` on all four backends for 400 lengths (`0..359` exhaustively plus
  boundary lengths up to `70000`), unaligned offsets, and random chunk splits,
  with interleaved `value()` consistency checks.

Scoped verification commands from the repository root:

```text
moon check ./adler32 --target all --deny-warn
moon test ./adler32 --target all
moon test ./adler32 --target native --enable-coverage
```

Native line coverage on production files exceeds 98% (all of `api.mbt`,
`scalar.mbt`, and `simd.mbt` at 100%; the only native-missed line is the
non-native `update_dispatch` branch in `dispatch.mbt`).

## Benchmark methodology

See [BENCHMARK.md](BENCHMARK.md) for published CI results and
`BENCHMARK-DATA.json` for the full unrounded CI snapshot.

The comparison harness lives in `benchmarks/adler32/benchmark_wbtest.mbt`
(dev-only `justjavac/benchmarks` module, never imported by production code).
It measures 12 shapes × 3 labels = **36 cases per backend**:

- Labels in order: `own-scalar` (`simd=false`), `own-simd` (`simd=true`),
  `mooncrypt` (`moonbitstack/mooncrypt/sum/adler32@0.5.2`, Apache-2.0). Cases are
  named `<workload>:<implementation>:<size>:<param>`.
- All benchmark cases use `initial = 1U` (`meta.initial_adler32 = 1`), matching
  `mooncrypt`'s only starting state, so `mooncrypt` needs no seed adjustment and
  all labels compute the exact same mathematical checksum. Non-1 `initial`
  continuation is covered by correctness tests instead.
- `check-*` (`size` = view byte length, `param` = view byte offset `0` or `1`):
  times `adler32(view, initial=1U, simd=false|true)` vs
  `@mc_adler.adler32(view)` on a prebuilt `BytesView` at that byte offset.
- `stream-*` (`size` = total bytes `65536` or `1048576`, `param` = update chunk
  byte size `1024`, `4096`, or `16384`, dividing `size` evenly): pre-slices
  `Array[BytesView]` outside timing. Each timed call constructs a **fresh**
  counter inside the timer (`Adler32::new(initial=1U, simd=...)` for ours,
  `@mc_adler.Adler32::new()` for `mooncrypt`), calls `update` on each chunk view,
  reads non-consuming `value()`, and keeps the `UInt32` with `bench.keep`.
  `check-*` also keeps the returned `UInt32` with `bench.keep`.
- Every case runs `verify()` outside timing before `bench.bench`, asserting
  `own-scalar`, `own-simd`, and `mooncrypt` outputs all equal the precomputed
  offline Python `zlib.adler32(view, 1)` `UInt32` constant embedded in the
  harness. Non-bench `test` blocks check the exact 36 unique names and run all
  `verify()` functions on every backend.
- Official measurements use release mode and `--no-parallelize`. Setting
  `ADLER32_BENCHMARK_REVERSE=1` reverses case iteration order without changing
  case names so implementations can be compared with reversed measurement order
  in the same process environment. Throughput is reported as
  `bytes * 1e6 / mean_us / 2^30` GiB/s from core benchmark microseconds.


## Performance summary (CI snapshot)

Measured on GitHub Actions across three systems (`linux` x86-64, `macos` ARM64 Apple M1,
`windows` x86-64) and four backends (`native`, `wasm`, `wasm-gc`, `js`), 36 cases per
backend (432 measurements) on source commit
[`c2160bd`](https://github.com/justjavac/moonbit-simd/commit/c2160bd95a413e1f2b3a8b77ed53c73049a985bb)
from [CI run 51629411894](https://github.com/justjavac/moonbit-simd/actions/runs/51629411894)
(attempt 1, all three OS records from this one run). Full data is in
[BENCHMARK.md](BENCHMARK.md) and [BENCHMARK-DATA.json](BENCHMARK-DATA.json).
Ratios above 1 mean ours/SIMD faster; CV >= 5% (`*`) is present on many sub-microsecond cases.

- **Strong on `native` and `wasm`:** `SIMD speedup` medians on >=1 KiB cases are **~4.4-5.2x** on both backends (4.44x native at 1 KiB, 5.10-5.16x at 64 KiB-1 MiB native, ~4.2-5.2x `wasm`). Best-ours beats `mooncrypt` by **~9.4-10.2x native** and **~11.2-12.5x `wasm`** medians (1 MiB `own-simd` ~55.7-104.9 us, ~9.3-17.6 GiB/s on native vs `mooncrypt` ~615-792 us). Even scalar-only `wasm-gc` beats `mooncrypt` by **~2.2x** (ours uses `unsafe_get` + hoisted `UInt64` accumulators vs `mooncrypt` per-byte checked `BytesView` indexing).
- **Weak / SIMD not helping:**
  - **On `js` we are ~1.85-2.4x slower than `mooncrypt`** (`best-ours vs mooncrypt` ~0.41x at 64 B and ~0.51-0.54x on >=1 KiB). Our scalar path accumulates `s1`/`s2` in `UInt64` which lowers to JS `BigInt` heap arithmetic per byte; `mooncrypt` uses `UInt32` (`Number` 32-bit arithmetic). On `wasm-gc` where `UInt64` is native Wasm `i64` the same scalar code beats `mooncrypt` by 2.2x, confirming BigInt cost as the cause.
  - **64-byte `check-small` SIMD speedup is modest** (**1.59x native / 1.19x `wasm`**): group flush with 5 horizontal sums and modulo reductions over only 4 vectors is only partly amortized (still 2.4-2.5x faster than `mooncrypt` on native/`wasm`).
  - `wasm-gc` and `js` run scalar fallback for `simd=true` (`SIMD/scalar` ~1.0x).

## License

Original MoonBit contributions are licensed under the MIT License (see
`LICENSE`). Portions adapted from `zlib-ng` are licensed under the Zlib License
(see `LICENSE-zlib` and `NOTICE` for the full text, copyright notices, revision,
and adapted file list).
