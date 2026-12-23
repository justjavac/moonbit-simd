# SwissTable hash map benchmarks (hashbrown 0.17.2 port)

**Local measurements — not a CI snapshot.** Host OS `windows` (13th Gen Intel(R) Core(TM) i7-13650HX, AMD64), Node v26.13.1, forward order, backends measured locally only. The full published snapshot uses one GitHub Actions run across three systems and four backends.

All labels use `Int` (`own-*` and `core` key type `Int32`/`Int`), prebuilt `String` keys for `str-*` (no string construction inside timed callbacks), and prebuilt `BenchCollKey` (`hash = id % 16`, only 16 distinct hashes over 1024 distinct keys) for `collide-*`. Lookup cases build maps outside timing and time one `get` or `contains` call (core `@bench` repeats closures many times per batch, so steady-state per-call latency is measured). Build and `int-mixed` cases construct a fresh map inside every timed callback with capacity hint `n`, insert the prepared `n` pairs (and remove `n/4` for `int-mixed`), and keep the map via `bench.keep`. Both our map at 7/8 growth budget and core at 50% load policy allocate `2N` buckets for the power-of-two `N` values used here, so neither grows during the `N` timed inserts. Units are nanoseconds per timed callback invocation (not throughput in GiB/s).

Each table shows the named workload at case suffix `<size>:<param>`. `size` means: key count N (map cardinality of prebuilt maps for lookup cases; number of inserted keys for build/mixed cases — `int-mixed` removes N/4 keys after inserting N). `param` means: fixed placeholder 0 for all cases; the scenario (key type, collision pattern, operation) is encoded in the workload label.

**Speedups:** `SIMD speedup` = scalar mean / SIMD-request mean; `Best ours vs ref` = fastest reference mean / fastest shown `ours` mean. Ratios use unrounded latencies within each OS/backend: above 1 is faster, below 1 is slower. `*` marks CV >= 5% in either measurement. The best measured path can differ from automatic dispatch; a SIMD request can use scalar fallback.

## Summary ratios across measured runner/backends

Ratios below use unrounded mean latencies within each OS/backend: values above 1 mean ours is faster. `SIMD speedup` is scalar mean / SIMD-request mean; `best-ours vs fastest comparison` compares the fastest `own-*` label against the fastest non-`own` label shown for that workload. Ranges are min–max across runner/backends and `*` in tables marks CV >= 5%.

- **int-hit (N 64 keys, ns per operation/call)** (`64:0`): median SIMD speedup **1.005x** (range 0.931–1.278x); median best-ours vs fastest comparison **0.676x** (range 0.604–0.854x)
- **int-miss (N 16384 keys, ns per operation/call)** (`16384:0`): median SIMD speedup **1.207x** (range 0.92–2.012x); median best-ours vs fastest comparison **0.565x** (range 0.335–1.001x)
- **int-contains (N 16384 keys, ns per operation/call)** (`16384:0`): median SIMD speedup **1.063x** (range 0.974–1.478x); median best-ours vs fastest comparison **0.797x** (range 0.646–0.955x)
- **int-build (N 64 keys, ns per operation/call)** (`64:0`): median SIMD speedup **1.111x** (range 0.945–1.76x); median best-ours vs fastest comparison **0.519x** (range 0.185–0.845x)
- **int-build (N 16384 keys, ns per operation/call)** (`16384:0`): median SIMD speedup **1.316x** (range 0.958–2.233x); median best-ours vs fastest comparison **0.612x** (range 0.168–1.034x)
- **collide-hit (N 1024 keys, ns per operation/call)** (`1024:0`): median SIMD speedup **1.073x** (range 0.96–1.493x); median best-ours vs fastest comparison **5.847x** (range 3.342–8.892x)
- **collide-build (N 1024 keys, ns per operation/call)** (`1024:0`): median SIMD speedup **1.109x** (range 0.925–1.673x); median best-ours vs fastest comparison **5.709x** (range 5.321–9.25x)
- **str-build (N 16384 keys, ns per operation/call)** (`16384:0`): median SIMD speedup **1.233x** (range 1.006–1.932x); median best-ours vs fastest comparison **0.718x** (range 0.297–1.001x)

## int-hit (N 64 keys, ns per operation/call) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 34.898* | 32.848 | **28.046** | 1.062x* | 0.854x |
| windows / wasm | 32.007* | 25.053* | **18.449** | 1.278x* | 0.736x* |
| windows / wasm-gc | 15.517* | 16.366 | **9.556** | 0.948x* | 0.616x* |
| windows / js | 19.82 | 21.292 | **11.969** | 0.931x | 0.604x |

## int-miss (N 16384 keys, ns per operation/call) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 41.518 | **31.046** | 31.081 | 1.337x | 1.001x |
| windows / wasm | 48.262* | 23.986 | **17.232*** | 2.012x* | 0.718x* |
| windows / wasm-gc | 22.162* | 24.097 | **9.138** | 0.92x* | 0.412x* |
| windows / js | 35.53* | 33.024 | **11.074** | 1.076x* | 0.335x |

## int-contains (N 16384 keys, ns per operation/call) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 35.67 | 32.144 | **29.774** | 1.11x | 0.926x |
| windows / wasm | 33.242* | 22.485 | **21.463** | 1.478x* | 0.955x |
| windows / wasm-gc | 16.689 | 17.14* | **11.131*** | 0.974x* | 0.667x* |
| windows / js | 18.363 | 18.065 | **11.675** | 1.016x | 0.646x |

## int-build (N 64 keys, ns per operation/call) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 3169.783 | 2689.893 | **2272.48** | 1.178x | 0.845x |
| windows / wasm | 4433.36 | 2518.29 | **2012.042** | 1.76x | 0.799x |
| windows / wasm-gc | 2322.687 | 2457.493* | **429.052** | 0.945x* | 0.185x |
| windows / js | 3441.862* | 3300.506* | **789.35*** | 1.043x* | 0.239x* |

## int-build (N 16384 keys, ns per operation/call) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 1634645.189 | **732070.456** | 756808.16 | 2.233x | 1.034x |
| windows / wasm | 1376646.946 | **869465.642** | 878541.586 | 1.583x | 1.01x |
| windows / wasm-gc | 1704423.767* | 1626657.565 | **273755.597*** | 1.048x* | 0.168x* |
| windows / js | 1795939.455* | 1875112.555* | **383111.162** | 0.958x* | 0.213x* |

## collide-hit (N 1024 keys, ns per operation/call) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 58.223 | **50.882** | 296.927 | 1.144x | 5.836x |
| windows / wasm | 85.545 | **57.315** | 509.625 | 1.493x | 8.892x |
| windows / wasm-gc | 57.218 | **57.064*** | 190.711 | 1.003x* | 3.342x* |
| windows / js | **64.391*** | 67.078 | 377.231* | 0.96x* | 5.858x* |

## collide-build (N 1024 keys, ns per operation/call) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 95324.527 | **81593.307** | 479101.423 | 1.168x | 5.872x |
| windows / wasm | 156132.009 | **93302.415** | 863046.996 | 1.673x | 9.25x |
| windows / wasm-gc | **99983.789*** | 108115.707* | 532026.675* | 0.925x* | 5.321x* |
| windows / js | 135339.77* | **128905.248** | 714995.181* | 1.05x* | 5.547x* |

## str-build (N 16384 keys, ns per operation/call) (ns)

| OS / backend | own-scalar | own-simd | core | SIMD speedup | Best ours vs ref |
| --- | ---: | ---: | ---: | ---: | ---: |
| windows / native | 2281379.011* | **1180831.159*** | 1181634.765 | 1.932x* | 1.001x* |
| windows / wasm | 1880116.194 | 1296109.356 | **1290580.792** | 1.451x | 0.996x |
| windows / wasm-gc | 2076074.888 | 2063442.327 | **612887.342** | 1.006x | 0.297x |
| windows / js | 2374954.814 | 2339210.895 | **1031510.942*** | 1.015x | 0.441x* |

## Interpretation and bottleneck notes

Separate **SIMD group matching vs our own scalar group loop** (`own-simd` vs `own-scalar`) from **SwissTable layout vs core hash map** (`own-*` vs `core`): SIMD group matchers compute 16-bit `match_byte` and `match_empty_or_deleted` masks in a few vector instructions and beat our scalar 16-byte group loops most clearly when probes cross multiple groups (multi-group bulk inserts and larger-map miss scans), whereas on long chains of candidates sharing the same `h2` tag (`collide-*`) both paths execute the same `Eq` checks on candidates, so mask computation is a smaller share and ratios can be near 1. Against core `hashmap`, any win on `collide-*` or bulk builds comes from SwissTable's flat 1-byte tags, `(K, V)?` slots, triangular `probe_seq` cluster skipping, and avoiding linear-cluster shifts, not solely from vectors. **Why core can be faster or tied on uniform lookups and small builds:** core stores full 32-bit `hash` and probe sequence length (`psl`) inside one `Entry` object and compares full hashes with Robin Hood `i > entry.psl` miss termination, reaching `entry.key` and `entry.value` from the `Entry` pointer it already loaded; ours computes tag masks from `ctrl` and then chases a separate `slots` pointer into a heap `Some((k, v))` tuple and wraps hits in `Some(value)`. On small `N=64` builds most inserts land in group 0, so mask computation and mirror byte updates are fixed setup costs. On string builds, hashing and per-entry slot tuple allocation dilute group-matching differences. Rehash re-hashes live keys because only 7-bit tags are stored (core caches full hashes). Key types relying on MoonBit's default `Hash::hash` (those implementing only `hash_combine`, such as `Byte` or `Double`) allocate a `Hasher` per hash call on native; benchmark key types (`Int`, `String`, and `BenchCollKey`) all override `hash` with allocation-free implementations in both maps.

## Runners

- windows · 13th Gen Intel(R) Core(TM) i7-13650HX (AMD64) · Node v26.13.1

```text
moon 0.1.20261221 (d34308b 2026-12-21)
moonc v1.0.0-rc3+af7ca5108-nightly (2026-12-20)
moonrun 0.1.20261221 (d34308b 2026-12-21)
```
