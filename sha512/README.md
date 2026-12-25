# justjavac/sha512

Pure MoonBit SHA-512 hashing (FIPS 180-4, 64-byte digest, 128-byte block) with
incremental streaming state, non-consuming finalization, and a portable `V128`
`i64x2` message-schedule kernel for `native` and `wasm`. No C stubs, FFI,
assembly, or third-party runtime dependencies are used in production code.

## Upstream and ported scope

This module ports SHA-512 from RustCrypto's `sha2` crate:

- Package: `sha2` **0.11.3**
- Repository: <https://github.com/RustCrypto/hashes> (`path_in_vcs = "sha2"`)
- Revision: `7e226b747492b69c28aeab39036ac2e0478aebe3`
- Upstream license expression: `MIT OR Apache-2.0`; **MIT** is chosen for the
  adapted portions (full text in `LICENSE-MIT`; provenance in `NOTICE`).

Ported upstream components:

- `src/consts.rs`: SHA-512 initial hash values (`H512_512`) and the 80 round
  constants (`SHA512_RK`). Both are independently verified by exact integer
  square-root/cube-root fractional-part derivations (FIPS 180-4 sections 5.3.5
  and 4.2.3).
- `src/sha512/soft.rs` and `src/sha512/soft/unroll.rs`: `sig0` (`rotr 1 ^ rotr 8 ^
  shr 7`), `sig1` (`rotr 19 ^ rotr 61 ^ shr 6`), `sum0` (`rotr 28 ^ rotr 34 ^
  rotr 39`), `sum1` (`rotr 14 ^ rotr 18 ^ rotr 41`), `ch`/`maj`, the 80-word
  schedule recurrence, 80 rounds with wrapping `UInt64` arithmetic, and
  feed-forward state addition (`sha512/scalar.mbt`).
- `src/sha512/wasm32_simd128.rs`: the portable SIMD128 schedule layout and
  pipelined groups (`load_data`, `rounds_0_63`, `rounds_64_79`, `sha512_update_x`
  schedule structure, `ms` `W + K` pre-added pairs consumed by `sha_round`,
  `accumulate_state`) adapted to portable MoonBit `V128` `i64x2` intrinsics
  (`sha512/simd.mbt`).

Out of scope: SHA-384, SHA-512/224, SHA-512/256, SHA-512/t, hardware SHA-NI
(`x86_sha.rs`), AArch64 SHA2, LoongArch, and RISC-V `zknh` backends,
`cpufeatures` runtime CPU feature detection, Rust `digest` trait adapters, OID
and zeroize features, and the low-level `hazmat` `compress512` entry point. Only
unkeyed SHA-512 is provided; HMAC is not part of this API. Comparison against
`moonbitstack/mooncrypt/hash/sha2` (with explicit `kind = Sha512`) lives
exclusively in the development-only `benchmarks/` workspace and is never linked
into this module.

## Installation and imports

```text
moon add justjavac/sha512
```

In a package's `moon.pkg`:

```text
import {
  "justjavac/sha512",
}
```

The public API uses only core types (`BytesView`, `Bytes`, `Bool`, `Unit`), so
consumers do not need to import or enable experimental `moonbitlang/core/simd`
themselves. This package's own `moon.pkg` imports `moonbitlang/core/simd` with
`allow-experimental-packages` for its internal vector kernel. The root package
name alias is `@sha512`.

## Public API

| Declaration | Signature | Semantics |
| --- | --- | --- |
| `hash` | `hash(input : BytesView, simd~ : Bool = true) -> Bytes` | One-shot SHA-512 of all view bytes; returns a fresh 64-byte `Bytes`. Non-raising, never mutates or aliases `input`. |
| `Hasher::new` | `Hasher::new(simd~ : Bool = true) -> Hasher` | Fresh streaming hasher at SHA-512 IV, `0` buffered bytes, `0` byte count, storing `simd`. |
| `Hasher::write` | `Hasher::write(self : Hasher, data : BytesView) -> Unit` | Appends all `data` bytes in place; buffers `< 128` remaining bytes and compresses full 128-byte blocks. Non-raising. |
| `Hasher::digest` | `Hasher::digest(self : Hasher) -> Bytes` | Non-consuming 64-byte digest of all bytes written so far on a copied state; `self` is unchanged. |
| `Hasher::reset` | `Hasher::reset(self : Hasher) -> Unit` | Restores SHA-512 IV, `used = 0`, `n_bytes_lo = 0`, `n_bytes_hi = 0`, preserving `simd`. |
| `Hasher::copy` | `Hasher::copy(self : Hasher) -> Hasher` | Deep independent copy (fresh chaining array, block buffer, counters, and `simd` flag). |

Exact view offset convention: for `input : BytesView`, `src = input.data()` is
the backing `Bytes` and `start = input.start_offset()` is the absolute byte
offset of view byte `0` inside `src`. Only `src[start + i]` for view-relative
`i` in `[0, input.length())` is hashed; bytes before `start` or at or after
`start + input.length()` are never part of the hash. View offsets and byte
alignment never need to be multiples of 8, 16, or 128.

## Usage examples

One-shot hashing (default `simd = true`, or explicit scalar `simd = false`):

```mbt
let digest = @sha512.hash(b"abc")
assert_eq(digest.length(), 64)
assert_eq(digest, @sha512.hash(b"abc", simd=false))
```

Streaming with non-consuming snapshots and independent branching:

```mbt
let h = @sha512.Hasher::new()
h.write(b"hello")
let snapshot = h.digest()
let branch = h.copy()
h.write(b" world")
branch.reset()
assert_eq(h.digest(), @sha512.hash(b"hello world"))
assert_eq(branch.digest(), @sha512.hash(b""))
assert_eq(snapshot, @sha512.hash(b"hello"))
```

Checked examples that run under `moon test` live in the public doc comments of
`api.mbt` and in `README.mbt.md`.

## State, ownership, and aliasing

- `hash` allocates its local chaining state (8 `UInt64` words), 256-byte padding
  buffer, and output buffer per call. The returned `Bytes` is a zero-copy view
  over a freshly allocated `FixedArray[Byte]` (`unsafe_reinterpret_as_bytes`)
  of exactly 64 bytes that is never mutated afterwards. Two calls never return
  aliased buffers.
- `Hasher` is a MoonBit struct and therefore has reference semantics. Writing
  `let b = a` aliases the same hasher: `b.write(...)` or `b.reset()` changes
  `a.digest()` as well. Use `a.copy()` when an independent branch is wanted.
  `copy()` allocates fresh `h` (8 words) and `buf` (128 bytes) arrays via
  `FixedArray.copy()`, so later `write` or `reset` on either hasher never touches
  the other.
- `digest()` is non-consuming. It copies `self.h` into a fresh 8-word local
  array, copies `self.used` buffered tail bytes into a fresh zeroed 256-byte
  local `pad_buf`, pads `pad_buf`, compresses 1 or 2 final blocks into the local
  `state`, and returns a fresh 64-byte `Bytes`. `self.h`, `self.buf`,
  `self.used`, `self.n_bytes_lo`, and `self.n_bytes_hi` are never modified.
  Consequently:
  - repeated `digest()` calls on unchanged state return equal digests;
  - a `Bytes` returned earlier stays unchanged after later `write()` calls;
  - more `write()` calls after `digest()` continue hashing from the exact
    pre-`digest()` message state.
- `reset()` restores the initial IV, sets `used = 0`, `n_bytes_lo = 0UL`, and
  `n_bytes_hi = 0UL`, and keeps the `simd` flag selected by `Hasher::new` (or
  `copy`). Stale bytes in `self.buf` past `used = 0` are ignored because only
  `0..<used` bytes are ever read.

## Errors, failures, and edge rules

All public functions are non-raising: there is no error type and no `Result`.
SHA-512 defines a digest for every in-memory byte sequence of any length, so
there is no invalid length error. Specific edge rules:

- Empty input (`input.length() == 0`, including an empty subview at any valid
  byte offset inside a larger `Bytes`) hashes to the standard FIPS 180-4 SHA-512
  empty digest (verified in tests via Python `hashlib.sha512`).
- `write` with an empty view is a no-op on buffered bytes and chaining state and
  adds `0` to the byte counters, even when the empty view has a nonzero start
  offset.
- Byte counters form a 128-bit byte count `n_bytes = (n_bytes_hi << 64) |
  n_bytes_lo`: `n_bytes_lo` is `UInt64` and wraps modulo `2^64`, incrementing
  `n_bytes_hi` by 1 on each wrap. `n_bytes_hi` itself wraps modulo `2^64`, so
  total byte count is modulo `2^128` and the encoded bit length is
  `(n_bytes * 8) mod 2^128` (`bit_hi = (n_bytes_hi << 3) | (n_bytes_lo >> 61)`,
  `bit_lo = n_bytes_lo << 3`), as specified by FIPS 180-4 section 5.1.3. For
  one-shot `hash` of an in-memory view (`n <= 2^31 - 1` bytes), `n_bytes_hi = 0`
  and `bit_hi = 0`.
- FIPS 180-4 padding appends `0x80` at tail index `tail_len` (`0..127`), then
  `0x00` bytes until 16 bytes remain at the end of the final 128-byte block.
  The padded block count for the tail is 1 block (128 bytes total) when
  `tail_len < 112` (length field at bytes `112..128`) and 2 blocks (256 bytes
  total) when `tail_len >= 112` (length field at bytes `240..256`, `0x80` still
  inside the first block at `0..128` for `tail_len` up to `127`). At the exact
  boundary `tail_len = 111` one block suffices; at `tail_len = 112` two blocks
  are required. `digest()` allocates a fresh zero-initialized 256-byte
  `pad_buf` on every call so zero padding bytes between `0x80` and the length
  field are always clean and all writes stay in bounds.

## Backend portability and SIMD dispatch policy

`preferred_target` in `moon.mod` is `wasm`. Supported targets are `native`,
`wasm`, `wasm-gc`, and `js` across Windows, Linux, and macOS. No CPU feature
detection or non-baseline instruction set is required:

- `native` (x86 SSE2 baseline): `simd=true` uses `V128` `i64x2` vector operations
  (`i64x2_shl`/`i64x2_shr_u`, `i64x2_add`, `v128_xor`) for the 80-word message
  schedule and pre-adds `K` pairs in vectors (`k_vecs` of 40 `i64x2` pairs).
  Byte swapping uses a three-stage `i16x8`/`i32x4`/`i64x2` shift/OR butterfly;
  cross-vector schedule pair shifts use `v128_store`/`v128_load` into one
  640-byte `FixedArray[Byte]` `wbuf` allocated once per `compress_simd_blocks`
  call (all offsets literal multiples of 8, max byte touched 640 exclusive, all
  reads written earlier in the same block). No `i8x16_shuffle` or `i8x16_swizzle`
  is used on `native` (on SSE2 without SSSE3 those lower to slow scalar byte
  loops). The 80 rounds per block run serially on local scalar `UInt64`
  variables over `i64x2_extract_lane(ms, 0)` and `i64x2_extract_lane(ms, 1)`
  with literal lane indices (`W + K` pre-added, matching upstream `sha_round`).
  `simd=false` runs the unrolled scalar kernel with one 80-word `UInt64` schedule
  `FixedArray` allocated per `compress_scalar_blocks` call.
- `wasm` (WebAssembly SIMD128): `simd=true` uses `V128` `i64x2` schedule vectors
  with single-instruction `i8x16.shuffle` for both `u64` byte swap and cross-lane
  schedule pair permutations in SSA `V128` values, and runs the 80 rounds on
  `i64x2_extract_lane` values. `store_wg` compiles to a no-op on `wasm` so
  `wbuf` (allocated once per `compress_simd_blocks` call outside the block loop)
  is never read or written on `wasm`. `simd=false` runs the scalar kernel.
- `wasm-gc` and `js`: `V128` intrinsics are not enabled; both `simd=true` and
  `simd=false` dispatch to `compress_scalar_blocks`. On `js`, `UInt64`
  arithmetic is implemented with JavaScript `BigInt` by the toolchain, which is
  substantially slower than native `UInt64` or Wasm `i64` arithmetic for both
  `simd` modes; this is a toolchain representation property, not a SIMD path.
- Padding and buffered tails: both `hash` and `Hasher` route full 128-byte blocks
  and the final 1 or 2 padded blocks through `compress_dispatch`. Thus on
  `native` and `wasm` `simd=true` uses vectors for full message blocks and for
  padding blocks, while short messages consisting only of a padded block still
  run the vector schedule kernel on that block. `Hasher.write` compresses a
  buffered tail block from `self.buf` through the same dispatch.

## Algorithm and SIMD schedule notes

SHA-512 processes 128-byte blocks into eight `UInt64` chaining words `h0..h7`
using 80 rounds. For round `r`, with `S0(x) = rotr28 ^ rotr34 ^ rotr39`,
`S1(x) = rotr14 ^ rotr18 ^ rotr41`, `ch(e,f,g) = (e & f) ^ (!e & g)`, and
`maj(a,b,c) = (a & b) ^ (a & c) ^ (b & c)`:

- `t1 = h + S1(e) + ch(e,f,g) + K[r] + W[r]` (wrapping modulo `2^64`)
- `t2 = S0(a) + maj(a,b,c)`
- state shifts so `(a',b',c',d',e',f',g',h') = (t1+t2, a, b, c, d+t1, e, f, g)`.

The message schedule is `W[r] = sig1(W[r-2]) + W[r-7] + sig0(W[r-15]) + W[r-16]`
for `16 <= r < 80`, where `sig0(x) = rotr1 ^ rotr8 ^ shr7` and
`sig1(x) = rotr19 ^ rotr61 ^ shr6`. After all 80 rounds the working variables are
added back into `h0..h7` modulo `2^64`.

In `simd.mbt` (ported from `src/sha512/wasm32_simd128.rs`), each `V128` holds a
pair of `UInt64` words in `i64x2` lanes `[W[2i], W[2i+1]]`. Eight raw window
vectors correspond to `x[0..8]`, and 8 `ms` slots hold `W + K` pre-added pairs
`ms[i] = x[i] + (K[2i], K[2i+1])` (packed in the module-level `k_vecs` array of
40 pairs built once at startup). In each of the 4 outer x 8 inner (`j` in
`0..<8`) steps `s = 8*o + j` of `rounds_0_63`, upstream `sha512_update_x` computes
the next raw schedule pair `[W[16+2s], W[17+2s]]` from the current window, two
rounds execute from the previous contents of `ms[j]` (`i64x2_extract_lane` lanes
`0` and `1`, already containing `K`), `ms[j]` is replaced with the new `W + K`
pair for rounds `2*(8+s)` and `2*(8+s)+1`, and the window slides by one pair.
The last 16 rounds (`64..80`) read the remaining `ms[0..8]` slots directly with
no schedule update and no extra `K` addition. `sha512_update_x` computes `sig0`
and `sig1` using shifts and XORs of disjoint bit fields (for example
`(x >> 1) ^ (x << 63)` equals `rotr(x, 1)` because bit 63 is the only shifted-in
position and bit 0 is its source, disjoint from `x >> 1`), avoiding separate OR
instructions while remaining algebraically identical.

On native SSE2 without SSSE3, cross-lane pair shifts (`[a[1], b[0]]`) cannot use
`pshufb` (`i8x16_shuffle` would scalarize into a byte loop). Instead the raw
pairs are stored once per block into `wbuf` and step `s` loads `t0` from literal
byte offset `16*s + 8` and `t3` from `16*s + 72` with `v128_load` (SSE2
`movdqu`), storing each new raw pair at `16*s + 128`. On Wasm, `store_wg` is a
no-op and `sched_t0`/`sched_t3` use single-instruction `i8x16.shuffle` directly
on the SSA `V128` arguments. On native x86-64 release builds, the generated
machine code for `compress_simd_blocks` and `compress_scalar_blocks` was
disassembled and verified to have zero `call` instructions inside the block
loop and zero SSSE3 `pshufb` instructions (SSE2 `psrlq`/`psllq`/`paddq`/`pxor`
for vector schedule, scalar `bswap`/`ror` for scalar words and rotations).

Performance expectations on `native`: SHA-512 rounds are serially dependent and
two-lane `i64x2` schedule vectors only widen the independent schedule part to
two words, so bulk throughput is similar between `simd=true` and `simd=false`
(SIMD often slightly faster on very short inputs where vectorized initial load
and `K` pre-addition save setup work, and roughly tied within a few percent on
multi-kilobyte bulk inputs). Both kernels are expected to outperform generic
scalar SHA-512 implementations that loop over a 16-word ring or 80-word array
schedule per block. On `js` (`BigInt` `UInt64`) throughput is much lower than on
`native` or `wasm` for every implementation variant.

## Tests and benchmarks

Tests in `sha512/` cover FIPS 180-4 vectors, offline Python `hashlib.sha512`
digests across boundary lengths around 112/128/224 (including `0, 1, 111, 112,
113, 127, 128, 129, 223, 224, 255, 256, 257, 1024, 4096, 65536`), classic strings,
the million-`a` vector, unaligned subviews and sentinel checks, fixed and random
chunk streaming with empty writes, non-consuming `digest()`, `reset()`, `copy()`
independence and plain-assignment aliasing, byte-counter carry past `2^64`,
scalar/SIMD parity on random non-IV chaining states, and constant/property
checks for rotation and boolean helpers. Cross-library differential tests and
benchmarks against `moonbitstack/mooncrypt/hash/sha2` with `kind = Sha512` run in
`benchmarks/sha512/` on all four backends. Workload definitions and
measured comparisons are in [BENCHMARK.md](BENCHMARK.md) and
[BENCHMARK-DATA.json](BENCHMARK-DATA.json).

## Performance summary (CI snapshot)

All ratios below come from CI (`workflow_dispatch` [run 51723055449](https://github.com/justjavac/moonbit-simd/actions/runs/51723055449), `run_attempt=1`, source commit [`1e3deb5`](https://github.com/justjavac/moonbit-simd/commit/1e3deb5cf2f1bd126645176ae8787510bf4b91ae)) covering 3 OSes x 4 backends x 36 cases per backend. Full tables, means, CVs, and unrounded data are in [BENCHMARK.md](BENCHMARK.md) and [BENCHMARK-DATA.json](BENCHMARK-DATA.json). Within this module all three OS records share one `run_id`, attempt, and source commit; the five batch-6 modules were measured in separate per-module runs, so `run_id` differs across them.

Runners: Linux x86-64 (AMD EPYC 9V74), macOS ARM64 (`Apple M1 (Virtual)`), Windows x86-64 (AMD EPYC 7763). CV >= 5% affects 29/108 native, 44/108 wasm, 62/108 wasm-gc, and 37/108 js summaries (Linux `wasm-gc` bulk CV is 0.2-0.4%).

- **Strong on `native`/`wasm`**: `SIMD/scalar` medians **1.27-1.33x native** and **1.26-1.53x `wasm`** (vectorized `i64x2` `W+K` schedule feeding scalar rounds). Against `mooncrypt`, `best-ours` is **2.16-2.76x native** and **1.76-2.36x wasm** (even our scalar wins 1.72-2.05x because `mooncrypt` byte-copies into `s.buf` and allocates an 80-word `w` array per block).
- **Weak on `js` - 0.33-0.41x of `mooncrypt` (~2.4-3x slower) on every case**: our unrolled `compress_scalar_blocks` compiles to **90,884 bytes of V8 bytecode**, above V8's default `--max-optimized-bytecode-size` of **61,440** (verified via `node --print-bytecode` and `node --v8-options`), so it never reaches TurboFan. It also calls `sig0/1`/`sum0/1` as non-inlined functions with nested `BigInt.asUintN` and 16 DataView `getBigUint64` calls per block. `mooncrypt`'s 6.2 KB loop-based `wide__block` fits TurboFan.
- **Weak on `wasm-gc` - `best-ours` 0.71-0.80x on bulk** (Linux `hash-1m` 6091 vs 4374 us, CV 0.2-0.4%): release `wasm-gc` `.wasm` inspection shows our unrolled body is 20,030 bytes with **192 static `call` instructions** (`sig0/1`/`sum0/1` not inlined by moonc on `wasm-gc`) versus `mooncrypt`'s 861-byte loop with **0 calls**. `SIMD/scalar` is ~1.0 on `wasm-gc`/`js` (scalar fallback for both labels).

## References

- FIPS PUB 180-4, Secure Hash Standard, section 5.3.5 (SHA-512 IV), section 4.2.3
  (SHA-512 constants), section 5.1.3 (SHA-512 padding), section 6.3 (SHA-512
  functions, message schedule, and working variables): <https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.180-4.pdf>
- RustCrypto `sha2` crate 0.11.3: <https://github.com/RustCrypto/hashes/tree/7e226b747492b69c28aeab39036ac2e0478aebe3/sha2>
- Python standard library `hashlib.sha512` oracle used to generate expected test
  digests offline.
