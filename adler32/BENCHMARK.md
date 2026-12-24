# Adler-32 checksum benchmarks (zlib-ng Adler-32 port)

**Local measurements — not a CI snapshot.** Host OS `windows` (13th Gen Intel(R) Core(TM) i7-13650HX, AMD64), Node v26.13.1, forward order, backends measured locally only. The full published snapshot uses one GitHub Actions run across three systems and four backends.

Ports Adler-32 (`MOD_ADLER = 65521`, zlib `NMAX = 5552` deferred modulo convention) following `zlib-ng` SIMD lane accumulation structure. Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`, `V128` widening/prefix-weight sums on `native` and `wasm`, scalar on `wasm-gc`/`js`), and `mooncrypt` (`moonbitstack/mooncrypt/sum/adler32@0.5.2`). One-shot `check-*` cases time `adler32(view)` returning a `UInt32` with `initial = 1` on the same borrowed `BytesView` (offsets 0 or 1); `stream-*` cases time a fresh `Adler32::new()` per callback, `update` over pre-sliced chunks, and non-consuming `value()`. All labels return scalars kept with `bench.keep` and are verified equal to Python `zlib.adler32` vectors and `mooncrypt` outside timing.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input view byte length for one-shot check-* cases and total byte count across all pre-sliced update chunks for stream-* cases. `param` means: input view byte offset in backing Bytes (0 or 1) for check-* cases; pre-sliced update chunk byte size (1024, 4096, or 16384) for stream-* cases.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **Adler-32 one-shot check-small, 64 input bytes (offset 0)** (`64:0`): median SIMD speedup **1.044x** (range 0.887–1.335x); median best-ours vs fastest comparison **2.084x** (range 0.381–2.363x)
- **Adler-32 one-shot check-mid, 4096 input bytes (offset 0)** (`4096:0`): median SIMD speedup **2.056x** (range 0.99–4.387x); median best-ours vs fastest comparison **5.278x** (range 0.518–9.495x)
- **Adler-32 one-shot check-bulk, 1048576 input bytes (offset 0)** (`1048576:0`): median SIMD speedup **2.141x** (range 0.986–4.631x); median best-ours vs fastest comparison **5.595x** (range 0.541–9.964x)
- **Adler-32 one-shot check-bulk, 1048576 input bytes (offset 1)** (`1048576:1`): median SIMD speedup **2.126x** (range 0.992–4.725x); median best-ours vs fastest comparison **5.627x** (range 0.549–10.029x)
- **Adler-32 streaming stream-64k 65536 bytes in 4096-byte updates** (`65536:4096`): median SIMD speedup **2.132x** (range 1.009–4.601x); median best-ours vs fastest comparison **5.512x** (range 0.483–9.64x)
- **Adler-32 streaming stream-1m 1048576 bytes in 4096-byte updates** (`1048576:4096`): median SIMD speedup **2.097x** (range 0.989–4.61x); median best-ours vs fastest comparison **5.487x** (range 0.457–9.639x)

## Adler-32 one-shot check-small, 64 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 1.354 | **1.486** | 0.629 | 1.098x | 2.363x |
| windows / wasm | 1.162 | **1.552*** | 0.69* | 1.335x* | 2.248x* |
| windows / wasm-gc | **2.057** | 1.825 | 1.071 | 0.887x | 1.921x |
| windows / js | 0.396 | 0.392 | **1.037** | 0.991x | 0.381x |

## Adler-32 one-shot check-mid, 4096 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 4.296 | **13.349** | 1.619 | 3.108x | 8.243x |
| windows / wasm | 2.683 | **11.768** | 1.239 | 4.387x | 9.495x |
| windows / wasm-gc | 2.828 | **2.842** | 1.228 | 1.005x | 2.314x |
| windows / js | 0.7 | 0.693 | **1.352** | 0.99x | 0.518x |

## Adler-32 one-shot check-bulk, 1048576 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 4.47 | **14.613** | 1.639 | 3.269x | 8.916x |
| windows / wasm | 2.748 | **12.728** | 1.277 | 4.631x | 9.964x |
| windows / wasm-gc | **2.84** | 2.802 | 1.249 | 0.986x | 2.274x |
| windows / js | 0.708 | 0.717 | **1.326** | 1.013x | 0.541x |

## Adler-32 one-shot check-bulk, 1048576 input bytes (offset 1) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 4.514 | **14.691** | 1.64 | 3.255x | 8.961x |
| windows / wasm | 2.737 | **12.931** | 1.289 | 4.725x | 10.029x |
| windows / wasm-gc | **2.839** | 2.832 | 1.238 | 0.998x | 2.293x |
| windows / js | 0.733 | 0.727 | **1.335** | 0.992x | 0.549x |

## Adler-32 streaming stream-64k 65536 bytes in 4096-byte updates (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 4.42 | **14.194** | 1.622 | 3.212x | 8.751x |
| windows / wasm | 2.697 | **12.407** | 1.287 | 4.601x | 9.64x |
| windows / wasm-gc | 2.678 | **2.818** | 1.24 | 1.052x | 2.273x |
| windows / js | 0.65 | 0.655 | **1.356** | 1.009x | 0.483x |

## Adler-32 streaming stream-1m 1048576 bytes in 4096-byte updates (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 4.421 | **14.101** | 1.623 | 3.19x | 8.687x |
| windows / wasm | 2.698 | **12.438** | 1.29 | 4.61x | 9.639x |
| windows / wasm-gc | 2.796 | **2.808** | 1.228 | 1.004x | 2.287x |
| windows / js | 0.61* | 0.603* | **1.336** | 0.989x* | 0.457x* |

## Interpretation and bottleneck notes

Initial qualitative notes (measured CI ratios and root causes are recorded after the CI snapshot run): Adler-32 is a chain of `s1 += byte; s2 += s1` accumulations modulo 65521. SIMD must decompose `s2` into a weighted prefix sum over a batch (NMAX-bounded so accumulators cannot overflow) and recombine `s2 += n*s1_old`, which trades serial byte dependency for vector widening/multiplication/horizontal reductions. On `native` SSE2 without SSSE3/SSE4.1 dot-product (`pmaddwd`) shuffles are avoided, so horizontal weighted sums cost more vector instructions than on architectures with hardware dot-product; scalar unrolled MoonBit loops are already very fast per byte. Small buffers (`check-small` 64/1024 B) pay setup/modulo reduction overhead relative to short scalar loops, while large 64 KiB/1 MiB buffers amortize batch setup. On `wasm-gc`/`js` `simd=true` uses scalar code.

## Runners

- windows · 13th Gen Intel(R) Core(TM) i7-13650HX (AMD64) · Node v26.13.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
