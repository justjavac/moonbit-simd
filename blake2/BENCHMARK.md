# BLAKE2b hashing benchmarks (blake2b_simd 1.0.5 port)

Attempt 1 of [CI run 51629197388](https://github.com/justjavac/moonbit-simd/actions/runs/51629197388) measured [c2160bd](https://github.com/justjavac/moonbit-simd/commit/c2160bd95a413e1f2b3a8b77ed53c73049a985bb). Three systems, four backends, and 51 cases per backend (**612 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

Ports sequential BLAKE2b (`fanout=1, max_depth=1`, unkeyed and keyed, output lengths 1..64) following `blake2b_simd` 1.0.5 parameter-block and buffering rules. Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`, `V128` two-lane `i64x2` G-function rounds on `native` and `wasm`, scalar fallback on `wasm-gc`/`js`), and `mooncrypt` (`moonbitstack/mooncrypt/hash/blake2@0.5.2` with default `Blake2b` kind). One-shot `hash-*` cases pass the identical borrowed `BytesView` directly to all three labels and allocate the returned digest `Bytes` inside timing. `stream-*` cases pre-slice equal chunks outside timing, then inside each timed callback construct a fresh hasher, `write` every chunk, and read a non-consuming final digest (`digest()` for ours, `finish()` for `mooncrypt`) and `bench.keep` it. Every case cross-checks all three digests outside timing in `verify()` and against Python `hashlib.blake2b` vectors in module tests. Snapshot provenance: the three OS records in this report all come from one complete single-library `workflow_dispatch` run on attempt 1 (`run_id` shown above) on source commit `c2160bd95a413e1f2b3a8b77ed53c73049a985bb`; the five batch-5 libraries were measured in separate per-library CI runs to stay within runner queue limits, and each module snapshot is internally one run, one attempt, one commit.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input view byte length for one-shot hash-* cases and total byte count across all pre-sliced chunks for stream-* cases. `param` means: input view byte offset in backing Bytes (0 or 1) for hash-* cases; pre-sliced write chunk byte size (1024, 4096, 16384, or 128) for stream-* cases.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **BLAKE2b hash-short, 64 input bytes (offset 0, len=64, key=0B)** (`64:0`): median SIMD speedup **0.929x** (range 0.513–2.126x); median best-ours vs fastest comparison **3.274x** (range 0.128–10.643x)
- **BLAKE2b hash-chunk, 1024 input bytes (offset 0, len=64, key=0B)** (`1024:0`): median SIMD speedup **0.927x** (range 0.315–1.074x); median best-ours vs fastest comparison **3.418x** (range 0.143–14.163x)
- **BLAKE2b hash-mid, 4096 input bytes (offset 0, len=64, key=0B)** (`4096:0`): median SIMD speedup **0.875x** (range 0.295–1.112x); median best-ours vs fastest comparison **3.229x** (range 0.167–15.36x)
- **BLAKE2b hash-bulk, 1048576 input bytes (offset 0, len=64, key=0B)** (`1048576:0`): median SIMD speedup **0.883x** (range 0.289–1.119x); median best-ours vs fastest comparison **3.135x** (range 0.159–15.221x)
- **BLAKE2b hash-bulk, 1048576 input bytes (offset 1, len=64, key=0B)** (`1048576:1`): median SIMD speedup **0.924x** (range 0.288–1.199x); median best-ours vs fastest comparison **3.256x** (range 0.141–15.489x)
- **BLAKE2b hash-keyed, 4096 input bytes (offset 0, len=32, key=32B)** (`4096:0`): median SIMD speedup **0.93x** (range 0.301–1.106x); median best-ours vs fastest comparison **3.323x** (range 0.154–14.332x)
- **BLAKE2b hash-len32, 4096 input bytes (offset 0, len=32, key=0B)** (`4096:0`): median SIMD speedup **0.903x** (range 0.299–1.182x); median best-ours vs fastest comparison **3.135x** (range 0.151–14.872x)
- **streaming BLAKE2b stream-64k 65536 bytes in 4096-byte writes (GiB/s)** (`65536:4096`): median SIMD speedup **0.88x** (range 0.284–1.008x); median best-ours vs fastest comparison **3.143x** (range 0.147–15.618x)
- **streaming BLAKE2b stream-1m 1048576 bytes in 4096-byte writes (GiB/s)** (`1048576:4096`): median SIMD speedup **0.938x** (range 0.29–1.081x); median best-ours vs fastest comparison **3.144x** (range 0.135–15.647x)

## BLAKE2b hash-short, 64 input bytes (offset 0, len=64, key=0B) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **0.362** | 0.208 | 0.071 | 0.575x | 5.117x |
| linux / wasm | **0.22** | 0.127 | 0.021 | 0.577x | 10.643x |
| linux / wasm-gc | **0.267** | 0.263 | 0.079 | 0.987x | 3.378x |
| linux / js | 0.001* | 0.001 | **0.003** | 1.323x* | 0.246x |
| macos / native | 0.251* | **0.271** | 0.088* | 1.083x* | 3.088x* |
| macos / wasm | **0.107*** | 0.055* | 0.013* | 0.517x* | 8.11x* |
| macos / wasm-gc | **0.135*** | 0.118* | 0.043* | 0.872x* | 3.171x* |
| macos / js | 0* | 0* | **0.002*** | 1.054x* | 0.128x* |
| windows / native | **0.175** | 0.112 | 0.041 | 0.642x | 4.313x |
| windows / wasm | **0.193** | 0.099 | 0.022 | 0.513x | 8.862x |
| windows / wasm-gc | **0.246** | 0.243 | 0.078 | 0.988x | 3.164x |
| windows / js | 0 | 0.001* | **0.003** | 2.126x* | 0.231x* |

## BLAKE2b hash-chunk, 1024 input bytes (offset 0, len=64, key=0B) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **0.99** | 0.495 | 0.191 | 0.5x | 5.192x |
| linux / wasm | **0.816** | 0.399 | 0.059 | 0.489x | 13.884x |
| linux / wasm-gc | **0.68** | 0.676 | 0.208 | 0.994x | 3.263x |
| linux / js | 0.001 | 0.001 | **0.008** | 0.999x | 0.178x |
| macos / native | **0.582*** | 0.522 | 0.184* | 0.896x* | 3.163x* |
| macos / wasm | **0.417*** | 0.154* | 0.038* | 0.37x* | 10.831x* |
| macos / wasm-gc | 0.436 | **0.469** | 0.131* | 1.074x | 3.573x* |
| macos / js | 0.001* | 0.001* | **0.005*** | 0.957x* | 0.143x* |
| windows / native | **0.794** | 0.339 | 0.138 | 0.428x | 5.771x |
| windows / wasm | **0.848** | 0.267 | 0.06 | 0.315x | 14.163x |
| windows / wasm-gc | 0.629 | **0.634** | 0.202 | 1.009x | 3.141x |
| windows / js | 0.001 | 0.001 | **0.007** | 0.999x | 0.185x |

## BLAKE2b hash-mid, 4096 input bytes (offset 0, len=64, key=0B) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **1.029** | 0.505 | 0.204 | 0.491x | 5.052x |
| linux / wasm | **0.898** | 0.434 | 0.064 | 0.483x | 13.989x |
| linux / wasm-gc | **0.699** | 0.698 | 0.221 | 0.998x | 3.161x |
| linux / js | 0.001 | 0.001 | **0.008** | 0.996x | 0.167x |
| macos / native | **0.652*** | 0.537* | 0.231* | 0.824x* | 2.826x* |
| macos / wasm | **0.526*** | 0.17* | 0.041* | 0.324x* | 12.772x* |
| macos / wasm-gc | 0.486* | **0.541** | 0.164 | 1.112x* | 3.296x |
| macos / js | 0.001* | 0.001* | **0.004*** | 0.926x* | 0.206x* |
| windows / native | **0.887** | 0.34 | 0.15 | 0.384x | 5.925x |
| windows / wasm | **0.974** | 0.288 | 0.063 | 0.295x | 15.36x |
| windows / wasm-gc | **0.667** | 0.652 | 0.213 | 0.977x | 3.135x |
| windows / js | 0.001 | 0.001 | **0.007** | 0.955x | 0.186x |

## BLAKE2b hash-bulk, 1048576 input bytes (offset 0, len=64, key=0B) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **1.054** | 0.514 | 0.21 | 0.488x | 5.023x |
| linux / wasm | **0.932** | 0.443 | 0.066 | 0.475x | 14.067x |
| linux / wasm-gc | **0.711** | 0.71 | 0.226 | 0.999x | 3.146x |
| linux / js | 0.001 | 0.001 | **0.008** | 0.999x | 0.159x |
| macos / native | **0.851** | 0.659* | 0.272* | 0.774x* | 3.124x* |
| macos / wasm | **0.544*** | 0.166* | 0.04* | 0.306x* | 13.688x* |
| macos / wasm-gc | **0.567** | 0.562 | 0.183 | 0.991x | 3.093x |
| macos / js | 0.001* | 0.001* | **0.006*** | 1.119x* | 0.165x* |
| windows / native | **0.928** | 0.341 | 0.147 | 0.368x | 6.303x |
| windows / wasm | **0.954** | 0.276 | 0.063 | 0.289x | 15.221x |
| windows / wasm-gc | 0.672 | **0.673** | 0.217 | 1.001x | 3.098x |
| windows / js | 0.001 | 0.001 | **0.007** | 1.006x | 0.179x |

## BLAKE2b hash-bulk, 1048576 input bytes (offset 1, len=64, key=0B) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **1.05** | 0.515 | 0.211 | 0.49x | 4.982x |
| linux / wasm | **0.925** | 0.442 | 0.067 | 0.478x | 13.87x |
| linux / wasm-gc | **0.71** | 0.709 | 0.226 | 0.999x | 3.143x |
| linux / js | 0.001 | 0.001 | **0.008** | 1.002x | 0.158x |
| macos / native | **0.725*** | 0.616* | 0.223* | 0.849x* | 3.244x* |
| macos / wasm | **0.552*** | 0.159 | 0.037* | 0.288x* | 14.877x* |
| macos / wasm-gc | 0.572 | **0.573** | 0.175 | 1.003x | 3.268x |
| macos / js | 0.001* | 0.001* | **0.007** | 1.199x* | 0.141x* |
| windows / native | **0.897** | 0.336 | 0.148 | 0.375x | 6.052x |
| windows / wasm | **0.965** | 0.28 | 0.062 | 0.29x | 15.489x |
| windows / wasm-gc | 0.675 | **0.681** | 0.219 | 1.009x | 3.103x |
| windows / js | 0.001* | 0.001 | **0.007** | 1.07x* | 0.176x |

## BLAKE2b hash-keyed, 4096 input bytes (offset 0, len=32, key=32B) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **1.002** | 0.491 | 0.2 | 0.49x | 5.015x |
| linux / wasm | **0.855** | 0.419 | 0.063 | 0.489x | 13.609x |
| linux / wasm-gc | **0.679** | 0.678 | 0.217 | 0.999x | 3.132x |
| linux / js | 0.001 | 0.001 | **0.008** | 0.999x | 0.162x |
| macos / native | **0.587*** | 0.555* | 0.245* | 0.945x* | 2.397x* |
| macos / wasm | **0.45*** | 0.153 | 0.038 | 0.339x* | 11.716x* |
| macos / wasm-gc | 0.489* | **0.541** | 0.154* | 1.106x* | 3.514x* |
| macos / js | 0.001 | 0.001* | **0.007*** | 0.914x* | 0.154x* |
| windows / native | **0.837** | 0.328 | 0.143 | 0.392x | 5.84x |
| windows / wasm | **0.877** | 0.264 | 0.061 | 0.301x | 14.332x |
| windows / wasm-gc | **0.645** | 0.638 | 0.21 | 0.989x | 3.08x |
| windows / js | 0.001 | 0.001* | **0.007*** | 0.954x* | 0.185x* |

## BLAKE2b hash-len32, 4096 input bytes (offset 0, len=32, key=0B) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **1.035** | 0.507 | 0.205 | 0.49x | 5.039x |
| linux / wasm | **0.903** | 0.432 | 0.065 | 0.479x | 13.987x |
| linux / wasm-gc | **0.7** | 0.698 | 0.221 | 0.997x | 3.168x |
| linux / js | 0.001 | 0.001 | **0.008** | 0.997x | 0.161x |
| macos / native | 0.461* | **0.545*** | 0.197* | 1.182x* | 2.763x* |
| macos / wasm | **0.515** | 0.17* | 0.048* | 0.33x* | 10.667x* |
| macos / wasm-gc | **0.509*** | 0.418* | 0.164 | 0.821x* | 3.101x* |
| macos / js | 0.001 | 0.001 | **0.007** | 1.06x | 0.151x |
| windows / native | **0.873** | 0.336 | 0.146 | 0.385x | 5.98x |
| windows / wasm | **0.928** | 0.277 | 0.062 | 0.299x | 14.872x |
| windows / wasm-gc | **0.671** | 0.662 | 0.218 | 0.986x | 3.084x |
| windows / js | 0.001* | 0.001* | **0.007*** | 1.05x* | 0.174x* |

## streaming BLAKE2b stream-64k 65536 bytes in 4096-byte writes (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **1.047** | 0.512 | 0.207 | 0.489x | 5.063x |
| linux / wasm | **0.93** | 0.445 | 0.066 | 0.478x | 14.033x |
| linux / wasm-gc | 0.708 | **0.71** | 0.225 | 1.003x | 3.153x |
| linux / js | 0.001 | 0.001 | **0.008** | 1.003x | 0.16x |
| macos / native | 0.541* | **0.545** | 0.229* | 1.008x* | 2.379x* |
| macos / wasm | **0.508*** | 0.167* | 0.058 | 0.33x* | 8.713x* |
| macos / wasm-gc | **0.449*** | 0.346* | 0.143* | 0.771x* | 3.134x* |
| macos / js | 0.001 | 0.001 | **0.008** | 0.995x | 0.147x |
| windows / native | **0.912** | 0.346 | 0.151 | 0.38x | 6.041x |
| windows / wasm | **0.991** | 0.281 | 0.063 | 0.284x | 15.618x |
| windows / wasm-gc | **0.695** | 0.687 | 0.222 | 0.989x | 3.129x |
| windows / js | 0.001* | 0.001* | **0.006*** | 0.99x* | 0.179x* |

## streaming BLAKE2b stream-1m 1048576 bytes in 4096-byte writes (GiB/s) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **1.047** | 0.513 | 0.208 | 0.49x | 5.032x |
| linux / wasm | **0.929** | 0.447 | 0.067 | 0.481x | 13.919x |
| linux / wasm-gc | 0.711 | **0.712** | 0.226 | 1.002x | 3.147x |
| linux / js | 0.001 | 0.001 | **0.008** | 1.003x | 0.162x |
| macos / native | **0.606** | 0.545 | 0.208* | 0.899x | 2.906x* |
| macos / wasm | **0.641*** | 0.2* | 0.055* | 0.312x* | 11.65x* |
| macos / wasm-gc | 0.568* | **0.582** | 0.185 | 1.026x* | 3.14x |
| macos / js | 0.001 | 0.001* | **0.008** | 0.977x* | 0.135x |
| windows / native | **0.915** | 0.348 | 0.152 | 0.381x | 6.014x |
| windows / wasm | **1.002** | 0.29 | 0.064 | 0.29x | 15.647x |
| windows / wasm-gc | 0.691 | **0.691** | 0.221 | 1x | 3.122x |
| windows / js | 0.001 | 0.001 | **0.007** | 1.081x | 0.168x |

## Interpretation and bottleneck notes

Ratios are 3-OS medians of unrounded mean-time ratios; `SIMD speedup` = `own-scalar` time / `own-simd` time and `best-ours vs mooncrypt` = `mooncrypt` time / best `own-*` time (**above 1 = ours/SIMD faster**). Per-OS spreads are cited where ARM64 macOS (`Apple M1`) differs markedly from x86-64 runners. Roughly 16-36% of cases per backend have CV >= 5% (`*` in tables); the large effects below (2-14x) are consistent and far exceed that noise.

**Strong cases against `mooncrypt` (and why).** `own-scalar` beats `mooncrypt` on `native` (median **5.0x** on >=1 KiB, **4.31x** at 64 B, **~5.0x** across stream sizes; per-OS native medians on `hash-bulk` are Linux 5.02x, macOS 3.12x, Windows 6.30x), on `wasm` by **~14x median** (`13.6-14.9x` on >=1 KiB, `8.86x` at 64 B; per-OS ~`13.7-15.2x` on `hash-bulk`), and on `wasm-gc` by **~3.1x** (`2.98-3.26x`). SIMD speedup is *negative* here, so the wins come from scalar code generation and allocation layout, not vector math: `mooncrypt` `compress64` keeps `v` and `m` in heap `FixedArray` arrays indexed through a `sigma` table on every `g64` call and serializes digests through an `Array[Byte]` push loop, while our `own-scalar` keeps all 16 message words and 16 state words in local `UInt64` SSA variables with straight-line unrolled rounds and constant-shift rotates that compile to hardware `ror` (inspected native release machine code has 0 function calls inside the block loop) and zero-copy `FixedArray` digest return. Our `own-simd` (real `i64x2` kernel on `native` and `wasm`) still beats `mooncrypt` on `native` by **2.42x on `hash-bulk` / 2.94x on `hash-short` / 2.29x on `hash-keyed`**, on `wasm` by **4.40x / 4.55x / 4.31x**, and on `wasm-gc` by **3.10-3.13x**. `wasm-gc` (`SIMD/sc` ~1.00, scalar fallback) is still **~3.1x faster than `mooncrypt`**.

**Weak case 1: the portable `i64x2` SIMD kernel is SLOWER than our own scalar kernel on both `native` and `wasm`.** `SIMD speedup` medians on >=1 KiB bulk/mid workloads are **~0.49x on native** (`hash-bulk` Linux **0.49x**, Windows **0.37x**, macOS ARM64 **0.77x**  -  i.e. SIMD takes ~2.0x Linux, ~2.7x Windows, ~1.3x macOS scalar time) and **~0.29-0.36x on `wasm`** (per-OS `hash-bulk` `wasm` **0.48 / 0.31 / 0.29** on Linux/macOS/Windows  -  SIMD takes ~2-3.4x scalar time); keyed hashing and 32-byte digest length (`hash-keyed`, `hash-len32`) show the same ratio (`0.47-0.49` native, `0.31-0.34` `wasm`). Root causes, verified in code and lowering:
1. **No hardware 64-bit vector rotate in portable SIMD128/SSE2:** scalar `UInt64` rotate compiles to a single `ror` on x86-64 (and single `i64.rotr` in Wasm), whereas each `i64x2` rotate lowers to two vector shifts plus `v128_or_` (3 vector instructions and port pressure per rotate, 4 rotates per `G` step = 12 vector ops before adds/XORs).
2. **Diagonal lane permutation overhead:** BLAKE2's diagonal step requires rotating lanes between register pairs; on SSE2 without SSSE3 byte shuffles this uses `extract_lane`/`splat`/`replace_lane` sequences, and on `wasm` `i8x16.shuffle` pairs plus inverse `c`-register permutes add instructions on top of the mixing ops.
3. **Serial block chaining limits SIMD parallelism to 2 `G` functions per step:** a single stream cannot compress independent blocks in parallel lanes, and `mooncrypt`-style scalar comparisons are already very fast in our unrolled scalar code  -  so `own-simd` never beats `own-scalar` on native or `wasm` (`wasm` gap is largest because scalar Wasm `i64.rotr` + linear-memory schedule already runs extremely well). Since `simd=true` is an explicit user request for the vector path and README documents that it executes `V128` kernels on `native`/`wasm`, the public `simd` flag continues to execute the real vector kernel rather than silently substituting scalar; callers choosing defaults on native/`wasm` should note `simd=false` is measurably faster for this port.

**Weak case 2: on `js` we are ~5-6x SLOWER than `mooncrypt` on every benchmark workload.** `best-ours vs mooncrypt` medians on `js` are **0.16-0.19x** for >=1 KiB inputs (ours takes ~5.3-6.2x `mooncrypt` time) and **0.23x** at 64 B (`hash-short`), with `SIMD/sc` ~1.0 (`0.94-1.07x`, small variations are noise) because both `simd` settings use the scalar path on `js`. On CI `js`, `hash-bulk` (1 MiB) takes **750 ms** (Linux `own-scalar`, `own-simd` 751 ms) / **1,088 ms** (macOS) / **761 ms** (Windows) versus `mooncrypt` **119 / 160 / 136 ms**, while our identical scalar algorithm on `wasm-gc` takes **1.37-1.72 ms** per MiB (~500-700x faster than our JS scalar path!). Root cause is verified in the generated release JS bundle: `UInt64` maps to JavaScript `BigInt` (every `+`, `^`, `>>`, `<<` allocates heap BigInt objects), and our fully unrolled `compress_block_scalar` compiles to a **104,138-character, 1,190-line straight-line JS function containing 1,180 `let` bindings** (BigInt temporaries), compared with `mooncrypt` `compress64` at **~4.6-4.8 KB and ~39 `let` bindings** in a compact 12-iteration loop. A single function with ~1,180 live BigInt bindings cannot be register-allocated (causing heavy stack-slot spills and pointer-tracking GC pressure across thousands of BigInt allocations) and produces bytecode far beyond V8's default optimization bytecode-size budget (~60 KB), so V8 runs the block compressor in its baseline interpreter without TurboFan loop/escape optimization; `mooncrypt`'s small loop function is TurboFan-compiled and keeps only a few live BigInt pointers per iteration. Linear-memory Wasm (`wasm`) and Wasm-GC avoid JS BigInt entirely (native `i64` machine arithmetic), which is why the same MoonBit scalar source is 5-14x faster than `mooncrypt` there but ~6x slower on `js`.

## Runners

- linux · Intel(R) Xeon(R) 6975P-C (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · AMD EPYC 9V45 96-Core Processor                 (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
