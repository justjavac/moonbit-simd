# UTF-8 and UTF-16LE byte transcoding benchmarks (simdutf v9.6.0 port)

**Local measurements — not a CI snapshot.** Host OS `windows` (13th Gen Intel(R) Core(TM) i7-13650HX, AMD64), Node v26.13.1, forward order, backends measured locally only. The full published snapshot uses one GitHub Actions run across three systems and four backends.

All three labels receive the same prepared `BytesView` with zero adapter input conversion inside timing. Ours `u8-to-u16`/`u16-to-u8` converts directly from `Bytes` to fresh `Bytes` without a `String` intermediate. Because core has no direct byte-to-byte transcoding functions, `core` composes `utf8.decode` (`ignore_bom=false`) + `utf16.encode` (`bom=false`, Little) or `utf16.decode` (`ignore_bom=false`, Little) + `utf8.encode` (`bom=false`), allocating an intermediate `String` (and output `Bytes`) inside timing. `core` `validate-16le` decodes and catches (allocating a `String` on valid inputs because core has no non-allocating public validator) while ours validates with zero allocation. `core` `u16-utf8-len` performs the full decode + encode allocations and takes `.length()` while ours computes exact length without allocating UTF-8 output — the large length-only ratios reflect this API difference as well as SIMD and are explicitly not pure encoding throughput comparisons. `validate-16le-bad-tail-64k` is invalid input where every label returns `false` (error detection path).

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input `BytesView` byte length `view.length()` read per timed call (UTF-8 bytes for `u8-to-u16`, UTF-16LE bytes for `u16-to-u8`, `validate-16le`, and `u16-utf8-len`); for `u16-utf8-len` throughput is not used (`ns` tables) because length-only sizing is compared. `param` means: view byte offset `view.start_offset()` in backing `Bytes` (`0` or `1`); all adapters on a case receive the same content and offset.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **utf8_to_utf16le ASCII 4 KiB (GiB/s)** (`4096:0`): median SIMD speedup **1.263x** (range 1.005–2.723x); median best-ours vs fastest comparison **5.089x** (range 0.596–9.751x)
- **utf8_to_utf16le 2-byte Latin 4 KiB (GiB/s)** (`4096:1`): median SIMD speedup **2.217x** (range 0.883–3.795x); median best-ours vs fastest comparison **3.228x** (range 0.222–6.143x)
- **utf8_to_utf16le 3-byte CJK 4 KiB (GiB/s)** (`4096:0`): median SIMD speedup **1.081x** (range 0.861–1.237x); median best-ours vs fastest comparison **1.167x** (range 0.199–2.039x)
- **utf8_to_utf16le 1 MiB ASCII (GiB/s, alloc-bound)** (`1048576:0`): median SIMD speedup **1.05x** (range 0.947–2.217x); median best-ours vs fastest comparison **2.929x** (range 0.413–6.508x)
- **utf16le_to_utf8 3-byte CJK (GiB/s)** (`12288:0`): median SIMD speedup **1.282x** (range 0.79–1.884x); median best-ours vs fastest comparison **2.125x** (range 0.988–2.526x)
- **utf16le_to_utf8 emoji surrogate pairs (ns, weak native SIMD case)** (`8192:0`): median SIMD speedup **1.062x** (range 1.002–1.136x); median best-ours vs fastest comparison **2.643x** (range 1.598–3.764x)
- **utf16le_to_utf8 1 MiB ASCII (GiB/s)** (`1048576:0`): median SIMD speedup **2.829x** (range 0.998–5.148x); median best-ours vs fastest comparison **6.646x** (range 1.426–12.061x)
- **is_valid_utf16le ASCII 8 KiB (ns; core allocates String)** (`8192:0`): median SIMD speedup **1.667x** (range 1.038–2.689x); median best-ours vs fastest comparison **1.674x** (range 1.172–2.003x)
- **is_valid_utf16le invalid-tail 64 KiB (GiB/s, all return false)** (`65536:0`): median SIMD speedup **1.334x** (range 1.042–1.852x); median best-ours vs fastest comparison **5.507x** (range 0.613–45.524x)
- **utf8_length_from_utf16le mixed 64 KiB (ns; ours length-only, core full transcode)** (`65536:1`): median SIMD speedup **1.877x** (range 1.062–3.866x); median best-ours vs fastest comparison **7.113x** (range 3.135–38.317x)

## utf8_to_utf16le ASCII 4 KiB (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 3.015 | **4.567** | 0.468 | 1.515x | 9.751x |
| windows / wasm | 2.142 | **5.832** | 0.674* | 2.723x | 8.657x* |
| windows / wasm-gc | 0.728 | **0.732** | 0.481 | 1.005x | 1.522x |
| windows / js | 0.193 | 0.196 | **0.328*** | 1.012x | 0.596x* |

## utf8_to_utf16le 2-byte Latin 4 KiB (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.774 | **2.937** | 0.602 | 3.795x | 4.881x |
| windows / wasm | 0.634 | **2.187** | 0.356 | 3.448x | 6.143x |
| windows / wasm-gc | **0.48** | 0.473* | 0.305* | 0.986x* | 1.575x* |
| windows / js | 0.131* | 0.115* | **0.589** | 0.883x* | 0.222x* |

## utf8_to_utf16le 3-byte CJK 4 KiB (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 0.768 | **0.878** | 0.708 | 1.142x | 1.241x |
| windows / wasm | 0.571 | **0.706** | 0.346 | 1.237x | 2.039x |
| windows / wasm-gc | 0.406* | **0.414*** | 0.379* | 1.02x* | 1.093x* |
| windows / js | 0.155 | 0.133* | **0.776*** | 0.861x* | 0.199x* |

## utf8_to_utf16le 1 MiB ASCII (GiB/s, alloc-bound) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 1.24 | **1.37** | 0.329 | 1.105x | 4.157x |
| windows / wasm | 1.997* | **4.429*** | 0.681 | 2.217x* | 6.508x* |
| windows / wasm-gc | **0.544*** | 0.516* | 0.32* | 0.947x* | 1.701x* |
| windows / js | 0.142* | 0.142* | **0.344*** | 0.996x* | 0.413x* |

## utf16le_to_utf8 3-byte CJK (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 1.154 | **2.174** | 0.865 | 1.884x | 2.514x |
| windows / wasm | 0.796* | **1.212*** | 0.699* | 1.524x* | 1.735x* |
| windows / wasm-gc | 0.411* | 0.428* | **0.433*** | 1.04x* | 0.988x* |
| windows / js | **0.26** | 0.206* | 0.103* | 0.79x* | 2.526x* |

## utf16le_to_utf8 emoji surrogate pairs (ns, weak native SIMD case) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 6404.326 | **6077.703** | 21648.678* | 1.054x | 3.562x* |
| windows / wasm | 8256.95 | **8236.362** | 13158.173* | 1.002x | 1.598x* |
| windows / wasm-gc | 15528.223* | **14512.007*** | 25022.108* | 1.07x* | 1.724x* |
| windows / js | 25267.196* | **22247.07*** | 83735.255* | 1.136x* | 3.764x* |

## utf16le_to_utf8 1 MiB ASCII (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 2.152 | **11.08** | 0.919 | 5.148x | 12.061x |
| windows / wasm | 1.914 | **8.82*** | 1.542 | 4.609x* | 5.72x* |
| windows / wasm-gc | **0.798*** | 0.797* | 0.56 | 0.998x* | 1.426x* |
| windows / js | 0.355* | **0.372*** | 0.049* | 1.049x* | 7.571x* |

## is_valid_utf16le ASCII 8 KiB (ns; core allocates String) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 1046.15* | **388.977** | 455.774 | 2.689x* | 1.172x |
| windows / wasm | 1264.939 | **598.447*** | 976.838 | 2.114x* | 1.632x* |
| windows / wasm-gc | 3074.443* | **2961.641*** | 5931.189 | 1.038x* | 2.003x* |
| windows / js | 39078.917* | **32027.323*** | 54934.624* | 1.22x* | 1.715x* |

## is_valid_utf16le invalid-tail 64 KiB (GiB/s, all return false) (GiB/s)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 7.638 | **14.143** | 0.311 | 1.852x | 45.524x |
| windows / wasm | 6.111 | **9.186** | 1.699 | 1.503x | 5.407x |
| windows / wasm-gc | 2.658* | **2.771** | 0.494* | 1.042x* | 5.606x* |
| windows / js | 0.15* | 0.174* | **0.284*** | 1.164x* | 0.613x* |

## utf8_length_from_utf16le mixed 64 KiB (ns; ours length-only, core full transcode) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 27191.969 | **7032.974*** | 269479.941 | 3.866x* | 38.317x* |
| windows / wasm | 27535.344* | **10335.425** | 82749.762 | 2.664x* | 8.006x |
| windows / wasm-gc | 34811.432* | **32785.289*** | 203892.712* | 1.062x* | 6.219x* |
| windows / js | 207386.063* | **190331.977** | 596759.96* | 1.09x* | 3.135x* |

## Interpretation and bottleneck notes

**Where vector kernels win:** `u16-to-u8` ASCII (`packuswb` narrowing after bitmask ASCII check, avoiding byte shuffles) and `validate`/`u16-utf8-len` on surrogate/mixed text — ours uses non-allocating 16-bit surrogate bitmask pairing checks, whereas core materializes a `String` or runs full decode+encode for those adapters. **Where SIMD gains are small or inverted:** `u16-to-u8-emoji-8k` on native can run slower than `own-scalar` (`simd=true` runs a vector validation/length pre-pass over the whole buffer and then a conversion pass whose surrogate blocks still use scalar pair spans, whereas our scalar single-pass path validates while emitting each surrogate pair's 4 UTF-8 bytes in one 32-bit store — paying two passes without vectorizing pair encoding costs more than it saves). Bulk ASCII `u8-to-u16-ascii-1m` produces 2 MiB of UTF-16LE output: fresh multi-MB output allocation/zeroing and store traffic dominate end-to-end time, shrinking `simd/scalar` ratios relative to L2-resident sizes. On native without SSSE3 (`swizzle` scalarizes), 3-byte CJK and 4-byte emoji gathering into UTF-16 lanes uses branchless SWAR helpers shared with scalar paths rather than vector byte gather, so CJK/emoji gains over `own-scalar` are modest compared with ASCII and 2-byte Latin vector blocks. On `validate-16le-ascii-8k`, our scalar path does SWAR pairing checks per 8 bytes while core's `utf16.decode` uses vector surrogate checks and reinterpretation; our vector validator is the path that competes there.

## Runners

- windows · 13th Gen Intel(R) Core(TM) i7-13650HX (AMD64) · Node v26.13.1

```text
moon 0.1.20261221 (d34308b 2026-12-21)
moonc v1.0.0-rc3+af7ca5108-nightly (2026-12-20)
moonrun 0.1.20261221 (d34308b 2026-12-21)
```
