# Snappy raw block compression and decompression benchmarks (Google snappy 1.2.2 port)

Attempt 1 of [CI run 51722215242](https://github.com/justjavac/moonbit-simd/actions/runs/51722215242) measured [1e3deb5](https://github.com/justjavac/moonbit-simd/commit/1e3deb5cf2f1bd126645176ae8787510bf4b91ae). Three systems, four backends, and 36 cases per backend (**432 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

Ports the **Snappy raw block format** (varint uncompressed length preamble plus literal/copy elements, not the Snappy framing format with stream identifier and CRC32C frame checksums) after Google `snappy` v1.2.2 format rules, with portable `V128` literal/match copy and match-extension counting on `native` and `wasm` when `simd=true` and scalar kernels when `simd=false` or on `wasm-gc`/`js`. Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`), and `gaato` (`gaato/snappy@0.1.1` `compress_raw`/`decompress_raw` on raw format). All labels receive the identical borrowed `BytesView` slice with view offset `<param>` (`0` or `1`) and no timed input `to_owned` conversion. Compress returns fresh `Bytes` inside timing; decompress passes `max_output=size, expected_size=size` to ours and `max_output=size` (output limit cap in `gaato`) to `gaato`, decoding one shared compressed stream prepared outside timing by our scalar compressor and cross-verified with `gaato` outside timing in `verify()`. Timed outputs are kept via a dedicated `@bench` keep sink. Throughput in GiB/s is uncompressed payload bytes per second (uncompressed bytes read for `c-*`, produced for `d-*`). Snapshot provenance: all three OS records in this report come from one complete single-library workflow_dispatch run 51722215242 (run_id 51722215242 shown above), run_attempt 1, source_commit 1e3deb5cf2f1bd126645176ae8787510bf4b91ae, with Measure (linux/macos/windows) and Generate module reports all success. The five batch-6 modules were measured in separate per-module CI runs to stay within runner queue limits, so run_id differs across the five modules while each module's own snapshot is internally one run, one attempt, one commit.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: uncompressed payload byte length view.length() (for both c-* compress input view length and d-* decompress original uncompressed byte count; GiB/s throughput uses uncompressed bytes on every case). `param` means: input view byte offset in backing Bytes for c-* compress cases (0 or 1); compressed view byte offset in backing Bytes for d-* decompress cases (1 for d-zero-64k, 0 otherwise).

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **Snappy raw compress ascii-4k, 4096 input bytes (offset 0)** (`4096:0`): median SIMD speedup **0.987x** (range 0.826–1.288x); median best-ours vs fastest comparison **3.352x** (range 1.384–7.918x)
- **Snappy raw compress text-64k, 65536 input bytes (offset 0)** (`65536:0`): median SIMD speedup **0.923x** (range 0.462–1.031x); median best-ours vs fastest comparison **1.329x** (range 0.829–2.945x)
- **Snappy raw compress random-64k, 65536 input bytes (offset 0)** (`65536:0`): median SIMD speedup **1.012x** (range 0.901–1.237x); median best-ours vs fastest comparison **0.496x** (range 0.079–1.512x)
- **Snappy raw compress repeat-1m, 1048576 input bytes (offset 0)** (`1048576:0`): median SIMD speedup **0.994x** (range 0.655–1.157x); median best-ours vs fastest comparison **2.981x** (range 1.507–10.674x)
- **Snappy raw decompress text-64k, 65536 uncompressed bytes (compressed view offset 0)** (`65536:0`): median SIMD speedup **0.993x** (range 0.784–1.141x); median best-ours vs fastest comparison **1.083x** (range 0.93–1.787x)
- **Snappy raw decompress zero-64k, 65536 uncompressed bytes (compressed view offset 1)** (`65536:1`): median SIMD speedup **0.994x** (range 0.552–1.826x); median best-ours vs fastest comparison **7.613x** (range 2.329–25.924x)
- **Snappy raw decompress repeat-1m, 1048576 uncompressed bytes (compressed view offset 0)** (`1048576:0`): median SIMD speedup **0.999x** (range 0.765–1.112x); median best-ours vs fastest comparison **0.955x** (range 0.85–1.342x)
- **Snappy raw decompress short-32, 32 uncompressed bytes (compressed view offset 0)** (`32:0`): median SIMD speedup **1.024x** (range 0.972–1.19x); median best-ours vs fastest comparison **1.432x** (range 0.772–2.16x)

## Snappy raw compress ascii-4k, 4096 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 2.301 | **2.4** | 0.555 | 1.043x | 4.324x |
| linux / wasm | 1.458 | **1.475** | 0.433 | 1.012x | 3.403x |
| linux / wasm-gc | 0.616 | **0.619** | 0.361 | 1.005x | 1.716x |
| linux / js | **0.24** | 0.237 | 0.041 | 0.987x | 5.893x |
| macos / native | **1.709*** | 1.412* | 0.462* | 0.826x* | 3.701x* |
| macos / wasm | **0.788*** | 0.778* | 0.344* | 0.987x* | 2.293x* |
| macos / wasm-gc | **0.417*** | 0.408 | 0.301* | 0.977x* | 1.384x* |
| macos / js | **0.198*** | 0.191* | 0.06* | 0.962x* | 3.301x* |
| windows / native | 4.787 | **6.165** | 0.779 | 1.288x | 7.918x |
| windows / wasm | **2.191** | 2.082 | 0.682 | 0.95x | 3.214x |
| windows / wasm-gc | 0.975 | **0.983** | 0.575 | 1.008x | 1.708x |
| windows / js | **0.431** | 0.422 | 0.063 | 0.979x | 6.831x |

## Snappy raw compress text-64k, 65536 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **0.381** | 0.347 | 0.233 | 0.912x | 1.633x |
| linux / wasm | **0.364** | 0.311 | 0.148 | 0.852x | 2.457x |
| linux / wasm-gc | **0.192** | 0.184 | 0.16 | 0.957x | 1.199x |
| linux / js | **0.129** | 0.129 | 0.11 | 0.999x | 1.175x |
| macos / native | **0.314*** | 0.145* | 0.163* | 0.462x* | 1.931x* |
| macos / wasm | **0.312** | 0.189* | 0.109* | 0.605x* | 2.851x* |
| macos / wasm-gc | **0.145*** | 0.136* | 0.137* | 0.934x* | 1.061x* |
| macos / js | **0.097*** | 0.091* | 0.069* | 0.94x* | 1.414x* |
| windows / native | 0.569 | 0.498 | **0.687** | 0.875x | 0.829x |
| windows / wasm | **0.611** | 0.497 | 0.208 | 0.812x | 2.945x |
| windows / wasm-gc | **0.293** | 0.287 | 0.236 | 0.977x | 1.244x |
| windows / js | 0.194 | **0.2*** | 0.197 | 1.031x* | 1.015x* |

## Snappy raw compress random-64k, 65536 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 3.102 | 3.375 | **4.754** | 1.088x | 0.71x |
| linux / wasm | 2.215 | 2.321 | **8.508** | 1.048x | 0.273x |
| linux / wasm-gc | 0.408 | 0.412 | **3.19*** | 1.009x | 0.129x* |
| linux / js | **0.188** | 0.186 | 0.149 | 0.991x | 1.267x |
| macos / native | 4.049* | 3.647* | **4.839*** | 0.901x* | 0.837x* |
| macos / wasm | 1.291* | 1.237* | **4.584*** | 0.958x* | 0.282x* |
| macos / wasm-gc | 0.466* | 0.467* | **4.104*** | 1.001x* | 0.114x* |
| macos / js | 0.158* | **0.18*** | 0.119* | 1.137x* | 1.512x* |
| windows / native | 8.743* | **10.814*** | 8.638 | 1.237x* | 1.252x* |
| windows / wasm | 3.937 | 4.171 | **19.304** | 1.059x | 0.216x |
| windows / wasm-gc | 0.639 | 0.641 | **8.095** | 1.002x | 0.079x |
| windows / js | 0.322 | **0.326** | 0.266 | 1.014x | 1.226x |

## Snappy raw compress repeat-1m, 1048576 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 4.144 | **4.483** | 0.788 | 1.082x | 5.691x |
| linux / wasm | **2.398** | 2.32 | 0.455 | 0.968x | 5.272x |
| linux / wasm-gc | 0.557 | **0.568** | 0.355 | 1.02x | 1.601x |
| linux / js | **0.543** | 0.542 | 0.356 | 0.997x | 1.527x |
| macos / native | **4.663*** | 3.055* | 0.437* | 0.655x* | 10.674x* |
| macos / wasm | **1.4*** | 1.294* | 0.344* | 0.924x* | 4.065x* |
| macos / wasm-gc | 0.504* | **0.583*** | 0.363* | 1.157x* | 1.606x* |
| macos / js | **0.424*** | 0.411* | 0.224* | 0.968x* | 1.898x* |
| windows / native | 3.419 | **3.945** | 0.851 | 1.154x | 4.635x |
| windows / wasm | **3.815** | 3.517 | 0.716 | 0.922x | 5.331x |
| windows / wasm-gc | 1.063 | **1.071** | 0.586* | 1.007x | 1.828x* |
| windows / js | **0.832** | 0.825 | 0.552 | 0.992x | 1.507x |

## Snappy raw decompress text-64k, 65536 uncompressed bytes (compressed view offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **1.377** | 1.284 | 1.248 | 0.932x | 1.104x |
| linux / wasm | **1.143** | 1.143 | 1.102 | 1x | 1.038x |
| linux / wasm-gc | 0.407 | 0.392* | **0.438** | 0.962x* | 0.93x |
| linux / js | 0.314 | **0.315** | 0.307* | 1.004x | 1.026x* |
| macos / native | 1.325* | **1.511*** | 1.151* | 1.141x* | 1.313x* |
| macos / wasm | 0.931* | 0.76* | **0.985*** | 0.816x* | 0.945x* |
| macos / wasm-gc | **0.383*** | 0.3* | 0.36* | 0.784x* | 1.062x* |
| macos / js | 0.35* | **0.379*** | 0.274* | 1.081x* | 1.381x* |
| windows / native | 2.347 | 2.315 | **2.452** | 0.986x | 0.957x |
| windows / wasm | 1.757 | **1.824** | 1.565 | 1.039x | 1.166x |
| windows / wasm-gc | **1.003** | 0.947* | 0.563 | 0.943x* | 1.783x |
| windows / js | 0.671* | **0.69*** | 0.386* | 1.028x* | 1.787x* |

## Snappy raw decompress zero-64k, 65536 uncompressed bytes (compressed view offset 1) (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 5.614 | **10.254** | 0.537 | 1.826x | 19.078x |
| linux / wasm | 6.46 | **7.822** | 0.546 | 1.211x | 14.316x |
| linux / wasm-gc | **1.202** | 1.201 | 0.516 | 0.998x | 2.329x |
| linux / js | **1.388*** | 1.375* | 0.492 | 0.99x* | 2.821x* |
| macos / native | **8.683*** | 4.79* | 0.456 | 0.552x* | 19.031x* |
| macos / wasm | **5.737*** | 5.481* | 0.498 | 0.955x* | 11.519x* |
| macos / wasm-gc | **1.231*** | 1.147* | 0.478* | 0.932x* | 2.576x* |
| macos / js | **1.301*** | 1.294* | 0.438* | 0.995x* | 2.972x* |
| windows / native | 11.785 | **13.228** | 0.551 | 1.122x | 23.991x |
| windows / wasm | 10.135 | **14.092** | 0.544* | 1.39x | 25.924x* |
| windows / wasm-gc | **1.944** | 1.929 | 0.524* | 0.992x | 3.707x* |
| windows / js | **1.23*** | 1.214* | 0.455 | 0.986x* | 2.705x* |

## Snappy raw decompress repeat-1m, 1048576 uncompressed bytes (compressed view offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 3.814 | 3.808 | **4.288** | 0.998x | 0.889x |
| linux / wasm | 3.997 | 3.996 | **4.221** | 1x | 0.947x |
| linux / wasm-gc | **0.767** | 0.766 | 0.702 | 0.999x | 1.093x |
| linux / js | 0.683* | 0.709 | **0.821*** | 1.039x* | 0.864x* |
| macos / native | **6.249*** | 6.162* | 6.102* | 0.986x* | 1.024x* |
| macos / wasm | 6.983* | **7.575** | 5.644* | 1.085x* | 1.342x* |
| macos / wasm-gc | **0.74*** | 0.566* | 0.585* | 0.765x* | 1.265x* |
| macos / js | 0.612* | 0.68* | **0.723*** | 1.112x* | 0.941x* |
| windows / native | 3.449 | 3.315* | **3.584** | 0.961x* | 0.962x |
| windows / wasm | 7.043 | **7.246** | 6.882 | 1.029x | 1.053x |
| windows / wasm-gc | 1.237* | 1.265 | **1.346** | 1.023x* | 0.94x |
| windows / js | 0.843* | 0.835* | **0.992** | 0.99x* | 0.85x* |

## Snappy raw decompress short-32, 32 uncompressed bytes (compressed view offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | gaato | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **1.005** | 1.004 | 0.664 | 0.999x | 1.513x |
| linux / wasm | 0.386 | **0.407** | 0.244 | 1.053x | 1.665x |
| linux / wasm-gc | 0.561 | 0.545 | **0.581*** | 0.972x | 0.965x* |
| linux / js | 0.185 | 0.196 | **0.254** | 1.06x | 0.772x |
| macos / native | **0.711*** | 0.691* | 0.329* | 0.973x* | 2.16x* |
| macos / wasm | 0.268* | **0.298*** | 0.185 | 1.114x* | 1.612x* |
| macos / wasm-gc | 0.434* | **0.458*** | 0.339* | 1.056x* | 1.35x* |
| macos / js | 0.163* | **0.195*** | 0.173* | 1.19x* | 1.123x* |
| windows / native | **0.459** | 0.459 | 0.258 | 0.999x | 1.777x |
| windows / wasm | 0.528 | **0.553** | 0.357 | 1.046x | 1.549x |
| windows / wasm-gc | 0.796 | 0.797 | **0.934** | 1.001x | 0.853x |
| windows / js | 0.282 | 0.277 | **0.354*** | 0.984x | 0.796x* |

## Interpretation and bottleneck notes

Ratios are 3-OS medians of unrounded mean-time ratios: `SIMD/scalar` = `own-scalar` time / `own-simd` time and `best-ours vs gaato` = `gaato` time / best `own-*` time (**above 1 = ours or SIMD is faster**). Shared-runner noise is significant: CV >= 5% affects 39/108 `native`, 35/108 `wasm`, 44/108 `wasm-gc`, and 56/108 `js` summaries, concentrated on the `macos` `Apple M1 (Virtual)` VM (e.g. macOS `c-text-64k` `own-simd` CV 23%, `c-repeat-1m` 41%, `d-zero-64k` 27%). Key Linux/Windows native ratios below have CV 0.2-1.8% and are real effects.

**Where we beat `gaato` strongly (algorithm and code shape, not SIMD).**
- **`d-zero-64k` RLE match decompression (`offset=1`)**: `best-ours vs gaato` medians **19.08x `native`**, **14.32x `wasm`**, **2.58x `wasm-gc`**, **2.82x `js`** (`own-scalar` alone `sc/ref` 19.03x native). `gaato` match copy routes overlapping `offset < len` copies to `@blit.forward`, whose `to - from < 8` path is a byte-at-a-time loop (110-134 us per 64 KiB on `gaato` vs our 5-11 us); ours splats the byte into a `u64` word or `i8x16` vector and writes 8/16 bytes per store (`decode_simd.mbt` and `scalar.mbt`).
- **Compressible `c-*` inputs**: `c-repeat-1m` `best-ours` **5.69x native / 5.27x wasm**, `c-zero-64k` **4.19x / 5.03x**, `c-ascii-4k` **4.32x / 3.21x**; `c-text-64k` `own-scalar` beats `gaato` by **1.63x native / 2.85x wasm**. Ours loads 4-byte hash words via intrinsic `unsafe_read_uint32_le` and matches into a preallocated `FixedArray` buffer (`unsafe_reinterpret_as_bytes` zero-copy return at exact capacity), whereas `gaato` `load32` assembles four bytes per read and writes tags through `Writer` byte methods.
- **Short/small decode**: `d-short-32` `best-ours` **1.78x native / 1.61x wasm**, `d-ascii-4k` **1.56x native / 1.28x wasm** (long-literal fast path with 16-byte word copies on `native`/`wasm`).

**Weak case 1: `simd=true` often does not beat our own scalar and can be slower on text compression.** `SIMD/scalar` 3-OS medians span only 0.87-1.23 on `native` and 0.81-1.21 on `wasm`, and stay ~1.0 on `wasm-gc`/`js` (scalar fallback). On Linux and Windows with low CV, `c-text-64k` `SIMD/scalar` is **0.91 Linux / 0.87 Windows `native`** (160.30 -> 175.71 us Linux at CV 0.5%/0.4%; 107.22 -> 122.55 us Windows at CV 1.8%) and **0.85 Linux `wasm`**, and `c-offset-1` is **0.91 Linux / 0.89 Windows `native`** (CV <= 0.9%). Cause: `count_match_simd` builds each 16-byte `V128` via two scalar `unsafe_read_uint64_le` loads plus `i64x2_splat` + `i64x2_replace_lane` (**4 scalar loads + 4 vector assembly ops per 16 B** rather than vector loads), then runs `i8x16_eq` + `i8x16_bitmask` + `ctz` in 16-byte steps. Text matches are mostly short so few 16-byte vector iterations run, and vector construction plus `pmovmskb` overhead exceeds scalar `count_match_scalar` doing simple 8-byte `u64` XOR + `ctz`. `c-text-64k` on macOS native is also slower (0.46 median) but that point carries 23% CV noise. Because compression is dominated by scalar hash-table probing and skip steps, SIMD only wins clearly on `d-random-64k` decompression on Linux (`1.23x`, CV 0.7-1.2%) and Windows (`1.81x`, SIMD CV 5.4%) and `d-zero-64k` on Linux native (`1.83x`, 5.95 vs 10.87 us, CV < 1%).

**Weak case 2: large literal copies lose badly to `gaato`'s bulk block moves on `wasm` and especially `wasm-gc`.**
- `c-random-64k` (64 KiB incompressible random): `best-ours vs gaato` **`0.84x` native median** (per-OS Linux 0.71, macOS 0.84, Windows 1.25), **`0.27x` `wasm`** (per-OS 0.22-0.28, ~3.7x slower), **`0.11x` `wasm-gc`** (per-OS 0.08-0.13, ~9x slower), `1.27x` `js`.
- `d-random-64k` (decompressing one ~64 KiB literal): `best-ours` **`0.66x` native** (per-OS 0.66 Linux, 0.90 macOS, 0.42 Windows), **`0.38x` `wasm`**, **`0.07x` `wasm-gc`** (~7-14x slower), `1.44x` `js`. `gaato` finishes Linux native in 3.05 us and Windows in 1.02 us vs ours 4.62/2.46 us (`own-simd`) and 5.67/4.47 us (`own-scalar`).
- `d-ascii-4k` on `wasm-gc`: `best-ours` **`0.27x`** (per-OS 0.20-0.32, ~3-5x slower on `wasm-gc`), even though the same 4 KiB ASCII literal workload is faster than `gaato` on `native` (1.56x) and `wasm` (1.28x).

Root cause (verified in source): both our literal emit path (`emit_literal` -> `copy_literals_dispatch`) and decode literal path for `len > 16` copy through `copy_literals_scalar` (`u64`/`u32` `FixedArray` word store loops) or `copy_literals_simd` (16-byte loop building `V128` with `splat`+`replace_lane` from scalar loads instead of `v128_load`). `gaato` instead calls one bulk copy (`out.data.blit_from_bytesview` in `emit_literal` and `@blit.from_view` -> `dst.blit_from_bytesview` for `len >= 16`), which lowers to `memcpy` on native, `memory.copy` on linear-memory `wasm`, and `array.copy` on `wasm-gc`. `gaato`'s `blit.mbt` explicitly notes Wasm GC lacks 8-byte array loads/stores, so our `FixedArray[Byte]::unsafe_write_uint64_le` loop on `wasm-gc` expands into byte-wise GC array stores (with shifts/masks) rather than one `array.copy` - explaining the ~9-14x `wasm-gc` literal gap. On incompressible random input almost no matches occur, so compress is one long literal and decompress is one long literal, putting 100% of payload time on this slower copy loop. Also `d-repeat-1m` (~0.96 native / 1.05 wasm / 0.86 js) and `c-offset-1` on `wasm-gc`/`js` (~0.83-0.89) are near parity or slightly behind `gaato`. **Practical guidance:** use `simd=false` for compressing mixed text or offset-1 views on x86 native/wasm; `simd=true` only helps selected long-run/match-dense decodes on `native`/`wasm`.

## Runners

- linux · INTEL(R) XEON(R) PLATINUM 8573C (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · AMD EPYC 9V45 96-Core Processor                 (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
