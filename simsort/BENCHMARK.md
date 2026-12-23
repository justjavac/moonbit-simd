# SIMD sorting network benchmarks (x86-simd-sort v8.0 adaptation)

Attempt 1 of [CI run 51440265358](https://github.com/justjavac/moonbit-simd/actions/runs/51440265358) measured [e5dcc96](https://github.com/justjavac/moonbit-simd/commit/e5dcc9663b44072b20ac2aee76a2b03cd9718966). Three systems, four backends, and 66 cases per backend (**792 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

Never times sorting an already-sorted array repeatedly: inside every timed callback, `fresh_copy(src)` builds a fresh `Array` copy of the prepared source and then runs the label's sort and `bench.keep(arr)`. `core` is bundled core `Array.sort()` (`fixed_quick_sort` introsort on this toolchain; non-stable like our network sort). Inputs cover random `Int32`/`UInt32`, already-sorted, reverse-sorted, and duplicate-heavy (16 distinct keys) distributions. Latencies are in nanoseconds per timed callback. `simd=false` runs our own scalar insertion + bottom-up merge sort (independent of core sort); `simd=true` on native and linear-memory Wasm runs `V128` `i32x4` block sorting networks plus bottom-up merge after an `O(n)` scalar monotonic pre-check, and scalar code on `wasm-gc`/`js` and below the `min_n` threshold (32 native, 16 wasm).

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: number of Int32 or UInt32 elements sorted per call (each element is 4 bytes; `<size>` is element count, not byte length). `param` means: fixed placeholder 0 for every case (whole array sorted in place on a fresh copy).

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **random (32 Int32 elements, ns per sort incl. copy)** (`32:0`): median SIMD speedup **1.362x** (range 0.931–2.983x); median best-ours vs fastest comparison **1.378x** (range 0.8–3.365x)
- **random (4096 Int32 elements, ns per sort incl. copy)** (`4096:0`): median SIMD speedup **1.127x** (range 0.98–2.891x); median best-ours vs fastest comparison **1.569x** (range 1.09–2.679x)
- **random (65536 Int32 elements, ns per sort incl. copy)** (`65536:0`): median SIMD speedup **1.278x** (range 0.978–1.698x); median best-ours vs fastest comparison **1.252x** (range 0.953–2.785x)
- **sorted (65536 Int32 elements, ns per sort incl. copy)** (`65536:0`): median SIMD speedup **1.007x** (range 0.936–1.219x); median best-ours vs fastest comparison **1.443x** (range 0.976–2.12x)
- **rev (4096 Int32 elements, ns per sort incl. copy)** (`4096:0`): median SIMD speedup **1.019x** (range 0.946–1.114x); median best-ours vs fastest comparison **3.347x** (range 2.431–4.581x)
- **dups (4096 Int32 elements, ns per sort incl. copy)** (`4096:0`): median SIMD speedup **1.053x** (range 0.919–3.208x); median best-ours vs fastest comparison **0.447x** (range 0.272–1.405x)
- **dups (65536 Int32 elements, ns per sort incl. copy)** (`65536:0`): median SIMD speedup **1.244x** (range 0.952–2.967x); median best-ours vs fastest comparison **0.592x** (range 0.463–1.157x)
- **u32-random (4096 UInt32 elements, ns per sort incl. copy)** (`4096:0`): median SIMD speedup **1.122x** (range 0.903–2.801x); median best-ours vs fastest comparison **1.425x** (range 0.895–3.077x)
- **u32-rev (65536 UInt32 elements, ns per sort incl. copy)** (`65536:0`): median SIMD speedup **1.003x** (range 0.967–1.128x); median best-ours vs fastest comparison **2.464x** (range 1.542–4.056x)

## random (32 Int32 elements, ns per sort incl. copy) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 160.62 | **95.348** | 151.999 | 1.685x | 1.594x |
| linux / wasm | 335.957 | **118.633** | 399.259 | 2.832x | 3.365x |
| linux / wasm-gc | **175.504** | 188.411 | 203.756 | 0.931x | 1.161x |
| linux / js | **255.894** | 262.124 | 279.228 | 0.976x | 1.091x |
| macos / native | 305.693* | **102.489*** | 275.072* | 2.983x* | 2.684x* |
| macos / wasm | 585.933 | **201.38*** | 624.856* | 2.91x* | 3.103x* |
| macos / wasm-gc | 473.54* | 455.155* | **364.109*** | 1.04x* | 0.8x* |
| macos / js | **448.352** | 465 | 454.964* | 0.964x | 1.015x* |
| windows / native | 317.345 | **182.243** | 391.273 | 1.741x | 2.147x |
| windows / wasm | 340.613 | **130.887** | 399.689 | 2.602x | 3.054x |
| windows / wasm-gc | **171.36** | 180.288 | 192.289 | 0.95x | 1.122x |
| windows / js | 264.596 | **263.981** | 288.818 | 1.002x | 1.094x |

## random (4096 Int32 elements, ns per sort incl. copy) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 102680.485* | **35521.9** | 72814.361 | 2.891x* | 2.05x |
| linux / wasm | 91235.591 | **65877.557** | 127928.233 | 1.385x | 1.942x |
| linux / wasm-gc | **41915.609** | 42258.503* | 45952.852 | 0.992x* | 1.096x |
| linux / js | 143184.578 | **142023.432** | 154779.941 | 1.008x | 1.09x |
| macos / native | 109010.574 | **65612.453** | 175789.212* | 1.661x | 2.679x* |
| macos / wasm | 186818.344 | **121978.324*** | 259711.016 | 1.532x* | 2.129x* |
| macos / wasm-gc | **168727.027** | 170647.12 | 184087.047 | 0.989x | 1.091x |
| macos / js | **225048.265** | 229528.507 | 270968.058* | 0.98x | 1.204x* |
| windows / native | 80754.736 | **67028.271** | 129671.661 | 1.205x | 1.935x |
| windows / wasm | 91301.282 | **60986.725** | 133746.152 | 1.497x | 2.193x |
| windows / wasm-gc | 46957.765* | **44768.973*** | 53795.314* | 1.049x* | 1.202x* |
| windows / js | **144657.043** | 144763.671* | 158198.92 | 0.999x* | 1.094x |

## random (65536 Int32 elements, ns per sort incl. copy) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 4068906.559* | **2748506.493** | 3881830.924 | 1.48x* | 1.412x |
| linux / wasm | 2494029.514 | **1729474.917*** | 4511408.065 | 1.442x* | 2.609x* |
| linux / wasm-gc | 4217203.865 | **4203706.989** | 4349459.468 | 1.003x | 1.035x |
| linux / js | 4877514.764 | 4985610.444 | **4646164.62** | 0.978x | 0.953x |
| macos / native | 2788331.481* | **1642044.659** | 4397450.867* | 1.698x* | 2.678x* |
| macos / wasm | 4644901.198 | **3229066.209*** | 6459603.878 | 1.438x* | 2x* |
| macos / wasm-gc | 5626604.297* | **4840656.296** | 5282573.199* | 1.162x* | 1.091x* |
| macos / js | 5864935.883 | **5676781.286** | 5955245.182 | 1.033x | 1.049x |
| windows / native | 2432872.345 | **1746249.703** | 4511446.75 | 1.393x | 2.584x |
| windows / wasm | 2564177.325 | **1588389.111** | 4423160.087 | 1.614x | 2.785x |
| windows / wasm-gc | **4060091.78** | 4076191.84 | 4249570.521 | 0.996x | 1.047x |
| windows / js | 4752828.476 | 4833780.071 | **4530148.045** | 0.983x | 0.953x |

## sorted (65536 Int32 elements, ns per sort incl. copy) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 49716.899 | **48800.113** | 54662.406 | 1.019x | 1.12x |
| linux / wasm | **61241.591** | 61620.658 | 115471.414 | 0.994x | 1.886x |
| linux / wasm-gc | **174423.477** | 178341.883 | 242753.092* | 0.978x | 1.392x* |
| linux / js | 370985.586* | **304424.098** | 387399.834 | 1.219x* | 1.273x |
| macos / native | 80768.133* | 79182.643 | **77269.63** | 1.02x* | 0.976x |
| macos / wasm | **145231.813*** | 155200.752* | 307934.957* | 0.936x* | 2.12x* |
| macos / wasm-gc | **158294.09** | 168107.848* | 281306.58* | 0.942x* | 1.777x* |
| macos / js | 276887.531* | **230781.629** | 285490.3 | 1.2x* | 1.237x |
| windows / native | 19348.963 | **19252.021** | 34963.703 | 1.005x | 1.816x |
| windows / wasm | **60620.803** | 61984.884 | 116419.482 | 0.978x | 1.92x |
| windows / wasm-gc | 123453.418* | **120023.499** | 179362.881 | 1.029x* | 1.494x |
| windows / js | 230024.83* | **228005.753** | 299770.69 | 1.009x* | 1.315x |

## rev (4096 Int32 elements, ns per sort incl. copy) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 4482.83* | **4411.634** | 10725.299 | 1.016x* | 2.431x |
| linux / wasm | 5909.391* | **5305.091** | 20115.427 | 1.114x* | 3.792x |
| linux / wasm-gc | **5011.204** | 5129.121 | 21606.088 | 0.977x | 4.312x |
| linux / js | **7869.72** | 7910.753 | 23521.078 | 0.995x | 2.989x |
| macos / native | **6307.617*** | 6668.995* | 17112.689* | 0.946x* | 2.713x* |
| macos / wasm | 12683.343* | **11618.126** | 40871.163 | 1.092x* | 3.518x |
| macos / wasm-gc | 10673.144* | **10093.154** | 30918.736* | 1.057x* | 3.063x* |
| macos / js | 14327.53 | **14307.97** | 36425.003 | 1.001x | 2.546x |
| windows / native | 2347.866 | **2299.032** | 10531.211 | 1.021x | 4.581x |
| windows / wasm | 5457.955 | **5345.881** | 20576.677 | 1.021x | 3.849x |
| windows / wasm-gc | **4980.374** | 4987.456 | 21421.01 | 0.999x | 4.301x |
| windows / js | 7854.138 | **7524.158** | 23901.248* | 1.044x | 3.177x* |

## dups (4096 Int32 elements, ns per sort incl. copy) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 42311.58 | 38889.581 | **15633.959** | 1.088x | 0.402x |
| linux / wasm | 89687.728 | 39557.391 | **20263.043*** | 2.267x | 0.512x* |
| linux / wasm-gc | 42140.116 | 42878.853* | **18310.611** | 0.983x* | 0.435x |
| linux / js | 78886.138 | 79307.897 | **30990.663** | 0.995x | 0.393x |
| macos / native | 99479.066 | 65407.954 | **25918.344*** | 1.521x | 0.396x* |
| macos / wasm | 182611.015 | **56928.618** | 80005.547 | 3.208x | 1.405x |
| macos / wasm-gc | 132477.339* | 144103.288* | **89376.322*** | 0.919x* | 0.675x* |
| macos / js | 153550.529 | 156252.584 | **97966.517*** | 0.983x | 0.638x* |
| windows / native | 77603.475 | 63662.565 | **17303.332** | 1.219x | 0.272x |
| windows / wasm | 90173.713 | 34974.268 | **19969.928** | 2.578x | 0.571x |
| windows / wasm-gc | 41164.195 | 40410.682 | **18591.646** | 1.019x | 0.46x |
| windows / js | 77751.361 | 78087.086 | **30434.519** | 0.996x | 0.391x |

## dups (65536 Int32 elements, ns per sort incl. copy) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1830018.147 | **895882.98*** | 1001243.125 | 2.043x* | 1.118x* |
| linux / wasm | 2570567.164 | **976258.553** | 1031259.173 | 2.633x | 1.056x |
| linux / wasm-gc | 2119774.82 | 2175948.729 | **1160689.239** | 0.974x | 0.548x |
| linux / js | 2745996.396 | 2786098.996 | **1395311.924** | 0.986x | 0.508x |
| macos / native | 3066815.091* | 1924445.487 | **1170845.706*** | 1.594x* | 0.608x* |
| macos / wasm | 4684846.805 | 1579192.613* | **1541484.547** | 2.967x* | 0.976x* |
| macos / wasm-gc | 2520735.807 | 2646624.969* | **1365996.631** | 0.952x* | 0.542x |
| macos / js | 3350950.69 | 3364316.422 | **1550497.945** | 0.996x | 0.463x |
| windows / native | 2400450.159 | 1607953.911 | **1002601.289** | 1.493x | 0.624x |
| windows / wasm | 2550243.2 | **891889.939** | 1032342.673 | 2.859x | 1.157x |
| windows / wasm-gc | 1982353.049 | 2011674.558 | **1140059.222** | 0.985x | 0.575x |
| windows / js | 2737792.614 | 2756434.139 | **1314902.539** | 0.993x | 0.48x |

## u32-random (4096 UInt32 elements, ns per sort incl. copy) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 103039.069 | **36781.668** | 57254.541 | 2.801x | 1.557x |
| linux / wasm | 91806.321 | **63634.549** | 116900.356 | 1.443x | 1.837x |
| linux / wasm-gc | **44322.997*** | 45522.299* | 45640.673 | 0.974x* | 1.03x* |
| linux / js | 142248.367 | 133334.369 | **126759.767** | 1.067x | 0.951x |
| macos / native | 127327.384* | **75155.196*** | 231271.06* | 1.694x* | 3.077x* |
| macos / wasm | 199357.856* | **113919.165*** | 239716.026 | 1.75x* | 2.104x* |
| macos / wasm-gc | 162556.234 | **160145.784*** | 207095.609* | 1.015x* | 1.293x* |
| macos / js | 236450.004 | 237122.409 | **227452.53** | 0.997x | 0.962x |
| windows / native | 77096.708 | **65549.943** | 127063.111 | 1.176x | 1.938x |
| windows / wasm | 93179.973 | **62753.367** | 133219.354* | 1.485x | 2.123x* |
| windows / wasm-gc | **40612.787** | 44951.873* | 49253.935 | 0.903x* | 1.213x |
| windows / js | 141044.753 | 142798.71 | **126185.864** | 0.988x | 0.895x |

## u32-rev (65536 UInt32 elements, ns per sort incl. copy) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **70291.96** | 71248.268 | 167974.724 | 0.987x | 2.39x |
| linux / wasm | 87321.762 | **87286.532** | 258780.568 | 1x | 2.965x |
| linux / wasm-gc | **185552.642** | 191828.474 | 348417.038 | 0.967x | 1.878x |
| linux / js | 384134.208 | **381697.75** | 588713.811 | 1.006x | 1.542x |
| macos / native | 127760.563* | **113219.804*** | 316204.027* | 1.128x* | 2.793x* |
| macos / wasm | 169918.598 | **164335.443** | 526522.349* | 1.034x | 3.204x* |
| macos / wasm-gc | **173114.484** | 173515.191 | 439447.704 | 0.998x | 2.538x |
| macos / js | 429659.025 | **409562.49** | 720626.306 | 1.049x | 1.76x |
| windows / native | 34224.455 | **34220.406** | 138808.426 | 1x | 4.056x |
| windows / wasm | 89561.04* | **86339.297** | 258867.077 | 1.037x* | 2.998x |
| windows / wasm-gc | 136179.314 | **134704.171** | 298763.26 | 1.011x | 2.218x |
| windows / js | **295282.123** | 303670.188 | 485078.277 | 0.972x | 1.643x |

## Interpretation and bottleneck notes

**Where block sorting networks win:** random non-monotonic arrays (`random`, `u32-random`), where straight-line `V128` compare-exchange stages sort blocks without per-partition allocations, beating `core`'s introsort on native and linear-memory `wasm` (CI `best-ours` vs `core` medians on random 4K/64K: ~2.05–2.58x native, ~2.13–2.61x `wasm`). On `wasm-gc`/`js` sorting is scalar fallback (`SIMD/scalar` ~1.0x, `best-ours` vs `core` ~0.95–1.1x on random). **Why `sorted`/`rev` have `SIMD/scalar` ~1.0x:** `simd=true` runs an `O(n)` scalar monotonic pre-check first (ascending returns immediately; descending reverses in place), so monotonic inputs never enter vector networks (and still beat `core` on many environments via the fast scalar pre-check). **Where `simsort` loses to `core` (`dups` duplicate-heavy workloads):** on `dups` (16 distinct keys), CI `best-ours` vs `core` medians are ~0.40x native at 4K and ~0.62x at 64K, ~0.57x/~1.06x on `wasm` (4K/64K), and ~0.39–0.55x on `wasm-gc`/`js` — slower than `core` introsort on duplicate-heavy inputs despite good SIMD speedup over `own-scalar` on native/`wasm` (~1.2–1.6x native, ~2.6–2.9x `wasm`). Cause: sorting networks plus bottom-up merge perform fixed `O(n log(n/b))` work and allocate/traverse an `O(n)` ping-pong merge buffer regardless of key multiplicity, whereas quicksort partitioning skips equal keys and isolates only 16 distinct values in roughly `O(n log 16)` partition work with no `O(n)` merge buffer; sample-adaptive branchy merge and heavier native SSE2 `min_s`/`max_s` emulation and non-shuffle permutes reduce but do not close that gap. The symmetric `fresh_copy` + `bench.keep` timed overhead also dilutes ratios at `size = 32`.

## Runners

- linux · AMD EPYC 9V45 96-Core Processor (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · AMD EPYC 9V45 96-Core Processor                 (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
