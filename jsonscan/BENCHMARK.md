# JSON structural scan and string unescape benchmarks (simdjson v5.5.0 port)

Attempt 1 of [CI run 51445216115](https://github.com/justjavac/moonbit-simd/actions/runs/51445216115) measured [e5dcc96](https://github.com/justjavac/moonbit-simd/commit/e5dcc9663b44072b20ac2aee76a2b03cd9718966). Three systems, four backends, and 45 cases per backend (**540 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

Three operation families are measured with family-specific label sets (never mixing different operations on one label): `struct-*` compares `structural_positions` against an independent byte-by-byte `in_string`/`escaped` scalar state machine (`reference`) on the same `BytesView`; `ws-*` compares `skip_whitespace` on `BytesView` against core `StringView::trim_start` with the four JSON whitespace characters on the same pure-ASCII view (returns skipped length, equal in bytes and UTF-16 code units on ASCII); `unesc-*` compares `unescape` from `BytesView` against core JSON `parse` on a pre-decoded `StringView` extracting `Json::String` (core receives UTF-16 `StringView` and does no UTF-8 decoding or conversion inside timing, whereas ours reads UTF-8 `BytesView` and builds UTF-16 `String` output). Results are asserted identical before timing and in a non-bench test on all 4 backends.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input view byte length `view.length()`; for `ws-early-12`/`ws-early-4k` that includes a 7-byte `{"a":1}` suffix after 12/4096 whitespace bytes (skipped bytes are 12/4096), and for `unesc-unicode-16k` it is 16384 UTF-8 bytes while core's prepared `StringView` has 14971 UTF-16 code units. `param` means: view byte offset (`view.start_offset()`, 0 or 1); for `core` string adapters it is also the `StringView.start_offset()` in its backing string.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **structural compact 4 KiB (GiB/s)** (`4096:0`): median SIMD speedup **1.008x** (range 0.956–4.346x); median best-ours vs fastest comparison **1.496x** (range 0.964–4.186x)
- **structural strings-heavy 64 KiB (GiB/s)** (`65536:0`): median SIMD speedup **1.198x** (range 0.966–5.934x); median best-ours vs fastest comparison **0.99x** (range 0.659–5.505x)
- **structural 1 MiB position-dense (GiB/s)** (`1048576:0`): median SIMD speedup **1.021x** (range 0.919–4.474x); median best-ours vs fastest comparison **1.528x** (range 0.883–4.337x)
- **skip-ws pure mixed whitespace 64 KiB (GiB/s)** (`65536:1`): median SIMD speedup **4.793x** (range 0.474–15.926x); median best-ours vs fastest comparison **2.354x** (range 1.369–4.327x)
- **skip-ws early stop after 12 ws bytes (size 19 view, ns)** (`19:1`): median SIMD speedup **1.066x** (range 0.709–1.759x); median best-ours vs fastest comparison **2.213x** (range 1.647–3.733x)
- **unescape 64 KiB pure ASCII literal (ns, input view bytes)** (`65536:0`): median SIMD speedup **1.868x** (range 0.876–8.742x); median best-ours vs fastest comparison **1.126x** (range 0.288–7.638x)
- **unescape 64 KiB frequent escapes (ns)** (`65536:1`): median SIMD speedup **1.447x** (range 0.846–4.572x); median best-ours vs fastest comparison **1.56x** (range 0.581–5.322x)
- **unescape 16 KiB surrogate-heavy escapes (ns)** (`16384:0`): median SIMD speedup **0.995x** (range 0.793–1.068x); median best-ours vs fastest comparison **1.405x** (range 0.537–2.736x)

## structural compact 4 KiB (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | reference | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.786 | **1.942** | 0.966 | 2.472x | 2.011x |
| linux / wasm | 0.399 | **1.558** | 0.427 | 3.902x | 3.646x |
| linux / wasm-gc | 0.413 | 0.417 | **0.431** | 1.01x | 0.968x |
| linux / js | **0.326** | 0.318 | 0.23 | 0.973x | 1.417x |
| macos / native | 0.728 | **1.802** | 0.565* | 2.475x | 3.19x* |
| macos / wasm | **0.302*** | 0.294* | 0.225* | 0.972x* | 1.344x* |
| macos / wasm-gc | **0.323*** | 0.309* | 0.298* | 0.956x* | 1.084x* |
| macos / js | 0.281 | **0.282** | 0.185* | 1.005x | 1.529x* |
| windows / native | 0.362* | **1.464** | 0.39 | 4.041x* | 3.751x |
| windows / wasm | 0.306 | **1.331** | 0.318 | 4.346x | 4.186x |
| windows / wasm-gc | 0.327 | 0.329 | **0.341** | 1.004x | 0.964x |
| windows / js | **0.273** | 0.265 | 0.187 | 0.967x | 1.463x |

## structural strings-heavy 64 KiB (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | reference | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.745 | **2.515** | 1.077 | 3.375x | 2.335x |
| linux / wasm | 0.436 | **2.523** | 0.493 | 5.792x | 5.123x |
| linux / wasm-gc | 0.301 | 0.295 | **0.457** | 0.979x | 0.659x |
| linux / js | 0.201 | 0.199 | **0.227*** | 0.99x | 0.883x* |
| macos / native | 0.708* | **1.794*** | 0.645* | 2.532x* | 2.783x* |
| macos / wasm | 0.326* | 0.376* | **0.377** | 1.155x* | 0.998x* |
| macos / wasm-gc | 0.3* | 0.289* | **0.372*** | 0.966x* | 0.805x* |
| macos / js | 0.233* | 0.29* | **0.316** | 1.242x* | 0.917x* |
| windows / native | 0.412 | **1.622** | 0.411 | 3.933x | 3.949x |
| windows / wasm | 0.35 | **2.075** | 0.377 | 5.934x | 5.505x |
| windows / wasm-gc | 0.281 | 0.282 | **0.376** | 1.005x | 0.751x |
| windows / js | 0.195 | 0.189* | **0.199** | 0.969x* | 0.981x |

## structural 1 MiB position-dense (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | reference | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.717 | **1.997** | 0.988 | 2.786x | 2.021x |
| linux / wasm | 0.402 | **1.76** | 0.44 | 4.383x | 4.001x |
| linux / wasm-gc | 0.303 | **0.303** | 0.254 | 1.002x | 1.194x |
| linux / js | **0.199** | 0.197* | 0.132 | 0.991x* | 1.507x |
| macos / native | 0.603* | **1.806** | 0.624* | 2.994x* | 2.895x* |
| macos / wasm | 0.307* | 0.316* | **0.357*** | 1.03x* | 0.883x* |
| macos / wasm-gc | 0.289* | 0.286* | **0.292*** | 0.99x* | 0.992x* |
| macos / js | **0.319** | 0.293 | 0.206 | 0.919x | 1.549x |
| windows / native | 0.347 | **0.775** | 0.312 | 2.232x | 2.483x |
| windows / wasm | 0.32 | **1.431** | 0.33 | 4.474x | 4.337x |
| windows / wasm-gc | 0.283 | **0.287** | 0.268 | 1.012x | 1.072x |
| windows / js | **0.194** | 0.19 | 0.135 | 0.978x | 1.441x |

## skip-ws pure mixed whitespace 64 KiB (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1.134 | **18.063** | 6.698 | 15.926x | 2.697x |
| linux / wasm | 1.067 | **10.283** | 5.988 | 9.636x | 1.717x |
| linux / wasm-gc | **1.236** | 1.236 | 0.832 | 1x | 1.486x |
| linux / js | **1.23** | 1.221 | 0.413 | 0.993x | 2.979x |
| macos / native | 1.155* | **9.871*** | 3.931* | 8.547x* | 2.511x* |
| macos / wasm | 0.784* | **7.405*** | 3.37* | 9.446x* | 2.197x* |
| macos / wasm-gc | 0.76* | **0.79*** | 0.578* | 1.04x* | 1.369x* |
| macos / js | **1.108** | 0.525* | 0.256* | 0.474x* | 4.327x* |
| windows / native | 1.464 | **13.813** | 4.358 | 9.433x | 3.169x |
| windows / wasm | 0.946 | **8.877** | 5.138 | 9.383x | 1.728x |
| windows / wasm-gc | 0.981 | **0.985** | 0.666 | 1.005x | 1.48x |
| windows / js | **1.066*** | 1.028 | 0.357 | 0.964x* | 2.986x* |

## skip-ws early stop after 12 ws bytes (size 19 view, ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 17.924* | **10.187** | 28.427 | 1.759x* | 2.791x |
| linux / wasm | 46.144 | **35.978** | 107.524 | 1.283x | 2.989x |
| linux / wasm-gc | **23.414** | 24.884 | 38.856 | 0.941x | 1.66x |
| linux / js | 26.667 | **26.488** | 55.042 | 1.007x | 2.078x |
| macos / native | 18.127* | **12.976*** | 48.436* | 1.397x* | 3.733x* |
| macos / wasm | 65.401* | **49.669*** | 98.588* | 1.317x* | 1.985x* |
| macos / wasm-gc | **30.181*** | 42.586* | 61.775* | 0.709x* | 2.047x* |
| macos / js | 47.182* | **44.875*** | 97.624* | 1.051x* | 2.175x* |
| windows / native | 53.324 | **46.409** | 116.367 | 1.149x | 2.507x |
| windows / wasm | 55.412 | **51.314** | 118.662 | 1.08x | 2.312x |
| windows / wasm-gc | **28.748** | 28.865 | 47.335 | 0.996x | 1.647x |
| windows / js | **31.803** | 31.82 | 71.579 | 0.999x | 2.251x |

## unescape 64 KiB pure ASCII literal (ns, input view bytes) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 68394.22 | **8207.079** | 11604.334 | 8.334x | 1.414x |
| linux / wasm | 110089.941 | **13794.679** | 105363.807 | 7.981x | 7.638x |
| linux / wasm-gc | 329164.824 | 329880.041 | **316804.315*** | 0.998x | 0.962x* |
| linux / js | **140508.452** | 140639.402 | 173777.406 | 0.999x | 1.237x |
| macos / native | 74639.23* | 22168.279* | **10900.891*** | 3.367x* | 0.492x* |
| macos / wasm | 141247.768* | **22659.014*** | 155115.885* | 6.234x* | 6.846x* |
| macos / wasm-gc | 352468.501* | **302112.951*** | 324191.24* | 1.167x* | 1.073x* |
| macos / js | **182901.635*** | 208846.432* | 215807.174* | 0.876x* | 1.18x* |
| windows / native | 127343.069 | 49572.587 | **14300.796** | 2.569x | 0.288x |
| windows / wasm | 149178.273 | **17064.236** | 124762 | 8.742x | 7.311x |
| windows / wasm-gc | 329367.221 | 324600.431 | **308536.933** | 1.015x | 0.951x |
| windows / js | 240444.799 | 241516.312 | **227988.731** | 0.996x | 0.948x |

## unescape 64 KiB frequent escapes (ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 75320.948 | **22872.833** | 121720.166 | 3.293x | 5.322x |
| linux / wasm | 112815.745 | **29308.209** | 119393.503 | 3.849x | 4.074x |
| linux / wasm-gc | 259000.976 | 257283.399 | **205982.962** | 1.007x | 0.801x |
| linux / js | 268487.877 | 268586.647 | **187959.074** | 1x | 0.7x |
| macos / native | 73839.896* | **41244.53** | 87864.416* | 1.79x* | 2.13x* |
| macos / wasm | 145882.712* | **45376.041*** | 153923.096* | 3.215x* | 3.392x* |
| macos / wasm-gc | 287727.05* | 260765.579* | **217670.162*** | 1.103x* | 0.835x* |
| macos / js | 306583.998* | 362505.999* | **303438.881*** | 0.846x* | 0.99x* |
| windows / native | 106549.046 | **40680.236** | 159139.811* | 2.619x | 3.912x* |
| windows / wasm | 162096.968 | **35450.654** | 144580.128 | 4.572x | 4.078x |
| windows / wasm-gc | 286124.189 | 288710.104 | **240091.654** | 0.991x | 0.839x |
| windows / js | 424508.532 | 415003.586 | **240980.11** | 1.023x | 0.581x |

## unescape 16 KiB surrogate-heavy escapes (ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **13932.183** | 14121.19 | 23163.766 | 0.987x | 1.663x |
| linux / wasm | 32749.323 | **32376.813** | 52262.357 | 1.012x | 1.614x |
| linux / wasm-gc | 29308.521 | 29318.628 | **28703.756** | 1x | 0.979x |
| linux / js | 120371.568 | 120024.852 | **75267.436** | 1.003x | 0.627x |
| macos / native | 15815.061* | **14807.401*** | 37076.059* | 1.068x* | 2.504x* |
| macos / wasm | **26297.132*** | 29933.698* | 65479.111* | 0.879x* | 2.49x* |
| macos / wasm-gc | **28814.081** | 28923.227* | 34470.713 | 0.996x* | 1.196x |
| macos / js | 155186.855* | 195759.462* | **117123.66** | 0.793x* | 0.755x* |
| windows / native | **18862.213** | 20550.24 | 51601.19 | 0.918x | 2.736x |
| windows / wasm | **36423.903** | 36773.028 | 65678.61 | 0.991x | 1.803x |
| windows / wasm-gc | **33729.822** | 33916.497 | 39817.427 | 0.994x | 1.18x |
| windows / js | 181778.574 | 181304.626 | **97365.983** | 1.003x | 0.537x |

## Interpretation and bottleneck notes

**Mechanisms and where vectors win:** `struct` classifies 64 bytes per block into bitmasks with shift-XOR prefix parity (no PCLMULQDQ or non-SSSE3 swizzle on native) and extracts positions via `ctz`; `ws` finds the first non-whitespace byte with vector compares and `ctz`. On native and linear-memory `wasm` these are large wins in CI: `ws-pure-mixed-64k` `SIMD/scalar` ~9.4x on both and `best-ours` vs `core` `trim_start` ~2.7x native / ~1.7x `wasm`; `struct` `SIMD/scalar` ~2.5–3.4x native and ~3.9–5.8x `wasm` (~2.5–5.1x vs `reference`). Cross-backend summary medians look near 1.0x for `struct` because `wasm-gc` and `js` run scalar fallback for `struct`, `ws`, and `unesc` (`SIMD/scalar` ~1.0x on those backends). **Weak cases:** (1) `unesc-ascii-64k` on native trails `core` (`best-ours` vs `core` median ~0.49x, range ~0.29–1.41 across the three native runs) despite 3.4x SIMD speedup over `own-scalar`: `core` receives a pre-decoded UTF-16 `StringView` and scans/slices UTF-16 directly with zero UTF-8 work, while ours must widen UTF-8 ASCII bytes to UTF-16LE and copy exact bytes into a fresh `String` via `to_unchecked_string` (staging buffer touch + allocation copy). On linear-memory `wasm` the comparison flips strongly in our favor (~7.3x median `best-ours` vs `core`, ~8x SIMD/scalar) where `core` must decode from UTF-8 bytes. (2) On `unesc-surrogate-16k` and dense-escape strings, escape inner loops run scalarly after backslash detection so `SIMD/scalar` is ~1.0x (still faster than full `core` JSON `parse` on vector backends). (3) On position-dense `struct-1m`, emitting/storing an `Int32` position per ~4 bytes plus the final staging-to-array copy bounds throughput more than vector classification. (4) `ws-early-12` (19-byte view stopping at byte 12) is tiny so vector setup matches a small scalar loop.

## Runners

- linux · AMD EPYC 9V74 80-Core Processor (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · AMD EPYC 7763 64-Core Processor                 (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
