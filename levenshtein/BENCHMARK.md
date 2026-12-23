# Levenshtein edit distance benchmarks (RapidFuzz 4.0.1 port)

Attempt 1 of [CI run 51454084731](https://github.com/justjavac/moonbit-simd/actions/runs/51454084731) measured [e5dcc96](https://github.com/justjavac/moonbit-simd/commit/e5dcc9663b44072b20ac2aee76a2b03cd9718966). Three systems, four backends, and 45 cases per backend (**540 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

Both `distance` and `distance_within` count edits in UTF-16 code units, matching `moonbitlang/core/diff` `edit_distance_str` / `edit_distance_str_within` semantics (so astral emoji count as 2 code units, unlike Python RapidFuzz code-point `str` distance — BMP-only strings agree with Python RapidFuzz, which was used as an offline oracle). Every label receives the exact same borrowed `StringView` pair prepared outside timing with zero input conversion. Expected results come from an independent textbook full-matrix Wagner-Fischer DP and are checked with `assert_eq` before timing. Latency tables report nanoseconds per call.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: max(a.length(), b.length()) in UTF-16 code units of the prepared pair (a deterministic length after generated insertions/deletions, not necessarily the nominal label size). `param` means: 0 for `dist-*` workloads; `max_distance` threshold for `within-*` workloads. Distances and lengths are in UTF-16 code units, not Unicode code points or bytes.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **dist-ascii-16 (16 UTF-16 code units, ns)** (`16:0`): median SIMD speedup **0.99x** (range 0.864–1.35x); median best-ours vs fastest comparison **3.423x** (range 0.528–6.512x)
- **dist-ascii-64 (65 UTF-16 code units, ns)** (`65:0`): median SIMD speedup **0.997x** (range 0.884–1.022x); median best-ours vs fastest comparison **25.946x** (range 3.02–49.48x)
- **dist-ascii-512 (516 UTF-16 code units, ns)** (`516:0`): median SIMD speedup **0.938x** (range 0.549–1.008x); median best-ours vs fastest comparison **57.376x** (range 3.259–141.49x)
- **dist-ascii-2k (2066 UTF-16 code units, ns)** (`2066:0`): median SIMD speedup **0.902x** (range 0.431–1.029x); median best-ours vs fastest comparison **60.987x** (range 3.622–111.496x)
- **dist-mixed-64 (70 UTF-16 code units, ns)** (`70:0`): median SIMD speedup **1.004x** (range 0.887–1.021x); median best-ours vs fastest comparison **16.88x** (range 2.628–30.74x)
- **dist-cjk-512 (512 UTF-16 code units, ns)** (`512:0`): median SIMD speedup **0.993x** (range 0.481–1.057x); median best-ours vs fastest comparison **47.419x** (range 2.99–104.873x)
- **within-far-2k (2048 code units, max_distance 20, ns)** (`2048:20`): median SIMD speedup **1.003x** (range 0.962–1.159x); median best-ours vs fastest comparison **0.95x** (range 0.246–1.712x)
- **within-wide-512 (512 code units, max_distance 40, ns)** (`512:40`): median SIMD speedup **0.986x** (range 0.629–2.177x); median best-ours vs fastest comparison **11.342x** (range 0.627–15.673x)

## dist-ascii-16 (16 UTF-16 code units, ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **116.157** | 119.052 | 408.654 | 0.976x | 3.518x |
| linux / wasm | **159.863** | 185.043 | 924.482 | 0.864x | 5.783x |
| linux / wasm-gc | 124.453 | **122.955** | 355.36 | 1.012x | 2.89x |
| linux / js | 1763.924 | 1681.236 | **942.9** | 1.049x | 0.561x |
| macos / native | 111.654* | **97.937*** | 350.016* | 1.14x* | 3.574x* |
| macos / wasm | **221.339*** | 222.477* | 1139.93* | 0.995x* | 5.15x* |
| macos / wasm-gc | 176.492* | **130.761*** | 435.133* | 1.35x* | 3.328x* |
| macos / js | 1690.425* | 1751.582* | **1008.235*** | 0.965x* | 0.596x* |
| windows / native | **171.557** | 174.19 | 627.275 | 0.985x | 3.656x |
| windows / wasm | **137.359** | 141.63 | 894.514 | 0.97x | 6.512x |
| windows / wasm-gc | **120.948** | 122.772 | 316.922 | 0.985x | 2.62x |
| windows / js | 1541.364 | 1546.335* | **813.375** | 0.997x* | 0.528x |

## dist-ascii-64 (65 UTF-16 code units, ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 381.379 | **380.947** | 9914.881 | 1.001x | 26.027x |
| linux / wasm | **459.044** | 492.734 | 21847.108 | 0.932x | 47.593x |
| linux / wasm-gc | 388.778 | **386.389** | 9993.692 | 1.006x | 25.864x |
| linux / js | **7784.86** | 7810.056 | 23513.453 | 0.997x | 3.02x |
| macos / native | **393.917*** | 405.987* | 8947.343* | 0.97x* | 22.714x* |
| macos / wasm | **598.64*** | 600.361* | 25444.071* | 0.997x* | 42.503x* |
| macos / wasm-gc | **464.537*** | 525.458* | 13225.307* | 0.884x* | 28.47x* |
| macos / js | **7721.998*** | 8403.344* | 27034.902* | 0.919x* | 3.501x* |
| windows / native | 440.109 | **434.723** | 11478.28 | 1.012x | 26.404x |
| windows / wasm | **433.043** | 437.067 | 21427.11 | 0.991x | 49.48x |
| windows / wasm-gc | 418.649 | **409.612** | 7905.951 | 1.022x | 19.301x |
| windows / js | 6909.788 | **6866.127** | 21061.355 | 1.006x | 3.067x |

## dist-ascii-512 (516 UTF-16 code units, ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **13462.579** | 14807.404 | 807839.148 | 0.909x | 60.006x |
| linux / wasm | **24906.822** | 24926.274 | 1759854.995 | 0.999x | 70.658x |
| linux / wasm-gc | 18282.234 | **18256.025** | 821932.62 | 1.001x | 45.023x |
| linux / js | 534846.119 | **530641.609** | 1865433.593 | 1.008x | 3.515x |
| macos / native | **14282.006*** | 19971.186* | 744796.353* | 0.715x* | 52.149x* |
| macos / wasm | **17649.811*** | 32147.214* | 2497273.386* | 0.549x* | 141.49x* |
| macos / wasm-gc | **18137.652*** | 19736.434* | 1077463.231* | 0.919x* | 59.405x* |
| macos / js | **439687.672*** | 447888.697* | 1777261.699 | 0.982x* | 4.042x* |
| windows / native | **13351.293** | 18223.857 | 875475.243 | 0.733x | 65.572x |
| windows / wasm | **17763.243** | 25106.155 | 1757646 | 0.708x | 98.948x |
| windows / wasm-gc | **14089.873** | 14152.21 | 779843.703 | 0.996x | 55.348x |
| windows / js | **520158.034** | 543753.393* | 1695021.967 | 0.957x* | 3.259x |

## dist-ascii-2k (2066 UTF-16 code units, ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **193204.483** | 239044.778 | 13220190.278 | 0.808x | 68.426x |
| linux / wasm | **387163.077** | 422969.713 | 28982900.768 | 0.915x | 74.86x |
| linux / wasm-gc | 294274.317 | **293184.458** | 13528234.736 | 1.004x | 46.142x |
| linux / js | 8394893.895 | **8156519.152** | 30398459.473 | 1.029x | 3.727x |
| macos / native | **296856.523*** | 452271.932 | 12163971.581* | 0.656x* | 40.976x* |
| macos / wasm | **315242.086*** | 731943.381 | 35148141.446* | 0.431x* | 111.496x* |
| macos / wasm-gc | 286668.692* | **285145.071*** | 20257751.179* | 1.005x* | 71.044x* |
| macos / js | **6933382.037** | 7793714.494* | 25964102.896 | 0.89x* | 3.745x |
| windows / native | **220844.549** | 303893.08 | 14429507.714 | 0.727x | 65.338x |
| windows / wasm | **301029.494** | 419544.046 | 28881388 | 0.718x | 95.942x |
| windows / wasm-gc | 227510.5 | **227399.125** | 12878803.812 | 1x | 56.635x |
| windows / js | 7666795.654 | **7624535.036** | 27619391.25 | 1.006x | 3.622x |

## dist-mixed-64 (70 UTF-16 code units, ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 426.864 | **418.177** | 8721.488 | 1.021x | 20.856x |
| linux / wasm | 705.913 | **704.792** | 19241.322 | 1.002x | 27.301x |
| linux / wasm-gc | 547.942 | **543.344** | 9108.452 | 1.008x | 16.764x |
| linux / js | **7807.312** | 7854.062 | 20513.775 | 0.994x | 2.628x |
| macos / native | **504.432*** | 513.902* | 8600.898* | 0.982x* | 17.051x* |
| macos / wasm | **840.295*** | 947.869* | 23917.193* | 0.887x* | 28.463x* |
| macos / wasm-gc | **732.032*** | 756.289* | 10598.778* | 0.968x* | 14.479x* |
| macos / js | **6304.809*** | 6986.809* | 22503.548* | 0.902x* | 3.569x* |
| windows / native | 602.595 | **593.554** | 10088.352 | 1.015x | 16.997x |
| windows / wasm | 621.345 | **617.12** | 18970.543 | 1.007x | 30.74x |
| windows / wasm-gc | 513.353 | **510.501** | 6880.795 | 1.006x | 13.479x |
| windows / js | 7421.367 | **7320.528** | 19320.193 | 1.014x | 2.639x |

## dist-cjk-512 (512 UTF-16 code units, ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **13142.708** | 14379.223 | 657469.245 | 0.914x | 50.025x |
| linux / wasm | **24910.474** | 25093.518 | 1445951.199 | 0.993x | 58.046x |
| linux / wasm-gc | **18627.024** | 18741.724 | 699610.009 | 0.994x | 37.559x |
| linux / js | **467841.461** | 470307.413 | 1564165.365 | 0.995x | 3.343x |
| macos / native | **14075.946*** | 18980.43* | 643461.27* | 0.742x* | 45.714x* |
| macos / wasm | **18275.32*** | 37968.535* | 1916591.864* | 0.481x* | 104.873x* |
| macos / wasm-gc | 19929.06* | **18854.043*** | 775959.808* | 1.057x* | 41.156x* |
| macos / js | 363101.476* | **346767.011** | 1597215.264 | 1.047x* | 4.606x |
| windows / native | **13800.596** | 17960.937 | 715858.525 | 0.768x | 51.872x |
| windows / wasm | **18602.739** | 25293.947 | 1424989.371 | 0.735x | 76.601x |
| windows / wasm-gc | **14461.199** | 14468.831 | 710403.911 | 0.999x | 49.125x |
| windows / js | 499102.987 | **497001.595** | 1486124.153 | 1.004x | 2.99x |

## within-far-2k (2048 code units, max_distance 20, ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 5394.099 | 5375.523 | **5171.214** | 1.003x | 0.962x |
| linux / wasm | **5010.863** | 5208.228* | 8057.288 | 0.962x* | 1.608x |
| linux / wasm-gc | 5513.247 | 5496.1 | **5122.49** | 1.003x | 0.932x |
| linux / js | 62697.879 | 62536.046 | **16852.639** | 1.003x | 0.269x |
| macos / native | 4190.935* | **3634.492** | 4776.782* | 1.153x* | 1.314x* |
| macos / wasm | **6879.235*** | 6957.016* | 9185.33 | 0.989x* | 1.335x* |
| macos / wasm-gc | 8280.278* | 7142.544* | **6697.877*** | 1.159x* | 0.938x* |
| macos / js | 56320.969* | 52261.658 | **14342.59*** | 1.078x* | 0.274x* |
| windows / native | 4275.682 | **4222.41** | 4904.574 | 1.013x | 1.162x |
| windows / wasm | 4579.702 | **4527.079** | 7748.227 | 1.012x | 1.712x |
| windows / wasm-gc | 5992.887 | 6019.296 | **5146.162** | 0.996x | 0.859x |
| windows / js | 65077.049 | 66496.708* | **15982.938** | 0.979x* | 0.246x |

## within-wide-512 (512 code units, max_distance 40, ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **13134.028** | 14242.019 | 150182.977 | 0.922x | 11.435x |
| linux / wasm | 31388.901 | **24361.985** | 259496.161 | 1.288x | 10.652x |
| linux / wasm-gc | 18176.227 | **18034.944** | 168704.381 | 1.008x | 9.354x |
| linux / js | 505005.063 | 505625.304 | **331897.527** | 0.999x | 0.657x |
| macos / native | **13524.424*** | 18123.454* | 200760.247* | 0.746x* | 14.844x* |
| macos / wasm | **17743.766*** | 28211.826* | 278095.425* | 0.629x* | 15.673x* |
| macos / wasm-gc | **15806.7** | 16162.572* | 192000.791* | 0.978x* | 12.147x* |
| macos / js | 893395.13* | 410455.739* | **340456.851*** | 2.177x* | 0.829x* |
| windows / native | **13040.013** | 17745.145 | 160554.588 | 0.735x | 12.312x |
| windows / wasm | **17369.856** | 24467.446 | 258233.118 | 0.71x | 14.867x |
| windows / wasm-gc | 13884.273 | **13838.442** | 155679.075 | 1.003x | 11.25x |
| windows / js | 529849.516 | 533301.285 | **332159.743** | 0.994x | 0.627x |

## Interpretation and bottleneck notes

Bit-parallel Myers (both scalar `UInt64` SWAR and `V128` `i64x2`) processes 64 pattern positions per word step and scales as `O(n * ceil(m/64))` word steps after common affix trimming, whereas core `edit_distance_str` uses an `O(n * m)` scalar two-row dynamic-programming loop — giving large wins over `core` on unbounded `dist-*` workloads (CI best-ours vs `core` medians: ~60–65x native, ~96–99x linear-memory `wasm`, ~55–57x `wasm-gc` on 512/2066-unit strings, and ~3.5x on `js`). Bounded `small_band` for `1 <= max_distance <= 31` runs in one `UInt64` word with early bail-out on both `simd=false` and `simd=true`, so `k <= 31` workloads share the inner loop (`SIMD/scalar` ~1.0x). **Weak SIMD multi-word (`m > 64` or `k >= 32`):** `own-simd` multi-word `V128` `i64x2` Myers runs at ~0.71–0.73x of our own scalar `UInt64` SWAR Myers on BOTH native and linear-memory `wasm` in CI (`dist-ascii-512`/`2k` medians, case ranges roughly 0.43–1.0), so `own-simd` is slower than `own-scalar` even though it still beats `core` DP. Cause: lane 1 of a vector holds the next sequential block of the *same* string, whose bit-0 input depends on lane 0's bit-63 carry from the same text column; resolving that cross-lane carry in SIMD needs two-stage `D0` evaluation per vector pair, roughly doubling the serial carry chain per 128 pattern bits while cross-lane `i64x2` moves and vector loads/stores add shuffling overhead compared with scalar `UInt64` registers. Upstream RapidFuzz uses SIMD lanes to process independent string pairs in parallel for batch APIs rather than adjacent words of one string; `simd=false` is the measured faster single-pair multi-word choice on vector backends (`wasm-gc`/`js` are scalar on all paths). **Weak `within-far-2k` on JS and `wasm-gc`:** for far over-threshold strings (distance >> k=20), `core` banded DP exits early via its row-minimum bound without building a Myers pattern bitmask table, whereas ours still builds the pattern table and/or scans; on `js` best-ours vs `core` median is ~0.27x (and `within-wide-512` at k=40 is ~0.66x on `js`, ~0.93x on `wasm-gc`) because pure MoonBit pattern packing, word loops, and JS `String` code-unit indexing cost more than core's tight early-exiting loop before core's `O(n*m)` DP cost dominates.

## Runners

- linux · AMD EPYC 7763 64-Core Processor (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · INTEL(R) XEON(R) PLATINUM 8573C (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
