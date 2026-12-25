# PBKDF2-HMAC-SHA256 with 4-lane multi-buffer V128 SHA-256 block chains

Attempt 1 of [CI run 51835585862](https://github.com/justjavac/moonbit-simd/actions/runs/51835585862) measured [f2970cb](https://github.com/justjavac/moonbit-simd/commit/f2970cb37d17bfd21c502bb296fb1c834c8c6fe6). Three systems, four backends, and 36 cases per backend (**432 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

Ports **PBKDF2-HMAC-SHA256** (RFC 8018, `hLen=32`, `BE32(i)` block index from 1, `iter` PRF evaluations per block) following RustCrypto `pbkdf2` 0.12.2 loop semantics (`src/lib.rs`, tag `pbkdf2-v0.12.2`, commit `165f4a8907354e89dbdc0cab0545f4d7fe8a89bd`) and FIPS 180-4 SHA-256 with a portable `V128` (`i32x4`) **4-lane multi-buffer SHA-256** compression kernel that advances four independent PBKDF2 `U` chains simultaneously. Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`), and `core` (bundled `moonbitlang/core/crypto/pbkdf2` `key(@core_crypto.Sha256, password=..., salt=..., iter=..., key_len=...)`, raising wrapped in `try!` on pre-verified fixtures inside non-raising timed closures). `<size>` is iteration count `iter` (`16..4096`) and `<param>` is `key_len` (`32`, `64`, `128`, or `160`); fixed 16-byte password and 16-byte salt views are pre-sliced outside timing (both `<= 64` bytes so the HMAC `>64` password prehash branch is not exercised in benchmarks, though it is unit-tested). **Exact `own-simd` dispatch**: on `native`/`wasm` vector groups run only when `nblocks = ceil(key_len/32) >= 4` (`key_len >= 97`), advancing `floor(nblocks/4)` 4-lane `i32x4` groups and `nblocks % 4` scalar tail blocks; when `nblocks < 4` (`key_len <= 96`) `own-simd` runs the pure scalar loop just like `own-scalar`. Therefore in the 12 benchmark shapes V128 runs **only** for `key_len=128` (4 blocks = 1 group, 0 tail) and `key_len=160` (5 blocks = 1 group + 1 scalar tail block), while every `key_len=32` or `key_len=64` shape (`pbkdf2-k32-*`, `pbkdf2-k64-*`, `pbkdf2-c4096-k64`) runs scalar under all three labels. `own-simd` on `wasm-gc`/`js` is scalar fallback. Per call HMAC `ipad`/`opad` midstates are computed once after pad setup; for `U_{k>=2}` and outer PRF on 32-byte messages the fixed single padded block uses `w[8]=0x80000000`, `w[9..14]=0`, `w[15]=0x300` (768 bits) with only `w[0..8]` varying per round; the 64-word SHA-256 schedule expands in `i32x4` with pre-splatted K vectors and zero heap allocation inside `iter` loops. Timed calls include setup, all PRF chains and XOR accumulation, and fresh exact-length `Bytes` output for every label, kept via `@bench` keep sink. `verify()` outside timing checks all three outputs equal embedded Python `hashlib.pbkdf2_hmac('sha256', ...)` expected hex.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: PBKDF2 iteration count `iter` (`c` per RFC 8018) applied identically to every derived block chain. `param` means: derived key byte length `key_len` (32, 64, 128, or 160 bytes = 1, 2, 4, or 5 SHA-256 32-byte blocks; own-simd on vector backends uses 4-lane V128 groups only when `nblocks >= 4` (`key_len >= 97`) with `nblocks % 4` scalar tail blocks, so `key_len` 32 and 64 run scalar under all three labels).

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **PBKDF2-HMAC-SHA256 iter=16 key_len=32 (ns)** (`16:32`): median SIMD speedup **1.007x** (range 0.913–1.115x); median best-ours vs fastest comparison **1.029x** (range 0.621–22.918x)
- **PBKDF2-HMAC-SHA256 iter=256 key_len=32 (ns)** (`256:32`): median SIMD speedup **0.99x** (range 0.812–1.043x); median best-ours vs fastest comparison **0.933x** (range 0.592–24.418x)
- **PBKDF2-HMAC-SHA256 iter=64 key_len=64 (ns)** (`64:64`): median SIMD speedup **0.996x** (range 0.85–1.267x); median best-ours vs fastest comparison **1.035x** (range 0.589–23.979x)
- **PBKDF2-HMAC-SHA256 iter=256 key_len=64 (ns)** (`256:64`): median SIMD speedup **0.999x** (range 0.926–1.074x); median best-ours vs fastest comparison **0.996x** (range 0.579–25.007x)
- **PBKDF2-HMAC-SHA256 iter=64 key_len=128 (ns)** (`64:128`): median SIMD speedup **1.423x** (range 0.946–3.526x); median best-ours vs fastest comparison **1.823x** (range 0.941–46.894x)
- **PBKDF2-HMAC-SHA256 iter=256 key_len=160 (5 blocks, ns)** (`256:160`): median SIMD speedup **1.307x** (range 0.892–2.258x); median best-ours vs fastest comparison **1.324x** (range 0.924–38.213x)
- **PBKDF2-HMAC-SHA256 iter=4096 key_len=64 (ns)** (`4096:64`): median SIMD speedup **0.994x** (range 0.888–1.178x); median best-ours vs fastest comparison **1.062x** (range 0.607–24.408x)

## PBKDF2-HMAC-SHA256 iter=16 key_len=32 (ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 6587.164 | 6606.109 | **6214.616** | 0.997x | 0.943x |
| linux / wasm | 10502.924* | 10151.935 | **6885.501** | 1.035x* | 0.678x |
| linux / wasm-gc | 9016.299* | 8779.363 | **8381.141** | 1.027x* | 0.955x |
| linux / js | 12634.826 | **12406.62** | 21951.635 | 1.018x | 1.769x |
| macos / native | 16256.888* | 14580.221* | **10322.769*** | 1.115x* | 0.708x* |
| macos / wasm | 18113.745* | 18302.243* | **11239.898*** | 0.99x* | 0.621x* |
| macos / wasm-gc | **13877.93*** | 14638.76* | 15807.831* | 0.948x* | 1.139x* |
| macos / js | 24826.027* | **23795.658*** | 46908.316* | 1.043x* | 1.971x* |
| windows / native | 9871.05 | **9822.264** | 225102.238* | 1.005x | 22.918x* |
| windows / wasm | 14045.01 | 13926.927 | **8746.676** | 1.008x | 0.628x |
| windows / wasm-gc | **15088.353*** | 15211.341* | 16658.706* | 0.992x* | 1.104x* |
| windows / js | **14105.1** | 15449.09* | 38233.849 | 0.913x* | 2.711x |

## PBKDF2-HMAC-SHA256 iter=256 key_len=32 (ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 96040.419 | 95348.928 | **88896.945** | 1.007x | 0.932x |
| linux / wasm | 142710.443 | 146044.772 | **95332.794*** | 0.977x | 0.668x* |
| linux / wasm-gc | 129920.424 | 127644.411 | **118176.705** | 1.018x | 0.926x |
| linux / js | **154025.915** | 154136.844 | 310675.56 | 0.999x | 2.017x |
| macos / native | 234901.131* | 289218.632* | **209750.401*** | 0.812x* | 0.893x* |
| macos / wasm | 257499.587* | 246949.012* | **156025.38*** | 1.043x* | 0.632x* |
| macos / wasm-gc | 248305.665* | 252232.559* | **231733.619*** | 0.984x* | 0.933x* |
| macos / js | **291148.673*** | 298077.673* | 636210.356* | 0.977x* | 2.185x* |
| windows / native | **133714.909** | 134404.148 | 3265082.903 | 0.995x | 24.418x |
| windows / wasm | 192931.833 | 198173.809* | **114194.905*** | 0.974x* | 0.592x* |
| windows / wasm-gc | **219652.912*** | 225652.526* | 237718.875* | 0.973x* | 1.082x* |
| windows / js | 193840.59 | **190656.098** | 547209.156 | 1.017x | 2.87x |

## PBKDF2-HMAC-SHA256 iter=64 key_len=64 (ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **48040.059** | 54769.701 | 51207.598 | 0.877x | 1.066x |
| linux / wasm | 72333.795 | 72030.133 | **47230.092** | 1.004x | 0.656x |
| linux / wasm-gc | 64460.97 | 64674.214 | **60259.481** | 0.997x | 0.935x |
| linux / js | 78036.574 | **78004.545** | 158834.906 | 1x | 2.036x |
| macos / native | 106867.549* | 108658.083* | **68337.791*** | 0.984x* | 0.639x* |
| macos / wasm | 111276.608* | 117464.507* | **65649.211*** | 0.947x* | 0.59x* |
| macos / wasm-gc | 96179.477* | **95887.837*** | 96217.969* | 1.003x* | 1.003x* |
| macos / js | 164130.18* | **129566.777*** | 303168.123* | 1.267x* | 2.34x* |
| windows / native | 68215.577 | **68079.793** | 1632508.852 | 1.002x | 23.979x |
| windows / wasm | 97576.607 | 97993.048 | **57453.056** | 0.996x | 0.589x |
| windows / wasm-gc | **106792.366*** | 125585.351* | 123302.37* | 0.85x* | 1.155x* |
| windows / js | **96949.397** | 98604.65 | 279979.722 | 0.983x | 2.888x |

## PBKDF2-HMAC-SHA256 iter=256 key_len=64 (ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 212649.82 | 216518.555 | **178715.204** | 0.982x | 0.84x |
| linux / wasm | 284661.9 | 285082.817 | **183916.581** | 0.999x | 0.646x |
| linux / wasm-gc | 270513.724 | 254013.725 | **234873.076** | 1.065x | 0.925x |
| linux / js | **332546.195*** | 348714.834 | 704604.562 | 0.954x* | 2.119x* |
| macos / native | 462812.011* | 430783.621* | **264154.73*** | 1.074x* | 0.613x* |
| macos / wasm | 414481.524* | 447584.717 | **243941.073** | 0.926x* | 0.589x* |
| macos / wasm-gc | **399118.658*** | 427823.083* | 425690.643* | 0.933x* | 1.067x* |
| macos / js | 504642.691* | **498153.584*** | 1113493.609 | 1.013x* | 2.235x* |
| windows / native | **267842.253** | 274605.275 | 6697991.607 | 0.975x | 25.007x |
| windows / wasm | 382481.829 | 382947.964 | **221603.183** | 0.999x | 0.579x |
| windows / wasm-gc | 433685.195* | **418382.477*** | 498586.496* | 1.037x* | 1.192x* |
| windows / js | 382330.25 | **378216.298** | 1088405.068 | 1.011x | 2.878x |

## PBKDF2-HMAC-SHA256 iter=64 key_len=128 (ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 98374.65 | **40122.197** | 89341.985 | 2.452x | 2.227x |
| linux / wasm | 151787.791* | **54397.682*** | 93627.37 | 2.79x* | 1.721x* |
| linux / wasm-gc | 127643.898 | 134904.66* | **120053.908** | 0.946x* | 0.941x |
| linux / js | **154797.455** | 154820.361 | 315215.742 | 1x | 2.036x |
| macos / native | 200146.4* | **80618.869*** | 137554.509* | 2.483x* | 1.706x* |
| macos / wasm | 245000.73* | **113197.057*** | 172051.593* | 2.164x* | 1.52x* |
| macos / wasm-gc | 263583.018* | **240064.163*** | 251732.466 | 1.098x* | 1.049x* |
| macos / js | **214042.473** | 222392.917 | 491014.048 | 0.962x | 2.294x |
| windows / native | 135579.473 | **77519.186** | 3635212.857* | 1.749x | 46.894x* |
| windows / wasm | 207976.422* | **58985.984*** | 113538.292 | 3.526x* | 1.925x* |
| windows / wasm-gc | **212425.891*** | 220767.622* | 229226.002* | 0.962x* | 1.079x* |
| windows / js | 193925.028 | **193268.358** | 556097.929 | 1.003x | 2.877x |

## PBKDF2-HMAC-SHA256 iter=256 key_len=160 (5 blocks, ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 474694.178 | **249969.013** | 444407.997 | 1.899x | 1.778x |
| linux / wasm | 756758.626* | **335214.607** | 457107.24 | 2.258x* | 1.364x |
| linux / wasm-gc | 632658.118 | 633544.967 | **584449.479** | 0.999x | 0.924x |
| linux / js | **773660.412** | 841990.76* | 1544674.842 | 0.919x* | 1.997x |
| macos / native | 1063031.658* | **544985.489*** | 695999.401* | 1.951x* | 1.277x* |
| macos / wasm | 1184243.276* | **621703.873*** | 778254.204* | 1.905x* | 1.252x* |
| macos / wasm-gc | **1217240.168*** | 1364270.873* | 1365665.677* | 0.892x* | 1.122x* |
| macos / js | **1079215.177*** | 1143684.623* | 2530226.334 | 0.944x* | 2.345x* |
| windows / native | 723595.7* | **455668.116** | 17412419.1* | 1.588x* | 38.213x* |
| windows / wasm | 1019165* | **471900.529*** | 606021.077* | 2.16x* | 1.284x* |
| windows / wasm-gc | **995562.516** | 1008526.114 | 1072952.888 | 0.987x | 1.078x |
| windows / js | 974258.821 | **949874.633** | 2747548.149 | 1.026x | 2.893x |

## PBKDF2-HMAC-SHA256 iter=4096 key_len=64 (ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 3123906.707* | 3120683.167 | **2825689.556** | 1.001x* | 0.905x |
| linux / wasm | 4535808.231 | 4541870.945 | **2922119.602** | 0.999x | 0.644x |
| linux / wasm-gc | **4043664.691** | 4554621.503 | 4226053.829 | 0.888x | 1.045x |
| linux / js | **5087137.366*** | 5181137.983* | 9832913.825 | 0.982x* | 1.933x* |
| macos / native | 7157690.54* | 7478489.884* | **4736401.752*** | 0.957x* | 0.662x* |
| macos / wasm | 7653079.25* | 7809724.704* | **6326307.604*** | 0.98x* | 0.827x* |
| macos / wasm-gc | **8419386.285*** | 8773238.929* | 9269057.34* | 0.96x* | 1.101x* |
| macos / js | 7657101.584* | **6498612.371** | 16371502.749* | 1.178x* | 2.519x* |
| windows / native | 4600823.292* | **4368200.304** | 106619636.5 | 1.053x* | 24.408x |
| windows / wasm | 6669512.1* | 6666963.765* | **4047939.6*** | 1x* | 0.607x* |
| windows / wasm-gc | **6362421.344** | 6383845.5 | 6869634.6 | 0.997x | 1.08x |
| windows / js | **6063549.125** | 6113338.353 | 17287428.667 | 0.992x | 2.851x |

## Interpretation and bottleneck notes

**Headline: 4-lane multi-buffer SHA-256 gives real ~2.4x native / ~3x `wasm` SIMD speedups when `key_len >= 97` forms full 4-block groups, but 7 of 12 shapes (`key_len` 32/64) run scalar on all labels, and `core` PBKDF2 is slow on Windows native yet faster on Linux/`wasm` scalar.** **Dispatch explains the bimodal `SIMD/scalar`:** `own-simd` runs V128 only when `nblocks >= 4` (`key_len >= 97`). For `key_len` 32 (`k32`) and 64 (`k64`, including `c4096-k64`), `nblocks` is 1 or 2, so `own-simd` runs the identical scalar loop as `own-scalar`: `SIMD/scalar` medians on those 7 shapes are `1.00` native and `1.00` `wasm` (~1.00 by construction). On `key_len=128` (`k128`, 1 full vector group, 0 tail), `SIMD/scalar` medians jump to `2.45` native (range `2.40-2.45`; per-OS medians `[2.45, 2.48, 1.83]` = `[linux, macos, windows]`) and `2.94` on `wasm` (range `2.79-3.16`). `pbkdf2-k160` (`key_len=160` = 1 vector group of 4 blocks + 1 scalar tail block, 20% scalar share) drops to `SIMD/scalar` `1.90` native, and `pbkdf2-c16-k128` (`iter=16` small iteration count, larger fixed HMAC-setup share) is `2.26` native. This cleanly shows the expected scaling with vector-block fraction. **Vs `core` `crypto/pbkdf2` (`@core_pbkdf.key(Sha256, ...)`):** on vector-active `k128`, `best/ref` median is `2.29` native (range `2.23-2.40`) and `1.90` `wasm` - entirely from SIMD, because our scalar `own-scalar` only reaches `sc/ref` `0.91` native / `0.60` `wasm` (`own-scalar` is ~10% slower than `core` on native and ~40% slower on `wasm`). On scalar `k32`/`k64` groups `best/ref` is `0.93` native (`0.84-1.07`, roughly parity/slightly behind `core`) and **`0.63` on `wasm` (`0.58-0.65`, clearly slower than `core`)**: `core`'s HMAC-SHA256 inner/outer precomputed-pad loop runs tighter on linear-memory `wasm` than ours. On `wasm-gc` `best/ref` medians are `~1.0` (parity), while on `js` ours wins `best/ref` `2.23` on `k32`/`k64` and `~2.2x` overall across `key_len` (pure scalar loop; both labels scalar on `js`). **Windows native `core` anomaly (again not a SIMD win):** on Windows native `core` `iter=1024, key_len=32` takes `12945 us` vs `353 us` on Linux native and `438 us` on Windows `wasm` (ours Windows native scalar `532 us`), inflating Windows native `best/ref` to OS medians `24.41x` (`k32/k64`) and `46.89x` (`k128`). `core` PBKDF2-HMAC-SHA256 uses `core/crypto/sha256` whose native SIMD schedule calls `@simd.i8x16_shuffle`; on native targets without SSSE3 enabled that generic shuffle lowers to a scalar byte-shuffle fallback (`pshufb` in `moonbit_simd.h` is `#ifdef __SSSE3__`), collapsing `core`'s PRF throughput on that target. Ignore Windows native `core` ratios when judging SIMD. **Noise caveat (important for this module):** PBKDF2 has the highest sample variability in this batch - median `std_dev_pct` is `4.56%` native, `5.49%` `wasm`, `5.74%` `wasm-gc`, with `202/432` summaries at CV >= 5% (`50`/`58`/`60` out of 108 on native/`wasm`/`wasm-gc`). Near-1.0 differences (`k32/k64` native `0.93`/`0.84-1.07` range, `wasm-gc` `~1.07`) are not statistically decisive; the `k128` ~2-3x `SIMD/scalar` gaps exceed typical jitter.

## Runners

- linux · Intel(R) Xeon(R) 6973P-C (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · AMD EPYC 7763 64-Core Processor                 (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
