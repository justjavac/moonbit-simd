# XXH32 and XXH64 benchmarks (xxHash port)

**Local measurements — not a CI snapshot.** Host OS `windows` (13th Gen Intel(R) Core(TM) i7-13650HX, AMD64), Node v26.13.1, forward order, backends measured locally only. The full published snapshot uses one GitHub Actions run across three systems and four backends.

`own-scalar` and `own-simd` call `xxh32`/`xxh64` or streaming constructors with `simd=false`/`true`. All `own` and `mooncrypt` adapters receive `BytesView` directly. `tonyfettes` (`xxh64` one-shot only) takes owned `Bytes`, so its adapter includes `data.to_owned()` inside every timed call; on these strict subviews that allocates and copies the whole view on every iteration.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: total input bytes read per timed call (sum across chunks for streaming). `param` means: view byte offset in backing storage (0, 1, or 3).

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **xxh32-medium (4096 bytes)** (`4096:0`): median SIMD speedup **0.988x** (range 0.951–0.994x); median best-ours vs fastest comparison **13.757x** (range 4.032–46.13x)
- **xxh32-bulk (1048576 bytes)** (`1048576:0`): median SIMD speedup **0.994x** (range 0.961–1.007x); median best-ours vs fastest comparison **14.221x** (range 4.022–48.808x)
- **xxh64-short (64 bytes)** (`64:0`): median SIMD speedup **0.981x** (range 0.959–1.504x); median best-ours vs fastest comparison **1.815x** (range 1.372–1.943x)
- **xxh64-medium (4096 bytes)** (`4096:0`): median SIMD speedup **1.006x** (range 0.958–1.112x); median best-ours vs fastest comparison **1.291x** (range 1.062–1.585x)
- **xxh64-bulk (1048576 bytes)** (`1048576:0`): median SIMD speedup **1.004x** (range 0.975–1.106x); median best-ours vs fastest comparison **1.862x** (range 1.559–6.312x)
- **stream31b-xxh64 (total 4096 bytes, param 1)** (`4096:1`): median SIMD speedup **1.008x** (range 0.992–1.043x); median best-ours vs fastest comparison **1.401x** (range 1.177–2.74x)
- **stream4k-xxh64 (total 1048576 bytes, param 0)** (`1048576:0`): median SIMD speedup **1.001x** (range 0.98–1.144x); median best-ours vs fastest comparison **13.311x** (range 4.259–45.279x)

## xxh32-medium (4096 bytes) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **8.254** | 8.208 | 0.81 | 0.994x | 10.19x |
| windows / wasm | **8.033** | 7.957 | 0.464 | 0.991x | 17.324x |
| windows / wasm-gc | **3.108** | 2.954* | 0.771 | 0.951x* | 4.032x |
| windows / js | **2.529*** | 2.491* | 0.055* | 0.985x* | 46.13x* |

## xxh32-bulk (1048576 bytes) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 8.726 | **8.79** | 0.834 | 1.007x | 10.543x |
| windows / wasm | **8.333** | 8.265 | 0.466 | 0.992x | 17.899x |
| windows / wasm-gc | **3.11** | 2.988* | 0.773* | 0.961x* | 4.022x* |
| windows / js | **2.652** | 2.642 | 0.054 | 0.996x | 48.808x |

## xxh64-short (64 bytes) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | tonyfettes | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| windows / native | **35.794** | 36.59 | 213.744 | 68.767 | 0.978x | 1.921x |
| windows / wasm | **35.587*** | 37.1 | 284.152 | 60.821 | 0.959x* | 1.709x* |
| windows / wasm-gc | 52.461* | **34.886** | 117.476* | 47.878* | 1.504x* | 1.372x* |
| windows / js | **446.523** | 454.065 | 1384.949* | 867.766* | 0.983x | 1.943x* |

## xxh64-medium (4096 bytes) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | tonyfettes | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| windows / native | 13.928* | **15.495** | 0.891 | 12.075 | 1.112x* | 1.283x |
| windows / wasm | 13.957 | **14.278** | 0.35 | 10.987* | 1.023x | 1.299x* |
| windows / wasm-gc | **2.911*** | 2.788* | 0.712* | 2.741* | 0.958x* | 1.062x* |
| windows / js | **0.302** | 0.299 | 0.057 | 0.191* | 0.988x | 1.585x* |

## xxh64-bulk (1048576 bytes) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | tonyfettes | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| windows / native | 17.263 | **17.328** | 0.868* | 2.745 | 1.004x | 6.312x |
| windows / wasm | 16.084 | **16.151** | 0.362 | 9.775 | 1.004x | 1.652x |
| windows / wasm-gc | **3.195** | 3.115* | 0.774* | 1.541 | 0.975x* | 2.072x |
| windows / js | 0.271* | **0.3** | 0.057 | 0.193 | 1.106x* | 1.559x |

## stream31b-xxh64 (total 4096 bytes, param 1) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 3921.093 | **3861.824** | 4545.309 | 1.015x | 1.177x |
| windows / wasm | **6427.158** | 6477.438 | 10034.725 | 0.992x | 1.561x |
| windows / wasm-gc | 4374.663* | **4192.97** | 5200.304 | 1.043x* | 1.24x |
| windows / js | 24903.026 | **24878.707** | 68179.46 | 1.001x | 2.74x |

## stream4k-xxh64 (total 1048576 bytes, param 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 16.245* | **16.568** | 0.788 | 1.02x* | 21.032x |
| windows / wasm | **15.328** | 15.017* | 0.339 | 0.98x* | 45.279x |
| windows / wasm-gc | **3.18** | 3.125* | 0.747* | 0.983x* | 4.259x* |
| windows / js | 0.277* | **0.317** | 0.057 | 1.144x* | 5.59x |

## Interpretation and bottleneck notes

**Why `simd=true` uses scalar lanes by measured policy here:** vector `i32x4` and two-`i64x2` stripe kernels are implemented and parity-tested, but disabled in default dispatch (`vector_stripes_enabled = false`). On native SSE2, `i32x4_mul` is emulated with `pmuludq` sequences and `i64x2_mul` lacks a single instruction, while vector rotates use variable-count shifts and four lanes collapse into one/two serial dependency chains. Four scalar `imul`/`ror` chains overlap via instruction-level parallelism and measured ~1.3x (XXH32) to ~1.8–2x (XXH64) faster than the vector chains on bulk inputs (and Wasm SIMD128 has no native `i64x2.mul` either). Therefore `own-simd` and `own-scalar` differ only by measurement noise, and SIMD speedup hovers around 1.0x — this is an honest non-SIMD default for XXH32/XXH64 on 128-bit vectors. Structurally, tight bulk stripe loops over `BytesView` avoid `mooncrypt`'s byte-by-byte buffer copy and per-stripe dispatch and avoid `tonyfettes`'s `to_owned()` copy cost (ours borrows the input view without materializing an owned `Bytes`); measured ratios are reported in the summary and tables above. Streaming with tiny 31-byte chunks is dominated by per-chunk state handling rather than stripe loops.

## Runners

- windows · 13th Gen Intel(R) Core(TM) i7-13650HX (AMD64) · Node v26.13.1

```text
moon 0.1.20261221 (d34308b 2026-12-21)
moonc v1.0.0-rc3+af7ca5108-nightly (2026-12-20)
moonrun 0.1.20261221 (d34308b 2026-12-21)
```
