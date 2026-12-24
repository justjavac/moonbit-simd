# justjavac/sha256

Pure MoonBit SHA-256 hashing (FIPS 180-4, 32-byte digest, 64-byte block) with
incremental streaming state, non-consuming finalization, and a portable `V128`
message-schedule kernel for `native` and `wasm`. No C stubs, FFI, assembly, or
third-party runtime dependencies are used in production code.

## Upstream and ported scope

This module ports SHA-256 from RustCrypto's `sha2` crate:

- Package: `sha2` **0.11.3**
- Repository: <https://github.com/RustCrypto/hashes> (`path_in_vcs = "sha2"`)
- Revision: `7e226b747492b69c28aeab39036ac2e0478aebe3`
- Upstream license expression: `MIT OR Apache-2.0`; **MIT** is chosen for the
  adapted portions (full text in `LICENSE-MIT`; provenance in `NOTICE`).

Ported upstream components:

- `src/consts.rs`: SHA-256 initial hash values (`H256_256`) and the 64 round
  constants (`SHA256_RK`). Both are also independently verified by exact
  integer square-root/cube-root fractional-part derivations (FIPS 180-4
  sections 4.2.2 and 5.3.3).
- `src/sha256/soft.rs`, `src/sha256/soft/compact.rs`, and
  `src/sha256/soft/unroll.rs`: `sig0`/`sig1`, `sum0`/`sum1`, `ch`/`maj`, the
  64-word schedule recurrence, 64 rounds with wrapping `u32` arithmetic, and
  feed-forward state addition (`sha256/scalar.mbt`).
- `src/sha256/wasm32_simd128.rs`: the portable SIMD128 schedule layout and
  pipelined groups (`load_data`, `rounds_0_47`, `rounds_48_63`, `sha256_update_x`
  schedule structure, `sha_round`, `accumulate_state`) adapted to portable
  MoonBit `V128` intrinsics (`sha256/simd.mbt`).

Out of scope: SHA-224, SHA-384, SHA-512 and truncated SHA-512 variants, hardware
SHA-NI (`x86_sha.rs`), AArch64 SHA2, LoongArch, and RISC-V `zknh` backends,
`cpufeatures` runtime CPU feature detection, Rust `digest` trait adapters, OID
and zeroize features, and the low-level `hazmat` `compress256` entry point. Only
unkeyed SHA-256 is provided; HMAC is not part of this API. Comparison against
`moonbitstack/mooncrypt/hash/sha2` lives exclusively in the development-only
`benchmarks/` workspace and is never linked into this module.

## Installation and imports

```text
moon add justjavac/sha256
```

In a package's `moon.pkg`:

```text
import {
  "justjavac/sha256",
}
```

The public API uses only core types (`BytesView`, `Bytes`, `Bool`, `Unit`), so
consumers do not need to import or enable experimental `moonbitlang/core/simd`
themselves. This package's own `moon.pkg` imports `moonbitlang/core/simd` with
`allow-experimental-packages` for its internal vector kernel. The root package
name alias is `@sha256`.

## Public API

| Declaration | Signature | Semantics |
| --- | --- | --- |
| `hash` | `hash(input : BytesView, simd~ : Bool = true) -> Bytes` | One-shot SHA-256 of all view bytes; returns a fresh 32-byte `Bytes`. Non-raising, never mutates `input`. |
| `Hasher::new` | `Hasher::new(simd~ : Bool = true) -> Hasher` | Fresh streaming hasher at FIPS IV, `0` buffered bytes, `0` byte count, storing `simd`. |
| `Hasher::write` | `Hasher::write(self : Hasher, data : BytesView) -> Unit` | Appends all `data` bytes in place; buffers `< 64` remaining bytes and compresses full blocks. Non-raising. |
| `Hasher::digest` | `Hasher::digest(self : Hasher) -> Bytes` | Non-consuming 32-byte digest of all bytes written so far on a copied state; `self` is unchanged. |
| `Hasher::reset` | `Hasher::reset(self : Hasher) -> Unit` | Restores IV chaining state, `used = 0`, `n_bytes = 0`, preserving `simd`. |
| `Hasher::copy` | `Hasher::copy(self : Hasher) -> Hasher` | Deep independent copy (fresh chaining array, block buffer, counters, and `simd` flag). |

Exact view offset convention: for `input : BytesView`, `data = input.data()` is
the backing `Bytes` and `start = input.start_offset()` is the absolute byte
offset of view byte `0` inside `data`. Only `data[start + i]` for view-relative
`i` in `[0, input.length())` is hashed; bytes before `start` or at or after
`start + input.length()` are never part of the hash. View offsets and byte
alignment never need to be multiples of 4, 16, or 64.

## State, ownership, and aliasing

- `hash` allocates its local chaining state, padding buffer, and output buffer
  per call. The returned `Bytes` is a zero-copy view over a freshly allocated
  `FixedArray[Byte]` (`unsafe_reinterpret_as_bytes`) of exactly 32 bytes that is
  never mutated afterwards. Two calls never return aliased buffers.
- `Hasher` is a MoonBit struct and therefore has reference semantics. Writing
  `let b = a` aliases the same hasher: `b.write(...)` or `b.reset()` changes
  `a.digest()` as well. Use `a.copy()` when an independent branch is wanted.
  `copy()` allocates fresh `h` (8 words) and `buf` (64 bytes) arrays via
  `FixedArray.copy()`, so later `write` or `reset` on either hasher never touches
  the other.
- `digest()` is non-consuming. It copies `self.h` into a fresh 8-word local
  array, copies `self.used` buffered tail bytes into a fresh zeroed 128-byte
  local `pad_buf`, pads `pad_buf`, compresses 1 or 2 final blocks into the local
  `state`, and returns a fresh 32-byte `Bytes`. `self.h`, `self.buf`,
  `self.used`, and `self.n_bytes` are never modified. Consequently:
  - repeated `digest()` calls on unchanged state return equal digests;
  - a `Bytes` returned earlier stays unchanged after later `write()` calls;
  - more `write()` calls after `digest()` continue hashing from the exact
    pre-`digest()` message state.
- `reset()` restores the initial IV, sets `used = 0` and `n_bytes = 0`, and
  keeps the `simd` flag selected by `Hasher::new` (or `copy`). Stale bytes in
  `self.buf` past `used = 0` are ignored because only `0..<used` bytes are ever
  read.

## Errors, failures, and edge rules

All public functions are non-raising: there is no error type and no `Result`.
SHA-256 defines a digest for every in-memory byte sequence of any length, so
there is no invalid length error. Specific edge rules:

- Empty input (`input.length() == 0`, including an empty subview at any valid
  byte offset inside a larger `Bytes`) hashes to the standard SHA-256 empty
  digest `e3b0c442...9852b855` (verified in tests via `hashlib.sha256`).
- `write` with an empty view is a no-op on buffered bytes and chaining state and
  adds `0` to `n_bytes`, even when the empty view has a nonzero start offset.
- Byte count `n_bytes` is `UInt64` and wraps modulo `2^64` (in-memory MoonBit
  views have `Int` lengths, so wrap can only be reached after cumulative
  streaming). The padded 64-bit bit-length field is `(n_bytes * 8) mod 2^64`
  encoded big-endian, as specified by FIPS 180-4 section 5.1.1.
- FIPS 180-4 padding appends `0x80`, then `0x00` bytes until the last 8 bytes of
  the final 64-byte block, then the 64-bit big-endian bit length. With tail
  length `r` (`0 <= r < 64`) after all full blocks:
  - `r < 56` (e.g. `r = 0` or `55`): 1 final block; bit length at block bytes
    `56..63`.
  - `r >= 56` (e.g. `r = 56, 57, 63`): 2 final blocks; bit length at the last
    block's bytes `56..63` (overall offsets `120..127` of the 128-byte pad).
  - Boundary lengths `55` vs `56`, `63` vs `64`, `119` vs `120`, `127` vs `128`
    are explicitly tested against Python `hashlib.sha256`.
- Unchecked fixed-array reads/writes inside compression kernels are restricted
  by caller invariants (`state` length 8, schedule array length 64, `k_vecs`
  length 16, `pad_buf` length 128, `start + nblocks * 64 <= data.length()`) and
  use compile-time literal indices or checked loop bounds. Every input vector
  load reads exactly 16 bytes inside a full 64-byte block within `data` (or
  within the local 128-byte padding buffer). Tails are never vector-loaded
  beyond their length.

## Backend portability and `simd` dispatch matrix

The module builds and passes tests on Windows, Linux, and macOS across
`native`, `wasm`, `wasm-gc`, and `js`. `simd` defaults to `true` on both `hash`
and `Hasher::new`.

| Target | `simd = false` | `simd = true` | Does `simd = true` run vector code? |
| --- | --- | --- | --- |
| `native` (Windows, Linux, macOS) | Scalar unrolled kernel | `V128` `i32x4` schedule kernel + unrolled scalar rounds | Yes: real `V128` intrinsics (SSE2 on x86-64, NEON on ARM64); no SHA-NI, no SSSE3 required |
| `wasm` (linear-memory Wasm) | Scalar unrolled kernel | `V128` SIMD128 schedule kernel with `i8x16.shuffle` + unrolled scalar rounds | Yes: Wasm SIMD128 `V128` instructions |
| `wasm-gc` | Scalar unrolled kernel | Scalar unrolled kernel (`simd` ignored) | No (scalar fallback) |
| `js` | Scalar unrolled kernel | Scalar unrolled kernel (`simd` ignored) | No (scalar fallback) |

`reset()` and `copy()` preserve the hasher's `simd` flag. Hash outputs are
bit-for-bit identical across all `simd` settings and all four backends.

## Algorithm and SIMD kernel notes

SHA-256 operates on 32-bit words modulo `2^32` (not polynomial/carry-less field
arithmetic):

- `sig0(w) = rotr(w, 7) ^ rotr(w, 18) ^ (w >> 3)`
- `sig1(w) = rotr(w, 17) ^ rotr(w, 19) ^ (w >> 10)`
- `sum0(w) = rotr(w, 2) ^ rotr(w, 13) ^ rotr(w, 22)`
- `sum1(w) = rotr(w, 6) ^ rotr(w, 11) ^ rotr(w, 25)`
- `ch(e, f, g) = (e & f) ^ (~e & g)` and `maj(a, b, c) = (a & b) ^ (a & c) ^ (b & c)`
- Schedule `W[0..16]` from big-endian block words, and for `i = 16..64`
  `W[i] = W[i-16] + sig0(W[i-15]) + W[i-7] + sig1(W[i-2])` (wrapping `u32`).
- Digest is `h[0..8]` after feed-forward, serialized big-endian.

### Scalar kernel (`scalar.mbt`)

- One 64-word `FixedArray[UInt32]` schedule buffer is allocated once per
  compression call (outside the block loop) and reused for every block. Nothing
  is allocated per block or per round.
- Sixteen `Bytes.unsafe_read_uint32_be` loads read big-endian words (in native
  release disassembly these compile to a single `mov` plus `bswap` per word).
- All 48 schedule expansions and all 64 rounds are generated as straight-line
  code. Working variables `a..h` are local `UInt32` variables (no array
  indexing in the round loop), and `K` round constants are inlined literals
  (immediate operands for `add` on x86). `rotr32` compiles to hardware `ror`
  instructions on native (verified by COFF disassembly: 16 `bswap` and 486
  `ror` instructions in the release scalar function, zero calls inside the
  block loop).

### SIMD kernel (`simd.mbt`) — layout and `K` pre-addition invariants

The kernel ports RustCrypto's `wasm32_simd128.rs` structure with two distinct
vector collections that must never be confused:

1. **Raw window (`x` in upstream; `w0..w15` SSA temporaries here)**: each vector
   holds four consecutive **raw** message schedule words
   `W[4g..4g+4]` with **no `K` added**. Upstream keeps a 4-element `x` array and
   rotates it left on each `sha256_update_x` call (`x[3]` becomes the new raw
   vector). Here `w0..w15` are immutable `let` bindings, so window rotation is
   pure variable renaming at compile time (zero instructions, zero array
   writes).
2. **Round-group vectors (`ms[j]` in upstream; `wk0..wk15` here)**: for every
   group `g` in `0..16`, `wk{g} = w{g} + k_vecs[g]` holds
   `W[4g + lane] + K[4g + lane]` — **`K` is pre-added in all four lanes for all
   16 groups**. This includes groups 12..15 (words 48..63): in upstream
   `rounds_0_47` computes groups 12..15 into `ms[0..4]` on its third outer pass
   (`k32_idx` = 48, 52, 56, 60) without executing rounds for them, and
   `rounds_48_63` consumes those `ms` vectors directly. That is why `sha_round`
   never adds `K` itself: every schedule word passed to it already has its
   matching `K` included. In our SSA form each `wk{g}` is computed just before
   its 4 rounds `4g..4g+3` and consumed immediately, so only ~4 raw window
   vectors plus the current `wk` vector are live (low register pressure, no
   `ms[4]` array, no spills of an `ms` array).

The scalar rounds are written in standard `[a, b, c, d, e, f, g, h]` variable
order (`t1 = h + sum1(e) + ch(e, f, g) + wk_lane`,
`t2 = sum0(a) + maj(a, b, c)`, `h=g; g=f; f=e; e=d+t1; d=c; c=b; b=a; a=t1+t2`
in that exact overwrite-safe order). Upstream's `sha_round` updates `s[7]` and
`s[3]` and then rotates `s` left by one slot, producing the exact same
`[a', b', c', d', e', f', g', h']` vector; both are equivalent modulo `2^32`
(and the equivalence was verified numerically in a Python model against
`hashlib` before porting). Schedule words are read via
`@simd.i32x4_extract_lane(wk{g}, lane)` with literal `lane` `0, 1, 2, 3`:
on native this compiles to `movd`/`pshufd` (`SSE2`), and on Wasm to
`i32x4.extract_lane` with constant immediates.

### Algebraic regrouping of `sha256_update_x`

Upstream's `sha256_update_x` computes `sig0` and `sig1` via `u32x4_shr`,
`u64x2_shr`, and five `u32x4_shuffle` calls. We verified in Python that its
result is exactly the standard next four raw schedule words
`W[s+16..s+20]` from raw window `[W[s..s+16]]`, and regrouped it into pure
vector `sig0_v`/`sig1_v` plus three simple lane permutes:

1. `t0 = [w1, w2, w3, w4]` and `t3 = [w9, w10, w11, w12]` (via `sched_t0` and
   `sched_t3`; `a..d` are the four raw window vectors `W[s..s+16]`).
2. `base = a + t3 + sig0_v(t0)` gives lane `l` equal to
   `w[l] + w[l+9] + sig0(w[l+1])`.
3. `s1 = sig1_v(d)` has `[sig1(w12), sig1(w13), sig1(w14), sig1(w15)]`.
   Adding `shift23_to_01(s1)` = `[sig1(w14), sig1(w15), 0, 0]` gives
   `p = [Y0, Y1, base[2], base[3]]` — lanes 0 and 1 are already the exact
   schedule words `Y0 = W[s+16]` and `Y1 = W[s+17]`!
4. Computing `sig1_v(p)` and applying `shift01_to_23` produces
   `[0, 0, sig1(Y0), sig1(Y1)]`; adding it to `p` fills lanes 2 and 3 with
   `sig1(W[s+16])` and `sig1(W[s+17])`, yielding exact `[Y0, Y1, Y2, Y3]`.

### Native SSE2 byte-swap and lane-permutation strategy (no shuffles)

The recorded native baseline has SSE2 only (`__SSSE3__` undefined). Inspection
of `D:/App/.moon/include/moonbit_simd.h` shows:

- `i32x4_shl`, `i32x4_shr_u`, `i32x4_add`, `i32x4_splat`, `i32x4_replace_lane`,
  `i32x4_extract_lane`, `v128_and_`, `v128_or_`, `v128_xor`, `v128_load`, and
  `v128_store` all have direct hardware `_mm_*` macros (`Moonbit_simd_*`),
  whereas `i8x16_shuffle` and `i8x16_swizzle` are only macro-backed under
  `#ifdef __SSSE3__` and otherwise fall back to MoonBit per-byte closure loops.
  Core `simd` has no `i32x4_shuffle` intrinsic.

Therefore on `native`:

- `bswap32_v` byte-swaps 32-bit lanes using only shifts, masks, and ORs:
  `y = ((v >> 8) & 0x00FF00FF) | ((v << 8) & 0xFF00FF00)` then
  `(y >> 16) | (y << 16)`. All operations are SSE2 lane shifts/logical ops with
  no byte shuffle and no scalar byte extraction. (On `wasm`, `bswap32_v` is a
  single `i8x16_shuffle` instruction.)
- Cross-vector lane permutes use `v128_store`/`v128_load` through two
  `FixedArray[Byte]` buffers allocated once per compression call outside the
  block loop (never per block or per round):
  - `wbuf` (256 bytes) holds the contiguous raw schedule window. Each new raw
    vector `w{g}` is stored once into `wbuf` at `g*16` via `store_wg`
    (`store_wg` is a no-op on Wasm). For group `g >= 4` with window byte offset
    `off = (g-4)*16`, `sched_t0` loads `t0` at `off + 4` (`[w1, w2, w3, w4]`) and
    `sched_t3` loads `t3` at `off + 36` (`[w9, w10, w11, w12]`) — pure 1-load
    reads of entries stored four groups earlier (off the critical
    store-to-load forwarding path). On Wasm `sched_t0`/`sched_t3` instead issue
    one `i8x16_shuffle` directly on the SSA `V128` window vectors.
  - `scratch` (128 bytes) has `zero` pre-stored once before the block loop into
    permanent zero slots at `scratch[32..48]` and `scratch[48..64]` (never
    overwritten inside the loop):
    - `shift23_to_01(v, zero, scratch)` stores `v` at `16` and loads 16 bytes
      at `24` (`[v[24..32] = v2, v3]` from `v` plus `[32..40]` from the first
      zero slot) -> `[v2, v3, 0, 0]` with 1 store + 1 load.
    - `shift01_to_23(v, zero, scratch)` stores `v` at `64` and loads 16 bytes
      at `56` (`[56..64]` from the second zero slot plus `v` lanes `v0, v1`)
      -> `[0, 0, v0, v1]` with 1 store + 1 load.
  - Total per 4-word schedule vector update on native is only 3 stores + 4 loads
    (down from 8 stores + 4 loads in our first version, which measured ~1.8x
    slower than scalar on local native runs; after this reduction the local
    ratio improved to ~1.3–1.45x). Whitebox tests verify lane results and that
    interleaved calls never disturb the pre-stored zero slots.
- All 16 schedule updates are expanded directly into the block-loop body by
  codegen (not left as separate helper functions returning `V128` by value,
  which MSVC otherwise compiles with hidden return buffers and partial
  non-inlining). Release MSVC `.obj` disassembly confirmed **zero `call`
  instructions and zero allocations inside both scalar and SIMD block loops**
  (the only two calls in each function are `moonbit_make_*` for scratch before
  the loop and `moonbit_drop_object` after the loop).

On `wasm`, `bswap32_v`, `sched_t0`, `sched_t3`, `shift23_to_01`, and
`shift01_to_23` each use a single `@simd.i8x16_shuffle` (`i8x16.shuffle`),
and vector rotations use `i32x4.shr_u`/`shl`/`v128.or` (`v128_or_`).

## Performance expectations and honest weak-case caveats

- SHA-256's 64 compression rounds for a single stream are a serial dependency
  chain: round `r+1` needs `a` and `e` produced by round `r`. Portable SIMD
  cannot parallelize four consecutive rounds of one stream without changing
  the algorithm. Like upstream `wasm32_simd128.rs`, our SIMD kernel vectorizes
  the message schedule expansion and `K` pre-addition, while the 64 mixing
  rounds run on scalar words extracted from `wk` vectors.
- Expected upside is faster schedule computation and `K` addition (4 lanes at
  once, unrolled vector `paddd`, no per-block schedule array bounds checks) and
  vector big-endian loading via vector loads plus lane byte swap. Expected
  ceiling is set by the serial 64-round chain and, on native, by lane
  extraction and store/load-forwarding lane permutes. `simd=true` is therefore
  **not guaranteed to beat `simd=false`** on every backend or size. In local
  native release dry runs on this Windows x86-64 SSE2 machine (MSVC, shared
  host also running other jobs), `own-scalar` was faster than `own-simd` on
  multi-block shapes (`own-simd` time roughly 1.3–1.5x `own-scalar` time after
  schedule memory-op reduction), while **both `own-scalar` and `own-simd` beat
  `mooncrypt`** on essentially every case in our local dry runs (typical local
  `own-scalar` time ~0.45–0.6x of `mooncrypt` time, and `own-simd` time also
  below `mooncrypt` on most bulk/stream cases; timings on a shared local host
  vary). Upstream's own `wasm32_simd128.rs` targets Wasm SIMD128 where
  `i8x16.shuffle` is one instruction and lane extraction (`i32x4.extract_lane`)
  has no `pshufd`+`movd` pair or store/load permutes; on native SSE2 the scalar
  kernel's `ror` rotations and direct `mov`+`bswap` loads avoid cross-lane
  vector permute traffic entirely. Local numbers are not published snapshots;
  authoritative measurements belong to `[BENCHMARK.md](BENCHMARK.md)` and
  `BENCHMARK-DATA.json` from complete CI runs.
- Weak cases where `simd=true` can be comparable or slower than scalar:
  - Very short inputs (`< 64` bytes): no message block is compressed in `write`
    at all; `digest()` compresses only 1 or 2 padded blocks. Fixed per-call
    setup (scratch allocation, vector constant setup, 32-byte output writing)
    dominates, and vector lane extraction overhead is amortized over very few
    blocks.
  - `stream-small-chunks` with small write chunks (e.g. 128 bytes = 2 blocks):
    frequent per-`write` entry/exit and loop setup amortize over few blocks;
    callers with small chunks that care about SIMD throughput should expect
    buffer-boundary overhead (our hasher still compresses full blocks directly
    from the input view once the internal tail buffer is filled).
  - `wasm-gc` and `js`: `simd=true` is scalar by dispatch, so there is no vector
    speedup on those backends (it remains correct and identical to scalar).
  - Compared with native CPU SHA extensions (SHA-NI on x86, SHA2 on ARM64 in
    upstream RustCrypto `sha2` default dispatch), pure portable `V128` is
    expected to be slower because SHA-NI executes 4 rounds per hardware
    instruction. This module deliberately does not use SHA-NI (pure MoonBit
    portable `V128` scope); `mooncrypt` also uses pure MoonBit scalar SHA-256
    without SHA-NI, so benchmark comparisons against `mooncrypt` compare
    portable software implementations on equal ISA footing.

## Tests and verification

Correctness is anchored to independent oracles rather than comparing our own
implementations alone:

- Offline Python stdlib `hashlib.sha256` hex digests generated by
  `_build/agent_sha256/gen_vectors.py` into `sha256/vectors_test.mbt` (never
  hand-typed): 23 lengths (`0, 1, 2, 3, 31, 32, 55, 56, 57, 63, 64, 65, 119,
  120, 127, 128, 129, 255, 256, 1000, 4095, 4096, 65537`) across all-`0xFF`,
  ramp (`i % 256`), and deterministic 32-bit LCG random patterns; classic FIPS
  180-4 vectors (`""`, `"abc"`, 2-block and 4-block FIPS messages); byte strings
  containing `0x00`, `0x80`, `0xFF`, `0x7F`; and one million `'a'` bytes. Every
  expected digest was asserted to be 32 bytes after `bytes.fromhex`.
- View offsets `0, 1, 3, 7, 15, 16, 31, 32` on all pattern lengths with distinct
  prefix/suffix sentinel bytes, plus every offset `0..31` on all padding
  boundary lengths (`55, 56, 57, 63, 64, 119, 120, 127, 128`) against
  `hashlib`. Nested `BytesView` slices with nonzero `start_offset` are tested.
- Streaming chunk sizes `[1, 2, 3, 7, 31, 55, 56, 63, 64, 65, 127, 128, 1000]`
  on 27 `hashlib` anchor lengths (including `65536`), random split sizes
  including zero-length writes on representative boundary lengths
  (`0, 1, 2, 63, 64, 65, 700, 65536`), and
  million-`'a'` streaming with chunk sizes `7, 1000, 65536`.
- `digest()` non-consuming behavior (repeated `digest()`, snapshot immutability
  after continued `write`, cumulative length verification), `reset()`
  idempotence and flag preservation, `copy()` independence across divergent
  writes and resets, and reference aliasing of plain assignment.
- Whitebox tests (`sha256/kernels_wbtest.mbt`): `rotr32` and
  `sig0`/`sig1`/`sum0`/`sum1`/`ch`/`maj` against Python-computed constants and
  truth tables; on `native`/`wasm`, exact lane tests for `k_vecs` order,
  `bswap32_v`, `store_wg`/`sched_t0`/`sched_t3`, `shift23_to_01`/`shift01_to_23`,
  `sig0_v`/`sig1_v`/`rotr32_v`, and `compress_simd_blocks` vs `compress_scalar_blocks`
  parity on random nonzero chaining states, unaligned offsets, and blocks
  flush against the exact end of `Bytes`.
- Cross-package differential checks against `moonbitstack/mooncrypt/hash/sha2`
  (`@mc_sha2.hash` default `Sha256` and `@mc_sha2.Hasher::new`/`write`/`finish`)
  run on all four backends in `benchmarks/sha256/cross_check_wbtest.mbt`.

Scoped checks run locally (Windows, MSVC native toolchain):

- `moon fmt ./sha256`, `moon info ./sha256`
- `moon check ./sha256 --target all --deny-warn`
- `moon test ./sha256 --target all`
- `moon test ./sha256 --target native --enable-coverage` (native line coverage
  reported via Cobertura: 98.17% overall (753/767 lines); all native-compiled
  production lines are 100% covered — the 14 zero-hit lines in the native report
  are `#cfg(target="wasm")` and `#cfg(target="wasm-gc")`/`#cfg(target="js")`
  bodies that are not compiled on native and are covered/tested on their own
  targets instead; specifically, native-compiled lines in `api.mbt` (44/44),
  `scalar.mbt` (409/409), and `simd.mbt` native paths and native `dispatch.mbt`
  are all 100%)
- `moon -C benchmarks fmt sha256`, `moon -C benchmarks info sha256`
- `moon -C benchmarks check --target all --deny-warn sha256`
- `moon -C benchmarks test --target all sha256`
- `moon -C benchmarks bench --target native --release --no-parallelize -p justjavac/benchmarks/sha256`

Linux/macOS execution is delegated to CI; `native` SIMD intrinsics use only
`moonbitlang/core/simd` operations that lower to SSE2 on x86-64 and NEON on
ARM64 via core's `moonbit_simd.h` macros.

## Benchmark methodology summary

Benchmarks live in `benchmarks/sha256/benchmark_wbtest.mbt` and compare three
labels in fixed order `["own-scalar", "own-simd", "mooncrypt"]`:

- `own-scalar`: `@sha256.hash(view, simd=false)` on one-shot shapes;
  `@sha256.Hasher::new(simd=false)` on streaming shapes.
- `own-simd`: `@sha256.hash(view, simd=true)` on one-shot shapes;
  `@sha256.Hasher::new(simd=true)` on streaming shapes.
- `mooncrypt`: `@mc_sha2.hash(view)` (default `Sha256` kind) on one-shot
  shapes; `@mc_sha2.Hasher::new()` on streaming shapes.

There are 15 `(workload, size, param)` shapes × 3 labels = **45 cases per
backend**:

- `hash-*` one-shot shapes: `hash-empty` (0 bytes), `hash-short` (64),
  `hash-block` (1024 at offsets 0 and 1), `hash-mid` (4096 and 65536 at offsets
  0 and 1), `hash-bulk` (1048576 at offsets 0 and 1). `<param>` is the byte
  offset inside the prebuilt backing `Bytes` (`0` or `1`), and `<size>` is the
  view byte length. Each `BytesView` is pre-sliced once outside timing.
- `stream-*` shapes: `stream-64k` (65536 total bytes in 1024 or 4096 byte
  chunks), `stream-1m` (1048576 total bytes in 4096 or 16384 byte chunks), and
  `stream-small-chunks` (65536 bytes in 128 byte chunks). Here `<size>` is
  total input bytes and `<param>` is chunk byte size. `Array[BytesView]`
  chunks are pre-sliced once outside timing. Each timed iteration constructs a
  fresh hasher inside the timer, calls `write(chunk)` for every prebuilt chunk,
  calls non-consuming `digest()` (ours) or `finish()` (`mooncrypt`), and passes
  the returned digest to `bench.keep`.

Inputs are deterministic and built outside timed closures. Every case has a
`verify()` closure run before timing that executes all three labels and asserts
equal 32-byte digests (and for `stream-*` equality with `@sha256.hash` on the
full input). Set `SHA256_BENCHMARK_REVERSE=1` to iterate cases in reverse order
for reversed-order cross-checks without changing case names. Structured results
are emitted after the stable `BENCHMARK_RESULTS ` marker from
`bench.dump_summaries()` using release mode and `--no-parallelize`.

Case names follow `"<workload>:<label>:<size>:<param>"`. `hash-empty` has
`input_bytes = 0` and is reported in nanoseconds (`ns`) because bytes-per-second
throughput is undefined for 0 bytes; other cases report byte throughput from
measured input bytes. Published CI snapshots and analysis tables belong in
`[BENCHMARK.md](BENCHMARK.md)` and `BENCHMARK-DATA.json` (regenerated by the
maintainer from complete CI runs; not committed from local dry runs).


## Performance summary (CI snapshot)

Measured on GitHub Actions across three systems (`linux` x86-64, `macos` ARM64 Apple M1,
`windows` x86-64) and four backends (`native`, `wasm`, `wasm-gc`, `js`), 45 cases per
backend (540 measurements) on source commit
[`c2160bd`](https://github.com/justjavac/moonbit-simd/commit/c2160bd95a413e1f2b3a8b77ed53c73049a985bb)
from [CI run 51629220092](https://github.com/justjavac/moonbit-simd/actions/runs/51629220092)
(attempt 1, all three OS records from this one run). Full data is in
[BENCHMARK.md](BENCHMARK.md) and [BENCHMARK-DATA.json](BENCHMARK-DATA.json).
Neither implementation uses CPU SHA-NI; ratios above 1 mean ours/SIMD faster.

- **Strong:** `own-simd` (vector `i32x4` schedule + scalar `UInt32` rounds) wins on `wasm`, beating `own-scalar` by **1.14-1.31x** on >=1 KiB cases and `mooncrypt` by **1.36-1.63x** across all cases. On `native`, `own-scalar` beats `mooncrypt` by **~1.65-1.90x** medians and best-ours beats `mooncrypt` by **1.65-1.90x**; `own-simd` on native also edges `mooncrypt` (~1.21-1.23x on mid/bulk). On `wasm`, keeping `w` vectors in SSA registers with `i8x16.shuffle` and no schedule array stores beats scalar array schedule writes.
- **Weak / SIMD not helping:**
  - On **x86-64 `native`** `own-simd` is **slower than `own-scalar`** (`SIMD speedup` medians **0.60-0.68x** on >=1 KiB workloads: SIMD takes ~1.5-1.6x scalar time), because every one of the 64 rounds extracts scalar lanes from `wk` vectors and the SSE2 schedule uses store/load permute buffers, whereas scalar code runs in pure GPR `ror`/`bswap` registers. macOS ARM64 native is closer to parity (0.81-1.14x medians on mid/bulk). Use `simd=false` for fastest single-stream throughput on x86 native.
  - **On `wasm-gc` and `js` we are slower than `mooncrypt`**: `best-ours vs mooncrypt` medians are **0.67-0.76x on `wasm-gc`** (~1.3-1.5x slower) and **0.53-0.82x on `js`** (~1.2-1.9x slower, 1 KiB `hash-block` ~0.53x). Our fully unrolled scalar function compiles to **55 KB of release JS with 652 `let` bindings** and many spilled schedule locals, whereas `mooncrypt` `narrow_block` is a **compact ~4.6 KB loop with 57 `let`s** and 8 accumulator locals that V8 and Wasm-GC optimize far better despite per-block `w` allocation.

## License

This module is MIT licensed (`LICENSE`). Adapted portions from RustCrypto
`sha2` are used under the MIT option of upstream's `MIT OR Apache-2.0` dual
license; the upstream MIT license text is reproduced verbatim in `LICENSE-MIT`
and attribution details are recorded in `NOTICE`. The `mooncrypt` comparison
package (Apache-2.0) is referenced only in development-only benchmarks and is
not part of this library's distributed code.
