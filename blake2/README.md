# justjavac/blake2

Pure MoonBit BLAKE2b (`blake2b`) hashing and MAC with streaming state, ported
from Rust [`blake2b_simd`](https://github.com/oconnor663/blake2_simd) **1.0.5**
(commit `47714dc3c424e82213d7f2eb4a833e3843017be5`, `path_in_vcs = "blake2b"`,
MIT license by Jack O'Connor). Vector compression uses portable MoonBit `V128`
`i64x2` intrinsics with backend-specific lowering: native SSE2 lane operations
without SSSE3 byte shuffles, and single-instruction Wasm SIMD shuffles.

## Upstream and ported scope

In scope:

- Single-stream **sequential BLAKE2b** (`fanout = 1`, `max_depth = 1`, `last_node = false`,
  zero `salt`, zero `personalization`, zero `max_leaf_length`, `node_offset = 0`,
  `node_depth = 0`, `inner_hash_length = 0`).
- Unkeyed hashing and keyed hashing (MAC mode) with keys of `1..=64` bytes.
  An empty key is unkeyed BLAKE2b.
- Variable digest size `1..=64` bytes. The digest length is XORed into parameter
  block word 0, so `length = 32` is BLAKE2b-256, **not** the first 32 bytes of
  BLAKE2b-512. Shorter outputs are therefore not prefixes of longer outputs.
- One-shot `hash`, incremental `Hasher` (`write`, non-consuming `digest`,
  `reset`, `copy`).

Out of scope (by design):

- BLAKE2s (`blake2s_simd`), BLAKE2bp / BLAKE2sp parallel tree hashing, non-sequential
  tree parameters, custom salt or personalization.
- Runtime CPU feature detection, AVX2 multi-block kernels, and parallel hashing of
  independent streams (`compress2_loop` / `many`). On `native` and `wasm`,
  `simd=true` runs a real single-stream `V128` `i64x2` kernel, never a hidden scalar
  stub.
- Constant-time digest equality wrapper: upstream Rust `Hash` compares with
  `constant_time_eq`, whereas `hash`/`digest` return ordinary MoonBit `Bytes`.
  If comparing MAC tags against attacker-supplied tags, use a constant-time
  comparison routine in your protocol layer.

## Installation and imports

Add the module:

```bash
moon add justjavac/blake2
```

Import the package in `moon.pkg`:

```text
import {
  "justjavac/blake2",
}
```

Production code has no third-party dependencies and uses only core builtins and
`moonbitlang/core/simd` (experimental package permission is configured inside this
module's own `moon.pkg`).

## Public API

| Declaration | Signature | Meaning |
| --- | --- | --- |
| `Blake2Error` | `pub(all) suberror Blake2Error` | `InvalidLength(length~ : Int32)` or `InvalidKeyLength(length~ : Int32)`; derives `Eq`, `Debug`, implements `Show` and `to_string()` |
| `hash` | `(input : BytesView, length~ : Int32 = 64, key~ : BytesView = b"", simd~ : Bool = true) -> Bytes raise Blake2Error` | One-shot BLAKE2b digest of exactly `length` bytes |
| `Hasher` | opaque `type` in `pkg.generated.mbti` (private fields) | Reference-typed incremental hasher |
| `Hasher::new` | `(length~ : Int32 = 64, key~ : BytesView = b"", simd~ : Bool = true) -> Hasher raise Blake2Error` | Fresh hasher with parameter block and optional key block preloaded |
| `Hasher::write` | `(self : Hasher, data : BytesView) -> Unit` | Absorbs bytes; full-block deferral keeps the last block uncompressed |
| `Hasher::digest` | `(self : Hasher) -> Bytes` | Non-consuming digest of everything written so far |
| `Hasher::reset` | `(self : Hasher) -> Unit` | Restores initial chaining state, key block (if any), buffer position, and zero counter |
| `Hasher::copy` | `(self : Hasher) -> Hasher` | Independent deep copy of all mutable arrays and the counter |

Exact semantics:

- `hash` returns freshly allocated `Bytes` of exact `length` bytes (`length` field
  in bytes, not bits), independent of `input`'s backing buffer. `input` and `key`
  are borrowed read-only during the call and never mutated or retained.
- `Hasher::digest()` returns a fresh `Bytes` of exact configured `length`. It is
  idempotent and non-consuming: calling `digest()` repeatedly returns identical
  bytes, and `write()` afterwards continues hashing from the same logical state.
- `reset()` restores the initial `init_h` snapshot and the initial 128-byte
  buffer snapshot (`init_used = 128` with zero-padded key when keyed; `init_used = 0`
  and zero buffer when unkeyed), resets the 128-bit byte counter to zero, and
  preserves `length` and `simd`.

## State, ownership, and aliasing

MoonBit structs have reference semantics. `let b = a` makes `b` an alias of the
same `Hasher`: `write` or `reset` through `a` affects `b` too. `copy()` allocates
new backing arrays for `h`, `init_h`, `buf`, `init_buf`, and a new `ByteCounter`
object, so mutating, resetting, or finalizing the copy never affects the original
(or vice versa). `digest()` only touches transient local copies (`h_copy` and a
fresh zero-padded 128-byte block), never `self.h`, `self.buf`, `self.used`, or the
counter.

`Hasher::new` copies key bytes immediately into an internal zero-padded
128-byte `init_buf` and mixes key length into `init_h`. It retains **no** reference
to the caller's `key` view or backing `Bytes`: mutating the caller's key buffer
after `new()` has no effect on the hasher.

## Errors and edge rules

Validation runs before any input bytes are read or hashed:

- `length < 1` or `length > 64` raises `InvalidLength(length=length)`. This covers
  `length = 0`, negative lengths, and `length > 64`.
- `key.length() > 64` raises `InvalidKeyLength(length=key.length())`.
- If both are invalid, `InvalidLength` is raised first because `length` is checked first.
- `length` fields in `Blake2Error` carry the rejected **byte length** (`Int32`), not an
  input position or error offset. Byte positions in this module are always
  zero-based **byte offsets relative to the start of the supplied `BytesView`**
  (never absolute indices into a backing `Bytes`, and never UTF-16 code units).
  Subviews with non-zero `start_offset()` hash exactly the view's bytes, identically
  to a copied standalone buffer.

Boundary behavior (BLAKE2b specification, matching `hashlib.blake2b` and `mooncrypt`):

- Unkeyed empty input compresses one zero-padded 128-byte block with byte counter
  `t = 0` and `f0` set.
- Keyed empty input compresses the zero-padded 128-byte key block itself as the
  final block with byte counter `t = 128` and `f0` set.
- Keyed non-empty input compresses the 128-byte key block first (non-final) with
  counter `t = 128`. Subsequent counters add 128 per full block and the final
  block's valid byte count (`1..=128`) at `digest()` time, so `t` equals total bytes
  fed to compression including the 128-byte key block. The 128-bit counter is a
  `(t0, t1)` pair (`t0` low, `t1` high) with unsigned carry from `t0` into `t1`.
- Full-block deferral: `write` never compresses a full 128-byte buffer merely
  because it is full. A full buffer is compressed only when more input follows in
  the same or a later non-empty `write`; `write(b"")` never triggers compression.
  The final block is always compressed in `digest()` with `f0 = 0xFFFFFFFFFFFFFFFF`
  (`f1` / `last_node` stays `0`).

## Backend portability and `simd` dispatch matrix

Supported OS and target combinations: Windows, Linux, macOS on `native`, `wasm`,
`wasm-gc`, and `js`. All four backends produce identical digests for the same
`(input, length, key)`; `simd=false` and `simd=true` always agree.

| Backend | `simd=false` | `simd=true` | `V128` instructions used |
| --- | --- | --- | --- |
| `native` (Windows/Linux/macOS) | Scalar straight-line `UInt64` rounds | Real `i64x2` SIMD compression kernel | SSE2 baseline only: `paddq`, `pxor`, `por`, `psllq`, `psrlq`, `punpck*`/`movsd` lane ops, `movq` 64-bit loads; no SSSE3 `pshufb`, no `i8x16_shuffle` |
| `wasm` (linear-memory Wasm SIMD) | Scalar straight-line `UInt64` rounds | Real `i64x2` SIMD compression kernel | `i64x2.add`, `v128.xor`, `v128.or`, `i64x2.shl`, `i64x2.shr_u`, `v128.load64_lane`/`load64_zero`, `i8x16.shuffle` for `align64x2` and `i64x2` splat/replace |
| `wasm-gc` | Scalar straight-line `UInt64` rounds | Scalar fallback (same kernel as `simd=false`) | None (`V128` declarations compiled out with `#cfg`) |
| `js` | Scalar straight-line `UInt64` rounds | Scalar fallback (same kernel as `simd=false`) | None (`V128` declarations compiled out with `#cfg`) |

Note that on `native` (for example x86-64 MSVC) the toolchain's SIMD baseline is
SSE2 without SSSE3: generic `@simd.i8x16_shuffle` and `@simd.i8x16_swizzle` lower
to a per-byte scalar fallback loop with a heap-allocated closure. Our native SIMD
kernel therefore never calls `i8x16_shuffle` or `swizzle`.

## Algorithm and SIMD kernel notes

- Parameter block initialization: `h[i] = IV[i]` with
  `h[0] = IV[0] ^ 0x01010000 ^ (key_length << 8) ^ digest_length`
  (`0x01010000` packs `fanout = 1` at byte 2 and `max_depth = 1` at byte 3).
  `IV` and the 10 unique `SIGMA` rows (12 rounds, rows 10 and 11 repeat rows 0 and 1)
  are taken directly from upstream `lib.rs` and cross-checked against Python
  `hashlib.blake2b`.
- Compression state has 16 64-bit words `v[0..16]`: `v[0..8] = h[0..8]`,
  `v[8..12] = IV[0..4]`, `v[12] = IV[4] ^ t0`, `v[13] = IV[5] ^ t1`,
  `v[14] = IV[6] ^ f0`, `v[15] = IV[7]`. Each round applies 4 column G functions
  then 4 diagonal G functions; G does wrapping `+` modulo `2^64` and XOR with
  rotate-right constants `32`, `24`, `16`, `63` (note BLAKE2b's last rotation is
  63, unlike BLAKE2s/BLAKE3's 7 or 8). Feed-forward sets `h[i] ^= v[i] ^ v[i+8]`.
- Scalar kernel (`blake2/scalar.mbt`): all 12 rounds are generated straight-line
  on local `UInt64` bindings `m0..m15` and `v0..v15` (script-generated from upstream
  IV/SIGMA), so there is no `FixedArray` round state, no schedule array lookup, no
  bounds checks in rounds, and no tuple return allocation. The C compiler lowers
  constant-shift `(x >> n) | (x << (64 - n))` to a single hardware rotate.
- SIMD kernel (`blake2/simd.mbt`): eight local `V128` (`i64x2`) registers hold
  canonical word pairs `[w0,w1]`, `[w2,w3]`, ..., `[w14,w15]`. Each `i64x2` lane
  runs one independent G function, so two G calls mix in parallel per `g` step
  with micro-steps interleaved for instruction-level parallelism. Diagonal steps
  permute the `b` and `d` pairs via `align64x2(x, y) = [x_hi, y_lo]` and invert
  that permutation afterwards (only register bindings for `c` swap, costing zero
  instructions). Message pairs are loaded with unaligned-safe 64-bit lane loads
  (`v128_load64_lane` over `v128_load64_zero`). `f0` (all-ones when final, else zero)
  is XORed into `IV[6]` in lane 0 (`v14`) of the final `v` pair while lane 1 (`v15`)
  keeps `IV[7]` (`f1`/`last_node` = 0). Every state and temporary value is a local `V128`;
  generated native code has no per-round heap allocations, tuples, or closures.
  `bytes_as_fixedarray` (`%identity` between `Bytes` and `FixedArray[Byte]`) is
  only compiled on `native` and linear-memory `wasm` (same backing layout, same
  convention as core `crypto/sha512/sha512_simd.mbt`).

## Performance expectations and weak-case caveats

Measured numbers belong in `BENCHMARK.md` (generated from CI snapshots, not in
this README). Qualitatively:

- BLAKE2b single-stream compression is a serial 12-round dependency chain on 8
  chaining words; it cannot be parallelized across independent blocks the way
  BLAKE3 chunk trees can. SIMD here parallelizes **pairs of G functions inside one
  compression** (2 lanes of `i64x2`), not multiple independent blocks.
- On `native` x86-64 SSE2, scalar `UInt64` rotations compile to single-cycle `ror`
  instructions, whereas portable `i64x2` rotations lower to shift + shift + OR
  sequences and diagonal steps also execute lane permutations (`align64x2`).
  Consequently `own-simd` on `native` can be **slower** than `own-scalar` on bulk
  hashing; `simd=true` still executes the genuine `V128` SIMD kernel on `native`
  and `wasm` so benchmarks measure the SIMD path directly and honestly.
- On `wasm` with SIMD enabled, `i8x16.shuffle` diagonal permutations are single
  instructions and `i64x2` lane loads are single instructions, improving the SIMD
  path's balance relative to native SSE2.
- On `wasm-gc` and `js`, `simd=true` is a scalar fallback and only pays an
  immutable boolean branch per block; expect throughput similar to `simd=false`.
- Very short inputs (64 bytes or less) are dominated by one compression call and
  small fixed setup (initial state, key block if keyed, digest allocation) rather
  than steady-state loop throughput. Streaming with tiny chunks (for example 128
  byte writes) includes buffer copy and per-`write` call overhead; `mooncrypt`
  performs a similar buffering loop with a different implementation (`compress64`
  over `FixedArray[UInt64]` with `Array[Byte]` result construction in `finish()`).

## Tests and verification

- `blake2/vectors_test.mbt`: offline ground-truth vectors generated with Python
  stdlib `hashlib.blake2b` (OpenSSL implementation, independent of this port),
  including the RFC 7693 empty BLAKE2b-512 digest computed by Python. Covers
  unkeyed and keyed combinations, `digest_size` in `1..=64`, message block and
  tail boundaries, and asserts both `simd=false` and `simd=true`.
- `blake2/blake2_test.mbt`: black-box public API tests through `@blake2` for
  streaming chunk sizes, unaligned offsets `0..31`, repeated non-consuming
  `digest()` with continued `write`, `reset()` with keyed/unkeyed modes and key
  buffer mutation independence, `copy()` independence, `simd` parity, and exact
  `Blake2Error` variants and `Show`/`to_string` messages.
- `blake2/kernels_wbtest.mbt`: whitebox parity between `compress_block_scalar`,
  `compress_block_simd` (where compiled), and public `hash` across block offsets,
  counters including `UInt64` wraparound, `ByteCounter` carry logic, and `t0`/`t1`
  counter boundary states.
- `benchmarks/blake2/benchmark_wbtest.mbt`: non-bench `test` on all four backends
  cross-checks our `hash`/`Hasher` against `moonbitstack/mooncrypt@0.5.2`
  (`@mc_blake2.hash` and `@mc_blake2.Hasher::new(...).finish()`, default
  `kind = Blake2b`) and Python `hashlib` vectors on hundreds of combinations, and
  runs `verify()` for every benchmark case.

Scoped validation commands:

```bash
moon fmt ./blake2
moon info ./blake2
moon check ./blake2 --target all --deny-warn
moon test ./blake2 --target all
moon test ./blake2 --target native --enable-coverage
moon -C benchmarks test --target all blake2
```

## Benchmark methodology summary

The benchmark adapter lives in `benchmarks/blake2/benchmark_wbtest.mbt` and runs
under `moon bench` (release mode, `--no-parallelize`):

- Inventory: 17 fixed `(workload, size, param)` triples times 3 labels
  (`own-scalar`, `own-simd`, `mooncrypt`) = **51 cases per backend**, named
  `<workload>:<implementation>:<size>:<param>`.
- Labels map to `hash(..., simd=false)` (`own-scalar`), `hash(..., simd=true)`
  (`own-simd`), and `@mc_blake2.hash(..., len=L, key=K)` / `@mc_blake2.Hasher::new(len=L, key=K)`
  (`mooncrypt`, default `kind` is `Blake2b`, explicit `len` always passed).
- Non-stream `hash-*` cases treat `param` (`0` or `1`) as input view byte offset
  and `size` as view byte length, with prebuilt `BytesView` inputs outside the
  timer. `hash-keyed` uses `length = 32` and a fixed deterministic 32-byte key;
  `hash-len32` uses `length = 32` unkeyed; other `hash-*` use `length = 64`.
- `stream-*` cases treat `param` as chunk byte size (each divides `size`
  evenly). Pre-sliced `Array[BytesView]` chunks are built outside timing; each
  timed iteration creates a fresh hasher inside the timer, writes all chunks,
  calls non-consuming `.digest()` (ours) or `.finish()` (`mooncrypt`, also
  non-consuming), and keeps the result with `bench.keep`. State construction,
  writes, finalization, and digest allocation are therefore inside the measured
  region for streaming cases and inside the one-shot call for `hash-*` cases.
- Every case's `verify()` runs before timing (outside timed closures), checks
  all three implementations produce equal `Bytes` and equal our reference
  `@blake2.hash`, and non-bench tests assert 51 pairwise-distinct names and run
  `verify()` on every case.
- Set `BLAKE2_BENCHMARK_REVERSE=1` to reverse case iteration order without
  changing case names. Structured JSON is emitted with the `BENCHMARK_RESULTS `
  marker from `bench.dump_summaries()`.

Published CI snapshots (when generated by the parent integration workflow) are
recorded in [BENCHMARK.md](BENCHMARK.md) and `BENCHMARK-DATA.json` for this
module. Local dry-run numbers are not a CI snapshot.


## Performance summary (CI snapshot)

Measured on GitHub Actions across three systems (`linux` x86-64, `macos` ARM64 Apple M1,
`windows` x86-64) and four backends (`native`, `wasm`, `wasm-gc`, `js`), 51 cases per
backend (612 measurements) on source commit
[`c2160bd`](https://github.com/justjavac/moonbit-simd/commit/c2160bd95a413e1f2b3a8b77ed53c73049a985bb)
from [CI run 51629197388](https://github.com/justjavac/moonbit-simd/actions/runs/51629197388)
(attempt 1, all three OS records from this one run). Full data is in
[BENCHMARK.md](BENCHMARK.md) and [BENCHMARK-DATA.json](BENCHMARK-DATA.json).
Ratios are 3-OS medians above 1 = ours faster; CV >= 5% is marked `*`.

- **Strong against `mooncrypt` via scalar kernel:** `own-scalar` beats `mooncrypt` by **~5.0x native median** (per OS 5.02x Linux, 3.12x macOS, 6.30x Windows on `hash-bulk`), **~14x on `wasm`** (`hash-bulk` ~13.7-15.2x per OS), and **~3.1x on `wasm-gc`** (all `simd` settings there). Straight-line local-variable rounds with hardware `ror` and zero-copy digest return beat `mooncrypt`'s `FixedArray`/`sigma` indexing and `Array[Byte]` push finalization. Even `own-simd` beats `mooncrypt` on native (**2.42x** on 1 MiB bulk) and `wasm` (**4.40x**).
- **Weak / SIMD slower than scalar:**
  - The real `i64x2` SIMD kernel is **slower than our own scalar** on both `native` and `wasm`: `SIMD/scalar` speedup medians on bulk are **~0.49x on native** (Linux 0.49x, Windows 0.37x, macOS ARM64 0.77x) and **~0.29-0.31x on `wasm`**. Portable `V128` has no single-instruction 64-bit rotate (each rotate = shift+shift+or vs scalar `ror`), diagonal steps need lane permutes, and BLAKE2b blocks chain serially (no cross-block lane parallelism). `simd=true` on `native`/`wasm` still runs the real vector kernel as documented; callers wanting maximum single-stream throughput on those backends should pass `simd=false`.
  - **On `js` we are ~5-6x slower than `mooncrypt`** (`best-ours vs mooncrypt` ~0.16x on >=1 KiB, 0.23x at 64 B): our `UInt64` BigInt straight-line function compiles to **104 KB of JS with ~1,180 `let` bindings**, exceeding V8's optimization bytecode budget and spilling BigInt pointers, whereas `mooncrypt` uses a compact **~4.6 KB loop** (~39 `let`s). Native Wasm `i64` avoids BigInt heap allocation, which is why our scalar is 1.37-1.72 ms/MiB on `wasm-gc` vs 750-1088 ms/MiB on `js`.

## License

MIT: see `LICENSE` (original MoonBit contributions, `Copyright (c) 2026 justjavac`)
and `LICENSE-MIT` (verbatim upstream `blake2b_simd` MIT license, `Copyright (c)
2018 Jack O'Connor`). Adapted upstream components and out-of-scope notes are listed
in `NOTICE`.
