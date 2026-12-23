# Levenshtein edit distance benchmarks (RapidFuzz 4.0.1 port)

**Local measurements — not a CI snapshot.** Host OS `windows` (13th Gen Intel(R) Core(TM) i7-13650HX, AMD64), Node v26.13.1, forward order, backends measured locally only. The full published snapshot uses one GitHub Actions run across three systems and four backends.

Both `distance` and `distance_within` count edits in UTF-16 code units, matching `moonbitlang/core/diff` `edit_distance_str` / `edit_distance_str_within` semantics (so astral emoji count as 2 code units, unlike Python RapidFuzz code-point `str` distance — BMP-only strings agree with Python RapidFuzz, which was used as an offline oracle). Every label receives the exact same borrowed `StringView` pair prepared outside timing with zero input conversion. Expected results come from an independent textbook full-matrix Wagner-Fischer DP and are checked with `assert_eq` before timing. Latency tables report nanoseconds per call.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: max(a.length(), b.length()) in UTF-16 code units of the prepared pair (a deterministic length after generated insertions/deletions, not necessarily the nominal label size). `param` means: 0 for `dist-*` workloads; `max_distance` threshold for `within-*` workloads. Distances and lengths are in UTF-16 code units, not Unicode code points or bytes.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **dist-ascii-16 (16 UTF-16 code units, ns)** (`16:0`): median SIMD speedup **1.007x** (range 0.988–1.027x); median best-ours vs fastest comparison **3.445x** (range 0.617–6.397x)
- **dist-ascii-64 (65 UTF-16 code units, ns)** (`65:0`): median SIMD speedup **1.001x** (range 0.968–1.037x); median best-ours vs fastest comparison **27.193x** (range 3.275–52.242x)
- **dist-ascii-512 (516 UTF-16 code units, ns)** (`516:0`): median SIMD speedup **0.82x** (range 0.692–0.977x); median best-ours vs fastest comparison **71.496x** (range 3.377–100.249x)
- **dist-ascii-2k (2066 UTF-16 code units, ns)** (`2066:0`): median SIMD speedup **0.825x** (range 0.701–1.025x); median best-ours vs fastest comparison **71.579x** (range 3.605–105.422x)
- **dist-mixed-64 (70 UTF-16 code units, ns)** (`70:0`): median SIMD speedup **1.006x** (range 0.878–1.061x); median best-ours vs fastest comparison **19.095x** (range 2.788–31.319x)
- **dist-cjk-512 (512 UTF-16 code units, ns)** (`512:0`): median SIMD speedup **0.877x** (range 0.767–1.053x); median best-ours vs fastest comparison **58.399x** (range 3.364–77.796x)
- **within-far-2k (2048 code units, max_distance 20, ns)** (`2048:20`): median SIMD speedup **0.993x** (range 0.987–1.124x); median best-ours vs fastest comparison **1.167x** (range 0.231–1.896x)
- **within-wide-512 (512 code units, max_distance 40, ns)** (`512:40`): median SIMD speedup **0.87x** (range 0.727–1.002x); median best-ours vs fastest comparison **14.017x** (range 0.676–15.819x)

## dist-ascii-16 (16 UTF-16 code units, ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 111.868 | **111.693** | 470.738 | 1.002x | 4.215x |
| windows / wasm | **98.086** | 99.318 | 627.446 | 0.988x | 6.397x |
| windows / wasm-gc | 82.976 | **81.878** | 219.125 | 1.013x | 2.676x |
| windows / js | 996.134 | 970.057 | **598.854** | 1.027x | 0.617x |

## dist-ascii-64 (65 UTF-16 code units, ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 291.474 | **281.19** | 9390.327 | 1.037x | 33.395x |
| windows / wasm | **296.166** | 297.033 | 15472.274 | 0.997x | 52.242x |
| windows / wasm-gc | 269.145 | **267.623** | 5617.49 | 1.006x | 20.99x |
| windows / js | **4862.179** | 5022.913* | 15923.132* | 0.968x* | 3.275x* |

## dist-ascii-512 (516 UTF-16 code units, ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **8823.596** | 11941.831* | 748206.448 | 0.739x* | 84.796x |
| windows / wasm | **12105.759** | 17499.001* | 1213590.471 | 0.692x* | 100.249x |
| windows / wasm-gc | **9505.602** | 10546.528* | 553192.168* | 0.901x* | 58.196x* |
| windows / js | **352707.254*** | 361034.157* | 1191217.056* | 0.977x* | 3.377x* |

## dist-ascii-2k (2066 UTF-16 code units, ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **138700.34** | 189896.939 | 12387487.333* | 0.73x | 89.311x* |
| windows / wasm | **193031.624** | 275278.921* | 20349684.333 | 0.701x* | 105.422x |
| windows / wasm-gc | 167128.231* | **163034.935*** | 8778886.625 | 1.025x* | 53.847x* |
| windows / js | **5203400.706*** | 5653896.684* | 18756955.167 | 0.92x* | 3.605x* |

## dist-mixed-64 (70 UTF-16 code units, ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 401.854 | **401.346*** | 8483.491 | 1.001x* | 21.138x* |
| windows / wasm | **427.447** | 486.929* | 13387.109 | 0.878x* | 31.319x |
| windows / wasm-gc | 355.416 | **351.667** | 5996.938* | 1.011x | 17.053x* |
| windows / js | 5210.265* | **4911.429** | 13693.17 | 1.061x* | 2.788x |

## dist-cjk-512 (512 UTF-16 code units, ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **9005.906** | 11680.647 | 596041.87 | 0.771x | 66.183x |
| windows / wasm | **12628.848** | 16463.14 | 982472.22 | 0.767x | 77.796x |
| windows / wasm-gc | 10559.395* | **10024.398** | 507385.271* | 1.053x* | 50.615x* |
| windows / js | **303291.885** | 308559.162* | 1020378.383 | 0.983x* | 3.364x |

## within-far-2k (2048 code units, max_distance 20, ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **2630.616** | 2665.263* | 3864.491 | 0.987x* | 1.469x |
| windows / wasm | **3123.663** | 3144.79 | 5921.516* | 0.993x | 1.896x* |
| windows / wasm-gc | 3957.164 | 3983.497* | **3424.961*** | 0.993x* | 0.866x* |
| windows / js | 47706.129* | 42456.838 | **9796.49** | 1.124x* | 0.231x |

## within-wide-512 (512 code units, max_distance 40, ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **8412.233** | 11206.644 | 123980.558 | 0.751x | 14.738x |
| windows / wasm | **11839.863** | 16281.832 | 187300.01 | 0.727x | 15.819x |
| windows / wasm-gc | 9266.859 | **9251.923** | 123019.539* | 1.002x | 13.297x* |
| windows / js | 337961.262 | 341936.683 | **228446.387** | 0.988x | 0.676x |

## Interpretation and bottleneck notes

Bit-parallel Myers (both scalar `UInt64` SWAR and `V128` `i64x2`) processes 64 pattern positions per word step and scales as `O(n * ceil(m/64))` word steps after common affix trimming, whereas core `edit_distance_str` uses an `O(n * m)` scalar two-row dynamic-programming loop; that algorithmic difference is what gives large speedups over `core` on medium and long strings. Bounded `small_band` for `1 <= max_distance <= 31` also runs in one `UInt64` word with early bail-out on both `simd=false` and `simd=true`, so on `k <= 31` workloads the two labels share the inner loop and differ only in SIMD affix trimming (differences there are noise). **Why native `V128` `i64x2` multi-word Myers (`m > 64` or `k >= 32`) can be slower than our own scalar Myers:** lane 1 of a vector holds the *next sequential block of the same string*, whose bit-0 input depends on lane 0's bit-63 carry from the *same* text column. Resolving that cross-lane carry purely in SIMD requires evaluating `D0` twice per vector pair (two-stage `D0`), roughly doubling the serial carry-chain depth per 128 pattern bits; cross-lane `i64x2` lane moves and vector array loads/stores also add shuffling overhead compared with scalar `UInt64` words kept in general-purpose registers. Upstream RapidFuzz itself uses SIMD lanes to process independent string pairs in parallel for batch APIs rather than adjacent words of one string. Consequently `own-simd` on native multi-word unbounded workloads can be slower than `own-scalar` while still outperforming `core` DP; `simd=false` is the measured faster choice for single-pair multi-word latency on native SSE2, whereas on linear-memory Wasm the `i64x2` lane layout avoids native C lane extraction overhead (compare per-backend ratios in tables). For far over-threshold `within-far-2k` strings, core's scalar banded DP also exits early via row minimum without building a pattern-match table, narrowing the gap.

## Runners

- windows · 13th Gen Intel(R) Core(TM) i7-13650HX (AMD64) · Node v26.13.1

```text
moon 0.1.20261221 (d34308b 2026-12-21)
moonc v1.0.0-rc3+af7ca5108-nightly (2026-12-20)
moonrun 0.1.20261221 (d34308b 2026-12-21)
```
