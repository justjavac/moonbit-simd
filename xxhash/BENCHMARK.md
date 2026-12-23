# XXH32 and XXH64 benchmarks (xxHash port)

Attempt 1 of [CI run 51448533305](https://github.com/justjavac/moonbit-simd/actions/runs/51448533305) measured [e5dcc96](https://github.com/justjavac/moonbit-simd/commit/e5dcc9663b44072b20ac2aee76a2b03cd9718966). Three systems, four backends, and 60 cases per backend (**720 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

`own-scalar` and `own-simd` call `xxh32`/`xxh64` or streaming constructors with `simd=false`/`true`. All `own` and `mooncrypt` adapters receive `BytesView` directly. `tonyfettes` (`xxh64` one-shot only) takes owned `Bytes`, so its adapter includes `data.to_owned()` inside every timed call; on these strict subviews that allocates and copies the whole view on every iteration.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: total input bytes read per timed call (sum across chunks for streaming). `param` means: view byte offset in backing storage (0, 1, or 3).

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **xxh32-medium (4096 bytes)** (`4096:0`): median SIMD speedup **0.999x** (range 0.739–1.038x); median best-ours vs fastest comparison **13.232x** (range 3.493–47.002x)
- **xxh32-bulk (1048576 bytes)** (`1048576:0`): median SIMD speedup **1x** (range 0.924–1.055x); median best-ours vs fastest comparison **14.103x** (range 2.876–49.514x)
- **xxh64-short (64 bytes)** (`64:0`): median SIMD speedup **0.985x** (range 0.677–1.202x); median best-ours vs fastest comparison **1.733x** (range 1.316–2.995x)
- **xxh64-medium (4096 bytes)** (`4096:0`): median SIMD speedup **0.999x** (range 0.842–1.138x); median best-ours vs fastest comparison **1.305x** (range 1.101–1.646x)
- **xxh64-bulk (1048576 bytes)** (`1048576:0`): median SIMD speedup **0.999x** (range 0.949–1.156x); median best-ours vs fastest comparison **1.659x** (range 1.277–4.52x)
- **stream31b-xxh64 (total 4096 bytes, param 1)** (`4096:1`): median SIMD speedup **1.004x** (range 0.833–1.083x); median best-ours vs fastest comparison **1.762x** (range 1.222–2.878x)
- **stream4k-xxh64 (total 1048576 bytes, param 0)** (`1048576:0`): median SIMD speedup **1.001x** (range 0.816–1.138x); median best-ours vs fastest comparison **10.683x** (range 3.618–39.611x)

## xxh32-medium (4096 bytes) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 5.42 | **5.432** | 0.528 | 1.002x | 10.29x |
| linux / wasm | 5.151 | **5.151** | 0.33 | 1x | 15.612x |
| linux / wasm-gc | **2.003** | 1.995 | 0.553 | 0.996x | 3.623x |
| linux / js | **1.765** | 1.762 | 0.038 | 0.998x | 46.455x |
| macos / native | 5.207* | **5.404*** | 0.809 | 1.038x* | 6.679x* |
| macos / wasm | **4.444*** | 3.286* | 0.234* | 0.739x* | 19.021x* |
| macos / wasm-gc | **1.799*** | 1.78* | 0.515* | 0.99x* | 3.493x* |
| macos / js | **2*** | 1.49* | 0.048* | 0.745x* | 42.021x* |
| windows / native | 5.403 | **5.405** | 0.498 | 1x | 10.853x |
| windows / wasm | **5.455** | 5.423 | 0.299 | 0.994x | 18.232x |
| windows / wasm-gc | **1.805** | 1.805 | 0.447 | 1x | 4.042x |
| windows / js | **1.509** | 1.508 | 0.032 | 1x | 47.002x |

## xxh32-bulk (1048576 bytes) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 5.531 | **5.531** | 0.532 | 1x | 10.39x |
| linux / wasm | **5.526** | 5.524 | 0.335 | 1x | 16.5x |
| linux / wasm-gc | **2.024** | 2.024 | 0.556 | 1x | 3.642x |
| linux / js | 1.796 | **1.796** | 0.036 | 1x | 49.508x |
| macos / native | **4.926*** | 4.621* | 0.829 | 0.938x* | 5.939x* |
| macos / wasm | 4.862* | **5.13*** | 0.27* | 1.055x* | 19.003x* |
| macos / wasm-gc | **1.623*** | 1.592* | 0.564* | 0.981x* | 2.876x* |
| macos / js | **2.133** | 1.971* | 0.049 | 0.924x* | 43.307x |
| windows / native | 5.845 | **5.903** | 0.504 | 1.01x | 11.707x |
| windows / wasm | **5.875** | 5.868 | 0.304 | 0.999x | 19.315x |
| windows / wasm-gc | **1.812** | 1.799 | 0.449 | 0.993x | 4.031x |
| windows / js | 1.519 | **1.529** | 0.031 | 1.007x | 49.514x |

## xxh64-short (64 bytes) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | tonyfettes | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| linux / native | **21.043** | 21.329 | 169.192 | 33.797 | 0.987x | 1.606x |
| linux / wasm | **49.958** | 55.057 | 388.208 | 85.603 | 0.907x | 1.714x |
| linux / wasm-gc | **51.691** | 52.023 | 152.796 | 68.04 | 0.994x | 1.316x |
| linux / js | **676.014** | 686.801 | 1912.608 | 2119.055* | 0.984x | 2.829x |
| macos / native | **15.435*** | 16.334* | 127.883* | 31.86* | 0.945x* | 2.064x* |
| macos / wasm | **54.044*** | 79.871* | 553.906* | 161.837* | 0.677x* | 2.995x* |
| macos / wasm-gc | 62.779* | **52.217*** | 161.776* | 79.23 | 1.202x* | 1.517x* |
| macos / js | **506.61** | 588.073* | 1535.437* | 888.182* | 0.861x* | 1.753x* |
| windows / native | 61.771 | **61.338** | 288.371 | 108.904 | 1.007x | 1.775x |
| windows / wasm | 71.628* | **65.758** | 423.063 | 112.653 | 1.089x* | 1.713x |
| windows / wasm-gc | 59.98 | **59.352** | 197.323* | 93.69* | 1.011x | 1.579x* |
| windows / js | **824.622** | 892.802* | 2294.324 | 1465.667 | 0.924x* | 1.777x |

## xxh64-medium (4096 bytes) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | tonyfettes | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| linux / native | **10.719** | 10.704 | 0.553 | 8.763 | 0.999x | 1.223x |
| linux / wasm | 9.72 | **9.915** | 0.275 | 7.758 | 1.02x | 1.278x |
| linux / wasm-gc | 2.171 | **2.175** | 0.538 | 1.891 | 1.002x | 1.15x |
| linux / js | **0.2** | 0.2 | 0.038 | 0.135 | 1x | 1.482x |
| macos / native | **8.961*** | 8.609* | 0.668* | 6.886* | 0.961x* | 1.301x* |
| macos / wasm | **9.039*** | 7.608* | 0.244* | 5.747* | 0.842x* | 1.573x* |
| macos / wasm-gc | 1.766* | **1.857** | 0.465* | 1.687* | 1.052x* | 1.101x* |
| macos / js | 0.251* | **0.285*** | 0.056* | 0.182* | 1.138x* | 1.57x* |
| windows / native | **9.96** | 9.905 | 0.569 | 6.052 | 0.995x | 1.646x |
| windows / wasm | **8.352** | 8.246 | 0.272 | 6.379 | 0.987x | 1.309x |
| windows / wasm-gc | **1.984** | 1.965 | 0.445 | 1.736 | 0.99x | 1.143x |
| windows / js | 0.165* | **0.165*** | 0.034 | 0.109 | 1.003x* | 1.513x* |

## xxh64-bulk (1048576 bytes) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | tonyfettes | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| linux / native | **11.057** | 11.002 | 0.557 | 6.642 | 0.995x | 1.665x |
| linux / wasm | **11.04** | 11.03 | 0.28 | 6.606 | 0.999x | 1.671x |
| linux / wasm-gc | 2.182 | **2.186** | 0.545 | 1.063 | 1.002x | 2.056x |
| linux / js | 0.209 | **0.209** | 0.037 | 0.126 | 1.001x | 1.654x |
| macos / native | 10.923* | **11.447** | 0.74* | 6.453* | 1.048x* | 1.774x* |
| macos / wasm | **9.435*** | 9.133* | 0.258* | 6.49* | 0.968x* | 1.454x* |
| macos / wasm-gc | **2.191*** | 2.188 | 0.532 | 1.716* | 0.999x* | 1.277x* |
| macos / js | **0.282*** | 0.268* | 0.052* | 0.174 | 0.949x* | 1.619x* |
| windows / native | **11.668** | 11.129* | 0.584 | 2.582 | 0.954x* | 4.52x |
| windows / wasm | **9.508** | 9.504 | 0.276 | 6.162 | 1x | 1.543x |
| windows / wasm-gc | **2.018** | 2.013 | 0.446 | 1.206 | 0.998x | 1.673x |
| windows / js | 0.112* | **0.129*** | 0.033* | 0.097* | 1.156x* | 1.33x* |

## stream31b-xxh64 (total 4096 bytes, param 1) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 3900.288 | **3892.921** | 7293.644 | 1.002x | 1.874x |
| linux / wasm | **8918.251** | 9021.348 | 14546.681 | 0.989x | 1.631x |
| linux / wasm-gc | **6077.567** | 6083.442 | 7428.767 | 0.999x | 1.222x |
| linux / js | 36501.958 | **35456.967** | 102044.446 | 1.029x | 2.878x |
| macos / native | **3925.839*** | 4710.707* | 7331.185* | 0.833x* | 1.867x* |
| macos / wasm | 11669.127* | **10772.557*** | 19302.356* | 1.083x* | 1.792x* |
| macos / wasm-gc | **7875.626*** | 8738.841* | 13642.352* | 0.901x* | 1.732x* |
| macos / js | 45921.729* | **45538.223*** | 89693.558* | 1.008x* | 1.97x* |
| windows / native | **5457.089** | 5496.723 | 8148.597 | 0.993x | 1.493x |
| windows / wasm | 10536.318 | **10366.919** | 16798.438 | 1.016x | 1.62x |
| windows / wasm-gc | 6369.621 | **6326.949** | 8828.996 | 1.007x | 1.395x |
| windows / js | 44023.403 | **43094.583*** | 123086.971* | 1.022x* | 2.856x* |

## stream4k-xxh64 (total 1048576 bytes, param 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 11.05 | **11.055** | 0.568 | 1x | 19.458x |
| linux / wasm | 10.634 | **10.635** | 0.28 | 1x | 37.956x |
| linux / wasm-gc | **2.163** | 2.147 | 0.551 | 0.992x | 3.926x |
| linux / js | 0.22 | **0.222** | 0.037 | 1.007x | 5.916x |
| macos / native | 8.806* | **9.903*** | 0.641* | 1.125x* | 15.45x* |
| macos / wasm | 8.626* | **9.315*** | 0.253* | 1.08x* | 36.801x* |
| macos / wasm-gc | **1.43*** | 1.167* | 0.395* | 0.816x* | 3.618x* |
| macos / js | 0.223* | **0.253*** | 0.052 | 1.138x* | 4.877x* |
| windows / native | 11.113 | **11.183** | 0.589 | 1.006x | 18.993x |
| windows / wasm | **10.801** | 10.77 | 0.273 | 0.997x | 39.611x |
| windows / wasm-gc | **1.991** | 1.989 | 0.456 | 0.999x | 4.369x |
| windows / js | 0.174 | **0.174** | 0.034 | 1.002x | 5.066x |

## Interpretation and bottleneck notes

**Why `simd=true` uses scalar lanes by measured policy here:** vector `i32x4` and two-`i64x2` stripe kernels are implemented and parity-tested, but disabled in default dispatch (`vector_stripes_enabled = false`). On native SSE2, `i32x4_mul` is emulated with `pmuludq` sequences and `i64x2_mul` lacks a single instruction, while vector rotates use variable-count shifts and four lanes collapse into one/two serial dependency chains. Four scalar `imul`/`ror` chains overlap via instruction-level parallelism and measured ~1.3x (XXH32) to ~1.8–2x (XXH64) faster than the vector chains on bulk inputs (and Wasm SIMD128 has no native `i64x2.mul` either). Therefore `own-simd` and `own-scalar` differ only by measurement noise, and SIMD speedup hovers around 1.0x — this is an honest non-SIMD default for XXH32/XXH64 on 128-bit vectors. Structurally, tight bulk stripe loops over `BytesView` avoid `mooncrypt`'s byte-by-byte buffer copy and per-stripe dispatch and avoid `tonyfettes`'s `to_owned()` copy cost (ours borrows the input view without materializing an owned `Bytes`); measured ratios are reported in the summary and tables above. Streaming with tiny 31-byte chunks is dominated by per-chunk state handling rather than stripe loops.

## Runners

- linux · INTEL(R) XEON(R) PLATINUM 8573C (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · AMD EPYC 7763 64-Core Processor                 (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
