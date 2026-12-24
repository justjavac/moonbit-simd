# Adler-32 checksum benchmarks (zlib-ng Adler-32 port)

Attempt 1 of [CI run 51629411894](https://github.com/justjavac/moonbit-simd/actions/runs/51629411894) measured [c2160bd](https://github.com/justjavac/moonbit-simd/commit/c2160bd95a413e1f2b3a8b77ed53c73049a985bb). Three systems, four backends, and 36 cases per backend (**432 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

Ports Adler-32 (`MOD_ADLER = 65521`, zlib `NMAX = 5552` deferred modulo convention) following `zlib-ng` SIMD lane accumulation structure. Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`, `V128` widening/prefix-weight sums on `native` and `wasm`, scalar on `wasm-gc`/`js`), and `mooncrypt` (`moonbitstack/mooncrypt/sum/adler32@0.5.2`). One-shot `check-*` cases time `adler32(view)` returning a `UInt32` with `initial = 1` on the same borrowed `BytesView` (offsets 0 or 1); `stream-*` cases time a fresh `Adler32::new()` per callback, `update` over pre-sliced chunks, and non-consuming `value()`. All labels return scalars kept with `bench.keep` and are verified equal to Python `zlib.adler32` vectors and `mooncrypt` outside timing. Snapshot provenance: the three OS records in this report all come from one complete single-library `workflow_dispatch` run on attempt 1 (`run_id` shown above) on source commit `c2160bd95a413e1f2b3a8b77ed53c73049a985bb`; the five batch-5 libraries were measured in separate per-library CI runs to stay within runner queue limits, and each module snapshot is internally one run, one attempt, one commit.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input view byte length for one-shot check-* cases and total byte count across all pre-sliced update chunks for stream-* cases. `param` means: input view byte offset in backing Bytes (0 or 1) for check-* cases; pre-sliced update chunk byte size (1024, 4096, or 16384) for stream-* cases.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **Adler-32 one-shot check-small, 64 input bytes (offset 0)** (`64:0`): median SIMD speedup **1.178x** (range 0.952–1.656x); median best-ours vs fastest comparison **1.978x** (range 0.369–3.028x)
- **Adler-32 one-shot check-mid, 4096 input bytes (offset 0)** (`4096:0`): median SIMD speedup **2.61x** (range 0.99–13.023x); median best-ours vs fastest comparison **5.201x** (range 0.492–14.266x)
- **Adler-32 one-shot check-bulk, 1048576 input bytes (offset 0)** (`1048576:0`): median SIMD speedup **2.486x** (range 0.831–9.909x); median best-ours vs fastest comparison **4.92x** (range 0.511–12.546x)
- **Adler-32 one-shot check-bulk, 1048576 input bytes (offset 1)** (`1048576:1`): median SIMD speedup **2.483x** (range 0.827–10.768x); median best-ours vs fastest comparison **4.93x** (range 0.541–13.158x)
- **Adler-32 streaming stream-64k 65536 bytes in 4096-byte updates** (`65536:4096`): median SIMD speedup **2.47x** (range 0.996–8.83x); median best-ours vs fastest comparison **4.816x** (range 0.509–12.082x)
- **Adler-32 streaming stream-1m 1048576 bytes in 4096-byte updates** (`1048576:4096`): median SIMD speedup **2.559x** (range 0.987–10.16x); median best-ours vs fastest comparison **4.814x** (range 0.53–12.67x)

## Adler-32 one-shot check-small, 64 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1.781 | **2.95** | 0.974 | 1.656x | 3.028x |
| linux / wasm | 1.071 | **1.274** | 0.569 | 1.19x | 2.239x |
| linux / wasm-gc | **1.468*** | 1.414 | 0.805 | 0.963x* | 1.822x* |
| linux / js | 0.344 | 0.333 | **0.847** | 0.97x | 0.406x |
| macos / native | 1.79* | **2.839*** | 1.335* | 1.586x* | 2.127x* |
| macos / wasm | 0.716* | **0.847*** | 0.337* | 1.184x* | 2.511x* |
| macos / wasm-gc | 0.773* | **0.905*** | 0.658* | 1.172x* | 1.376x* |
| macos / js | 0.36* | 0.372 | **0.525*** | 1.032x* | 0.709x* |
| windows / native | 0.889 | **1.102** | 0.441 | 1.239x | 2.5x |
| windows / wasm | 1.048 | **1.309** | 0.537 | 1.249x | 2.437x |
| windows / wasm-gc | **1.392** | 1.326 | 0.761 | 0.952x | 1.83x |
| windows / js | 0.284* | 0.289 | **0.782** | 1.018x* | 0.369x |

## Adler-32 one-shot check-mid, 4096 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 2.986 | **14.824** | 1.451 | 4.965x | 10.217x |
| linux / wasm | 2.494 | **12.256** | 1.07 | 4.913x | 11.452x |
| linux / wasm-gc | 2.139 | **2.145** | 0.957 | 1.003x | 2.241x |
| linux / js | 0.522 | 0.59 | **1.103** | 1.129x | 0.534x |
| macos / native | 1.813* | **23.612*** | 1.655* | 13.023x* | 14.266x* |
| macos / wasm | 1.12* | **8.885*** | 0.629* | 7.934x* | 14.125x* |
| macos / wasm-gc | 1.484* | **1.714*** | 0.761* | 1.155x* | 2.254x* |
| macos / js | 0.503* | 0.498* | **0.855*** | 0.99x* | 0.588x* |
| windows / native | 2.315 | **8.804** | 1.08 | 3.804x | 8.149x |
| windows / wasm | 1.818 | **8.57*** | 0.858 | 4.714x* | 9.991x* |
| windows / wasm-gc | 1.883 | **1.886** | 0.876 | 1.002x | 2.154x |
| windows / js | 0.327* | 0.463 | **0.94** | 1.416x* | 0.492x |

## Adler-32 one-shot check-bulk, 1048576 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 2.963 | **15.275** | 1.586 | 5.156x | 9.633x |
| linux / wasm | 2.613 | **13.567** | 1.081 | 5.192x | 12.546x |
| linux / wasm-gc | **2.158** | 2.157 | 0.943 | 1x | 2.288x |
| linux / js | 0.605 | 0.604 | **1.108** | 0.998x | 0.546x |
| macos / native | 1.771* | **17.547*** | 1.587* | 9.909x* | 11.06x* |
| macos / wasm | 1.489* | **9.077*** | 0.73* | 6.094x* | 12.437x* |
| macos / wasm-gc | **1.556*** | 1.293* | 0.903* | 0.831x* | 1.725x* |
| macos / js | 0.543* | 0.523* | **1.062** | 0.963x* | 0.511x* |
| windows / native | 2.355 | **9.309** | 1.233 | 3.953x | 7.553x |
| windows / wasm | 1.864 | **8.711** | 0.871 | 4.673x | 10.006x |
| windows / wasm-gc | 1.904 | **1.904** | 0.87 | 1x | 2.19x |
| windows / js | 0.482* | 0.49 | **0.914** | 1.018x* | 0.536x |

## Adler-32 one-shot check-bulk, 1048576 input bytes (offset 1) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 3.006 | **15.281** | 1.591 | 5.084x | 9.603x |
| linux / wasm | 2.637 | **13.666** | 1.084 | 5.184x | 12.604x |
| linux / wasm-gc | **2.165** | 2.158 | 0.941 | 0.997x | 2.301x |
| linux / js | 0.604 | 0.602 | **1.109** | 0.996x | 0.544x |
| macos / native | 1.867 | **20.103*** | 1.528* | 10.768x* | 13.158x* |
| macos / wasm | 1.239* | **8.979*** | 0.743* | 7.248x* | 12.089x* |
| macos / wasm-gc | 1.79* | **1.825** | 0.867* | 1.02x* | 2.104x* |
| macos / js | 0.547* | 0.452* | **1.011*** | 0.827x* | 0.541x* |
| windows / native | 2.352 | **9.28** | 1.228 | 3.946x | 7.558x |
| windows / wasm | 1.847 | **8.695** | 0.865 | 4.708x | 10.048x |
| windows / wasm-gc | 1.905 | **1.914** | 0.878 | 1.005x | 2.179x |
| windows / js | 0.494* | 0.472* | **0.803*** | 0.955x* | 0.615x* |

## Adler-32 streaming stream-64k 65536 bytes in 4096-byte updates (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 2.975 | **15.069** | 1.502 | 5.065x | 10.033x |
| linux / wasm | 2.551 | **13.044** | 1.08 | 5.113x | 12.082x |
| linux / wasm-gc | **2.159** | 2.158 | 0.96 | 1x | 2.249x |
| linux / js | 0.592 | 0.594 | **1.108** | 1.002x | 0.536x |
| macos / native | 1.747* | **15.421*** | 1.463* | 8.83x* | 10.54x* |
| macos / wasm | 1.443* | **9.33*** | 0.934* | 6.464x* | 9.987x* |
| macos / wasm-gc | 1.381* | **1.563*** | 0.81* | 1.132x* | 1.93x* |
| macos / js | 0.492* | 0.49* | **0.956*** | 0.996x* | 0.515x* |
| windows / native | 2.378 | **9.056** | 1.227 | 3.809x | 7.383x |
| windows / wasm | 1.842 | **8.51** | 0.874 | 4.62x | 9.741x |
| windows / wasm-gc | 1.904 | **1.91** | 0.85 | 1.003x | 2.248x |
| windows / js | 0.506 | 0.51 | **1.001** | 1.007x | 0.509x |

## Adler-32 streaming stream-1m 1048576 bytes in 4096-byte updates (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 2.983 | **14.955** | 1.498 | 5.014x | 9.981x |
| linux / wasm | 2.59 | **13.104** | 1.077 | 5.06x | 12.173x |
| linux / wasm-gc | 2.153 | **2.154** | 0.943 | 1x | 2.283x |
| linux / js | 0.585 | 0.592 | **1.105** | 1.013x | 0.536x |
| macos / native | 1.814* | **18.428*** | 1.454* | 10.16x* | 12.67x* |
| macos / wasm | 1.513* | **8.422*** | 0.751* | 5.568x* | 11.218x* |
| macos / wasm-gc | **1.813*** | 1.79* | 0.991* | 0.987x* | 1.83x* |
| macos / js | 0.45* | 0.571* | **1.008*** | 1.268x* | 0.567x* |
| windows / native | 2.372 | **9.131** | 1.243 | 3.849x | 7.345x |
| windows / wasm | 1.838 | **8.699** | 0.886 | 4.732x | 9.818x |
| windows / wasm-gc | 1.891 | **1.911** | 0.845 | 1.01x | 2.261x |
| windows / js | 0.507 | 0.513 | **0.969*** | 1.013x | 0.53x* |

## Interpretation and bottleneck notes

Ratios are 3-OS medians of unrounded mean-time ratios (`SIMD speedup` = `own-scalar` time / `own-simd` time; `best-ours` / `own-scalar` vs `mooncrypt` = `mooncrypt` time / corresponding time, **above 1 = ours faster**). CV >= 5% (`*`) affects ~31-39% of cases on shared CI runners, mostly sub-microsecond cases; the multi-x effects below are consistent across all three OSes.

**Strong cases: native and `wasm` SIMD is ~5x faster than our scalar and ~10-12x faster than `mooncrypt` on bulk.**
- On `>= 1 KiB` workloads, `SIMD speedup` medians are **~4.4-5.2x on `native`** (`check-small` 1 KiB **4.44x**, `check-mid` 4 KiB **4.97x**, 64 KiB **5.10x**, `check-bulk` 1 MiB **5.16x**, streams **4.93-5.07x**) and **~4.2-5.2x on `wasm`** (1 KiB **4.21x**, 4 KiB **4.91x**, 64 KiB **5.13x**, 1 MiB **5.19x**, streams **4.68-5.12x**).
- Against `mooncrypt`, `best-ours` (which is `own-simd` on native/`wasm`) is faster by **9.4-10.2x native median** (`check-bulk` **9.63x**, `check-mid` 4 KiB **10.22x**, streams **9.42-10.03x**) and **11.2-12.5x on `wasm` median** (`check-bulk` **12.44x**), with **8.42x native / 8.80x `wasm`** even at 1 KiB. Measured 1 MiB one-shot times: native `own-simd` **63.9 us on Linux (~15.27 GiB/s)** and **55.7 us on macOS (~17.55 GiB/s)** and **104.9 us on Windows (~9.31 GiB/s)** versus `mooncrypt` **615.9 / 615.5 / 792.3 us**; `wasm` `own-simd` **72.0-112.1 us (~8.7-13.6 GiB/s)**.
- Mechanism of SIMD advantage: portable `i16x8` vector accumulation groups up to 16 vectors (256 B) per flush using running per-position sums `vs1` and prefix sums `vs2` (no `pshufb`/`pmaddwd` needed  -  pure SSE2 widen/add/mul and unsigned `i32x4` horizontal sums, zero heap allocation inside loops, 5 horizontal sums per 256 bytes), replacing serial per-byte `s1 += b; s2 += s1` dependency chains with 16-lane parallel sums. Even our `own-scalar` beats `mooncrypt` by **~1.9-2.1x** on native/`wasm` (`sc/ref` 1.87-2.14x) because we read `Bytes` backing with `unsafe_get` and hoist `s1`/`s2` into `UInt64` locals with 4x unrolling, whereas `mooncrypt`'s inner loop indexes `data[at + i]` on a `BytesView` per byte (view offset addition and checked index) and reduces every batch into struct fields.
- **`wasm-gc` (scalar fallback) still beats `mooncrypt` by ~2.2x** (`best-ours` medians **2.17-2.26x**, `SIMD/sc` ~1.0 by design).

**Weak cases (performance not high) and reasons.**
- **`js` is our clear weak backend: we are ~1.85-2.4x SLOWER than `mooncrypt` across all 12 cases.** `best-ours vs mooncrypt` medians on `js` are **0.41x at `check-small` 64 B** (ours ~2.4x slower) and **0.47-0.54x at >=1 KiB** (`0.53-0.54x` on bulk/mid = ~1.85-1.9x slower; `check-small` 1 KiB `0.47x`), with `SIMD speedup` ~1.0 because `js` runs our scalar path. Measured 1 MiB `js` means: ours **1,617 us (Linux) / 1,867 us (macOS) / 1,993 us (Windows)** vs `mooncrypt` **881 / 919 / 1,069 us**. Root cause is `UInt64` -> JavaScript `BigInt` representation: our scalar kernel accumulates `s1`/`s2` as **`UInt64`** (`s1 += byte.to_uint64(); s2 += s1` per byte), which on `js` performs heap-allocated BigInt additions for every byte; `mooncrypt` `Adler32` stores `low`/`high` as **`UInt32`** and computes `a = a + data[at + i].to_uint(); b = b + a` in `UInt32` (JS `Number` 32-bit integer arithmetic, no BigInt heap allocation) with safe NMAX-bounded modulo reduction. The same scalar source's opposite outcome on `wasm-gc` (native Wasm `i64`, no BigInt heap allocation: ours **2.2x faster**) versus `js` (JS `BigInt`: ours **1.85x slower**) directly confirms BigInt accumulation as the cause.
- **Small 64-byte inputs limit SIMD speedup (`check-small:64:0`):** `SIMD speedup` drops to **1.59x native / 1.19x `wasm`** (and `0.96x` on `wasm-gc` scalar noise) although best-ours still beats `mooncrypt` **2.50x native / 2.44x `wasm`** (`wasm-gc` 1.82x). Below 256 bytes a group flushes after only 1-15 vectors (`64 B` = 4 vectors), so the fixed per-group cost of 5 `sum_u16x8` horizontal reductions (lane extends, adds and 4 lane extracts each), vector constants and batch modulo reductions is amortized over very little data; `>= 1 KiB` amortizes group flushes to negligible cost.

## Runners

- linux · AMD EPYC 9V74 80-Core Processor (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · INTEL(R) XEON(R) PLATINUM 8573C (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
