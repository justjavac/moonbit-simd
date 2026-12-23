# UTF-8 and UTF-16LE byte transcoding benchmarks (simdutf v9.6.0 port)

Attempt 1 of [CI run 51445244463](https://github.com/justjavac/moonbit-simd/actions/runs/51445244463) measured [e5dcc96](https://github.com/justjavac/moonbit-simd/commit/e5dcc9663b44072b20ac2aee76a2b03cd9718966). Three systems, four backends, and 60 cases per backend (**720 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

All three labels receive the same prepared `BytesView` with zero adapter input conversion inside timing. Ours `u8-to-u16`/`u16-to-u8` converts directly from `Bytes` to fresh `Bytes` without a `String` intermediate. Because core has no direct byte-to-byte transcoding functions, `core` composes `utf8.decode` (`ignore_bom=false`) + `utf16.encode` (`bom=false`, Little) or `utf16.decode` (`ignore_bom=false`, Little) + `utf8.encode` (`bom=false`), allocating an intermediate `String` (and output `Bytes`) inside timing. `core` `validate-16le` decodes and catches (allocating a `String` on valid inputs because core has no non-allocating public validator) while ours validates with zero allocation. `core` `u16-utf8-len` performs the full decode + encode allocations and takes `.length()` while ours computes exact length without allocating UTF-8 output — the large length-only ratios reflect this API difference as well as SIMD and are explicitly not pure encoding throughput comparisons. `validate-16le-bad-tail-64k` is invalid input where every label returns `false` (error detection path).

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input `BytesView` byte length `view.length()` read per timed call (UTF-8 bytes for `u8-to-u16`, UTF-16LE bytes for `u16-to-u8`, `validate-16le`, and `u16-utf8-len`); for `u16-utf8-len` throughput is not used (`ns` tables) because length-only sizing is compared. `param` means: view byte offset `view.start_offset()` in backing `Bytes` (`0` or `1`); all adapters on a case receive the same content and offset.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **utf8_to_utf16le ASCII 4 KiB (GiB/s)** (`4096:0`): median SIMD speedup **1.548x** (range 0.999–3.106x); median best-ours vs fastest comparison **1.724x** (range 0.467–13.416x)
- **utf8_to_utf16le 2-byte Latin 4 KiB (GiB/s)** (`4096:1`): median SIMD speedup **2.041x** (range 0.982–13.242x); median best-ours vs fastest comparison **1.172x** (range 0.206–7.168x)
- **utf8_to_utf16le 3-byte CJK 4 KiB (GiB/s)** (`4096:0`): median SIMD speedup **1.093x** (range 0.875–4.094x); median best-ours vs fastest comparison **0.895x** (range 0.156–2.206x)
- **utf8_to_utf16le 1 MiB ASCII (GiB/s, alloc-bound)** (`1048576:0`): median SIMD speedup **1.175x** (range 0.887–3.23x); median best-ours vs fastest comparison **1.635x** (range 0.335–8.661x)
- **utf16le_to_utf8 3-byte CJK (GiB/s)** (`12288:0`): median SIMD speedup **1.342x** (range 0.923–3.096x); median best-ours vs fastest comparison **1.641x** (range 0.602–3.149x)
- **utf16le_to_utf8 emoji surrogate pairs (ns, weak native SIMD case)** (`8192:0`): median SIMD speedup **0.99x** (range 0.573–1.367x); median best-ours vs fastest comparison **1.678x** (range 0.968–3.816x)
- **utf16le_to_utf8 1 MiB ASCII (GiB/s)** (`1048576:0`): median SIMD speedup **2.916x** (range 0.971–10.419x); median best-ours vs fastest comparison **2.764x** (range 1.433–12.768x)
- **is_valid_utf16le ASCII 8 KiB (ns; core allocates String)** (`8192:0`): median SIMD speedup **1.524x** (range 1–3.545x); median best-ours vs fastest comparison **1.783x** (range 1.201–2.472x)
- **is_valid_utf16le invalid-tail 64 KiB (GiB/s, all return false)** (`65536:0`): median SIMD speedup **1.24x** (range 0.979–2.631x); median best-ours vs fastest comparison **3.711x** (range 0.583–6.629x)
- **utf8_length_from_utf16le mixed 64 KiB (ns; ours length-only, core full transcode)** (`65536:1`): median SIMD speedup **1.831x** (range 0.896–3.586x); median best-ours vs fastest comparison **6.497x** (range 2.924–12.228x)

## utf8_to_utf16le ASCII 4 KiB (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 2.546 | **7.249** | 1.451 | 2.848x | 4.996x |
| linux / wasm | 1.886 | **5.174** | 0.629 | 2.743x | 8.231x |
| linux / wasm-gc | **0.683** | 0.683 | 0.452 | 0.999x | 1.51x |
| linux / js | 0.177 | 0.19 | **0.408** | 1.077x | 0.467x |
| macos / native | 1.947* | **3.954*** | 3.245* | 2.031x* | 1.219x* |
| macos / wasm | 1.217* | **2.581*** | 0.363* | 2.12x* | 7.11x* |
| macos / wasm-gc | 0.336* | **0.461*** | 0.24* | 1.372x* | 1.921x* |
| macos / js | 0.166* | 0.178 | **0.338** | 1.07x* | 0.526x |
| windows / native | 1.943 | **3.35** | 0.25 | 1.724x | 13.416x |
| windows / wasm | 1.44 | **4.471** | 0.55 | 3.106x | 8.137x |
| windows / wasm-gc | 0.505 | **0.515** | 0.337* | 1.02x | 1.528x* |
| windows / js | 0.123 | 0.127 | **0.267** | 1.034x | 0.476x |

## utf8_to_utf16le 2-byte Latin 4 KiB (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.804 | **3.329** | 1.735 | 4.139x | 1.919x |
| linux / wasm | 0.567 | **2.074** | 0.296 | 3.655x | 6.999x |
| linux / wasm-gc | 0.43 | **0.432** | 0.356 | 1.004x | 1.212x |
| linux / js | 0.121 | 0.121 | **0.588** | 1.002x | 0.206x |
| macos / native | 0.174* | 2.301* | **2.524*** | 13.242x* | 0.911x* |
| macos / wasm | 0.385* | **1.177*** | 0.17* | 3.06x* | 6.923x* |
| macos / wasm-gc | **0.267*** | 0.264* | 0.264* | 0.986x* | 1.012x* |
| macos / js | 0.109 | 0.107* | **0.516*** | 0.982x* | 0.211x* |
| windows / native | 0.433 | **2.082*** | 0.29 | 4.804x* | 7.168x* |
| windows / wasm | 0.471 | **1.727** | 0.276 | 3.671x | 6.255x |
| windows / wasm-gc | 0.333 | **0.333** | 0.294 | 1.001x | 1.132x |
| windows / js | 0.089 | 0.091 | **0.434** | 1.022x | 0.211x |

## utf8_to_utf16le 3-byte CJK 4 KiB (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.63 | 0.893 | **2.258** | 1.418x | 0.395x |
| linux / wasm | 0.515 | **0.654** | 0.297 | 1.271x | 2.206x |
| linux / wasm-gc | **0.402** | 0.401 | 0.365 | 0.998x | 1.102x |
| linux / js | 0.141 | 0.139 | **0.728** | 0.984x | 0.194x |
| macos / native | 0.201* | 0.822* | **2.463*** | 4.094x* | 0.334x* |
| macos / wasm | 0.356* | **0.421*** | 0.198* | 1.182x* | 2.122x* |
| macos / wasm-gc | 0.246* | 0.216* | **0.301** | 0.875x* | 0.818x* |
| macos / js | 0.129 | 0.123* | **0.663*** | 0.954x* | 0.194x* |
| windows / native | 0.368* | **0.477*** | 0.278* | 1.298x* | 1.717x* |
| windows / wasm | 0.425 | **0.55** | 0.279 | 1.293x | 1.973x |
| windows / wasm-gc | 0.312 | 0.313 | **0.322** | 1.003x | 0.972x |
| windows / js | 0.101 | 0.1 | **0.647** | 0.986x | 0.156x |

## utf8_to_utf16le 1 MiB ASCII (GiB/s, alloc-bound) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 2.147 | **3.988** | 1.169 | 1.858x | 3.41x |
| linux / wasm | 1.633 | **3.64** | 0.581 | 2.23x | 6.267x |
| linux / wasm-gc | 0.459 | **0.46** | 0.276 | 1.002x | 1.665x |
| linux / js | 0.152 | 0.152 | **0.363** | 0.996x | 0.42x |
| macos / native | 2.092* | **3.857*** | 3.521* | 1.844x* | 1.095x* |
| macos / wasm | 1.362* | **2.612*** | 0.399* | 1.918x* | 6.555x* |
| macos / wasm-gc | **0.445*** | 0.414* | 0.302* | 0.929x* | 1.474x* |
| macos / js | 0.142 | 0.126* | **0.336** | 0.887x* | 0.423x |
| windows / native | 1.088 | **1.465** | 0.214 | 1.347x | 6.832x |
| windows / wasm | 1.499 | **4.842** | 0.559 | 3.23x | 8.661x |
| windows / wasm-gc | **0.442** | 0.437 | 0.276 | 0.988x | 1.604x |
| windows / js | 0.097 | 0.097 | **0.29** | 1.003x | 0.335x |

## utf16le_to_utf8 3-byte CJK (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1.129 | 2.081 | **3.201** | 1.844x | 0.65x |
| linux / wasm | 0.714 | **1.158** | 0.619 | 1.622x | 1.873x |
| linux / wasm-gc | 0.407 | **0.407** | 0.389 | 1.001x | 1.047x |
| linux / js | 0.195* | **0.207*** | 0.091* | 1.062x* | 2.266x* |
| macos / native | 0.754* | 1.598* | **2.656*** | 2.12x* | 0.602x* |
| macos / wasm | 0.493 | **0.807*** | 0.49* | 1.636x* | 1.647x* |
| macos / wasm-gc | **0.279*** | 0.257* | 0.262* | 0.923x* | 1.064x* |
| macos / js | **0.124*** | 0.121* | 0.076* | 0.977x* | 1.636x* |
| windows / native | 0.651 | **2.017** | 0.64 | 3.096x | 3.149x |
| windows / wasm | 0.538 | **0.957** | 0.568 | 1.777x | 1.684x |
| windows / wasm-gc | 0.289 | 0.291 | **0.314** | 1.007x | 0.926x |
| windows / js | **0.151*** | 0.148* | 0.082* | 0.981x* | 1.825x* |

## utf16le_to_utf8 emoji surrogate pairs (ns, weak native SIMD case) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 9051.097 | 6619.337 | **6545.469** | 1.367x | 0.989x |
| linux / wasm | **9034.503** | 9294.214 | 14688.073 | 0.972x | 1.626x |
| linux / wasm-gc | 13669.447 | **13667.251** | 23821.043 | 1x | 1.743x |
| linux / js | 30828.955* | **26644.377** | 88198.722 | 1.157x* | 3.31x |
| macos / native | 8719.159* | 8630.306* | **8352.335*** | 1.01x* | 0.968x* |
| macos / wasm | **12170.808*** | 13450.743* | 19297.224* | 0.905x* | 1.586x* |
| macos / wasm-gc | **18147.41** | 18695.964* | 36566.965* | 0.971x* | 2.015x* |
| macos / js | **22705.664*** | 39622.94* | 86647.077 | 0.573x* | 3.816x* |
| windows / native | 8701.339 | **6973.096** | 12065.994 | 1.248x | 1.73x |
| windows / wasm | **11418.101** | 12834.613 | 16680.478* | 0.89x | 1.461x* |
| windows / wasm-gc | **18054.838** | 18423.172 | 26066.992 | 0.98x | 1.444x |
| windows / js | 37035.261* | **35625.704*** | 75125.615 | 1.04x* | 2.109x* |

## utf16le_to_utf8 1 MiB ASCII (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1.938 | **9.546** | 4.592 | 4.927x | 2.079x |
| linux / wasm | 1.664 | **7.787** | 1.327 | 4.679x | 5.868x |
| linux / wasm-gc | **0.746** | 0.74 | 0.466 | 0.993x | 1.599x |
| linux / js | 0.178 | **0.178** | 0.066 | 1.003x | 2.706x |
| macos / native | 0.971* | **8.657*** | 5.759* | 8.92x* | 1.503x* |
| macos / wasm | 0.919* | **4.679*** | 0.872* | 5.094x* | 5.368x* |
| macos / wasm-gc | 0.397* | **0.458*** | 0.162* | 1.153x* | 2.823x* |
| macos / js | **0.129** | 0.125 | 0.057* | 0.971x | 2.259x* |
| windows / native | 0.936 | **9.754** | 0.764 | 10.419x | 12.768x |
| windows / wasm | 1.084 | **6.788** | 0.987 | 6.263x | 6.874x |
| windows / wasm-gc | 0.617 | **0.621** | 0.433 | 1.007x | 1.433x |
| windows / js | **0.181** | 0.178 | 0.057 | 0.98x | 3.165x |

## is_valid_utf16le ASCII 8 KiB (ns; core allocates String) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1270.683 | **416.436** | 760.328 | 3.051x | 1.826x |
| linux / wasm | 1378.471 | **676.284** | 1067.392 | 2.038x | 1.578x |
| linux / wasm-gc | **3157.556** | 3157.817 | 7138.666* | 1x | 2.261x* |
| linux / js | 30454.628 | **30381.258** | 48889.972 | 1.002x | 1.609x |
| macos / native | 1932.304* | **573.959*** | 694.272* | 3.367x* | 1.21x* |
| macos / wasm | 2067.373* | **1030.369*** | 1801.324* | 2.006x* | 1.748x* |
| macos / wasm-gc | 5305.793* | **5090.455*** | 12585.456* | 1.042x* | 2.472x* |
| macos / js | 31218.973 | **31204.64** | 65161.385 | 1x | 2.088x |
| windows / native | 1736.138 | **489.734** | 588.345 | 3.545x | 1.201x |
| windows / wasm | 1887.669 | **797.837** | 1449.914 | 2.366x | 1.817x |
| windows / wasm-gc | 4353.795 | **4337.718** | 7961.597* | 1.004x | 1.835x* |
| windows / js | 45600.131 | **45272.785** | 57722.947 | 1.007x | 1.275x |

## is_valid_utf16le invalid-tail 64 KiB (GiB/s, all return false) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 6.049 | **12.475** | 1.882 | 2.062x | 6.629x |
| linux / wasm | 5.682 | **8.304** | 1.279 | 1.462x | 6.494x |
| linux / wasm-gc | **2.433** | 2.433 | 0.67 | 1x | 3.633x |
| linux / js | 0.19 | 0.186 | **0.256** | 0.979x | 0.743x |
| macos / native | 4.343* | **9.8*** | 1.95* | 2.256x* | 5.025x* |
| macos / wasm | 3.5* | **6.75*** | 1.067* | 1.928x* | 6.327x* |
| macos / wasm-gc | 1.832 | **1.864** | 0.547* | 1.018x | 3.41x* |
| macos / js | **0.19** | 0.187 | 0.179 | 0.986x | 1.063x |
| windows / native | 4.736 | **12.462** | 3.288 | 2.631x | 3.79x |
| windows / wasm | 4.302 | **7.489** | 1.387 | 1.741x | 5.401x |
| windows / wasm-gc | **1.771** | 1.757 | 0.689 | 0.992x | 2.57x |
| windows / js | 0.138 | 0.137 | **0.237** | 0.992x | 0.583x |

## utf8_length_from_utf16le mixed 64 KiB (ns; ours length-only, core full transcode) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 26672.854 | **7573.178** | 53987.069 | 3.522x | 7.129x |
| linux / wasm | 30765.536 | **11043.855** | 98294.245 | 2.786x | 8.9x |
| linux / wasm-gc | **35981.72** | 36074.014 | 181053.303 | 0.997x | 5.032x |
| linux / js | **228030.213** | 232476.444 | 666789.444 | 0.981x | 2.924x |
| macos / native | 29917.563 | **9132.371** | 58080.505* | 3.276x | 6.36x* |
| macos / wasm | 49255.807* | **17484.289*** | 138967.768* | 2.817x* | 7.948x* |
| macos / wasm-gc | **41764.734** | 42076.344 | 235357.711 | 0.993x | 5.635x |
| macos / js | **172897.167*** | 193031.007* | 1147187.809* | 0.896x* | 6.635x* |
| windows / native | 27133.303 | **7565.419** | 92508.446 | 3.586x | 12.228x |
| windows / wasm | 37491.466 | **14066.121** | 112365.976 | 2.665x | 7.988x |
| windows / wasm-gc | **41515.4** | 41709.623 | 184103.36 | 0.995x | 4.435x |
| windows / js | **246240.391*** | 267455.907* | 851486.396* | 0.921x* | 3.458x* |

## Interpretation and bottleneck notes

**Where vector kernels win:** `u16-to-u8` ASCII (`packuswb` narrowing after bitmask ASCII check; CI `SIMD/scalar` ~8.9x native / ~5.1x `wasm` on 1 MiB ASCII and ~2.1–5.9x faster than `core` composition), zero-allocation `validate` (CI `SIMD/scalar` ~3.4x native / ~2.0x `wasm`, and faster than core's allocating decode-and-catch validator), and `u16-utf8-len` length-only sizing (~1.8x SIMD/scalar and ~6.5x vs `core` full decode+encode — explicitly an API-scope advantage, not pure encoding throughput). Bulk `u8-to-u16` ASCII 4 KiB reaches ~2.0x native / ~2.7x `wasm` SIMD speedup (~5–8x over `core`). **Weak cases and their causes:** (1) `u16-to-u8-emoji-8k` surrogate pairs have the weakest SIMD gains (`SIMD/scalar` median ~0.99x across 12 environments, ~0.90x on `wasm` below scalar, native around ~1.25x): `simd=true` runs a vector validation/length pre-pass and then a conversion pass whose surrogate blocks still use scalar pair spans, whereas `own-scalar` validates while emitting each surrogate pair's 4 UTF-8 bytes in one 32-bit store — two passes without vectorized pair encoding save less than they cost. (2) 3-byte CJK `u8-to-u16` (`u8-to-u16-cjk-4k`) trails `core` on native (~0.40x median `best-ours` vs `core`, range ~0.33–1.72) and `js` (~0.19x), even though native `SIMD/scalar` is ~1.4x and `wasm` `best-ours` vs `core` is ~2.1x: on native without SSSE3, byte `swizzle` scalarizes so CJK/emoji gathering uses SWAR helpers shared with scalar code rather than vector gather; on `js` our `simd=true` falls back to a pure MoonBit scalar byte loop while `core` `utf8.decode` calls V8's native `TextDecoder` and `core` `utf16.encode` runs its own optimized encoder (`js` scalar fallback cannot compete with V8's native C++ transcoder). (3) Bulk `u8-to-u16-ascii-1m` produces 2 MiB of UTF-16LE output, so fresh multi-MB allocation/zeroing and memory traffic cap `SIMD/scalar` ratios relative to L2-resident 4 KiB runs. `wasm-gc`/`js` run scalar fallback on all conversion/validation paths (`SIMD/scalar` ~1.0x).

## Runners

- linux · Intel(R) Xeon(R) 6975P-C (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · AMD EPYC 9V74 80-Core Processor                 (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
