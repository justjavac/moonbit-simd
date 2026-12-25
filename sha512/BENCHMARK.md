# SHA-512 hashing benchmarks (RustCrypto sha2 0.11.3 port)

Attempt 1 of [CI run 51723055449](https://github.com/justjavac/moonbit-simd/actions/runs/51723055449) measured [1e3deb5](https://github.com/justjavac/moonbit-simd/commit/1e3deb5cf2f1bd126645176ae8787510bf4b91ae). Three systems, four backends, and 36 cases per backend (**432 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

Ports **SHA-512 only** (FIPS 180-4: 128-byte blocks, 80 rounds, 112-byte padding threshold, 128-bit big-endian bit length; no SHA-384/512-t and no SHA-NI hardware path) after RustCrypto `sha2` 0.11.3 `sha512/wasm32_simd128.rs` two-lane `i64x2` schedule layout on `V128` plus scalar `UInt64` rounds on extracted schedule lanes on `native` and `wasm` when `simd=true`, and straight-line scalar `UInt64` rounds when `simd=false` or on `wasm-gc`/`js`. Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`), and `mooncrypt` (`moonbitstack/mooncrypt/hash/sha2@0.5.2` with explicit `kind=Sha512` on every call because default is `Sha256`). One-shot `hash-*` passes identical borrowed `BytesView` slices (offsets `0` or `1`) and allocates fresh 64-byte digests inside timing (`hash-empty` and `hash-128` in ns, others in `GiB/s`). `stream-*` pre-slices chunks outside timing and inside each timed callback constructs a fresh hasher for all three labels, writes all chunks, and calls non-consuming `digest()`/`finish()`, kept via a dedicated `@bench` keep sink. All benchmark cases verify against offline Python `hashlib.sha512` digests in `verify()` outside timing. Snapshot provenance: all three OS records in this report come from one complete single-library workflow_dispatch run 51723055449 (run_id 51723055449 shown above), run_attempt 1, source_commit 1e3deb5cf2f1bd126645176ae8787510bf4b91ae, with Measure (linux/macos/windows) and Generate module reports all success. The five batch-6 modules were measured in separate per-module CI runs to stay within runner queue limits, so run_id differs across the five modules while each module's own snapshot is internally one run, one attempt, one commit.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input view byte length for one-shot hash-* cases and total byte count across all pre-sliced write chunks for stream-* cases. `param` means: input view byte offset in backing Bytes (0 or 1) for hash-* cases; pre-sliced write chunk byte size (1024, 4096, 16384, or 128) for stream-* cases.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **SHA-512 hash-empty, 0 input bytes (offset 0, ns)** (`0:0`): median SIMD speedup **1.285x** (range 0.942–1.423x); median best-ours vs fastest comparison **1.432x** (range 0.352–2.504x)
- **SHA-512 hash-128, 128 input bytes (one block, offset 0, ns)** (`128:0`): median SIMD speedup **1.088x** (range 0.91–1.387x); median best-ours vs fastest comparison **1.292x** (range 0.343–2.498x)
- **SHA-512 hash-64k, 65536 input bytes (offset 0)** (`65536:0`): median SIMD speedup **1.068x** (range 0.853–1.695x); median best-ours vs fastest comparison **1.397x** (range 0.335–2.828x)
- **SHA-512 hash-1m, 1048576 input bytes (offset 0)** (`1048576:0`): median SIMD speedup **1.084x** (range 0.872–1.526x); median best-ours vs fastest comparison **1.445x** (range 0.215–2.827x)
- **SHA-512 streaming on 1048576 bytes in 16384-byte writes** (`1048576:16384`): median SIMD speedup **1.077x** (range 0.955–1.477x); median best-ours vs fastest comparison **1.336x** (range 0.315–2.813x)
- **SHA-512 streaming on 65536 bytes in 128-byte writes** (`65536:128`): median SIMD speedup **1.125x** (range 0.921–1.54x); median best-ours vs fastest comparison **1.214x** (range 0.337–2.497x)

## SHA-512 hash-empty, 0 input bytes (offset 0, ns) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 322.046 | **235.554** | 589.775 | 1.367x | 2.504x |
| linux / wasm | 1137.801 | **873.377** | 1543.196 | 1.303x | 1.767x |
| linux / wasm-gc | 849.787 | 851.893 | **669.151** | 0.998x | 0.787x |
| linux / js | 93157.219* | 74258.97 | **30954.394** | 1.254x* | 0.417x |
| macos / native | 582.467* | **409.24*** | 820.319* | 1.423x* | 2.004x* |
| macos / wasm | 1288.819 | **1008.217** | 1963.493 | 1.278x | 1.947x |
| macos / wasm-gc | 1253.598* | **1102.769*** | 1208.866* | 1.137x* | 1.096x* |
| macos / js | 88379.745* | 64605.274 | **26513.495*** | 1.368x* | 0.41x* |
| windows / native | 697.301 | **646.55** | 1397.443 | 1.078x | 2.161x |
| windows / wasm | 1380.454 | **1018.903** | 1988.865 | 1.355x | 1.952x |
| windows / wasm-gc | 1062.508 | 1127.642* | **955.012*** | 0.942x* | 0.899x* |
| windows / js | 163173.919* | 126264.331* | **44488.137*** | 1.292x* | 0.352x* |

## SHA-512 hash-128, 128 input bytes (one block, offset 0, ns) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 595.903 | **429.647** | 1073.125 | 1.387x | 2.498x |
| linux / wasm | 2113.447 | **1670.791** | 2946.223 | 1.265x | 1.763x |
| linux / wasm-gc | 1622.065 | 1624.447 | **1199.592** | 0.999x | 0.74x |
| linux / js | 149610.493 | 150139.705 | **60811.56** | 0.996x | 0.406x |
| macos / native | 864.648* | **750.18*** | 1679.693* | 1.153x* | 2.239x* |
| macos / wasm | 2401.46* | **2116.49*** | 3449.844* | 1.135x* | 1.63x* |
| macos / wasm-gc | 2135.774* | 1937.891* | **1848.525*** | 1.102x* | 0.954x* |
| macos / js | 146861.51* | 142260.452 | **60909.418*** | 1.032x* | 0.428x* |
| windows / native | 1180.305 | **1098.661** | 2100.138 | 1.074x | 1.912x |
| windows / wasm | 2685.916* | **2012.736*** | 3866.497 | 1.334x* | 1.921x* |
| windows / wasm-gc | 2012.099 | 2047.624 | **1603.97** | 0.983x | 0.797x |
| windows / js | 235191.413 | 258332.848* | **80670.257** | 0.91x* | 0.343x |

## SHA-512 hash-64k, 65536 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.53 | **0.703** | 0.249 | 1.327x | 2.828x |
| linux / wasm | 0.135 | **0.171** | 0.082 | 1.266x | 2.09x |
| linux / wasm-gc | 0.16 | 0.16 | **0.219** | 0.999x | 0.73x |
| linux / js | 0.002 | 0.001 | **0.004*** | 0.991x | 0.38x* |
| macos / native | 0.229* | **0.388*** | 0.147* | 1.695x* | 2.644x* |
| macos / wasm | 0.128* | **0.171*** | 0.078* | 1.337x* | 2.195x* |
| macos / wasm-gc | 0.112* | 0.119* | **0.137** | 1.058x* | 0.867x* |
| macos / js | 0.001* | 0.001* | **0.004*** | 0.853x* | 0.36x* |
| windows / native | 0.307 | **0.331** | 0.172 | 1.077x | 1.928x |
| windows / wasm | 0.109* | **0.149*** | 0.066* | 1.367x* | 2.244x* |
| windows / wasm-gc | 0.124* | 0.121* | **0.168*** | 0.972x* | 0.739x* |
| windows / js | 0.001 | 0.001 | **0.003** | 0.997x | 0.335x |

## SHA-512 hash-1m, 1048576 input bytes (offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.531 | **0.704** | 0.249 | 1.326x | 2.827x |
| linux / wasm | 0.137 | **0.172** | 0.076 | 1.255x | 2.248x |
| linux / wasm-gc | 0.16 | 0.161 | **0.223** | 1.001x | 0.719x |
| linux / js | 0.001 | 0.001 | **0.004** | 0.999x | 0.367x |
| macos / native | 0.306* | **0.426** | 0.161* | 1.393x* | 2.652x* |
| macos / wasm | 0.109* | **0.167*** | 0.063* | 1.526x* | 2.647x* |
| macos / wasm-gc | 0.133* | 0.116 | **0.134*** | 0.872x* | 0.995x* |
| macos / js | 0.001* | 0.001* | **0.005*** | 1.102x* | 0.215x* |
| windows / native | 0.304 | **0.324** | 0.171 | 1.067x | 1.894x |
| windows / wasm | 0.11* | **0.164** | 0.071 | 1.484x* | 2.32x |
| windows / wasm-gc | 0.119* | 0.124* | **0.156*** | 1.047x* | 0.797x* |
| windows / js | 0.001 | 0.001 | **0.003** | 1.004x | 0.331x |

## SHA-512 streaming on 1048576 bytes in 16384-byte writes (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.531 | **0.702** | 0.25 | 1.322x | 2.813x |
| linux / wasm | 0.137 | **0.188** | 0.084 | 1.367x | 2.244x |
| linux / wasm-gc | 0.16 | 0.16 | **0.223** | 1x | 0.717x |
| linux / js | 0.002 | 0.001 | **0.004** | 0.98x | 0.372x |
| macos / native | 0.312 | **0.414** | 0.156* | 1.326x | 2.647x* |
| macos / wasm | 0.11* | **0.162*** | 0.076 | 1.477x* | 2.123x* |
| macos / wasm-gc | 0.114* | 0.118* | **0.151*** | 1.038x* | 0.784x* |
| macos / js | 0.001* | 0.001* | **0.004** | 0.955x* | 0.315x* |
| windows / native | 0.299 | **0.324** | 0.171 | 1.08x | 1.888x |
| windows / wasm | 0.116 | **0.167** | 0.071 | 1.439x | 2.358x |
| windows / wasm-gc | 0.119* | 0.128* | **0.164*** | 1.074x* | 0.781x* |
| windows / js | 0.001 | 0.001 | **0.003** | 0.998x | 0.339x |

## SHA-512 streaming on 65536 bytes in 128-byte writes (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 0.467 | **0.617** | 0.247 | 1.321x | 2.497x |
| linux / wasm | 0.125 | **0.172** | 0.083 | 1.368x | 2.067x |
| linux / wasm-gc | 0.154 | 0.154 | **0.222** | 1.001x | 0.694x |
| linux / js | 0.002 | 0.002 | **0.004** | 0.996x | 0.37x |
| macos / native | 0.28* | **0.382*** | 0.162 | 1.366x* | 2.354x* |
| macos / wasm | 0.095* | **0.147** | 0.081 | 1.54x* | 1.813x |
| macos / wasm-gc | 0.111* | 0.103* | **0.122*** | 0.921x* | 0.911x* |
| macos / js | 0.001* | 0.001 | **0.004*** | 1.174x* | 0.368x* |
| windows / native | 0.241 | **0.259** | 0.171 | 1.076x | 1.516x |
| windows / wasm | 0.106 | **0.148** | 0.072 | 1.392x | 2.068x |
| windows / wasm-gc | 0.116* | 0.112* | **0.163*** | 0.967x* | 0.711x* |
| windows / js | 0.001 | 0.001 | **0.003** | 1.003x | 0.337x |

## Interpretation and bottleneck notes

Ratios are 3-OS medians of unrounded mean-time ratios (`SIMD/scalar` = `own-scalar` / `own-simd` time; `best-ours vs mooncrypt` = `mooncrypt` time / best `own-*` time, **above 1 = ours/SIMD faster**). CV >= 5% appears on 29/108 native, 44/108 wasm, 62/108 wasm-gc, and 37/108 js summaries (mostly macOS VM and tiny cases; Linux `wasm-gc` bulk CV is 0.2-0.4% and cited explicitly below).

**Strong on `native` and `wasm` (both vs our scalar and vs `mooncrypt`).**
- **`SIMD/scalar` on bulk**: `native` medians **1.27-1.33x** (`hash-64k`/`hash-1m` 1.33x `[1.33, 1.39, 1.07]` Linux/macOS/Windows; `stream-1m` 1.32x), `wasm` medians **1.26-1.53x** on `hash-*` and **1.36-1.46x** on `stream-*` (`hash-1m` 1.48x wasm). Windows x86 native gains are smaller (~1.05-1.10x) than Linux x86 (~1.33x) and macOS ARM64 (~1.33-1.70x). Even `hash-empty` (one padded 128-byte block compressed) and `hash-128` (two blocks) show real native SIMD schedule gains of **1.37x / 1.15x** (Linux `hash-empty` 235.6 vs 322.0 ns, CV 0.2%/0.3%).
- **`best-ours vs mooncrypt`**: `native` **2.16-2.76x** across all groups (`hash-1m` **2.65x** median; Linux `own-simd` 1386.4 us = ~0.70 GiB/s vs `mooncrypt` 3919.3 us = ~0.25 GiB/s; macOS 2291.8 vs 6077.4 us) and `wasm` **1.76-2.36x** (`hash-1m` 2.32x; Linux 5681.4 vs 12770.1 us). Our scalar alone already beats `mooncrypt` by **1.72-2.05x** on native (`sc_vs_ref`). Why: we compress full blocks directly from input backing with intrinsic big-endian loads, one reused schedule per `hash`, and local `a..h` `UInt64` registers (native block loop verified 0 `call` and 0 `pshufb` in COFF disassembly). The SIMD path vectorizes only the schedule (`W+K` `i64x2` pairs; `wbuf` store/load permute on native SSE2 with no SSSE3 byte shuffle, zero schedule memory traffic on `wasm`) and then runs 80 serial scalar rounds. In contrast `mooncrypt` `hash` builds a `Hasher`, **byte-copies every block into `s.buf`**, allocates a **fresh 80-word `FixedArray[UInt64]` `w` per block** inside `wide_block`, and serializes `finish` through `Array[Byte]` `.push` + `.to_owned()`.

**Weak cases (notable performance gaps, with measured root causes).**
1. **`js` trails `mooncrypt` badly: `best-ours` is only `0.33-0.41x` (i.e., ~2.4-3x slower than `mooncrypt`) on every group** (`hash-*`/`stream-*` 0.33-0.37x, `hash-empty`/`hash-128` 0.41x). Both labels run our scalar kernel on `js`. Three code-generation facts verified on the compiled JS explain it:
   - **V8 never TurboFan-optimizes our compression function**: the generated JS function `compress_scalar_blocks` measures **90,884 bytes of V8 bytecode** (`node --print-bytecode` on extracted function body; 83,428 chars of JS source), exceeding V8's default `--max-optimized-bytecode-size` limit of **61,440 bytes** (confirmed via `node --v8-options`). `mooncrypt` `wide__block` is a compact 80-iteration loop (6,221 chars JS source) well below the limit.
   - Our `sig0`/`sig1`/`sum0`/`sum1` helpers remain **non-inlined JS function calls** with nested `BigInt.asUintN(64, ...)` chains, adding per-call overhead on every BigInt `UInt64` step.
   - Block loads lower to **`$bytes_dataview(data).getBigUint64(...)`** DataView builtin calls (16 per block; `bytes_dataview` caches the `DataView` on the `Bytes` object so it does not allocate a new `DataView` each time, but still crosses builtin calls per word), whereas `mooncrypt` reads `data[j+b]` `Uint8Array` elements directly.
   - Absolute CI `hash-1m` `js` times are **651.6 / 901.7 / 948.6 ms** per MiB for ours (Linux/macOS/Windows) vs **238.9 / 193.9 / 314.3 ms** for `mooncrypt` - both are very slow BigInt SHA-512 paths, but ours runs unoptimized. On `js` `hash-empty` `SIMD/scalar` median `1.29` is calibration noise (`own-scalar` CV 17-27% vs `own-simd` 0.3-9% on identical scalar code; `hash-128` `js` `SIMD/scalar` is 1.00 at CV <1%).
2. **`wasm-gc` also trails `mooncrypt`: `best-ours` `0.71-0.90x` medians** (`hash`/`stream` bulk **0.71-0.80x**, `hash-empty` `0.90x`; `SIMD/scalar` ~1.0 since both run scalar). Linux has very low CV here (0.2-0.4%), confirming a real slowdown: `hash-1m` ours **6091.4 us vs `mooncrypt` 4373.7 us** (`0.72x`), `hash-64k` 382.0 vs 278.9 us. Inspecting release `wasm-gc` `.wasm` binaries shows our `compress_scalar_blocks` body is **20,030 bytes with 192 static `call` instructions** because `wasm-gc` moonc keeps `sig0`, `sig1`, `sum0`, `sum1` as **separate non-inlined Wasm functions** (present as distinct entries in the module name section), executing ~192 Wasm function calls per 128-byte block. `mooncrypt` `wide__block` is only **861 bytes with 0 `call` instructions** (rotates inlined inside one compact loop). On `wasm-gc` `UInt64` is native `i64`, so ~192 out-of-line calls per block and a 20 KB unrolled body outweigh `mooncrypt`'s byte-by-byte `s.buf` copies and per-block `w` allocations.
3. Practical recommendation: `sha512` is strong on `native` (2.2-2.8x faster than `mooncrypt`, SIMD 1.27-1.33x over scalar) and `wasm` (1.8-2.4x faster than `mooncrypt`); on `js` and `wasm-gc` `mooncrypt`'s small loop-based kernel is faster for this release (`simd` flag makes no difference there). Keeping `simd=false` on `native`/`wasm` is slower than `simd=true`, and on `js`/`wasm-gc` both settings are identical.

## Runners

- linux · AMD EPYC 9V74 80-Core Processor (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · AMD EPYC 7763 64-Core Processor                 (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
