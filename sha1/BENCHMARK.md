# SHA-1 hashing and parallel batch hashing (portable V128 schedule and multi-buffer)

Attempt 1 of [CI run 51843987088](https://github.com/justjavac/moonbit-simd/actions/runs/51843987088) measured [f2970cb](https://github.com/justjavac/moonbit-simd/commit/f2970cb37d17bfd21c502bb296fb1c834c8c6fe6). Three systems, four backends, and 36 cases per backend (**432 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

Ports **SHA-1** (FIPS 180-4: 64-byte blocks, 80 rounds, 20-byte digest, 56-byte padding threshold, 64-bit big-endian bit length) from RustCrypto `sha1` 0.10.7 `compress/soft.rs` round/schedule reference (tag `sha1-v0.10.7`, commit `0b32162344ab2bbc3749889370927ae49137d4ae`) with portable `V128` (`i32x4`) schedule acceleration and 4-way `i32x4` multi-buffer parallel compression. Labels are `own-scalar` (`simd=false`, scalar `UInt32` schedule and 80 rounds everywhere), `own-simd` (`simd=true`), and `core` (bundled `moonbitlang/core/crypto/sha1`: `sum` one-shot, `Sha1()`/`update`/`finish` non-consuming streaming, and a `sum`-per-message loop into a fresh `Array[Bytes]` for `batch-*`). Exact `own-simd` dispatch on `native`/`wasm`: single-stream `hash` and `Hasher` expand message schedule words in 4-word `V128` `i32x4` groups via overlapping `v128_load` windows from private `wbuf` into `wbuf` (lane 3 computed scalarly from the stored `W[s]` word) and execute all 80 rounds on scalar `UInt32` registers for **every full 64-byte block including padded final blocks**, with **no minimum byte-length threshold** and **no `v128_load`/`v128_store` on caller `Bytes`** (no SSSE3 `i8x16_shuffle`/`swizzle` on any backend). `hash_many` on `native`/`wasm` packs complete consecutive groups of 4 messages `inputs[4g..4g+3]` (`g` in `0..N/4`) into four `i32x4` lanes of independent chaining state, runs `max(lane_nblocks)` block steps with masked feed-forward via `v128_bitselect` (finished lanes retain their chaining state while receiving zeroed dummy blocks staged fully each step) and hashes the final `N % 4` messages scalarly, even when the 4 messages have unequal lengths. On `wasm-gc`/`js` `own-simd` is scalar fallback for all APIs. `hash-*` passes borrowed `BytesView` slices (`param` view offset `0` or `1`) and allocates fresh 20-byte digests (`hash-empty` and `hash-64` in ns, others GiB/s of input bytes). `batch-*` has `<size>` total input bytes and `<param>` message count `N` (`size/N` bytes per message: 16x32, 64x64, 256x64, or 64x1024) and allocates fresh output `Array[Bytes]` and digest `Bytes` inside timing for all labels (no byte-length threshold for complete 4-message groups, so `batch-small` of 16 messages runs 4 vector groups). `stream-*` pre-slices chunks outside timing (`<param>` chunk bytes 4096 or 16384), constructs a fresh `Hasher::new` / core `Sha1()` per callback for all labels, writes all chunks, and calls non-consuming `digest()`/`finish()`. Results kept via a dedicated `@bench` keep sink; `verify()` outside timing checks all three labels against offline Python `hashlib.sha1` expected hex.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input view byte length for hash-* cases, total byte count across all messages in the batch (size = N * per-message bytes) for batch-* cases, and total byte count across pre-sliced write chunks for stream-* cases. `param` means: input view byte offset in backing Bytes (0 or 1) for hash-* cases, message count N (16, 64, or 256, each message of byte length size / N) for batch-* cases, and pre-sliced write chunk byte size (4096 or 16384) for stream-* cases.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **SHA-1 hash-empty, 0 input bytes (ns)** (`0:0`): median SIMD speedup **1x** (range 0.683–1.059x); median best-ours vs fastest comparison **0.566x** (range 0.317–7.81x)
- **SHA-1 hash-64, 64 input bytes (ns)** (`64:0`): median SIMD speedup **0.94x** (range 0.625–1.019x); median best-ours vs fastest comparison **0.497x** (range 0.282–9.766x)
- **SHA-1 hash-1k-off1, 1024 bytes at offset 1 (GiB/s)** (`1024:1`): median SIMD speedup **0.999x** (range 0.475–1.267x); median best-ours vs fastest comparison **0.511x** (range 0.249–16.456x)
- **SHA-1 hash-1m, 1 MiB input (GiB/s)** (`1048576:0`): median SIMD speedup **0.915x** (range 0.462–1.012x); median best-ours vs fastest comparison **0.55x** (range 0.245–17.638x)
- **SHA-1 batch-small (16 messages x 32 B, ns per batch)** (`512:16`): median SIMD speedup **1.313x** (range 0.983–2.546x); median best-ours vs fastest comparison **0.742x** (range 0.528–12.216x)
- **SHA-1 batch-64x64 (64 messages x 64 B, GiB/s)** (`4096:64`): median SIMD speedup **1.452x** (range 0.908–2.945x); median best-ours vs fastest comparison **0.732x** (range 0.518–17.42x)
- **SHA-1 batch-64x1k (64 messages x 1 KiB, GiB/s)** (`65536:64`): median SIMD speedup **1.26x** (range 0.89–3.298x); median best-ours vs fastest comparison **0.637x** (range 0.569–23.685x)
- **SHA-1 stream-1m, 16384-byte writes (GiB/s)** (`1048576:16384`): median SIMD speedup **0.949x** (range 0.466–1.101x); median best-ours vs fastest comparison **0.563x** (range 0.251–17.326x)

## SHA-1 hash-empty, 0 input bytes (ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 290.852 | 341.021 | **92.22** | 0.853x | 0.317x |
| linux / wasm | 297.754 | 382.981 | **160.485** | 0.777x | 0.539x |
| linux / wasm-gc | 210.066 | 209.332 | **139.507** | 1.004x | 0.666x |
| linux / js | 770.902 | 773.227 | **737.818*** | 0.997x | 0.957x* |
| macos / native | 640.041* | 716.568* | **223.066*** | 0.893x* | 0.349x* |
| macos / wasm | 752.032* | 748.478* | **285.422*** | 1.005x* | 0.381x* |
| macos / wasm-gc | 489.773* | 462.28* | **233.749*** | 1.059x* | 0.506x* |
| macos / js | 1003.151* | 997.077* | **656.751*** | 1.006x* | 0.659x* |
| windows / native | **408.965** | 598.856 | 3194.2 | 0.683x | 7.81x |
| windows / wasm | 540.073* | 731.927 | **285.8** | 0.738x* | 0.529x* |
| windows / wasm-gc | 397.927* | 383.598 | **263.533** | 1.037x* | 0.687x |
| windows / js | 1098.357 | 1056.744 | **626.922** | 1.039x | 0.593x |

## SHA-1 hash-64, 64 input bytes (ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 551.98 | 657.591 | **155.673** | 0.839x | 0.282x |
| linux / wasm | 527.956 | 690.156 | **232.265** | 0.765x | 0.44x |
| linux / wasm-gc | 394.948 | 396.096 | **250.695** | 0.997x | 0.635x |
| linux / js | 985.383 | 998.561 | **681.11** | 0.987x | 0.691x |
| macos / native | 850.767* | 917.805* | **322.096*** | 0.927x* | 0.379x* |
| macos / wasm | 1058.37* | 1178.437* | **444.472*** | 0.898x* | 0.42x* |
| macos / wasm-gc | 779.198* | 817.835* | **401.463** | 0.953x* | 0.515x* |
| macos / js | 1627.379* | 1638.079* | **780.739*** | 0.993x* | 0.48x* |
| windows / native | **636.073** | 1017.654 | 6211.656 | 0.625x | 9.766x |
| windows / wasm | 884.069 | 1329.289 | **411.812** | 0.665x | 0.466x |
| windows / wasm-gc | 748.517* | 754.527* | **459.525*** | 0.992x* | 0.614x* |
| windows / js | 1577.365 | 1548.518 | **825.707** | 1.019x | 0.533x |

## SHA-1 hash-1k-off1, 1024 bytes at offset 1 (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.219 | 0.181 | **0.88** | 0.828x | 0.249x |
| linux / wasm | 0.287 | 0.196 | **0.702** | 0.682x | 0.409x |
| linux / wasm-gc | 0.31 | 0.31 | **0.483*** | 1.001x | 0.643x* |
| linux / js | 0.255 | 0.255 | **0.41** | 0.999x | 0.623x |
| macos / native | 0.106* | 0.134* | **0.433*** | 1.267x* | 0.311x* |
| macos / wasm | 0.147* | 0.108* | **0.39*** | 0.736x* | 0.376x* |
| macos / wasm-gc | 0.114* | 0.127* | **0.268*** | 1.116x* | 0.474x* |
| macos / js | 0.128* | 0.128* | **0.234*** | 1.003x* | 0.548x* |
| windows / native | **0.305** | 0.145 | 0.019 | 0.475x | 16.456x |
| windows / wasm | 0.17* | 0.093 | **0.406** | 0.55x* | 0.417x* |
| windows / wasm-gc | 0.17* | 0.17* | **0.284*** | 1.002x* | 0.598x* |
| windows / js | 0.153 | 0.153 | **0.249** | 0.999x | 0.613x |

## SHA-1 hash-1m, 1 MiB input (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.235* | 0.201 | **0.961** | 0.854x* | 0.245x* |
| linux / wasm | 0.316 | 0.223 | **0.796** | 0.708x | 0.396x |
| linux / wasm-gc | 0.335 | 0.327 | **0.51*** | 0.977x | 0.656x* |
| linux / js | 0.316 | 0.315 | **0.491** | 0.999x | 0.643x |
| macos / native | 0.171* | 0.172* | **0.411*** | 1.008x* | 0.419x* |
| macos / wasm | 0.16* | 0.097* | **0.383*** | 0.609x* | 0.417x* |
| macos / wasm-gc | 0.148* | 0.146 | **0.291*** | 0.985x* | 0.51x* |
| macos / js | 0.169 | 0.14* | **0.282*** | 0.826x* | 0.601x* |
| windows / native | **0.35** | 0.162 | 0.02 | 0.462x | 17.638x |
| windows / wasm | 0.192* | 0.115 | **0.474** | 0.6x* | 0.405x* |
| windows / wasm-gc | 0.179* | 0.181* | **0.306*** | 1.012x* | 0.59x* |
| windows / js | 0.192 | 0.19 | **0.298** | 0.991x | 0.645x |

## SHA-1 batch-small (16 messages x 32 B, ns per batch) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 4448.802 | 1747.239 | **1379.868** | 2.546x | 0.79x |
| linux / wasm | 4841.408 | 2789.787 | **2414.239** | 1.735x | 0.865x |
| linux / wasm-gc | 3500.663 | 3455.793 | **2301.268** | 1.013x | 0.666x |
| linux / js | 11459.578 | 11661.743 | **10686.616** | 0.983x | 0.933x |
| macos / native | 7039.745* | 4447.227* | **3085.17*** | 1.583x* | 0.694x* |
| macos / wasm | 12341.84* | 6103.476* | **5760.671*** | 2.022x* | 0.944x* |
| macos / wasm-gc | 6903.648* | 6411.969 | **3951.564*** | 1.077x* | 0.616x* |
| macos / js | 18119.382* | 17887.429* | **9444.339*** | 1.013x* | 0.528x* |
| windows / native | 6160.39 | **4064.038** | 49647.696 | 1.516x | 12.216x |
| windows / wasm | 8299.389* | 4257.013 | **4038.455** | 1.95x* | 0.949x |
| windows / wasm-gc | 7497.281* | 6749.131* | **4275.349*** | 1.111x* | 0.633x* |
| windows / js | 17729.995 | 17485.814 | **10995.893** | 1.014x | 0.629x |

## SHA-1 batch-64x64 (64 messages x 64 B, GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.113 | 0.334 | **0.41** | 2.945x | 0.814x |
| linux / wasm | 0.116 | 0.23 | **0.259** | 1.977x | 0.887x |
| linux / wasm-gc | 0.15 | 0.151 | **0.236** | 1.005x | 0.64x |
| linux / js | 0.062 | 0.06 | **0.081** | 0.962x | 0.767x |
| macos / native | 0.074* | 0.131* | **0.188*** | 1.765x* | 0.697x* |
| macos / wasm | 0.053* | 0.121* | **0.154*** | 2.261x* | 0.783x* |
| macos / wasm-gc | 0.075 | 0.068* | **0.142*** | 0.908x* | 0.527x* |
| macos / js | 0.036* | 0.042* | **0.081** | 1.155x* | 0.518x* |
| windows / native | 0.097 | **0.17** | 0.01 | 1.75x | 17.42x |
| windows / wasm | 0.072 | **0.16** | 0.156 | 2.222x | 1.026x |
| windows / wasm-gc | 0.082* | 0.08* | **0.14** | 0.978x* | 0.582x* |
| windows / js | 0.035* | 0.036* | **0.067** | 1.008x* | 0.529x* |

## SHA-1 batch-64x1k (64 messages x 1 KiB, GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.228 | 0.751 | **0.865** | 3.298x | 0.868x |
| linux / wasm | 0.283 | 0.519 | **0.692** | 1.833x | 0.75x |
| linux / wasm-gc | 0.31 | 0.308 | **0.486** | 0.993x | 0.638x |
| linux / js | 0.256 | 0.25 | **0.402** | 0.976x | 0.636x |
| macos / native | 0.169* | 0.342* | **0.548*** | 2.019x* | 0.623x* |
| macos / wasm | 0.156* | 0.264* | **0.315*** | 1.694x* | 0.839x* |
| macos / wasm-gc | 0.147* | 0.13* | **0.252*** | 0.89x* | 0.582x* |
| macos / js | 0.129* | 0.133* | **0.234*** | 1.029x* | 0.569x* |
| windows / native | 0.295 | **0.44** | 0.019 | 1.491x | 23.685x |
| windows / wasm | 0.174 | 0.342* | **0.396** | 1.964x* | 0.865x* |
| windows / wasm-gc | 0.183 | 0.183 | **0.29** | 1.001x | 0.632x |
| windows / js | 0.15 | 0.151 | **0.246** | 1.003x | 0.612x |

## SHA-1 stream-1m, 16384-byte writes (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.238* | 0.206 | **0.945*** | 0.867x* | 0.251x* |
| linux / wasm | 0.326 | 0.222 | **0.807** | 0.681x | 0.404x |
| linux / wasm-gc | 0.333 | 0.336 | **0.507** | 1.01x | 0.663x |
| linux / js | 0.313 | 0.308 | **0.486** | 0.985x | 0.644x |
| macos / native | 0.199* | 0.185* | **0.51*** | 0.928x* | 0.39x* |
| macos / wasm | 0.116* | 0.088* | **0.376*** | 0.755x* | 0.309x* |
| macos / wasm-gc | 0.159* | 0.154* | **0.3** | 0.97x* | 0.529x* |
| macos / js | 0.146* | 0.161 | **0.27*** | 1.101x* | 0.597x* |
| windows / native | **0.343** | 0.16 | 0.02 | 0.466x | 17.326x |
| windows / wasm | 0.191* | 0.108* | **0.452*** | 0.567x* | 0.423x* |
| windows / wasm-gc | 0.2 | 0.2 | **0.317** | 0.999x | 0.631x |
| windows / js | 0.189 | 0.191 | **0.3** | 1.007x | 0.635x |

## Interpretation and bottleneck notes

**Headline: `hash_many` SIMD beats our scalar by ~1.6-3x on vector backends, but single-stream SIMD schedule loses, and `core` native is fast on Linux/macOS yet pathologically slow on Windows native.** **Single-stream (`hash-*` and `stream-*`):** `SIMD/scalar` medians are `0.84` native (range `0.83-0.85`; per-OS medians `[0.84, 0.95, 0.48]` = `[linux, macos, windows]`) and `0.69` on `wasm` (`[0.70, 0.77, 0.62]`), while `wasm-gc`/`js` are scalar fallback (~`1.00`). Our `simd=true` expands only 4-word schedule groups into `wbuf` and still executes 80 serial `UInt32` rounds, re-reading each `W[t]` from `wbuf` with 4 byte loads (~320 byte loads/block). That store/readback round trip costs more than the vector schedule saves; on Windows native `own-simd` drops further to ~`0.48x` of scalar. Against `core` `crypto/sha1`, single-stream `best-ours vs core` is only `0.25` on Linux native and `0.40` on macOS native (`0.41` median on `wasm`): `core` vectorizes schedule with `i8x16_shuffle` into registers without our `wbuf` byte-assembly readback and runs tight scalar rounds, while our `sc/ref` scalar kernel also trails `core` (`sc/ref` ~`0.25` Linux native, `0.41` `wasm`). On `wasm-gc`/`js` ours trails `core` at `0.62`/`0.63`. **Batch (`hash_many`):** `SIMD/scalar` on `batch-*` reaches per-OS medians `[3.00, 1.89, 1.63]` on native and `[1.89, 2.14, 2.09]` on `wasm` (`SIMD/scalar` here is the real SIMD win over `own-scalar`; 4 independent message chains run in `i32x4` lanes with lane-local `rotl` and masked feed-forward). Yet vs `core`'s per-message `sum` loop (`core` has no batch API), `batch-*` `best/ref` is only `0.84` median on native (range `0.79-1.01`) and `0.89` on `wasm`: core's scalar compression per 64-byte message is already faster than our 4-lane SIMD with per-lane block staging (`stage` 256-byte rewrite per block) on Linux native (`own-simd` `~11.4 us` vs `core` `~9.3 us` on `batch-64x64`). On `wasm-gc`/`js` batch labels also fall back to scalar and trail `core` (`0.62`/`0.58`). **Windows native `core` anomaly (do not read Windows ratios as a SIMD win):** on Windows native, `core` `sum` mean on `hash-1m` is `49229 us` vs `1016 us` on Linux native, `2379 us` on macOS native, and `2058 us` on Windows `wasm` (ours `own-scalar` on Windows native is `2791 us`). That inflates Windows native `best/ref` to `16.07x` (`hash-*` median) and ~`17-24x` across other families. Root cause is in `core`: `core/crypto/sha1` and `sha256` native SIMD schedules call `@simd.i8x16_shuffle` heavily, and generic `i8x16_shuffle` on native without SSSE3 enabled in C lowering uses a scalar byte-shuffle fallback (`pshufb` in `moonbit_simd.h` is under `#ifdef __SSSE3__`), which penalizes `core`'s vector schedule on that target while Wasm `i8x16.shuffle` on `wasm` stays native. **Noise caveat:** `sha1` has `median std_dev_pct` `1.7%` native and `4.74%`/`4.58%` on `wasm`/`wasm-gc` (`39`/`50`/`52` of 108 summaries with CV >= 5%); many small-input ratios near 1.0 are within run-to-run jitter.

## Runners

- linux · AMD EPYC 9V45 96-Core Processor (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · AMD EPYC 9V74 80-Core Processor                 (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
