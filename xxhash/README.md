# justjavac/xxhash

`justjavac/xxhash` ports the classic 32-bit and 64-bit xxHash algorithms
(`XXH32` and `XXH64`) from C [xxHash v0.8.4](https://github.com/Cyan4973/xxHash/tree/c87183a77d67f7d37e3d2d1b7eaac5e7c695e4f0)
to pure MoonBit. The port follows the pinned revision
[`c87183a77d67f7d37e3d2d1b7eaac5e7c695e4f0`](https://github.com/Cyan4973/xxHash/commit/c87183a77d67f7d37e3d2d1b7eaac5e7c695e4f0),
using [`doc/xxhash_spec.md`](https://github.com/Cyan4973/xxHash/blob/c87183a77d67f7d37e3d2d1b7eaac5e7c695e4f0/doc/xxhash_spec.md)
as the algorithmic specification and
[`xxhash.h`](https://github.com/Cyan4973/xxHash/blob/c87183a77d67f7d37e3d2d1b7eaac5e7c695e4f0/xxhash.h)
for the reference C round, stripe, merge, finalize, avalanche, and streaming
state structure. Official sanity vectors are selected from
[`tests/sanity_test_vectors.h`](https://github.com/Cyan4973/xxHash/blob/c87183a77d67f7d37e3d2d1b7eaac5e7c695e4f0/tests/sanity_test_vectors.h).

XXH32 and XXH64 are **non-cryptographic** hash functions designed for speed in
hash tables, checksums, and deduplication. They do not resist intentional
collisions, chosen-input attacks, or preimage recovery. Do not use them for
digital signatures, password hashing, or adversarial integrity protection.

The module uses pure MoonBit plus bundled core types (`BytesView`, `UInt32`,
`UInt64`, and `@simd` `V128` intrinsics internally on `native`/`wasm`). It has no
C code, FFI, or native-library dependencies, and its public interface exposes no
experimental `simd` types, so consuming packages only import `justjavac/xxhash`.

## Installation and imports

From a project using Mooncakes, run:

```text
moon add justjavac/xxhash
```

In this repository, `moon.work` already lists the module. Add the package to
the consuming package's `moon.pkg`:

```mbt nocheck
import {
  "justjavac/xxhash",
}
```

## Ported algorithm and scope

All arithmetic uses wrapping fixed-width unsigned words (`UInt32` modulo
`2^32` for XXH32, `UInt64` modulo `2^64` for XXH64). Multi-byte input lanes are
read in little-endian order regardless of host endianness, so digests are
identical across Windows, Linux, and macOS on little- and big-endian hardware.

- **XXH32**: five specification primes (`PRIME32_1..5`); four 32-bit lane
  accumulators seeded from `seed`; 16-byte stripes processed by the lane round
  `acc = rotl32(acc + lane * PRIME32_2, 13) * PRIME32_1` (adapting
  `XXH32_initAccs`, `XXH32_round`, `XXH32_consumeLong`); convergence
  `rotl(a1,1) + rotl(a2,7) + rotl(a3,12) + rotl(a4,18)` (`XXH32_mergeAccs`); length
  addition modulo `2^32`; tail in 4-byte (`PRIME32_3`, rotate 17, `PRIME32_4`)
  then 1-byte (`PRIME32_5`, rotate 11, `PRIME32_1`) groups; final avalanche
  (`XXH32_avalanche`, `XXH32_finalize`).
- **XXH64**: five specification primes (`PRIME64_1..5`); four 64-bit lane
  accumulators seeded from `seed`; 32-byte stripes with round
  `acc = rotl64(acc + lane * PRIME64_2, 31) * PRIME64_1` (`XXH64_initAccs`,
  `XXH64_round`, `XXH64_consumeLong`); convergence rotations `1, 7, 12, 18` plus
  four `XXH64_mergeRound` steps (`(acc ^ round(0, val)) * PRIME64_1 + PRIME64_4`);
  full length addition modulo `2^64`; tail in 8-byte (`round(0, lane)`, rotate 27
  `* PRIME64_1 + PRIME64_4`), optional 4-byte (`* PRIME64_1`, rotate 23
  `* PRIME64_2 + PRIME64_3`), then 1-byte (`* PRIME64_5`, rotate 11 `* PRIME64_1`)
  groups, followed by `XXH64_avalanche` (`XXH64_finalize`).
- **Streaming**: adapts `XXH32_reset`/`XXH64_reset`, `XXH32_update`/`XXH64_update`,
  and `XXH32_digest`/`XXH64_digest` buffering rules: whole stripes are consumed
  eagerly (including a stripe completed from the internal buffer plus new
  input), bulk full stripes are processed directly from the caller's slice, and
  only the trailing `0..15` (XXH32) or `0..31` (XXH64) bytes stay in `mem`.

Intentional differences from the C header:

- Scope is `XXH32` and `XXH64` only: `XXH3_64`, `XXH3_128`, `XXH128`, and
  canonical big-endian byte-array conversion helpers are not included. Convert
  a returned `UInt32`/`UInt64` with shifts if canonical bytes are needed.
- `XXH32_createState`/`XXH32_freeState`/`XXH64_createState`/`XXH64_freeState` are
  replaced by MoonBit GC-managed values constructed with `Xxh32::new` and
  `Xxh64::new`. `XXH32_copyState`/`XXH64_copyState` are exposed as `copy()`
  methods returning independent values rather than writing into caller storage.
- `value()` is non-mutating (matching upstream's guarantee that digest calls do
  not affect subsequent updates) and computes purely from local values without
  mutating internal arrays.
- XXH32 tracks `total_len` in `UInt64` and adds its low 32 bits; `total_len >= 16`
  is equivalent to upstream's sticky `large_len` flag (and XXH64's
  `total_len >= 32` check).
- All reads use `BytesView`-bounded slices and unaligned-safe little-endian
  word/vector loads. Unaligned subviews are never assumed aligned.

## API

| Declaration | Signature / return | Summary |
| --- | --- | --- |
| `xxh32` | `(data : BytesView, seed~ : UInt32 = 0U, simd~ : Bool = true) -> UInt32` | One-shot 32-bit hash |
| `xxh64` | `(data : BytesView, seed~ : UInt64 = 0UL, simd~ : Bool = true) -> UInt64` | One-shot 64-bit hash |
| `Xxh32::new` | `(seed~ : UInt32 = 0U, simd~ : Bool = true) -> Xxh32` | New streaming 32-bit hasher |
| `Xxh32::update` | `(self : Xxh32, data : BytesView) -> Unit` | Feed a chunk of any length |
| `Xxh32::value` | `(self : Xxh32) -> UInt32` | Non-mutating snapshot digest |
| `Xxh32::reset` | `(self : Xxh32) -> Unit` | Reset to original `seed` state |
| `Xxh32::copy` | `(self : Xxh32) -> Xxh32` | Independent deep copy |
| `Xxh64::new` | `(seed~ : UInt64 = 0UL, simd~ : Bool = true) -> Xxh64` | New streaming 64-bit hasher |
| `Xxh64::update` | `(self : Xxh64, data : BytesView) -> Unit` | Feed a chunk of any length |
| `Xxh64::value` | `(self : Xxh64) -> UInt64` | Non-mutating snapshot digest |
| `Xxh64::reset` | `(self : Xxh64) -> Unit` | Reset to original `seed` state |
| `Xxh64::copy` | `(self : Xxh64) -> Xxh64` | Independent deep copy |

`Xxh32` and `Xxh64` are exported as opaque types (their struct representation
and fields are not public).

## Usage

```mbt nocheck
// One-shot hashing over whole or unaligned partial views.
let h32 : UInt32 = @xxhash.xxh32(b"hello world")
let h64 : UInt64 = @xxhash.xxh64(b"hello world", seed=0x9E3779B185EBCA87UL)
let buf = b"!!payload!!"
let sub : BytesView = buf[2:9]
let sub_hash = @xxhash.xxh64(sub, seed=1UL, simd=true)
assert_eq(sub_hash, @xxhash.xxh64(b"payload", seed=1UL))

// Streaming with arbitrary chunk boundaries and non-mutating snapshots.
let state = @xxhash.Xxh64::new(seed=7UL, simd=true)
state.update(b"hello ")
let mid = state.value()
assert_eq(mid, @xxhash.xxh64(b"hello ", seed=7UL))
state.update(b"world")
assert_eq(state.value(), @xxhash.xxh64(b"hello world", seed=7UL))

// Independent copies diverge without affecting each other.
let branch = state.copy()
branch.reset()
assert_eq(branch.value(), @xxhash.xxh64(b"", seed=7UL))
assert_eq(state.value(), @xxhash.xxh64(b"hello world", seed=7UL))
```

## State, ownership, and aliasing semantics

`Xxh32` and `Xxh64` are mutable MoonBit structs and therefore have **reference
semantics**. Assigning `let b = a` or passing `a` to another function aliases the
same underlying accumulators, byte count, and partial-stripe buffer:

- `update(data)` mutates that shared state. `data` itself is borrowed read-only
  for the duration of the call; input views are never mutated or retained after
  `update` returns. Pending bytes are copied into the internal 16- or 32-byte
  buffer, and bulk full stripes are read directly from `data`.
- `value()` is non-mutating. It computes the merge, length addition, tail fold,
  and avalanche into local variables without writing to accumulators or the
  internal buffer. Calling `value()` repeatedly gives identical results, and
  subsequent `update()` calls continue the stream unaffected.
- `copy()` returns an independent deep copy of all fields, including fresh
  accumulator and internal byte-buffer arrays (every byte of `mem`, not just
  `memsize` bytes, is copied). Later `update`/`reset` on either value never
  affects the other.
- `reset()` restores the four accumulators from the `seed` passed to `new`,
  sets `total_len` and `memsize` to zero, and preserves both `seed` and `simd`.
  There is no per-call reseed parameter on `reset()`; construct a new hasher for
  a different seed.

## Backend portability and SIMD dispatch

All functions build and pass tests on `native`, `wasm` (linear-memory Wasm
with SIMD128), `wasm-gc`, and `js`, on Windows, Linux, and macOS. All four
backends produce identical digests for the same `(data, seed)`.

`simd~ : Bool = true` requests the module's preferred fast path; `simd=false`
explicitly requests four scalar lane accumulators. **On this port's measured
dispatch policy, `simd=true` executes the scalar four-lane path on all four
backends**, so `simd=true` and `simd=false` run the same instructions today.
This module never claims vector execution when dispatch selects scalar code.

| Backend / input | `simd=false` | `simd=true` (measured default policy) |
| --- | --- | --- |
| `native` (MSVC x64, SSE2 baseline) | Four scalar 32-bit or 64-bit `imul`/`rol` lanes; `<16` B (XXH32) or `<32` B (XXH64) short path | Same four scalar lane accumulators (vector stripes compiled, disabled by measured switch) |
| `wasm` (linear-memory Wasm SIMD128) | Four scalar Wasm `i32`/`i64` lane accumulators | Same four scalar lane accumulators (vector stripes compiled, disabled by measured switch) |
| `wasm-gc` | Four scalar lane accumulators | Same scalar lane accumulators (no `core/simd` import used) |
| `js` (Node.js) | Four scalar `UInt32`/`UInt64` lane accumulators | Same scalar lane accumulators (no `core/simd` import used) |
| Streaming `update` bulk slices | Direct scalar stripe loop over input slice | Same direct scalar stripe loop over input slice |
| Streaming `update` buffered stripe completion (one stripe in `mem`) | Scalar single stripe from `mem` | Scalar single stripe from `mem` |
| Short inputs (`< 16` B for XXH32, `< 32` B for XXH64) | Scalar short path (`seed + PRIME32_5` or `seed + PRIME64_5`, tail, avalanche) | Identical scalar short path |

Vector stripe kernels are still implemented and tested:

- `xxhash/simd.mbt` provides `#cfg(any(target="native", target="wasm"))` vector
  stripe kernels `xxh32_vector` (one `i32x4` accumulator over four `i32x4`
  lanes), `xxh32_stripes_simd`, `xxh64_vector` (two `i64x2` accumulators over the
  four `i64x2` lanes), and `xxh64_stripes_simd` (`i64x2_mul`, `i64x2_add`,
  `i64x2_shl`/`shr_u` + `v128_or` lane rotates, `i32x4_mul`/`i32x4_add` for 32-bit).
  They process stripes into vector accumulators and extract lanes once for the
  scalar convergence merge and tail.
- `dispatch.mbt` keeps these kernels wired behind `vector_stripes_enabled`
  (currently `false` on `native` and `wasm`) so `simd=true` takes vector stripes
  only if that switch is enabled, while `simd=false` never does. All vector
  kernels are called directly in `xxhash_wbtest.mbt` and compared against both
  scalar kernels and independent spec accumulation (100% native line coverage
  on `simd.mbt`).

Why vector stripes are disabled by default (measured on Intel Core i7-13650HX,
`moon 0.1.20261221`, `moonc v1.0.0-rc3`):

1. **Native SSE2 multiply and rotate lowering.** MSVC x64 release disassembly of
   generated C shows `i32x4_mul` from `moonbit_simd.h` compiles to two `pmuludq`
   plus `psrldq`, two `pshufd`, and `punpckldq` (~7 µops) rather than SSE4.1
   `pmulld`, and `i64x2_mul` compiles to three `pmuludq` plus `psrlq`, `psllq`,
   and `paddq` per vector (~12 `pmuludq` instructions per 32-byte XXH64 stripe).
   Vector rotates compile to variable-count `pslld`/`psrld` (counts held in XMM
   registers) rather than single-cycle `rol`/`ror`. Upstream `xxhash.h` makes the
   same observation in its `XXH32_round` comment and explicitly guards against
   SSE4/AArch64/WASM auto-vectorization.
2. **Instruction-level parallelism.** Four scalar accumulators are four
   independent dependency chains of `imul` (3-cycle latency) and immediate
   `ror` (1 cycle), so out-of-order execution overlaps them. Vector XXH32 packs
   all four lanes into one `V128` dependency chain and XXH64 packs them into two
   `i64x2` chains; each stripe must wait for its predecessor's multiply,
   rotate, and second multiply. Disassembly of our scalar `xxh64_scalar` inner
   loop is 4 `imulq` + 4 `rorq` per 32-byte stripe (~22 instructions), whereas
   vector `xxh64_vector` is ~53 instructions per stripe including 12 `pmuludq`.
   Measured pure-vector release times were ~1.25–1.4x slower for XXH32 and ~1.8–2x
   slower for XXH64 than scalar on 4 KiB and 1 MiB inputs on native, and ~1.2–1.5x
   slower on bulk linear-memory Wasm (where Wasm SIMD128 also lacks `i64x2.mul`).
3. **Whole-operation measurement.** Short micro-cases (< 1 µs) on shared CI/dev
   hosts fluctuate with code placement and frequency changes; medium and bulk
   inputs showed consistent scalar wins, and scalar short paths also won after
   eliminating loop-exit tuple allocations.

## Error and edge-case semantics

- No public function or method raises errors or returns `Result`/`Option`.
  Every `BytesView` — including empty, length-0 slices, and unaligned subviews —
  is a valid input and never causes a panic or out-of-bounds read.
- Loads never touch bytes outside `data`'s half-open `[start_offset(),
  start_offset() + length())` range: full stripes are bounded by checked
  multiples of 16 or 32 bytes within the view, and tails read only the remaining
  `< 16` or `< 32` bytes. Guard bytes outside the view never affect results.
- Empty input with `seed=0` returns `0x02CC5D05U` (`xxh32`) and
  `0xEF46DB3751D8E999UL` (`xxh64`). Any `UInt32`/`UInt64` seed (including
  `0xFFFFFFFFU`, `0xFFFFFFFFFFFFFFFFUL`) is valid.
- XXH32 adds `total_len mod 2^32` and XXH64 adds `total_len mod 2^64` per the
  specification; hashes of different lengths collide only with probability
  expected of non-cryptographic fingerprints (no length-prefix guarantee).

## Verification

Run from the repository root:

```text
moon check ./xxhash --target all --deny-warn
moon test ./xxhash --target all
moon test ./xxhash --target native --enable-coverage
moon -C benchmarks test xxhash --target all
moon -C benchmarks bench --target native --release --no-parallelize -p justjavac/benchmarks/xxhash
```

Set `XXHASH_BENCHMARK_REVERSE=1` to run benchmark implementations in reversed
order within each workload. Tests include an independent byte-indexed
transcription of `doc/xxhash_spec.md`, 348 selected official upstream sanity
vectors over upstream's `fillTestBuffer` stream, published known answers,
lengths `0..100` and stripe boundaries, guard-padded unaligned views, chunk
schedules from 1 byte to random 100 KiB streams, `value()` non-mutation,
`copy()` independence, and `reset()` semantics.

See [BENCHMARK.md](BENCHMARK.md) for benchmark snapshots and comparisons
against `moonbitstack/mooncrypt` (`mooncrypt`) and `tonyfettes/xxh64`
(`tonyfettes`), explicitly labeled as local measurements until a CI snapshot is
published. Structurally, this port runs bulk stripe loops directly over
`BytesView` instead of `mooncrypt`'s byte-by-byte stripe buffering and per-stripe
dispatch, and takes `BytesView` without the owned `Bytes` materialization that
the `tonyfettes` API requires.

## Performance summary (CI snapshot)

Measured on GitHub-hosted CI runners on three OSes and four backends (60 cases per backend,
720 measurements, attempt 1 on source commit `e5dcc96`). See [BENCHMARK.md](BENCHMARK.md)
and `BENCHMARK-DATA.json` for all tables, run URLs, and unrounded statistics.

**Important SIMD finding — vector stripes are disabled by measured policy:**
`SIMD/scalar` is **~1.0x on every backend** because default dispatch intentionally runs the
four-lane scalar unrolled kernel even when `simd=true` (`vector_stripes_enabled = false`).
The `V128` `i32x4` and dual-`i64x2` stripe kernels are implemented and parity-tested, but on
x86 SSE2 `i32x4` multiplication expands to `pmuludq` sequences and there is no native
`i64x2` multiply (Wasm SIMD128 also lacks `i64x2.mul`); vector rotates use variable-count
shifts and four lanes serialize into one/two dependency chains. Four scalar `imul`/`ror`
chains overlap through instruction-level parallelism and measured **~1.3x (XXH32) to
~1.8–2x (XXH64) faster** than the vector stripe kernels, so enabling them would reduce
performance. `xxhash` records this explicitly as a case where 128-bit portable SIMD does
not accelerate XXH32/XXH64 compared with well-unrolled scalar code.

**Comparison with existing MoonBit packages:**
- Against `mooncrypt` (`sum/xxhash`), tight scalar-stripe loops over borrowed `BytesView`
  beat `mooncrypt`'s per-stripe buffer copy/dispatch by wide margins on `xxh32` bulk
  (`best-ours` medians ~10x native, ~19x `wasm`, ~3.6x `wasm-gc`, ~49x `js` at 1 MiB, with
  cross-environment spread shown in `BENCHMARK.md`).
- On `xxh64` 1 MiB `best-ours` medians are ~1.3–1.8x over the fastest comparison label.
  Note `tonyfettes` (`xxh64` one-shot) takes owned `Bytes`, so its adapter's `to_owned()`
  materialization stays inside timing by design; `mooncrypt` and ours read `BytesView`
  directly without timed copying.
- Streaming with tiny 31-byte chunks is dominated by per-chunk state handling rather than
  bulk stripe throughput.

## License and attribution

Original MoonBit port contributions are licensed under the MIT License
(`Copyright (c) 2026 justjavac`, see [LICENSE](LICENSE)). Upstream xxHash v0.8.4
is Copyright (c) 2012–2021 Yann Collet (and 2012–2023 in the `xxhash.h` header
notice), licensed under the BSD 2-Clause License; its license text is included
verbatim in [LICENSE-BSD](LICENSE-BSD), with upstream and file-level
attribution in [NOTICE](NOTICE).
