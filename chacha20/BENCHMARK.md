# ChaCha20 benchmarks (RFC 8439, chacha20 0.10.2 port)

Attempt 1 of [CI run 51452698858](https://github.com/justjavac/moonbit-simd/actions/runs/51452698858) measured [e5dcc96](https://github.com/justjavac/moonbit-simd/commit/e5dcc9663b44072b20ac2aee76a2b03cd9718966). Three systems, four backends, and 33 cases per backend (**396 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

`stream` and `block` use `Cipher` instances prebuilt outside timing for every label, while every `xor` call allocates its fresh output `Bytes` inside timing. `setup-xor` includes `Cipher::new(key)` inside the timer for all three labels. All timed calls use fixed nonce/counter inputs and verify identical output against an independent ChaCha20 reference before timing.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input bytes read per call for `stream`/`setup-xor`; keystream bytes produced per block (64) for `block` (not input bytes read). `param` means: view byte offset for `stream` (0 or 1) and `setup-xor` (0); block counter value for `block` (0 or 1). XOR counter is fixed to 1.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **stream xor (prebuilt Cipher), 64 bytes at offset 0** (`64:0`): median SIMD speedup **0.985x** (range 0.581–1.44x); median best-ours vs fastest comparison **3.858x** (range 2.014–6.978x)
- **stream xor (prebuilt Cipher), 256 bytes at offset 0** (`256:0`): median SIMD speedup **1.227x** (range 1.004–1.921x); median best-ours vs fastest comparison **3.974x** (range 3.06–16.011x)
- **stream xor (prebuilt Cipher), 4096 bytes at offset 0** (`4096:0`): median SIMD speedup **1.221x** (range 0.934–2.327x); median best-ours vs fastest comparison **4.745x** (range 2.94–22.294x)
- **stream xor (prebuilt Cipher), 1048576 bytes at offset 0** (`1048576:0`): median SIMD speedup **1.216x** (range 0.99–2.355x); median best-ours vs fastest comparison **5.024x** (range 2.983–22.565x)
- **stream xor (prebuilt Cipher), 1048576 bytes at offset 1** (`1048576:1`): median SIMD speedup **1.266x** (range 0.997–2.323x); median best-ours vs fastest comparison **5.054x** (range 2.962–22.841x)
- **setup-xor (Cipher::new + xor), 4096 bytes** (`4096:0`): median SIMD speedup **1.221x** (range 0.96–2.29x); median best-ours vs fastest comparison **4.949x** (range 2.989–22x)
- **setup-xor (Cipher::new + xor), 1048576 bytes** (`1048576:0`): median SIMD speedup **1.251x** (range 0.993–2.308x); median best-ours vs fastest comparison **5.027x** (range 2.933–22.377x)
- **block, one 64-byte keystream block (counter 0)** (`64:0`): median SIMD speedup **0.999x** (range 0.783–1.223x); median best-ours vs fastest comparison **4.293x** (range 2.202–7.588x)

## stream xor (prebuilt Cipher), 64 bytes at offset 0 (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **111.713** | 114.392 | 413.297 | 0.977x | 3.7x |
| linux / wasm | 179.173* | **175.35** | 1223.552 | 1.022x* | 6.978x |
| linux / wasm-gc | 148.771 | **148.617** | 534.067 | 1.001x | 3.594x |
| linux / js | **254.692** | 438.672 | 1200.2 | 0.581x | 4.712x |
| macos / native | 241.54* | **167.742*** | 337.763* | 1.44x* | 2.014x* |
| macos / wasm | **308.585*** | 319.791* | 1766.979* | 0.965x* | 5.726x* |
| macos / wasm-gc | **243.514*** | 245.213* | 977.819* | 0.993x* | 4.015x* |
| macos / js | **456.348*** | 784.01* | 1463.521* | 0.582x* | 3.207x* |
| windows / native | **216.368** | 221.501* | 760.766 | 0.977x* | 3.516x |
| windows / wasm | 227.423* | **219.675** | 1290.8 | 1.035x* | 5.876x |
| windows / wasm-gc | **175.045** | 176.308 | 591.147* | 0.993x | 3.377x* |
| windows / js | **301.282** | 489.439* | 1247.94 | 0.616x* | 4.142x |

## stream xor (prebuilt Cipher), 256 bytes at offset 0 (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.604 | **1.016** | 0.159 | 1.682x | 6.386x |
| linux / wasm | 0.457 | **0.855** | 0.054 | 1.871x | 15.727x |
| linux / wasm-gc | 0.447 | **0.451** | 0.118 | 1.008x | 3.817x |
| linux / js | 0.135 | **0.144*** | 0.047 | 1.065x* | 3.09x* |
| macos / native | 0.375* | **0.639*** | 0.209* | 1.702x* | 3.06x* |
| macos / wasm | 0.342* | **0.55*** | 0.034* | 1.607x* | 16.011x* |
| macos / wasm-gc | 0.284* | **0.288*** | 0.07* | 1.011x* | 4.131x* |
| macos / js | 0.121* | **0.133** | 0.043* | 1.103x* | 3.11x* |
| windows / native | 0.437 | **0.591** | 0.099 | 1.35x | 5.99x |
| windows / wasm | 0.42 | **0.806** | 0.052 | 1.921x | 15.581x |
| windows / wasm-gc | 0.411 | **0.414** | 0.116 | 1.009x | 3.585x |
| windows / js | 0.145 | **0.146** | 0.046 | 1.004x | 3.175x |

## stream xor (prebuilt Cipher), 4096 bytes at offset 0 (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.64 | **1.146** | 0.164 | 1.792x | 7x |
| linux / wasm | 0.573 | **1.121** | 0.059 | 1.958x | 19.152x |
| linux / wasm-gc | 0.455 | **0.456** | 0.12 | 1.003x | 3.795x |
| linux / js | 0.284 | **0.285** | 0.058 | 1.002x | 4.952x |
| macos / native | 0.416 | **0.673*** | 0.229* | 1.618x* | 2.94x* |
| macos / wasm | 0.397* | **0.683*** | 0.044* | 1.721x* | 15.439x* |
| macos / wasm-gc | **0.314*** | 0.293* | 0.076* | 0.934x* | 4.155x* |
| macos / js | **0.153*** | 0.144* | 0.034* | 0.937x* | 4.538x* |
| windows / native | 0.534 | **0.768** | 0.104 | 1.436x | 7.348x |
| windows / wasm | 0.512 | **1.191** | 0.053 | 2.327x | 22.294x |
| windows / wasm-gc | 0.439 | **0.442** | 0.119 | 1.005x | 3.7x |
| windows / js | **0.236** | 0.235 | 0.053 | 0.995x | 4.421x |

## stream xor (prebuilt Cipher), 1048576 bytes at offset 0 (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.629 | **1.115** | 0.165 | 1.771x | 6.766x |
| linux / wasm | 0.569 | **1.098** | 0.06 | 1.931x | 18.369x |
| linux / wasm-gc | 0.391 | **0.392** | 0.108 | 1.001x | 3.613x |
| linux / js | 0.298 | **0.298** | 0.056 | 1x | 5.306x |
| macos / native | 0.414* | **0.694*** | 0.233* | 1.677x* | 2.983x* |
| macos / wasm | 0.404* | **0.692*** | 0.039* | 1.712x* | 17.571x* |
| macos / wasm-gc | 0.235* | **0.243*** | 0.056* | 1.034x* | 4.344x* |
| macos / js | **0.158*** | 0.157* | 0.041 | 0.99x* | 3.827x* |
| windows / native | 0.482 | **0.673** | 0.103 | 1.398x | 6.542x |
| windows / wasm | 0.514 | **1.21** | 0.054 | 2.355x | 22.565x |
| windows / wasm-gc | 0.405 | **0.405** | 0.113 | 1.001x | 3.595x |
| windows / js | 0.246 | **0.246** | 0.052 | 1x | 4.741x |

## stream xor (prebuilt Cipher), 1048576 bytes at offset 1 (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.631 | **1.117** | 0.166 | 1.77x | 6.736x |
| linux / wasm | 0.573 | **1.101** | 0.06 | 1.922x | 18.434x |
| linux / wasm-gc | **0.394** | 0.394 | 0.111 | 0.998x | 3.569x |
| linux / js | **0.302** | 0.301 | 0.056 | 0.997x | 5.353x |
| macos / native | 0.447* | **0.649*** | 0.219* | 1.451x* | 2.962x* |
| macos / wasm | 0.423* | **0.745*** | 0.039* | 1.761x* | 19.241x* |
| macos / wasm-gc | 0.236* | **0.268*** | 0.059* | 1.137x* | 4.559x* |
| macos / js | 0.16* | **0.17*** | 0.044* | 1.061x* | 3.828x* |
| windows / native | 0.484 | **0.674** | 0.103 | 1.394x | 6.518x |
| windows / wasm | 0.523 | **1.216** | 0.053 | 2.323x | 22.841x |
| windows / wasm-gc | **0.405** | 0.404 | 0.114 | 0.998x | 3.542x |
| windows / js | 0.242 | **0.245** | 0.052 | 1.011x | 4.754x |

## setup-xor (Cipher::new + xor), 4096 bytes (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 5943.376 | **3317.145** | 22695.63 | 1.792x | 6.842x |
| linux / wasm | 6689.003 | **3461.289** | 65187.915 | 1.933x | 18.833x |
| linux / wasm-gc | **8423.757** | 8432.191 | 31770.689 | 0.999x | 3.772x |
| linux / js | **12779.032** | 12810.025 | 66589.95 | 0.998x | 5.211x |
| macos / native | 8800.885* | **4877.188*** | 14579.849* | 1.804x* | 2.989x* |
| macos / wasm | 10183.457* | **6033.336*** | 95950.233* | 1.688x* | 15.903x* |
| macos / wasm-gc | 15250.033* | **15228.244*** | 61400.87* | 1.001x* | 4.032x* |
| macos / js | **21904.825*** | 22816.702 | 80329.085* | 0.96x* | 3.667x* |
| windows / native | 7109.96 | **4936.476** | 36198.452 | 1.44x | 7.333x |
| windows / wasm | 7426.087 | **3242.216** | 71330.179 | 2.29x | 22x |
| windows / wasm-gc | **8628.136** | 8682.385 | 31830.168 | 0.994x | 3.689x |
| windows / js | **15263.58** | 15417.485 | 71535.197 | 0.99x | 4.687x |

## setup-xor (Cipher::new + xor), 1048576 bytes (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.634 | **1.123** | 0.166 | 1.77x | 6.758x |
| linux / wasm | 0.57 | **1.09** | 0.059 | 1.913x | 18.411x |
| linux / wasm-gc | **0.396** | 0.394 | 0.112 | 0.997x | 3.546x |
| linux / js | **0.302** | 0.301 | 0.056 | 0.996x | 5.34x |
| macos / native | 0.448* | **0.845*** | 0.288* | 1.887x* | 2.933x* |
| macos / wasm | 0.42* | **0.664*** | 0.04* | 1.582x* | 16.508x* |
| macos / wasm-gc | 0.239* | **0.273*** | 0.058* | 1.143x* | 4.678x* |
| macos / js | 0.15* | **0.154*** | 0.038* | 1.023x* | 4.057x* |
| windows / native | 0.485 | **0.659** | 0.102 | 1.359x | 6.447x |
| windows / wasm | 0.52 | **1.2** | 0.054 | 2.308x | 22.377x |
| windows / wasm-gc | **0.404** | 0.402 | 0.114 | 0.993x | 3.553x |
| windows / js | 0.24 | **0.245** | 0.052 | 1.021x | 4.715x |

## block, one 64-byte keystream block (counter 0) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **104.651** | 104.925 | 404.162 | 0.997x | 3.862x |
| linux / wasm | 158.014 | **149.61** | 1135.265 | 1.056x | 7.588x |
| linux / wasm-gc | **132.704** | 135.559 | 439.563 | 0.979x | 3.312x |
| linux / js | **171.217** | 172.196 | 1041.818 | 0.994x | 6.085x |
| macos / native | 185.168* | **154.305*** | 339.76* | 1.2x* | 2.202x* |
| macos / wasm | **299.121*** | 382.25* | 1712.851* | 0.783x* | 5.726x* |
| macos / wasm-gc | 197.192* | **190.007*** | 835.378* | 1.038x* | 4.397x* |
| macos / js | 290.934* | **284.007*** | 1189.747* | 1.024x* | 4.189x* |
| windows / native | **203.177** | 203.219 | 767.416 | 1x | 3.777x |
| windows / wasm | 197.756 | **161.748** | 1221.497 | 1.223x | 7.552x |
| windows / wasm-gc | **144.001** | 150.912 | 418.943 | 0.954x | 2.909x |
| windows / js | **197.312** | 198.277 | 1077.486 | 0.995x | 5.461x |

## Interpretation and bottleneck notes

Native multi-block `xor` (>= 256 B) uses four-block lane-parallel `i32x4` batches with zero in-round lane shuffles, avoiding native SSE2 scalarized byte shuffles; linear-memory `wasm` uses `V128` row kernels. In CI `stream` >= 256 B gives ~1.6–1.7x (`native`) and ~1.9x (`wasm`) SIMD speedup over `own-scalar` and ~4–20x over `mooncrypt` (which assembles words byte-by-byte and copies its output buffer). **Weak cases and scalar policies:** (1) Native `block` and native `xor` below 256 bytes intentionally run our scalar word kernel because native variable-count `i32x4` shifts and scalarized lane shuffles made single-block SIMD slower than scalar words, so `own-simd` ~= `own-scalar` there (~1.0x). (2) On `js` and `wasm-gc`, `dispatch_fallback.mbt` `xor_simd` simply calls `scalar_xor` through an extra wrapper hop: on tiny 64-byte `stream` calls on `js` this non-inlined extra call/branch measures ~0.58x of direct `simd=false` latency in CI (on `wasm-gc` it is ~0.99x), while output bytes are identical. (3) At bulk 1 MiB, fresh output allocation/zero-filling and cache/memory traffic temper SIMD gains relative to L2-resident sizes.

## Runners

- linux · Intel(R) Xeon(R) 6975P-C (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · AMD EPYC 9V74 80-Core Processor                 (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
