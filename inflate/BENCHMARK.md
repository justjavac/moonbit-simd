# Raw DEFLATE (RFC 1951) inflate decompression ported from zlib 1.3.1 with V128 copy

Attempt 1 of [CI run 51836131605](https://github.com/justjavac/moonbit-simd/actions/runs/51836131605) measured [f2970cb](https://github.com/justjavac/moonbit-simd/commit/f2970cb37d17bfd21c502bb296fb1c834c8c6fe6). Three systems, four backends, and 36 cases per backend (**432 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

Ports **raw RFC 1951 DEFLATE decompression** (`BFINAL`/`BTYPE` stored `00`, fixed Huffman `01`, dynamic Huffman `10` blocks, two-level canonical Huffman tables ported from zlib `inftrees.c` (`ENOUGH_LENS=852`/`ENOUGH_DISTS=592`), LZ77 back-references, and a **32-bit `UInt32` bit buffer** `hold`/`bits` refilled while `bits < 24` so shifts stay within `0..30` and no `UInt64` BigInt appears on `js`) after `madler/zlib` 1.3.1 (tag `v1.3.1`, commit `51b7f2abdade71cd9bb0e7a373ef2610ec6f9daf`: `inftrees.c`, `inffast.c`, `inflate.c`; zlib license in `LICENSE-ZLIB`). Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`), and `gdeflate` (`gaato/deflate@0.4.1` root package raw `decompress`, `source = "src"`; the separate `gaato/deflate/zlib` wrapper is not used). **SIMD scope is deliberately narrow**: V128 executes **only in match copy** on `native`/`wasm` when `simd=true`, and only for full 16-byte chunks with `distance == 1` (`i8x16_splat` stores) or `distance >= 16` (`v128_load`/`v128_store` non-overlapping chunks), with exact writes and scalar byte tails. Every other component runs shared code across labels: literals (Huffman lookup + single-byte stores), `2 <= distance <= 15` match copies, scalar match copy for `simd=false`, 32-bit bit-buffer refills, header and Huffman table construction (dynamic tables built per block inside `inflate`, fixed tables built once at module init), and stored-block copies (`blit_from_bytes` for both `simd` modes on all backends). `wasm-gc`/`js` `simd=true` uses scalar match copy via `targets`-gated dispatch files. Ours stops at the first `BFINAL=1` block and ignores final padding bits and trailing whole bytes, whereas `gaato` `decompress` raises `TrailingData` on extra whole bytes; all benchmark streams are clean exact single raw streams verified offline with Python C `zlib` (`eof == True`, `unused_data == b""`, `unconsumed_tail == b""`) so all three decoders succeed and return identical uncompressed bytes. Inputs are Python C `zlib` `compressobj(wbits=-15)` streams (`level=0` for `d-stored-4k` (`BTYPE=0` verified), `Z_FIXED` level 6 for `d-fixed-4k` (`BTYPE=1` verified), `level=6` for text/zeros/random/mixed content) embedded as hex and decoded outside timing. Ours calls `inflate(view, max_output=size, expected_size=size, simd=...)` and `gdeflate` calls `@gdef.decompress(view, max_output=size)` on identical borrowed `BytesView` slices at offset `param` (`0` or `1`; `d-text-64k` appears at both offsets `0` and `1` to measure unaligned compressed-view impact). `<size>` is uncompressed byte count used for GiB/s throughput (`byte_count=size`), while `d-small-64` and `d-small-256` are ns. Results kept via `@bench` keep sink; `verify()` outside timing checks view bounds, surrounding canaries, cross-label equality, and equality to expected uncompressed bytes (`length == size`).

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: original uncompressed output byte count produced per call (payload bytes for GiB/s throughput on both stored, compressed, and offset views). `param` means: compressed input view byte offset inside prebuilt backing Bytes (0 or 1); compressed fixture generator settings are fixed per workload (stored uses Python zlib level=0, fixed uses Z_FIXED strategy level=6, others Python zlib level=6 over the named deterministic content class).

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **DEFLATE stored-block decode 4 KiB (Python zlib level=0, GiB/s of output)** (`4096:0`): median SIMD speedup **0.988x** (range 0.814–1.009x); median best-ours vs fastest comparison **11.801x** (range 2.981–16.486x)
- **DEFLATE fixed-Huffman decode 4 KiB (Z_FIXED, GiB/s of output)** (`4096:0`): median SIMD speedup **0.968x** (range 0.834–1.06x); median best-ours vs fastest comparison **0.837x** (range 0.365–1.927x)
- **DEFLATE text decode 64 KiB (GiB/s of output)** (`65536:0`): median SIMD speedup **0.988x** (range 0.829–1.086x); median best-ours vs fastest comparison **0.918x** (range 0.606–2.669x)
- **DEFLATE zeros decode 64 KiB (long matches, GiB/s)** (`65536:0`): median SIMD speedup **5.282x** (range 0.915–17.468x); median best-ours vs fastest comparison **8.32x** (range 1.118–21.079x)
- **DEFLATE zeros decode 1 MiB (GiB/s of output)** (`1048576:0`): median SIMD speedup **3.729x** (range 0.992–22.6x); median best-ours vs fastest comparison **5.717x** (range 1.287–23.991x)
- **DEFLATE incompressible random decode 64 KiB at offset 1 (GiB/s)** (`65536:1`): median SIMD speedup **1.008x** (range 0.928–1.043x); median best-ours vs fastest comparison **3.123x** (range 1.534–4.87x)
- **DEFLATE decode of 64-byte uncompressed payload (ns per call)** (`64:0`): median SIMD speedup **0.998x** (range 0.866–1.016x); median best-ours vs fastest comparison **5.33x** (range 4.601–6.452x)
- **DEFLATE text decode 64 KiB at compressed offset 1 (GiB/s)** (`65536:1`): median SIMD speedup **1.002x** (range 0.904–1.048x); median best-ours vs fastest comparison **0.83x** (range 0.605–3.121x)

## DEFLATE stored-block decode 4 KiB (Python zlib level=0, GiB/s of output) (GiB/s)

| OS / backend | own-scalar | own-simd | gdeflate | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 34.147 | **34.157** | 2.606 | 1x | 13.107x |
| linux / wasm | **24.922** | 24.602 | 2.009 | 0.987x | 12.403x |
| linux / wasm-gc | **28.748** | 23.413 | 1.744* | 0.814x | 16.486x* |
| linux / js | **0.678** | 0.671 | 0.228 | 0.989x | 2.981x |
| macos / native | **16.744*** | 16.49* | 1.852* | 0.985x* | 9.043x* |
| macos / wasm | **14.747*** | 14.653* | 1.317* | 0.994x* | 11.199x* |
| macos / wasm-gc | **8.874*** | 8.466* | 0.882* | 0.954x* | 10.056x* |
| macos / js | 0.438* | **0.442*** | 0.146* | 1.009x* | 3.03x* |
| windows / native | 25.259 | **25.297** | 1.85 | 1.002x | 13.675x |
| windows / wasm | **26.098** | 25.9 | 1.996 | 0.992x | 13.075x |
| windows / wasm-gc | **25.785** | 21.869 | 1.564* | 0.848x | 16.485x* |
| windows / js | **0.518*** | 0.492* | 0.137* | 0.951x* | 3.777x* |

## DEFLATE fixed-Huffman decode 4 KiB (Z_FIXED, GiB/s of output) (GiB/s)

| OS / backend | own-scalar | own-simd | gdeflate | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.442 | 0.411 | **0.492** | 0.929x | 0.899x |
| linux / wasm | 0.151 | 0.149 | **0.415** | 0.987x | 0.365x |
| linux / wasm-gc | 0.299 | 0.299 | **0.387** | 0.998x | 0.773x |
| linux / js | **0.293** | 0.292 | 0.166 | 0.999x | 1.767x |
| macos / native | 0.238* | 0.199* | **0.359*** | 0.834x* | 0.664x* |
| macos / wasm | 0.11* | 0.116* | **0.277*** | 1.06x* | 0.419x* |
| macos / wasm-gc | 0.182* | 0.164* | **0.201*** | 0.901x* | 0.908x* |
| macos / js | **0.212*** | 0.196* | 0.11* | 0.921x* | 1.927x* |
| windows / native | 0.43 | 0.413 | **0.483** | 0.961x | 0.889x |
| windows / wasm | 0.153 | 0.149 | **0.415** | 0.976x | 0.368x |
| windows / wasm-gc | 0.277 | 0.289 | **0.367** | 1.042x | 0.786x |
| windows / js | **0.267** | 0.227* | 0.14* | 0.848x* | 1.904x* |

## DEFLATE text decode 64 KiB (GiB/s of output) (GiB/s)

| OS / backend | own-scalar | own-simd | gdeflate | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1.187 | 1.078 | **1.218** | 0.908x | 0.974x |
| linux / wasm | 0.529 | 0.503 | **0.873** | 0.95x | 0.606x |
| linux / wasm-gc | 0.632 | 0.632 | **0.809*** | 1.001x | 0.781x* |
| linux / js | 0.538 | **0.539** | 0.216* | 1.002x | 2.495x* |
| macos / native | 0.68* | **0.695*** | 0.68* | 1.023x* | 1.023x* |
| macos / wasm | 0.364* | 0.346* | **0.459*** | 0.951x* | 0.793x* |
| macos / wasm-gc | 0.317 | 0.344* | **0.551*** | 1.086x* | 0.624x* |
| macos / js | **0.408** | 0.338* | 0.155 | 0.829x* | 2.628x |
| windows / native | **1.183** | 1.155 | 0.801 | 0.976x | 1.478x |
| windows / wasm | 0.524 | 0.504 | **0.838** | 0.962x | 0.625x |
| windows / wasm-gc | 0.615 | 0.627 | **0.728*** | 1.02x | 0.862x* |
| windows / js | 0.502 | **0.502** | 0.188* | 1x | 2.669x* |

## DEFLATE zeros decode 64 KiB (long matches, GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | gdeflate | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.55 | **8.152** | 0.466 | 14.818x | 17.501x |
| linux / wasm | 0.547 | **6.103** | 0.43 | 11.15x | 14.194x |
| linux / wasm-gc | **0.531** | 0.53 | 0.475 | 0.998x | 1.118x |
| linux / js | 0.524 | **0.524** | 0.251 | 1.001x | 2.084x |
| macos / native | 0.425* | **7.421*** | 0.375 | 17.468x* | 19.798x* |
| macos / wasm | 0.483 | **4.614*** | 0.289* | 9.558x* | 15.952x* |
| macos / wasm-gc | **0.509** | 0.473* | 0.39* | 0.929x* | 1.307x* |
| macos / js | **0.458*** | 0.419 | 0.187 | 0.915x* | 2.446x* |
| windows / native | 0.55 | **9.534** | 0.452 | 17.34x | 21.079x |
| windows / wasm | 0.546 | **6.121** | 0.427 | 11.218x | 14.337x |
| windows / wasm-gc | **0.517** | 0.513 | 0.452 | 0.992x | 1.145x |
| windows / js | 0.496 | **0.5** | 0.236 | 1.007x | 2.116x |

## DEFLATE zeros decode 1 MiB (GiB/s of output) (GiB/s)

| OS / backend | own-scalar | own-simd | gdeflate | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.554 | **9.263** | 0.516 | 16.721x | 17.955x |
| linux / wasm | 0.552 | **7.023** | 0.513 | 12.712x | 13.702x |
| linux / wasm-gc | 0.435 | **0.436** | 0.303 | 1.002x | 1.441x |
| linux / js | 0.495* | **0.515** | 0.203 | 1.039x* | 2.537x |
| macos / native | 0.442* | **9.986*** | 0.416 | 22.6x* | 23.991x* |
| macos / wasm | 0.442* | **5.872*** | 0.407 | 13.276x* | 14.432x* |
| macos / wasm-gc | 0.435* | **0.476** | 0.335* | 1.096x* | 1.421x* |
| macos / js | 0.404* | **0.419*** | 0.118* | 1.038x* | 3.551x* |
| windows / native | 0.492 | **3.128** | 0.397 | 6.363x | 7.884x |
| windows / wasm | 0.552 | **7.191** | 0.511 | 13.03x | 14.087x |
| windows / wasm-gc | **0.473** | 0.471 | 0.367 | 0.998x | 1.287x |
| windows / js | **0.453** | 0.45 | 0.184 | 0.992x | 2.463x |

## DEFLATE incompressible random decode 64 KiB at offset 1 (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | gdeflate | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **32.904** | 32.846 | 10.358 | 0.998x | 3.177x |
| linux / wasm | **31.914** | 31.818 | 9.392 | 0.997x | 3.398x |
| linux / wasm-gc | 16.575 | **16.611** | 5.878 | 1.002x | 2.826x |
| linux / js | **0.638** | 0.636 | 0.401 | 0.997x | 1.59x |
| macos / native | **21.575*** | 20.575* | 4.76* | 0.954x* | 4.533x* |
| macos / wasm | **22.673*** | 21.031* | 4.656* | 0.928x* | 4.87x* |
| macos / wasm-gc | 13.084* | **13.473*** | 4.597 | 1.03x* | 2.931x* |
| macos / js | 0.393 | **0.409*** | 0.267* | 1.043x* | 1.534x* |
| windows / native | 26.865 | **27.62** | 7.364 | 1.028x | 3.751x |
| windows / wasm | 31.675 | **32.283** | 8.981 | 1.019x | 3.595x |
| windows / wasm-gc | 15.165 | **15.534** | 5.06 | 1.024x | 3.07x |
| windows / js | 0.504 | **0.511*** | 0.333* | 1.014x* | 1.537x* |

## DEFLATE decode of 64-byte uncompressed payload (ns per call) (ns)

| OS / backend | own-scalar | own-simd | gdeflate | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **1630.041** | 1634.409 | 9066.808 | 0.997x | 5.562x |
| linux / wasm | **2898.35** | 2905.271 | 14929.091 | 0.998x | 5.151x |
| linux / wasm-gc | 1882.499 | **1872.215** | 9370.464 | 1.005x | 5.005x |
| linux / js | **4095.878** | 4100.887 | 22498.548 | 0.999x | 5.493x |
| macos / native | **2255.219*** | 2282.509* | 12177.075* | 0.988x* | 5.4x* |
| macos / wasm | 3893.934* | **3882.812*** | 22732.805* | 1.003x* | 5.855x* |
| macos / wasm-gc | **3000.314*** | 3466.193* | 13804.559* | 0.866x* | 4.601x* |
| macos / js | **7728.481*** | 7814.693* | 39724.671* | 0.989x* | 5.14x* |
| windows / native | **1794.407*** | 1842.759* | 11578.295* | 0.974x* | 6.452x* |
| windows / wasm | **2909.163** | 2913.393 | 15304.815 | 0.999x | 5.261x |
| windows / wasm-gc | **2135.204*** | 2135.894* | 10968.255* | 1x* | 5.137x* |
| windows / js | 4158.183 | **4091.021** | 25287.059 | 1.016x | 6.181x |

## DEFLATE text decode 64 KiB at compressed offset 1 (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | gdeflate | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1.187 | 1.073 | **1.209** | 0.904x | 0.982x |
| linux / wasm | 0.527 | 0.503 | **0.871** | 0.954x | 0.605x |
| linux / wasm-gc | 0.623 | 0.634 | **0.814** | 1.017x | 0.778x |
| linux / js | 0.505 | **0.506** | 0.233 | 1.001x | 2.175x |
| macos / native | 0.683* | 0.698* | **0.813*** | 1.022x* | 0.859x* |
| macos / wasm | 0.368* | 0.355* | **0.46*** | 0.963x* | 0.801x* |
| macos / wasm-gc | 0.374* | 0.391 | **0.547** | 1.048x* | 0.716x |
| macos / js | 0.387* | **0.394*** | 0.145* | 1.019x* | 2.724x* |
| windows / native | **1.176** | 1.154 | 1.127 | 0.981x | 1.043x |
| windows / wasm | 0.524 | 0.499 | **0.849** | 0.953x | 0.617x |
| windows / wasm-gc | 0.56* | 0.563* | **0.753*** | 1.005x* | 0.748x* |
| windows / js | 0.491 | **0.493** | 0.158* | 1.003x | 3.121x* |

## Interpretation and bottleneck notes

**Headline: SIMD pays off massively on `distance == 1` RLE (`zeros`), roughly ties on other streams, and loses to `gdeflate` on Huffman-literal-heavy compressed text/fixed/mixed streams on linear-memory `wasm` (and fixed-4k on macOS native).** **Where SIMD wins (`d-zeros-*`):** `distance == 1` uses `i8x16_splat` 16-byte match-copy stores on `native`/`wasm` when `len >= 16`. `SIMD/scalar` 3-OS group medians are `17.03` (`16.72-17.34` range; per-OS `SIMD/scalar` medians `[15.77, 20.03, 11.85]` = `[linux, macos, windows]`) on native and `11.15`/`13.03` on `wasm` (`64 KiB`/`1 MiB`); per-OS `SIMD/scalar` on native is `15.77` Linux, `20.03` macOS, `11.85` Windows. Cause: scalar `own-scalar` handles `distance == 1` with a byte-by-byte loop (`~111 us` for 64 KiB zeros on Linux native) while vector splat copies 16 bytes per store (`~7.5 us`), making `zeros` `best-ours` vs `gdeflate` `18.88` median on native (`~14.21` on `wasm`). On `wasm-gc`/`js` V128 is disabled so zeros `SIMD/scalar` drops to `~1.00` (`best/ref` `1.28` / `2.33`). **Why `SIMD/scalar` is ~1.0 everywhere else:** V128 runs **only** for full 16-byte match chunks with `distance == 1` or `distance >= 16`; literals (Huffman lookup + 1-byte stores), `2 <= distance <= 15` copies, 32-bit `UInt32` bit-buffer refills, and Huffman table builds are shared scalar code. On text/fixed/random literals dominate block cycles, so vector match copy is rarely entered and `SIMD/scalar` medians sit near 1 (`0.97` text native, `0.95` text `wasm`, `1.00` random native). **Where ours wins vs `gdeflate` (`best/ref`):** `d-stored-4k` (`13.11` native / `12.40` `wasm` - stored blocks `blit_from_bytes` directly after header check instead of `gdeflate`'s general decode loop setup), `d-small-64`/`d-small-256` (`4.80` native / `4.02` `wasm` medians - low fixed workspace/dispatch setup vs `gdeflate` per-call `Decoder` state init), `d-random-64k` (`3.75` native / `3.60` `wasm`), and on `js` most cases (`js` summary median `best/ref` `2.49`, text `~2.54`, random `~1.54`). **Weak cases vs `gdeflate` (explicitly slower):** (1) **`d-fixed-4k`**: `best/ref` is `0.89` median on native (per-OS medians `[0.90, 0.66, 0.89]` = `[linux, macos, windows]`) and **`0.37` on `wasm`** (per-OS `[0.36, 0.42, 0.37]`). On linear-memory `wasm`, `gdeflate` decodes fixed-Huffman 4 KiB about `~2.7x` faster (`~9 us` vs our `~25 us` `mean` on `wasm`). (2) **Compressed text/mixed on `wasm` and `wasm-gc`**: `text` `best/ref` median is `0.64` on `wasm` (`0.62-0.69` across the 4 text shapes), `mixed-64k` is `0.41` on `wasm` and `0.75` on `wasm-gc`, and `wasm-gc` text median is `0.83` (range `0.75-1.03`). Root cause: ours uses a two-level root/sub-table lookup with 32-bit `hold` refills and single-byte literal stores plus per-call `HuffWorkspace` table arrays for dynamic blocks, and `own-simd` does not accelerate Huffman decode at all; `gdeflate`'s inner decode loop emits literals with fewer per-symbol instructions on Wasm/wasm-gc. On native these same streams are closer to parity (`text` native `best/ref` `1.01`, `fixed-4k` native `0.90` Linux), so our decoder's weakest competitive area is linear-memory `wasm`/`wasm-gc` literal decoding, not match copying.

## Runners

- linux · AMD EPYC 9V74 80-Core Processor (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · AMD EPYC 9V74 80-Core Processor                 (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
