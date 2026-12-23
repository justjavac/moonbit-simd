# SwissTable hash map benchmarks (hashbrown 0.17.2 port)

Attempt 1 of [CI run 51448402863](https://github.com/justjavac/moonbit-simd/actions/runs/51448402863) measured [e5dcc96](https://github.com/justjavac/moonbit-simd/commit/e5dcc9663b44072b20ac2aee76a2b03cd9718966). Three systems, four backends, and 48 cases per backend (**576 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

All labels use `Int` (`own-*` and `core` key type `Int32`/`Int`), prebuilt `String` keys for `str-*` (no string construction inside timed callbacks), and prebuilt `BenchCollKey` (`hash = id % 16`, only 16 distinct hashes over 1024 distinct keys) for `collide-*`. Lookup cases build maps outside timing and time one `get` or `contains` call (core `@bench` repeats closures many times per batch, so steady-state per-call latency is measured). Build and `int-mixed` cases construct a fresh map inside every timed callback with capacity hint `n`, insert the prepared `n` pairs (and remove `n/4` for `int-mixed`), and keep the map via `bench.keep`. Both our map at 7/8 growth budget and core at 50% load policy allocate `2N` buckets for the power-of-two `N` values used here, so neither grows during the `N` timed inserts. Units are nanoseconds per timed callback invocation (not throughput in GiB/s).

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: key count N (map cardinality of prebuilt maps for lookup cases; number of inserted keys for build/mixed cases — `int-mixed` removes N/4 keys after inserting N). `param` means: fixed placeholder 0 for all cases; the scenario (key type, collision pattern, operation) is encoded in the workload label.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **int-hit (N 64 keys, ns per operation/call)** (`64:0`): median SIMD speedup **0.983x** (range 0.768–1.99x); median best-ours vs fastest comparison **0.735x** (range 0.489–1.486x)
- **int-miss (N 16384 keys, ns per operation/call)** (`16384:0`): median SIMD speedup **1.13x** (range 0.961–3.278x); median best-ours vs fastest comparison **0.74x** (range 0.324–1.063x)
- **int-contains (N 16384 keys, ns per operation/call)** (`16384:0`): median SIMD speedup **1.179x** (range 0.991–2.047x); median best-ours vs fastest comparison **0.864x** (range 0.502–1.176x)
- **int-build (N 64 keys, ns per operation/call)** (`64:0`): median SIMD speedup **1.113x** (range 0.84–2.073x); median best-ours vs fastest comparison **0.444x** (range 0.184–0.844x)
- **int-build (N 16384 keys, ns per operation/call)** (`16384:0`): median SIMD speedup **1.199x** (range 0.942–4.4x); median best-ours vs fastest comparison **0.479x** (range 0.173–1.06x)
- **collide-hit (N 1024 keys, ns per operation/call)** (`1024:0`): median SIMD speedup **1.08x** (range 0.915–1.844x); median best-ours vs fastest comparison **5.402x** (range 1.636–11.256x)
- **collide-build (N 1024 keys, ns per operation/call)** (`1024:0`): median SIMD speedup **1.09x** (range 0.898–1.912x); median best-ours vs fastest comparison **5.533x** (range 1.836–10.541x)
- **str-build (N 16384 keys, ns per operation/call)** (`16384:0`): median SIMD speedup **1.299x** (range 0.973–2.837x); median best-ours vs fastest comparison **0.722x** (range 0.29–1.134x)

## int-hit (N 64 keys, ns per operation/call) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 25.517 | 12.82 | **9.646** | 1.99x | 0.752x |
| linux / wasm | 47.481 | 33.137 | **26.68** | 1.433x | 0.805x |
| linux / wasm-gc | 22.638 | 24.134 | **14.057** | 0.938x | 0.621x |
| linux / js | 23.817 | 30.225 | **15.87** | 0.788x | 0.666x |
| macos / native | 19.034* | **12.179*** | 18.1* | 1.563x* | 1.486x* |
| macos / wasm | 47.676* | 50.796* | **41.761*** | 0.939x* | 0.876x* |
| macos / wasm-gc | 32.998* | 42.971* | **16.131*** | 0.768x* | 0.489x* |
| macos / js | 36.945* | 42.383* | **24.877*** | 0.872x* | 0.673x* |
| windows / native | 53.642 | 49.029 | **46.294** | 1.094x | 0.944x |
| windows / wasm | 49.645 | 33.982 | **27.802** | 1.461x | 0.818x |
| windows / wasm-gc | 28.657 | 30.634 | **18.97** | 0.935x | 0.662x |
| windows / js | 40.118* | 39.079 | **28.069*** | 1.027x* | 0.718x* |

## int-miss (N 16384 keys, ns per operation/call) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 38.442 | 11.728 | **9.094** | 3.278x | 0.775x |
| linux / wasm | 63.152 | 32.953 | **25.643** | 1.916x | 0.778x |
| linux / wasm-gc | 32.799 | 31.77 | **13.41** | 1.032x | 0.422x |
| linux / js | 41.463 | 42.157 | **16.015** | 0.984x | 0.386x |
| macos / native | 29.441 | 11.329 | **8.12** | 2.599x | 0.717x |
| macos / wasm | 81.586* | 56.286* | **52.556*** | 1.45x* | 0.934x* |
| macos / wasm-gc | 47.765* | 45.553* | **34.753*** | 1.049x* | 0.763x* |
| macos / js | 65.443* | 66.311* | **21.214*** | 0.987x* | 0.324x* |
| windows / native | 58.2 | **48.037** | 51.045 | 1.212x | 1.063x |
| windows / wasm | 71.244 | 34.271 | **27.774** | 2.079x | 0.81x |
| windows / wasm-gc | 40.898 | 41.563 | **18.415** | 0.984x | 0.45x |
| windows / js | 60.242 | 62.7* | **25.582** | 0.961x* | 0.425x |

## int-contains (N 16384 keys, ns per operation/call) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 24.779 | 12.108 | **11.1*** | 2.047x | 0.917x* |
| linux / wasm | 46.813 | 32.579 | **28.962** | 1.437x | 0.889x |
| linux / wasm-gc | 24.532 | 24.591 | **15.558** | 0.998x | 0.634x |
| linux / js | 26.98 | 26.661 | **13.373** | 1.012x | 0.502x |
| macos / native | 17.505* | **12.963*** | 15.249* | 1.35x* | 1.176x* |
| macos / wasm | 60.27* | 53.299* | **48.204*** | 1.131x* | 0.904x* |
| macos / wasm-gc | 37.267* | 28.756* | **17.401*** | 1.296x* | 0.605x* |
| macos / js | 30.648* | 24.989* | **20.987*** | 1.226x* | 0.84x* |
| windows / native | 55.639 | 50.421 | **45.573** | 1.103x | 0.904x |
| windows / wasm | 52.168* | **32.898** | 33.17 | 1.586x* | 1.008x |
| windows / wasm-gc | 33.204* | 31.387 | **20.768** | 1.058x* | 0.662x |
| windows / js | 32.139 | 32.418 | **18.269** | 0.991x | 0.568x |

## int-build (N 64 keys, ns per operation/call) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 2924.325 | 1410.921 | **824.307** | 2.073x | 0.584x |
| linux / wasm | 6151.472 | 3399.922 | **2687.868** | 1.809x | 0.791x |
| linux / wasm-gc | 2978.894 | 2932.926 | **551.247** | 1.016x | 0.188x |
| linux / js | 3805.738 | 3807.605 | **1052.492** | 1x | 0.277x |
| macos / native | 3070.844* | 1970.477* | **1366.295*** | 1.558x* | 0.693x* |
| macos / wasm | 9355.727* | 7142.804* | **4395.263*** | 1.31x* | 0.615x* |
| macos / wasm-gc | 4385.432* | 4079.017 | **749.732*** | 1.075x* | 0.184x* |
| macos / js | 4932.38* | 5869.012* | **1497.005*** | 0.84x* | 0.304x* |
| windows / native | 4572.865 | 3972.005 | **3353.43*** | 1.151x | 0.844x* |
| windows / wasm | 7442.527 | 4120.697 | **3294.18** | 1.806x | 0.799x |
| windows / wasm-gc | 3602.011 | 3578.139 | **714.662** | 1.007x | 0.2x |
| windows / js | 5168.533 | 5179.969 | **1482.976** | 0.998x | 0.287x |

## int-build (N 16384 keys, ns per operation/call) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1794801.391 | 407889.101 | **381573.795** | 4.4x | 0.935x |
| linux / wasm | 1814233.879 | 1092814.085 | **1042016.17** | 1.66x | 0.954x |
| linux / wasm-gc | 1927597.087 | 1885698.735 | **358539.129*** | 1.022x | 0.19x* |
| linux / js | 2071760.802* | 1999709.535 | **556653.335** | 1.036x* | 0.278x |
| macos / native | 1262430.354* | **572984.592*** | 607442.89* | 2.203x* | 1.06x* |
| macos / wasm | 3001811.059* | 2285962.214* | **1554494.124*** | 1.313x* | 0.68x* |
| macos / wasm-gc | 2608438.305* | 2769843.248* | **482268.845*** | 0.942x* | 0.185x* |
| macos / js | 3115294.58* | 2869013.903* | **711687.104*** | 1.086x* | 0.248x* |
| windows / native | 2440448.06 | 1129388.029 | **1124010.781** | 2.161x | 0.995x |
| windows / wasm | 2089889.745 | 1308249.139 | **1265997.894** | 1.597x | 0.968x |
| windows / wasm-gc | 2374234.273 | 2277049.395 | **394097.433** | 1.043x | 0.173x |
| windows / js | 2596497.338* | 2568464.288* | **674047.805** | 1.011x* | 0.262x* |

## collide-hit (N 1024 keys, ns per operation/call) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 64.493 | **34.978** | 393.721 | 1.844x | 11.256x |
| linux / wasm | 113.542 | **75.251** | 804.648 | 1.509x | 10.693x |
| linux / wasm-gc | 76.636 | **74.611** | 258.721 | 1.027x | 3.468x |
| linux / js | **82.587** | 85.685 | 373.034 | 0.964x | 4.517x |
| macos / native | **64.418*** | 70.412* | 568.02* | 0.915x* | 8.818x* |
| macos / wasm | 195.566* | **161.62*** | 1022.438* | 1.21x* | 6.326x* |
| macos / wasm-gc | 296.417* | **284.694*** | 465.806* | 1.041x* | 1.636x* |
| macos / js | 169.474* | **144.979*** | 640.333* | 1.169x* | 4.417x* |
| windows / native | 90.306* | **80.728** | 465.038 | 1.119x* | 5.761x |
| windows / wasm | 136.065* | **84.768** | 764.924 | 1.605x* | 9.024x |
| windows / wasm-gc | **90.662** | 91.968 | 292.093 | 0.986x | 3.222x |
| windows / js | 102.247 | **98.648** | 497.57 | 1.036x | 5.044x |

## collide-build (N 1024 keys, ns per operation/call) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 117050.192 | **61212.347** | 645223.428 | 1.912x | 10.541x |
| linux / wasm | 206801.51 | **121678.54** | 1036282.7 | 1.7x | 8.517x |
| linux / wasm-gc | **119935.569** | 120035.794 | 551962.33 | 0.999x | 4.602x |
| linux / js | 150581.449 | **148450.405** | 732505.341 | 1.014x | 4.934x |
| macos / native | 127189.112* | **95750.782*** | 807424.78* | 1.328x* | 8.433x* |
| macos / wasm | 381087.891* | **272837.668*** | 1672702.077 | 1.397x* | 6.131x* |
| macos / wasm-gc | 462891.939* | **455088.423*** | 835563.42* | 1.017x* | 1.836x* |
| macos / js | **222288.253*** | 247403.23* | 1059145.407* | 0.898x* | 4.765x* |
| windows / native | 142760.078 | **122698.787** | 797367.382 | 1.164x | 6.499x |
| windows / wasm | 238103.38 | **142080.462*** | 1353640.904 | 1.676x* | 9.527x* |
| windows / wasm-gc | 145048.148 | **143929.207** | 683660.632 | 1.008x | 4.75x |
| windows / js | 179304.856 | **176624.306** | 857977.735 | 1.015x | 4.858x |

## str-build (N 16384 keys, ns per operation/call) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 2566471.394 | **904555.412** | 943944.437 | 2.837x | 1.044x |
| linux / wasm | 2439905.496 | 1643584.937 | **1613779.172** | 1.485x | 0.982x |
| linux / wasm-gc | 2411341.226 | 2410647.676 | **815316.933** | 1x | 0.338x |
| linux / js | 2603821.72* | 2566053.578* | **1184514.133*** | 1.015x* | 0.462x* |
| macos / native | 2478674.287* | **1402391.983*** | 1590389.845* | 1.767x* | 1.134x* |
| macos / wasm | 4821594.392* | 2968545.694* | **2914399.32*** | 1.624x* | 0.982x* |
| macos / wasm-gc | 3932253.445* | 3870456.415* | **1123612.374*** | 1.016x* | 0.29x* |
| macos / js | 4265654.829* | 3831476.947* | **1372925.738** | 1.113x* | 0.358x* |
| windows / native | 3258759.839 | **1884848.852** | 1972259.208 | 1.729x | 1.046x |
| windows / wasm | 2933696.973* | **1915069.8** | 1931124.135 | 1.532x* | 1.008x |
| windows / wasm-gc | 2902212.543 | 2960855.057 | **876731.28** | 0.98x | 0.302x |
| windows / js | 3362065.871* | 3455091.839* | **1437457.38** | 0.973x* | 0.428x* |

## Interpretation and bottleneck notes

Separate **SIMD group matching vs our own scalar group loop** (`own-simd` vs `own-scalar`) from **SwissTable layout vs core `HashMap`** (`own-*` vs `core`): vector group matchers compute 16-bit `match_byte` and `match_empty_or_deleted` masks in a few vector ops, beating our scalar 16-byte group loop on multi-group scans (CI `SIMD/scalar` medians on native: ~2.2x `int-build` 16K, ~2.6x `int-miss` 16K, ~1.3–1.6x lookups; `wasm` ~1.4–1.9x). On non-SIMD `wasm-gc`/`js` group operations run scalar paths (`SIMD/scalar` ~1.0x on builds). **Strong collision resistance:** under forced 16-bucket collisions (`collide-*`, `hash = id % 16`), SwissTable's 1-byte tags, cluster skipping via triangular `probe_seq`, and flat probing beat core's Robin Hood linear-cluster shifting (`best-ours` vs `core` medians ~8.8x native, ~9.0x `wasm`, ~3.2x `wasm-gc`, ~4.5x `js` on `collide-hit`). **Weak cases against `core` on uniform keys and non-SIMD builds:** uniform `int-*` lookups and 16K builds on native/`wasm` tie or trail `core` (native `int-hit` 16K ~0.85x, `int-miss` 16K ~0.78x, `int-build` 16K ~1.00x; `wasm` ~0.91–0.98x), and `wasm-gc`/`js` `int-build` 16K medians drop to ~0.18x/~0.26x of `core` (`int-miss` ~0.45x/~0.39x). Causes: (1) core stores full 32-bit `hash` and `psl` in one `Entry` object and compares full hashes with Robin Hood `i > entry.psl` early miss termination, reaching key/value through the `Entry` pointer already loaded; ours probes `ctrl` bytes then chases a separate `slots` pointer into a heap-allocated `Some((k, v))` tuple per stored entry and wraps hits in `Some(value)`; (2) storing only 7-bit tags means resize rehashing recomputes hashes from keys instead of reusing cached full hashes, and rehash cost dominates 16K builds on `wasm-gc`/`js` where vector probing does not offset it; (3) on `N=64` most inserts land in group 0 so group-mask setup overhead dominates. Benchmark keys (`Int`, `String`, `BenchCollKey`) all use allocation-free `hash` overrides.

## Runners

- linux · AMD EPYC 9V74 80-Core Processor (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · Intel(R) Xeon(R) Platinum 8370C CPU @ 2.80GHz (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
