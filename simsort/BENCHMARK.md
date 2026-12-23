# SIMD sorting network benchmarks (x86-simd-sort v8.0 adaptation)

**Local measurements — not a CI snapshot.** Host OS `windows` (13th Gen Intel(R) Core(TM) i7-13650HX, AMD64), Node v26.13.1, forward order, backends measured locally only. The full published snapshot uses one GitHub Actions run across three systems and four backends.

Never times sorting an already-sorted array repeatedly: inside every timed callback, `fresh_copy(src)` builds a fresh `Array` copy of the prepared source and then runs the label's sort and `bench.keep(arr)`. `core` is bundled core `Array.sort()` (`fixed_quick_sort` introsort on this toolchain; non-stable like our network sort). Inputs cover random `Int32`/`UInt32`, already-sorted, reverse-sorted, and duplicate-heavy (16 distinct keys) distributions. Latencies are in nanoseconds per timed callback. `simd=false` runs our own scalar insertion + bottom-up merge sort (independent of core sort); `simd=true` on native and linear-memory Wasm runs `V128` `i32x4` block sorting networks plus bottom-up merge after an `O(n)` scalar monotonic pre-check, and scalar code on `wasm-gc`/`js` and below the `min_n` threshold (32 native, 16 wasm).

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: number of Int32 or UInt32 elements sorted per call (each element is 4 bytes; `<size>` is element count, not byte length). `param` means: fixed placeholder 0 for every case (whole array sorted in place on a fresh copy).

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **random (32 Int32 elements, ns per sort incl. copy)** (`32:0`): median SIMD speedup **1.406x** (range 0.91–2.937x); median best-ours vs fastest comparison **1.861x** (range 1.019–2.866x)
- **random (4096 Int32 elements, ns per sort incl. copy)** (`4096:0`): median SIMD speedup **1.18x** (range 0.937–1.496x); median best-ours vs fastest comparison **1.838x** (range 1.077–2.617x)
- **random (65536 Int32 elements, ns per sort incl. copy)** (`65536:0`): median SIMD speedup **1.24x** (range 0.992–1.616x); median best-ours vs fastest comparison **1.592x** (range 1.031–2.213x)
- **sorted (65536 Int32 elements, ns per sort incl. copy)** (`65536:0`): median SIMD speedup **0.996x** (range 0.956–1.015x); median best-ours vs fastest comparison **1.407x** (range 1.304–1.951x)
- **rev (4096 Int32 elements, ns per sort incl. copy)** (`4096:0`): median SIMD speedup **1.006x** (range 0.976–1.021x); median best-ours vs fastest comparison **3.635x** (range 2.476–3.717x)
- **dups (4096 Int32 elements, ns per sort incl. copy)** (`4096:0`): median SIMD speedup **1.773x** (range 0.969–2.922x); median best-ours vs fastest comparison **1.056x** (range 0.418–1.479x)
- **dups (65536 Int32 elements, ns per sort incl. copy)** (`65536:0`): median SIMD speedup **2.022x** (range 0.963–2.957x); median best-ours vs fastest comparison **0.753x** (range 0.458–1.059x)
- **u32-random (4096 UInt32 elements, ns per sort incl. copy)** (`4096:0`): median SIMD speedup **1.29x** (range 0.866–1.543x); median best-ours vs fastest comparison **1.753x** (range 1.081–2.709x)
- **u32-rev (65536 UInt32 elements, ns per sort incl. copy)** (`65536:0`): median SIMD speedup **0.961x** (range 0.936–1.024x); median best-ours vs fastest comparison **2.619x** (range 1.97–3.328x)

## random (32 Int32 elements, ns per sort incl. copy) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 331.907 | **181.874** | 421.718 | 1.825x | 2.319x |
| windows / wasm | 434.49 | **147.914** | 423.919 | 2.937x | 2.866x |
| windows / wasm-gc | **201.737** | 204.424 | 205.495 | 0.987x | 1.019x |
| windows / js | **289.748** | 318.248 | 406.333 | 0.91x | 1.402x |

## random (4096 Int32 elements, ns per sort incl. copy) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 91799.007 | **67719.596** | 175246.114 | 1.356x | 2.588x |
| windows / wasm | 111124.407 | **74263.506*** | 194314.463* | 1.496x* | 2.617x* |
| windows / wasm-gc | 151392.435 | **150873.027** | 162470.189 | 1.003x | 1.077x |
| windows / js | **212193.374*** | 226443.723* | 231035.639 | 0.937x* | 1.089x* |

## random (65536 Int32 elements, ns per sort incl. copy) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 2675127.288 | **1917454.782** | 4103122.46 | 1.395x | 2.14x |
| windows / wasm | 3120888.172 | **1930799.49*** | 4272982.024 | 1.616x* | 2.213x* |
| windows / wasm-gc | **3966066.577** | 3996727.708 | 4143115.44 | 0.992x | 1.045x |
| windows / js | 5475207.735* | **5044336.3** | 5199542.5 | 1.085x* | 1.031x |

## sorted (65536 Int32 elements, ns per sort incl. copy) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 40880.709 | **40270.158** | 59095.45 | 1.015x | 1.467x |
| windows / wasm | **74437.934** | 74487.891 | 145200.565 | 0.999x | 1.951x |
| windows / wasm-gc | **154160.885** | 161335.279* | 201100.431* | 0.956x* | 1.304x* |
| windows / js | **181465.777** | 182636.573* | 244451.24* | 0.994x* | 1.347x* |

## rev (4096 Int32 elements, ns per sort incl. copy) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 3443.17 | **3431.109** | 12753.484 | 1.004x | 3.717x |
| windows / wasm | 6508.738 | **6372.663** | 23237.547 | 1.021x | 3.646x |
| windows / wasm-gc | **6435.591** | 6591.6* | 23319.551* | 0.976x* | 3.624x* |
| windows / js | 10651.547* | **10571.834*** | 26174.958 | 1.008x* | 2.476x* |

## dups (4096 Int32 elements, ns per sort incl. copy) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 88064.061 | **36188.941** | 50908.882 | 2.433x | 1.407x |
| windows / wasm | 112197.091 | **38391.6** | 56772.852 | 2.922x | 1.479x |
| windows / wasm-gc | 86364.311 | 89101.571* | **36063.488** | 0.969x* | 0.418x |
| windows / js | 145073.498* | 130438.386 | **92071.132*** | 1.112x* | 0.706x* |

## dups (65536 Int32 elements, ns per sort incl. copy) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 2386692.024 | **840680.798** | 851958.361 | 2.839x | 1.013x |
| windows / wasm | 2999177.815 | **1014124.984** | 1074044.731 | 2.957x | 1.059x |
| windows / wasm-gc | 3040780.244* | 2521445.707* | **1153675.983*** | 1.206x* | 0.458x* |
| windows / js | 2967869.357* | 3083243.697* | **1464748.451*** | 0.963x* | 0.494x* |

## u32-random (4096 UInt32 elements, ns per sort incl. copy) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 96723.773 | **64973.064** | 175980.039 | 1.489x | 2.709x |
| windows / wasm | 117243.461* | **75987.135** | 182564.876 | 1.543x* | 2.403x |
| windows / wasm-gc | **149464.539*** | 172641.226* | 164988.576 | 0.866x* | 1.104x* |
| windows / js | 230454.963* | **211012.631** | 228050.379* | 1.092x* | 1.081x* |

## u32-rev (65536 UInt32 elements, ns per sort incl. copy) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 60455.418 | **59018.438** | 196392.547 | 1.024x | 3.328x |
| windows / wasm | **100736.027** | 103463.411 | 318575.635 | 0.974x | 3.162x |
| windows / wasm-gc | **173252.325*** | 182744.361* | 359756.543 | 0.948x* | 2.076x* |
| windows / js | **238397.915** | 254796.804* | 469544.901 | 0.936x* | 1.97x |

## Interpretation and bottleneck notes

**Where block sorting networks shine:** random non-monotonic arrays at medium and large sizes (`random`, `u32-random`), where branchless `V128` compare-exchange stages sort 4 lanes at once with fixed straight-line code and no per-partition allocations, compared with `core`'s introsort (`MutArrayView` slice refcounts and partition tuple allocations on this toolchain). **Why `own-simd` and `own-scalar` coincide on `sorted`/`rev`/`u32-rev`:** `simd=true` runs an `O(n)` scalar monotonic pre-check first (ascending returns immediately; descending reverses in place), so monotonic inputs never enter vector networks; at tiny sizes the extra dispatch hop can cost a few nanoseconds of noise. **Where fixed-work networks can lose to adaptive quicksort:** heavily duplicated bulk keys (`dups`, 16 distinct values). Sorting networks and bottom-up merge do fixed `O(n log(n/b))` merge passes independent of key frequency (and allocate an `O(n)` ping-pong merge buffer across passes), whereas `core` quicksort partitioning skips equal-key runs and isolates 16 distinct values in roughly `O(n log k)` partition work without an `O(n)` merge buffer; sample-adaptive branchy merge reduces but does not eliminate that work difference. On native SSE2 baseline, `i32x4_min_s`/`max_s` lower to compare-plus-logic blends rather than single instructions, and lane permutations avoid `i8x16_shuffle` (which scalarizes into per-byte heap loops without SSSE3) in favor of 64-bit shifts and 32-bit lane packing/rotation, making network stages heavier on native than on linear-memory Wasm. The symmetric `fresh_copy` and `bench.keep` overhead also dilutes ratios at `size = 32`.

## Runners

- windows · 13th Gen Intel(R) Core(TM) i7-13650HX (AMD64) · Node v26.13.1

```text
moon 0.1.20261221 (d34308b 2026-12-21)
moonc v1.0.0-rc3+af7ca5108-nightly (2026-12-20)
moonrun 0.1.20261221 (d34308b 2026-12-21)
```
