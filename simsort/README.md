# justjavac/simsort

SIMD sorting networks and block merge sorting for `Int32` and `UInt32` in pure
MoonBit, adapted from C++ [`x86-simd-sort` v8.0](https://github.com/intel/x86-simd-sort)
(pinned revision [`8a7208187d99f0cb67e38c57ab1c7c85aad07aca`](https://github.com/intel/x86-simd-sort/tree/8a7208187d99f0cb67e38c57ab1c7c85aad07aca)).
Upstream is licensed under BSD-3-Clause (`Copyright (c) 2022, Intel. All rights
reserved.`; `src/xss-common-qsort.h` also carries `Copyright (C) 2021 Serge Sans
Paille`). Adapted upstream portions remain subject to [`LICENSE-BSD`](LICENSE-BSD);
see [`NOTICE`](NOTICE) and [`LICENSE`](LICENSE).

Upstream targets AVX2 (`__m256i`, eight 32-bit lanes) and AVX-512 (`__m512i`,
sixteen 32-bit lanes). This port adapts upstream's optimal sorting-network
compare-exchange schedules and register block bitonic-merge algorithm to
**portable 128-bit `V128` vectors (`i32x4`, four 32-bit lanes per vector)** using
MoonBit's standard `moonbitlang/core/simd` intrinsics. It does not pretend to
copy AVX2 or AVX-512 intrinsics and contains no C/FFI or external native code.

## What is adapted from upstream

| Upstream file | Adapted definitions / ideas | Where used |
|---|---|---|
| `src/xss-optimal-networks.hpp` | `optimal_sort_4`, `optimal_sort_8`, `optimal_sort_16`, `optimal_sort_32` compare-exchange schedules (from networks described at [Bert Dobbelaere's sorting networks page](https://bertdobbelaere.github.io/sorting_networks.html)) | Initial column sort in 16-, 32-, 64-, and 128-element block networks (`network_native.mbt`, `network_wasm.mbt`) |
| `src/xss-network-qsort.hpp` | `bitonic_sort_n_vec`, `sort_vectors`, `merge_n_vec`, `merge_step_n_vec`, `merge_substep_n_vec`, `internal_merge_n_vec` | Block schedule: sort `numVecs` columns lane-wise, then bitonic merge into row-major sorted blocks of `b = 4 * numVecs` elements |
| `src/xss-reg-networks.hpp` | `sort_reg_4lanes` 4-lane bitonic schedule and `cmp_merge` mask-select (`min`/`max` + mask blend) stage formulation | `cmp_merge`-style `v128_bitselect` stage merges inside networks; `sort_reg_4lanes` schedule verified directly in `network_wbtest.mbt` |
| `src/xss-common-qsort.h` and `src/xss-common-comparators.hpp` | `COEX` (`min`/`max` exchange) and `cmp_merge` min/max semantics; ascending `leftmost`/`rightmost` ordering conventions | Compare-exchange primitives (`i32x4_min_s`/`i32x4_max_s`) and ascending ordering across merges |
| `src/avx2-32bit-half.hpp` | `avx2_32bit_half_swizzle_ops` `swap_n`, `reverse_n`, `merge_n` mapping on 4-lane half-vectors | Mapped to 128-bit permutes: `swap2` (`[b,a,d,c]`) and `rev4` (`[d,c,b,a]`), and `merge_n<2>`/`merge_n<4>` as `v128_bitselect` with constant masks |

### Intentional scope and algorithm differences from upstream

- **Width and element types**: fixed 128-bit `V128` with 4 `i32x4` lanes (upstream
  32-bit half-vectors also use 4 lanes, full AVX2 uses 8, AVX-512 uses 16). Only
  ascending `Int32` and ascending `UInt32` integer sorting are provided. Upstream
  key/value (`argsort`), `qselect`/`partial_qsort`, floating-point/NaN handling,
  descending comparator templates, and OpenMP parallelism are out of scope.
- **Medium/large structure**: upstream `xss_qsort` uses vectorized compress-store
  quicksort with network leaves (`network_sort_threshold`). Portable `V128` has
  no hardware compress-store on this baseline, so this port pairs register
  block networks with **bottom-up merge over sorted runs** (block sort + merge),
  plus a monotonic pre-check and sample-adaptive merge branch style. Large
  non-monotonic arrays are therefore O(n log n) worst-case with no recursion and
  no adversarial-quicksort depth risk.
- **No sentinels**: production sorting and merging never write or rely on
  sentinel values. Full blocks of `b` elements are sorted by networks; the tail
  `< b` elements are insertion-sorted as their own run; merging uses only index
  bounds (`a < left_end` and `b < right_end`). Upstream's `MAX_VALUE` partial-load
  padding is unnecessary here, and `Int32.MIN_VALUE`/`Int32.MAX_VALUE` and
  `UInt32` `0`/`0xFFFFFFFF` are exact without special cases.
- **No core `.sort()`**: neither `simd=true` nor `simd=false` calls `Array.sort()`
  or any standard-library sort.

## Installation and import

```bash
moon add justjavac/simsort
```

Package import declaration:

```mbt nocheck
import {
  "justjavac/simsort",
}
```

The package's own `moon.pkg` already declares
`"allow-experimental-packages": [ "moonbitlang/core/simd" ]` for its internal SIMD
use, so callers only need to import `justjavac/simsort`.

## API

| Function | Signature | Meaning |
|---|---|---|
| `sort` | `pub fn sort(data : Array[Int32], simd~ : Bool = true) -> Unit` | In-place ascending signed `Int32` sort of `data`; returns `Unit`. |
| `sort_u32` | `pub fn sort_u32(data : Array[UInt32], simd~ : Bool = true) -> Unit` | In-place ascending unsigned `UInt32` sort of `data`; returns `Unit`. |

Only these two functions are public. Mutable `FixedArray` variants are
intentionally omitted to keep the API minimal; pass an `Array` or sort an owned
`Array` copy.

```mbt nocheck
let ints = [42, -7, 0, 0x7FFFFFFF, -2147483648]
@simsort.sort(ints) // signed ascending, in place
@simsort.sort(ints, simd=false) // own scalar merge/insertion sort

let uints = [0xFFFFFFFFU, 0U, 0x80000000U, 0x7FFFFFFFU, 1U]
@simsort.sort_u32(uints) // [0U, 1U, 0x7FFFFFFFU, 0x80000000U, 0xFFFFFFFFU]
@simsort.sort_u32(uints, simd=true)
```

The default package alias for `justjavac/simsort` is `@simsort` (or pass an
explicit alias in `moon.pkg`). Checked assertion examples are in
[`README.mbt.md`](README.mbt.md).

### Ownership, mutation, and aliasing semantics

- `data` is mutated **in place**: elements of the same referenced `Array` buffer
  are overwritten in ascending order, and the function returns `Unit` (`()`).
  The caller's array reference is never rebound and no new result array is
  returned. Any alias (`let b = a`) or mutable view referencing the same backing
  array observes the sorted values immediately.
- `data.length()` is unchanged; no elements outside the array are read or written.
  Empty (`length == 0`) and single-element (`length == 1`) inputs are no-ops.
- Temporary scratch `Array` merge buffers allocated during a call are local to
  that call and discarded on return. There are no mutable global variables or
  cached tables, so calls on disjoint arrays are independent and reentrant. As
  with any in-place mutable array API, do not sort the same array from two
  threads concurrently.
- Sorting networks do not preserve equal-key order and bottom-up merging may run
  after block permutations, so treat `sort` and `sort_u32` as **unstable sorts**
  in contract (the monotonic pre-check also reverses non-increasing runs in
  place). For primitive `Int32`/`UInt32` integers without satellite keys,
  reordering equal values produces the exact same array as a stable sort — every
  position holds the same integer value, matching core `Array.sort()`'s output
  element-for-element. Core `Array.sort()` on this toolchain is itself documented
  unstable (it calls `fixed_quick_sort`, an introsort with bubble-sort leaves).
  When sorting records/keys with satellite payloads where stability matters,
  use core `Array.stable_sort()` instead of this package.

### Unsigned order of `sort_u32`

`sort_u32` compares `UInt32` values by unsigned magnitude:
`0U < 1U < 0x7FFFFFFFU < 0x80000000U < 0xFFFFFFFFU`, identical to core
`Array[UInt32].sort()`. Vector networks map unsigned order onto signed `Int32`
order by XORing the sign bit `0x80000000` (`v128_xor` with an `i32x4` splat) on
vector load and XORing it back on vector store: this mapping is strictly
monotone for every 32-bit bit pattern, so signed `i32x4` min/max compare unsigned
magnitudes exactly. Tail insertion sort, merge loops, pre-check, and
`simd=false` scalar sorting compare `UInt32` values directly with unsigned `<`
and `<=`. Values around `0x7FFFFFFF`/`0x80000000` and `0`/`0xFFFFFFFF` are tested
exhaustively in small permutations and across thousands of random arrays.

### Complexity

- Worst-case and average time on general inputs: **`O(n log n)`**. Block
  networks do fixed work per block (`O(b log² b)` compare-exchange stages with
  constant `b <= 128`, so `O(n)` total network work) and bottom-up merging takes
  `O(n log(n/b))` merges, bounded by `O(n log n)`; tail insertion sort processes
  fewer than `b` (`< 128`) elements as one bounded run.
- Monotonic pre-check: `O(n)` time and `O(1)` extra space for already
  non-decreasing input (single linear scan, returns immediately) and for
  non-increasing input (scan plus `O(n)` in-place reversal).
- Auxiliary memory: one temporary `Array` of `n` elements (`O(n)` scratch) only
  when bottom-up merge passes run (`n > b` on the SIMD path, `n > 16` on the
  scalar path). In-place insertion-only inputs (`n <= 16` on the scalar path)
  and exact single-block network inputs (`n == b` on the SIMD path) allocate no
  merge buffer.

## Algorithms and SIMD kernels

### Block sorting networks on `V128`

For a block of `b` elements (`b` in `{16, 32, 64, 128}`), `numVecs = b / 4` local
`V128` variables `v0 .. v{numVecs-1}` each hold 4 contiguous `i32x4` lanes from
`data` (built with compiler intrinsics `%v128.make` / `%v128.lo` / `%v128.hi`
packing two `UInt32` values per 64-bit half). Each block network is one
straight-line function body:

1. **Column network (`bitonic_sort_n_vec`)**: applies upstream `optimal_sort_4`,
   `optimal_sort_8`, `optimal_sort_16`, or `optimal_sort_32` COEX schedules to
   `v0 .. v{numVecs-1}` via `i32x4.min_s` and `i32x4.max_s` per vector pair. Every
   lane position across the 4 vectors is sorted with the identical schedule, so
   all 4 columns become non-decreasing without a single shuffle.
2. **Bitonic merge (`merge_n_vec` for `numlanes = 4`)**: for `numPer` = 2 then 4,
   runs `merge_step` (`merge_substep` mirrored cross-vector COEX recursion with
   `reverse_n<scale>` on the upper half, then `internal_merge` per vector using
   `reverse_n`/`swap_n` permutes, COEX, and `merge_n` mask blends). On 4 lanes,
   `merge_n` reduces to `v128_bitselect(min, max, mask)` with constant masks
   (`lanes 0,2` or `lanes 0,1`), after which `v0 .. v{numVecs-1}` store back as
   `b` globally sorted elements in row-major order.

Every block network is **unrolled straight-line code operating on local `mut`
`V128` variables**: there are no per-COEX MoonBit helper function calls and no
`(V128, V128)` tuple returns. On the validated toolchain
(`moon 0.1.20261221`, `moonc v1.0.0-rc3+af7ca5108-nightly`), private `#inline`
helpers were still emitted as C calls and tuple returns heap-allocated a pair
struct per call; emitting straight-line intrinsic statements directly avoids
both.

### Backend-specific permutes and min/max

- **`native` (MSVC, SSE2 baseline)**: `moonbit_simd.h` defines `__SSSE3__`-gated
  macros only when SSSE3 is enabled; on this baseline `i8x16_shuffle` and
  `i8x16_swizzle` fall back to per-byte scalar closure loops that allocate.
  Micro-probes measured native `i8x16_shuffle` permutes roughly two orders of
  magnitude slower per permute than SSE2 register permutes, so native networks
  **never call `i8x16_shuffle` or `i8x16_swizzle`**. Instead:
  - `swap2` (`reverse_n<2>` = `swap_n<2>` = `[b,a,d,c]`) uses
    `i64x2` left/right logical shifts by 32 and `v128_or_` (`psllq`/`psrlq`/`por`
    on xmm registers, no GPR round-trip and no memory staging).
  - `rev4` (`reverse_n<4>` = `[d,c,b,a]`) extracts `lo`/`hi` `UInt64` halves,
    rotates each by 32 bits (`ror` by 32 on x86-64), and rebuilds `v128` via
    `%v128.make` — pure register operations with no byte shuffle.
  - `min_s`/`max_s` map to SSE2 `pcmpgtd` plus `and`/`andnot`/`or` blends (MSVC CSE
    shares the compare between paired min and max).
- **`wasm` (linear-memory WebAssembly SIMD)**: permutes use
  `@simd.i8x16_shuffle(v, v, ...)` with constant byte indices, lowering to a
  single native Wasm `i8x16.shuffle` instruction. COEX uses native single
  instructions `i32x4.min_s` and `i32x4.max_s`, and stage selection uses
  `v128.bitselect`.
- **`wasm-gc` and `js`**: no `V128` functions are compiled into those targets
  (enforced with `moon.pkg` `options(targets: ...)` just like `hex` and
  `bytecount`); sorting uses scalar code only.

### Scalar sort (`simd=false` and scalar fallback)

`scalar_sort_i32` and `scalar_sort_u32` in `scalar.mbt` implement their own
sort, never calling core `.sort()` and using no SIMD intrinsics:

1. For `n <= 16`, shift-based insertion sort directly in `data`.
2. Monotonic pre-check (`order_check_*`): one linear ascending scan with a local
   `prev` register. If the whole array is non-decreasing it returns immediately.
   Otherwise, if `data[0] > data[n-1]`, a descending scan checks non-increasing
   order and, if true, reverses the array in place in `O(n)` and returns.
3. Otherwise insertion-sorts consecutive 16-element runs in place and runs
   iterative bottom-up merge sort from width 16 using a single temporary `Array`
   ping-pong buffer, sentinel-free bounded two-pointer merges, branchless
   `cmov`-style inner selection (`take_b` value select), and early exit when all
   run boundaries are already non-decreasing. Run boundaries checked for early
   exit include **every** run boundary (`width, 2*width, ...`), not just
   pair-internal boundaries, so partially overlapping pair outputs are never
   mistaken for a globally sorted array.

This is a merge-sort family algorithm, independent from both core's introsort
and the module's `V128` sorting networks, so differential tests compare three
genuinely different algorithms.

## Backend portability and exact `simd` dispatch policy

`moon.pkg` restricts files with `targets` (`network_native.mbt` and
`simd_native.mbt` to `native`; `network_wasm.mbt` and `simd_wasm.mbt` to `wasm`;
`simd_block.mbt` to `native` and `wasm`; `scalar_fallback.mbt` to `wasm-gc` and
`js`), while `api.mbt` and `scalar.mbt` compile on all four targets.

| Backend | `simd=false` | `simd=true`, short arrays | `simd=true`, monotonic arrays | `simd=true`, general arrays |
|---|---|---|---|---|
| `native` | Scalar insertion + bottom-up merge | `n < 32`: scalar sort path (no vectors) | `n >= 32`: scalar `O(n)` pre-check returns (or reverses descending in place) before any vector network runs | `n >= 32` non-monotonic: `V128` block networks in tiers `b = 32` on `[32, 64)`, `b = 64` on `[64, 128)`, `b = 128` on `>= 128`, scalar insertion tail `< b`, scalar bottom-up merge over width-`b` runs |
| `wasm` (linear memory) | Scalar insertion + bottom-up merge | `n < 16`: scalar sort path (no vectors) | `n >= 16`: scalar `O(n)` pre-check before vector networks | `n >= 16` non-monotonic: Wasm SIMD `V128` networks in tiers `b = 16` on `[16, 32)`, `b = 32` on `[32, 64)`, `b = 64` on `[64, 128)`, `b = 128` on `>= 128`, scalar insertion tail `< b`, scalar bottom-up merge |
| `wasm-gc` | Scalar insertion + bottom-up merge | Scalar sort | Scalar sort | **Scalar sort — `simd` ignored** (documented fallback, no vectors) |
| `js` | Scalar insertion + bottom-up merge | Scalar sort | Scalar sort | **Scalar sort — `simd` ignored** (documented fallback, no vectors) |

Merge inner-loop selection on the SIMD block path (identical on `native` and
`wasm`): for `n < 128` merges use the branchless `cmov` inner loop. For `n >= 128`,
a 16-sample duplicate check (`sample_dup_*`, inspired by upstream
`get_pivot_smart` sample-based regime adaptation) draws 16 evenly spaced
elements, counts distinct values with early exit once count exceeds 10, and
chooses the **branchy** merge inner loop when `distinct <= 10` (duplicate-heavy
input such as few-value distributions, where branch prediction is good and
branchless index chains cost more) and the **`cmov`** merge inner loop otherwise
(random full-range keys, where branch misprediction dominates).

`simd=true` never claims vector network execution on paths that run scalar:
below `min_n` (32 native, 16 wasm) it runs `scalar_sort_*`, on monotonic arrays it
finishes in the pre-check without entering network blocks, and on `wasm-gc`/`js`
it runs scalar merge sort on all lengths.

## Measured regimes and comparison with core `Array.sort()`

Full CI benchmark snapshots are published in [`BENCHMARK.md`](BENCHMARK.md)
(prepared from verified CI artifacts). The benchmark package
`benchmarks/simsort/benchmark_wbtest.mbt` measures **66 cases per backend**:
22 workloads × 3 implementation labels (`own-scalar` = `simd=false`, `own-simd` =
`simd=true`, `core` = core `Array.sort()`). Case names are
`<workload>:<implementation>:<size>:<param>` where `<workload>` is `random`,
`sorted`, `rev`, `dups` (at `<size>` = element count `32`, `256`, `4096`,
`65536`) or `u32-random`, `u32-rev` (at `32`, `4096`, `65536`), and `<param>` is
fixed `0`. Every timed callback builds a fresh `Array` via `fresh_copy(src)`
from the prepared unsorted `src`, sorts that copy in place, and calls
`bench.keep(arr)`. Copy code and `bench.keep` are identical for all three labels,
so each measurement is `fresh Array copy + in-place sort + keep` (it never
re-sorts an already sorted buffer). `SIMSORT_BENCHMARK_REVERSE=1` reverses label
order per workload without changing case names. Inputs are verified against
core `.sort()` before timing and in a non-benchmark test on all four backends.

### Local native release measurements (shared dev machine, MSVC, `--release --no-parallelize`)

Machine: 13th Gen Intel Core i7-13650HX (20 logical CPUs), `moon 0.1.20261221`,
`moonc v1.0.0-rc3+af7ca5108-nightly`. Because sibling builds shared this machine
during local runs, means below come from a low-contention back-to-back forward
and reversed pair (`BENCHMARK_RESULTS` JSON `mean`, microseconds per invocation;
multiply by `1000` for nanoseconds; `runs = 10`, calibrated `batch_size`).
Entries marked `*` have `CV >= 5%` and should be read as **possible noise** per
repository policy; a few rows show background CPU burst spikes (for example
`random:256` reversed). Official cross-system comparisons come from CI runs on
dedicated GitHub runners.

| Workload | `own-scalar` fwd/rev (µs) | `own-simd` fwd/rev (µs) | `core` fwd/rev (µs) | `simd/core` fwd/rev |
|---|---:|---:|---:|---:|
| `random` 32 | 0.47 / 0.51 | 0.26 / 0.28 | 0.59* / 0.75* | 0.45 / 0.37 |
| `random` 256 | 5.19* / 6.67 | 3.43* / 15.50* | 6.27* / 47.58* | 0.55 / 0.33 |
| `random` 4096 | 145.55 / 169.31* | 126.44* / 110.75 | 317.08 / 320.67* | 0.40 / 0.35 |
| `random` 65536 | 3987.35 / 4377.73* | 2924.08 / 3499.32* | 6313.34 / 7735.39* | 0.46 / 0.45 |
| `sorted` 32 | 0.17 / 0.51* | 0.17* / 0.54 | 0.31* / 0.28* | 0.54 / 1.89 |
| `sorted` 256 | 0.37 / 1.04* | 0.36* / 1.14* | 0.60* / 1.13* | 0.60 / 1.01 |
| `sorted` 4096 | 4.15* / 5.79* | 4.02 / 5.28* | 5.91 / 8.38* | 0.68 / 0.63 |
| `sorted` 65536 | 75.01* / 87.60* | 71.40* / 87.38* | 93.69* / 161.19* | 0.76 / 0.54 |
| `rev` 32 | 0.23* / 0.71* | 0.18 / 0.76* | 0.58* / 1.98* | 0.31 / 0.38 |
| `rev` 256 | 0.45 / 0.74* | 0.48* / 0.84* | 2.37* / 3.96 | 0.20 / 0.21 |
| `rev` 4096 | 5.69 / 7.49* | 5.37 / 8.34* | 18.94 / 25.44* | 0.28 / 0.33 |
| `rev` 65536 | 91.65* / 135.71* | 99.84* / 144.33* | 368.55* / 373.87* | 0.27 / 0.39 |
| `dups` 32 | 0.48* / 1.48* | 0.28* / 0.79* | 0.59 / 2.11* | 0.47 / 0.38 |
| `dups` 256 | 4.82* / 5.40* | 3.57* / 3.59 | 6.60 / 9.12* | 0.54 / 0.39 |
| `dups` 4096 | 143.23* / 163.63* | 57.70 / 74.77* | 81.30 / 95.29 | 0.71 / 0.78 |
| `dups` 65536 | 3979.32 / 4191.31* | 1650.21* / 1723.94* | 1783.62* / 1881.32* | 0.93 / 0.92 |
| `u32-random` 32 | 0.62* / 0.68* | 0.29 / 0.45* | 0.70* / 0.95* | 0.41 / 0.48 |
| `u32-random` 4096 | 147.53 / 165.48 | 106.74 / 111.87* | 284.32 / 347.71* | 0.38 / 0.32 |
| `u32-random` 65536 | 3823.19 / 4434.45 | 2646.43 / 3319.26 | 6658.35 / 8658.79 | 0.40 / 0.38 |
| `u32-rev` 32 | 0.20* / 0.31* | 0.26* / 0.26* | 0.65* / 0.93* | 0.40 / 0.28 |
| `u32-rev` 4096 | 5.83* / 9.61 | 5.86* / 10.57* | 21.63* / 31.94* | 0.27 / 0.33 |
| `u32-rev` 65536 | 98.87 / 152.22* | 172.84* / 155.87* | 891.48* / 521.20* | 0.19 / 0.30 |

### Local linear-memory Wasm release measurements (`wasmtime`, same 66-case harness)

In local Wasm release runs, `own-simd` beat `core` by roughly **2.6–3.3×** on
`random` across all sizes (`0.24` vs `0.79` µs at 32; `115` vs `376` µs at 4096;
`3457` vs `9239` µs at 65536) and **2.2–3.0×** on `u32-random`. It beat `core` on
`dups` at `32`, `256`, and `4096` (`0.27` vs `0.79` µs, `3.49` vs `7.08` µs, and
`79.8` vs `98.9` µs respectively), while `dups:65536` on Wasm was **slower than
`core`** (`2676` vs `2312` µs, ratio `1.16`, CV 3.8%). Monotonic `sorted`/`rev`
and `u32-rev` workloads ran `own-simd` about 2–3.3× faster than `core` (via the
shared `O(n)` scalar pre-check) and close to `own-scalar`.

### Honest analysis: where SIMD networks win and why they sometimes lose

**Strong regimes:**

- **Uniform random `Int32`/`UInt32` at all measured sizes (`32` to `65536`)**:
  `own-simd` is ~2–3.3× faster than core `Array.sort()` in low-CV local runs, and
  faster than `own-scalar` as well (e.g. native `u32-random:4096` `106.7` vs
  `147.5` µs `own-scalar` and `284.3` µs `core`). Core `Array.sort()` on this
  toolchain uses `fixed_quick_sort` introsort with `MutArrayView` slice values,
  reference-counting incref/decref calls, heap-allocated `(pivot, partitioned)`
  tuples per partition, and bubble-sort leaves up to 16 elements. Straight-line
  vector networks have zero data-dependent branches, zero tuple allocations,
  and process 4 elements per lane operation.
- **Duplicate-heavy inputs up to bulk sizes (`dups`)**: branchless block
  networks do the same work regardless of key distribution, and for `n >= 128`
  duplicate sampling picks the branchy merge inner loop. Without that sample
  switch, `cmov` merge on `dups` was ~1.8–2× slower locally; with it, `dups`
  beats `own-scalar` by ~2.4–2.7× at 4096/65536 and beats or roughly ties `core`
  on native (`dups:65536` ratio ~0.92–0.93 locally, with CV 7–10% noise).
- **Monotonic (`sorted` and `rev`)**: handled by the single-pass `O(n)` pre-check
  (ascending returns without copying scratch; non-increasing reverses in place),
  beating core's adaptive bubble-sort check in local runs — **by running scalar
  code, not vector network work**.

**Weak regimes and why:**

- **Bulk `dups` on Wasm (`dups:65536`)** lost to `core` locally (~1.16× core time).
  Networks and bottom-up merge do fixed `O(n log(n/b))` merge passes regardless
  of value frequencies, whereas quicksort-style partitioning with duplicate
  pruning isolates equal keys in `O(n log k)` partition work for `k` distinct
  values (`k = 16` is far smaller than `n`). Merge's branchy/cmov inner loops also
  see short run streaks at 16 distinct keys. On native SSE2 the gap closed to
  near-parity in local runs, but CI results decide cross-system behavior.
- **Monotonic inputs**: `simd=true` is intentionally scalar there (pre-check
  exits before vector blocks), so `own-simd` ≈ `own-scalar` on large `sorted`/
  `rev`/`u32-rev`. At very short lengths (e.g. `n = 32` on Wasm) `simd=true` adds
  one extra dispatch/precheck hop over `own-scalar`, making `own-simd` a few tens
  of nanoseconds slower on tiny sorted arrays — normal overhead, not vector
  execution.
- **Inputs below `min_n`** (`n < 32` native, `n < 16` wasm) run the scalar sort
  path even when `simd=true`. Small `b` block networks with insertion tails and
  merge passes were measured against single larger networks and plain insertion
  sort to set these cutoffs and tier boundaries.
- **SSE2 min/max and permute cost on native**: without SSE4.1/AVX512, native
  `i32x4.min_s`/`max_s` lower to compare + three boolean ops each (CSE'd compare
  shared between min and max), and native permutes avoid hardware `pshufb` and
  `pshufd` intrinsics in favor of `psllq`/`psrlq` and `UInt64` lane packing. That
  makes native per-element network work heavier than Wasm's single-instruction
  `i32x4.min_s`/`max_s` and `i8x16.shuffle`, which is why Wasm SIMD ratios are
  strong even where block+merge loses a niche bulk-`dups` case.
- **Benchmark adapter overheads**: `fresh_copy` and `bench.keep(arr)` run inside
  every timed iteration for all three labels. At `size = 32` the fixed
  allocation/copy and `bench.keep` `Ref` storage overhead is a large fraction of
  sub-microsecond means, damping relative ratios; for `own-simd` and `own-scalar`
  multi-run merges, temporary merge scratch allocation also adds `O(n)` memory
  traffic that core's in-place introsort avoids. On a shared machine, concurrent
  builds cause multi-second CPU contention bursts; treat `CV >= 5%` rows and
  inverted order effects as noise and rely on clean CI runners for published
  snapshots.

## Edge cases and limits

- Empty arrays, length 1, non-power-of-two lengths, lengths around every block
  and tier boundary (`15/16/17`, `31/32/33`, `63/64/65`, `127/128/129`,
  `255/256/257`, `511/512`, `1023/1024/1025`, `4095/4096/4097`, `65535/65536/65537`),
  and every length `0..600` are tested.
- `Int32` `MIN_VALUE` (`-0x80000000`), `MAX_VALUE` (`0x7FFFFFFF`), `0`, `-1` and
  `UInt32` `0U`, `0x7FFFFFFFU`, `0x80000000U`, `0xFFFFFFFFU` mixed in all
  combinations with heavy duplicates are tested against core `.sort()`.
- Sorting is ascending only. `data` must be a mutable `Array`; no `FixedArray`
  overload is provided.

## Verification

Run from repository root (all passed locally on the validated toolchain):

```text
moon check ./simsort --target all --deny-warn
moon test ./simsort --target all
moon test ./simsort --target native --enable-coverage
moon info ./simsort
moon fmt ./simsort
moon -C benchmarks check simsort --target all --deny-warn
moon -C benchmarks test simsort --target all
moon -C benchmarks bench --target native --release --no-parallelize -p justjavac/benchmarks/simsort
SIMSORT_BENCHMARK_REVERSE=1 moon -C benchmarks bench --target native --release --no-parallelize -p justjavac/benchmarks/simsort
moon -C benchmarks info simsort
moon -C benchmarks fmt simsort
```

Testing combines black-box tests (`simsort/sort_test.mbt`) and white-box kernel
tests (`simsort/network_wbtest.mbt`, `simsort/sort_wbtest.mbt`) against core
`Array.sort()` on `Int32` and `Array[UInt32].sort()` on `UInt32`, plus an
independent single-pass merge reference and brute-force distinct-count oracle
in white-box tests. Internal block networks are also checked with sentinel guard
elements outside sub-block offsets to prove no out-of-range writes. Local native
Cobertura line coverage of `justjavac/simsort` measured **100%** (`6891/6891`
lines across `api.mbt`, `scalar.mbt`, `simd_block.mbt`, `simd_native.mbt`,
`network_native.mbt`; non-native fallback files excluded from native
compilation via `moon.pkg` `targets`).

## Performance summary (CI snapshot)

Measured across three OSes and four backends on CI (66 cases per backend, 792 measurements,
attempt 1 on source commit `e5dcc96`). `<size>` is element count (each element 4 bytes).
Every timed callback builds a fresh copy of the prepared source array (`fresh_copy`) and
sorts it in place with `bench.keep` for all three labels (`own-scalar`, `own-simd`, `core` =
core `Array.sort()` introsort). Full tables and run links are in [BENCHMARK.md](BENCHMARK.md)
and `BENCHMARK-DATA.json`.

**Strengths:**
- **Random `Int32`/`UInt32` on native and linear-memory `wasm`:** branchless straight-line
  `V128` sorting networks beat core introsort. CI `best-ours` vs `core` medians on random
  4K are **~2.05x native / ~2.13x `wasm`** (SIMD over `own-scalar` ~1.66x / ~1.5x), and on
  random 64K **~2.58x native / ~2.61x `wasm`** (SIMD/scalar ~1.48x / ~1.44x). Core's introsort
  allocates slice views/partition tuples on this toolchain, whereas network stages run in
  fixed straight-line vector code.

**Weak cases and why:**
- **Duplicate-heavy inputs (`dups`, 16 distinct keys) lose to `core` on most backends:**
  CI `best-ours` vs `core` medians are **~0.40x on native at 4K (~0.62x at 64K)**, **~0.57x
  on `wasm` at 4K (~1.06x at 64K)**, and **~0.39–0.55x on `wasm-gc` and `js`** — even though
  `own-simd` itself is ~1.2–1.6x faster than `own-scalar` on native and ~2.6–2.9x on `wasm`.
  Cause: sorting networks plus bottom-up merge execute fixed `O(n log(n/b))` work and allocate
  and traverse an `O(n)` ping-pong merge buffer regardless of key multiplicity, whereas
  quicksort partitioning skips equal keys and isolates 16 distinct values in much less work
  without an `O(n)` merge buffer. Sample-adaptive branchy merge and heavier native SSE2
  `min_s`/`max_s` emulation plus non-shuffle permutes reduce, but do not close, that gap.
- **Monotonic `sorted` / `rev` have `SIMD/scalar` ~1.0x by design:** `simd=true` runs an
  `O(n)` scalar monotonic pre-check first (ascending returns immediately, descending reverses
  in place), so monotonic inputs never enter vector networks; the pre-check still beats
  `core` on many cases (e.g. `rev` cross-backend `best-ours` median ~3.3x at 4K).
- **Scalar fallback backends and tiny arrays:** `wasm-gc` and `js` run scalar sorting for
  `simd=true` (`SIMD/scalar` ~1.0x, `best-ours` vs `core` ~0.95–1.1x on random), and at
  `size = 32` the symmetric `fresh_copy` allocation/copy dominates ratios.

## References and license

- Upstream: [intel/x86-simd-sort](https://github.com/intel/x86-simd-sort),
  version `v8.0`, revision `8a7208187d99f0cb67e38c57ab1c7c85aad07aca`.
- Network schedules: upstream `src/xss-optimal-networks.hpp` credits
  [https://bertdobbelaere.github.io/sorting_networks.html](https://bertdobbelaere.github.io/sorting_networks.html).
- SIMD API: [MoonBit core `simd`](https://mooncakes.io/docs/moonbitlang/core/simd).

Original MoonBit contributions are licensed under **MIT** (`Copyright (c) 2026
justjavac`), see [`LICENSE`](LICENSE). Adapted `x86-simd-sort` network schedules
and algorithms remain subject to the **BSD 3-Clause** license terms reproduced
verbatim in [`LICENSE-BSD`](LICENSE-BSD) (`Copyright (c) 2022, Intel. All rights
reserved.`; additional `xss-common-qsort.h` attribution in [`NOTICE`](NOTICE)).
