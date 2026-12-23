# justjavac/levenshtein

Pure MoonBit Levenshtein edit distance in **UTF-16 code units**, adapted from the
bit-parallel and banded Myers kernels of **RapidFuzz 4.0.1**, with `V128` `i64x2`
multi-word vector blocks on linear-memory backends. Unit-cost insertions,
deletions, and substitutions cost `1` each. Inputs are borrowed `StringView`s and
all operations are pure, total on ordinary inputs, and symmetric.

## Upstream and what was ported

Upstream is the Python package [`rapidfuzz`](https://pypi.org/project/rapidfuzz/)
version **4.0.1** from <https://github.com/rapidfuzz/RapidFuzz>, tag `v4.0.1`,
revision `9357ccc947b138149f39ef36a0cb0a31d8e008af`. PyPI source distribution:
`rapidfuzz-4.0.1.tar.gz` (SHA-256
`e8605966c19d216f498e28e8f52ff9f9446dfb2df75666869bf5a8140d50216a`), licensed
under MIT (`Copyright © 2020-present Max Bachmann`, `Copyright © 2011 Adam Cohen`).

RapidFuzz is a Python string-comparison library whose hot kernels are C++ in the
vendored `rapidfuzz-cpp` tree (`extern/rapidfuzz-cpp`). The Python entry module
`src/rapidfuzz/distance/Levenshtein.py` selects compiled extension kernels
(`metrics_cpp` or `metrics_cpp_x86_64_v3`) or the pure-Python fallback
(`metrics_py` -> `Levenshtein_py.py`).

Ported and adapted from these sdist files (originally MIT, see `LICENSE` and
`NOTICE`):

- `extern/rapidfuzz-cpp/rapidfuzz/distance/Levenshtein_impl.hpp`:
  - `levenshtein_hyrroe2003`: single-`UInt64` Hyyrö (2003) bit-parallel Myers
    (`VP`/`VN` update, `D0`/`HP`/`HN` equations, top-bit score tracking).
  - `levenshtein_hyrroe2003_small_band` (prebuilt `PM` overload, lines 828–926):
    single-word banded Myers for small cutoffs, sliding 64-bit band window,
    diagonal tracking phase, horizontal-delta tracking phase, and early
    `currDist > 2 * max + n - m` bail-out. The online hash-map overload and
    RapidFuzz's `mbleven` / Landau–Vishkin paths were reviewed and not ported;
    this port uses `small_band` for `1 <= max_distance <= 31`.
  - `levenshtein_hyrroe2003_block`: multi-word `UInt64` block stepping with
    cross-word `HP`/`HN` carry shifts. Ukkonen dynamic block-band bookkeeping and
    `RecordMatrix` / `RecordBitRow` alignment recording are not ported; full
    distance uses all blocks with popcount recovery.
  - `levenshtein_simd_blockwise` comment and final-column formula: distance from
    vertical deltas `D[m][n] = n + sum(popcnt(VP)) - sum(popcnt(VN))` over the
    pattern's `m` low bits (also the formula used in `Levenshtein_py.py`).
  - `uniform_levenshtein_distance`: length-difference lower bound and small-band
    versus block dispatch ideas, adapted to MoonBit `Option` semantics.
- `extern/rapidfuzz-cpp/rapidfuzz/distance/Levenshtein.hpp`: reviewed for
  `CachedLevenshtein` prebuilt-`PM` role and `score_cutoff` handling.
- `extern/rapidfuzz-cpp/rapidfuzz/details/PatternMatchVector.hpp` and
  `extern/rapidfuzz-cpp/rapidfuzz/details/GrowingHashmap.hpp`: direct table for
  small code units plus open-address hash map for larger code units. Adapted to
  a 128-entry `UInt64` ASCII table (plus row 0 zero-row for misses in multi-word
  tables) and an `O(m)` power-of-two open-address table (`cap` power of two with
  `cap > 2*m`, Fibonacci hashing, linear probing) for `UInt16` code units. No
  65,536-entry table and no 65536-entry `memset` per call.
- `extern/rapidfuzz-cpp/rapidfuzz/details/simd.hpp` and
  `extern/rapidfuzz-cpp/rapidfuzz/details/simd_sse2.hpp`: `native_simd<uint64_t>`
  (`__m128i` two-lane) arithmetic, bitwise, shift, and popcount structure,
  adapted to `V128` `i64x2` operations.
- `src/rapidfuzz/distance/Levenshtein.py` and
  `src/rapidfuzz/distance/Levenshtein_py.py`: public `distance` and
  `score_cutoff` semantics and the Python bit-parallel reference.

Scope differences from upstream RapidFuzz:

- Only uniform unit weights `(1, 1, 1)` are supported (insertion = deletion =
  substitution = `1`). Custom `weights`, normalized similarity/distance,
  `editops`/`opcodes` alignment recovery, LCS-based weighted formulas, and batch
  `CachedLevenshtein` APIs are out of scope.
- RapidFuzz's own single-pair `Levenshtein.distance` uses scalar `uint64_t`
  blocks (`levenshtein_hyrroe2003` / `small_band` / `block`); its `__m128i`
  kernels (`levenshtein_hyrroe2003_simd`, `levenshtein_simd_blockwise`) place two
  *independent strings* in the two `uint64_t` lanes for batch processing. This
  port additionally implements a single-pair `V128` `i64x2` kernel that packs
  two consecutive words of the *same* pattern into one vector (`m > 64`), with
  intra-vector cross-lane carry propagation.
- On this MoonBit native C toolchain (`moonc v1.0.0-rc3` nightly line), several
  `core/simd` helpers (`i8x16_shuffle`, `i16x8_eq`) expand in C to core's
  closure-packing fallback that allocates a closure and runs per-lane indirect
  calls. All vector kernels in this module avoid those helpers and use only
  closure-free `V128` loads/`xor`/`any_true` and `i64x2` / bitwise intrinsics.

## UTF-16 code-unit semantics (important difference from Python)

`distance` and `distance_within` count distance in **UTF-16 code units**: the
unit of `StringView::length()` and `s[i]` (`UInt16`) indexing, identical to
`moonbitlang/core/diff`'s `edit_distance_str` and `edit_distance_str_within`.

Python `rapidfuzz.distance.Levenshtein.distance` on `str` counts **Unicode code
points**. For BMP strings made only of non-surrogate code units (`<= 0xFFFF`
outside `0xD800..=0xDFFF`), code point count equals UTF-16 code unit count, so
results are identical. For astral characters such as emoji (surrogate pairs in
UTF-16), results can differ:

| Inputs `a`, `b` | Python RapidFuzz `distance` (code points) | This module / `core` `edit_distance_str` (UTF-16 code units) |
| --- | ---: | ---: |
| `"🍎"`, `""` | `1` | `2` |
| `"🍎"`, `"🍏"` (share high surrogate `0xD83C`) | `1` | `1` |
| `"🙂"`, `"🍎"` (differ in both surrogate halves) | `1` | `2` |
| `"🍎"`, `"🍎🍏"` | `1` | `2` |
| `"kitten"`, `"sitting"` | `3` | `3` |

Code-unit counting means strings are used in place with no `Char` array
conversion, and raw subviews that split surrogate pairs (created with
`String::unsafe_view` / `StringView::unsafe_view`) are processed exactly as
their `UInt16` sequence. Note that `s[a:b]` (`String::clamped_view`) snaps
indices inward to character boundaries, whereas `unsafe_view` preserves raw
code-unit offsets without snapping. This library never decodes `Char`s and
never inspects encoding validity.

## Installation

```sh
moon add justjavac/levenshtein
```

Import in your `moon.pkg`:

```text
import {
  "justjavac/levenshtein",
}
```

## API

```mbt nocheck
pub fn distance(a : StringView, b : StringView, simd~ : Bool = true) -> Int32

pub fn distance_within(
  a : StringView,
  b : StringView,
  max_distance~ : Int32,
  simd~ : Bool = true,
) -> Int32?
```

| Function | Returns | Semantics |
| --- | --- | --- |
| `distance(a, b, simd~ = true)` | `Int32` | Exact unit-cost Levenshtein distance in UTF-16 code units. Symmetric, `>= 0`, `<= max(a.length(), b.length())`, `0` iff code-unit sequences are identical. |
| `distance_within(a, b, max_distance~, simd~ = true)` | `Int32?` | `Some(d)` iff exact distance `d <= max_distance` (never a clamped value), `None` otherwise. `max_distance < 0` is always `None`. `max_distance = 0` is `Some(0)` iff code-unit sequences are identical. |

```mbt nocheck
test {
  assert_eq(@levenshtein.distance("kitten", "sitting"), 3)
  assert_eq(@levenshtein.distance("🍎", "🍏"), 1)
  assert_eq(@levenshtein.distance("🍎", ""), 2)
  assert_eq(
    @levenshtein.distance_within("kitten", "sitting", max_distance=3),
    Some(3),
  )
  assert_eq(
    @levenshtein.distance_within("kitten", "sitting", max_distance=2),
    None,
  )
}
```

## Error and edge semantics

- Both functions are total and non-raising on content (`-> Int32`, `-> Int32?`,
  no `raise` and no error enum). There is no malformed-string error because
  inputs are treated purely as `UInt16` code-unit sequences.
- Empty inputs: `distance("", b) == b.length()`, `distance(a, "") == a.length()`
  (measured in code units).
- `distance_within` matches `moonbitlang/core/diff` `edit_distance_str_within`
  on all `max_distance` values, including `max_distance = Int32` minimum and
  maximum (`-2147483648`, `2147483647`). Large `max_distance` returns the exact
  `Some(d)` via `distance`.
- Inputs far too large for `Int32` scratch-array indexing (`m >= 2^29` pattern
  length for hash tables, `>= 2^28` for multi-word ASCII `PM` row storage, or
  `>= 2^30` `UInt64` words in a hash PM table) abort with `abort` rather than
  overflowing `Int32` array lengths. Realistic in-memory inputs never approach
  these limits.
- Very long inputs also allocate `PM` tables whose size is proportional to the
  pattern's distinct code units times block words (standard Myers `PM` space);
  memory usage is bounded by pattern size and alphabet size, never `65536 * words`.

## State, ownership, and allocations

- Pure and stateless: the module exports only functions, no mutable structs or
  global state. No aliasing hazards; immutable `String` backing storage is
  never modified.
- Borrowed views: `a` and `b` are borrowed `StringView`s and are never copied
  into new strings. Common prefix and suffix trimming only computes code-unit
  counts and constructs `unsafe_view` subviews (`O(1)` view descriptors sharing
  the original backing strings).
- Per-call scratch allocations (`FixedArray` buffers, GC-managed and never
  retained after return):
  - `m == 0` after trimming: zero allocations.
  - `1 <= m <= 64`: one `128`-entry `UInt64` table for ASCII patterns, or
    `keys` (`cap` `Int32`s) plus `vals` (`cap` `UInt64`s) with `cap` a power of
    two strictly greater than `2 * m` for non-ASCII patterns.
  - `m > 64` (or multi-word `distance_within` with `32 <= max_distance < m`):
    `VP`/`VN` word or vector arrays plus `PM` row table and per-text-code-unit
    row offsets (`O(n)` `Int32` entries, one per text code unit). ASCII `PM` uses
    `129` rows of even word stride (`row 0` is an all-zero miss row); non-ASCII
    `PM` uses `(distinct + 1)` rows sized to actual pattern distinct count via a
    two-pass hash build.

## Algorithms and backend dispatch

After optional SIMD affix trimming, let `m` be the remaining length of the
shorter input (pattern length for `distance`) and `n` the longer remaining
length; for `distance_within`, `m_long` is longer and `m_short` shorter
remaining length. Distance is symmetric; `distance` chooses the shorter
remaining view as pattern so Myers runs the fewest pattern words.

| Path | Pattern / threshold | `simd = false` (every backend) | `simd = true` on `native` and `wasm` | `simd = true` on `wasm-gc` and `js` |
| --- | --- | --- | --- | --- |
| Affix trim (`distance`, `distance_within`) | any lengths | scalar `UInt16` code-unit loops | `V128` 8-code-unit loads + `xor` + `any_true` blocks, scalar tail (below 8 units or on first mismatch block) | scalar `UInt16` code-unit loops (`simd` ignored) |
| `distance`, `m == 0` | empty pattern after trim | returns `n` directly, no scratch | returns `n` directly, no scratch | returns `n` directly, no scratch |
| `distance`, `1 <= m <= 64` | single `UInt64` word | scalar `UInt64` Hyyrö Myers SWAR (128-entry table if ASCII, hash PM otherwise) | **scalar `UInt64` Hyyrö Myers SWAR** on pattern bits (same as `simd=false`, only affix trim used `V128`) | scalar `UInt64` Hyyrö Myers SWAR |
| `distance`, `m > 64` | multi-word Myers | scalar `UInt64` multi-word blocks with `HP`/`HN` word carries and final masked `popcnt` sum | **`V128` `i64x2` two-word blocks** (`128` pattern bits per vector) with two-stage `D0` cross-lane carry, final `popcnt` over lanes | scalar `UInt64` multi-word blocks (`simd` ignored for blocks) |
| `distance_within`, `k = max_distance < 0` | negative bound | `None` | `None` | `None` |
| `distance_within`, `m_long - m_short > k` | length bound exceeded | `None` immediately after trim | `None` immediately after trim | `None` immediately after trim |
| `distance_within`, `k >= m_long` | bound covers trimmed matrix | `Some(distance(a, b, simd=false))` exact | `Some(distance(a, b, simd=true))` exact | `Some(distance(a, b, simd=true))` exact |
| `distance_within`, `k == 0` (with `k < m_long`) | exact match required | `None` (remaining trimmed strings differ) | `None` | `None` |
| `distance_within`, `1 <= k <= 31` | band width `2k + 1 <= 63` diagonals | single-word banded Myers `small_band` in one `UInt64` SWAR, pattern = longer remaining, early `curr > 2k + n - m` exit | **same scalar `UInt64` banded Myers SWAR** (band fits in one 64-bit word, not `V128`), `V128` affix trim | single-word banded Myers SWAR |
| `distance_within`, `32 <= k < m_long` | multi-word exact | scalar `UInt64` multi-word Myers on shorter pattern, `Some(d)` iff `d <= k` | `V128` `i64x2` multi-word Myers on shorter pattern, `Some(d)` iff `d <= k` | scalar `UInt64` multi-word Myers |

Why `m <= 64` and `1 <= k <= 31` are documented as SWAR rather than `V128`:
one `UInt64` already holds up to 64 pattern bits (or a band of up to 63
diagonals), so Hyyrö's bit-parallel update computes all those DP positions in
parallel using 64-bit machine word parallelism without vector register shuffles.

Why `V128` `i64x2` multi-word is honest but not uniformly faster than scalar:
two `UInt64` words packed in one `V128` are consecutive blocks of the *same*
pattern, so lane 1 depends on lane 0's horizontal carry from the same column.
Computing exact carries inside `V128` evaluates `D0` in two stages and moves
carry bits across `i64x2` lanes, which lengthens the serial carry chain per
pattern bit. On native MSVC (SSE2 baseline) and linear-memory Wasm, local
benchmarks show `own-simd` roughly tying `own-scalar` on some very long inputs
and running slower on others (by roughly 10–60% depending on length/backend),
while both bit-parallel Myers paths are much faster than `core` Wagner–Fischer
DP on medium/long strings. RapidFuzz itself vectorizes across two *independent*
strings in `__m128i` lanes for batch workloads rather than two sequential words
of one string for this reason. Benchmark `simd=false` and `simd=true` on your
target; both return bit-identical exact results.

### Complexity

After trimming remaining lengths `m >= n` for pattern length `m` (or `m_long`,
`m_short` for `distance_within`):

- `distance` with `m <= 64`: `O(n)` Myers word steps, `O(1)` table memory (ASCII)
  or `O(m)` hash table memory (non-ASCII).
- `distance` with `m > 64`: `O(n * ceil(m / 64))` word steps (or half as many
  `i64x2` vector steps in `myers_multi_simd`); space `O(words)` for `VP`/`VN` plus
  `O(distinct * words + cap)` for `PM` and hash table and `O(n)` row offsets.
- `distance_within` with `1 <= k <= 31`: `O(n)` single-word steps in the worst
  case with early exit once `curr > 2k + n - m` (often exits after `O(k)`–scale
  columns on distant strings); space `O(words * min(distinct, 128) + ...)` for
  `PM` and hash table.
- `distance_within` with `32 <= k < m_long`: exact multi-word Myers, same bound
  as `distance` on the shorter remaining length `m_short`.

## Verification

Tested on `native`, `wasm`, `wasm-gc`, and `js`:

- **Python RapidFuzz 4.0.1 oracle**: `rapidfuzz.distance.Levenshtein.distance`
  generated **336 BMP full-distance vectors** and **120 BMP `score_cutoff`
  threshold vectors** embedded in `oracle_test.mbt` (no runtime files, offline
  on every backend). BMP vectors assert equality with our functions (both
  `simd` settings and reversed arguments) and with `core` `edit_distance_str`
  / `edit_distance_str_within`.
- **`moonbitlang/core/diff` differential**: thousands of random pairs mixing
  ASCII, control/NUL code units, Latin accents, CJK, Greek, combining marks,
  and astral emoji, plus raw `unsafe_view` slices splitting surrogate pairs
  (lone high/low surrogates), unaligned offsets with sentinel code units
  outside views, boundary lengths `0..70` and `127, 128, 129, ..., 512, 1000,
  2000`, disjoint alphabets, and negative/zero/`Int32` min/max `max_distance`.
- **Independent textbook Wagner–Fischer full-matrix DP**: cross-checks random
  cases in black-box tests, independent of Myers bit-parallel logic.
- **White-box kernel tests** (`kernels_wbtest.mbt`): single-word Myers for all
  `m` in `1..=64`, forced hash collisions (>40 code units in one bucket),
  multi-word scalar and `V128` `i64x2` parity on odd/even word counts and
  padding lanes, exhaustive-ish `small_band` `(m, n, k)` grid checks, lane-move
  helpers, and SIMD vs scalar affix trim at every mismatch position.
- Local native `--enable-coverage` line coverage on production files is
  **99.25%** overall (`api.mbt` 41/41 = 100%, `simd.mbt` 89/89 = 100%,
  `scalar.mbt` 133/135 = 98.52%; only the two `abort` lines for inputs
  exceeding multi-gigabyte `Int32` scratch limits are uncovered).
- Native and Wasm SIMD helpers deliberately avoid `core/simd`'s closure-based
  `i8x16_shuffle` and `i16x8_eq` bodies.

Run module checks from the repository root:

```sh
moon check ./levenshtein --target all --deny-warn
moon test ./levenshtein --target all
moon test ./levenshtein --target native --enable-coverage
```

Run comparison benchmarks (labels `own-scalar`, `own-simd`, `core`; set
`LEVENSHTEIN_BENCHMARK_REVERSE=1` to reverse per-workload implementation order):

```sh
moon -C benchmarks test levenshtein --target all
moon -C benchmarks bench --target native --release --no-parallelize -p justjavac/benchmarks/levenshtein
```

Benchmark harness source: `benchmarks/levenshtein/benchmark_wbtest.mbt`.
Published CI benchmark report (maintained separately): [BENCHMARK.md](BENCHMARK.md).
All three benchmark adapters pass `StringView` arguments directly with zero
input conversions inside timed callbacks. `<size>` is `max(a.length(), b.length())`
in UTF-16 code units of the shared prepared pair, and `<param>` is `0` for
`distance` workloads or `max_distance` for `distance_within` workloads.

## Performance summary (CI snapshot)

Measured across three OSes and four backends on CI (45 cases per backend, 540 measurements,
attempt 1 on source commit `e5dcc96`). Distances and `<size>` are in **UTF-16 code units**
(matching `core/diff`, not Python code points). All labels receive the same prebuilt
`StringView` pair with zero timed conversion. Full tables and run URLs are in
[BENCHMARK.md](BENCHMARK.md) and `BENCHMARK-DATA.json`.

**Strengths — Myers bit-parallel vs core DP:**
- On unbounded `dist-*` workloads, Myers processes 64 pattern positions per `UInt64` word
  step (`O(n * ceil(m/64))`) instead of core's `O(n * m)` two-row DP. `best-ours` vs `core`
  medians on 512–2K unit ASCII strings are **~60–65x on native**, **~96–99x on linear-memory
  `wasm`**, and **~55–57x on `wasm-gc`** (~26–48x at ~64 units; ~3.5x on `js`). Even scalar
  Myers (`simd=false`) accounts for most of that algorithmic win.

**Weak cases and why:**
- **Multi-word vector Myers (`m > 64` or `k >= 32`) is slower than our own scalar SWAR on
  both native and `wasm`:** CI `SIMD/scalar` medians on `dist-ascii-512` (516 units) and
  `dist-ascii-2k` (2066 units) are **~0.73x on native and ~0.71–0.72x on `wasm`** (case ranges
  roughly 0.43–1.0). `own-simd` still beats `core` DP via the Myers algorithm, but for pure
  single-pair multi-word latency `simd=false` is the faster setting on all backends.
  - Why: vector lane 1 holds the *next sequential block of the same string*, whose bit-0
    input depends on lane 0's bit-63 carry from the same column. Resolving that cross-lane
    carry in SIMD requires evaluating `D0` twice per vector pair (two-stage `D0`), roughly
    doubling serial carry-chain depth per 128 pattern bits, plus cross-lane moves and vector
    loads/stores. Upstream RapidFuzz uses SIMD lanes to run *independent string pairs* in
    parallel for batch APIs, not adjacent words of one pair. For `1 <= k <= 31` both `simd`
    settings share the single-`UInt64` `small_band` inner loop (`SIMD/scalar` ~1.0x).
- **Far over-threshold bounded search on `js` (and marginal on `wasm-gc`):** on `within-far-2k`
  (2048 units, `k = 20`, strings much farther apart than `k`), `core` banded DP exits early
  via its row-minimum bound without building a Myers pattern table, while ours builds the
  pattern bitmask table first. On `js`, `best-ours` vs `core` median is **~0.27x** (and
  `within-wide-512` at `k = 40` is **~0.66x** on `js`, ~0.93x on `wasm-gc`) because pure
  MoonBit pattern packing and JS code-unit indexing cost more than core's early-exiting loop
  before core's DP quadratic cost dominates. `wasm-gc` and `js` use scalar paths for `simd=true`.

## License

MIT. See [LICENSE](LICENSE) and [NOTICE](NOTICE).

This package adapts MIT-licensed algorithms from RapidFuzz 4.0.1:
`Copyright © 2020-present Max Bachmann`, `Copyright © 2011 Adam Cohen`.
MoonBit port and packaging: `Copyright (c) 2026 justjavac`.
`moonbitlang/core/diff` is used only as a test-only differential oracle in
`*_test.mbt` (and as `core` in the comparison benchmark package), never in
production code.
