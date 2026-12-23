# Hex codec benchmarks (hex-simd port)

Attempt 1 of [CI run 51437069902](https://github.com/justjavac/moonbit-simd/actions/runs/51437069902) measured [e5dcc96](https://github.com/justjavac/moonbit-simd/commit/e5dcc9663b44072b20ac2aee76a2b03cd9718966). Three systems, four backends, and 112 cases per backend (**1344 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

All adapters check results against independent spec references before timing. `decode` passes `core` a pre-decoded `StringView` while ours and `moonbase` take `BytesView`; each is given its native zero-conversion input view. `is_valid` compares against an independent scalar reference because neither core nor moonbase exposes a non-allocating even-length hex validator.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input bytes read per timed call (binary bytes for encode/encode_bytes, hex text bytes for decode/is_valid). `param` means: input view byte offset in backing storage (0 or 1).

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **encode String, 16 binary input bytes** (`16:0`): median SIMD speedup **0.948x** (range 0.731–1.163x); median best-ours vs fastest comparison **0.934x** (range 0.843–2.592x)
- **encode_bytes, 64 binary input bytes** (`64:0`): median SIMD speedup **1.228x** (range 0.918–2.858x); median best-ours vs fastest comparison **9.011x** (range 3.103–28.285x)
- **encode_bytes, 4096 binary input bytes** (`4096:0`): median SIMD speedup **2.098x** (range 0.82–5.334x); median best-ours vs fastest comparison **21.712x** (range 6.906–54.254x)
- **encode String, 1048576 binary input bytes** (`1048576:0`): median SIMD speedup **1.264x** (range 0.995–3.42x); median best-ours vs fastest comparison **1.035x** (range 0.591–3.165x)
- **decode, 32 hex input bytes (param 0)** (`32:0`): median SIMD speedup **1.007x** (range 0.893–2.16x); median best-ours vs fastest comparison **1.921x** (range 0.829–4.024x)
- **decode, 8192 hex input bytes (param 0)** (`8192:0`): median SIMD speedup **2.188x** (range 0.816–5.711x); median best-ours vs fastest comparison **2.444x** (range 1.151–37.581x)
- **is_valid, 8192 hex input bytes** (`8192:0`): median SIMD speedup **5.055x** (range 0.927–14.419x); median best-ours vs fastest comparison **6.982x** (range 1.638–35.632x)
- **is_valid, 2097152 hex input bytes** (`2097152:0`): median SIMD speedup **4.518x** (range 0.977–16.512x); median best-ours vs fastest comparison **7.339x** (range 1.973–36.586x)
- **decode, 2097152 hex input bytes (param 1)** (`2097152:1`): median SIMD speedup **1.533x** (range 0.917–6.824x); median best-ours vs fastest comparison **2.478x** (range 1.398–20.752x)

## encode String, 16 binary input bytes (ns)

| OS / backend | own-scalar | own-simd | core | moonbase | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| linux / native | 36.509* | 37.733 | **31.345** | 132.138 | 0.968x* | 0.859x* |
| linux / wasm | 104.205 | 105.452* | **90.741*** | 291.562 | 0.988x* | 0.871x* |
| linux / wasm-gc | **85.833** | 93.883* | 121.518 | 178.628 | 0.914x* | 1.416x |
| linux / js | 347.934 | 381.391 | **329.394** | 358.266 | 0.912x | 0.947x |
| macos / native | 38.187* | 52.221* | **32.199** | 145.539 | 0.731x* | 0.843x* |
| macos / wasm | 215.071* | 184.929* | **165.736*** | 515.198* | 1.163x* | 0.896x* |
| macos / wasm-gc | **129.857*** | 142.29* | 180.264* | 191.083 | 0.913x* | 1.388x* |
| macos / js | **266.76*** | 325.017* | 305.628* | 313.773 | 0.821x* | 1.146x* |
| windows / native | 141.856 | **140.676** | 543.613 | 364.616* | 1.008x | 2.592x* |
| windows / wasm | 117.648 | 121.106 | **107.814*** | 327.831 | 0.971x | 0.916x* |
| windows / wasm-gc | **105.88*** | 110.443* | 143.979* | 212.287* | 0.959x* | 1.36x* |
| windows / js | 383.619 | 409.414 | **353.743** | 426.742* | 0.937x | 0.922x |

## encode_bytes, 64 binary input bytes (GiB/s)

| OS / backend | own-scalar | own-simd | moonbase | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.953 | **2.391** | 0.119 | 2.507x | 20.077x |
| linux / wasm | 0.562 | **0.927** | 0.098 | 1.648x | 9.443x |
| linux / wasm-gc | 0.615 | **0.623** | 0.075 | 1.013x | 8.331x |
| linux / js | **0.04*** | 0.037* | 0.013* | 0.924x* | 3.103x* |
| macos / native | 0.692* | **1.977*** | 0.07* | 2.858x* | 28.285x* |
| macos / wasm | 0.442* | **0.647*** | 0.06* | 1.464x* | 10.78x* |
| macos / wasm-gc | 0.373* | **0.374*** | 0.048* | 1.003x* | 7.762x* |
| macos / js | 0.202* | **0.219*** | 0.025* | 1.086x* | 8.937x* |
| windows / native | 0.465 | **0.637** | 0.064 | 1.371x | 9.933x |
| windows / wasm | 0.494 | **0.82** | 0.09 | 1.659x | 9.084x |
| windows / wasm-gc | **0.481*** | 0.441* | 0.054* | 0.918x* | 8.903x* |
| windows / js | 0.104 | **0.105*** | 0.017 | 1.005x* | 6.003x* |

## encode_bytes, 4096 binary input bytes (GiB/s)

| OS / backend | own-scalar | own-simd | moonbase | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1.495 | **6.128** | 0.168 | 4.098x | 36.562x |
| linux / wasm | 1.126 | **5.109** | 0.213 | 4.537x | 23.99x |
| linux / wasm-gc | **0.753** | 0.752 | 0.085 | 1x | 8.895x |
| linux / js | **0.449** | 0.449 | 0.025 | 1x | 18.201x |
| macos / native | 1.403* | **4.485*** | 0.083* | 3.197x* | 54.254x* |
| macos / wasm | 0.699* | **3.727*** | 0.163* | 5.334x* | 22.869x* |
| macos / wasm-gc | **0.515*** | 0.512* | 0.075* | 0.995x* | 6.906x* |
| macos / js | **0.574** | 0.471* | 0.028* | 0.82x* | 20.555x* |
| windows / native | 1.285 | **4.589** | 0.125 | 3.571x | 36.683x |
| windows / wasm | 1.038 | **4.482** | 0.135* | 4.319x | 33.206x* |
| windows / wasm-gc | **0.624*** | 0.589* | 0.076 | 0.943x* | 8.215x* |
| windows / js | **0.314** | 0.312 | 0.025 | 0.996x | 12.52x |

## encode String, 1048576 binary input bytes (GiB/s)

| OS / backend | own-scalar | own-simd | core | moonbase | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1.096 | 1.549 | **1.551** | 0.249 | 1.413x | 0.999x |
| linux / wasm | 0.752 | 1.47 | 1.493 | **1.512** | 1.956x | 0.972x |
| linux / wasm-gc | 0.128 | **0.129** | 0.101 | 0.074 | 1.014x | 1.285x |
| linux / js | 0.009* | 0.009* | 0.01* | **0.01*** | 1.066x* | 0.931x* |
| macos / native | 0.822* | 1.179* | **1.994*** | 0.081* | 1.434x* | 0.591x* |
| macos / wasm | 0.689* | 2.358* | 2.009* | **2.517*** | 3.42x* | 0.937x* |
| macos / wasm-gc | 0.129* | **0.132*** | 0.105* | 0.094* | 1.016x* | 1.256x* |
| macos / js | 0.007* | **0.011*** | 0.008* | 0.01* | 1.626x* | 1.181x* |
| windows / native | 0.266 | **0.297** | 0.03 | 0.094 | 1.115x | 3.165x |
| windows / wasm | 0.723 | 1.472 | 1.516 | **1.527** | 2.035x | 0.964x |
| windows / wasm-gc | **0.135** | 0.134 | 0.1 | 0.075 | 0.995x | 1.349x |
| windows / js | 0.009* | **0.009*** | 0.008* | 0.008* | 1.038x* | 1.072x* |

## decode, 32 hex input bytes (param 0) (ns)

| OS / backend | own-scalar | own-simd | core | moonbase | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| linux / native | 42.75 | **22.821*** | 27.185 | 141.253* | 1.873x* | 1.191x* |
| linux / wasm | 88.246 | **57.889** | 60.286 | 336.517 | 1.524x | 1.041x |
| linux / wasm-gc | **50.894** | 54.275 | 96.149 | 281.919 | 0.938x | 1.889x |
| linux / js | **78.354** | 83.483 | 228.576 | 808.352 | 0.939x | 2.917x |
| macos / native | 62.945* | 39.788* | **32.986*** | 195.654* | 1.582x* | 0.829x* |
| macos / wasm | 77.945 | 55.803 | **55.15** | 399.265* | 1.397x | 0.988x |
| macos / wasm-gc | **50.276** | 51.14* | 137.875* | 304.994 | 0.983x* | 2.742x* |
| macos / js | **71.978*** | 73.105* | 289.607* | 967.235* | 0.985x* | 4.024x* |
| windows / native | 102.163 | **99.313*** | 307.168 | 389.455 | 1.029x* | 3.093x* |
| windows / wasm | 148.316* | 68.68* | **68.326** | 392.745* | 2.16x* | 0.995x* |
| windows / wasm-gc | **57*** | 61.234* | 111.313* | 403.802* | 0.931x* | 1.953x* |
| windows / js | **75.537** | 84.542 | 244.519 | 1027.706 | 0.893x | 3.237x |

## decode, 8192 hex input bytes (param 0) (GiB/s)

| OS / backend | own-scalar | own-simd | core | moonbase | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1.621 | **8.528** | 2.054 | 0.414 | 5.26x | 4.153x |
| linux / wasm | 0.839 | **3.807** | 1.867 | 0.18 | 4.535x | 2.039x |
| linux / wasm-gc | 1.121 | **1.132** | 0.452 | 0.134 | 1.01x | 2.504x |
| linux / js | 0.453* | **0.818** | 0.169 | 0.047 | 1.806x* | 4.847x |
| macos / native | 2.137* | **5.492*** | 4.77* | 0.297* | 2.57x* | 1.151x* |
| macos / wasm | 0.863* | **4.931*** | 2.991* | 0.185* | 5.711x* | 1.648x* |
| macos / wasm-gc | **0.912*** | 0.809* | 0.476 | 0.146* | 0.887x* | 1.914x* |
| macos / js | **0.692*** | 0.564* | 0.16* | 0.058* | 0.816x* | 4.325x* |
| windows / native | 2.446 | **6.89** | 0.134 | 0.183 | 2.817x | 37.581x |
| windows / wasm | 0.777 | **3.549** | 1.74 | 0.168 | 4.565x | 2.039x |
| windows / wasm-gc | **0.862*** | 0.834* | 0.362* | 0.106* | 0.968x* | 2.384x* |
| windows / js | 0.571* | **0.699** | 0.103* | 0.049 | 1.223x* | 6.752x* |

## is_valid, 8192 hex input bytes (GiB/s)

| OS / backend | own-scalar | own-simd | reference | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1.46 | **18.979** | 1.367 | 12.997x | 13.88x |
| linux / wasm | 1.215 | **17.52** | 0.497 | 14.419x | 35.271x |
| linux / wasm-gc | **1.097** | 1.017* | 0.522 | 0.927x* | 2.102x |
| linux / js | **1.274** | 1.184 | 0.599 | 0.929x | 2.125x |
| macos / native | 1.67* | **14.817*** | 1.267* | 8.872x* | 11.694x* |
| macos / wasm | 1.245* | **17.07** | 0.623 | 13.706x* | 27.39x |
| macos / wasm-gc | 0.775* | **0.777*** | 0.474 | 1.002x* | 1.638x* |
| macos / js | 1.038 | **1.284*** | 0.566 | 1.237x* | 2.27x* |
| windows / native | 1.245 | **16.448** | 0.953 | 13.208x | 17.257x |
| windows / wasm | 1.099 | **15.761** | 0.442* | 14.34x | 35.632x* |
| windows / wasm-gc | **1.025** | 1.001 | 0.487 | 0.976x | 2.105x |
| windows / js | **1.199** | 1.198 | 0.571 | 0.999x | 2.102x |

## is_valid, 2097152 hex input bytes (GiB/s)

| OS / backend | own-scalar | own-simd | reference | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1.484* | **16.701** | 1.38 | 11.255x* | 12.105x |
| linux / wasm | 1.211 | **16.548** | 0.498 | 13.67x | 33.258x |
| linux / wasm-gc | **1.107** | 1.081 | 0.519 | 0.977x | 2.133x |
| linux / js | **1.201** | 1.176 | 0.605 | 0.979x | 1.985x |
| macos / native | 1.776* | **14.079*** | 0.861* | 7.928x* | 16.348x* |
| macos / wasm | 1.247* | **20.589** | 0.793 | 16.512x* | 25.972x |
| macos / wasm-gc | 0.807* | **0.894** | 0.453* | 1.108x* | 1.973x* |
| macos / js | 1.154* | **1.203*** | 0.468* | 1.042x* | 2.573x* |
| windows / native | 1.24 | **15.673*** | 1.005 | 12.641x* | 15.595x* |
| windows / wasm | 0.966* | **14.625*** | 0.4* | 15.147x* | 36.586x* |
| windows / wasm-gc | **0.998** | 0.995 | 0.475* | 0.998x | 2.102x* |
| windows / js | 1.196 | **1.198** | 0.574 | 1.002x | 2.088x |

## decode, 2097152 hex input bytes (param 1) (GiB/s)

| OS / backend | own-scalar | own-simd | core | moonbase | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1.576 | **7.921** | 2.019 | 0.389 | 5.027x | 3.923x |
| linux / wasm | 0.843 | **3.69** | 1.836 | 0.176 | 4.377x | 2.009x |
| linux / wasm-gc | **0.886** | 0.874 | 0.368 | 0.104 | 0.987x | 2.407x |
| linux / js | 0.545* | **0.681*** | 0.137 | 0.022 | 1.25x* | 4.963x* |
| macos / native | 2.253* | **6.335*** | 4.533* | 0.271* | 2.813x* | 1.398x* |
| macos / wasm | 1.027 | **7.008** | 4.132* | 0.218 | 6.824x | 1.696x* |
| macos / wasm-gc | **0.893*** | 0.838* | 0.355* | 0.116* | 0.938x* | 2.513x* |
| macos / js | 0.708* | **0.79*** | 0.174 | 0.028* | 1.116x* | 4.537x* |
| windows / native | 1.574 | **2.86** | 0.13 | 0.138 | 1.817x | 20.752x |
| windows / wasm | 0.769 | **3.513** | 1.694 | 0.154* | 4.57x | 2.074x |
| windows / wasm-gc | **0.875** | 0.86 | 0.358 | 0.102 | 0.982x | 2.442x |
| windows / js | **0.561*** | 0.515* | 0.124 | 0.014 | 0.917x* | 4.534x* |

## Interpretation and bottleneck notes

Bulk `decode` and `is_valid` on native and linear-memory `wasm` use `V128` saturating arithmetic and lane bitmasks that avoid byte swizzles (which scalarize on this toolchain's native SSE2 build). In CI, `is_valid` SIMD/scalar medians reach ~13.0x on native and ~14.3x on `wasm` (~13.9x/~35x vs the independent scalar `reference`), and bulk `encode_bytes` (4 KiB) reaches ~3.6x/~4.5x SIMD speedup on native/`wasm` and ~24–37x over `moonbase` decode-encode comparisons as tabled. `wasm-gc` and `js` run scalar fallback for these kernels, so their `SIMD/scalar` ratio is ~1.0x and pulls down cross-backend summary medians. Weak cases: bulk `encode` to `String` at 1 MiB is near parity with `core` (median best-ours vs core/moonbase ~1.0x on native, ~0.96x on `wasm`) because producing a UTF-16 `String` writes and copies multi-megabyte UTF-16 staging buffers, making allocation and memory copies the bottleneck rather than hex arithmetic. Tiny inputs (`encode` at 16 bytes, `decode` at 32 bytes) are dominated by result allocation and call overhead: `encode` 16-byte `best-ours` medians sit around ~0.86–0.95x of comparisons on native/wasm/js and `SIMD/scalar` is ~0.9–1.0x.

## Runners

- linux · INTEL(R) XEON(R) PLATINUM 8573C (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · INTEL(R) XEON(R) PLATINUM 8573C (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
