# MD5 hashing with 4-way SSE SIMD multi-buffer batch hashing ported from md5-simd

Attempt 1 of [CI run 51839706237](https://github.com/justjavac/moonbit-simd/actions/runs/51839706237) measured [f2970cb](https://github.com/justjavac/moonbit-simd/commit/f2970cb37d17bfd21c502bb296fb1c834c8c6fe6). Three systems, four backends, and 36 cases per backend (**432 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

Ports **MD5** (RFC 1321: 64-byte blocks, 64 rounds, 16-byte digest, 56-byte padding threshold, 64-bit little-endian bit length) after `ashbob999/md5-simd` commit `2291327a58d2cc3de3ac546bb80df9c2d78c4718` (`source/simd/md5-simd.h`, `md5-simd.cpp`, `simd-functions.h` 128-bit SSE lane layout) for multi-buffer parallel hashing of independent messages. Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`), and `core` (bundled `moonbitlang/core/crypto/md5`: `sum`, `Md5()`/`update`/`finish` non-consuming, and a `sum` loop into a fresh `Array[Bytes]` for `batch-*`). Because single-stream MD5 chains serially over blocks and permutes input words without a recurrence schedule, `hash` and `Hasher` run scalar `UInt32` rounds for both `simd` values on every backend; only `hash_many` runs the 4-lane `i32x4` SIMD multi-buffer kernel on `native`/`wasm` when `simd=true` (scalar tail for `N % 4`, scalar fallback on `wasm-gc`/`js`). `hash-*` passes borrowed views (`param` view offset `0` or `1`) and allocates fresh 16-byte digests (`hash-empty` and `hash-64` in ns). `batch-*` `<size>` is total input bytes and `<param>` is message count `N` (`size/N` bytes per message). `stream-*` pre-slices chunks outside timing, constructs fresh hashers per callback for all labels, writes all chunks, and calls non-consuming finalization once. Timed results kept via a dedicated `@bench` keep sink; `verify()` checks against offline Python `hashlib.md5` expected digests outside timing.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input view byte length for hash-* cases, total byte count across all messages in the batch (size = N * per-message bytes) for batch-* cases, and total byte count across pre-sliced write chunks for stream-* cases. `param` means: input view byte offset in backing Bytes (0 or 1) for hash-* cases, message count N (16, 64, or 256, each message of byte length size / N) for batch-* cases, and pre-sliced write chunk byte size (4096 or 16384) for stream-* cases.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **MD5 hash-empty, 0 input bytes (ns)** (`0:0`): median SIMD speedup **1.008x** (range 0.877–1.135x); median best-ours vs fastest comparison **1.062x** (range 0.88–2.092x)
- **MD5 hash-64, 64 input bytes (ns)** (`64:0`): median SIMD speedup **1.002x** (range 0.941–1.059x); median best-ours vs fastest comparison **0.962x** (range 0.765–1.071x)
- **MD5 hash-1k-off1, 1024 bytes at offset 1 (GiB/s)** (`1024:1`): median SIMD speedup **0.991x** (range 0.938–1.013x); median best-ours vs fastest comparison **1.009x** (range 0.487–1.068x)
- **MD5 hash-1m, 1 MiB input (GiB/s)** (`1048576:0`): median SIMD speedup **0.996x** (range 0.948–1.05x); median best-ours vs fastest comparison **0.893x** (range 0.561–1.099x)
- **MD5 batch-16x64 (16 messages x 64 B, ns per batch)** (`1024:16`): median SIMD speedup **1.227x** (range 0.454–1.665x); median best-ours vs fastest comparison **1.234x** (range 0.834–1.585x)
- **MD5 batch-64x64 (64 messages x 64 B, GiB/s)** (`4096:64`): median SIMD speedup **1.198x** (range 0.887–2.013x); median best-ours vs fastest comparison **1.273x** (range 0.803–1.686x)
- **MD5 batch-64x1k (64 messages x 1 KiB, GiB/s)** (`65536:64`): median SIMD speedup **1.225x** (range 0.94–2.061x); median best-ours vs fastest comparison **1.185x** (range 0.596–1.929x)
- **MD5 stream-1m, 16384-byte writes (GiB/s)** (`1048576:16384`): median SIMD speedup **1.008x** (range 0.991–1.121x); median best-ours vs fastest comparison **0.899x** (range 0.54–1.05x)

## MD5 hash-empty, 0 input bytes (ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 122.672 | 121.511 | **118.359** | 1.01x | 0.974x |
| linux / wasm | 255.339 | **249.663** | 270.217 | 1.023x | 1.082x |
| linux / wasm-gc | 197.763 | 196.009 | **189.504** | 1.009x | 0.967x |
| linux / js | **478.34** | 485.916 | 1000.523 | 0.984x | 2.092x |
| macos / native | 158.078* | 140.942* | **124.097** | 1.122x* | 0.88x* |
| macos / wasm | **307.071** | 320.267* | 380.755* | 0.959x* | 1.24x* |
| macos / wasm-gc | 270.457* | 308.321* | **239.293*** | 0.877x* | 0.885x* |
| macos / js | **452.587** | 467.689 | 481.023* | 0.968x | 1.063x* |
| windows / native | 225.794 | **221.939** | 225.62 | 1.017x | 1.017x |
| windows / wasm | 198.853 | **197.527** | 219.11 | 1.007x | 1.109x |
| windows / wasm-gc | 172.973 | **152.388** | 161.818 | 1.135x | 1.062x |
| windows / js | **354.871** | 359.647 | 399.668 | 0.987x | 1.126x |

## MD5 hash-64, 64 input bytes (ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 210.248 | 210.314 | **208.497** | 1x | 0.992x |
| linux / wasm | 398.509 | 401.585 | **382.202** | 0.992x | 0.959x |
| linux / wasm-gc | 356.084 | 356.471 | **334.352** | 0.999x | 0.939x |
| linux / js | 873.093 | **866.157** | 882.985 | 1.008x | 1.019x |
| macos / native | 266.422* | **262.818*** | 271.142* | 1.014x* | 1.032x* |
| macos / wasm | 491.642* | 467.862 | **451.809** | 1.051x* | 0.966x |
| macos / wasm-gc | 496.312* | 494.793* | **413.858*** | 1.003x* | 0.836x* |
| macos / js | 872.123 | 840.721 | **643.564** | 1.037x | 0.765x |
| windows / native | 323.08 | **322.979** | 325.1 | 1x | 1.007x |
| windows / wasm | **321.682** | 341.897 | 344.427 | 0.941x | 1.071x |
| windows / wasm-gc | 303.426 | 304.206 | **282.181** | 0.997x | 0.93x |
| windows / js | 624.177 | 589.574 | **520.785** | 1.059x | 0.883x |

## MD5 hash-1k-off1, 1024 bytes at offset 1 (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **0.555** | 0.552 | 0.544 | 0.994x | 1.02x |
| linux / wasm | **0.348** | 0.348 | 0.338 | 0.999x | 1.029x |
| linux / wasm-gc | 0.345 | 0.345 | **0.345** | 1x | 0.998x |
| linux / js | 0.15 | 0.15 | **0.308** | 1.002x | 0.487x |
| macos / native | **0.464*** | 0.435* | 0.452* | 0.938x* | 1.025x* |
| macos / wasm | **0.295** | 0.28* | 0.276* | 0.948x* | 1.068x* |
| macos / wasm-gc | 0.257 | 0.251 | **0.275** | 0.98x | 0.932x |
| macos / js | 0.122* | 0.119* | **0.242*** | 0.978x* | 0.504x* |
| windows / native | 0.49 | 0.489 | **0.502** | 1x | 0.976x |
| windows / wasm | **0.396** | 0.391 | 0.372 | 0.988x | 1.064x |
| windows / wasm-gc | **0.397** | 0.384 | 0.388 | 0.967x | 1.023x |
| windows / js | 0.226 | 0.229 | **0.291*** | 1.013x | 0.788x* |

## MD5 hash-1m, 1 MiB input (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.671 | 0.673 | **0.679** | 1.003x | 0.991x |
| linux / wasm | 0.419 | 0.415 | **0.462** | 0.991x | 0.907x |
| linux / wasm-gc | 0.366 | 0.366 | **0.414** | 1x | 0.885x |
| linux / js | 0.165 | 0.165 | **0.294** | 1x | 0.561x |
| macos / native | **0.464*** | 0.45* | 0.422* | 0.969x* | 1.099x* |
| macos / wasm | 0.311* | 0.327* | **0.339*** | 1.05x* | 0.964x* |
| macos / wasm-gc | 0.275 | 0.273 | **0.333** | 0.993x | 0.825x |
| macos / js | 0.127* | 0.125 | **0.205** | 0.984x* | 0.62x* |
| windows / native | 0.573 | **0.58** | 0.577 | 1.013x | 1.006x |
| windows / wasm | 0.478 | 0.453 | **0.53** | 0.948x | 0.902x |
| windows / wasm-gc | 0.422 | 0.424 | **0.488*** | 1.006x | 0.87x* |
| windows / js | 0.23 | 0.228 | **0.352** | 0.99x | 0.656x |

## MD5 batch-16x64 (16 messages x 64 B, ns per batch) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 3318.276 | **2212.783** | 3296.333 | 1.5x | 1.49x |
| linux / wasm | 6726.997 | **4039.726** | 6024.443 | 1.665x | 1.491x |
| linux / wasm-gc | 5792.016 | 5794.29 | **5244.413** | 1x | 0.905x |
| linux / js | 13502.783 | **13322.826** | 14603.311 | 1.014x | 1.096x |
| macos / native | 4462.919* | **2821.413*** | 4106.28* | 1.582x* | 1.455x* |
| macos / wasm | 8143.361* | **5616.703*** | 7132.791* | 1.45x* | 1.27x* |
| macos / wasm-gc | 7475.837 | 7634.851* | **6236.962** | 0.979x* | 0.834x |
| macos / js | **17513.425** | 38562.668* | 20219.859* | 0.454x* | 1.155x* |
| windows / native | 5012.018 | **3574.49** | 4499.35 | 1.402x | 1.259x |
| windows / wasm | 5473.21 | **3290.749** | 5215.039 | 1.663x | 1.585x |
| windows / wasm-gc | 5517.477 | 5245.227 | **4881.243** | 1.052x | 0.931x |
| windows / js | **10508.505*** | 10640.48* | 12707.847 | 0.988x* | 1.209x* |

## MD5 batch-64x64 (64 messages x 64 B, GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.289 | **0.449** | 0.291 | 1.556x | 1.544x |
| linux / wasm | 0.142 | **0.269** | 0.159 | 1.893x | 1.686x |
| linux / wasm-gc | 0.165 | 0.165 | **0.183** | 0.997x | 0.902x |
| linux / js | 0.071 | **0.072** | 0.063 | 1.009x | 1.146x |
| macos / native | 0.225* | **0.37** | 0.258 | 1.646x* | 1.431x |
| macos / wasm | 0.11* | **0.222** | 0.138 | 2.013x* | 1.605x |
| macos / wasm-gc | 0.128 | 0.124 | **0.159** | 0.968x | 0.803x |
| macos / js | 0.041* | 0.036* | **0.042*** | 0.887x* | 0.972x* |
| windows / native | 0.213 | **0.294** | 0.21 | 1.377x | 1.4x |
| windows / wasm | 0.169 | **0.311** | 0.188 | 1.835x | 1.655x |
| windows / wasm-gc | 0.179 | 0.183 | **0.208*** | 1.018x | 0.877x* |
| windows / js | **0.095*** | 0.094* | 0.091 | 0.987x* | 1.041x* |

## MD5 batch-64x1k (64 messages x 1 KiB, GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.62 | **1.19** | 0.622 | 1.919x | 1.914x |
| linux / wasm | 0.374 | **0.741** | 0.41 | 1.984x | 1.808x |
| linux / wasm-gc | 0.34 | 0.34 | **0.384** | 1x | 0.887x |
| linux / js | 0.152 | 0.152 | **0.255** | 1x | 0.596x |
| macos / native | 0.465* | **0.798** | 0.473 | 1.717x* | 1.685x |
| macos / wasm | 0.293* | **0.604** | 0.313* | 2.061x* | 1.929x* |
| macos / wasm-gc | 0.264 | 0.267 | **0.316** | 1.011x | 0.845x |
| macos / js | 0.083* | 0.078* | **0.129*** | 0.94x* | 0.642x* |
| windows / native | 0.54 | **0.777** | 0.528 | 1.438x | 1.473x |
| windows / wasm | 0.424 | **0.771** | 0.466 | 1.818x | 1.654x |
| windows / wasm-gc | 0.387 | 0.379 | **0.431** | 0.979x | 0.898x |
| windows / js | 0.215 | 0.21 | **0.295** | 0.974x | 0.731x |

## MD5 stream-1m, 16384-byte writes (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **0.675** | 0.674 | 0.673 | 1x | 1.002x |
| linux / wasm | 0.384 | 0.384 | **0.463** | 1x | 0.831x |
| linux / wasm-gc | 0.382 | 0.383 | **0.414** | 1.001x | 0.925x |
| linux / js | 0.165 | 0.165 | **0.294** | 1x | 0.562x |
| macos / native | 0.478* | 0.495* | **0.527** | 1.036x* | 0.939x* |
| macos / wasm | 0.324* | **0.344** | 0.328* | 1.062x* | 1.05x* |
| macos / wasm-gc | 0.277 | 0.31* | **0.361*** | 1.121x* | 0.86x* |
| macos / js | 0.089* | 0.09* | **0.167*** | 1.015x* | 0.54x* |
| windows / native | 0.612 | 0.611 | **0.629** | 0.998x | 0.973x |
| windows / wasm | 0.416* | 0.436 | **0.5** | 1.047x* | 0.872x |
| windows / wasm-gc | 0.42 | 0.437 | **0.464*** | 1.038x | 0.942x* |
| windows / js | 0.229 | 0.227 | **0.353** | 0.991x | 0.647x |

## Interpretation and bottleneck notes

**Headline: SIMD helps only `hash_many` (multi-buffer batch), where it beats both our scalar and `core` on native/`wasm`; single-stream is deliberately scalar everywhere.** **By-design flat cases:** `hash` and `Hasher` chain blocks serially with a pure input-word permutation (no recurrence schedule), so they run scalar `UInt32` rounds for both `simd` flags on all four backends. `SIMD/scalar` for `hash-*` is `1.00` native, `1.00` `wasm`, `1.00` `wasm-gc`, `0.99` `js` (all ~1.0 within noise), and `stream-*` likewise (`1.00`/`1.01`/`1.02`/`1.00`). `hash-*` `best-ours vs core` is parity on native (`1.00` median, range `0.97-1.02`) and slightly behind on `wasm` (`0.95`) and `wasm-gc` (`0.91`). **Where SIMD wins (`batch-*` `hash_many`):** 4 independent messages advance in `i32x4` lanes with lane-local rotates/adds/boolean ops (no SSSE3 byte shuffles; padded block words staged into a hoisted 256-byte `xbuf` and loaded via `v128_load`; finished lanes frozen via `v128_bitselect(new, prev, mask)` keeping previous state when inactive). `SIMD/scalar` medians on `batch-*` are `1.54` native (range `1.50-1.72`) and `1.88` on `wasm` (range `1.66-1.98`), lifting `best/ref` vs `core`'s `sum`-per-message adapter from `sc/ref` `0.98` (native) / `0.90` (`wasm`) to `best/ref` `1.45` (`1.43-1.69`) and `1.68` (`1.49-1.81`). Larger 1 KiB messages (`batch-64x1k`) gain most (`SIMD/scalar` `1.72` native / `1.98` `wasm`, `best/ref` `1.69`/`1.81`) because block staging amortizes over 16 rounds of blocks instead of 1 padded block per message. **Weak / non-SIMD cases:** (1) `hash_many` on `wasm-gc` and `js` falls back to scalar (`SIMD/scalar` ~1.00): on `wasm-gc` `batch-*` `best/ref` is `0.89` (`0.88-0.91`), i.e. ~10% slower than core's `sum` loop. (2) **`js` scalar MD5 trails `core` on multi-block and streaming workloads:** `hash-*` median `best/ref` on `js` is `0.64` (bulk `hash-1k`/`64k`/`1m` are `0.54`/`0.67`/`0.62`), and `stream-*` `best/ref` is `0.56` (`[linux, macos, windows]` medians all ~`0.56-0.66`). Both labels are scalar there, so this is pure scalar codegen comparison: `core` `crypto/md5` compiles to tighter V8 loops than our fully unrolled 64-step straight-line kernel with per-block tail buffer setup, whereas on tiny `hash-empty` ours wins slightly (`1.13`) due to allocation/setup differences. `batch-*` on `js` is mixed (`best/ref` median `1.00`, range `0.64-1.16`; `batch-64x1k` `0.64` lags while smaller batches win slightly). Median sample CV is low on native/`wasm` (`1.36%`/`1.16%`), higher on `js` (`2.74%`, `34/108` cases CV >= 5%); small-batch `js` differences around 1.0 are noisy.

## Runners

- linux · AMD EPYC 9V74 80-Core Processor (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · AMD EPYC 9V45 96-Core Processor                 (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
