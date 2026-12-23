# CSV separator indexing and parsing benchmarks (simdcsv port)

**Local measurements — not a CI snapshot.** Host OS `windows` (13th Gen Intel(R) Core(TM) i7-13650HX, AMD64), Node v26.13.1, forward order, backends measured locally only. The full published snapshot uses one GitHub Actions run across three systems and four backends.

`parse-*` compares full `Array[Array[String]]` decoding against core `encoding/csv` on identical CSV content and identical rows: ours receives `BytesView` and validates/unescapes/decodes UTF-8 per field, while `core` receives a pre-decoded `StringView` outside timing and performs no UTF-8 decoding. `separators-*` measures the unvalidated stage-1 bitmask separator index (`find_separators`) against an independent scalar parity state machine (`reference`).

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: actual `view.length()` input bytes read per call (identical byte content and byte length at offsets 0 and 1). `param` means: view byte offset in backing storage (0 or 1); param 1 also records offset-1 unaligned views.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **parse csv-short, 48 input bytes (param 0)** (`48:0`): median SIMD speedup **0.961x** (range 0.91–1.035x); median best-ours vs fastest comparison **0.776x** (range 0.294–1.21x)
- **parse csv-4k, 4109 input bytes (param 0)** (`4109:0`): median SIMD speedup **1.068x** (range 0.992–1.112x); median best-ours vs fastest comparison **0.747x** (range 0.287–1.315x)
- **separators csv-4k, 4109 input bytes (param 1)** (`4109:1`): median SIMD speedup **2.331x** (range 0.985–3.983x); median best-ours vs fastest comparison **2.747x** (range 0.954–4.677x)
- **parse csv-unquoted-4k, 4108 input bytes (param 0)** (`4108:0`): median SIMD speedup **1.028x** (range 0.996–1.083x); median best-ours vs fastest comparison **0.633x** (range 0.317–1.322x)
- **separators csv-unquoted-4k, 4108 input bytes (param 0)** (`4108:0`): median SIMD speedup **1.738x** (range 0.975–3.152x); median best-ours vs fastest comparison **2.352x** (range 0.983–4.01x)
- **parse csv-quoted-4k, 4149 input bytes (param 0)** (`4149:0`): median SIMD speedup **1.071x** (range 1.011–1.126x); median best-ours vs fastest comparison **0.666x** (range 0.246–1.233x)
- **separators csv-quoted-4k, 4149 input bytes (param 0)** (`4149:0`): median SIMD speedup **2.427x** (range 0.99–3.932x); median best-ours vs fastest comparison **3.141x** (range 0.911–5.051x)
- **separators csv-1m, 1048617 input bytes (param 0)** (`1048617:0`): median SIMD speedup **2.455x** (range 1.023–4.3x); median best-ours vs fastest comparison **3.013x** (range 1.094–4.879x)
- **parse csv-1m, 1048617 input bytes (param 1)** (`1048617:1`): median SIMD speedup **1.099x** (range 0.873–1.529x); median best-ours vs fastest comparison **0.822x** (range 0.388–1.446x)

## parse csv-short, 48 input bytes (param 0) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 1339.648 | 1391.301 | **1005.095*** | 0.963x | 0.75x* |
| windows / wasm | 1135.611 | **1097.543** | 1328.531 | 1.035x | 1.21x |
| windows / wasm-gc | 478.412 | 499.081 | **383.225** | 0.959x | 0.801x |
| windows / js | 1633.709 | 1794.602 | **480.64** | 0.91x | 0.294x |

## parse csv-4k, 4109 input bytes (param 0) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 46493.829* | 41809.418 | **29150.928** | 1.112x* | 0.697x |
| windows / wasm | 37903.953 | **34775.708** | 45744.998 | 1.09x | 1.315x |
| windows / wasm-gc | 27611.754 | 26410.788 | **21025.067*** | 1.045x | 0.796x* |
| windows / js | 78221.148 | 78883.215 | **22419.009** | 0.992x | 0.287x |

## separators csv-4k, 4109 input bytes (param 1) (GiB/s)

| OS / backend | own-scalar | own-simd | reference | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.935 | **3.409** | 0.773 | 3.644x | 4.411x |
| windows / wasm | 0.76* | **3.025** | 0.647 | 3.983x* | 4.677x |
| windows / wasm-gc | 0.723* | **0.736** | 0.68 | 1.017x* | 1.082x |
| windows / js | 0.442 | 0.435 | **0.463*** | 0.985x | 0.954x* |

## parse csv-unquoted-4k, 4108 input bytes (param 0) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 51109.402 | 48591.111 | **31603.817** | 1.052x | 0.65x |
| windows / wasm | 39899.692 | **36826.466** | 48683.304 | 1.083x | 1.322x |
| windows / wasm-gc | 31662.631 | 31523.439 | **19393.535*** | 1.004x | 0.615x* |
| windows / js | 74037.592 | 74310.971* | **23433.726*** | 0.996x* | 0.317x* |

## separators csv-unquoted-4k, 4108 input bytes (param 0) (GiB/s)

| OS / backend | own-scalar | own-simd | reference | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 1.14 | **2.827** | 0.817 | 2.48x | 3.461x |
| windows / wasm | 0.75 | **2.365*** | 0.59 | 3.152x* | 4.01x* |
| windows / wasm-gc | **0.726** | 0.724 | 0.585 | 0.996x | 1.242x |
| windows / js | 0.405 | 0.394 | **0.412** | 0.975x | 0.983x |

## parse csv-quoted-4k, 4149 input bytes (param 0) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 41745.684 | 38487.819 | **24045.395** | 1.085x | 0.625x |
| windows / wasm | 37580.676 | **33386.707** | 41171.137 | 1.126x | 1.233x |
| windows / wasm-gc | 24825.73 | 24555.662* | **17373.108** | 1.011x* | 0.707x* |
| windows / js | 89836.983* | 84987.485 | **20936.614** | 1.057x* | 0.246x |

## separators csv-quoted-4k, 4149 input bytes (param 0) (GiB/s)

| OS / backend | own-scalar | own-simd | reference | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 1.042 | **4.022** | 0.82 | 3.861x | 4.907x |
| windows / wasm | 0.911* | **3.581*** | 0.709 | 3.932x* | 5.051x* |
| windows / wasm-gc | **1.012** | 1.002 | 0.737 | 0.99x | 1.374x |
| windows / js | 0.493* | 0.49* | **0.541** | 0.993x* | 0.911x* |

## separators csv-1m, 1048617 input bytes (param 0) (GiB/s)

| OS / backend | own-scalar | own-simd | reference | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.965 | **3.726*** | 0.777* | 3.862x* | 4.793x* |
| windows / wasm | 0.794* | **3.413*** | 0.699 | 4.3x* | 4.879x* |
| windows / wasm-gc | 0.713* | **0.73** | 0.592 | 1.023x* | 1.233x |
| windows / js | 0.411* | **0.431*** | 0.394* | 1.049x* | 1.094x* |

## parse csv-1m, 1048617 input bytes (param 1) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.089 | 0.096 | **0.137** | 1.088x | 0.702x |
| windows / wasm | 0.111 | **0.123** | 0.085* | 1.109x | 1.446x* |
| windows / wasm-gc | 0.058* | 0.088* | **0.093*** | 1.529x* | 0.943x* |
| windows / js | 0.045* | 0.039* | **0.115*** | 0.873x* | 0.388x* |

## Interpretation and bottleneck notes

SIMD clearly accelerates the **stage-1 separator bitmask pass** (`separators-*` from 4 KiB upward: `V128` compares + movemask and portable shift-fold prefix XOR replace upstream's carry-less multiply, avoiding `PCLMULQDQ` while scanning 64 bytes per iteration). It does **not** give a corresponding end-to-end win on full `parse`, which is where ours is slower than `core`: over 95% of `parse` time goes to per-field validation, `""` unescaping, per-field `String` allocations, and UTF-8 -> UTF-16 decoding via `core/encoding/utf8.decode`, whereas core's `decode` already receives UTF-16 `StringView` and uses single-pass UTF-16 scanning without UTF-8 transcoding. That input-representation and multi-pass field-materialization cost is structural, not fixed by speeding up the separator pass; `parse-csv-quoted-4k` and `parse-csv-1m` tables show this gap explicitly. On 48-byte short CSV below the 128-byte SIMD threshold, `simd=true` runs scalar and differences are overhead/noise.

## Runners

- windows · 13th Gen Intel(R) Core(TM) i7-13650HX (AMD64) · Node v26.13.1

```text
moon 0.1.20261221 (d34308b 2026-12-21)
moonc v1.0.0-rc3+af7ca5108-nightly (2026-12-20)
moonrun 0.1.20261221 (d34308b 2026-12-21)
```
