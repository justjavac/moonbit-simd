# justjavac/sha3

Pure MoonBit FIPS 202 SHA3-256 hashing (32-byte digest, 136-byte rate, 512-bit
capacity) with incremental streaming state, non-consuming finalization, and
dual-instance `times2` `V128` parallel batch hashing on `native` and `wasm`.
Production code is pure MoonBit: no C/C++ stubs, FFI, assembly, or third-party
runtime dependencies.

## Upstream, license, and scope

Adapted from the official Keccak Team **eXtended Keccak Code Package (XKCP)**:

- Repository: <https://github.com/XKCP/XKCP>
- Revision: `79847d2922fff4470ca640dfa9de4fd9ea8be43a`
- Upstream license of adapted files: **CC0 1.0** public-domain dedication
  (`http://creativecommons.org/publicdomain/zero/1.0/`; full legal code in
  `LICENSE-CC0`, attribution in `NOTICE`, provenance footer in `LICENSE`).
  Original MoonBit contributions are MIT (`LICENSE`). Only CC0 public-domain
  upstream files were adapted.

Upstream files adapted (repository-relative upstream paths; local build or
scratch directories are never packaged):

- `lib/low/KeccakP-1600-times2/SIMD128/KeccakP-1600-times2-SIMD128.c` and
  `lib/low/KeccakP-1600-times2/SIMD128/KeccakP-1600-times2-SIMD128.h`: dual-instance
  `times2` state organization (`laneIndex(instanceIndex, lanePosition) =
  lanePosition * 2 + instanceIndex`), lane-parallel Keccak round expressions,
  round constants, and paired lane absorb structure (`sha3/simd.mbt`).
- `lib/low/KeccakP-1600/ref-64bits/KeccakP-1600-reference.c`: scalar
  `Keccak-f[1600]` round functions (`theta`, `rho`, `pi`, `chi`, `iota`), linear
  lane index `index(x, y) = (x % 5) + 5 * (y % 5)`, and the 24 round constants and
  25 rho offsets (`sha3/constants.mbt`, `sha3/scalar.mbt`). Constants are parsed
  from the C source and independently cross-checked by FIPS 202 LFSR86540 and
  rho-walk derivations in tests.

Out of scope (intentionally excluded): SHA3-224, SHA3-384, SHA3-512, SHAKE128,
SHAKE256, cSHAKE, KangarooTwelve, legacy pre-FIPS Keccak `0x01` domain padding
(sometimes called Ethereum `Keccak-256` — this module implements FIPS 202 SHA3-256
with domain byte `0x06` only), XOF/duplex squeezing, architecture-specific
assembly or hardware SHA-3 instructions, AVX2/AVX-512 kernels, and multithreading.
Comparison against `moonbitlang/core/crypto/sha3` lives in the development-only
`benchmarks/` workspace and in `for "test"` differential tests only; production
code never imports or links the comparison package.

## Installation and imports

```text
moon add justjavac/sha3
```

In a package's `moon.pkg`:

```text
import {
  "justjavac/sha3",
}
```

The public API uses only core types (`BytesView`, `Bytes`, `Array`, `Bool`,
`Unit`), so consumers do not need to import or enable experimental
`moonbitlang/core/simd` themselves. This package's own `moon.pkg` imports
`moonbitlang/core/simd` with `allow-experimental-packages` for its internal dual
SIMD permutation kernel. The root package alias is `@sha3`.

## Public API

All public functions are non-raising. Exact signatures:

| Declaration | Signature | Semantics |
| --- | --- | --- |
| `hash` | `pub fn hash(input : BytesView, simd~ : Bool = true) -> Bytes` | One-shot FIPS 202 SHA3-256 of the view bytes; returns a fresh 32-byte `Bytes`. Never mutates or retains `input`. |
| `hash_many` | `pub fn hash_many(inputs : Array[BytesView], simd~ : Bool = true) -> Array[Bytes]` | Fresh `Array[Bytes]` of `inputs.length()` fresh 32-byte digests in input order (`[]` returns a fresh empty array). `result[j] == hash(inputs[j], simd=false)` for every `j`. |
| `Hasher::new` | `pub fn Hasher::new(simd~ : Bool = true) -> Hasher` | Fresh zeroed 25-word state, empty 136-byte absorb buffer (`used = 0`), stores `simd`. |
| `Hasher::write` | `pub fn Hasher::write(self : Hasher, data : BytesView) -> Unit` | Absorbs all `data` bytes in place; buffers `< 136` tail bytes and permutes every full 136-byte block immediately. |
| `Hasher::digest` | `pub fn Hasher::digest(self : Hasher) -> Bytes` | Non-consuming fresh 32-byte digest computed on a copied state; `self` is unchanged. |
| `Hasher::reset` | `pub fn Hasher::reset(self : Hasher) -> Unit` | Zeros all 25 state words and sets `used = 0`, keeping `simd`. |
| `Hasher::copy` | `pub fn Hasher::copy(self : Hasher) -> Hasher` | Deep independent copy with fresh state and buffer arrays and copied `used`/`simd`. |

`Hasher` is opaque in `pkg.generated.mbti` (`type Hasher`): its representation is
private and consumers only use the constructor and methods above.

Reference SHA3-256 anchors (computed with Python `hashlib.sha3_256` and checked in
tests):

- `SHA3-256(b"")` =
  `a7ffc6f8bf1ed76651c14756a061d662f580ff4de43b49fa82d80a4b80f8434a`
- `SHA3-256(b"abc")` =
  `3a985da74fe225b2045c172d6bd390bd855f086e3e9d525b46bfe24511431532`

Examples (also runnable in MoonBit tests):

```moonbit
let d = @sha3.hash(b"abc")
assert_eq(d.length(), 32)
let views : Array[BytesView] = [b"", b"abc", b"abc"]
let batch = @sha3.hash_many(views)
assert_eq(batch[1], d)

let h = @sha3.Hasher::new()
h.write(b"a")
h.write(b"bc")
assert_eq(h.digest(), d)
assert_eq(h.digest(), h.digest())
```

## State, ownership, and aliasing

- **Fresh outputs, no aliasing with inputs**: `hash` returns a fresh 32-byte
  `Bytes` on every call (two calls with identical input return equal but
  non-identical `Bytes` values, `physical_equal` is false). `hash_many` returns a
  fresh `Array[Bytes]` whose elements are fresh 32-byte `Bytes` values, none of
  which alias `inputs` or each other. Inputs are borrowed read-only during calls,
  never written through, and never retained by `hash`, `hash_many`, or `write`.
- **Reference semantics of `Hasher`**: in MoonBit structs are reference types, so
  `let b = a` makes `b` an alias of the same hasher object. Mutating `a` via
  `write` or `reset` is immediately visible through `b`, and `physical_equal(a, b)`
  is true. When an independent branch is wanted, call `a.copy()`: `copy()`
  allocates fresh `h` (25 `UInt64` words) and `buf` (136 bytes) arrays and copies
  `used` and `simd` by value. Writes, resets, or digests on either copy never
  affect the other.
- **Non-consuming `digest()`**: `digest()` copies `self.h` into a fresh local
  25-word array, applies padding to that local state directly (reading only
  `self.buf[0..self.used]`), runs one local permutation, and serializes a new
  32-byte output buffer. `self.h`, `self.buf`, `self.used`, and `self.simd` are
  never modified. Therefore:
  - `h.digest() == h.digest()` holds at any point;
  - `h.write(...)` after `digest()` continues from the exact pre-`digest()`
    message state;
  - previously returned `digest()` `Bytes` values never change afterwards.
- **`reset()`**: zeroes all 25 `self.h` words and sets `self.used = 0`, keeping
  `self.simd` and allocating nothing. Old bytes remaining in `self.buf` past
  index `0` are never read because `digest()` only consumes `0..<self.used`.
  `reset()` affects all aliases of the hasher and never affects earlier `copy()`
  instances or earlier digests.

## Rate lane layout, view offsets, and padding invariants

- **State and rate mapping**: Keccak-f[1600] state is 25 `UInt64` lanes at linear
  indices `x + 5*y` for `(x, y)` in `0..5 x 0..5` (from XKCP
  `#define index(x, y) (((x)%5)+5*((y)%5))`). Rate bytes `0..135` form 17
  little-endian `UInt64` lanes `0..16` (`lane = byte_offset / 8`, byte `j` of a
  lane at bit shift `8*j`), matching both XKCP `fromBytesToWords` and FIPS 202.
  Squeeze reads lanes `0..4` (the first 32 rate bytes) little-endian.
- **View-relative vs backing-relative offsets and aligned word loads**: every
  read is bounded by the actual view. Full rate words go through `read_u64_le` on
  backing `Bytes` at `view.start_offset() + view_byte_offset` (converted once to
  backing-relative offsets, never double-offset): on `native` it assembles bytes
  bytewise (same approach as core `crypto/sha3`, avoiding C `uint64_t*` alignment
  UB for byte literals and unaligned views), and on non-native targets it calls
  `Bytes::unsafe_read_uint64_le` (safe at any byte offset there). Buffered byte
  copies use `FixedArray::blit_from_bytes`. A 17-word block load executes only when
  `>= 136` full rate bytes remain inside the view (`end - pos >= 136`), so it
  never reads past `start_offset() + length()`. Tail bytes `< 136` are read with
  bounded word/byte loops over `0..tail` only. Arbitrary unaligned subview offsets
  and views flush against the end of their backing `Bytes` are tested explicitly.
- **FIPS 202 padding**: after absorbing all complete 136-byte blocks, `tail`
  remaining message bytes (`0 <= tail < 136`) are XORed into rate lanes, then
  domain byte `0x06` is XORed at byte `tail` (`lane = tail >> 3`, bit shift
  `(tail & 7) * 8`) and final pad bit `0x80` is XORed at rate byte `135`
  (`lane 16`, bit shift `56`). Because both pad bits use XOR:
  - if `tail == 135` (message length ≡ 135 mod 136), both land on rate byte 135
    in lane 16's top byte and combine to `0x06 ^ 0x80 = 0x86` in a single XOR
    step, running **exactly one** final permutation;
  - if message length is an exact multiple of 136 (including `0`), `tail = 0`
    and a dedicated final block is padded with `0x06` at byte 0 and `0x80` at
    byte 135 and permuted once after the full data blocks — as required by FIPS
    202 `pad10*1` (padding never merges into a message byte when `tail` fills a
    block).

## Backend portability and `simd` dispatch matrix

The module builds and passes tests on `native`, `wasm`, `wasm-gc`, and `js`
(Windows, Linux, and macOS in CI). `simd` defaults to `true` on `hash`,
`hash_many`, and `Hasher::new`. All paths on all backends produce byte-identical
FIPS 202 SHA3-256 digests.

| Target | `hash(..., simd=false)` | `hash(..., simd=true)` | `Hasher` (`simd` flag) | `hash_many(..., simd=false)` | `hash_many(..., simd=true)` |
| --- | --- | --- | --- | --- | --- |
| `native` (x86-64 SSE2, ARM64 NEON) | Scalar `UInt64` permutation | Scalar `UInt64` permutation (measured policy) | Scalar `UInt64` permutation; flag stored and preserved | Scalar loop, one shared 25-word scratch | Dual `times2` `V128` `i64x2` lockstep common full blocks + scalar remainder/final per instance; odd tail scalar |
| `wasm` (linear-memory Wasm SIMD128) | Scalar `UInt64` permutation | Scalar `UInt64` permutation (measured policy) | Scalar `UInt64` permutation; flag stored and preserved | Scalar loop, one shared 25-word scratch | Dual `times2` `V128` SIMD128 lockstep common full blocks + scalar remainder/final per instance; odd tail scalar |
| `wasm-gc` | Scalar `UInt64` permutation | Scalar `UInt64` permutation (`simd` unused) | Scalar `UInt64` permutation; flag stored | Scalar loop, one shared 25-word scratch | Scalar loop (`simd` unused) |
| `js` | Scalar `UInt64` permutation | Scalar `UInt64` permutation (`simd` unused) | Scalar `UInt64` permutation; flag stored | Scalar loop, one shared 25-word scratch | Scalar loop (`simd` unused) |

### Exact `hash_many` lockstep + remainder rule

For each pair `(inputs[2k], inputs[2k+1])` with lengths `na` and `nb`:

1. Let `fa = na / 136` and `fb = nb / 136` be the numbers of complete 136-byte
   rate blocks in each message, and `common = min(fa, fb)`. `sv` (25 `V128`
   registers), `st_a`, and `st_b` (25 `UInt64` words each) are allocated **once
   per `hash_many` call outside the pair loop**; `sv` is reset to zero at the
   start of each pair and zero per-pair array allocations occur.
2. For block index `b` in `0..<common`, word `j` in `0..<17` of each block is read
   at view-relative `b*136 + 8*j` and packed via `pair_u64(wordA, wordB)` into
   `V128` lanes `(0, 1)` (lane 0 = instance A, lane 1 = instance B), XORed into
   `sv[j]`, and **one shared `keccak_times2` permutation** advances both sponges.
3. Lane 0 is extracted to `st_a` and lane 1 to `st_b` via `i64x2_extract_lane`.
   Each instance absorbs its remaining full blocks `common..<fa` (or `fb`) and
   its padded final block with the scalar `UInt64` permutation and squeezes 32
   bytes into `out[2k]` / `out[2k+1]`.
4. If `inputs.length()` is odd, the last message `inputs[n-1]` is hashed with
   the scalar path into `out[n-1]` (reusing `st_a`).

**Consequence for heterogeneous message lengths**: only full-block permutations
inside the common prefix `min(fa, fb)` are executed in dual SIMD. When paired
messages have equal lengths (`fa == fb`), **all full-block absorb permutations**
run in `times2` (the two final padded blocks still run scalar per instance in
this scheme). When lengths differ, the longer instance's extra `|fa - fb|` full
blocks run scalar. When both messages are `< 136` bytes (`common == 0`), no
permutation runs in the SIMD phase at all — both instances finish entirely in
scalar (only scratch setup differs). SIMD benefit therefore scales with the
fraction of common full 136-byte blocks in paired inputs; mixing tiny and large
messages in adjacent pair positions dilutes SIMD utilization. Pairing similar
message sizes adjacent to each other maximizes shared SIMD blocks; correctness
is unaffected regardless of order or offsets.

### Why `hash` and `Hasher` use scalar permutation even when `simd=true`

A single-stream sponge permutes one state serially across blocks: every block's
permutation depends on the previous block's output, so there is no independent
second stream to place in lane 1 without duplicating the same computation into
both lanes and discarding one. Local release measurements showed duplicated-lane
`V128` permutation is slower for single-stream hashing (see measurements below),
so `hash` and `Hasher` deliberately use the scalar `UInt64` permutation on all
backends for both `simd` settings rather than claiming unmeasured SIMD speedups.

## Kernel implementation notes

### Scalar permutation (`scalar.mbt`)

- `keccak_f_scalar` loads `s[0..25]` into 25 local `UInt64` variables, runs a
  `for r in 0..<24` loop (theta `c`/`d` locals, `rho` rotations by parsed offsets
  with rotation `0` handled without `>> 64`, `pi` permutation, `chi`
  `b ^ (b_next.lnot() & b_next2)` written from precomputed `b` locals so parallel
  row updates are hazard-free, `iota` `keccak_rc.unsafe_get(r)` XOR into `a0`),
  and stores the 25 locals back to `s`.
- On native MSVC release assembly, `rotl64` compiles to single `ror` instructions
  (29 per round: 5 theta + 24 rho rotations), and `keccak_f_scalar` makes **zero**
  function calls and performs **zero** heap allocations. Scratch `FixedArray`
  states are allocated once per public call (`hash`, `Hasher`) or once per
  `hash_many` call outside loops, never per block or per round.

### Dual `times2` permutation (`simd.mbt`)

- Layout: `sv[p]` for `p` in `0..25` is a `V128` (`i64x2`) whose lane 0 is
  instance A's linear lane `p` and lane 1 is instance B's linear lane `p`
  (equivalent to upstream's `V128` `A[p]` with `laneIndex(inst, p) = 2*p + inst`).
  Verified directly in Python by interpreting the upstream C
  `thetaRhoPiChiIota` macro text over 300 random `2 x 25` states and simulating
  our exact generated lane AST over 600 random/edge `2 x 25` states before
  emitting MoonBit code, then in whitebox tests on native and wasm.
- **No byte shuffles on native hot path**: all `ROL64` rotations use
  `@simd.i64x2_shl` + `@simd.i64x2_shr_u` + `@simd.v128_or_` with literal shift
  amounts, including upstream's `o = 8` and `o = 56` rotations which XKCP's SSE
  code implements with SSSE3 `_mm_shuffle_epi8`. Our code never calls
  `i8x16_shuffle` or `i8x16_swizzle` in permutations, so native SSE2 never hits
  `pshufb` scalar fallbacks and Wasm uses plain SIMD128 integer shift/or ops.
- **`chi` complement-and**: `@simd.v128_andnot(b2, b1)` computes `b2 & ~b1`
  (MoonBit core `v128_andnot(a, b)` means `a & ~b`, matching Wasm `v128.andnot`;
  on native SSE2 `moonbit_simd.h` defines it as `_mm_andnot_si128(b, a)`). Used as
  `v128_andnot(b_next2, b_next1)` it yields `~b_next1 & b_next2` in one SIMD
  instruction, matching XKCP's `ANDnu128(Bbe, Bbi)` = `_mm_andnot_si128(Bbe, Bbi)`
  inside `XOR128(Bba, ...)` — verified against the C macro interpreter and in
  native/wasm tests.
- **Loop vs unrolled choice**: `keccak_times2` keeps 25 local `V128` variables and
  runs a 24-iteration round loop (`pi` is pure local binding placement, `t0..t24`
  temporaries feed `b0..b24` in linear output order). Local release benchmarks
  showed the 24-round loop faster than 24x full unrolling on both native and wasm
  (smaller code footprint and fewer live SSA temporaries). Zero allocations or
  function calls occur inside a round.
- **Lane packing/unpacking**: `pair_u64(lo, hi)` uses
  `i64x2_replace_lane(i64x2_splat(lo), hi, 1)`, which lowers to SSE2 `movq` /
  splat / `punpcklqdq` register ops (no memory round trip and no SSSE3), and lane
  extraction uses `i64x2_extract_lane(v, 0)` / `(v, 1)` with literal lane indices
  (SSE2 register moves/unpacks). Neither is executed per round; packing happens
  once per 64-bit word per absorbed block and extraction once per pair at the
  common-phase transition.

## Honest local performance notes (not a CI snapshot)

Local measurements below were taken on this Windows x86-64 machine with MSVC
toolchain 19.44 and MoonBit `moon 0.1.20261223` / `moonc v1.0.0-rc3+db98f2bb1-nightly`
in `--release` mode (`--no-parallelize`) on the final `benchmarks/sha3` public
adapters (`moon -C benchmarks bench --target native --release --no-parallelize`).
They are **local observations only**, not CI snapshots and not guarantees for
other CPUs or backends; the maintainer-generated benchmark report covers the full
CI OS/backend matrix. Per repository convention, CV >= 5% is flagged as possible
noise; small mean differences do not establish statistical significance.
Published CI results belong to [BENCHMARK.md](BENCHMARK.md) and
[BENCHMARK-DATA.json](BENCHMARK-DATA.json). Note also
that other batch agents share this development machine, so individual cases in
some runs show contention spikes (flagged below via CV).

1. **Single-stream `hash` (`simd=true` vs `simd=false`)**: both labels execute the
   identical scalar permutation path by design, so their ratio directly measures
   run noise. In the low-CV local native run:
   - `hash-64k`: 164.85 µs (`simd=false`, CV 2.4%) vs 165.05 µs (`simd=true`,
     CV 3.9%) — ratio 1.001; core `sum256` 173.26 µs (CV 2.0%), ours ~5% faster.
   - `hash-1m`: 2671.9 µs (`simd=false`, CV 2.0%) vs 2667.9 µs (`simd=true`,
     CV 2.0%) — ratio 1.001; core `sum256` 2925.8 µs (CV 6.6%, possible noise).
   - `hash-1k`: 2.89 µs (`simd=false`, CV 1.9%) vs 2.87 µs (`simd=true`, CV 0.7%);
     core 3.13 µs (CV 3.4%) — ours ~8% faster with CVs all below 5%.
   - `hash-1k-off1` had CVs 6.7–8.9% in this run (possible noise).
   Earlier isolated probes comparing `hash` against a duplicated-lane
   single-stream `V128` permutation measured ~2.0–2.2x slower single-stream SIMD
   at 64 KiB and 1 MiB on `native` (~2.2x) and ~1.45x slower on `wasm` — that
   measurement is why `hash` and `Hasher` use scalar permutation for `simd=true`.
2. **Why `native` SSE2 `times2` gains are small on multi-block batches**: SSE2
   lacks a 64-bit vector integer rotate, so each `i64x2` rotation takes three
   vector instructions (`psllq` + `psrlq` + `por`) versus one scalar `ror`, and
   keeping 25 `V128` lanes live across 16 XMM registers causes `movdqa` stack
   spills. Doubling lane count therefore roughly offsets vector overhead on this
   baseline.
3. **Measured `hash_many` local means (CV < 5% unless flagged)**:
   - Multi-block equal-length batches (`batch-64x1k`, 64 messages x 1024 B, all
     full-block permutations shared in `times2`):
     - `native`: `own-simd` 171.5 µs (CV 4.0%) vs `own-scalar` 173.8 µs (CV 1.0%)
       — ~1.3% difference, essentially parity on SSE2 (a separate local run gave
       179.3 µs vs 182.9 µs, same ~2% pattern). `core` on this case was noisy
       (247.8 µs CV 14.9% in the same official run; ~196.7 µs CV 0.7% in the
       isolated run).
     - `wasm` (local Node.js run of the same adapters): `own-simd` 133.2 µs
       (CV 1.0%) vs `own-scalar` 167.4 µs (CV 1.9%) (**~20% faster**) and `core`
       172.1 µs (CV 2.5%) (**~23% faster** than core). This is where dual `times2`
       SIMD pays off clearly.
   - Sub-rate message batches (`batch-small` 16 x 32 B, `batch-64x64` 64 x 64 B,
     `batch-256x64` 256 x 64 B): `common == 0` because no message fills a 136-byte
     rate block, so **zero** dual permutations are shared and the pair helper only
     adds state setup/extraction before the same scalar finishing used by
     `own-scalar`. Local means reflect that:
     - `native`: `batch-64x64` `own-simd` 25.32 µs (CV 2.1%) vs scalar 25.55 µs
       (CV 4.0%) — parity. `batch-256x64` `own-simd` 106.8 µs (CV 5.5%, possible
       noise) vs scalar 101.3 µs (CV 2.1%), `core` 120.8 µs (CV 3.5%). `batch-small`
       scalar label spiked to 8.45 µs (CV 22.7%, clear noise) vs SIMD 6.73 µs and
       core 7.52 µs; clean isolated run had scalar 6.69 µs and SIMD 6.79 µs.
     - `wasm` local run: `own-simd` vs `own-scalar` on the three sub-rate batches
       was ~2–4% higher (6.57 vs 6.41 µs, 25.49 vs 24.39 µs, 100.05 vs 97.21 µs,
       CVs all below 4.7%), again because sub-rate pairs share no SIMD permutations.

## Correctness tests and coverage

Test suites include:

- Offline Python `hashlib.sha3_256` ground-truth vectors (classic FIPS strings,
  million-`a`, 136 closed-form pattern vectors across `0,1,2,...,134,135,136,137,
  271,272,...` lengths, 22 exact LCG stream prefix anchors, and `hash_many`
  heterogeneous anchor digests).
- Official XKCP/NIST test vectors from `tests/TestVectors/`:
  `KeccakF-1600-IntermediateValues.txt` all-zero and chained permutation KATs, and
  byte-aligned `ShortMsgKAT_SHA3-256.txt` vectors (including lengths `134,135,
  136,137`).
- Independent 2D FIPS 202 reference permutation in whitebox tests deriving its
  own round constants via LFSR86540 and rho offsets via the FIPS walk, compared
  against both `keccak_f_scalar` and dual-lane `keccak_times2` on random and edge
  states (including asymmetric lane pairs).
- Unaligned subviews at offsets `0,1,2,3,7,15,16,17,31` around sponge boundaries,
  flush-against-backing-end views, empty subviews at nonzero offsets, sentinel
  canary checks, input immutability snapshots, streaming fixed and random chunks
  with `write(b"")` and mid-stream non-consuming `digest()`, `digest()` twice
  equality, `reset()`, deep `copy()`, and plain-assignment aliasing.
- Random heterogeneous `hash_many` batches (odd/even counts, empty batches,
  boundary lengths mixed with random lengths, random view offsets `0..15`)
  checked element-for-element against `hash`, Python anchors, and core
  `@core_sha3.sum256` on all four backends, plus `benchmarks/sha3` cross-checks
  against `@core_sha3.Sha3` and `@core_sha3` `finish()` non-consumption.

Validation uses scoped commands (`moon check ./sha3 --target all --deny-warn`,
`moon test ./sha3 --target all`, native `--enable-coverage` with explicit trace
and `-t` runtime logs). Local native coverage reached 100% of native-compiled
production lines (99.45% Cobertura `line-rate` including non-native `#cfg` lines).

## Performance summary (CI snapshot)

All ratios below come from CI (`workflow_dispatch` [run 51731325513](https://github.com/justjavac/moonbit-simd/actions/runs/51731325513), `run_attempt=1`, source commit [`1e3deb5`](https://github.com/justjavac/moonbit-simd/commit/1e3deb5cf2f1bd126645176ae8787510bf4b91ae)) covering 3 OSes x 4 backends x 36 cases per backend. Full tables, means, CVs, and unrounded data are in [BENCHMARK.md](BENCHMARK.md) and [BENCHMARK-DATA.json](BENCHMARK-DATA.json). Within this module all three OS records share one `run_id`, attempt, and source commit; the five batch-6 modules were measured in separate per-module runs, so `run_id` differs across them.

Runners: Linux x86-64 (Intel Xeon Platinum 8573C), macOS ARM64 (`Apple M1 (Virtual)`), Windows x86-64 (AMD EPYC 9V74). Noise caveat: Linux has **0/36** CV >= 5% on native/wasm/wasm-gc and Windows 0-1/36, but **macOS has 36/36 CV >= 5% on native/wasm/wasm-gc** (shared VM contention), so cite Linux/Windows clean ratios below rather than macOS spikes.

- **Single-stream `hash` and `Hasher` run the scalar permutation for BOTH `simd=false` and `simd=true`** on all backends (single-stream `V128` was measured slower in design probes). Thus `hash-*` and `stream-*` have `SIMD/scalar` **~1.00x** by design and sit at near parity with core `crypto/sha3` (`best-ours vs core` ~0.97-1.00 native, ~0.95-1.03 wasm, 1.02-1.05 wasm-gc, ~1.0 js).
- **Where `hash_many` SIMD helps**: only multi-block batches sharing full 136-byte blocks - `batch-64x1k` (64 x 1 KiB) `SIMD/scalar` is **1.07 Linux / 1.03 Windows native** and **1.13 Linux / 1.29 Windows wasm** (low CV). Gain is capped below 2x because `i64x2` holds 2 states, vector rotates use shift+shift+or instead of one `rol`, and only the common 7-block prefix is vectorized.
- **Weak SIMD case - batches of `< 136 B` messages**: `batch-small` (32 B), `batch-64x64` (64 B), and `batch-256x64` (64 B) have `common = 0` shared full blocks and execute **zero** `keccak_times2` calls, yet `hash_pair_simd_into` still zeroes 25 `V128` slots and extracts/stores 50 lane words per pair before scalar finishing. Low-CV `SIMD/scalar` is **0.95-0.99 native** and **0.92-0.95 wasm** (`batch-small` 0.92 wasm on both Linux and Windows) - slower than `simd=false`. Use `simd=false` for short-message batches on native/wasm.
- **vs `core` on small batches**: even our scalar batch loop beats `core`'s per-message `sum256` `Sponge` allocation (`own-scalar` vs `core` ~1.03-1.19x on Linux/Windows small batches via one reused 25-word scratch); `wasm-gc`/`js` `hash_many` uses scalar fallback (`SIMD/scalar` ~1.0, near parity with `core`).

## References

- FIPS PUB 202, *SHA-3 Standard: Permutation-Based Hash and Extendable-Output
  Functions*: <https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.202.pdf>
- XKCP (eXtended Keccak Code Package): <https://github.com/XKCP/XKCP>
- Keccak Team: <https://keccak.team/>
- CC0 1.0 Universal: <https://creativecommons.org/publicdomain/zero/1.0/>
- MoonBit `simd` package: <https://mooncakes.io/docs/moonbitlang/core/simd>
