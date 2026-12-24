# Unsigned LEB128 varint benchmarks (varint-simd 0.4.1 port)

**Local measurements — not a CI snapshot.** Host OS `windows` (13th Gen Intel(R) Core(TM) i7-13650HX, AMD64), Node v26.13.1, forward order, backends measured locally only. The full published snapshot uses one GitHub Actions run across three systems and four backends.

Ports unsigned 64-bit LEB128 (`varint-simd` 0.4.1 minus its BMI2 `pdep`/`pext` feature path, which this repository does not assume). Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`, vector continuation-byte scans on `native`/`wasm` where profitable with scalar fallback on `wasm-gc`/`js`), and `moonvar` (`moonbitstack/moonvar/leb128@0.4.0`). All cases measure nanoseconds per public call and keep results with `bench.keep`. `enc-one` allocates a fresh `Bytes` per call (`encode_u64` vs `moonvar.encode`); `dec-one` reads a 7-byte canonical value at `at = param` from a larger `BytesView` and returns `(UInt64, Int)`; `enc-seq` compares our two-pass exact-size single-`Bytes` `encode_u64s` against a fresh `Buffer()` plus `@mv.write` loop and `to_bytes()` (all allocating fresh output inside timing); `dec-seq` compares `decode_u64s(stream, N)` against a fresh `Array[UInt64]` plus `N` calls to `@mv.decode` with advancing `at`. All benchmark inputs are canonical encodings and verified equal across all three labels in `verify()` outside timing.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: canonical LEB128 byte length L of the value for enc-one (1, 2, 3, 5, 8, 10); backing BytesView byte length V for dec-one (10, 16, 32); number of u64 values N for enc-seq and dec-seq (128, 4096, 65536). `param` means: value variant seed (0 or 1, selecting 1/4 or 3/4 of the canonical length range) for enc-one; decode at byte offset (0 or 1) inside the view for dec-one; value distribution code (0 = tiny 0..255, 1 = mixed 1..10-byte u64, 2 = 32-bit range u32 values) for enc-seq and dec-seq.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **enc-one (size=1, param=0, ns/call)** (`1:0`): median SIMD speedup **0.958x** (range 0.811–1.058x); median best-ours vs fastest comparison **2.514x** (range 1.86–2.777x)
- **enc-one (size=5, param=0, ns/call)** (`5:0`): median SIMD speedup **0.998x** (range 0.965–1.038x); median best-ours vs fastest comparison **2.602x** (range 1.031–2.842x)
- **enc-one (size=10, param=0, ns/call)** (`10:0`): median SIMD speedup **0.991x** (range 0.953–1.053x); median best-ours vs fastest comparison **3.365x** (range 0.987–4.009x)
- **dec-one (size=16, param=0, ns/call)** (`16:0`): median SIMD speedup **1.007x** (range 0.944–1.089x); median best-ours vs fastest comparison **1.05x** (range 1–1.168x)
- **enc-seq (size=4096, param=0, ns/call)** (`4096:0`): median SIMD speedup **1.11x** (range 1.01–3.678x); median best-ours vs fastest comparison **1.567x** (range 0.683–4.93x)
- **enc-seq (size=4096, param=1, ns/call)** (`4096:1`): median SIMD speedup **0.973x** (range 0.752–1.109x); median best-ours vs fastest comparison **1.95x** (range 0.824–2.087x)
- **enc-seq (size=4096, param=2, ns/call)** (`4096:2`): median SIMD speedup **1.213x** (range 0.991–1.642x); median best-ours vs fastest comparison **2.338x** (range 0.806–3.651x)
- **dec-seq (size=4096, param=0, ns/call)** (`4096:0`): median SIMD speedup **1.013x** (range 0.864–1.11x); median best-ours vs fastest comparison **6.255x** (range 1.016–30.829x)
- **dec-seq (size=4096, param=1, ns/call)** (`4096:1`): median SIMD speedup **0.988x** (range 0.981–1.075x); median best-ours vs fastest comparison **3.286x** (range 1.026–12.877x)
- **dec-seq (size=4096, param=2, ns/call)** (`4096:2`): median SIMD speedup **0.971x** (range 0.921–0.995x); median best-ours vs fastest comparison **2.936x** (range 1.056–11.67x)
- **dec-seq (size=65536, param=1, ns/call)** (`65536:1`): median SIMD speedup **1.006x** (range 0.949–1.017x); median best-ours vs fastest comparison **2.666x** (range 0.931–10.511x)

## enc-one (size=1, param=0, ns/call) (ns)

| OS / backend | own-scalar | own-simd | moonvar | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **56.8** | 60.173 | 157.723 | 0.944x | 2.777x |
| windows / wasm | **37.656*** | 38.716 | 104.006 | 0.973x* | 2.762x* |
| windows / wasm-gc | 10.099 | **9.542** | 21.615 | 1.058x | 2.265x |
| windows / js | **41.626*** | 51.324* | 77.414* | 0.811x* | 1.86x* |

## enc-one (size=5, param=0, ns/call) (ns)

| OS / backend | own-scalar | own-simd | moonvar | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **59.692** | 60.835 | 169.65 | 0.981x | 2.842x |
| windows / wasm | 41.139 | **40.512** | 112.873 | 1.015x | 2.786x |
| windows / wasm-gc | **11.427*** | 11.837 | 27.621 | 0.965x* | 2.417x* |
| windows / js | 188.563 | **181.701** | 187.363 | 1.038x | 1.031x |

## enc-one (size=10, param=0, ns/call) (ns)

| OS / backend | own-scalar | own-simd | moonvar | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 60.551 | **59.801** | 205.462 | 1.013x | 3.436x |
| windows / wasm | **42.501** | 44.617 | 170.378 | 0.953x | 4.009x |
| windows / wasm-gc | 15.168 | **14.41** | 47.465* | 1.053x | 3.294x* |
| windows / js | 387.755 | 399.626 | **382.627** | 0.97x | 0.987x |

## dec-one (size=16, param=0, ns/call) (ns)

| OS / backend | own-scalar | own-simd | moonvar | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 67.116* | **63.905** | 64.971 | 1.05x* | 1.017x |
| windows / wasm | **35.612** | 36.939 | 41.591 | 0.964x | 1.168x |
| windows / wasm-gc | 14.776 | **13.569** | 14.692 | 1.089x | 1.083x |
| windows / js | **90.095** | 95.447* | 90.125* | 0.944x* | 1x* |

## enc-seq (size=4096, param=0, ns/call) (ns)

| OS / backend | own-scalar | own-simd | moonvar | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 17467.156 | **4749.427** | 23414.188 | 3.678x | 4.93x |
| windows / wasm | 8894.316 | **7702.448** | 14436.81 | 1.155x | 1.874x |
| windows / wasm-gc | 11420.664 | **10724.028** | 13510.683 | 1.065x | 1.26x |
| windows / js | 256373.132 | 253727.119 | **173385.353** | 1.01x | 0.683x |

## enc-seq (size=4096, param=1, ns/call) (ns)

| OS / backend | own-scalar | own-simd | moonvar | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 18353.196 | **16550.307** | 32572.494 | 1.109x | 1.968x |
| windows / wasm | **18152.785** | 24147.368 | 35084.423 | 0.752x | 1.933x |
| windows / wasm-gc | **16785.524** | 17774.054 | 35026.856 | 0.944x | 2.087x |
| windows / js | 683556.889 | 682255.214 | **561983.771** | 1.002x | 0.824x |

## enc-seq (size=4096, param=2, ns/call) (ns)

| OS / backend | own-scalar | own-simd | moonvar | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 16235.818 | **9888.234** | 36100.947 | 1.642x | 3.651x |
| windows / wasm | 19643.932 | **13963.397** | 39629.63 | 1.407x | 2.838x |
| windows / wasm-gc | **18317.665** | 18486.658 | 33681.859 | 0.991x | 1.839x |
| windows / js | 751349.165 | 736521.059 | **593565.073** | 1.02x | 0.806x |

## dec-seq (size=4096, param=0, ns/call) (ns)

| OS / backend | own-scalar | own-simd | moonvar | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 6258.566 | **5639.434** | 173859.773 | 1.11x | 30.829x |
| windows / wasm | **9068.335** | 10489.81 | 89425.226 | 0.864x | 9.861x |
| windows / wasm-gc | 9248.76 | **9028.08** | 23920.972 | 1.024x | 2.65x |
| windows / js | 82675.745 | **82598.724** | 83950.293 | 1.001x | 1.016x |

## dec-seq (size=4096, param=1, ns/call) (ns)

| OS / backend | own-scalar | own-simd | moonvar | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 14474.784 | **13470.066** | 173451.755 | 1.075x | 12.877x |
| windows / wasm | **18718.318** | 19089.264 | 89097.558 | 0.981x | 4.76x |
| windows / wasm-gc | **18434.626** | 18609.236 | 33402.307 | 0.991x | 1.812x |
| windows / js | **254417.037** | 258251.972 | 261072.508 | 0.985x | 1.026x |

## dec-seq (size=4096, param=2, ns/call) (ns)

| OS / backend | own-scalar | own-simd | moonvar | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **14934.78** | 16218.647 | 174295.126 | 0.921x | 11.67x |
| windows / wasm | **21147.607** | 21806.994 | 89790.042 | 0.97x | 4.246x |
| windows / wasm-gc | **20949.343** | 21056.824 | 34062.688 | 0.995x | 1.626x |
| windows / js | **283462.706** | 291752.563 | 299253.372 | 0.972x | 1.056x |

## dec-seq (size=65536, param=1, ns/call) (ns)

| OS / backend | own-scalar | own-simd | moonvar | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 272146.886 | **267677.824** | 2813584.542 | 1.017x | 10.511x |
| windows / wasm | **357606.681** | 376725.327 | 1389716.521 | 0.949x | 3.886x |
| windows / wasm-gc | 463707.161 | **463509.038** | 669874.447 | 1x | 1.445x |
| windows / js | 7081368.346* | 6994598.036* | **6510734.375*** | 1.012x* | 0.931x* |

## Interpretation and bottleneck notes

Initial qualitative notes (measured CI ratios and root causes are recorded after the CI snapshot run): LEB128 values are variable-length and sequentially dependent (each next value starts at the previous value's end), so SIMD cannot decode independent lanes without first finding terminator byte positions. Vector continuation-bit masks (`i8x16_bitmask` / movemask) help bulk scanning and locating record boundaries, while single-varint `decode_u64`/`encode_u64` on short values (1-2 bytes) is dominated by branch/length checks, offset bounds checks, and result-tuple handling rather than arithmetic. For `enc-seq` our two-pass exact-size single allocation avoids `Buffer` growth and final `to_bytes()` copy, which can beat `moonvar` even in scalar code; that is an allocation-layout advantage rather than pure SIMD arithmetic. On `wasm-gc`/`js` `simd=true` uses scalar code.

## Runners

- windows · 13th Gen Intel(R) Core(TM) i7-13650HX (AMD64) · Node v26.13.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
