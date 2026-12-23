# BLAKE3 benchmarks (blake3 1.8.9 port)

**Local measurements — not a CI snapshot.** Host OS `windows` (13th Gen Intel(R) Core(TM) i7-13650HX, AMD64), Node v26.13.1, forward order, backends measured locally only. The full published snapshot uses one GitHub Actions run across three systems and four backends.

All three labels receive the same prepared `BytesView` with no input conversion inside timing. `hash` and `xof` allocate fresh output inside each timed call for every label. `stream` constructs a fresh hasher inside every timed call, writes pre-sliced chunk views, and finalizes with non-consuming `digest()` (ours) or `finish()` on a fresh `mooncrypt` hasher; outputs are verified equal before timing.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input bytes read per timed call (also for `xof` tables: throughput is input bytes read, not XOF output bytes). `param` means: view byte offset for `hash` (0 or 1), XOF output byte count for `xof` (64 or 256), and write chunk byte size for `stream` (1024 or 4096).

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **hash, 64 input bytes (offset 0)** (`64:0`): median SIMD speedup **1.007x** (range 0.975–1.258x); median best-ours vs fastest comparison **2.301x** (range 1.914–2.829x)
- **hash, 1024 input bytes (offset 0)** (`1024:0`): median SIMD speedup **0.95x** (range 0.887–1.445x); median best-ours vs fastest comparison **3.091x** (range 2.061–3.886x)
- **hash, 4096 input bytes (offset 0)** (`4096:0`): median SIMD speedup **1.889x** (range 0.941–3.098x); median best-ours vs fastest comparison **5.775x** (range 1.944–10.618x)
- **hash, 1048576 input bytes (offset 1)** (`1048576:1`): median SIMD speedup **2.11x** (range 0.991–3.523x); median best-ours vs fastest comparison **6.469x** (range 1.931–12.899x)
- **hash_xof, 4096 input bytes, 256 output bytes** (`4096:256`): median SIMD speedup **1.834x** (range 0.963–2.964x); median best-ours vs fastest comparison **5.626x** (range 1.962–11.539x)
- **hash_xof, 65536 input bytes, 64 output bytes** (`65536:64`): median SIMD speedup **2.147x** (range 0.983–3.289x); median best-ours vs fastest comparison **6.384x** (range 2.033–12.526x)
- **stream, 65536 bytes in 4096-byte writes** (`65536:4096`): median SIMD speedup **1.916x** (range 0.997–2.945x); median best-ours vs fastest comparison **5.322x** (range 1.819–10.243x)
- **stream, 1048576 bytes in 1024-byte writes** (`1048576:1024`): median SIMD speedup **1.021x** (range 0.88–1.32x); median best-ours vs fastest comparison **3.061x** (range 1.884–3.744x)
- **stream, 1048576 bytes in 4096-byte writes** (`1048576:4096`): median SIMD speedup **1.837x** (range 0.972–3.035x); median best-ours vs fastest comparison **5.502x** (range 1.961–10.157x)

## hash, 64 input bytes (offset 0) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **657.402** | 674.401 | 1406.319 | 0.975x | 2.139x |
| windows / wasm | 1080.467 | **858.895** | 2430.19* | 1.258x | 2.829x* |
| windows / wasm-gc | 368.999 | **359.268** | 687.533 | 1.027x | 1.914x |
| windows / js | **1001.372** | 1015.198 | 2465.433* | 0.986x | 2.462x* |

## hash, 1024 input bytes (offset 0) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **4176.852** | 4710.828 | 15374.679 | 0.887x | 3.681x |
| windows / wasm | 11225.435* | **7770.921*** | 30194.611* | 1.445x* | 3.886x* |
| windows / wasm-gc | **4207.268** | 4541.805* | 8673.086* | 0.926x* | 2.061x* |
| windows / js | **10473.463*** | 10747.738* | 26193.07* | 0.974x* | 2.501x* |

## hash, 4096 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.234 | **0.647** | 0.061 | 2.764x | 10.618x |
| windows / wasm | 0.079* | **0.246*** | 0.028* | 3.098x* | 8.943x* |
| windows / wasm-gc | 0.225 | **0.229** | 0.118 | 1.014x | 1.944x |
| windows / js | **0.092*** | 0.087* | 0.035* | 0.941x* | 2.608x* |

## hash, 1048576 input bytes (offset 1) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.246 | **0.794** | 0.062 | 3.228x | 12.899x |
| windows / wasm | 0.095 | **0.333*** | 0.032 | 3.523x* | 10.383x* |
| windows / wasm-gc | **0.223** | 0.221 | 0.115* | 0.991x | 1.931x* |
| windows / js | **0.094** | 0.093 | 0.037 | 0.992x | 2.554x |

## hash_xof, 4096 input bytes, 256 output bytes (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 16254.387 | **6078.189*** | 70138.302* | 2.674x* | 11.539x* |
| windows / wasm | 44349.123* | **14964.705*** | 130105.222* | 2.964x* | 8.694x* |
| windows / wasm-gc | **17662.621** | 17781.724 | 34658.565* | 0.993x | 1.962x* |
| windows / js | **43104.367** | 44772.654* | 110279.984 | 0.963x* | 2.558x |

## hash_xof, 65536 input bytes, 64 output bytes (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 254122.495 | **78214.803** | 979717.936 | 3.249x | 12.526x |
| windows / wasm | 669246.909* | **203474.807*** | 2062067.377* | 3.289x* | 10.134x* |
| windows / wasm-gc | 281418.856 | **269321.412** | 547486.6* | 1.045x | 2.033x* |
| windows / js | **646116.083** | 657344.752* | 1702210.456* | 0.983x* | 2.635x* |

## stream, 65536 bytes in 4096-byte writes (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 262819.905 | **95631.492** | 979518.412 | 2.748x | 10.243x |
| windows / wasm | 708610.743* | **240639.622*** | 1949136.84* | 2.945x* | 8.1x* |
| windows / wasm-gc | **285810.284*** | 286562.912* | 519987.369 | 0.997x* | 1.819x* |
| windows / js | 763770.397* | **704336.917*** | 1791706.954* | 1.084x* | 2.544x* |

## stream, 1048576 bytes in 1024-byte writes (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **0.232** | 0.204 | 0.062 | 0.88x | 3.744x |
| windows / wasm | 0.087* | **0.114*** | 0.031* | 1.32x* | 3.655x* |
| windows / wasm-gc | 0.206* | **0.21** | 0.111* | 1.017x* | 1.884x* |
| windows / js | 0.084* | **0.086*** | 0.035* | 1.024x* | 2.466x* |

## stream, 1048576 bytes in 4096-byte writes (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.236 | **0.629*** | 0.062 | 2.66x* | 10.157x* |
| windows / wasm | 0.088* | **0.266*** | 0.032* | 3.035x* | 8.385x* |
| windows / wasm-gc | 0.213* | **0.215*** | 0.11* | 1.013x* | 1.961x* |
| windows / js | **0.088*** | 0.086* | 0.034* | 0.972x* | 2.619x* |

## Interpretation and bottleneck notes

BLAKE3 scales with independent chunks: once inputs exceed one 1024-byte chunk, four-way parallel `hash4` chunk SIMD and parent/XOF batch SIMD compress four independent chains at once, whereas scalar compression follows one chain per chunk and `mooncrypt` allocates multiple arrays per compression. For a single chunk (`hash` at 64–1024 bytes) there is no cross-chunk parallelism: blocks are a serial chaining-value dependency chain, so only single-state row SIMD applies and its fixed setup/lane-building cost roughly ties our tight scalar loop on tiny block counts. In streaming with exactly 1024-byte writes, each write finishes one chunk at a time rather than entering multi-chunk subtree batching, so four-chunk SIMD rarely engages and `own-simd` can be close to `own-scalar` (see measured ratios above); larger 4096-byte writes engage four-chunk SIMD.

## Runners

- windows · 13th Gen Intel(R) Core(TM) i7-13650HX (AMD64) · Node v26.13.1

```text
moon 0.1.20261221 (d34308b 2026-12-21)
moonc v1.0.0-rc3+af7ca5108-nightly (2026-12-20)
moonrun 0.1.20261221 (d34308b 2026-12-21)
```
