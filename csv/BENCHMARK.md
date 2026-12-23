# CSV separator indexing and parsing benchmarks (simdcsv port)

Attempt 1 of [CI run 51440243473](https://github.com/justjavac/moonbit-simd/actions/runs/51440243473) measured [e5dcc96](https://github.com/justjavac/moonbit-simd/commit/e5dcc9663b44072b20ac2aee76a2b03cd9718966). Three systems, four backends, and 72 cases per backend (**864 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

`parse-*` compares full `Array[Array[String]]` decoding against core `encoding/csv` on identical CSV content and identical rows: ours receives `BytesView` and validates/unescapes/decodes UTF-8 per field, while `core` receives a pre-decoded `StringView` outside timing and performs no UTF-8 decoding. `separators-*` measures the unvalidated stage-1 bitmask separator index (`find_separators`) against an independent scalar parity state machine (`reference`).

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: actual `view.length()` input bytes read per call (identical byte content and byte length at offsets 0 and 1). `param` means: view byte offset in backing storage (0 or 1); param 1 also records offset-1 unaligned views.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **parse csv-short, 48 input bytes (param 0)** (`48:0`): median SIMD speedup **0.994x** (range 0.784–1.041x); median best-ours vs fastest comparison **0.842x** (range 0.263–1.317x)
- **parse csv-4k, 4109 input bytes (param 0)** (`4109:0`): median SIMD speedup **1.008x** (range 0.885–1.124x); median best-ours vs fastest comparison **0.817x** (range 0.29–1.559x)
- **separators csv-4k, 4109 input bytes (param 1)** (`4109:1`): median SIMD speedup **1.793x** (range 0.948–4.42x); median best-ours vs fastest comparison **1.631x** (range 0.831–5.214x)
- **parse csv-unquoted-4k, 4108 input bytes (param 0)** (`4108:0`): median SIMD speedup **1.021x** (range 0.951–1.106x); median best-ours vs fastest comparison **0.74x** (range 0.308–1.476x)
- **separators csv-unquoted-4k, 4108 input bytes (param 0)** (`4108:0`): median SIMD speedup **1.681x** (range 0.922–3.2x); median best-ours vs fastest comparison **1.996x** (range 1.131–4.069x)
- **parse csv-quoted-4k, 4149 input bytes (param 0)** (`4149:0`): median SIMD speedup **1.038x** (range 0.961–1.438x); median best-ours vs fastest comparison **0.669x** (range 0.171–1.762x)
- **separators csv-quoted-4k, 4149 input bytes (param 0)** (`4149:0`): median SIMD speedup **1.744x** (range 0.958–4.957x); median best-ours vs fastest comparison **2.047x** (range 0.713–5.142x)
- **separators csv-1m, 1048617 input bytes (param 0)** (`1048617:0`): median SIMD speedup **1.946x** (range 0.977–4.187x); median best-ours vs fastest comparison **2.444x** (range 1.086–5.18x)
- **parse csv-1m, 1048617 input bytes (param 1)** (`1048617:1`): median SIMD speedup **1.012x** (range 0.858–1.121x); median best-ours vs fastest comparison **0.818x** (range 0.303–1.599x)

## parse csv-short, 48 input bytes (param 0) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 442.613 | 439.338 | **255.422** | 1.007x | 0.581x |
| linux / wasm | **935.337** | 936.983 | 1171.109 | 0.998x | 1.252x |
| linux / wasm-gc | 336.321 | 356.076 | **298.03** | 0.945x | 0.886x |
| linux / js | 1611.737* | 1610.174 | **423.71** | 1.001x* | 0.263x |
| macos / native | 668.13 | 706.394 | **444.72** | 0.946x | 0.666x |
| macos / wasm | **2469.243*** | 2557.929* | 2934.081* | 0.965x* | 1.188x* |
| macos / wasm-gc | 513.565 | 655.069* | **475.162*** | 0.784x* | 0.925x* |
| macos / js | 2474.338* | 2442.623* | **754.527*** | 1.013x* | 0.309x* |
| windows / native | 1341.026 | 1326.552 | **1057.977** | 1.011x | 0.798x |
| windows / wasm | **1297.757** | 1310.244 | 1709.161 | 0.99x | 1.317x |
| windows / wasm-gc | 508.846 | 529.135* | **459.914** | 0.962x* | 0.904x |
| windows / js | 2469.976* | 2372.435* | **746.109*** | 1.041x* | 0.314x* |

## parse csv-4k, 4109 input bytes (param 0) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 18820.776 | 16747.811 | **8290.198** | 1.124x | 0.495x |
| linux / wasm | 31623.775 | **28985.757** | 44176.22* | 1.091x | 1.524x* |
| linux / wasm-gc | 18842.604 | 20702.704 | **16066.287** | 0.91x | 0.853x |
| linux / js | 69317.718 | 69299.293 | **21847.411*** | 1x | 0.315x* |
| macos / native | 31754.236* | 29991.306* | **23440.944*** | 1.059x* | 0.782x* |
| macos / wasm | 85514.902* | **84331.031*** | 93037.142* | 1.014x* | 1.103x* |
| macos / wasm-gc | **27040.636** | 27676.596* | 36526.684* | 0.977x* | 1.351x* |
| macos / js | 99313.209* | 112194.747* | **30251.489** | 0.885x* | 0.305x* |
| windows / native | 46586.941 | 43164.473 | **30986.325** | 1.079x | 0.718x |
| windows / wasm | 44325.91 | **40302.054** | 62835.615 | 1.1x | 1.559x |
| windows / wasm-gc | 27959.16 | 27896.95 | **23760.585** | 1.002x | 0.852x |
| windows / js | 99506.623* | 102697.846 | **28816.066** | 0.969x* | 0.29x* |

## separators csv-4k, 4109 input bytes (param 1) (GiB/s)

| OS / backend | own-scalar | own-simd | reference | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1.521* | **6.725** | 1.29* | 4.42x* | 5.214x* |
| linux / wasm | 0.923 | **3.374** | 0.71 | 3.656x | 4.75x |
| linux / wasm-gc | 0.965* | **0.98** | 0.823 | 1.015x* | 1.191x |
| linux / js | **0.614** | 0.583* | 0.515 | 0.948x* | 1.192x |
| macos / native | 0.736* | **2.47*** | 0.695* | 3.357x* | 3.554x* |
| macos / wasm | 0.319* | **0.8*** | 0.391* | 2.512x* | 2.045x* |
| macos / wasm-gc | 0.557* | **0.598*** | 0.492* | 1.074x* | 1.216x* |
| macos / js | 0.322* | 0.342 | **0.412** | 1.061x* | 0.831x |
| windows / native | 0.758 | **2.504** | 0.773 | 3.304x | 3.241x |
| windows / wasm | 0.658 | **2.147** | 0.542 | 3.261x | 3.962x |
| windows / wasm-gc | **0.629** | 0.625 | 0.549 | 0.993x | 1.147x |
| windows / js | 0.42 | **0.422** | 0.396 | 1.004x | 1.066x |

## parse csv-unquoted-4k, 4108 input bytes (param 0) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 20123.495 | 19514.339 | **9149.183** | 1.031x | 0.469x |
| linux / wasm | 36902.056 | **33378.072** | 49045.491 | 1.106x | 1.469x |
| linux / wasm-gc | 20759.78 | 21839.804 | **15677.777** | 0.951x | 0.755x |
| linux / js | 60167.943 | 59561.845 | **19358.452** | 1.01x | 0.325x |
| macos / native | 43916.559* | 43563.929* | **25186.129*** | 1.008x* | 0.578x* |
| macos / wasm | **91097.636*** | 93526.476* | 118409.933* | 0.974x* | 1.3x* |
| macos / wasm-gc | 41786.833* | 39087.543* | **31488.293*** | 1.069x* | 0.806x* |
| macos / js | 109376.877* | 104700.548* | **33562.185*** | 1.045x* | 0.321x* |
| windows / native | 52166.043 | 48080.466 | **36285.497** | 1.085x | 0.755x |
| windows / wasm | 50240.928 | **46150.529** | 68114.483 | 1.089x | 1.476x |
| windows / wasm-gc | 32424.158 | 32293.841 | **23412.207** | 1.004x | 0.725x |
| windows / js | 102566.742 | 103104.453* | **31639.265** | 0.995x* | 0.308x |

## separators csv-unquoted-4k, 4108 input bytes (param 0) (GiB/s)

| OS / backend | own-scalar | own-simd | reference | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1.884 | **5.43** | 1.864 | 2.881x | 2.913x |
| linux / wasm | 0.901 | **2.882** | 0.708 | 3.2x | 4.069x |
| linux / wasm-gc | **0.962*** | 0.886* | 0.85 | 0.922x* | 1.131x* |
| linux / js | 0.554 | **0.564** | 0.494 | 1.017x | 1.141x |
| macos / native | 0.709* | **2.265*** | 0.678* | 3.197x* | 3.339x* |
| macos / wasm | 0.485* | **1.111*** | 0.43* | 2.29x* | 2.587x* |
| macos / wasm-gc | **0.551*** | 0.544* | 0.393* | 0.987x* | 1.404x* |
| macos / js | 0.388 | **0.397** | 0.35 | 1.023x | 1.135x |
| windows / native | 0.707* | **2.164** | 0.718 | 3.059x* | 3.014x |
| windows / wasm | 0.625 | **1.832** | 0.476 | 2.933x | 3.849x |
| windows / wasm-gc | **0.632** | 0.631 | 0.506 | 0.999x | 1.25x |
| windows / js | 0.4* | **0.429** | 0.334 | 1.072x* | 1.284x |

## parse csv-quoted-4k, 4149 input bytes (param 0) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 17697.556 | 15921.093 | **7998.166** | 1.112x | 0.502x |
| linux / wasm | 29793.509 | **27826.198** | 40496.441* | 1.071x | 1.455x* |
| linux / wasm-gc | 17635.483 | 17535.091 | **16403.492** | 1.006x | 0.935x |
| linux / js | 97218.277 | 100305.835 | **16645.431** | 0.969x | 0.171x |
| macos / native | 36654.109* | 29941.281* | **20510.599*** | 1.224x* | 0.685x* |
| macos / wasm | 63148.523* | **63060.827*** | 72742.986* | 1.001x* | 1.154x* |
| macos / wasm-gc | 59127.075* | 41116.722* | **25764.269*** | 1.438x* | 0.627x* |
| macos / js | 97042.496 | 99184.165 | **26370.925** | 0.978x | 0.272x |
| windows / native | 44225.716 | 41196.661 | **26859.711** | 1.074x | 0.652x |
| windows / wasm | 41020.284 | **37639.169** | 66326.843 | 1.09x | 1.762x |
| windows / wasm-gc | 25681.993 | **25675.223** | 25832.269 | 1x | 1.006x |
| windows / js | 130646.423* | 135898.099* | **30060.569*** | 0.961x* | 0.23x* |

## separators csv-quoted-4k, 4149 input bytes (param 0) (GiB/s)

| OS / backend | own-scalar | own-simd | reference | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1.542 | **7.644** | 1.487 | 4.957x | 5.142x |
| linux / wasm | 1.057 | **3.803** | 0.79 | 3.597x | 4.816x |
| linux / wasm-gc | 1.272 | **1.38** | 1.062 | 1.085x | 1.299x |
| linux / js | **0.803** | 0.769* | 0.538* | 0.958x* | 1.491x* |
| macos / native | 0.945* | **2.626*** | 0.736* | 2.778x* | 3.566x* |
| macos / wasm | 0.58* | **1.395*** | 0.536* | 2.404x* | 2.603x* |
| macos / wasm-gc | 0.694* | **0.708*** | 0.506* | 1.02x* | 1.4x* |
| macos / js | 0.313* | 0.327 | **0.458** | 1.046x* | 0.713x |
| windows / native | 0.963 | **2.939** | 0.915 | 3.052x | 3.212x |
| windows / wasm | 0.707 | **2.5** | 0.631 | 3.534x | 3.961x |
| windows / wasm-gc | 0.815 | **0.828** | 0.64 | 1.016x | 1.293x |
| windows / js | 0.406* | **0.418*** | 0.404* | 1.03x* | 1.033x* |

## separators csv-1m, 1048617 input bytes (param 0) (GiB/s)

| OS / backend | own-scalar | own-simd | reference | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1.826 | **7.157** | 1.386 | 3.919x | 5.164x |
| linux / wasm | 0.968* | **4.055** | 0.783* | 4.187x* | 5.18x* |
| linux / wasm-gc | **0.731*** | 0.723* | 0.673 | 0.989x* | 1.086x* |
| linux / js | **0.596** | 0.584 | 0.323* | 0.98x | 1.845x* |
| macos / native | 0.917* | **3.616*** | 0.896* | 3.943x* | 4.037x* |
| macos / wasm | 0.522 | **1.496*** | 0.492* | 2.867x* | 3.042x* |
| macos / wasm-gc | **0.684** | 0.668 | 0.522 | 0.977x | 1.31x |
| macos / js | 0.367 | **0.372** | 0.253 | 1.014x | 1.474x |
| windows / native | 0.79 | **2.988** | 0.81 | 3.782x | 3.69x |
| windows / wasm | 0.683 | **2.559** | 0.574 | 3.746x | 4.454x |
| windows / wasm-gc | 0.618* | **0.633** | 0.488 | 1.026x* | 1.298x |
| windows / js | 0.416 | **0.42** | 0.235* | 1.01x | 1.786x* |

## parse csv-1m, 1048617 input bytes (param 1) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.194* | 0.217 | **0.434** | 1.121x* | 0.499x |
| linux / wasm | 0.133 | **0.147** | 0.1 | 1.099x | 1.47x |
| linux / wasm-gc | 0.109* | 0.104* | **0.125*** | 0.951x* | 0.874x* |
| linux / js | 0.04* | 0.04* | **0.127*** | 1.019x* | 0.316x* |
| macos / native | 0.111* | 0.095* | **0.145*** | 0.858x* | 0.761x* |
| macos / wasm | **0.067** | 0.067* | 0.055 | 1x* | 1.222x |
| macos / wasm-gc | **0.088*** | 0.077* | 0.086* | 0.87x* | 1.022x* |
| macos / js | 0.034* | 0.033* | **0.088*** | 0.97x* | 0.384x* |
| windows / native | 0.06* | 0.064* | **0.092*** | 1.07x* | 0.69x* |
| windows / wasm | 0.092 | **0.102** | 0.064 | 1.109x | 1.599x |
| windows / wasm-gc | 0.075* | 0.08* | **0.082*** | 1.068x* | 0.977x* |
| windows / js | 0.031* | 0.031* | **0.102*** | 1.005x* | 0.303x* |

## Interpretation and bottleneck notes

SIMD strongly accelerates the **stage-1 separator bitmask pass** (`separators-*` from 4 KiB upward: `V128` compares + movemask and portable shift-fold prefix XOR replace upstream's carry-less multiply, avoiding `PCLMULQDQ` while scanning 64 bytes per iteration). In CI `separators` SIMD speedup over `own-scalar` is ~3.9–4.0x on native and ~3.2–3.8x on linear-memory `wasm` (and ~3.2–4.5x vs `reference`), whereas `wasm-gc` and `js` run scalar fallback for separator indexing (`SIMD/scalar` ~1.0x). **Full `parse` is slower than `core` on most backends** (best-ours vs `core` medians across the three OSes: ~0.72–0.73x on native, ~0.85–0.88x on `wasm-gc`, ~0.30–0.37x on `js`, and faster at ~1.46–1.52x on linear-memory `wasm`), and `parse` itself barely differs between `own-simd` and `own-scalar` (~1.0–1.1x SIMD/scalar). Causes: (1) input representation asymmetry — `core` receives an already-decoded UTF-16 `StringView` outside timing and scans/slices UTF-16 directly with zero UTF-8 decoding, while ours reads raw UTF-8 `BytesView` and validates/decodes every field; (2) per-field materialization — ours validates/unescapes and decodes each field via `core/encoding/utf8.decode` into a fresh `String` and allocates nested row arrays, whereas core's single-pass UTF-16 scan avoids per-field UTF-8 calls; (3) on `js` specifically, `@utf8.decode` delegates to the platform `new TextDecoder(...)` (`core/encoding/utf8/decode_js.mbt`), so calling it per field crosses into the native/V8 `TextDecoder` thousands of times per document, explaining why `js` is the weakest backend for `parse` relative to `core`. On linear-memory `wasm`, core's `utf8` decode is pure Wasm code without JS host boundary crossings and core's `StringView` scanning/allocation overhead is relatively heavier, letting our tight byte-index field loop edge ahead. On 48-byte short CSV below the 128-byte SIMD threshold `simd=true` also runs scalar.

## Runners

- linux · AMD EPYC 9V45 96-Core Processor (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · AMD EPYC 9V74 80-Core Processor                 (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
