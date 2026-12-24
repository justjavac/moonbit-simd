# BLAKE2b hashing benchmarks (blake2b_simd 1.0.5 port)

**Local measurements — not a CI snapshot.** Host OS `windows` (13th Gen Intel(R) Core(TM) i7-13650HX, AMD64), Node v26.13.1, forward order, backends measured locally only. The full published snapshot uses one GitHub Actions run across three systems and four backends.

Ports sequential BLAKE2b (`fanout=1, max_depth=1`, unkeyed and keyed, output lengths 1..64) following `blake2b_simd` 1.0.5 parameter-block and buffering rules. Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`, `V128` two-lane `i64x2` G-function rounds on `native` and `wasm`, scalar fallback on `wasm-gc`/`js`), and `mooncrypt` (`moonbitstack/mooncrypt/hash/blake2@0.5.2` with default `Blake2b` kind). One-shot `hash-*` cases pass the identical borrowed `BytesView` directly to all three labels and allocate the returned digest `Bytes` inside timing. `stream-*` cases pre-slice equal chunks outside timing, then inside each timed callback construct a fresh hasher, `write` every chunk, and read a non-consuming final digest (`digest()` for ours, `finish()` for `mooncrypt`) and `bench.keep` it. Every case cross-checks all three digests outside timing in `verify()` and against Python `hashlib.blake2b` vectors in module tests.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input view byte length for one-shot hash-* cases and total byte count across all pre-sliced chunks for stream-* cases. `param` means: input view byte offset in backing Bytes (0 or 1) for hash-* cases; pre-sliced write chunk byte size (1024, 4096, 16384, or 128) for stream-* cases.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **BLAKE2b hash-short, 64 input bytes (offset 0, len=64, key=0B)** (`64:0`): median SIMD speedup **0.888x** (range 0.558–1.297x); median best-ours vs fastest comparison **4.192x** (range 0.219–10.632x)
- **BLAKE2b hash-chunk, 1024 input bytes (offset 0, len=64, key=0B)** (`1024:0`): median SIMD speedup **0.805x** (range 0.455–0.984x); median best-ours vs fastest comparison **4.665x** (range 0.171–13.515x)
- **BLAKE2b hash-mid, 4096 input bytes (offset 0, len=64, key=0B)** (`4096:0`): median SIMD speedup **0.781x** (range 0.432–0.988x); median best-ours vs fastest comparison **4.727x** (range 0.159–14.304x)
- **BLAKE2b hash-bulk, 1048576 input bytes (offset 0, len=64, key=0B)** (`1048576:0`): median SIMD speedup **0.784x** (range 0.423–1.006x); median best-ours vs fastest comparison **4.708x** (range 0.159–14.951x)
- **BLAKE2b hash-bulk, 1048576 input bytes (offset 1, len=64, key=0B)** (`1048576:1`): median SIMD speedup **0.78x** (range 0.424–1.009x); median best-ours vs fastest comparison **4.777x** (range 0.156–14.624x)
- **BLAKE2b hash-keyed, 4096 input bytes (offset 0, len=32, key=32B)** (`4096:0`): median SIMD speedup **0.789x** (range 0.448–1.008x); median best-ours vs fastest comparison **4.607x** (range 0.161–14.342x)
- **BLAKE2b hash-len32, 4096 input bytes (offset 0, len=32, key=0B)** (`4096:0`): median SIMD speedup **0.791x** (range 0.437–1.001x); median best-ours vs fastest comparison **4.645x** (range 0.162–14.393x)
- **streaming BLAKE2b stream-64k 65536 bytes in 4096-byte writes (GiB/s)** (`65536:4096`): median SIMD speedup **0.779x** (range 0.438–1.003x); median best-ours vs fastest comparison **4.745x** (range 0.16–14.894x)
- **streaming BLAKE2b stream-1m 1048576 bytes in 4096-byte writes (GiB/s)** (`1048576:4096`): median SIMD speedup **0.782x** (range 0.429–0.996x); median best-ours vs fastest comparison **4.77x** (range 0.16–15.092x)

## BLAKE2b hash-short, 64 input bytes (offset 0, len=64, key=0B) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **0.2** | 0.162 | 0.04 | 0.81x | 5.031x |
| windows / wasm | **0.221** | 0.123 | 0.021 | 0.558x | 10.632x |
| windows / wasm-gc | **0.288** | 0.278 | 0.086 | 0.967x | 3.354x |
| windows / js | 0.001* | 0.001 | **0.003** | 1.297x* | 0.219x |

## BLAKE2b hash-chunk, 1024 input bytes (offset 0, len=64, key=0B) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **0.858** | 0.537 | 0.142 | 0.627x | 6.018x |
| windows / wasm | **0.851** | 0.388 | 0.063 | 0.455x | 13.515x |
| windows / wasm-gc | **0.741** | 0.728 | 0.224 | 0.983x | 3.312x |
| windows / js | 0.001 | 0.001 | **0.008** | 0.984x | 0.171x |

## BLAKE2b hash-mid, 4096 input bytes (offset 0, len=64, key=0B) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **0.985** | 0.566 | 0.156 | 0.575x | 6.308x |
| windows / wasm | **0.983** | 0.424 | 0.069 | 0.432x | 14.304x |
| windows / wasm-gc | **0.756** | 0.747 | 0.24 | 0.988x | 3.146x |
| windows / js | 0.001 | 0.001 | **0.008** | 0.987x | 0.159x |

## BLAKE2b hash-bulk, 1048576 input bytes (offset 0, len=64, key=0B) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **1.007** | 0.567 | 0.163 | 0.563x | 6.188x |
| windows / wasm | **1.045** | 0.442 | 0.07 | 0.423x | 14.951x |
| windows / wasm-gc | 0.783 | **0.788** | 0.244 | 1.006x | 3.228x |
| windows / js | 0.001 | 0.001 | **0.008** | 1.005x | 0.159x |

## BLAKE2b hash-bulk, 1048576 input bytes (offset 1, len=64, key=0B) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **1.043** | 0.59 | 0.164 | 0.566x | 6.365x |
| windows / wasm | **1.033** | 0.438 | 0.071 | 0.424x | 14.624x |
| windows / wasm-gc | **0.785** | 0.781 | 0.246 | 0.995x | 3.19x |
| windows / js | 0.001 | 0.001 | **0.008** | 1.009x | 0.156x |

## BLAKE2b hash-keyed, 4096 input bytes (offset 0, len=32, key=32B) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **0.942** | 0.553 | 0.156 | 0.587x | 6.042x |
| windows / wasm | **0.939** | 0.42 | 0.065 | 0.448x | 14.342x |
| windows / wasm-gc | 0.739 | **0.744** | 0.235 | 1.008x | 3.173x |
| windows / js | 0.001 | 0.001 | **0.008** | 0.991x | 0.161x |

## BLAKE2b hash-len32, 4096 input bytes (offset 0, len=32, key=0B) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **0.976** | 0.57 | 0.16 | 0.584x | 6.118x |
| windows / wasm | **0.987** | 0.431 | 0.069 | 0.437x | 14.393x |
| windows / wasm-gc | 0.757 | **0.757** | 0.239 | 1.001x | 3.173x |
| windows / js | 0.001 | 0.001 | **0.008** | 0.998x | 0.162x |

## streaming BLAKE2b stream-64k 65536 bytes in 4096-byte writes (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **1.03** | 0.588 | 0.163 | 0.571x | 6.305x |
| windows / wasm | **1.024** | 0.449 | 0.069 | 0.438x | 14.894x |
| windows / wasm-gc | **0.781** | 0.772 | 0.245 | 0.988x | 3.184x |
| windows / js | 0.001 | 0.001 | **0.008** | 1.003x | 0.16x |

## streaming BLAKE2b stream-1m 1048576 bytes in 4096-byte writes (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **1.038** | 0.59 | 0.167 | 0.568x | 6.228x |
| windows / wasm | **1.047** | 0.449 | 0.069 | 0.429x | 15.092x |
| windows / wasm-gc | **0.789** | 0.785 | 0.238 | 0.995x | 3.312x |
| windows / js | 0.001 | 0.001 | **0.008** | 0.996x | 0.16x |

## Interpretation and bottleneck notes

Initial qualitative notes (measured CI ratios and root causes are recorded after the CI snapshot run): BLAKE2b is built on 64-bit modular additions and 64-bit rotations on `i64x2` lanes. SIMD processes the column/diagonal steps in parallel 2-lane groups, reducing per-round instruction count relative to scalar `UInt64` code on `native` and `wasm`, while lane-permute steps between diagonal steps cost extra instructions (on native SSE2 without SSSE3, byte shuffles are avoided in favor of shift/or and lane moves). Short messages (`hash-short` 64 B, `hash-keyed` key setup + 1 block) pay fixed parameter-block/key-block setup and finalization costs, limiting speedup; keyed hashing also hashes the padded 128-byte key block before message blocks. On `wasm-gc`/`js` both `simd` settings run scalar code.

## Runners

- windows · 13th Gen Intel(R) Core(TM) i7-13650HX (AMD64) · Node v26.13.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
