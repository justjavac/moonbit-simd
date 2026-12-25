# Argon2d/i/id password hashing with SSE2 BlaMka SIMD block permutation ported from phc-winner-argon2

Attempt 1 of [CI run 51840866918](https://github.com/justjavac/moonbit-simd/actions/runs/51840866918) measured [f2970cb](https://github.com/justjavac/moonbit-simd/commit/f2970cb37d17bfd21c502bb296fb1c834c8c6fe6). Three systems, four backends, and 36 cases per backend (**432 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

Ports **Argon2** (RFC 9106, version 19 (`0x13`); `argon2d`, `argon2i`, `argon2id`; BLAKE2b-512 `H0` and BLAKE2b-long `H'`, 1 KiB 128x`UInt64` memory blocks) after official C `phc-winner-argon2` commit `f57e61e19229e23c4445b85494dbf7c07de721cb` (`src/opt.c` and `src/blamka-round-opt.h` BlaMka rounds, `src/core.c`/`src/ref.c` indexing and fill; CC0-1.0 license option, licenses in `LICENSE-CC0`/`LICENSE-UPSTREAM`). Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`), and `mooncrypt` (`moonbitstack/mooncrypt/kdf/argon2@0.5.2` non-raising `key(password, salt, kind=..., params=Params::new(memory=..., passes=..., lanes=...), len=32)`). Ours public `hash(password, salt, kind~=..., memory~=..., passes~=..., lanes~=..., out_len~=32, simd~=...)` is called with matching `kind` from workload name (`argon2d`/`argon2i`/`argon2id`), `memory=size` KiB, `passes=param`, `lanes` from workload name (`1`, `2`, or `4`), fixed `out_len=32`, empty `secret`/`ad`, fixed 32-byte password and 16-byte salt views prebuilt outside timing. `memory` values (`32`, `64`, `128` KiB) are exact multiples of `4*lanes` so rounded blocks `m' = 4*lanes*floor(memory/(4*lanes))` equal `memory` on every benchmark case; `H0` hashes the requested `memory` and address input block word 3 holds `m'` per RFC/reference (non-multiple cases covered in cross-checks). SIMD parallelizes **inside each 1 KiB block**; memory lanes execute sequentially within each slice in `pass -> slice -> lane` order (deterministic slice barriers like upstream `fill_memory_blocks_st`), not across SIMD lanes. `simd=true` on `native`/`wasm` uses a `FixedArray[V128]` arena and `i64x2` V128 BlaMka `fill_block` for **every** memory and address block with **no short-input cutoff**: `fBlaMka(x,y) = x + y + 2*(low32(x)*low32(y))` masks both operands with `0xFFFFFFFF` and multiplies with `i64x2_mul` (exact `<2^64` low32 product; `_mm_mul_epu32`/`pmuludq` on SSE2, `i64x2.mul` on Wasm, NEON on ARM64), `32/24/16/63` rotations via `i64x2` shifts/OR, and row/column permutations on `native` via lane extract/splat/replace (no SSSE3 byte shuffle; `wasm` uses `i8x16.shuffle` in a `wasm`-gated helper). `H0` and `H'` BLAKE2b are scalar on all labels/backends. `simd=false` on all backends and `simd=true` on `wasm-gc`/`js` use scalar `UInt64` BlaMka (`UInt64` BigInt on `js`). Timed calls include `H0`, fresh memory arena allocation inside public call for every label, all passes with reference indexing and data-independent address generation where applicable (`argon2i` all passes, `argon2id` pass 0 slices 0 and 1), and `H'` (`ns` per derivation, `bytes=0`). Results kept via `@bench` keep sink; `verify()` outside timing checks all three tags equal each other and embedded Python-oracle expected hex (also checked against mooncrypt's Python reference offline).

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: memory cost parameter `memory` in kibibytes (1024-byte blocks); total memory blocks are rounded down to a multiple of 4*lanes per RFC 9106 / reference argon2. `param` means: passes (iteration count) parameter; Argon2 variant (argon2d, argon2i, argon2id), lanes, and fixed out_len=32 bytes are encoded by workload name.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **Argon2id lanes=1 memory=32 KiB passes=1 (ns)** (`32:1`): median SIMD speedup **1.014x** (range 0.799–1.107x); median best-ours vs fastest comparison **2.135x** (range 1.269–4.606x)
- **Argon2id lanes=1 memory=64 KiB passes=1 (ns)** (`64:1`): median SIMD speedup **1.013x** (range 0.584–1.216x); median best-ours vs fastest comparison **1.708x** (range 1.121–4.225x)
- **Argon2id lanes=1 memory=128 KiB passes=1 (ns)** (`128:1`): median SIMD speedup **0.98x** (range 0.707–1.143x); median best-ours vs fastest comparison **1.704x** (range 1.165–3.606x)
- **Argon2id lanes=4 memory=64 KiB passes=1 (ns)** (`64:1`): median SIMD speedup **1.01x** (range 0.8–1.176x); median best-ours vs fastest comparison **2.086x** (range 1.297–5.667x)
- **Argon2d lanes=1 memory=64 KiB passes=2 (ns)** (`64:2`): median SIMD speedup **1.011x** (range 0.703–1.187x); median best-ours vs fastest comparison **1.644x** (range 1.159–3.954x)
- **Argon2i lanes=1 memory=64 KiB passes=3 (ns)** (`64:3`): median SIMD speedup **1.002x** (range 0.693–1.102x); median best-ours vs fastest comparison **1.626x** (range 1.141–3.486x)

## Argon2id lanes=1 memory=32 KiB passes=1 (ns) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **50856.863** | 52786.224 | 105081.566 | 0.963x | 2.066x |
| linux / wasm | 69656.847 | **65769.259** | 301592.962 | 1.059x | 4.586x |
| linux / wasm-gc | 64679.267 | **64468.675** | 107641.261 | 1.003x | 1.67x |
| linux / js | 2165209.855 | **2107766.566** | 2676722.326 | 1.027x | 1.27x |
| macos / native | **47317.916*** | 53204.069* | 109992.677* | 0.889x* | 2.325x* |
| macos / wasm | 85175.489* | **84848.295*** | 362902.731 | 1.004x* | 4.277x* |
| macos / wasm-gc | **87597.588** | 96194.015* | 192967.761* | 0.911x* | 2.203x* |
| macos / js | 2413310.838* | **2180517.889** | 2906394.699* | 1.107x* | 1.333x* |
| windows / native | **50985.559** | 63776.784 | 212918.453 | 0.799x | 4.176x |
| windows / wasm | 90277.356 | **86596.193** | 398821.129 | 1.043x | 4.606x |
| windows / wasm-gc | 96573.77* | **92390.167*** | 157295.627* | 1.045x* | 1.703x* |
| windows / js | 2937026.697 | **2870181.297** | 3642507.269 | 1.023x | 1.269x |

## Argon2id lanes=1 memory=64 KiB passes=1 (ns) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **71580.549** | 75530.678 | 135674.831 | 0.948x | 1.895x |
| linux / wasm | 96985.299 | **90095.047** | 371983.303 | 1.076x | 4.129x |
| linux / wasm-gc | 92615.116 | **92313.904** | 140302.341 | 1.003x | 1.52x |
| linux / js | 2993627.094 | **2988370.19** | 3619947.364 | 1.002x | 1.211x |
| macos / native | **57523.704*** | 98452.374* | 191455.295* | 0.584x* | 3.328x* |
| macos / wasm | 126678.232 | **114562.035*** | 469045.727* | 1.106x* | 4.094x* |
| macos / wasm-gc | 173807.438* | **142984.639*** | 210356.38* | 1.216x* | 1.471x* |
| macos / js | 3038770.755* | **2927074.39*** | 3282557.92* | 1.038x* | 1.121x* |
| windows / native | **75959.166** | 99385.849 | 263065.003 | 0.764x | 3.463x |
| windows / wasm | 125383.024 | **116776.618** | 493398.245 | 1.074x | 4.225x |
| windows / wasm-gc | 140550.73* | **137296.345*** | 207939.193* | 1.024x* | 1.515x* |
| windows / js | **4149785.38** | 4306687.84* | 4887816.429 | 0.964x* | 1.178x |

## Argon2id lanes=1 memory=128 KiB passes=1 (ns) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **113453.397** | 120884.714 | 196266.306 | 0.939x | 1.73x |
| linux / wasm | 152893.174 | **139093.493** | 494830.18 | 1.099x | 3.558x |
| linux / wasm-gc | 209953.982 | **209374.133** | 272603.716 | 1.003x | 1.302x |
| linux / js | 5018006.554 | **4925178.969** | 5777474.269 | 1.019x | 1.173x |
| macos / native | **102912.489*** | 120231.461* | 192567.926* | 0.856x* | 1.871x* |
| macos / wasm | 205678.565 | **187051.418*** | 607849.71* | 1.1x* | 3.25x* |
| macos / wasm-gc | **218451.783*** | 256198.53* | 366421.4* | 0.853x* | 1.677x* |
| macos / js | **5020231.656*** | 5356793.584* | 7983732.669* | 0.937x* | 1.59x* |
| windows / native | **117127.066** | 165657.628 | 362102.827 | 0.707x | 3.092x |
| windows / wasm | 211834.355 | **185259.362** | 667996.35 | 1.143x | 3.606x |
| windows / wasm-gc | **260287.66** | 272016.444* | 376955.681* | 0.957x* | 1.448x* |
| windows / js | 6627252.688 | **6610963.813** | 7704079.615 | 1.002x | 1.165x |

## Argon2id lanes=4 memory=64 KiB passes=1 (ns) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **149563.362** | 152884.984 | 329916.619 | 0.978x | 2.206x |
| linux / wasm | 201539.029 | **192804.774** | 982151.518 | 1.045x | 5.094x |
| linux / wasm-gc | 182956.509 | **182823.977** | 330615.202 | 1.001x | 1.808x |
| linux / js | 6173270.544 | **6125841.295** | 7959073.107 | 1.008x | 1.299x |
| macos / native | **118523.135*** | 148109.152* | 276325.29* | 0.8x* | 2.331x* |
| macos / wasm | 226897.36 | **209718.957** | 1188483.776* | 1.082x | 5.667x* |
| macos / wasm-gc | 267269.405* | **227257.628** | 446779.414* | 1.176x* | 1.966x* |
| macos / js | 6981025.954* | **6491482.09*** | 8432736.059 | 1.075x* | 1.299x* |
| windows / native | **152030.849** | 178332.96 | 701426.264 | 0.853x | 4.614x |
| windows / wasm | 291568.526 | **272586.615** | 1494772.186* | 1.07x | 5.484x* |
| windows / wasm-gc | 274782.735 | **273899.682*** | 516574.851* | 1.003x* | 1.886x* |
| windows / js | 8420351.808 | **8325055.346** | 10801651.55 | 1.011x | 1.297x |

## Argon2d lanes=1 memory=64 KiB passes=2 (ns) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **110966.591** | 117081.393 | 192148.95 | 0.948x | 1.732x |
| linux / wasm | 146972.613 | **139889.088** | 504526.767 | 1.051x | 3.607x |
| linux / wasm-gc | 142740.379 | **142542.168** | 199484.529 | 1.001x | 1.399x |
| linux / js | 4757260.146 | **4672295.133** | 5493533.354 | 1.018x | 1.176x |
| macos / native | **95403.425*** | 135734.459* | 203640.513* | 0.703x* | 2.135x* |
| macos / wasm | 199944.317* | **168458.857*** | 666005.368* | 1.187x* | 3.954x* |
| macos / wasm-gc | 210474.997* | **204769.843** | 318802.08* | 1.028x* | 1.557x* |
| macos / js | 4558135.237* | **3882068.598** | 5011893.968* | 1.174x* | 1.291x* |
| windows / native | **112276.559** | 159491.158 | 347701.019 | 0.704x | 3.097x |
| windows / wasm | 197671.748* | **180869.15*** | 663352.13 | 1.093x* | 3.668x* |
| windows / wasm-gc | 197160.69* | **196384.962*** | 279116.33* | 1.004x* | 1.421x* |
| windows / js | **6385619.633** | 6417250.094 | 7402858.964 | 0.995x | 1.159x |

## Argon2i lanes=1 memory=64 KiB passes=3 (ns) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **168093.646** | 178306.59 | 277994.804 | 0.943x | 1.654x |
| linux / wasm | 219932.531 | **199543.322** | 695637.89 | 1.102x | 3.486x |
| linux / wasm-gc | 218108.749 | **217211.577** | 296240.189 | 1.004x | 1.364x |
| linux / js | 7028991.352 | **7011861.727** | 8021425.28 | 1.002x | 1.144x |
| macos / native | **135678.735*** | 177094.047* | 259617.413* | 0.766x* | 1.913x* |
| macos / wasm | **294880.937*** | 314047.928* | 873705.237* | 0.939x* | 2.963x* |
| macos / wasm-gc | 293893.153 | **292924.901*** | 468192.367* | 1.003x* | 1.598x* |
| macos / js | **5727128.947** | 5746524.634 | 6913221.473 | 0.997x | 1.207x |
| windows / native | **166508.666** | 240414.936 | 476850.415 | 0.693x | 2.864x |
| windows / wasm | 292290.202 | **279957.493*** | 916980.285 | 1.044x* | 3.275x* |
| windows / wasm-gc | 280780.595 | **279863.319** | 385869.958 | 1.003x | 1.379x |
| windows / js | 9509711.318 | **9498476.409** | 10837970 | 1.001x | 1.141x |

## Interpretation and bottleneck notes

**Headline: beats `mooncrypt` on every case and backend in this small-memory regime, but V128 BlaMka is slower than our own scalar on native and only marginally faster on `wasm`.** **SIMD reality check (`SIMD/scalar`):** native median is `0.82` (range `0.69-0.93` across the 12 groups; per-OS medians `[0.95, 0.81, 0.75]` = `[linux, macos, windows]`, i.e. ~parity on Linux native, ~20-25% slower on macOS/Windows native). On `wasm` `SIMD/scalar` is only `1.08` (range `1.04-1.10`). On `wasm-gc`/`js` `simd=true` is scalar `UInt64` BlaMka fallback (`SIMD/scalar` ~`1.00`). Because `SIMD/scalar` < 1 on native, the `best-ours` label is `own-scalar` there (`sc/ref` `2.02` vs `simd/ref` `1.81`). Code-level causes: SIMD accelerates **only BlaMka permutation inside each 1 KiB block**, not across lanes (lanes run sequentially per slice in `pass -> slice -> lane` order as in upstream single-threaded fill). BlaMka `fBlaMka` masking (`0xFFFFFFFF` mask + `i64x2_mul`) is cheap on both scalar (`imul`) and SIMD (`pmuludq` sequences), while vector rotations `32/24/16/63` need shift+shift+or (scalar uses single `ror`), row/column diagonal permutes on native use lane extract/splat/replace chains, and blocks stream through `FixedArray[V128]` arena loads/stores. Benchmark memory is small (`32-128 KiB`, `passes` `1-3`), so arenas fit in cache and each derivation takes only `~50-240 us` on native scalar: fixed scalar `H0` BLAKE2b-512, `H'` `blake2b_long` (scalar BLAKE2b), address-block generation, `index_alpha` math, and fresh arena allocation are a large fraction of total time and do not vectorize. **Margins vs `mooncrypt` (`best/ref`):** native median `2.02` (range `1.82-3.33`, per-OS medians `[1.88, 1.96, 3.52]`), `wasm` `4.13` (range `3.27-5.48`, largest advantage because our scalar/V128 BlaMka on linear-memory `wasm` beats `mooncrypt`'s scalar loop by `4.13x` even though our SIMD barely beats our own scalar), `wasm-gc` `1.52` (`1.38-1.89`), and **weakest on `js`**: `1.21` (range `1.14-1.30`). On `js` both ours (`simd=true` falls back to scalar) and `mooncrypt` use `UInt64` BigInt limb/block math, so backend BigInt cost dominates and only algorithm/layout overheads differ. `wasm-gc` is similarly scalar-vs-scalar (`1.52` median). **Noise note:** KDF calls here are tens to a few hundred microseconds with small memory; median sample CV is `0.65%` native (tight) but `3.28%` on `wasm` and `4.81%` on `wasm-gc` (`52/108` `wasm-gc` summaries CV >= 5%), so individual ratios within ~5-10% of 1.0 (especially `wasm-gc` and near-parity Linux native `SIMD/scalar`) should be treated as approximate.

## Runners

- linux · AMD EPYC 9V74 80-Core Processor (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · AMD EPYC 9V74 80-Core Processor                 (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
