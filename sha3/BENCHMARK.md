# SHA3-256 and batch hashing benchmarks (XKCP Keccak-f[1600] SIMD port)

Attempt 1 of [CI run 51731325513](https://github.com/justjavac/moonbit-simd/actions/runs/51731325513) measured [1e3deb5](https://github.com/justjavac/moonbit-simd/commit/1e3deb5cf2f1bd126645176ae8787510bf4b91ae). Three systems, four backends, and 36 cases per backend (**432 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

Ports **FIPS 202 SHA3-256** (rate 136 bytes, capacity 512 bits, domain byte `0x06`, 24 rounds of `Keccak-f[1600]`) after XKCP (`KeccakP-1600-times2/SIMD128` dual-instance permutation and `KeccakP-1600` `ref-64bits` scalar permutation, CC0 files). **Actual permutation dispatch:** single-stream `hash` and `Hasher` use the **scalar** `UInt64` Keccak permutation on **all backends for both `simd=false` and `simd=true`** (local measurements found single-stream `V128` permutation ~1.5-2x slower than scalar, so single-stream intentionally does not vectorize); therefore `hash-*` and `stream-*` run the same scalar permutation for `own-scalar` and `own-simd`. Only `hash_many(simd=true)` on `native`/`wasm` uses paired dual-instance `V128` (`i64x2`, lane 0 = message A, lane 1 = message B) permutations (`keccak_times2`) on the **common full 136-byte block prefix** `common = min(a.length()/136, b.length()/136)` of each message pair; it then extracts lane states into two scratch arrays and finishes remaining full blocks, the padded final block, and squeeze **scalarly per message** (odd trailing message also scalar). On `wasm-gc`/`js` `hash_many(simd=true)` uses the scalar fill loop. Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`), and `core` (bundled `moonbitlang/core/crypto/sha3`: `sum256` one-shot, `Sha3::new256()`/`update`/`finish` streaming where core `finish` uses `finish_copy` so non-consuming, and `core_hash_many` looping `@core_sha3.sum256` into a fresh `Array[Bytes]` for `batch-*`). `batch-*` compares fresh output arrays and fresh per-message digest `Bytes` allocations symmetrically inside timing (`<size>` total input bytes, `<param>` message count `N`, fixed message length `size / N` per batch case); `<param>` is view byte offset for `hash-*` and chunk byte size for `stream-*`. Hash and stream expected values are verified outside timing against offline Python `hashlib.sha3_256` digests, and timed outputs are kept via a dedicated `@bench` keep sink. Snapshot provenance: all three OS records in this report come from one complete single-library workflow_dispatch run 51731325513 (run_id 51731325513 shown above), run_attempt 1, source_commit 1e3deb5cf2f1bd126645176ae8787510bf4b91ae, with Measure (linux/macos/windows) and Generate module reports all success. The five batch-6 modules were measured in separate per-module CI runs to stay within runner queue limits, so run_id differs across the five modules while each module's own snapshot is internally one run, one attempt, one commit.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input view byte length for hash-* cases, total byte count across all messages in the batch (equal to message_count times per-message byte length) for batch-* cases, and total byte count across pre-sliced write chunks for stream-* cases. `param` means: input view byte offset in backing Bytes (0 or 1) for hash-* cases; number of messages N in the batch (16, 64, or 256, each of byte length size / N) for batch-* cases; pre-sliced write chunk byte size (4096 or 16384) for stream-* cases.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **SHA3-256 hash-empty, 0 input bytes (offset 0, ns)** (`0:0`): median SIMD speedup **1.014x** (range 0.923–1.051x); median best-ours vs fastest comparison **1.008x** (range 0.923–1.065x)
- **SHA3-256 hash-64, 64 input bytes (offset 0, ns)** (`64:0`): median SIMD speedup **0.998x** (range 0.905–1.173x); median best-ours vs fastest comparison **1.013x** (range 0.915–1.183x)
- **SHA3-256 hash-64k, 65536 input bytes (offset 0)** (`65536:0`): median SIMD speedup **0.999x** (range 0.899–1.032x); median best-ours vs fastest comparison **1.005x** (range 0.953–1.124x)
- **SHA3-256 hash-1m, 1048576 input bytes (offset 0)** (`1048576:0`): median SIMD speedup **1.002x** (range 0.964–1.199x); median best-ours vs fastest comparison **0.983x** (range 0.876–1.27x)
- **SHA3-256 batch hash_many of 16 messages x 32 bytes = 512 total bytes (ns/batch)** (`512:16`): median SIMD speedup **0.975x** (range 0.788–1.145x); median best-ours vs fastest comparison **1.046x** (range 0.949–1.329x)
- **SHA3-256 batch hash_many of 64 messages x 64 bytes = 4096 total bytes** (`4096:64`): median SIMD speedup **0.976x** (range 0.866–1.163x); median best-ours vs fastest comparison **1.077x** (range 0.953–1.322x)
- **SHA3-256 batch hash_many of 64 messages x 1024 bytes = 65536 total bytes** (`65536:64`): median SIMD speedup **1.037x** (range 0.993–1.536x); median best-ours vs fastest comparison **1.046x** (range 0.99–1.529x)
- **SHA3-256 streaming on 1048576 bytes in 16384-byte writes** (`1048576:16384`): median SIMD speedup **0.997x** (range 0.903–1.05x); median best-ours vs fastest comparison **1x** (range 0.833–1.441x)

## SHA3-256 hash-empty, 0 input bytes (offset 0, ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 348.549 | 345.715 | **339.265** | 1.008x | 0.981x |
| linux / wasm | **479.609** | 480.332 | 494.886 | 0.998x | 1.032x |
| linux / wasm-gc | **433.036** | 446.119 | 441.4 | 0.971x | 1.019x |
| linux / js | 47722.285 | 45413.755 | **45075.918** | 1.051x | 0.993x |
| macos / native | 380.759* | 412.341* | **373.803*** | 0.923x* | 0.982x* |
| macos / wasm | 567.072* | **540.239*** | 562.579* | 1.05x* | 1.041x* |
| macos / wasm-gc | 503.804* | **489.085*** | 520.759* | 1.03x* | 1.065x* |
| macos / js | 45443.988* | 43770.611* | **40411.189*** | 1.038x* | 0.923x* |
| windows / native | 480.324 | **471.452** | 492.799 | 1.019x | 1.045x |
| windows / wasm | **480.743** | 503.742* | 482.599 | 0.954x* | 1.004x |
| windows / wasm-gc | 445.972 | **443.979** | 446.748 | 1.004x | 1.006x |
| windows / js | 46508.839 | **44300.882** | 44694.542 | 1.05x | 1.009x |

## SHA3-256 hash-64, 64 input bytes (offset 0, ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 369.879 | 371.051 | **366.873** | 0.997x | 0.992x |
| linux / wasm | **490.894** | 494.739 | 500.129 | 0.992x | 1.019x |
| linux / wasm-gc | **467.696** | 469.798 | 478.396 | 0.996x | 1.023x |
| linux / js | 45990.717 | 45479.902 | **43868.38** | 1.011x | 0.965x |
| macos / native | 498.854* | 425.115* | **389.053*** | 1.173x* | 0.915x* |
| macos / wasm | **583.136*** | 644.246* | 658.733* | 0.905x* | 1.13x* |
| macos / wasm-gc | 552.321* | **489.387*** | 579.159* | 1.129x* | 1.183x* |
| macos / js | 44046.151* | **38323.219*** | 39818.194* | 1.149x* | 1.039x* |
| windows / native | **488.453** | 488.743 | 507.846 | 0.999x | 1.04x |
| windows / wasm | 501.914 | 497.264 | **487.163** | 1.009x | 0.98x |
| windows / wasm-gc | **481.483** | 486.195 | 485.024 | 0.99x | 1.007x |
| windows / js | 44822.963 | 45305.958 | **44389.94** | 0.989x | 0.99x |

## SHA3-256 hash-64k, 65536 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.356 | 0.357 | **0.37** | 1.003x | 0.965x |
| linux / wasm | 0.317 | 0.317 | **0.325** | 1.001x | 0.976x |
| linux / wasm-gc | **0.285** | 0.285 | 0.273 | 1x | 1.045x |
| linux / js | 0.003 | 0.003 | **0.003** | 0.998x | 0.99x |
| macos / native | **0.334*** | 0.308* | 0.32* | 0.922x* | 1.045x* |
| macos / wasm | **0.341*** | 0.306* | 0.303* | 0.899x* | 1.124x* |
| macos / wasm-gc | 0.297* | 0.295* | **0.297*** | 0.994x* | 0.998x* |
| macos / js | 0.003* | **0.003*** | 0.003* | 1.032x* | 1.024x* |
| windows / native | 0.328 | 0.327 | **0.336** | 0.995x | 0.976x |
| windows / wasm | 0.313 | 0.314 | **0.329** | 1.002x | 0.953x |
| windows / wasm-gc | 0.276 | **0.276** | 0.263 | 1.002x | 1.051x |
| windows / js | **0.003** | 0.003 | 0.003 | 0.992x | 1.012x |

## SHA3-256 hash-1m, 1048576 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.361 | 0.36 | **0.369** | 0.996x | 0.98x |
| linux / wasm | 0.318 | 0.317 | **0.327** | 0.997x | 0.973x |
| linux / wasm-gc | **0.285** | 0.285 | 0.273 | 1x | 1.045x |
| linux / js | 0.003 | 0.003 | **0.003** | 1.004x | 0.986x |
| macos / native | 0.318* | 0.306* | **0.363*** | 0.964x* | 0.876x* |
| macos / wasm | 0.306* | 0.34* | **0.351*** | 1.11x* | 0.967x* |
| macos / wasm-gc | 0.311* | **0.338*** | 0.266* | 1.087x* | 1.27x* |
| macos / js | 0.003* | **0.004*** | 0.004* | 1.199x* | 1.001x* |
| windows / native | 0.325 | 0.327 | **0.336** | 1.007x | 0.973x |
| windows / wasm | 0.312 | 0.315 | **0.332** | 1.009x | 0.949x |
| windows / wasm-gc | **0.275** | 0.274 | 0.266 | 0.997x | 1.033x |
| windows / js | **0.003** | 0.003* | 0.003 | 0.968x* | 1.018x |

## SHA3-256 batch hash_many of 16 messages x 32 bytes = 512 total bytes (ns/batch) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **5498.662** | 5667.3 | 5647.947 | 0.97x | 1.027x |
| linux / wasm | **7353.949** | 7956.853 | 8093.318 | 0.924x | 1.101x |
| linux / wasm-gc | 7026.668 | **7002.823** | 7313.254 | 1.003x | 1.044x |
| linux / js | **708765.538** | 719318.839 | 709412.115 | 0.985x | 1.001x |
| macos / native | **5744.377*** | 6265.812* | 6040.811* | 0.917x* | 1.052x* |
| macos / wasm | 8055.197* | **7797.871*** | 8788.891* | 1.033x* | 1.127x* |
| macos / wasm-gc | **5609.449*** | 7122.518* | 7453.922* | 0.788x* | 1.329x* |
| macos / js | 546355.053 | **477342.74** | 488331.022 | 1.145x | 1.023x |
| windows / native | **6590.435** | 6946.395 | 7663.439 | 0.949x | 1.163x |
| windows / wasm | **7318.391** | 7926.772 | 7666.357 | 0.923x | 1.048x |
| windows / wasm-gc | **7089.943** | 7108.835 | 7386.619 | 0.997x | 1.042x |
| windows / js | 784532.313* | 801125.082* | **744162.287*** | 0.979x* | 0.949x* |

## SHA3-256 batch hash_many of 64 messages x 64 bytes = 4096 total bytes (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **0.171** | 0.166 | 0.165 | 0.976x | 1.034x |
| linux / wasm | **0.13** | 0.124 | 0.121 | 0.954x | 1.074x |
| linux / wasm-gc | **0.133** | 0.132 | 0.126 | 0.993x | 1.061x |
| linux / js | **0.001*** | 0.001 | 0.001 | 0.951x* | 1.033x* |
| macos / native | **0.141*** | 0.122* | 0.124* | 0.866x* | 1.134x* |
| macos / wasm | **0.123*** | 0.12* | 0.1* | 0.977x* | 1.224x* |
| macos / wasm-gc | 0.144* | **0.168*** | 0.127* | 1.163x* | 1.322x* |
| macos / js | 0.002* | **0.002*** | 0.002* | 1.009x* | 1.154x* |
| windows / native | **0.143** | 0.138 | 0.123 | 0.964x | 1.165x |
| windows / wasm | **0.13** | 0.122 | 0.12 | 0.938x | 1.08x |
| windows / wasm-gc | 0.131 | **0.131** | 0.123 | 1x | 1.063x |
| windows / js | 0.001* | 0.001* | **0.001** | 1.067x* | 0.953x* |

## SHA3-256 batch hash_many of 64 messages x 1024 bytes = 65536 total bytes (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.34 | **0.362** | 0.344 | 1.065x | 1.053x |
| linux / wasm | 0.291 | **0.33** | 0.29 | 1.134x | 1.139x |
| linux / wasm-gc | **0.265** | 0.263 | 0.255 | 0.993x | 1.039x |
| linux / js | 0.002 | **0.002** | 0.002 | 1.002x | 1.007x |
| macos / native | 0.295* | **0.454*** | 0.297* | 1.536x* | 1.529x* |
| macos / wasm | 0.278* | **0.333*** | 0.319* | 1.197x* | 1.044x* |
| macos / wasm-gc | **0.297*** | 0.296* | 0.287* | 0.996x* | 1.034x* |
| macos / js | 0.003* | **0.004** | 0.003* | 1.034x* | 1.154x* |
| windows / native | 0.306 | **0.316** | 0.301 | 1.032x | 1.047x |
| windows / wasm | 0.293 | **0.378** | 0.302 | 1.291x | 1.25x |
| windows / wasm-gc | **0.26** | 0.26 | 0.25 | 0.999x | 1.039x |
| windows / js | 0.003* | 0.003 | **0.003** | 1.039x* | 0.99x |

## SHA3-256 streaming on 1048576 bytes in 16384-byte writes (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.361 | 0.36 | **0.372** | 0.997x | 0.971x |
| linux / wasm | 0.315 | 0.316 | **0.325** | 1.004x | 0.973x |
| linux / wasm-gc | **0.277** | 0.276 | 0.273 | 0.996x | 1.016x |
| linux / js | **0.003** | 0.003 | 0.003 | 0.981x | 1.003x |
| macos / native | **0.291*** | 0.273* | 0.245* | 0.938x* | 1.191x* |
| macos / wasm | 0.283* | 0.297* | **0.357*** | 1.05x* | 0.833x* |
| macos / wasm-gc | 0.305* | **0.305*** | 0.288* | 1.001x* | 1.062x* |
| macos / js | **0.003*** | 0.003* | 0.002* | 0.903x* | 1.441x* |
| windows / native | 0.328 | 0.325 | **0.335** | 0.993x | 0.979x |
| windows / wasm | 0.316 | 0.314 | **0.331** | 0.993x | 0.954x |
| windows / wasm-gc | 0.266 | 0.265 | **0.267** | 0.997x | 0.997x |
| windows / js | **0.003** | 0.003 | 0.003 | 0.999x | 1.033x |

## Interpretation and bottleneck notes

Ratios are 3-OS medians of unrounded mean-time ratios (`SIMD/scalar` = `own-scalar` / `own-simd` time; `best-ours vs core` = `core` time / best `own-*` time, **above 1 = ours/SIMD faster**). **Runner noise caveat for this snapshot:** `linux` has **0/36** CV >= 5% cases on `native`/`wasm`/`wasm-gc` and `windows` has 0-1/36 on those backends, whereas **`macos` has 36/36 CV >= 5% on `native`/`wasm`/`wasm-gc` and 31/36 on `js`** (shared `Apple M1 (Virtual)` VM contention; e.g. macOS `batch-64x1k` `own-simd` CV 15.9%, `hash-1m` 9.8%). Conclusions below therefore prioritize the clean Linux and Windows measurements and cite macOS medians only with that caveat.

**First, understand what `simd=true` actually does here:** single-stream `hash` and `Hasher` deliberately run the **scalar permutation on all backends for both `simd=false` and `simd=true`** (single-stream `V128` was ~1.5-2x slower locally). Only `hash_many(simd=true)` on `native`/`wasm` uses dual-message `times2` `V128` permutations, and only over each pair's shared full 136-byte blocks.

**`hash-*` and `stream-*` (`SIMD/scalar` ~1.0 by design; parity with `core`).**
- `SIMD/scalar` 3-OS medians are **0.99-1.00 on native/wasm** and **~1.00 on `wasm-gc`** for every `hash-*` and `stream-*` case (the same scalar permutation is called; small `js` medians like `hash-empty` 1.05 / `stream-64k` 1.08 are code-layout noise on scalar fallback).
- Against `core` `crypto/sha3`, `best-ours` on `hash-*` medians are **0.97-0.98 native** (Linux/Windows ~0.97-0.99), **0.96-1.03 wasm** (Linux/Windows mostly 0.95-0.99), **1.02-1.05 wasm-gc**, and **0.99-1.00 js**; `stream-*` medians are **0.98-1.00 native**, **0.95-0.98 wasm** (slightly trailing `core` by ~2-5% on wasm bulk streams), **1.02-1.04 wasm-gc**, **1.01-1.03 js**. This is near parity because `core` SHA3 is also a scalar `UInt64` sponge without hardware SHA-3 instructions (and both read native lanes bytewise to avoid C alignment UB); our single-stream path offers **no SIMD speedup over scalar or over `core`**.

**Where `hash_many` SIMD works: only multi-block messages sharing enough 136-byte blocks (`batch-64x1k`).**
- `batch-64x1k` (64 messages x 1 KiB, so `fa = fb = 7` full 136 B blocks shared per pair) is the one group with clean, consistent SIMD speedups on Linux and Windows: `SIMD/scalar` = **1.07 Linux native / 1.03 Windows native** (CV 0.1-0.3%; 3-OS median 1.07) and **1.13 Linux wasm / 1.29 Windows wasm** (CV 0.1-0.6%; 3-OS median 1.20).
- Even our scalar `hash_many` beats `core`'s `sum256` loop on small batches: `sc_vs_ref` (`core` / `own-scalar`) medians on `batch-small` are **1.05 native / 1.10 wasm**, and on `batch-64x64` **1.13 native / 1.08 wasm** (Linux/Windows 1.03-1.19x native, 1.05-1.10x wasm at CV < 1.7%). Cause: `core` `sum256` constructs a fresh `Sponge` (allocating `Sponge` struct and its 25-word `state` `FixedArray[UInt64]`) on every message, while `hash_many_scalar_fill` allocates **one 25-word scratch array per `hash_many` call** and reuses it across all messages (`hash_with_scratch`), allocating only the required fresh 32-byte digest `Bytes` per output (symmetric with `core`'s fresh output). On `batch-64x1k` `best-ours vs core` 3-OS medians reach **1.05 native / 1.14 wasm** (Windows wasm ~1.25x).

**Weak cases where `hash_many` SIMD is slower or does not help, and exact causes.**
1. **Short-message batches `< 136` bytes (`batch-small` 32 B, `batch-64x64` 64 B, `batch-256x64` 64 B) run ZERO shared vector permutations yet still pay vector pair overhead - so `simd=true` is consistently slower than `own-scalar`.** For these messages `fa = fb = 0` and `common = 0`, so the `while blk < common` loop in `hash_pair_simd_into` executes **zero `keccak_times2` calls**. Nevertheless, for every pair it still: zeroes 25 `V128` slots in `sv`, executes **50 `i64x2_extract_lane` + 50 `FixedArray` stores** into `st_a`/`st_b`, and then calls scalar `finish_scalar_into` twice (scalar tail absorb + scalar padded final permutation + squeeze). Clean low-CV Linux/Windows `SIMD/scalar` on these three groups is **0.95-0.99 native** (`batch-small` 0.95 Windows / 0.97 Linux at CV 0.4-1.9%; `batch-64x64` 0.96-0.98) and **0.92-0.95 `wasm`** (`batch-small` **0.92 on both Linux and Windows** - 7.35 -> 7.96 us on Linux, CV 0.6%/0.4%; `batch-64x64` 0.95 Linux / 0.94 Windows; `batch-256x64` 0.95 Linux / 0.93 Windows). So for batches of `< 136 B` messages `hash_many(..., simd=false)` is the faster choice on `native`/`wasm`. Against `core`, these short-batch cases still land around **1.03-1.13x** (3-OS median `best-ours vs core` 1.05-1.13 native, 1.08-1.10 wasm on `batch-small`/`batch-64x64`) thanks to the scratch-array reuse described above, not SIMD.
2. **Even on `batch-64x1k` the `times2` speedup is modest (1.03-1.29x, not 2x).** Three reasons: (a) only **two** independent messages share a `V128` (`i64x2` 64-bit lanes = 2 states per pass); (b) portable `V128` lacks a native 64-bit rotate instruction on SSE2/Wasm, so every Keccak lane rotation in `keccak_times2` expands to **`i64x2_shl` + `i64x2_shr_u` + `v128_or_`** (3 vector ops per rotate vs one scalar `rol` instruction on native); (c) shared vectorization covers only the common 7-block prefix, after which each pair pays **50 lane extractions + 50 state stores** plus scalar tail/padding permutations and squeezes per message.
3. **Non-SIMD backends and noisy macOS batch numbers.** On `wasm-gc` and `js`, `hash_many(simd=true)` runs the scalar fill loop, so `batch-*` `SIMD/scalar` is ~1.00 on `wasm-gc` (0.99-1.16 per-OS scatter within macOS CV noise; 3-OS medians 1.00-1.01) and ~0.99-1.03 on `js` (js CV >= 5% on 31/36 macOS and 11/36 Windows cases). `best-ours vs core` on non-SIMD `batch-*` is near parity (**1.04-1.06 `wasm-gc`**, **0.98-1.03 `js`**). On `macos` `batch-64x1k` `SIMD/scalar` median reads 1.54 (and `batch-256x64` reads 0.84), but all of those macOS cases exceed CV 5% (15.9% on `batch-64x1k` `own-simd`), so they are not reliable estimates of steady-state speedup - use Linux/Windows clean ratios above.

## Runners

- linux · INTEL(R) XEON(R) PLATINUM 8573C (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · AMD EPYC 9V74 80-Core Processor                 (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
