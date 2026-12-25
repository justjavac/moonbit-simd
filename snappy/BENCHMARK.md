# Snappy raw block compression and decompression benchmarks (Google snappy 1.2.2 port)

**Local measurements — not a CI snapshot.** Host OS `windows` (13th Gen Intel(R) Core(TM) i7-13650HX, AMD64), Node v26.13.1, forward order, backends measured locally only. The full published snapshot uses one GitHub Actions run across three systems and four backends.

Ports the **Snappy raw block format** (varint uncompressed length preamble plus literal/copy elements, not the Snappy framing format with stream identifier and CRC32C frame checksums) after Google `snappy` v1.2.2 format rules, with portable `V128` literal/match copy and match-extension counting on `native` and `wasm` when `simd=true` and scalar kernels when `simd=false` or on `wasm-gc`/`js`. Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`), and `gaato` (`gaato/snappy@0.1.1` `compress_raw`/`decompress_raw` on raw format). All labels receive the identical borrowed `BytesView` slice with view offset `<param>` (`0` or `1`) and no timed input `to_owned` conversion. Compress returns fresh `Bytes` inside timing; decompress passes `max_output=size, expected_size=size` to ours and `max_output=size` (output limit cap in `gaato`) to `gaato`, decoding one shared compressed stream prepared outside timing by our scalar compressor and cross-verified with `gaato` outside timing in `verify()`. Throughput in GiB/s is uncompressed payload bytes per second (uncompressed bytes read for `c-*`, produced for `d-*`).

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: uncompressed payload byte length view.length() (for both c-* compress input view length and d-* decompress original uncompressed byte count; GiB/s throughput uses uncompressed bytes on every case). `param` means: input view byte offset in backing Bytes for c-* compress cases (0 or 1); compressed view byte offset in backing Bytes for d-* decompress cases (1 for d-zero-64k, 0 otherwise).

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **Snappy raw compress ascii-4k, 4096 input bytes (offset 0)** (`4096:0`): median SIMD speedup **1.048x** (range 0.896–1.183x); median best-ours vs fastest comparison **17.425x** (range 9.628–26.99x)
- **Snappy raw compress text-64k, 65536 input bytes (offset 0)** (`65536:0`): median SIMD speedup **0.94x** (range 0.752–1.051x); median best-ours vs fastest comparison **1.314x** (range 1.139–2.991x)
- **Snappy raw compress random-64k, 65536 input bytes (offset 0)** (`65536:0`): median SIMD speedup **1.063x** (range 0.909–1.103x); median best-ours vs fastest comparison **0.801x** (range 0.176–1.632x)
- **Snappy raw compress repeat-1m, 1048576 input bytes (offset 0)** (`1048576:0`): median SIMD speedup **1.113x** (range 0.984–1.574x); median best-ours vs fastest comparison **3.055x** (range 1.182–4.956x)
- **Snappy raw decompress text-64k, 65536 uncompressed bytes (compressed view offset 0)** (`65536:0`): median SIMD speedup **0.989x** (range 0.947–0.993x); median best-ours vs fastest comparison **1.028x** (range 0.972–1.222x)
- **Snappy raw decompress zero-64k, 65536 uncompressed bytes (compressed view offset 1)** (`65536:1`): median SIMD speedup **1.192x** (range 1.028–1.279x); median best-ours vs fastest comparison **2.334x** (range 1.113–5.698x)
- **Snappy raw decompress repeat-1m, 1048576 uncompressed bytes (compressed view offset 0)** (`1048576:0`): median SIMD speedup **1.245x** (range 0.766–1.764x); median best-ours vs fastest comparison **0.908x** (range 0.479–1.821x)
- **Snappy raw decompress short-32, 32 uncompressed bytes (compressed view offset 0)** (`32:0`): median SIMD speedup **1.05x** (range 0.968–1.151x); median best-ours vs fastest comparison **1.344x** (range 0.881–1.765x)

## Snappy raw compress ascii-4k, 4096 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **5.517** | 4.944* | 0.204* | 0.896x* | 26.99x* |
| windows / wasm | 1.919* | **1.962** | 0.137* | 1.022x* | 14.312x* |
| windows / wasm-gc | 0.788 | **0.846*** | 0.088* | 1.074x* | 9.628x* |
| windows / js | 0.308* | **0.364** | 0.018* | 1.183x* | 20.538x* |

## Snappy raw compress text-64k, 65536 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.108* | **0.113*** | 0.083 | 1.051x* | 1.368x* |
| windows / wasm | **0.143*** | 0.107* | 0.048 | 0.752x* | 2.991x* |
| windows / wasm-gc | **0.068** | 0.062* | 0.054 | 0.901x* | 1.261x |
| windows / js | **0.042*** | 0.041* | 0.037* | 0.979x* | 1.139x* |

## Snappy raw compress random-64k, 65536 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 1.005 | **1.108** | 0.867* | 1.103x | 1.278x* |
| windows / wasm | 0.582 | 0.618 | **1.909*** | 1.063x | 0.324x* |
| windows / wasm-gc | 0.133* | 0.121* | **0.759*** | 0.909x* | 0.176x* |
| windows / js | 0.059* | **0.062** | 0.038* | 1.064x* | 1.632x* |

## Snappy raw compress repeat-1m, 1048576 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.573* | **0.678*** | 0.161 | 1.183x* | 4.202x* |
| windows / wasm | **0.669** | 0.659 | 0.135 | 0.984x | 4.956x |
| windows / wasm-gc | 0.196* | **0.205*** | 0.107* | 1.043x* | 1.907x* |
| windows / js | 0.105* | **0.165*** | 0.139* | 1.574x* | 1.182x* |

## Snappy raw decompress text-64k, 65536 uncompressed bytes (compressed view offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.377 | 0.357* | **0.388** | 0.947x* | 0.972x |
| windows / wasm | **0.291** | 0.288 | 0.282 | 0.989x | 1.032x |
| windows / wasm-gc | **0.131** | 0.13 | 0.128* | 0.989x | 1.024x* |
| windows / js | **0.094** | 0.093 | 0.077* | 0.993x | 1.222x* |

## Snappy raw decompress zero-64k, 65536 uncompressed bytes (compressed view offset 1) (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 2.017 | **2.401** | 0.722* | 1.19x | 3.325x* |
| windows / wasm | 1.569 | **1.872** | 0.328 | 1.193x | 5.698x |
| windows / wasm-gc | 0.277* | **0.354** | 0.318 | 1.279x* | 1.113x |
| windows / js | 0.269* | **0.277*** | 0.206* | 1.028x* | 1.343x* |

## Snappy raw decompress repeat-1m, 1048576 uncompressed bytes (compressed view offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.813 | **0.813** | 0.796 | 1x | 1.021x |
| windows / wasm | 1.376* | **2.049*** | 1.125* | 1.489x* | 1.821x* |
| windows / wasm-gc | 0.266 | 0.469* | **0.979** | 1.764x* | 0.479x* |
| windows / js | 0.206* | 0.158* | **0.259*** | 0.766x* | 0.796x* |

## Snappy raw decompress short-32, 32 uncompressed bytes (compressed view offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **0.085** | 0.082 | 0.048 | 0.968x | 1.765x |
| windows / wasm | 0.115 | **0.125** | 0.072* | 1.089x | 1.748x* |
| windows / wasm-gc | 0.752 | 0.761* | **0.864*** | 1.012x* | 0.881x* |
| windows / js | 0.038* | 0.044* | **0.046*** | 1.151x* | 0.939x* |

## Interpretation and bottleneck notes

Initial qualitative notes (measured CI ratios and verified root causes are recorded after the CI snapshot run): Snappy raw block compression relies on scalar hash-table probes and skip loops, so SIMD request (`own-simd` vs `own-scalar`) mainly accelerates literal/match copying and match-length counting on compressible or long-run inputs; high-entropy or short-match text workloads may show small or negative SIMD/scalar ratios. Decompression speed against `gaato` depends on sequence length distribution and exact-length bounded copies versus internal window copying. On `wasm-gc` and `js` `simd=true` uses scalar fallback (`SIMD/scalar` near 1x).

## Runners

- windows · 13th Gen Intel(R) Core(TM) i7-13650HX (AMD64) · Node v26.13.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
