# justjavac/crc32c

Pure-MoonBit CRC-32C (Castagnoli, also known as CRC-32/ISCSI) checksum with
finalized-state continuation and an optional 4-lane `V128` braid kernel.
Licensed under [MIT](LICENSE); braid structure and organization adapted from
`zlib-ng` under the Zlib License (full license text in
[LICENSE-ZLIB](LICENSE-ZLIB), detailed provenance and adaptation notes in
[NOTICE](NOTICE)).

For short executable examples, see [README.mbt.md](README.mbt.md).
For exact compiler-generated signatures, see
[pkg.generated.mbti](pkg.generated.mbti).

## Algorithm and parameters

CRC-32C is the polynomial CRC used by iSCSI (RFC 3720), SCTP, ext4, Btrfs,
and Snappy framing. It differs from the Ethernet/ZIP CRC-32 (`justjavac/crc32`,
polynomial `0x04C11DB7`) only in its generator polynomial and therefore its
error-detection properties and checksum values.

| Parameter | Value |
| --- | --- |
| CRC catalog name | CRC-32/ISCSI (CRC-32C, Castagnoli) |
| Width | 32 bits (`UInt32`) |
| Normal polynomial | `0x1EDC6F41` |
| Reflected polynomial | `0x82F63B78` |
| Input reflection (`refin`) | `true` |
| Output reflection (`refout`) | `true` |
| Raw initial register (standard checksum) | `0xFFFFFFFF` |
| Finalized initial checksum (public `crc` for a fresh stream) | `0x00000000` (`0U`) |
| Final XOR | `0xFFFFFFFF` |
| Empty input checksum | `0x00000000` (`crc32c(b"") == 0`) |
| Check value for `"123456789"` | `0xE3069283` |

### Finalized-state continuation convention

All public states and return values are **finalized checksums** (`UInt32`):

- Internally, raw register `c` starts at `crc ^ 0xFFFFFFFF` and each byte `b` is
  folded reflected (`c = (c >> 8) ^ table[(c ^ b) & 0xFF]`). The returned value is
  `c ^ 0xFFFFFFFF`.
- `crc32c(data)` is `crc32c_update(0U, data)`.
- Passing a previous return value as `crc` continues the stream. Passing `0U`
  starts a fresh standard checksum.
- This matches `gaato/crc`'s `crc32c_update(crc, data)` and zlib-style `crc32(crc, ...)`
  state conventions: callers never invert the register themselves.

Exact algebraic identities (for every `UInt32` `crc` and all byte sequences
`a`, `b`):

- `crc32c_update(0, data, simd=...) == crc32c(data, simd=...)`
- `crc32c_update(crc, b"") == crc` (including any nonzero `crc`; `crc32c(b"") == 0`)
- `crc32c_update(crc32c_update(crc, a), b) == crc32c_update(crc, a ++ b)`
- `crc32c_update(crc32c_update(0, a), b) == crc32c(a ++ b)`

Input is a sequence of bytes supplied as `BytesView`. `Bytes` values and subviews
convert implicitly to `BytesView`; encode strings to bytes explicitly before
hashing. The result is an unsigned `UInt32`; serialize it in the byte order
required by your file or wire format (Snappy and iSCSI CRC fields are commonly
little-endian, which is the caller's choice here).

## Upstream variant and provenance

- Upstream: `zlib-ng` (`https://github.com/zlib-ng/zlib-ng`), version label
  `2.2.4-dev-commit.36f1c629`, commit `36f1c6299900b4268d95c62cd764e68f1d1b7810`.
- Consulted/adapted upstream files: `arch/generic/crc32_braid_c.c` (interleaved
  parallel braid structure after Kadatch and Jenkins, 2010), `crc32_braid_p.h`,
  `crc32_braid_tbl.h` (row layout and polynomial placement rules), and
  `crc32.c` / `crc32_p.h` (finalized continuation and small-tail conventions).
- License: Zlib (`LICENSE-ZLIB`, copyright Jean-loup Gailly and Mark Adler and
  Mark Adler for braid C sources). Adapted portions are marked in `NOTICE` and
  `crc32c/tables.mbt` / `crc32c/simd.mbt`.
- Tables: **no upstream IEEE braid table constants are copied**. Upstream
  `crc32_braid_tbl.h` is generated for `0xEDB88320` (CRC-32 IEEE). All CRC-32C
  tables in this module are derived at module startup from the reflected
  Castagnoli polynomial `0x82F63B78` in pure MoonBit.

## Installation and imports

Once version `0.1.0` is published on Mooncakes, add it to a consuming module:

```text
moon add justjavac/crc32c@0.1.0
```

In the consuming package's `moon.pkg`:

```text
import {
  "justjavac/crc32c",
}
```

The root package's default import alias is `@crc32c`. For source development in
this repository, `moon.work` already includes the local `crc32c/` module. The
module has its own `moon.mod`, `moon.pkg`, documentation, tests, and licenses and
has no external module dependencies (only `moonbitlang/core` packages, including
experimental `moonbitlang/core/simd` on `native` and `wasm` builds).

## Public API

The package exports two non-raising functions and no types, mutable objects, or
error variants:

| Signature | Behavior |
| --- | --- |
| `pub fn crc32c(data : BytesView, simd~ : Bool = true) -> UInt32` | One-shot standard finalized CRC-32C of `data` (equivalent to `crc32c_update(0U, data, simd=simd)`). |
| `pub fn crc32c_update(crc : UInt32, data : BytesView, simd~ : Bool = true) -> UInt32` | Continue finalized checksum `crc` with `data` and return the new finalized checksum; start from `crc = 0U` for a standard checksum. |

Both functions default `simd~` to `true`. Pass `simd=false` to force the scalar
slice-by-8 kernel on every backend.

### Examples

One-shot checksums:

```mbt
test {
  assert_eq(@crc32c.crc32c(b""), 0U)
  assert_eq(@crc32c.crc32c(b"123456789"), 0xE3069283U)
  assert_eq(@crc32c.crc32c(b"123456789", simd=false), 0xE3069283U)
}
```

Streaming continuation from checksums (no hasher allocation needed):

```mbt
test {
  let part1 = @crc32c.crc32c(b"hello")
  let part12 = @crc32c.crc32c_update(part1, b" world")
  assert_eq(part12, 0xC99465AAU)
  assert_eq(part12, @crc32c.crc32c(b"hello world"))
}
```

Arbitrary initial finalized states:

```mbt
test {
  // Starting from a nonzero prior checksum is supported and preserved on empty input.
  assert_eq(@crc32c.crc32c_update(0x12345678U, b""), 0x12345678U)
  // Resuming a saved finalized checksum is identical to one-shot on concatenation.
  let head = @crc32c.crc32c(b"1234")
  assert_eq(@crc32c.crc32c_update(head, b"56789"), 0xE3069283U)
}
```

## State, ownership, and aliasing semantics

- This module is stateless: it defines no mutable structs, hashers, or global
  mutable cursors. All mutable streaming state lives in the caller's `UInt32`
  variable (`let mut acc = 0U; acc = crc32c_update(acc, chunk)`).
- Return values are immutable `UInt32` values. Keeping an old checksum in another
  variable does not alias or prevent later updates; branching a checksum to
  process alternative suffixes requires only copying the `UInt32`.
- `data` is borrowed read-only for the duration of the call. It is never mutated,
  retained after return, or copied into an owned `Bytes` buffer by the library.
- Module-level lookup tables are immutable `FixedArray[UInt32]` values derived
  once at module initialization (deterministic pure arithmetic, no I/O, no FFI)
  and never mutated afterward. They are built outside timed hot loops and are
  never rebuilt per call.
- No key material or sensitive data retention concerns apply to CRC-32C (it is
  not a cryptographic hash or MAC; see Limits).

## Error semantics

Neither function raises and the module defines no error types:

- Every `UInt32` value of `crc` (including `0`, `0xFFFFFFFF`, non-canonical bit
  patterns) is accepted and interpreted in the finalized-state convention.
- Every `BytesView` is valid, including empty views at nonzero offsets,
  unaligned views (`start_offset()` of `0, 1, 3, 7, 15, ...`), and maximum-size
  views representable by `BytesView`.
- All arithmetic uses fixed-width `UInt32` operations (`^`, `>>`, `&`, `<<`); no
  signed overflow or trap can occur. Length arithmetic stays within the
  non-negative `Int` length of `data` (`n - pos >= 8` loop guards avoid `pos + 8`
  wrap concerns).

## Implementation details

### Scalar kernel (`simd=false` and fallback)

`update_scalar_raw` in `crc32c/scalar.mbt` uses **slicing-by-8**:

- Slice tables `0..7` are computed once from `0x82F63B78` (`table[s*256 + b]` is the
  raw register contribution of byte `b` followed by `s` zero bytes from raw state `0`).
- Each 8-byte iteration loads two little-endian `UInt32` words via
  `Bytes::unsafe_read_uint32_le` (intrinsic unaligned-safe little-endian load,
  proven in bounds by `n - pos >= 8`), XORs `c` into the first word, and combines
  eight independent table lookups (`slices 7, 6, ..., 0`) with XORs. This breaks
  the strict one-byte-at-a-time serial table chain into parallel lookups.
- Remaining `0..7` tail bytes use slice `0` with byte-by-byte updates.

### Braid mathematics and `V128` kernel (`simd=true` on `native`/`wasm`)

Braid structure follows Kadatch & Jenkins (2010) as implemented in `zlib-ng`
`crc32_braid_c.c`, with parameters **`BRAID_N = 4`** braids and **`BRAID_W = 4`**
bytes per braid word, so one braid block is `N * W = 16` bytes — exactly one `V128`
vector of four little-endian `u32` words.

For a view of `n` bytes processed over `m = n / 16` full 16-byte blocks:

- Block `k` covers view bytes `[16*k, 16*k + 16)`; its four `i32x4` lanes are the
  little-endian `u32` words `w_{0,k}`, `w_{1,k}`, `w_{2,k}`, `w_{3,k}` of the four
  interleaved braid streams. Braid `j` owns words at byte offsets
  `(k*N + j)*W`, i.e. every 4th word of width 4 bytes.
- Lane registers start at `(c_raw, 0, 0, 0)` where `c_raw = crc ^ 0xFFFFFFFF` is
  the raw initial register (`crc` finalized public initial checksum).
- Each block performs one `v128_load`, one `v128_xor` (`mixed = v_crc ^ blk` so
  lane `j` holds `word_j = crc_j ^ w_{j,k}`), four `i32x4_extract_lane` extracts,
  four `braid_fold4` table folds (4 lookups per lane = 16 lookups per block,
  from slices `15, 14, 13, 12` for bytes `0, 1, 2, 3`), and one `i32x4_const`
  repack. Mathematically `braid_fold4(x)` advances raw register `x` by `N*W = 16`
  zero bytes (`Z^{16}`), which is the exact braid-word step for `N=4, W=4`.
- After the loop, lanes hold partial registers `(c_0, c_1, c_2, c_3)` that already
  include `c_raw`'s shifted contribution in `c_0` (lanes `1..3` started from `0`).
  By CRC linearity over GF(2), the exact raw CRC of the `m` bulk blocks is:

  `c_bulk = c_0 ^ Z^(-4)(c_1) ^ Z^(-8)(c_2) ^ Z^(-12)(c_3)`

  where `Z` is the 1-zero-byte raw shift operator `(c >> 8) ^ table[c & 0xFF]`.
  `Z` is invertible because its one-byte top-byte map is a permutation of
  `0..255`; `Z^(-4*j)` is precomputed once at startup as a 4-slice table
  (`3 * 1024` entries) so each lane back-shift costs four lookups once per call.
  This combine is algebraically equivalent to `zlib-ng`'s last-block
  `crc_word` chain and avoids peeling a special last block from the vector loop.
- The remaining `< 16` bytes (`n - bulk_end`) are folded by `update_scalar_raw`
  starting from `c_bulk`, and the result is XORed with `0xFFFFFFFF` once at the
  public boundary. Below 256 bytes, `simd=true` uses `update_scalar_raw` directly.

The offline Python model of this exact math (both the `Z^(-4*j)` combine and
`zlib-ng`'s `crc_word` chain) was verified to agree with an independent
bit-by-bit reflected CRC-32C oracle on exhaustive lengths `0..600` across eight
offsets, tens of thousands of random lengths/offsets/raw initial states and
large `1 MiB` inputs, all split points of sample messages, and thousands of
multi-chunk streams including empty writes.

### `simd` and backend dispatch matrix

| Backend | `simd=false` (any length) | `simd=true`, view `< 256` bytes | `simd=true`, view `>= 256` bytes | Tail `< 16` bytes on SIMD path |
| --- | --- | --- | --- | --- |
| `native` (Windows MSVC, Linux, macOS; x86-64 SSE2 and ARM64 NEON) | Scalar slice-by-8 | Scalar slice-by-8 (short-input scalar) | `V128` 4-braid vector kernel | Scalar slice-by-8 after combine |
| `wasm` (linear-memory Wasm with SIMD128, e.g. Node.js/Wasmtime) | Scalar slice-by-8 | Scalar slice-by-8 (short-input scalar) | `V128` 4-braid vector kernel | Scalar slice-by-8 after combine |
| `wasm-gc` | Scalar slice-by-8 | Scalar slice-by-8 (backend fallback) | Scalar slice-by-8 (backend fallback) | Scalar slice-by-8 (no SIMD path) |
| `js` (JavaScript / Node.js without Wasm) | Scalar slice-by-8 | Scalar slice-by-8 (backend fallback) | Scalar slice-by-8 (backend fallback) | Scalar slice-by-8 (no SIMD path) |

Additional notes on dispatch behavior:

- `simd=true` on `wasm-gc` and `js` **always** executes the scalar slice-by-8
  kernel (`#cfg(not(any(target="native", target="wasm")))`). The `simd` flag is a
  request, never a guarantee of vector instructions; results are bit-identical
  in every mode.
- Chunk size matters for continuation calls: `crc32c_update(acc, chunk, simd=true)`
  dispatches on `chunk.length()`, not on total stream length. A 1 MiB stream fed
  in 64-byte chunks uses scalar slice-by-8 for every chunk on all backends.
- `native` on x86-64 lowers `@simd` operations through `moonbit_simd.h`'s SSE2
  fast paths (`movdqu` unaligned load, `pxor`, `pshufd`/`movd` lane extract,
  register pack via `_mm_set_epi64x`). On `native` ARM64 (`MOONBIT_V128_NEON`) the
  corresponding NEON instructions are used. No CPU feature detection or runtime
  dispatch to SSE4.2/AVX/PCLMUL is needed or performed.

### SIMD safety, bounds, alignment, and portability

- Every vector load `@simd.v128_load(fa, base + pos)` runs only while
  `pos < bulk_end` where `bulk_end = (n / 16) * 16`, so `pos + 16 <= bulk_end <= n`.
  The 16 loaded bytes therefore lie strictly inside `[base, base + n)` of the
  borrowed view — never before `view.start_offset()` and never at or past
  `view.start_offset() + view.length()` — and inside `buffer.length()`.
- `v128_load` uses unaligned load instructions (`movdqu` / `vld1q` / `v128.load`),
  so unaligned views (`check-4k-off1` with `offset = 1`, or any odd byte offset)
  are safe without copying or alignment fixups.
- Backing-relative indexing uses `data.data()` together with `data.start_offset()`
  (`base + pos`) for `v128_load` and `unsafe_read_uint32_le`, and view-relative
  indexing `pos` for the tail `unsafe_get` — `start_offset()` is never added twice.
- Byte-lane extraction uses `i32x4_extract_lane` with constant lane indices
  `0, 1, 2, 3`. **Neither `@simd.i8x16_shuffle` nor `@simd.i8x16_swizzle` is used
  anywhere on `native`**, avoiding the scalar fallback that generic byte shuffle
  hits without SSSE3 and never assuming `pshufb`. No cross-element pointer casts
  are used: `bytes_as_fixedarray` is the same-byte-type `Bytes -> FixedArray[Byte]`
  `%identity` view conversion used by sibling modules for read-only `@simd` loads.
- No heap allocation occurs in the braid block loop or scalar slice-by-8 loop
  (no tuples, no arrays, no `V128` temporaries escaping to heap; `V128` values are
  local values built and consumed in registers). Tables are module-level `let`
  `FixedArray[UInt32]` allocated once at module initialization.
- Neither path uses SSE4.2 `crc32` hardware instructions (which compute IEEE
  polynomial anyway, not Castagnoli) or carry-less multiplication (`PCLMULQDQ`).
  All CRC arithmetic is portable table lookup and bitwise XOR/shift math.

## Limits

- CRC-32C is a 32-bit non-cryptographic checksum for error detection. It is not
  collision-resistant, not preimage-resistant, and must not be used for security,
  authentication, or integrity against adversaries.
- Input length is bounded by `BytesView` / `Int` length (platform memory size);
  there is no `UInt64` byte counter because this module exposes only stateless
  checksum continuation, not a length-tracking streaming hasher.
- Callers combining separately computed suffix checksums by length
  (`crc32_combine` style block combination) should use `crc32c_update` by passing
  actual bytes, or write their own GF(2) shift-matrix combiner with the CRC-32C
  polynomial; this module deliberately keeps a minimal two-function public API.
- Runtime behavior on non-`native`/non-`wasm` targets depends on `BytesView`
  indexing speed for slice-by-8 word loads (uses `unsafe_read_uint32_le` intrinsic
  and `unsafe_get`, never building intermediate `Bytes` copies).

## Tests and benchmarking

Correctness tests run on GitHub Actions CI across `native`, `wasm`, `wasm-gc`,
and `js` on Windows, Linux, and macOS (never relying on local execution claims):

- Standard and catalog KATs (`""` -> `0x00000000`, `"123456789"` -> `0xE3069283`,
  `"a"` -> `0xC1D04330`, `"abc"` -> `0x364B3FB7`, `bytes(0..255)` -> `0x9C44184B`,
  and other Python-oracle-checked vectors).
- More than 2,100 unique `(length, offset)` vectors from an offline Python
  CRC-32C oracle (exhaustive lengths `0..600` at offset `0`, unaligned offsets
  `1, 2, 3, 7, 15, 16, 31`, braid/block boundary lengths up to `65536`), plus
  320 nonzero-initial-state vectors and four `1 MiB` vectors at offsets
  `0, 1, 3, 15` and other large sizes.
- Canary-backed views where bytes outside the view are non-zero, and paired
  `0x00` vs `0xFF` sentinel buffers around views to prove no out-of-view reads
  affect results, plus `view.to_owned()` equality and input non-mutation checks.
- Continuation and concatenation laws across all split points, fixed chunk
  sizes, random splits with zero-length updates, arbitrary nonzero initial
  states, and scalar/SIMD cross-mode combinations.
- Whitebox tests against an independent bitwise (table-free) CRC-32C oracle:
  all 4,096 slicing table entries, all braid fold properties, two-sided inverse
  properties of `Z^(-4*j)` combine tables, and direct private SIMD kernel parity
  on raw (non-finalized-converted) states, gated with
  `#cfg(any(target="native", target="wasm"))`.

Benchmark adapters live in `benchmarks/crc32c/` (development-only `benchmarks`
module). They compare three labels over 12 fixed `(workload, size, param)` shapes
(36 cases per backend):

- `own-scalar`: `@crc32c.crc32c(view, simd=false)` / `crc32c_update(acc, chunk, simd=false)`
- `own-simd`: `@crc32c.crc32c(view, simd=true)` / `crc32c_update(acc, chunk, simd=true)`
- `gaato`: `gaato/crc@0.1.1` `@gcrc.crc32c_update` (slice-by-8), cross-checked in
  tests against `mooncrypt@0.5.2` `sum/crc32` `Castagnoli` (`@mc_crc`).

`check-*` cases (`check-empty` 0 B, `check-16` 16 B, `check-64` 64 B, `check-256`
256 B, `check-4k` 4 KiB, `check-4k-off1` 4 KiB at offset 1, `check-64k` 64 KiB,
`check-1m` 1 MiB) time one-shot calls on borrowed views; `cont-*` cases
(`cont-64k` with 1024 B and 4096 B chunks, `cont-1m` with 16384 B chunks,
`cont-small-chunks` with 64 B chunks) time `crc32c_update` loops over pre-sliced
chunks starting from `acc = 0U` inside timing. `check-empty`, `check-16`, and
`check-64` are latency cases reported in nanoseconds (`byte_count = 0`); other
cases are throughput in GiB/s of input bytes. `verify()` checks exact equality
against embedded Python oracle `UInt32` values and against `gaato` and
`mooncrypt` outside timing, and results are kept observable via a dedicated
`@bench` keep sink. Release measurements run sequentially per backend with
`--no-parallelize`; setting `CRC32C_BENCHMARK_REVERSE=1` reverses case iteration
order without changing case names. Measured CI results and full snapshots belong
in `BENCHMARK.md` and `BENCHMARK-DATA.json` after CI runs; no local or unmeasured
timings are claimed here.

## References

- [zlib-ng](https://github.com/zlib-ng/zlib-ng) commit `36f1c6299900b4268d95c62cd764e68f1d1b7810`
  (`arch/generic/crc32_braid_c.c`, `crc32_braid_p.h`, `crc32_braid_tbl.h`, Zlib license)
- Kadatch and Jenkins (2010), *Everything we know about CRC but afraid to forget*,
  and Mark Adler's `doc/crc-doc.1.0.pdf` in zlib/zlib-ng (CRC braiding and combining)
- [RFC 3720 (iSCSI)](https://www.rfc-editor.org/rfc/rfc3720.html), Appendix B.4 (CRC-32C / Castagnoli)
- [CRC RevEng catalogue: CRC-32/ISCSI](https://reveng.sourceforge.io/crc-catalogue/all.htm#crc.cat-bits.32)
- Sibling IEEE CRC-32 module: [../crc32/README.md](../crc32/README.md)

## Performance summary (CI snapshot)

All numbers below come from the GitHub Actions CI snapshot (four backends `native`, `wasm`, `wasm-gc`, `js` across Linux, macOS, and Windows; 36 cases per backend, `432` summaries per module). `SIMD/scalar` = `mean(own-scalar)/mean(own-simd)`; `best/ref` = `best-ours vs fastest comparison`. Ratios above 1 mean ours (or SIMD) is faster. Full 12-environment tables, unrounded statistics, and CV markers are in [`BENCHMARK.md`](BENCHMARK.md); complete JSON is in [`BENCHMARK-DATA.json`](BENCHMARK-DATA.json).

- **Parity with `gaato`, not SIMD wins:** `gaato` `crc32c_update` and our `own-scalar` are both scalar slice-by-8, so `own-scalar` ties `gaato` on native (`best/ref`/`sc/ref` median `~1.00`) and on `wasm` (`~1.00`), trails by ~11% on `wasm-gc` (`best/ref` median `~0.89`), and leads by ~10% on `js` (`~1.10`).
- **Weak SIMD braid (`SIMD/scalar` < 1 overall):** 4-lane `i32x4` braid has `SIMD/scalar` median `0.92` on native and `0.85` on `wasm` for `>=256 B` views (Linux native slightly positive at `~1.02x` OS median; macOS ~`0.85x`, Windows ~`0.92x`). Braid still does 16 scalar table lookups per 16 bytes plus per-block lane extract/repack round trips, with no SSE4.2 `crc32` or PCLMULQDQ available portably. Prefer `simd=false` on `wasm`/macOS.
- **Flat below threshold / noisy tiny cases:** views `<256 B` and 64-byte continuation chunks run slice-by-8 under both labels (`SIMD/scalar` ~1.0); `js` `check-empty` `SIMD/scalar` `0.54*` is sub-10 ns timer noise at high CV (`wasm-gc`/`js` median CV ~`4.3-4.4%`).

- Snapshot provenance: one GitHub Actions `workflow_dispatch` run [51843333627](https://github.com/justjavac/moonbit-simd/actions/runs/51843333627) (`run_attempt = 1`, `source_commit = f2970cb37d17bfd21c502bb296fb1c834c8c6fe6`, `working_tree_dirty = false`). All three OS records inside this module share that single `run_id`, commit, and attempt and cover all four backends (`native`, `wasm`, `wasm-gc`, `js`) with all 36 cases each (`3 x 4 x 36 = 432` summaries; core runner calibrated batching with `runs = 10` batch samples). Across the 10 new modules each module's snapshot comes from its own single-library dispatch, so `run_id` differs across modules while `source_commit` and toolchain are shared: CI pinned immutable toolchain `1.0.0-rc3+db98f2bb1-nightly` (`moon 0.1.20261223`), Node `v24.24.0` on all three OSes. Runner CPUs: Linux `AMD EPYC 9V74 80-Core Processor`, macOS `Apple M1 (Virtual)` (`arm64`), Windows `AMD EPYC 7763 64-Core Processor`. Median sample CV (`std_dev_pct`) per backend is native `0.58%`, `wasm` `2.50%`, `wasm-gc` `4.28%`, `js` `4.44%`; `176/432` summaries have CV >= 5% (native `33/108`, `wasm` `40/108`, `wasm-gc` `52/108`, `js` `51/108`). Upstream and comparison package versions, licenses, and adapter descriptions are recorded in the header and JSON of this module's report.
