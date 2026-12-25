# SHA3-256 and batch hashing benchmarks (XKCP Keccak-f[1600] SIMD port)

**Local measurements — not a CI snapshot.** Host OS `windows` (13th Gen Intel(R) Core(TM) i7-13650HX, AMD64), Node v26.13.1, forward order, backends measured locally only. The full published snapshot uses one GitHub Actions run across three systems and four backends.

Ports **FIPS 202 SHA3-256** (rate 136 bytes, capacity 512 bits, domain byte `0x06`, 24 rounds of `Keccak-f[1600]`) after XKCP (`KeccakP-1600-times2/SIMD128` dual-instance permutation and `KeccakP-1600` `ref-64bits` scalar permutation, CC0 files). Public `hash` returns 32-byte SHA3-256 digests, `hash_many` hashes an `Array[BytesView]` of independent messages using paired dual-lane `times2` `V128` permutations on the shared full-block phase on `native`/`wasm` when `simd=true` (scalar remainder and scalar fallback on `simd=false` or `wasm-gc`/`js`), and `Hasher` is a streaming sponge with non-consuming `digest()`. Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`), and `core` (bundled `moonbitlang/core/crypto/sha3`: `sum256` one-shot, `Sha3::new256()`/`update`/`finish` streaming where core `finish` uses `finish_copy` so non-consuming, and a `sum256` loop into a fresh `Array[Bytes]` for `batch-*`). `batch-*` compares fresh output arrays and fresh per-message digest allocations symmetrically inside timing (`<size>` total input bytes, `<param>` message count `N`, fixed message length `size / N` per batch case); `<param>` is view byte offset for `hash-*` and chunk byte size for `stream-*`. Hash and stream expected values are verified outside timing against offline Python `hashlib.sha3_256` digests.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input view byte length for hash-* cases, total byte count across all messages in the batch (equal to message_count times per-message byte length) for batch-* cases, and total byte count across pre-sliced write chunks for stream-* cases. `param` means: input view byte offset in backing Bytes (0 or 1) for hash-* cases; number of messages N in the batch (16, 64, or 256, each of byte length size / N) for batch-* cases; pre-sliced write chunk byte size (4096 or 16384) for stream-* cases.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **SHA3-256 hash-empty, 0 input bytes (offset 0, ns)** (`0:0`): median SIMD speedup **1.006x** (range 0.951–1.039x); median best-ours vs fastest comparison **1.077x** (range 1.038–4.204x)
- **SHA3-256 hash-64, 64 input bytes (offset 0, ns)** (`64:0`): median SIMD speedup **0.318x** (range 0.273–0.99x); median best-ours vs fastest comparison **4.12x** (range 1.018–4.75x)
- **SHA3-256 hash-64k, 65536 input bytes (offset 0)** (`65536:0`): median SIMD speedup **0.991x** (range 0.962–1.138x); median best-ours vs fastest comparison **0.992x** (range 0.971–1.142x)
- **SHA3-256 hash-1m, 1048576 input bytes (offset 0)** (`1048576:0`): median SIMD speedup **0.977x** (range 0.964–0.992x); median best-ours vs fastest comparison **1.019x** (range 0.987–1.026x)
- **SHA3-256 batch hash_many of 16 messages x 32 bytes = 512 total bytes (ns/batch)** (`512:16`): median SIMD speedup **0.978x** (range 0.958–1.023x); median best-ours vs fastest comparison **1.056x** (range 0.971–1.106x)
- **SHA3-256 batch hash_many of 64 messages x 64 bytes = 4096 total bytes** (`4096:64`): median SIMD speedup **1.031x** (range 0.922–1.07x); median best-ours vs fastest comparison **1.112x** (range 0.985–1.309x)
- **SHA3-256 batch hash_many of 64 messages x 1024 bytes = 65536 total bytes** (`65536:64`): median SIMD speedup **1.104x** (range 0.971–1.256x); median best-ours vs fastest comparison **1.038x** (range 1.019–1.27x)
- **SHA3-256 streaming on 1048576 bytes in 16384-byte writes** (`1048576:16384`): median SIMD speedup **1.016x** (range 0.987–1.155x); median best-ours vs fastest comparison **1.042x** (range 0.989–1.106x)

## SHA3-256 hash-empty, 0 input bytes (offset 0, ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 384.167 | **380.595** | 412.367* | 1.009x | 1.083x* |
| windows / wasm | **349.341** | 367.322* | 374.224 | 0.951x* | 1.071x |
| windows / wasm-gc | 304.863 | **293.299** | 304.298 | 1.039x | 1.038x |
| windows / js | 33192.869* | **33137.081** | 139295.056 | 1.002x* | 4.204x |

## SHA3-256 hash-64, 64 input bytes (offset 0, ns) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **379.417** | 1205.709* | 1802.103 | 0.315x* | 4.75x |
| windows / wasm | **417.74*** | 1296.889* | 1520.528 | 0.322x* | 3.64x* |
| windows / wasm-gc | **327.193** | 1200.36* | 1504.903 | 0.273x* | 4.599x |
| windows / js | **143076.5*** | 144508.145 | 145704.133* | 0.99x* | 1.018x* |

## SHA3-256 hash-64k, 65536 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.102 | 0.098* | **0.103** | 0.962x* | 0.984x |
| windows / wasm | 0.11* | **0.125*** | 0.109 | 1.138x* | 1.142x* |
| windows / wasm-gc | **0.095** | 0.093 | 0.095* | 0.973x | 1x* |
| windows / js | 0.001* | 0.001* | **0.001** | 1.009x* | 0.971x* |

## SHA3-256 hash-1m, 1048576 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.101 | 0.1 | **0.103** | 0.992x | 0.987x |
| windows / wasm | **0.109*** | 0.106 | 0.108 | 0.967x* | 1.014x* |
| windows / wasm-gc | **0.094** | 0.092 | 0.091 | 0.987x | 1.026x |
| windows / js | **0.001** | 0.001 | 0.001 | 0.964x | 1.024x |

## SHA3-256 batch hash_many of 16 messages x 32 bytes = 512 total bytes (ns/batch) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **23158.488*** | 23837.514 | 25464.743* | 0.972x* | 1.1x* |
| windows / wasm | 22111.774 | 23069.863 | **21471.486*** | 0.958x | 0.971x* |
| windows / wasm-gc | 21140.219 | **20663.6** | 22855.521 | 1.023x | 1.106x |
| windows / js | **2111989.383** | 2144867.323 | 2139566.073 | 0.985x | 1.013x |

## SHA3-256 batch hash_many of 64 messages x 64 bytes = 4096 total bytes (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.043* | **0.046*** | 0.035 | 1.067x* | 1.309x* |
| windows / wasm | **0.046*** | 0.043* | 0.042 | 0.922x* | 1.107x* |
| windows / wasm-gc | 0.041* | **0.044** | 0.039* | 1.07x* | 1.117x* |
| windows / js | 0 | 0 | **0*** | 0.995x | 0.985x* |

## SHA3-256 batch hash_many of 64 messages x 1024 bytes = 65536 total bytes (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.092 | **0.116** | 0.091 | 1.256x | 1.27x |
| windows / wasm | **0.105*** | 0.102* | 0.101* | 0.971x* | 1.032x* |
| windows / wasm-gc | 0.087 | **0.102*** | 0.1* | 1.176x* | 1.019x* |
| windows / js | 0.001 | **0.001** | 0.001 | 1.032x | 1.044x |

## SHA3-256 streaming on 1048576 bytes in 16384-byte writes (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.102* | **0.118*** | 0.106* | 1.155x* | 1.106x* |
| windows / wasm | **0.104** | 0.103 | 0.101 | 0.987x | 1.024x |
| windows / wasm-gc | 0.091 | **0.094** | 0.088* | 1.026x | 1.059x* |
| windows / js | 0.001 | 0.001 | **0.001** | 1.006x | 0.989x |

## Interpretation and bottleneck notes

Initial qualitative notes (measured CI ratios and verified root causes are recorded after the CI snapshot run): sponge absorb in a single stream is serial (`hash` and `stream-*` permute chained states), whereas `hash_many` pairs two independent messages so `times2` dual permutations can update two states per `V128` instruction on the shared full-block phase. Batch cases with equal fixed message lengths maximize shared lockstep permutations, while short messages (`batch-small`, `hash-empty`) pay packing and setup costs and `batch` comparisons also reflect core's per-message `sum256` loop adapter allocation behavior. On `wasm-gc`/`js` `simd=true` runs scalar path for `hash_many` by dispatch policy (measured ratios and causes filled from CI snapshot).

## Runners

- windows · 13th Gen Intel(R) Core(TM) i7-13650HX (AMD64) · Node v26.13.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
