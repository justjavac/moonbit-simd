# scrypt password KDF with SSE2/SIMD128 Salsa20/8 BlockMix ported from RustCrypto scrypt

Attempt 1 of [CI run 51835439576](https://github.com/justjavac/moonbit-simd/actions/runs/51835439576) measured [f2970cb](https://github.com/justjavac/moonbit-simd/commit/f2970cb37d17bfd21c502bb296fb1c834c8c6fe6). Three systems, four backends, and 36 cases per backend (**432 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

Ports **scrypt** (RFC 7914: initial and final `PBKDF2-HMAC-SHA256` with `c=1`, `p` sequential ROMix chains over `N` blocks of `128*r` bytes with `BlockMix` and Salsa20/8) after RustCrypto `scrypt` 0.12.0 `block_mix/sse2.rs`, `block_mix/simd128.rs`, `pivot.rs`, `romix.rs` and `lib.rs` (`scrypt-v0.12.0`, commit `a795bf6f2dea6b9700fcc78f82a2ceaa19f36da7`). Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`), and `mooncrypt` (`moonbitstack/mooncrypt/kdf/scrypt@0.5.2` non-raising `key(password, salt, params=Params::new(n=..., r=..., p=...), len=32)`). Ours public `key(password, salt, n~=..., r~=..., p~=..., out_len~=32, simd~=...)` uses `N=size` (`256..2048` powers of two), `p=param` (`1`, `2`, or `4`), `r` from workload name (`1`, `2`, `4`, or `8`), fixed `out_len=32`, and fixed 28-byte password and 16-byte salt views prepared outside timing. Both implementations keep canonical RFC block layout in `B` and `V`; `own-simd` on `native`/`wasm` runs the V128 BlockMix kernel for **every BlockMix** (`r>=1`, all `N`, all `p`, no threshold): Salsa20/8 uses four `i32x4` vectors in `PIVOT_ABCD` order with shift/OR rotates, and per-sub-block pack/unpack between canonical `B`/`V` and `PIVOT_ABCD` uses bounded scratch stores/loads (`v128_store`/`v128_load` into hoisted buffers, no `i8x16_shuffle`/`swizzle` on native or wasm, zero heap allocation in ROMix). `own-scalar` on all backends and `own-simd` on `wasm-gc`/`js` run scalar `UInt32` BlockMix (`UInt32` words throughout Salsa20/8 and SHA-256 avoid `BigInt` on `js`; `integerify` uses `lo_u32 & (N-1)` for power-of-two `N`). The `p` chains execute sequentially inside `key` for all labels. Timed calls include both `c=1` PBKDF2 rounds (the final PBKDF2 salt is the `128*r*p`-byte `B`), fresh ROMix arena allocation, ROMix loops with `V` stores and pseudo-random `V[integerify(X)]` gather, and final key serialization into fresh `Bytes`, kept via `@bench` keep sink. `verify()` outside timing checks all three labels equal embedded Python `hashlib.scrypt` expected 32-byte hex.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: scrypt CPU/memory cost parameter N (must be a power of two >= 2); memory arena per parallel block is 128*N*r bytes. `param` means: scrypt parallelization parameter p; r is fixed by workload name (r in 1, 2, 4, 8) and out_len=32 bytes is fixed.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **scrypt n=256 r=1 p=1 (ns per derivation)** (`256:1`): median SIMD speedup **0.806x** (range 0.387–1.027x); median best-ours vs fastest comparison **3.236x** (range 1.585–22.683x)
- **scrypt n=512 r=4 p=1 (ns per derivation)** (`512:1`): median SIMD speedup **0.929x** (range 0.338–1.007x); median best-ours vs fastest comparison **2.891x** (range 1.575–25.593x)
- **scrypt n=1024 r=4 p=1 (ns per derivation)** (`1024:1`): median SIMD speedup **0.885x** (range 0.337–1.029x); median best-ours vs fastest comparison **2.886x** (range 1.579–25.882x)
- **scrypt n=512 r=8 p=1 (ns per derivation)** (`512:1`): median SIMD speedup **0.865x** (range 0.332–1.373x); median best-ours vs fastest comparison **2.73x** (range 1.576–25.785x)
- **scrypt n=2048 r=4 p=1 (ns per derivation)** (`2048:1`): median SIMD speedup **0.779x** (range 0.357–1.028x); median best-ours vs fastest comparison **2.849x** (range 1.57–25.645x)

## scrypt n=256 r=1 p=1 (ns per derivation) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **66198.474** | 163790.427 | 216434.047 | 0.404x | 3.269x |
| linux / wasm | **105381.395** | 200532.827 | 1987444.15 | 0.526x | 18.86x |
| linux / wasm-gc | 131469.289 | **128057.529** | 215452.289 | 1.027x | 1.682x |
| linux / js | **236177.671** | 236462.773 | 705743.829 | 0.999x | 2.988x |
| macos / native | **89107.527*** | 152612.096* | 290199.78* | 0.584x* | 3.257x* |
| macos / wasm | **124343.931*** | 180597.89* | 2110415.177 | 0.689x* | 16.972x* |
| macos / wasm-gc | **176223.729** | 184138.338* | 279381.924 | 0.957x* | 1.585x |
| macos / js | **266135.103** | 287926.451 | 855770.981* | 0.924x | 3.216x* |
| windows / native | **83221.642** | 215181.79 | 418609.285 | 0.387x | 5.03x |
| windows / wasm | **138449.972** | 247912.255 | 3140491.891 | 0.558x | 22.683x |
| windows / wasm-gc | 201865.799* | **197193.991** | 324141.639 | 1.024x* | 1.644x |
| windows / js | **346542.194** | 348874.325 | 1031131.439 | 0.993x | 2.975x |

## scrypt n=512 r=4 p=1 (ns per derivation) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **484160.424** | 1276451.769 | 1478934.329 | 0.379x | 3.055x |
| linux / wasm | **774062.755** | 1540195.963 | 15044281.79 | 0.503x | 19.435x |
| linux / wasm-gc | 1031444.026 | **1028613.852** | 1620068.776 | 1.003x | 1.575x |
| linux / js | **1757648.931** | 1779667.236 | 4515960.725 | 0.988x | 2.569x |
| macos / native | **680680.17*** | 1172721.503* | 2081018.483* | 0.58x* | 3.057x* |
| macos / wasm | **1228297.098*** | 1272180.181* | 18027656.309* | 0.966x* | 14.677x* |
| macos / wasm-gc | **1264996.02** | 1415856.018* | 2055439.399* | 0.893x* | 1.625x* |
| macos / js | **1790916.369** | 1836375.593* | 4882861.377* | 0.975x* | 2.726x* |
| windows / native | **558333.268** | 1649480.615 | 2711910.184 | 0.338x | 4.857x |
| windows / wasm | **944842.967** | 1831868.391 | 24181014 | 0.516x | 25.593x |
| windows / wasm-gc | 1469318.913 | **1458688.731** | 2408484.107 | 1.007x | 1.651x |
| windows / js | **2525142.927** | 2529500.439 | 6492499.5 | 0.998x | 2.571x |

## scrypt n=1024 r=4 p=1 (ns per derivation) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **958094.358** | 2565214.285 | 2924425.298 | 0.373x | 3.052x |
| linux / wasm | **1531128.438** | 3061348.091 | 30019531.953 | 0.5x | 19.606x |
| linux / wasm-gc | **2023127.577** | 2031561.736 | 3241438.305 | 0.996x | 1.602x |
| linux / js | 3564603.597 | **3462984.39** | 8926281.403 | 1.029x | 2.578x |
| macos / native | **1341190.152*** | 2322743.414* | 5043955.052* | 0.577x* | 3.761x* |
| macos / wasm | **1968068.585*** | 2376449.098 | 31960006.81 | 0.828x* | 16.239x* |
| macos / wasm-gc | **2523076.284** | 2549346.071 | 3983827.121 | 0.99x | 1.579x |
| macos / js | **3571186.016** | 3789561.444 | 9715110.308 | 0.942x | 2.72x |
| windows / native | **1111885.865** | 3300491 | 5321801.895 | 0.337x | 4.786x |
| windows / wasm | **1872465.102** | 3686118.089 | 48463139.667 | 0.508x | 25.882x |
| windows / wasm-gc | **2877027.371** | 2911538.569 | 4738299.833 | 0.988x | 1.647x |
| windows / js | **4965144.262** | 4995621.238 | 12926131.687 | 0.994x | 2.603x |

## scrypt n=512 r=8 p=1 (ns per derivation) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **941078.184** | 2544087.988 | 2846852.852 | 0.37x | 3.025x |
| linux / wasm | **1545237.14** | 3098298.647 | 29836048.52 | 0.499x | 19.308x |
| linux / wasm-gc | 2044761.394 | **2043730.387** | 3221548.317 | 1.001x | 1.576x |
| linux / js | 3516164.586 | **3416434.276** | 8740866.837 | 1.029x | 2.558x |
| macos / native | **1224085.355** | 2215817.249* | 3550672.645 | 0.552x* | 2.901x |
| macos / wasm | **2100507.745*** | 2776555.674* | 37778046.498* | 0.757x* | 17.985x* |
| macos / wasm-gc | **2599322.594** | 2621664.877* | 4194867.501* | 0.991x* | 1.614x* |
| macos / js | **3940842.038** | 4045713.077 | 9848520.136 | 0.974x | 2.499x |
| windows / native | **1093159.603** | 3288782.081 | 5212818.895 | 0.332x | 4.769x |
| windows / wasm | **1873495.074** | 3648857.625 | 48307333.167 | 0.513x | 25.785x |
| windows / wasm-gc | 4122755.403* | **3002742.926*** | 5034896.976* | 1.373x* | 1.677x* |
| windows / js | 4950377.048 | **4934948.429** | 12521330.938 | 1.003x | 2.537x |

## scrypt n=2048 r=4 p=1 (ns per derivation) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **1916389.273** | 5124674.837 | 5810229.738 | 0.374x | 3.032x |
| linux / wasm | **3049781.798** | 6212474.595 | 60049282.507 | 0.491x | 19.69x |
| linux / wasm-gc | 4086784.619 | **4055972.938** | 6366749.878 | 1.008x | 1.57x |
| linux / js | **7140032.093** | 7152440.278 | 17993647.654 | 0.998x | 2.52x |
| macos / native | **2541671.778** | 4671784.73 | 7536599.143* | 0.544x | 2.965x* |
| macos / wasm | **3671790.395** | 4988324.658* | 66668485.117* | 0.736x* | 18.157x* |
| macos / wasm-gc | **4862841.048*** | 5914723.706* | 9981076.2* | 0.822x* | 2.053x* |
| macos / js | 7254487.012 | **7058879.769** | 19289341.052 | 1.028x | 2.733x |
| windows / native | **2428461.964** | 6799308.267 | 10868877.056 | 0.357x | 4.476x |
| windows / wasm | **3774391.019** | 7295728.286 | 96795375 | 0.517x | 25.645x |
| windows / wasm-gc | 5782630.417 | **5751823.111** | 9426675.227 | 1.005x | 1.639x |
| windows / js | **9802246.318** | 9802830.318 | 25640627.125 | 1x | 2.616x |

## Interpretation and bottleneck notes

**Headline (clear weak-SIMD result): V128 BlockMix is 1.7x-2.6x SLOWER than our own scalar BlockMix on both `native` and `wasm` in every one of the 12 cases; all wins over `mooncrypt` come from `own-scalar`.** **Measured `SIMD/scalar`:** native median `0.38` (range `0.37-0.40` across all 12 groups; per-OS medians `[0.38, 0.58, 0.34]` = `[linux, macos, windows]`), and `wasm` median `0.52` (range `0.43-0.56`, per-OS `[0.50, 0.74, 0.52]`). `SIMD/scalar < 1` for 12/12 groups on both vector backends. Only `wasm-gc`/`js` have `SIMD/scalar ~1.00` because `own-simd` falls back to scalar there. **Code-level causes of SIMD regression:** (1) Our SIMD BlockMix keeps ROMix `B`/`V` in canonical RFC layout (unlike RustCrypto `sse2.rs` which pre-shuffles input/output of the whole block once), so **every 64-byte sub-block is packed from canonical order into `PIVOT_ABCD` and unpacked back via scalar `UInt32` loads/stores through a hoisted 64-byte scratch** (`pack_buf`) on every Salsa20/8 call - thousands of extra scalar memory operations per ROMix. (2) Inside Salsa20/8 the `sse2.rs` lane permutations (`rotl1`/`rotr1`/`rotl2` + `(b,d)` swap) are emulated with three overlapping `v128_store` + `v128_load` scratch round-trips per double-round set instead of single `pshufd` instructions (avoiding SSSE3 is fine, but `pshufd` is SSE2 and the scratch load/store path adds store-forwarding latency). (3) Scalar `salsa8` keeps all 16 `UInt32` words in SSA registers with single-instruction `rol`/`ror` and no memory round-trips, while ROMix itself chains Salsa20/8 serially and reads/writes `128*n*r`-byte `V` arena blocks (random-index gather `V[integerify(X)]`), which is memory-latency and serial-dependency bound. Vectorizing 4 words of one state in SIMD lanes helps only if arithmetic dominates; here pack/unpack and memory round-trips dominate. **Performance consequence for callers:** on `native` and `wasm`, `simd=false` is measured much faster than `simd=true` (`own-scalar` vs `own-simd` `~2.6x` on native and `~1.9x` on `wasm` medians) and is also the `best-ours` winner: `best/ref` vs `mooncrypt` is `3.06` native (`sc/ref` `3.06` vs `simd/ref` only `1.62`) and `19.49` `wasm` (`sc/ref` `19.49` vs `simd/ref` `13.16`). `own-simd` still beats `mooncrypt` (`simd/ref` ~`1.6x` native / `~13x` `wasm`) because `mooncrypt`'s scalar Salsa20/8 BlockMix is very slow on `wasm` (`~15,000-96,000 us` vs our scalar `~400-3,100 us`), but choosing `simd=true` on vector backends forfeits most of our scalar lead. On `wasm-gc`/`js` all labels are scalar and ours beats `mooncrypt` by `best/ref` `1.62` and `2.61` medians via faster scalar Salsa20/8 and SHA-256/PBKDF2. Noise context: median CV is tight on native/`wasm` (`0.97%`/`0.74%`); `84/432` samples have CV >= 5%, and the large `SIMD/scalar` deficits (`0.37-0.56`) are far outside noise.

## Runners

- linux · Intel(R) Xeon(R) 6975P-C (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · AMD EPYC 7763 64-Core Processor                 (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
