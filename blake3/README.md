# justjavac/blake3

Unkeyed [BLAKE3](https://blake3.io) cryptographic hashing and extendable-output
(XOF) hashing in pure MoonBit, ported from the official Rust `blake3` crate with
portable `V128` `i32x4` SIMD compression kernels. Production code is pure
MoonBit with no C, assembly, Rust, or FFI stubs.

## Upstream provenance and scope

- Upstream package: `blake3` version **1.8.9**, repository
  [BLAKE3-team/BLAKE3](https://github.com/BLAKE3-team/BLAKE3), `path_in_vcs =
  "crates/blake3"`, pinned revision
  [`3d2992d47ca48a023da9f20dd458d1dadc3ab895`](https://github.com/BLAKE3-team/BLAKE3/tree/3d2992d47ca48a023da9f20dd458d1dadc3ab895/crates/blake3).
- Upstream license expression: `CC0-1.0 OR Apache-2.0 OR Apache-2.0 WITH
  LLVM-exception`. This port chooses **CC0-1.0** for upstream-derived code (full
  text in [`LICENSE-CC0`](LICENSE-CC0)) and licenses original MoonBit
  contributions under **MIT** ([`LICENSE`](LICENSE)). See [`NOTICE`](NOTICE).

Ported upstream components:

- `src/lib.rs` constants and domain flags: `OUT_LEN` (32), `BLOCK_LEN` (64),
  `CHUNK_LEN` (1024), `MAX_DEPTH` (54), `IV`, `CHUNK_START` (1), `CHUNK_END` (2),
  `PARENT` (4), and `ROOT` (8). Keyed, key-derivation, and other flags are not
  exposed by this unkeyed API.
- `src/lib.rs` `Output` and `ChunkState` (`update`, `start_flag`, `output`):
  partial-block buffering, zero-padded final blocks, and direct compression of
  full blocks from the input view while strictly more than 64 bytes remain.
- `src/lib.rs` `Hasher` tree state machine (`update_with_join`, lazy
  `merge_cv_stack` / `push_cv` with `MAX_DEPTH + 1 = 55` stack capacity,
  `final_output` non-consuming right fold, `reset`, `clone` semantics adapted to
  an explicit deep `copy()`), `hash_all_at_once`, and `parent_node_output`.
- `src/lib.rs` `Output` root XOF and `OutputReader` block-counter convention:
  each 64-byte XOF output block compresses the root node with `ROOT` set and the
  **output block counter** (`0, 1, 2, ...`, 64-bit little-endian split into
  state words 12 and 13) replacing the chunk counter. Words 0..7 of output are
  `pre[i] ^ pre[i+8]`; words 8..15 are `pre[i+8] ^ input_cv[i]`. Root XOF block 0's
  first 32 bytes equal the default 32-byte digest.
- `src/portable.rs` scalar `g`, `round`, `compress_pre`, and `compress_xof`
  (`blake3/scalar.mbt`), using seven unrolled rounds with BLAKE3's message
  schedule and `UInt32` wrapping arithmetic.
- `src/rust_sse2.rs` and `src/wasm32_simd.rs` (`blake3/simd.mbt`): both the
  single-state row-SIMD layout and the 4-way transposed parallel layout were
  studied and implemented (see below for exact layouts and dispatch).

Intentional scope and adaptation differences:

- **Unkeyed mode only.** `keyed_hash`, `derive_key`, keyed `Hasher` constructors,
  and keyed `Hasher` flags are not implemented. Do not use `hash` as a substitute
  for BLAKE3 keyed hashing when keyed authentication is required. Upstream
  `test_vectors` `keyed_hash` and `derive_key` fields are therefore not tested as
  public features; all 35 unkeyed `hash` vectors are tested.
- No `rayon` multithreading, `mmap` I/O, `zeroize`, `serde`, `std::io::Write`
  adapters, or `Hash` wrapper type with constant-time equality (return values are
  plain `Bytes`; use a constant-time comparator externally if comparing secret
  MACs from other code).
- Instead of Rust's cursor-mutating `OutputReader`, `hash_xof` and `Hasher::xof`
  return a freshly allocated `Bytes` prefix starting at XOF byte offset 0.
- For multi-chunk subtree reduction to two child chaining values,
  `subtree_pair_bytes` hashes full chunks (four at a time with SIMD where
  enabled) and reduces chaining values bottom-up by pairing adjacent CVs and
  carrying an odd trailing CV unchanged to the next level. This produces exactly
  the canonical BLAKE3 `left_subtree_len` tree (the top two CVs at `count == 2`
  are the root's left and right child chaining values), rather than recursing
  through `compress_subtree_wide` with platform-dependent `simd_degree`.
  Streaming `Hasher` lazy stack contents are therefore identical for
  `simd=true` and `simd=false`.

## Installation and imports

Add to your module:

```sh
moon add justjavac/blake3
```

Import in `moon.pkg`:

```mbt nocheck
import {
  "justjavac/blake3",
}
```

Then use the package alias `@blake3` in MoonBit code.

## Public API

| Declaration | Returns | Semantics |
| --- | --- | --- |
| `hash(data : BytesView, simd~ : Bool = true)` | `Bytes` | Fresh 32-byte unkeyed BLAKE3 digest of `data`. |
| `hash_xof(data : BytesView, length~ : Int32, simd~ : Bool = true)` | `Bytes` | First `length` bytes of the unkeyed XOF stream starting at byte offset 0. Returns empty `Bytes` when `length <= 0`. |
| `Hasher::new(simd~ : Bool = true)` | `Hasher` | Fresh empty streaming hasher retaining `simd`. |
| `Hasher::write(self, data : BytesView)` | `Unit` | Absorbs `data` read-only into the hasher (and all aliases). |
| `Hasher::digest(self)` | `Bytes` | Non-consuming 32-byte digest of everything written so far. |
| `Hasher::xof(self, length~ : Int32)` | `Bytes` | Non-consuming first `length` bytes of root XOF from offset 0 on every call; returns empty `Bytes` for `length <= 0`. |
| `Hasher::reset(self)` | `Unit` | Clears message state back to empty while preserving `simd`; affects aliases. |
| `Hasher::copy(self)` | `Hasher` | Deep independent copy (fresh chunk state, block buffer, CV stack, counters, scratch buffers). |

### Usage examples

```mbt nocheck
// One-shot hashing (borrowed BytesView, no input copy).
let input = b"hello world"
let digest32 : Bytes = @blake3.hash(input)
let digest_scalar : Bytes = @blake3.hash(input, simd=false)
let extended : Bytes = @blake3.hash_xof(input, length=128)
// BLAKE3 XOF property: shorter outputs are prefixes of longer outputs.
assert_eq(extended[:32].to_owned(), digest32)
assert_eq(digest_scalar, digest32)

// Incremental hashing with non-consuming reads and independent snapshots.
let h = @blake3.Hasher::new()
h.write(b"hello")
h.write(b" world")
let branch = h.copy()
assert_eq(h.digest(), @blake3.hash(input))
h.write(b"!")
branch.write(b"?")
assert_eq(h.digest(), @blake3.hash(b"hello world!"))
assert_eq(branch.digest(), @blake3.hash(b"hello world?"))
```

## Algorithm overview

BLAKE3 uses the BLAKE2s compression function modified for a tree hash and XOF:

1. **Compression function.** Each 64-byte block is interpreted as 16
   little-endian `u32` message words `m`. The 16-word chaining state starts as
   `cv[0..8]`, `IV[0..4]`, then `[counter_lo, counter_hi, block_len, flags]`
   (note words 8..11 use the constant `IV[0..4]`, not `cv`). Seven rounds of
   BLAKE2s-style `G` mixing run on columns and diagonals using the schedule
   permutation `[2, 6, 3, 10, 7, 0, 4, 13, 1, 11, 12, 5, 9, 14, 15, 8]` applied
   successively between rounds. Feed-forward XORs `pre[i] ^ pre[i+8]` into the
   first 8 words and `pre[i+8] ^ cv[i]` into the next 8 words -- BLAKE3's chaining
   value is the first 8 words and does **not** XOR `cv[i]` into them (unlike
   BLAKE2s).
2. **Chunks.** Input is split into 1024-byte chunks (`CHUNK_LEN`), each made of
   sixteen 64-byte blocks. `CHUNK_START` (1) marks block 0 of a chunk and
   `CHUNK_END` (2) marks the last block of the chunk (including the only block
   of an empty chunk, which has `block_len = 0` and `CHUNK_START | CHUNK_END`).
   Chunk chaining value compressions use the chunk's 64-bit `chunk_counter`
   (`0` for the first chunk, incrementing per chunk) and leave `CHUNK_END` to
   the last block only.
3. **Tree.** Chaining values of chunks are combined pairwise in BLAKE3's
   canonical left-balanced binary tree: for a subtree of `n > 1` chunks, the
   left subtree has the largest power-of-two number of chunks strictly less
   than `n` (equivalently upstream's `left_subtree_len` in bytes rounded to
   whole 1024-byte chunks). Each parent node compresses the 64-byte block
   `left_cv_bytes_le || right_cv_bytes_le` starting from `IV` with `block_len =
   64`, `counter = 0`, and `flags = PARENT` (4).
4. **Root and XOF.** The root node is the single chunk's `Output` (if input is
   `<= 1024` bytes, so `chunk_counter = 0`) or the final parent `Output`
   (`cv = IV`, `block` = two child CVs, `block_len = 64`, `counter = 0`,
   `flags = PARENT`). Setting `ROOT` (8) on the root's flags produces XOF block
   `k` by compressing with `counter = k` (overriding chunk counter semantics
   with the output block counter). Consequently `hash(data)` equals the first
   32 bytes of `hash_xof(data, length=...)`, and `hash_xof` with `length = 32`
   equals `hash(data)` bit for bit.

## State, ownership, aliasing, and edge semantics

- `Hasher` is an ordinary MoonBit `struct` with reference semantics, exposed
  opaquely (only its type name and public methods appear in `pkg.generated.mbti`;
  its fields are private). Binding `let b = a` makes `a` and `b` refer to the
  **same** mutable hasher: `b.write(...)`, `b.reset()`, or `a.write(...)` mutates
  shared state visible through both names.
- `copy()` performs a deep copy of every mutable buffer (`cv`, 64-byte chunk
  buffer, `cv_stack`, scratch arrays, batch buffers, and counters). Mutating or
  resetting either the original or the copy afterwards has no effect on the
  other. `copy()` itself does not mutate the original.
- `digest()` and `xof(length=...)` are **non-consuming and idempotent** with
  respect to message state. They do not finalize and clear the hasher, and
  `xof` does **not** maintain or advance a reader position: every `xof` call
  starts at XOF byte offset 0 of the currently written message prefix.
  Invariants (tested):
  - `h.digest() == @blake3.hash(prefix_written_so_far, simd=...)` (equal values;
    `Bytes` equality is by content).
  - `h.digest() == h.xof(length=32)` and `h.digest() == @blake3.hash_xof(data, length=32)` for matching input.
  - `h.xof(length=a)` equals the first `a` bytes of `h.xof(length=b)` when
    `0 <= a <= b`.
  - Writing more bytes after `digest()` or `xof()` continues hashing correctly.
- `hash` and `hash_xof` borrow `data` (`BytesView`) read-only and allocate fresh
  `Bytes` results. They accept unaligned views and never read outside the view
  (every load offset is computed from the view's `start_offset()` plus a
  view-relative offset proven to lie inside `data.length()`).
  Streaming `write` borrows `data` only for the duration of the call and retains
  no reference to `data`.
- `hash_xof(data, length=...)` and `h.xof(length=...)` return empty `Bytes` (`0`
  bytes) when `length <= 0` (including negative values and `0`) without
  panicking, raising an error, or performing compression. Maximum `length` is
  bounded by `Int32` (`<= 2^31 - 1` bytes per call). BLAKE3's specification
  defines input length below `2^64` bytes (`2^54` chunks); attempting to exceed
  the 55-entry lazy subtree stack aborts rather than writing out of bounds.
- `reset()` restores the empty unkeyed state (same `digest`/`xof` as a fresh
  hasher) and preserves the `simd` flag chosen at construction.

## SIMD data layouts and backend dispatch

BLAKE3 compresses 16 `u32` words in 7 rounds of `G` mixing. The `V128` `i32x4`
kernels use `@simd.i32x4_add` (wrapping per lane) and `@simd.v128_xor`. All four
rotations (16, 12, 8, 7) use `i32x4_shl`/`i32x4_shr_u` + `v128_or_` on native
(matching `rust_sse2.rs`'s shift-based rotations); on Wasm SIMD rotations 16 and
8 use one constant `@simd.i8x16_shuffle` each (following `wasm32_simd.rs`'s
measured Wasm advantage) while 12 and 7 use shifts.

Native lowering note (inspected in generated native C on this toolchain):
without SSSE3 enabled, `@simd.i8x16_shuffle` falls back to a scalar per-byte
loop over a heap-allocated closure, `@simd.i32x4_const` with runtime values stays
a C function call, and returning `V128` tuples allocates heap tuple objects.
The kernels here avoid all three on native: rotations and lane permutations use
SSE2 load/store and shift/or operations, `V128` values are built with
`i32x4_splat` + `i32x4_replace_lane` (`vec4` helper, which maps to inline SSE2
and Wasm SIMD instructions), and round functions keep state in local `V128`
variables with no tuple returns.

Two distinct vector layouts are used on `native` and linear-memory `wasm` when
`simd=true`, mirroring upstream's division of labor:

1. **Single-state 4x32 row layout** (`compress_pre_simd`, adapted from
   `rust_sse2.rs` / `wasm32_simd.rs` `compress_pre`):
   Four local `V128` variables `r0..r3` hold state rows `state[0..4]`,
   `state[4..8]`, `state[8..12]`, `state[12..16]`; lane `j` of each vector is
   word `j` of a row within **one** compression. Column `G` mixes `(r0, r1, r2,
   r3)` directly. For diagonal `G`, rows 1, 2, 3 are rotated left by 1, 2, 3
   32-bit lanes and mixed with `dx`/`dy` message vectors (`dx` lanes =
   `m[s8], m[s10], m[s12], m[s14]`, `dy` lanes = `m[s9], m[s11], m[s13], m[s15]`),
   then rotated back (`r1` left by 3, `r2` by 2, `r3` by 1). Lane rotation uses
   `v128_store` of the vector at byte offsets 0 and 16 of a 32-byte scratch
   buffer followed by one unaligned `v128_load` at byte offset `4*lanes` on
   native (SSE2 `movdqu` load/store, store-to-load forwarding -- no byte shuffle),
   and one constant `i8x16_shuffle` on Wasm. Message vectors `mx`/`my`/`dx`/`dy`
   are built with `vec4` (`i32x4_splat` + three `i32x4_replace_lane`) from block
   words `m` selected through BLAKE3's seven schedules. Column words `m` are
   loaded once per block from `Bytes` via `unsafe_read_uint32_le` (little-endian
   32-bit loads).
   Used for every sequential block compression when `simd=true` on native/Wasm:
   blocks inside a single chunk (`ChunkState` and leftover full chunks), parent
   pairs left over after groups of four, root digest compression, and remaining
   XOF blocks/tail. There is **no minimum byte threshold** for this row-SIMD path
   on native/Wasm when `simd=true`; even a 64-byte input uses vector row
   compression (matching upstream's SSE2/Wasm-SIMD `compress_in_place` policy).

2. **Four-instance transposed layout** (`hash4_simd`, adapted from upstream
   `hash4` in `rust_sse2.rs` / `wasm32_simd.rs`):
   Here lane `k` (`0..3`) of each `i32x4` vector belongs to **instance `k`**, and
   vector index `j` holds state word `j` of all four instances. For ordinary
   multi-chunk/parent batches (`stride != 0`), `m[w]` is built directly with
   `vec4` from four `unsafe_read_uint32_le` little-endian word loads at
   `start_offset() + base + b*64 + w*4 + k*stride` for `k = 0..3` (lane `k` of
   `m[w]` = word `w` of instance `k`). This replaces upstream's vector-load +
   `transpose_vecs` byte-shuffle transpose with per-lane 32-bit gathers so no
   non-SSSE3 shuffle fallback is invoked on native. When `stride == 0` (XOF
   output blocks sharing one root message block), `m[w]` is simply
   `i32x4_splat` of word `w` of that single block. Per-lane counters are
   `counter + k` (`increment_counter=true`) or `counter`
   (`increment_counter=false`), computed in `UInt64` so low-to-high 32-bit
   counter carries are exact per lane. This layout compresses four independent
   streams of blocks at once:
   - Four independent **full chunks** (16 full blocks each, `stride = 1024`,
     counters `chunk_counter + 0..3`, `CHUNK_START` on block 0 and `CHUNK_END`
     on block 15) in multi-chunk subtree hashing (`hash`, `hash_xof` inputs
     `> 1024` bytes and `Hasher` whole-chunk subtree runs). Batches run while at
     least 4 full chunks remain; the remaining `0..3` full chunks use the
     single-state row-SIMD chunk loop. Thus 4-way chunk SIMD starts when at
     least 4 full chunks are hashed together inside `subtree_pair_bytes`
     (e.g. inputs `>= 4096` bytes for one-shot hashing).
   - Four independent **parent nodes** (one 64-byte parent block each,
     `stride = 64`, counter `0` with `increment_counter=false`, `PARENT` flag)
     during bottom-up subtree reduction whenever a level has at least 4 parent
     pairs remaining (`num_pairs >= 4`). Parent blocks are contiguous 64-byte
     slices of the child-CV byte array (`left_cv || right_cv`), so no per-parent
     block assembly is needed. Remaining `0..3` parent pairs use row SIMD.
   - Four independent **XOF output blocks** (64 output bytes each, counter
     `output_block_counter + k` with `increment_counter=true`, `ROOT` flag set,
     shared root message block via `stride = 0` splats) whenever at least
     **256** XOF output bytes remain to be produced. Remaining `0..3` full
     64-byte XOF blocks and any partial tail `< 64` bytes use single-state row
     SIMD. So `hash_xof` uses 4-way XOF SIMD from `length >= 256` on native/Wasm.

Output vectors from `hash4_simd` are stored with `@simd.v128_store` into a local
temporary byte array and scattered as little-endian 32-bit words to their
contiguous per-instance positions in `out`. Input bounds: every 32-bit word
load from input lies inside the caller-proven view range (64-byte blocks are
read only when a full 64 bytes remain in view; partial chunk tails build words
only from `0..buf_len` valid bytes and zero-pad beyond `buf_len`); `v128_load`
is only ever called on our own 32-byte scratch buffer; partial XOF output tails
write only up to `length` bytes. `i8x16_swizzle` is never used.

### Backend portability table

| Target | `simd=true` (default) | `simd=false` |
| --- | --- | --- |
| `native` | Vector compression via `V128` `i32x4`: row SIMD for all single-compression blocks (including 64-byte inputs), plus 4-way parallel `hash4` for batches of 4 full chunks (in subtrees), 4 parent pairs, and 4 full 64-byte XOF output blocks. Remaining 1-3 instances use row SIMD. | Portable scalar `UInt32` compression only (`compress_pre_scalar`), scalar single-chunk/tree loops. |
| `wasm` (linear-memory Wasm SIMD) | Same layout policy as `native`, compiled to Wasm SIMD `v128` `i32x4` intrinsics; rotations 16 and 8 use single Wasm `i8x16.shuffle` instructions. Requires a Wasm runtime with SIMD (MoonBit's `wasm` target runner provides it). | Portable scalar path. |
| `wasm-gc` | Scalar fallback (`compress_pre_scalar`) for all compressions and scalar loops; no vector kernels compiled. | Scalar path. |
| `js` | Scalar fallback (`compress_pre_scalar`) for all compressions and scalar loops; no vector kernels compiled. | Scalar path. |

On all backends, `simd=true` and `simd=false` return byte-for-byte identical
digests and XOF bytes for the same input.

## Limits and security notes

- Unkeyed hashing only (not a MAC and not key derivation). For authentication,
  use BLAKE3 keyed mode from a full implementation or HMAC with a cryptographic
  hash.
- BLAKE3 is a fast cryptographic hash, not a password hash. Do not use it to
  hash passwords directly.
- XOF outputs shorter than 32 bytes provide correspondingly fewer security bits.
- Digests are returned as ordinary `Bytes` and compared with `assert_eq` in
  tests; `Bytes` equality is not documented as constant-time.
- Total streamed input must stay within BLAKE3's tree depth limit (below `2^64`
  bytes / `2^54` chunks; upstream `MAX_DEPTH = 54`).

## Tests, test vectors, and verification

Verification includes:

- All **35** official BLAKE3 1.8.9 test vector cases from
  [BLAKE3 test vectors](https://github.com/BLAKE3-team/BLAKE3/blob/3d2992d47ca48a023da9f20dd458d1dadc3ab895/test_vectors/test_vectors.json)
  (`input_len`, full 131-byte `hash` hex embedded in `blake3/vectors_test.mbt`
  with no runtime file dependency), with input bytes `i % 251` as specified in
  upstream `src/test.rs` (`paint_test_input`). Tests check `hash` (both `simd`
  settings), `hash_xof` at lengths `0, 1, 31, 32, 33, 63, 64, 65, 128, 131` and
  full vector length, negative `length`, unaligned views with guard bytes, and
  streaming writes at chunk sizes `1, 2, 3, 7, 63, 64, 65, 1023, 1024, 1025, 4096`
  with interleaved non-consuming `digest`/`xof` calls. (`keyed_hash` and
  `derive_key` JSON fields are outside the unkeyed API scope.)
- An independent textbook BLAKE3 reference written for tests directly from the
  specification (byte-array compression, `Array[UInt32]` state, recursive
  canonical `left_subtree_len` tree splitting, spec XOF loop), cross-checked on
  every length `0..1200`, over a thousand chunk/tree boundary lengths with
  unaligned views, XOF lengths up to 4097+ bytes (beyond 64-byte block and
  256-byte SIMD batch boundaries), and randomized streaming schedules.
- Direct white-box tests of `compress_pre_simd` vs `compress_pre_scalar`, `vec4`
  and lane-rotation helpers, and `hash4_simd` in CV and XOF modes across strides, unaligned
  offsets, exact-fit views, counter 32-to-64-bit carry boundaries (such as
  `0xFFFFFFFF` and `0xFFFFFFFD`), non-IV input chaining values, flag
  combinations, partial `block_len`, and sentinel guards around output arrays.

Run from the repository root:

```sh
moon check ./blake3 --target all --deny-warn
moon test ./blake3 --target all
moon test ./blake3 --target native --enable-coverage
moon info ./blake3
moon fmt ./blake3
moon -C benchmarks test blake3 --target all
moon -C benchmarks bench --target native --release --no-parallelize -p justjavac/benchmarks/blake3
```

The comparison benchmark package lives in `benchmarks/blake3` and compares
`own-scalar`, `own-simd`, and `mooncrypt` (`moonbitstack/mooncrypt`'s BLAKE3).
Set `BLAKE3_BENCHMARK_REVERSE=1` to reverse implementation timing order.
Benchmark methodology and CI snapshots are documented by the repository's
benchmark guide; see [BENCHMARK.md](BENCHMARK.md) for published CI results once
generated by the maintainers.

## Performance summary (CI snapshot)

Measured across three OSes and four backends on CI (42 cases per backend, 504 measurements,
attempt 1 on source commit `e5dcc96`). Full tables, run links, and raw statistics are in
[BENCHMARK.md](BENCHMARK.md) and `BENCHMARK-DATA.json`.

**Strengths (multi-chunk inputs on native and linear-memory `wasm`):**
- Once inputs exceed one 1024-byte chunk, four-way parallel `hash4` chunk SIMD and parent/XOF
  batch SIMD engage. At 4 KiB–1 MiB `hash`, `SIMD/scalar` medians are **~2.1–2.4x on native**
  and **~2.5–2.75x on `wasm`**, and `best-ours` is **~6.8–8.0x faster than `mooncrypt`**
  (CI ranges in `BENCHMARK.md` include variation on individual runners).
- Streaming with 4 KiB writes reaches ~2.0x native / ~2.4x `wasm` SIMD speedup over scalar
  (~5.8–7.4x over `mooncrypt`).

**Weak cases and exact causes (performance recorded honestly):**
- **Native single-chunk hashing (`hash` <= 1024 B) and 1024-byte-write streams are slower
  with `simd=true` than with `simd=false`:** native CI `SIMD/scalar` medians are **~0.79x at
  64 B**, **~0.53x at 1024 B**, and **~0.52x on a 1 MiB stream written in 1024-byte chunks**
  (i.e. SIMD is nearly 2x slower than scalar at 1024 B on native).
  - Why: single-chunk work (`ChunkState` over <= 16 serially chained blocks) cannot use
    four-chunk `hash4` batching and instead runs single-state row SIMD (`compress_pre_simd`).
    On native SSE2, `compress_pre_simd` allocates a 32-byte scratch buffer per 64-byte block
    and implements its lane rotations (`lane_rotl1/2/3_v`, chosen to avoid non-SSSE3 byte
    shuffle scalarization) by storing the vector to memory twice and reloading at an
    unaligned offset — 42 lane rotations per block (84 vector stores + 42 vector loads
    through memory) plus splat/`replace_lane` vector assembly every round — inside a serial
    chaining-value dependency chain. Scalar compression does the same chain with single
    register `UInt32` rotate instructions and zero per-block allocation.
  - Linear-memory `wasm` row SIMD uses single `i8x16.shuffle` lane rotations without that
    memory round-trip, so `wasm` 1024 B hashes are slightly ahead of scalar (~1.15x median);
    1024-byte-write streams on `wasm` hover near parity (~1.08x) because each write is one
    chunk and never fills a four-chunk `hash4` batch.
- **`wasm-gc` and `js`:** compression dispatches to scalar for both `simd` values
  (`SIMD/scalar` ~1.0x), though our scalar path still beats `mooncrypt` (~1.6–2.7x).
  For native single-chunk or 1 KiB-chunk streaming latency, `simd=false` is currently faster.

## License and attribution

- Original MoonBit contributions: MIT License (`LICENSE`).
- Portions adapted from upstream `blake3` 1.8.9 (see `NOTICE` for adapted files):
  CC0-1.0 public-domain dedication chosen from upstream's `CC0-1.0 OR
  Apache-2.0 OR Apache-2.0 WITH LLVM-exception` licensing (`LICENSE-CC0`).
