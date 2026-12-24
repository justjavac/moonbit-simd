# SHA-256 hashing benchmarks (RustCrypto sha2 0.11.3 port)

**Local measurements — not a CI snapshot.** Host OS `windows` (13th Gen Intel(R) Core(TM) i7-13650HX, AMD64), Node v26.13.1, forward order, backends measured locally only. The full published snapshot uses one GitHub Actions run across three systems and four backends.

Ports SHA-256 only (no SHA-224/512 and no hardware SHA-NI instruction path in either MoonBit implementation) following RustCrypto `sha2` 0.11.3 software portable-SIMD schedule layout on `native` and `wasm` and scalar `soft` rounds when `simd=false` or on `wasm-gc`/`js`. Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`), and `mooncrypt` (`moonbitstack/mooncrypt/hash/sha2@0.5.2` default `Sha256`). One-shot `hash-*` cases pass identical borrowed `BytesView` slices directly and allocate fresh 32-byte digests inside timing (`hash-empty` is reported in ns per call since byte throughput for 0 bytes is undefined). `stream-*` cases pre-slice chunks outside timing and construct a fresh hasher inside each timed callback followed by `write` of all chunks and non-consuming `digest()`/`finish()`, kept with `bench.keep`.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input view byte length for one-shot hash-* cases and total byte count across all pre-sliced chunks for stream-* cases (0 for hash-empty, reported in ns). `param` means: input view byte offset in backing Bytes (0 or 1) for hash-* cases; pre-sliced write chunk byte size (1024, 4096, 16384, or 128) for stream-* cases.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **SHA-256 hash-empty, 0 input bytes (offset 0)** (`0:0`): median SIMD speedup **1.011x** (range 0.8–1.253x); median best-ours vs fastest comparison **2.001x** (range 0.925–2.212x)
- **SHA-256 hash-short, 64 input bytes (offset 0)** (`64:0`): median SIMD speedup **1.003x** (range 0.768–1.214x); median best-ours vs fastest comparison **1.815x** (range 0.881–2.087x)
- **SHA-256 hash-mid, 4096 input bytes (offset 0)** (`4096:0`): median SIMD speedup **0.988x** (range 0.715–1.504x); median best-ours vs fastest comparison **1.946x** (range 0.84–2.415x)
- **SHA-256 hash-bulk, 1048576 input bytes (offset 0)** (`1048576:0`): median SIMD speedup **0.99x** (range 0.736–1.547x); median best-ours vs fastest comparison **1.982x** (range 0.818–2.473x)
- **SHA-256 hash-bulk, 1048576 input bytes (offset 1)** (`1048576:1`): median SIMD speedup **0.998x** (range 0.735–1.576x); median best-ours vs fastest comparison **2.002x** (range 0.831–2.505x)
- **streaming SHA-256 stream-64k 65536 bytes in 4096-byte writes** (`65536:4096`): median SIMD speedup **1.017x** (range 0.745–1.526x); median best-ours vs fastest comparison **1.953x** (range 0.819–2.478x)
- **streaming SHA-256 stream-1m 1048576 bytes in 4096-byte writes** (`1048576:4096`): median SIMD speedup **0.985x** (range 0.727–1.551x); median best-ours vs fastest comparison **1.996x** (range 0.84–2.425x)

## SHA-256 hash-empty, 0 input bytes (offset 0) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **359.979** | 449.941 | 796.215 | 0.8x | 2.212x |
| windows / wasm | 660.965 | **527.592** | 994.874 | 1.253x | 1.886x |
| windows / wasm-gc | 449.451 | 443.963 | **410.677** | 1.012x | 0.925x |
| windows / js | 711.886 | **705.562** | 1493.455 | 1.009x | 2.117x |

## SHA-256 hash-short, 64 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **0.099** | 0.076 | 0.051 | 0.768x | 1.927x |
| windows / wasm | 0.051 | **0.061** | 0.036 | 1.214x | 1.703x |
| windows / wasm-gc | 0.073 | 0.072 | **0.083** | 0.987x | 0.881x |
| windows / js | 0.057 | **0.058** | 0.028 | 1.019x | 2.087x |

## SHA-256 hash-mid, 4096 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **0.301** | 0.215 | 0.158 | 0.715x | 1.901x |
| windows / wasm | 0.12 | **0.181** | 0.091 | 1.504x | 1.99x |
| windows / wasm-gc | 0.158 | 0.156 | **0.188** | 0.983x | 0.84x |
| windows / js | **0.247** | 0.245 | 0.102 | 0.994x | 2.415x |

## SHA-256 hash-bulk, 1048576 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **0.309** | 0.228 | 0.164 | 0.736x | 1.885x |
| windows / wasm | 0.123 | **0.19** | 0.092 | 1.547x | 2.08x |
| windows / wasm-gc | 0.157 | 0.158 | **0.193** | 1.004x | 0.818x |
| windows / js | **0.265** | 0.259 | 0.107 | 0.976x | 2.473x |

## SHA-256 hash-bulk, 1048576 input bytes (offset 1) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **0.311** | 0.228 | 0.165 | 0.735x | 1.888x |
| windows / wasm | 0.123 | **0.193** | 0.091 | 1.576x | 2.117x |
| windows / wasm-gc | 0.158 | 0.155 | **0.191** | 0.982x | 0.831x |
| windows / js | 0.263 | **0.267** | 0.106 | 1.013x | 2.505x |

## streaming SHA-256 stream-64k 65536 bytes in 4096-byte writes (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **0.302** | 0.225 | 0.163 | 0.745x | 1.852x |
| windows / wasm | 0.124 | **0.189** | 0.092 | 1.526x | 2.055x |
| windows / wasm-gc | 0.159 | 0.16 | **0.195** | 1.008x | 0.819x |
| windows / js | 0.259 | **0.266** | 0.107 | 1.026x | 2.478x |

## streaming SHA-256 stream-1m 1048576 bytes in 4096-byte writes (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **0.308** | 0.224 | 0.159 | 0.727x | 1.941x |
| windows / wasm | 0.123 | **0.191** | 0.093 | 1.551x | 2.05x |
| windows / wasm-gc | 0.162 | 0.159 | **0.193** | 0.98x | 0.84x |
| windows / js | **0.261** | 0.258 | 0.108 | 0.989x | 2.425x |

## Interpretation and bottleneck notes

Initial qualitative notes (measured CI ratios and root causes are recorded after the CI snapshot run): the 4-way `i32x4` schedule layout computes four message-schedule lanes per vector step, amortizing shifts and rotations on `native` and `wasm`, but 64 rounds of sequential Ch/Maj dependency chains and native big-endian byte-swap / diagonal lane permutes limit peak SIMD scaling (native SSE2 lacks SSSE3 `pshufb`, so byte shuffles/swizzles must not be used there). Small inputs (`hash-empty`, `hash-short`) are dominated by hasher setup, padding block count (1 vs 2 blocks), and digest allocation rather than steady-state rounds. `mooncrypt` is a tuned pure-MoonBit scalar SHA-256, so beating it requires the vector kernel to overcome view/schedule bookkeeping. On `wasm-gc`/`js` `simd=true` falls back to scalar code.

## Runners

- windows · 13th Gen Intel(R) Core(TM) i7-13650HX (AMD64) · Node v26.13.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
