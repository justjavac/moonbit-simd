# LZ4 block compression and decompression benchmarks (LZ4 v1.10.0 port)

**Local measurements — not a CI snapshot.** Host OS `windows` (13th Gen Intel(R) Core(TM) i7-13650HX, AMD64), Node v26.13.1, forward order, backends measured locally only. The full published snapshot uses one GitHub Actions run across three systems and four backends.

Ports the **LZ4 block format** (not the frame format: no magic number, content-size header, block checksums, or dictionary). Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`, which runs vector kernels on `native` and `wasm` and falls back to scalar on `wasm-gc`/`js`), and `gaato` (`gaato/lz4@0.1.1` `compress_block`/`decompress_block` with `acceleration=1`, default no dictionary). All three labels receive identical borrowed `BytesView` slices (view offsets `0` or `1`); no timed `to_owned()` input conversion is needed. Compress cases return fresh `Bytes`; decompress cases pass `max_output=size, expected_size=size` to our decoder and `max_output=size` to `gaato`, with the compressed stream prepared once outside timing by our scalar compressor (cross-verified for byte/round-trip equality with `gaato` outside timing in `verify()`). Throughput in GiB/s is uncompressed payload bytes per second (uncompressed bytes read for `c-*`, uncompressed bytes produced for `d-*`).

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: uncompressed input view byte length (for both c-* compress and d-* decompress cases, so throughput GiB/s always uses uncompressed bytes read on c-* and uncompressed bytes produced on d-*). `param` means: input view byte offset in backing Bytes for c-* compress cases (0 or 1); compressed view byte offset in backing Bytes for d-* decompress cases (0, or 1 for d-zero-64k and d-offset-1).

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **LZ4 block compress ascii-4k, 4096 uncompressed input bytes** (`4096:0`): median SIMD speedup **1.113x** (range 1.02–1.169x); median best-ours vs fastest comparison **1.264x** (range 1.049–1.518x)
- **LZ4 block compress text-64k, 65536 uncompressed input bytes** (`65536:0`): median SIMD speedup **0.97x** (range 0.917–1.06x); median best-ours vs fastest comparison **1.003x** (range 0.904–1.443x)
- **LZ4 block compress zero-64k, 65536 uncompressed input bytes** (`65536:0`): median SIMD speedup **1.192x** (range 0.98–1.505x); median best-ours vs fastest comparison **1.584x** (range 1.12–2.238x)
- **LZ4 block compress random-64k, 65536 uncompressed input bytes** (`65536:0`): median SIMD speedup **1.197x** (range 0.99–1.678x); median best-ours vs fastest comparison **1.09x** (range 0.518–2.122x)
- **LZ4 block compress repeat-1m, 1048576 uncompressed input bytes** (`1048576:0`): median SIMD speedup **1.059x** (range 1.008–1.494x); median best-ours vs fastest comparison **2.04x** (range 1.348–2.537x)
- **LZ4 block compress short-32, 32 uncompressed input bytes** (`32:0`): median SIMD speedup **0.974x** (range 0.941–1.069x); median best-ours vs fastest comparison **7.403x** (range 1.78–15.525x)
- **LZ4 block decompress ascii-4k, 4096 uncompressed output bytes** (`4096:0`): median SIMD speedup **1.298x** (range 0.99–2.402x); median best-ours vs fastest comparison **2.553x** (range 1.469–3.385x)
- **LZ4 block decompress text-64k, 65536 uncompressed output bytes** (`65536:0`): median SIMD speedup **0.998x** (range 0.955–1.108x); median best-ours vs fastest comparison **0.86x** (range 0.604–1.473x)
- **LZ4 block decompress random-64k, 65536 uncompressed output bytes** (`65536:0`): median SIMD speedup **1.799x** (range 1.004–3.244x); median best-ours vs fastest comparison **2.504x** (range 2.361–3.939x)
- **LZ4 block decompress repeat-1m, 1048576 uncompressed output bytes** (`1048576:0`): median SIMD speedup **1.002x** (range 0.916–1.019x); median best-ours vs fastest comparison **2.25x** (range 1.996–4.281x)
- **LZ4 block decompress offset-1, 32768 uncompressed output bytes** (`32768:1`): median SIMD speedup **0.991x** (range 0.986–1.189x); median best-ours vs fastest comparison **0.839x** (range 0.724–1.553x)
- **LZ4 block decompress short-32, 32 uncompressed output bytes** (`32:0`): median SIMD speedup **1.009x** (range 0.916–1.049x); median best-ours vs fastest comparison **16.878x** (range 9.346–22.111x)

## LZ4 block compress ascii-4k, 4096 uncompressed input bytes (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 3.647 | **4.132** | 3.56 | 1.133x | 1.161x |
| windows / wasm | 3.174 | **3.709** | 2.712 | 1.169x | 1.368x |
| windows / wasm-gc | 0.961 | **0.98** | 0.935 | 1.02x | 1.049x |
| windows / js | 0.3 | **0.328** | 0.216 | 1.094x | 1.518x |

## LZ4 block compress text-64k, 65536 uncompressed input bytes (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.445 | 0.424* | **0.493** | 0.952x* | 0.904x |
| windows / wasm | 0.541 | 0.496 | **0.549** | 0.917x | 0.985x |
| windows / wasm-gc | **0.352** | 0.348 | 0.345 | 0.989x | 1.02x |
| windows / js | 0.212 | **0.224*** | 0.155 | 1.06x* | 1.443x* |

## LZ4 block compress zero-64k, 65536 uncompressed input bytes (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 8.771 | **12.153** | 8.323 | 1.386x | 1.46x |
| windows / wasm | 8.12 | **12.218** | 7.153 | 1.505x | 1.708x |
| windows / wasm-gc | **1.494** | 1.464 | 1.334 | 0.98x | 1.12x |
| windows / js | **0.801** | 0.799 | 0.358 | 0.998x | 2.238x |

## LZ4 block compress random-64k, 65536 uncompressed input bytes (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 3.981 | **5.561** | 5.455 | 1.397x | 1.019x |
| windows / wasm | 2.644 | **4.435** | 3.82 | 1.678x | 1.161x |
| windows / wasm-gc | 1.049 | 1.038 | **2.024** | 0.99x | 0.518x |
| windows / js | **0.372** | 0.372 | 0.175 | 0.998x | 2.122x |

## LZ4 block compress repeat-1m, 1048576 uncompressed input bytes (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 2.868 | **3.175** | 1.546 | 1.107x | 2.054x |
| windows / wasm | 8.116 | **12.124** | 5.987 | 1.494x | 2.025x |
| windows / wasm-gc | 1.17 | **1.179** | 0.874 | 1.008x | 1.348x |
| windows / js | 0.91 | **0.921** | 0.363 | 1.012x | 2.537x |

## LZ4 block compress short-32, 32 uncompressed input bytes (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **0.076** | 0.074 | 0.043 | 0.977x | 1.78x |
| windows / wasm | 0.131 | **0.14** | 0.071 | 1.069x | 1.986x |
| windows / wasm-gc | **0.181** | 0.175 | 0.012 | 0.972x | 15.525x |
| windows / js | **0.063** | 0.06* | 0.005* | 0.941x* | 12.819x* |

## LZ4 block decompress ascii-4k, 4096 uncompressed output bytes (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 8.642 | **13.53** | 4.051* | 1.566x | 3.34x* |
| windows / wasm | 5.048 | **12.127** | 3.582 | 2.402x | 3.385x |
| windows / wasm-gc | **1.662** | 1.644 | 1.131 | 0.99x | 1.469x |
| windows / js | 0.952 | **0.982** | 0.556 | 1.031x | 1.766x |

## LZ4 block decompress text-64k, 65536 uncompressed output bytes (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.528 | 0.504 | **0.874** | 0.955x | 0.604x |
| windows / wasm | 0.404 | 0.447 | **0.565** | 1.108x | 0.791x |
| windows / wasm-gc | **0.455** | 0.452 | 0.309 | 0.994x | 1.473x |
| windows / js | 0.147 | 0.148 | **0.159** | 1.002x | 0.929x |

## LZ4 block decompress random-64k, 65536 uncompressed output bytes (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 8.508 | **21.944** | 5.571 | 2.579x | 3.939x |
| windows / wasm | 4.9 | **15.894** | 6.312 | 3.244x | 2.518x |
| windows / wasm-gc | 1.56 | **1.567** | 0.629 | 1.004x | 2.489x |
| windows / js | 0.85* | **0.867*** | 0.367* | 1.02x* | 2.361x* |

## LZ4 block decompress repeat-1m, 1048576 uncompressed output bytes (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | **2.496** | 2.286 | 1.113 | 0.916x | 2.242x |
| windows / wasm | 5.234 | **5.335** | 2.673 | 1.019x | 1.996x |
| windows / wasm-gc | **1.258** | 1.253 | 0.557 | 0.996x | 2.258x |
| windows / js | 1.055 | **1.063** | 0.248 | 1.008x | 4.281x |

## LZ4 block decompress offset-1, 32768 uncompressed output bytes (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.625 | 0.622 | **0.863** | 0.995x | 0.724x |
| windows / wasm | 0.416 | 0.495 | **0.562** | 1.189x | 0.881x |
| windows / wasm-gc | **0.503** | 0.496 | 0.324 | 0.987x | 1.553x |
| windows / js | 0.15 | 0.148 | **0.188** | 0.986x | 0.797x |

## LZ4 block decompress short-32, 32 uncompressed output bytes (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.391 | **0.391** | 0.042 | 1.001x | 9.346x |
| windows / wasm | **0.561*** | 0.513 | 0.044 | 0.916x* | 12.881x* |
| windows / wasm-gc | 0.798 | **0.838*** | 0.04 | 1.049x* | 20.875x* |
| windows / js | 0.4 | **0.407*** | 0.018* | 1.017x* | 22.111x* |

## Interpretation and bottleneck notes

Initial qualitative notes (measured CI ratios and root causes are recorded after the CI snapshot run): match-finder hash probes are scalar integer lookups and dominate compress time on high-entropy inputs (`c-random-64k`, `c-short-32`), where SIMD literal/match copy has little work to do and probe/table overhead dominates all labels. Gains for `own-simd` over `own-scalar` are expected mainly on compressible data with long matches (`c-zero-64k`, `c-repeat-1m`, `c-text-64k`) from 16-byte match-extension counting and wide literal/match copies. On `wasm-gc`/`js` `simd=true` uses scalar code so `SIMD/scalar` ratios stay near 1x (small deviations are measurement noise or inlining differences). `gaato` is pure scalar MoonBit; comparisons against it measure algorithm/match-finder and memory-allocation differences as much as SIMD.

## Runners

- windows · 13th Gen Intel(R) Core(TM) i7-13650HX (AMD64) · Node v26.13.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
