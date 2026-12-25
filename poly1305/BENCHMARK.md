# Poly1305 message authentication code benchmarks (RustCrypto poly1305 0.9.1 port)

Attempt 1 of [CI run 51725126404](https://github.com/justjavac/moonbit-simd/actions/runs/51725126404) measured [1e3deb5](https://github.com/justjavac/moonbit-simd/commit/1e3deb5cf2f1bd126645176ae8787510bf4b91ae). Three systems, four backends, and 36 cases per backend (**432 measurements**). [Complete data](BENCHMARK-DATA.json) retains every unrounded statistic, byte/parameter length, command, timestamp, and dependency manifest.

Ports RFC 8439 **Poly1305 one-time MAC** (32-byte key clamped into `r`, 16-byte pad `s`, modulus `2^130 - 5`) following RustCrypto `poly1305` 0.9.1 four-lane polynomial state machine (`backend/simd.rs`) and 5x26-bit limb arithmetic. Labels are `own-scalar` (`simd=false`), `own-simd` (`simd=true`), and `mooncrypt` (`moonbitstack/mooncrypt/mac/poly1305@0.5.2`). Actual dispatch: `mac(key, view)` runs the scalar 5x26-bit `UInt64` limb kernel for `input.length() < 1024` on `native` and `< 128` on `wasm` even when `simd=true`, and uses the 4-lane `V128` limb kernel (`i32x4` limb vectors, `i64x2` unsigned extended multiplies, precomputed `R^1,R^2,R^3,R^4,R^8` multipliers) for bulk 64-byte groups above those thresholds on `native`/`wasm`; buffered `< 64` bytes and any final `< 16` partial block are absorbed scalarly on local copies inside non-consuming `digest()`. On `wasm-gc`/`js` both `simd` settings always use scalar limbs. `mac-*` passes a shared prebuilt 32-byte key and borrowed `BytesView` slices (`param` view offset 0 or 1), returning fresh 16-byte `Bytes` kept via a dedicated `@bench` keep sink (`mac-empty` and `mac-64` in ns, others in GiB/s of input bytes). `stream-*` pre-slices write chunks outside timing and inside each timed callback constructs a **fresh** `Poly1305` for all three labels, writes all pre-sliced chunks (including the 15-byte final chunk on `stream-unaligned-chunks`), and calls finalization **once** (`digest()` on local copies for ours vs `mooncrypt` consuming `finish()` once on its fresh instance). All outputs are verified outside timing against offline Python big-integer Poly1305 tags. Snapshot provenance: all three OS records in this report come from one complete single-library workflow_dispatch run 51725126404 (run_id 51725126404 shown above), run_attempt 1, source_commit 1e3deb5cf2f1bd126645176ae8787510bf4b91ae, with Measure (linux/macos/windows) and Generate module reports all success. The five batch-6 modules were measured in separate per-module CI runs to stay within runner queue limits, so run_id differs across the five modules while each module's own snapshot is internally one run, one attempt, one commit.

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: input view byte length for one-shot mac-* cases and total byte count across all pre-sliced write chunks (including the final short chunk) for stream-* cases. `param` means: input view byte offset in backing Bytes (0 or 1) for mac-* cases; target write chunk byte size (1024, 4096, 16384, 64, or 65  -  for stream-unaligned-chunks 65535-byte total gives 1008 full 65-byte chunks plus a final 15-byte chunk) for stream-* cases.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **Poly1305 one-shot MAC on 0 input bytes (32B key, offset 0)** (`0:0`): median SIMD speedup **0.993x** (range 0.559–1.059x); median best-ours vs fastest comparison **1.458x** (range 1.11–2.045x)
- **Poly1305 one-shot MAC on 64 input bytes (32B key, offset 0)** (`64:0`): median SIMD speedup **1.046x** (range 1–1.586x); median best-ours vs fastest comparison **1.702x** (range 1.289–4.038x)
- **Poly1305 one-shot MAC on 1024 input bytes (32B key, offset 0)** (`1024:0`): median SIMD speedup **1.095x** (range 0.963–2.196x); median best-ours vs fastest comparison **3.359x** (range 1.269–19.748x)
- **Poly1305 one-shot MAC on 65536 input bytes (32B key, offset 0)** (`65536:0`): median SIMD speedup **1.199x** (range 0.966–4.135x); median best-ours vs fastest comparison **4.617x** (range 1.265–46.381x)
- **Poly1305 one-shot MAC on 1048576 input bytes (32B key, offset 0)** (`1048576:0`): median SIMD speedup **1.228x** (range 0.92–4.024x); median best-ours vs fastest comparison **4.831x** (range 1.255–47.98x)
- **Poly1305 streaming MAC on 1048576 total bytes in 16384-byte writes** (`1048576:16384`): median SIMD speedup **1.243x** (range 0.966–4.33x); median best-ours vs fastest comparison **4.488x** (range 1.258–47.539x)
- **Poly1305 streaming MAC on 65535 total bytes in 65-byte target chunks (final 15-byte chunk)** (`65535:65`): median SIMD speedup **1.008x** (range 0.892–1.623x); median best-ours vs fastest comparison **3.107x** (range 1.51–14.263x)

## Poly1305 one-shot MAC on 0 input bytes (32B key, offset 0) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 100.721 | **100.314** | 138.996 | 1.004x | 1.386x |
| linux / wasm | 287.522 | **287.417** | 539.212 | 1x | 1.876x |
| linux / wasm-gc | 78.151 | **76.485** | 114.671 | 1.022x | 1.499x |
| linux / js | **1226.893** | 1236.849 | 1588.948 | 0.992x | 1.295x |
| macos / native | **162.898*** | 291.662* | 180.855* | 0.559x* | 1.11x* |
| macos / wasm | **472.019** | 496.016* | 675.994 | 0.952x* | 1.432x |
| macos / wasm-gc | **160.158*** | 177.601* | 237.553* | 0.902x* | 1.483x* |
| macos / js | 1112.289* | **1050.072*** | 2117.696* | 1.059x* | 2.017x* |
| windows / native | 466.773 | **464.844** | 586.025 | 1.004x | 1.261x |
| windows / wasm | **492.607*** | 525.571* | 1007.19* | 0.937x* | 2.045x* |
| windows / wasm-gc | **143.707** | 144.461 | 193.055 | 0.995x | 1.343x |
| windows / js | **1566.289** | 1583.427 | 2519.675 | 0.989x | 1.609x |

## Poly1305 one-shot MAC on 64 input bytes (32B key, offset 0) (ns)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 129.507 | **127.326** | 206.997 | 1.017x | 1.626x |
| linux / wasm | 336.825 | **321.727** | 1178.31 | 1.047x | 3.662x |
| linux / wasm-gc | **128.814** | 128.868 | 178.855 | 1x | 1.388x |
| linux / js | 2170.999 | **2078.84** | 3697.311 | 1.044x | 1.779x |
| macos / native | 232.074* | **188.843*** | 257.918* | 1.229x* | 1.366x* |
| macos / wasm | 601.005* | **521.04*** | 1380.732* | 1.153x* | 2.65x* |
| macos / wasm-gc | 328.906* | **207.408*** | 267.415* | 1.586x* | 1.289x* |
| macos / js | 2077.915* | **1815.691*** | 3410.535 | 1.144x* | 1.878x* |
| windows / native | 515.774 | **514.97** | 677.616 | 1.002x | 1.316x |
| windows / wasm | 842.392* | **537.743** | 2171.577 | 1.567x* | 4.038x |
| windows / wasm-gc | 231.946 | **231.337** | 315.775 | 1.003x | 1.365x |
| windows / js | 3217.943 | **3207.397** | 5943.192 | 1.003x | 1.853x |

## Poly1305 one-shot MAC on 1024 input bytes (32B key, offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 1.668 | **1.869** | 0.788 | 1.121x | 2.371x |
| linux / wasm | 1.096 | **1.312** | 0.104 | 1.198x | 12.569x |
| linux / wasm-gc | **1.141** | 1.139 | 0.87 | 0.998x | 1.313x |
| linux / js | **0.121** | 0.121 | 0.031 | 1x | 3.912x |
| macos / native | 0.958* | **2.103*** | 0.749* | 2.196x* | 2.806x* |
| macos / wasm | 0.688* | **1.275*** | 0.075* | 1.854x* | 16.885x* |
| macos / wasm-gc | 0.703* | **0.806*** | 0.636* | 1.147x* | 1.269x* |
| macos / js | **0.141** | 0.136* | 0.034 | 0.963x* | 4.117x |
| windows / native | 0.761 | **0.814** | 0.462 | 1.069x | 1.763x |
| windows / wasm | 0.707 | **0.904** | 0.046 | 1.278x | 19.748x |
| windows / wasm-gc | **0.661** | 0.658 | 0.493 | 0.996x | 1.341x |
| windows / js | **0.07** | 0.069 | 0.017* | 0.986x | 4.199x* |

## Poly1305 one-shot MAC on 65536 input bytes (32B key, offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 2.043 | **2.757** | 0.905 | 1.35x | 3.045x |
| linux / wasm | 1.647 | **2.605** | 0.116 | 1.582x | 22.395x |
| linux / wasm-gc | **1.256** | 1.255 | 0.993 | 0.999x | 1.265x |
| linux / js | **0.163** | 0.161 | 0.034 | 0.991x | 4.737x |
| macos / native | 1.162* | **4.508** | 0.924 | 3.881x* | 4.877x |
| macos / wasm | 0.812* | **3.36*** | 0.078* | 4.135x* | 42.951x* |
| macos / wasm-gc | 1.032* | **1.033*** | 0.707* | 1.001x* | 1.461x* |
| macos / js | **0.184*** | 0.179 | 0.036 | 0.976x* | 5.05x* |
| windows / native | 1.222 | **1.711** | 0.641 | 1.4x | 2.67x |
| windows / wasm | 1.096 | **2.264** | 0.049 | 2.066x | 46.381x |
| windows / wasm-gc | **0.736** | 0.711* | 0.547* | 0.966x* | 1.346x* |
| windows / js | 0.076* | **0.08*** | 0.018* | 1.048x* | 4.498x* |

## Poly1305 one-shot MAC on 1048576 input bytes (32B key, offset 0) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 2.054 | **2.781** | 0.905 | 1.354x | 3.072x |
| linux / wasm | 1.667 | **2.642** | 0.117 | 1.585x | 22.677x |
| linux / wasm-gc | **1.243** | 1.242 | 0.99 | 0.999x | 1.255x |
| linux / js | **0.165** | 0.163 | 0.031 | 0.992x | 5.236x |
| macos / native | 1.162* | **4.677** | 0.788* | 4.024x* | 5.932x* |
| macos / wasm | 0.887* | **3.189*** | 0.081* | 3.596x* | 39.135x* |
| macos / wasm-gc | 0.899* | **0.991*** | 0.72* | 1.102x* | 1.377x* |
| macos / js | **0.177** | 0.171 | 0.034 | 0.965x | 5.237x |
| windows / native | 1.233 | **1.752** | 0.641 | 1.422x | 2.733x |
| windows / wasm | 1.103 | **2.296** | 0.048 | 2.082x | 47.98x |
| windows / wasm-gc | **0.72*** | 0.662* | 0.538* | 0.92x* | 1.337x* |
| windows / js | **0.078*** | 0.076* | 0.018* | 0.977x* | 4.427x* |

## Poly1305 streaming MAC on 1048576 total bytes in 16384-byte writes (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | 2.038 | **2.764** | 0.904 | 1.356x | 3.058x |
| linux / wasm | 1.669 | **2.643** | 0.117 | 1.583x | 22.573x |
| linux / wasm-gc | 1.244 | **1.244** | 0.989 | 1x | 1.258x |
| linux / js | **0.164** | 0.163 | 0.032 | 0.998x | 5.175x |
| macos / native | 1.006* | **3.829*** | 0.781* | 3.806x* | 4.901x* |
| macos / wasm | 1.022 | **4.426** | 0.093 | 4.33x | 47.539x |
| macos / wasm-gc | 0.985* | **1.03*** | 0.682* | 1.046x* | 1.511x* |
| macos / js | **0.133*** | 0.128* | 0.03* | 0.966x* | 4.449x* |
| windows / native | 1.147* | **1.43*** | 0.627 | 1.247x* | 2.281x* |
| windows / wasm | 1.093 | **2.309** | 0.049 | 2.112x | 46.948x |
| windows / wasm-gc | 0.727* | **0.728** | 0.563* | 1.001x* | 1.293x* |
| windows / js | 0.064* | **0.079*** | 0.017* | 1.24x* | 4.528x* |

## Poly1305 streaming MAC on 65535 total bytes in 65-byte target chunks (final 15-byte chunk) (GiB/s)

| OS / backend | own-scalar | own-simd | mooncrypt | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| linux / native | **1.335** | 1.245 | 0.656 | 0.932x | 2.036x |
| linux / wasm | 0.949 | **1.003** | 0.094 | 1.057x | 10.695x |
| linux / wasm-gc | 0.952 | **0.952** | 0.625 | 1.001x | 1.524x |
| linux / js | 0.113 | **0.114** | 0.031 | 1.009x | 3.709x |
| macos / native | 0.956* | **1.551*** | 0.619* | 1.623x* | 2.505x* |
| macos / wasm | 0.851 | **0.929*** | 0.08* | 1.092x* | 11.686x* |
| macos / wasm-gc | **0.699*** | 0.666* | 0.422* | 0.952x* | 1.658x* |
| macos / js | **0.109*** | 0.098* | 0.023* | 0.892x* | 4.76x* |
| windows / native | **0.695** | 0.634 | 0.357 | 0.912x | 1.947x |
| windows / wasm | 0.501 | **0.617** | 0.043 | 1.232x | 14.263x |
| windows / wasm-gc | 0.545 | **0.549** | 0.364 | 1.007x | 1.51x |
| windows / js | 0.066* | **0.069*** | 0.017* | 1.052x* | 3.977x* |

## Interpretation and bottleneck notes

Ratios are 3-OS medians of unrounded mean-time ratios (`SIMD/scalar` = `own-scalar` / `own-simd` time; `best-ours vs mooncrypt` = `mooncrypt` time / best `own-*` time, **above 1 = ours/SIMD faster**). CV >= 5% affects 35/108 `native`, 34/108 `wasm`, 51/108 `wasm-gc`, and 51/108 `js` summaries (mostly tiny `ns` cases and macOS VM cases); Linux and Windows bulk ratios below have CV <= 0.5% (explicitly noted where higher).

**We beat `mooncrypt` on all 36 cases on all four backends** (12-group `best-ours` 3-OS medians span `1.26-3.07x` native, `1.88-46.95x` wasm, `1.23-1.52x` wasm-gc, `1.61-5.24x` js). The dominant cause on scalar and vector backends alike is avoiding `mooncrypt`'s per-block overhead: `mooncrypt` `write` slices `data[at:at + 16]` into a **fresh `BytesView` per 16-byte block** (65,536 slice objects per MiB), calls `Poly1305::block` per block with bounds-checked `h[i]`/`r[i]`/`s[i]` array accesses and `le32` byte loads through `BytesView`, and allocates arrays in `finish`. Our `scalar_absorb_full_blocks` keeps `h0..h4`, `r0..r4`, and `5*r` limbs in local `UInt64` registers and reads input via intrinsic `Bytes::unsafe_read_uint32_le` with zero per-block allocations or calls.

**Strong SIMD wins (`wasm` and Apple ARM64 `native` bulk).**
- On `wasm` bulk (>= 4 KiB and 4 KiB+ streams) `SIMD/scalar` medians are **1.71-2.11x** (`mac-1m` **2.08x** `[1.59, 3.60, 2.08]` per OS Linux 1.59 / macOS 3.60 / Windows 2.08, CV ~0.1-0.2% on Linux; `mac-64k` **2.07x**), reaching ~2.64 GiB/s on Linux `wasm` vs 1.67 GiB/s scalar (`mac-1m` 585.9 -> 369.6 us). Against `mooncrypt` on `wasm` `best-ours` is **28.85-42.95x** on 4 KiB-64 KiB and **46.95x** on `stream-1m` (`mac-1m` 39.14x median; even `own-scalar` wins ~14x via the allocation-free block loop above).
- On macOS `native` (Apple M1 NEON) `mac-1m` `SIMD/scalar` is **4.02x** (840.2 -> 208.8 us, 1.16 -> 4.68 GiB/s, CV 6.7%/2.7%), much larger than x86 native gains. Wasm SIMD128 has single-instruction `i64x2.extmul_low/high_i32x4_u` and cheap `i8x16.shuffle` transpose/narrow, and NEON has native `umull`/`umull2` wide multiplies. SSE2 x86 baseline lacks full 32x32->64 vector multiply (`pmuludq` only multiplies even lanes), so our SSE2 5x26 convolution needs extra `pshufd` lane moves and split multiplies (static disassembly probe of native loop body showed 100 `pmuludq` + 106 `paddq` sites), capping x86 native bulk `SIMD/scalar` at **~1.40-1.42x** on 64 KiB-1 MiB (`mac-1m` Linux 475.5 -> 351.1 us, CV 0.1%, 2.05 -> 2.78 GiB/s; Windows 792.3 -> 557.4 us, CV <= 0.5%). Native `best-ours vs mooncrypt` is **2.83-3.07x** on 4 KiB-1 MiB `mac` (`own-scalar` already 1.65-1.92x) and **~2.0x** on small-write streams.

**Weak / flat cases and their causes.**
1. **Tiny 64-byte writes on x86 native streaming are genuinely slower with `simd=true`.** `stream-small-chunks` (`param=64`) native `SIMD/scalar` is **0.82x on Linux** (34.26 us scalar vs 41.87 us SIMD, CV 0.3%/0.2%) and **0.80x on Windows** (61.42 vs 76.94 us; 3-OS median 0.82 with macOS opposite at 2.28 median and 5-10% CV). `stream-unaligned-chunks` (`param=65`, 65-byte writes) is **0.93x Linux / 0.91x Windows** native (Linux 45.71 vs 49.03 us, CV 0.2%/0.1%). Cause: on the SIMD streaming path each full 64-byte group calls `simd_consume_groups(..., nfull64=1)` separately - reloading all **20 `lanes` words** into five `V128` registers at function entry and extracting/storing all **20 lane words** back to `lanes` at exit per group. For 65-byte writes, every write also refills `buf` via `blit_from_bytes` and shifts the remainder. Our scalar write keeps limbs in registers and absorbs all full blocks of a write directly from `src` with no lane transpose. On `wasm` SIMD128 this transpose overhead is lower (`stream-small-chunks` Linux 1.02, Windows 1.13). Even at 0.82x of our scalar, `own-simd` still beats `mooncrypt` by ~2.03x on `stream-small-chunks`. Use `simd=false` for 64-65 byte native writes.
2. **Short-input scalar thresholds make `SIMD/scalar` ~= 1.0 by policy (and sub-us noise below threshold).** `mac` uses scalar limbs below 1024 B on native and below 128 B on `wasm`, so `mac-empty` and `mac-64` execute identical scalar work for `own-scalar` and `own-simd` on native (`SIMD/sc` ~1.0-1.02). Apparent `wasm` `mac-64` deviations (`1.15` median, `1.57` on Windows at 0.84 vs 0.54 us with 10.3% vs 2.4% CV) are fixed call/code-layout differences on sub-microsecond scalar calls, not vector work. Likewise `Poly1305` `simd=true` with `< 64` total buffered bytes never enters vector groups.
3. **Threshold-boundary and non-SIMD backends.** `mac-1k` (1024 B, just above native SIMD threshold) has modest native `SIMD/scalar` of only **1.12x Linux / 1.07x Windows** because key `R^k` precompute, lane init, and final lane merge fixed costs are amortized over only 16 groups. On `wasm-gc` and `js` `simd=true` runs scalar fallback: `SIMD/scalar` medians stay `0.99-1.02` on `wasm-gc`, and on `js` `1.0` on bulk with small spread on `stream-small-chunks` (`0.91` median amid 51/108 `js` CV>=5% cases). Still, `own-scalar` beats `mooncrypt` there (`best-ours` 1.23-1.52x `wasm-gc`, 3.98-5.24x `js` bulk; `js` uses `UInt64` BigInt limbs so absolute bulk throughput is far below native/`wasm`).

## Runners

- linux · Intel(R) Xeon(R) 6975P-C (x86_64) · Node v24.24.0 · ubuntu-latest 20261214.36.1
- macos · Apple M1 (Virtual) (arm64) · Node v24.24.0 · macos-latest 20261215.0569.1
- windows · AMD EPYC 9V74 80-Core Processor                 (AMD64) · Node v24.24.0 · windows-latest 20261213.340.1

```text
moon 0.1.20261223 (42d32e5 2026-12-23)
moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)
moonrun 0.1.20261223 (42d32e5 2026-12-23)
```
