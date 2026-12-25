# SHA-512 hashing benchmarks (RustCrypto sha2 0.11.3 port)

**Local measurements — not a CI snapshot.** Host OS `windows` (13th Gen Intel(R) Core(TM) i7-13650HX, AMD64), Node v26.13.1, forward order, backends measured locally only. The full published snapshot uses one GitHub Actions run across three systems and four backends.

Ports **SHA-512 only** (FIPS 180-4: 128-byte blocks, 80 rounds, 112-byte padding threshold, 128-bit big-endian bit length; no SHA-384/512-t and no SHA-NI hardware path) after RustCrypto `sha2` 0.11.3 `sha512/wasm32_simd128.rs` two-lane `i64x2` schedule layout on `V128` plus scalar `UInt64` rounds on extracted schedule lanes on `native` and `wasm` when `simd=true`, and straight-line scalar `UInt64` rounds when `simd=false` or on `wasm-gc`/`js`. Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`), and `mooncrypt` (`moonbitstack/mooncrypt/hash/sha2@0.5.2` with explicit `kind=Sha512` on every call because default is `Sha256`). One-shot `hash-*` passes identical borrowed `BytesView` slices (offsets `0` or `1`) and allocates fresh 64-byte digests inside timing (`hash-empty` and `hash-128` in ns, others in `GiB/s`). `stream-*` pre-slices chunks outside timing and inside each timed callback constructs a fresh hasher for all three labels, writes all chunks, and calls non-consuming `digest()`/`finish()`, kept via `bench.keep`. All benchmark cases verify against offline Python `hashlib.sha512` digests in `verify()` outside timing.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input view byte length for one-shot hash-* cases and total byte count across all pre-sliced write chunks for stream-* cases. `param` means: input view byte offset in backing Bytes (0 or 1) for hash-* cases; pre-sliced write chunk byte size (1024, 4096, 16384, or 128) for stream-* cases.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **SHA-512 hash-empty, 0 input bytes (offset 0, ns)** (`0:0`): median SIMD speedup **1.046x** (range 0.962–1.312x); median best-ours vs fastest comparison **1.709x** (range 0.95–5.319x)
- **SHA-512 hash-128, 128 input bytes (one block, offset 0, ns)** (`128:0`): median SIMD speedup **0.932x** (range 0.684–1.396x); median best-ours vs fastest comparison **2.076x** (range 0.397–3.911x)
- **SHA-512 hash-64k, 65536 input bytes (offset 0)** (`65536:0`): median SIMD speedup **1.011x** (range 1.002–1.476x); median best-ours vs fastest comparison **2.068x** (range 0.345–3.732x)
- **SHA-512 hash-1m, 1048576 input bytes (offset 0)** (`1048576:0`): median SIMD speedup **1.009x** (range 0.98–1.573x); median best-ours vs fastest comparison **2.238x** (range 0.22–3.399x)
- **SHA-512 streaming on 1048576 bytes in 16384-byte writes** (`1048576:16384`): median SIMD speedup **1.022x** (range 0.851–1.469x); median best-ours vs fastest comparison **2.119x** (range 0.431–3.419x)
- **SHA-512 streaming on 65536 bytes in 128-byte writes** (`65536:128`): median SIMD speedup **1.05x** (range 0.864–1.466x); median best-ours vs fastest comparison **1.958x** (range 0.408–3.324x)

## SHA-512 hash-empty, 0 input bytes (offset 0, ns) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **378.266** | 393.245 | 909.933 | 0.962x | 2.406x |
| windows / wasm | 765.654 | **583.472** | 3103.528* | 1.312x | 5.319x* |
| windows / wasm-gc | 574.706 | 585.654 | **545.848** | 0.981x | 0.95x |
| windows / js | 73342.281* | **66069.514*** | 66895.512* | 1.11x* | 1.013x* |

## SHA-512 hash-128, 128 input bytes (one block, offset 0, ns) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **1861.161*** | 2722.653 | 7278.765 | 0.684x* | 3.911x* |
| windows / wasm | 5175.06 | **3705.863*** | 10704.782 | 1.396x* | 2.889x* |
| windows / wasm-gc | 3871.205* | **3807.942** | 4813.408* | 1.017x* | 1.264x* |
| windows / js | 595106.797 | 701991.523* | **236383.812** | 0.848x* | 0.397x |

## SHA-512 hash-64k, 65536 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.137 | **0.138** | 0.05 | 1.011x | 2.792x |
| windows / wasm | 0.059 | **0.087** | 0.023 | 1.476x | 3.732x |
| windows / wasm-gc | 0.07 | **0.071** | 0.053 | 1.01x | 1.345x |
| windows / js | 0 | 0* | **0.001** | 1.002x* | 0.345x* |

## SHA-512 hash-1m, 1048576 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.135* | **0.139** | 0.047* | 1.029x* | 2.985x* |
| windows / wasm | 0.057* | **0.09** | 0.026 | 1.573x* | 3.399x |
| windows / wasm-gc | **0.077*** | 0.075* | 0.052* | 0.98x* | 1.491x* |
| windows / js | 0 | 0 | **0.002*** | 0.988x | 0.22x* |

## SHA-512 streaming on 1048576 bytes in 16384-byte writes (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.132 | **0.138** | 0.048 | 1.045x | 2.902x |
| windows / wasm | 0.067* | **0.098*** | 0.029* | 1.469x* | 3.419x* |
| windows / wasm-gc | **0.072** | 0.072 | 0.054 | 0.999x | 1.337x |
| windows / js | 0.001* | 0 | **0.001** | 0.851x* | 0.431x* |

## SHA-512 streaming on 65536 bytes in 128-byte writes (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.103 | **0.122*** | 0.047* | 1.189x* | 2.568x* |
| windows / wasm | 0.053 | **0.077** | 0.023* | 1.466x | 3.324x* |
| windows / wasm-gc | **0.068** | 0.062* | 0.051* | 0.911x* | 1.348x* |
| windows / js | 0* | 0* | **0.001** | 0.864x* | 0.408x* |

## Interpretation and bottleneck notes

Initial qualitative notes (measured CI ratios and verified root causes are recorded after the CI snapshot run): the `i64x2` schedule precomputes `W+K` pairs two rounds per vector while 80 rounds execute serially on extracted scalar `UInt64` values (SHA-512 rounds chain serially and lack SHA-NI hardware). Rotates in portable `V128` require shift/shift/or and native SSE2 lane permutes avoid SSSE3 byte shuffles. Expect backend-dependent SIMD vs scalar behavior (compare `native` vs `wasm`) and small-input setup/finalization costs (`hash-empty`, `hash-128` reported in ns). `js` `UInt64` scalar rounds use BigInt arithmetic. Measured CI ratios and causes are filled from the snapshot.

## Runners

- windows · 13th Gen Intel(R) Core(TM) i7-13650HX (AMD64) · Node v26.13.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
