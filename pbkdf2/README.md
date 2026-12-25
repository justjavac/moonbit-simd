# justjavac/pbkdf2

PBKDF2-HMAC-SHA256 password-based key derivation (RFC 8018 Section 5.2 / PKCS #5
v2.1) in pure MoonBit, with a scalar SHA-256/HMAC kernel and a 4-lane multi-buffer
`V128` (`i32x4`) SHA-256 kernel that advances four independent PBKDF2 block chains
simultaneously on `native` and linear-memory `wasm`.

Production code is 100% pure MoonBit using only the standard library and
`moonbitlang/core/simd`: no C/C++, Rust, assembly, FFI bindings, native stubs, or
third-party dependencies. The module is self-contained: SHA-256, HMAC-SHA256, and
PBKDF2 are all implemented inside `pbkdf2/` (no import of `justjavac/sha256`).

## Algorithm and specification contract

This package implements strictly **PBKDF2-HMAC-SHA256**: the pseudorandom function
is always HMAC with SHA-256 (`hLen = 32` bytes, SHA-256 block size `bLen = 64`
bytes). SHA-1, SHA-384, and SHA-512 PRFs are outside this module's scope.

For password `P`, salt `S`, iteration count `c = iter`, and requested derived-key
byte length `key_len`:

- Block index `i` runs from `1` to `nblocks = ceil(key_len / 32) = (key_len + 31) / 32`,
  encoded as a 4-byte big-endian integer `INT_32_BE(i)` (`BE32(i)`).
- `U_1(i) = HMAC-SHA256(P, S || BE32(i))`.
- For `j = 2 .. c`, `U_j(i) = HMAC-SHA256(P, U_{j-1}(i))`, where the HMAC message
  is exactly the previous 32-byte `U` digest.
- `T_i = U_1(i) ^ U_2(i) ^ ... ^ U_c(i)` (32-byte bitwise XOR of the `c` `U`
  values). `iter = 1` means `T_i = U_1(i)` with a single PRF evaluation per block.
- `DK = (T_1 || T_2 || ... || T_nblocks)[0:key_len]`, truncated to the exact
  `key_len` bytes returned.

HMAC-SHA256 (RFC 2104) follows standard midstate optimization:

1. If `password.length() > 64`, the effective HMAC key block is
   `SHA256(password)` (32 bytes) zero-padded to 64 bytes. Otherwise
   (`password.length() <= 64`, including exactly 64 and 0) the password bytes are
   zero-padded directly to 64 bytes.
2. `ipad = key_block ^ 0x36` and `opad = key_block ^ 0x5c` (each 64 bytes).
3. `inner_base` and `outer_base` are the SHA-256 chaining states obtained by
   compressing `ipad` and `opad` respectively starting from the FIPS 180-4 SHA-256
   initial hash value (IV). Because each pad block is a full 64-byte SHA-256 block,
   `inner_base` and `outer_base` already account for 64 absorbed bytes
   (`512` bits), and both leave the SHA-256 block buffer empty.

With those precomputed states, all HMAC inner and outer hashes become simple
fixed-size SHA-256 block compressions:

- For `j >= 2`, the inner HMAC input after `inner_base` is 32 bytes (`U_{j-1}`), and
  the outer HMAC input after `outer_base` is 32 bytes (inner digest). Each absorbs
  **exactly one** 64-byte padded block: 32 message bytes, byte `0x80` at byte
  offset 32, 23 zero bytes, and 64-bit big-endian bit length `768` (`96 * 8`) in the
  final 8 bytes (`w[15] = 0x00000300`, `w[8] = 0x80000000`, `w[9..14] = 0`).
  Because SHA-256 digest bytes are the big-endian serialization of its 8 chaining
  words, the 8 output words of one compression are already the exact big-endian
  message words `w[0..8]` of the next compression with **zero byte swaps and zero
  serialization**.
- For `U_1`, the inner input after `inner_base` is `S || BE32(i)` of
  `L = salt_len + 4` bytes. Its total SHA-256 message length (including the
  64-byte `ipad`) is `salt_len + 68` bytes = `(salt_len + 68) * 8` bits, and its
  SHA-256 padding occupies `u1_nblocks = (salt_len + 76) / 64` 64-byte blocks
  (`u1_nblocks >= 1`). Block count increments exactly when `salt_len` crosses
  `51 -> 52`, `115 -> 116`, etc. (`u1_nblocks = 1` iff `salt_len <= 51`).
  Both scalar and SIMD paths hash those blocks starting from `inner_base` and
  `biv` respectively, then run the identical 1-block outer hash from `outer_base`.

The PBKDF2 block/iteration loop structure follows RustCrypto `pbkdf2` 0.12.2
(`pbkdf2-v0.12.2`, `src/lib.rs`; see `NOTICE`) and RFC 8018. Cross-checks against
the bundled `moonbitlang/core/crypto/pbkdf2` `key` with `Sha256` and against Python
`hashlib.pbkdf2_hmac('sha256', ...)` confirm `iter` is `c` itself (`c` PRF
evaluations per block chain), `BE32` block indices start at 1, and `U_j` uses
`U_{j-1}` directly as its message.

## Installation and imports

Module `justjavac/pbkdf2` (version `0.1.0`, license `MIT`), package root `.`.

Add the dependency to your module's `moon.mod` (or link the workspace module
directly in `moon.work`) and import `"justjavac/pbkdf2"` in the `moon.pkg` of the
package that calls it:

```text
import {
  "justjavac/pbkdf2",
}
```

Consumers do **not** need to enable experimental packages themselves: only
`pbkdf2`'s own package imports `moonbitlang/core/simd` and declares
`options("allow-experimental-packages": [ "moonbitlang/core/simd" ])` locally.
`simd.mbt` is restricted to `["native", "wasm"]` via `targets` in `moon.pkg`, so
`wasm-gc` and `js` never compile vector declarations.

## Public API

Exact public declarations (see generated `pkg.generated.mbti`; `Int` is `Int32`):

```text
pub(all) suberror Pbkdf2Error {
  InvalidIterationCount(iter~ : Int32)
  InvalidKeyLength(length~ : Int32)
} // derives Eq, Debug; implements Show and to_string()

pub fn key(
  password : BytesView,
  salt : BytesView,
  iter~ : Int = 1000,
  key_len~ : Int = 32,
  simd~ : Bool = true,
) -> Bytes raise Pbkdf2Error
```

Only `key` and `Pbkdf2Error` are public. There is no public `Hasher` struct or
streaming type. In `pkg.generated.mbti`, optional-with-default labeled parameters
render as `iter? : Int32, key_len? : Int32, simd? : Bool`.

| Item | Signature / shape | Behavior |
| --- | --- | --- |
| `key` | `(password : BytesView, salt : BytesView, iter~ : Int = 1000, key_len~ : Int = 32, simd~ : Bool = true) -> Bytes raise Pbkdf2Error` | One-shot PBKDF2-HMAC-SHA256 derivation of exactly `key_len` bytes. Borrows `password` and `salt` read-only, retains neither, returns a fresh `Bytes`. |
| `Pbkdf2Error` | `pub(all) suberror` with `Eq`, `Debug`, `Show`, `to_string` | Raised on invalid `iter` or `key_len` before allocating output/HMAC state or reading password/salt bytes. |
| `InvalidIterationCount` | `InvalidIterationCount(iter~ : Int32)` | `iter < 1` (`iter` carries the rejected count). |
| `InvalidKeyLength` | `InvalidKeyLength(length~ : Int32)` | `key_len < 1` or `key_len > 16777216` (`length` carries the rejected byte length). |

### Examples

```moonbit
let dk32 = @pbkdf2.key(b"password", b"salt", iter=2, key_len=32, simd=true)
let scalar = @pbkdf2.key(b"password", b"salt", iter=2, key_len=32, simd=false)
assert_eq(dk32, scalar)
```

Runnable checked examples are maintained in `README.mbt.md` and in the doc
comments of `key` (`api.mbt`), and execute on CI:

- `key(b"password", b"salt", iter=1, key_len=16)` =
  `120fb6cffcf8b32c43e7225256c4f837`.
- `key(b"password", b"salt", iter=2, key_len=32)` =
  `ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43`.
- `key(b"password", b"salt")` (defaults `iter=1000, key_len=32`) =
  `632c2812e46d4604102ba7618e9d6d7d2f8128f6266b4a03264d2a0460b7dcb3`.

## State, ownership, aliasing, and memory semantics

- **Stateless one-shot API**: `pbkdf2` exposes only `key(...)`. PBKDF2 is a
  deterministic function of `(password, salt, iter, key_len)` with no incremental
  message stream, so there is no mutable public state object and therefore no
  `reset()`, `digest()`, or `copy()` API. Every `key` call constructs fresh local
  HMAC midstate arrays (`inner_base`, `outer_base`, `biv`, `bov`) and scratch
  buffers and drops them on return; repeated calls never share mutable state with
  each other and are safe to call concurrently from independent tasks (subject to
  host runtime threading rules).
- **Borrowed inputs, never retained or mutated**: `password` and `salt` are
  borrowed `BytesView`s valid for the duration of the call only. Neither view nor
  its backing storage is mutated or stored anywhere after `key` returns. Views at
  arbitrary byte offsets (`start_offset()` of `0, 1, 3, 7, 15, ...`, unaligned to 4
  or 64 bytes) are fully supported: salt copies into 64-byte block staging via
  `blit_from_bytes` bounded by `[start_offset, start_offset + length)`, and
  password reads use view-relative offsets inside the backing `Bytes`.
- **Fresh non-aliasing output**: the returned `Bytes` comes from a freshly
  allocated `FixedArray[Byte]` of exact length `key_len` converted once via
  `unsafe_reinterpret_as_bytes()`. It never aliases `password`, `salt`, internal
  scratch, or any previously returned `Bytes` (successive calls satisfy
  `!physical_equal(d1, d2)` while producing equal `Bytes` values). Mutating the
  caller's original password/salt backing arrays after return never changes an
  already returned `Bytes`.
- **Key length cap and buffers**: `key_len` is validated before allocation. Only
  `O(key_len)` output bytes plus fixed small scratch (`O(1)` words and bytes,
  independent of `iter` and `salt` size) are allocated per call: scalar path
  allocates one 64-word schedule array `w`, two 8-word arrays `d`/`u`, a 64-byte
  block buffer and setup pads; SIMD path allocates one 64-`V128` schedule array
  and four 8-`V128` arrays total (`d`, `u`, and the two splatted base-state arrays
  `biv`/`bov`), a 256-byte lane block buffer (4 lanes x 64 bytes, fixed size for **any** salt
  length), and a 128-byte lane output buffer. Nothing is allocated per block or
  per iteration inside the hot loops.
- **Best-effort pad hygiene**: local `key_block`, `ipad`, and `opad` byte arrays
  are overwritten with `0x00` right after `inner_base` and `outer_base` are
  computed. Like other GC-managed pure MoonBit code, this module cannot guarantee
  secure erasure of register/stack spills or compiler temporaries.

## Error semantics and validation order

Validation runs at the very top of `key`, before computing `salt.length()`-based
HMAC buffers, before reading any `password` or `salt` byte, and before allocating
output or HMAC state:

1. `iter < 1` -> raises `Pbkdf2Error::InvalidIterationCount(iter=iter)`.
2. `key_len < 1 || key_len > 16777216` -> raises
   `Pbkdf2Error::InvalidKeyLength(length=key_len)`.

If both arguments are invalid (for example `iter=0, key_len=0` or
`iter=-1, key_len=2000000000`), `InvalidIterationCount` always wins.

| Condition | Raised value | Exact `to_string()` output |
| --- | --- | --- |
| `iter < 1` | `InvalidIterationCount(iter=it)` | `pbkdf2: invalid iteration count {it}; expected iter >= 1` |
| `key_len < 1` or `key_len > 16777216` | `InvalidKeyLength(length=l)` | `pbkdf2: invalid key length {l}; expected 1..=16777216 (16 MiB cap)` |

Boundary and edge-case rules:

- **Iteration count**: `iter = 1` is valid (`U_1` only, no extra PRF rounds).
  Upper bound is the maximum `Int` (`Int32`, `2147483647`); the subsequent-PRF loop
  `for _ in 1..<iter` runs exactly `iter - 1` iterations and never overflows.
  `iter = 0` and negative `iter` (including `-2147483648`) raise
  `InvalidIterationCount` (matching RFC 8018 positive `c` and bundled core
  `crypto/pbkdf2` `iter <= 0` rejection).
- **Derived key length**: `key_len = 1` is valid. `key_len = 0` and negative
  lengths raise `InvalidKeyLength`. `key_len = 16777216` (16 MiB) is accepted;
  `key_len = 16777217` up to `2147483647` (including hostile values like
  `2_000_000_000`) raise `InvalidKeyLength` immediately without attempting a huge
  allocation (no OOM).
- **RFC 8018 `dkLen` limit vs 16 MiB cap**: RFC 8018 limits derived key length to
  `(2^32 - 1) * hLen = (2^32 - 1) * 32 = 137438953440` bytes (`2^32 - 1` blocks).
  This module intentionally adds a smaller documented 16 MiB (`16777216` bytes,
  `524288` blocks) cap to bound single-call memory allocation; the RFC block
  counter `BE32(i)` never overflows under this cap (`i <= 524288 << 2^32 - 1`).
  Applications needing larger outputs can derive disjoint slices with explicit
  prefix truncation from separate calls within their memory budget.
- **Empty password and empty salt**: both are valid (`salt.length() == 0` and/or
  `password.length() == 0`), matching Python `hashlib.pbkdf2_hmac` and core
  `crypto/pbkdf2` for positive `iter`/`key_len`. Whether an application accepts an
  empty password or salt is a higher-level protocol policy decision.
- **Unicode**: `BytesView` inputs are raw bytes; no string encoding or
  normalization is applied. Convert passwords explicitly (e.g. UTF-8 `String`)
  before calling if your protocol specifies an encoding.

## `simd` flag and backend dispatch matrix

Let `nblocks = (key_len + 31) / 32` be the number of 32-byte PBKDF2 blocks.

- `full_groups = nblocks / 4` groups of 4 blocks run in 4 parallel `V128` `i32x4`
  lanes when `simd=true` **and** the backend compiles vector kernels
  (`native` or `wasm`) **and** `nblocks >= 4` (`key_len >= 97`).
- `nblocks % 4` (`0..3`) remainder PBKDF2 blocks after the last full group run on
  the scalar block loop (`derive_range_scalar`), writing exact truncated bytes.
- When `nblocks < 4` (`key_len <= 96`, including `key_len = 32` and `key_len = 64`),
  `simd=true` on `native`/`wasm` calls the scalar loop directly: no group of 4
  blocks exists, so multi-lane setup would be pure overhead.
- `simd=false` always uses the scalar loop on every backend.

| Backend target | `simd=false` | `simd=true`, `key_len <= 96` (`nblocks < 4`) | `simd=true`, `key_len >= 97` (`nblocks >= 4`) |
| --- | --- | --- | --- |
| `native` | Scalar 32-bit loop | Scalar 32-bit loop (short-output threshold) | 4-lane `V128` `i32x4` multi-buffer SHA-256 on `floor(nblocks/4)` groups + scalar `nblocks % 4` tail blocks |
| `wasm` (linear-memory WASM SIMD128) | Scalar 32-bit loop | Scalar 32-bit loop (short-output threshold) | Same 4-lane `V128` `i32x4` groups + scalar `nblocks % 4` tail blocks |
| `wasm-gc` | Scalar 32-bit loop | Scalar 32-bit loop | Scalar 32-bit loop (`simd=true` scalar fallback) |
| `js` | Scalar 32-bit loop | Scalar 32-bit loop | Scalar 32-bit loop (`simd=true` scalar fallback) |

Concrete `key_len` examples on `native` and `wasm` with `simd=true`:

- `key_len = 32` or `64` (`nblocks` 1 or 2): pure scalar path.
- `key_len = 96` (`nblocks = 3`): pure scalar path.
- `key_len = 97` (`nblocks = 4`): 1 vector group computes `T_1..T_4` and writes the
  leading `min(128, 97) = 97` bytes (`T_1 || T_2 || T_3 || T_4[0]`), 0 scalar tail blocks.
- `key_len = 128` (`nblocks = 4`): 1 vector group writes all 128 bytes, 0 tail blocks.
- `key_len = 129` (`nblocks = 5`): 1 vector group writes 128 bytes (`T_1..T_4`),
  1 scalar tail block computes `T_5` and writes its first 1 byte.
- `key_len = 160` (`nblocks = 5`): 1 vector group writes 128 bytes (`T_1..T_4`),
  1 scalar tail block computes `T_5` and writes all 32 bytes.

All combinations and all four targets return bit-identical bytes.

## 4-lane multi-buffer SIMD kernel design

Unlike `sha256`'s intra-message SIMD (which vectorizes schedule groups within one
message), `simd.mbt` implements **multi-buffer (inter-message) SHA-256**:

- Chaining state and working variables `a..h` are 8 local `V128` values; lane `l`
  (`0..3`) belongs to PBKDF2 block chain `4*g + l + 1` of group `g`. Four PBKDF2
  `T` chains therefore advance in lockstep inside one 64-round compression loop.
- Every round uses only lane-local `i32x4` operations:
  - Rotations `rotr(x, n)` = `v128_or_(i32x4_shr_u(x, n), i32x4_shl(x, 32 - n))` for
    shift constants `n` in `{2, 6, 7, 11, 13, 17, 18, 19, 22, 25}` (all `1..31`, plus
    shift complements `32 - n` in `7..30`).
  - Small/big sigma functions combine those rotations and `i32x4_shr_u` with
    `v128_xor`.
  - `Ch(e, f, g) = (e & f) ^ (~e & g)` via `v128_and_`, `v128_not`, `v128_xor`;
    `Maj(a, b, c) = (a & b) ^ (a & c) ^ (b & c)` via `v128_and_`, `v128_xor`.
  - Additions and feed-forward sums use `@simd.i32x4_add` (wrapping modulo `2^32`
    per lane, matching scalar `UInt32` addition).
- Message schedule `w` is one `FixedArray[V128]` of 64 vectors allocated once
  before all loops. `w[16..64]` expands in vector form (`ssig1(w[t-2]) + w[t-7] +
  ssig0(w[t-15]) + w[t-16]`) — the schedule recurrence itself runs across 4
  streams for free inside the same `V128` lanes. Round constants are pre-splatted
  once at module initialization in `sha256_k_vec` (64 `V128` vectors).
- Fixed padding template for 32-byte messages: for `U_{j>=2}` inner and all outer
  blocks, `w[8] = 0x80000000`, `w[9..14] = 0`, `w[15] = 0x300` are written once per
  group and never modified by compression (`sha256_compress_block4` and
  `sha256_compress_block_s` only write schedule slots `w[16..64]` and `out[0..8]`).
  Per iteration, `w[0..8]` receives `u` then inner digest words, and inner and outer
  outputs are written directly back through `out` arrays — only 16 vector moves
  and 8 XOR accumulator operations per iteration outside the two 64-round
  compressions.
- Pre-splatted `inner_base` (`biv`) and `outer_base` (`bov`) `V128` arrays are built
  once per `key` call from the scalarly computed HMAC midstates so scalar and
  vector paths always share identical base states.
- For `U_1` inner, each lane's 64-byte message block is built in a 256-byte
  `lane_blk` buffer via `fill_u1_block` (salt bytes, lane-specific `BE32` block
  index, `0x80`, zero padding, and total bit length `(salt_len + 68) * 8`), packed
  into 16 `w` vectors via `vec4(read_be_u32(...))`, and compressed with `biv` for
  block 0 and chained `d` for subsequent blocks. Only 16 initial words per inner
  block touch lane packing; the `iter` loop never touches byte buffers.

### Native SSSE3 avoidance and portability

- Neither `simd.mbt` nor any other file uses `@simd.i8x16_shuffle` or
  `@simd.i8x16_swizzle` on **any** backend (`native` or `wasm`). Native x86 lowers
  generic byte shuffles to slow scalar loops without SSSE3; this kernel needs no
  byte shuffle at all because SHA-256 state and message words are already in
  numeric `UInt32` big-endian word values and `i32x4` lane ops are lane-local.
- `vec4` builds vectors from `i32x4_splat` + constant-lane `i32x4_replace_lane`
  (pure SSE2 baseline on native; compiles on `native` and `wasm` identically).
- Big-endian input words are read with 4 byte `unsafe_get` reads (`read_be_u32`)
  or `Bytes::unsafe_read_uint32_be` from `password` prehash backing; output digest
  words are extracted with `i32x4_extract_lane` and written with
  `FixedArray[Byte]::unsafe_write_uint32_be` into `lane_out`. No raw `u64` loads on
  `Bytes` (avoiding alignment UB at arbitrary `Bytes` offsets) and no pointer casts.

### Bounds, alignment, and zero-allocation invariants

- **Input view bounds**: password prehash full blocks satisfy `off + 64 <=
  start_offset + password.length() <= backing.length()`. `fill_u1_block` copies
  salt only from intersection ranges `[max(stream_off, 0), min(stream_off + 64,
  salt_len))` via `blit_from_bytes`, so every source byte index lies inside
  `[salt.start_offset(), salt.start_offset() + salt.length())` — never reading
  canary bytes outside an unaligned `BytesView`. `lane_blk` writes only offsets
  `dst_off + j` for `j in 0..64` with `dst_off` in `{0, 64, 128, 192}` inside a
  256-byte buffer.
- **Schedule bounds**: in `sha256_compress_block4` and `sha256_compress_block_s`,
  loop `t` in `0..<64` satisfies `w.length() == 64` and `sha256_k.length() == 64`
  (and `sha256_k_vec.length() == 64`); expansion `t` in `16..<64` has indices
  `t-16`, `t-15`, `t-7`, `t-2`, `t` all in `0..<64`. `base`/`out` indices are
  literals `0..7` into length-8 arrays (`s0..s7` read into locals before any `out`
  write, so `base == out` chaining updates are alias-safe, and `w` is a distinct
  64-element array from every `base`/`out`).
- **Output bounds**: `key` returns `out` of exact length `key_len`. In SIMD groups,
  `out_off = 128 * g` and `take_total = min(128, key_len - out_off)` satisfies
  `take_total` in `1..128` for every `g < full_groups` (since `key_len > 32 *
  (nblocks - 1)` and `4g + 3 <= nblocks - 1`), so `out[out_off .. out_off +
  take_total)` never exceeds `key_len` and never reads past `lane_out[128]`.
  Scalar blocks and scalar tails write `take = min(32, key_len - out_off)` bytes
  via `write_words_be_partial`, touching no byte at or beyond `key_len` (verified
  with `0xEE` canaries in whitebox tests).
- **Zero heap allocation in loops**: all `FixedArray` buffers for scalar blocks,
  SIMD groups, schedule words, HMAC midstates, and lane staging are allocated once
  per `key` call before the block/group loops. Inside `derive_range_scalar` and
  `derive_simd_groups` block and `iter` loops there are only scalar `UInt32` and
  local `V128` variables, `unsafe_get`/`unsafe_set` on preallocated arrays, and
  non-allocating `#inline` helpers (no tuple returns, no `Bytes` slices, no
  closures).

## Comparison with bundled `moonbitlang/core/crypto/pbkdf2`

Benchmarks compare against the bundled standard-library package
`moonbitlang/core/crypto/pbkdf2` (`label = "core"`, Apache-2.0, bundled with the
recorded `moonc` toolchain) via:

```moonbit
@core_pbkdf.key(
  @core_crypto.Sha256,
  password=pw_view,
  salt=salt_view,
  iter=size,
  key_len=param,
)
```

Equivalence and intentional differences:

- For `iter >= 1` and `1 <= key_len <= 16777216`, our `key` with either `simd`
  setting computes the exact same PBKDF2-HMAC-SHA256 `Bytes` as core `key` with
  `Hash` variant `Sha256` (and matches Python `hashlib.pbkdf2_hmac`). Core
  `crypto/pbkdf2` also supports SHA-1/SHA-384/SHA-512 and has no 16 MiB cap; ours is
  specialized to SHA-256 with a documented 16 MiB cap and a `simd` selector.
- Error types differ: core raises its own opaque `crypto/pbkdf2.Pbkdf2Error` with
  positional variants (`iter <= 0` / `key_len <= 0`); ours raises public
  `justjavac/pbkdf2.Pbkdf2Error` with labeled fields (`iter~`, `length~`), `Eq`
  matching, and the 16 MiB cap check. Both reject `iter < 1` before `key_len` for
  non-positive `iter` (core checks `iter <= 0` first, then `key_len <= 0`).

## Security notes

- **Iteration count and salt policy belong to the application**: this library
  faithfully computes `iter` rounds and accepts `iter = 1` or empty salt for
  specification completeness and KAT testing. Real password storage should use a
  cryptographically random salt of at least 16 bytes and an iteration count chosen
  according to current OWASP / NIST guidance and server latency budget, or a
  memory-hard KDF (e.g. Argon2id / scrypt) where appropriate.
- **Timing and comparison**: PBKDF2 runtime is data-independent with respect to
  password/salt byte values for fixed `password.length()`, `salt.length()`, `iter`,
  and `key_len` (the `password.length() > 64` branch and salt block count depend on
  lengths, not values). Derived keys returned as `Bytes` compare with ordinary
  non-constant-time `Bytes` equality; if comparing against an attacker-supplied
  expected key for authentication, use a constant-time comparator at the
  application layer.

## Tests and CI benchmarks

Correctness tests and benchmarks are executed on **GitHub Actions CI** across the
supported target matrix (`native`, `wasm`, `wasm-gc`, `js` on Linux, Windows, and
macOS per repository CI workflows); no local test, benchmark, or coverage pass
counts are claimed here.

Offline expected values are produced by Python 3 stdlib `hashlib.pbkdf2_hmac`
(`'sha256'`) and `hashlib.sha256`, embedded as literals in the repository, and
statically audited by Python scripts before CI runs:

- `pbkdf2/vectors_test.mbt`:
  - **352** closed-form Python `pbkdf2_hmac` KAT tuples covering `iter` in
    `{1, 2, 3, 4, 7, 16, 100, 1000}` (with most cases using small `iter` for fast
    JS runs), `key_len` around 32-byte PBKDF2 block and 128-byte vector-group
    boundaries (`1, 2, 15, 16, 31, 32, 33, 63, 64, 65, 95, 96, 97, 127, 128, 129,
    160, 161, 193, 255`), password lengths `{0, 1, 15, 63, 64, 65, 100, 130}`
    (crossing the `> 64` HMAC prehash branch), and salt lengths
    `{0, 1, 7, 16, 31, 64}`, plus explicit salt padding block-count transitions
    `51, 52, 55, 56, 115, 116, 119, 120`.
  - All **5 official RFC 7914 Section 11** PBKDF2-HMAC-SHA256 vectors (including
    the three `c = 4096` cases with `key_len` `64, 25, 16` and embedded-NUL
    password/salt vector 5), cross-checked against official hex strings and
    Python `hashlib`.
  - Exhaustive salt length sweep `0..=130` (131 Python expected values) and
    password length sweep around SHA-256/HMAC boundaries up to `4097` bytes
    (18 Python expected values).
  - Derived-key prefix law anchored by Python `key_len = 260` (`iter = 1..4`) and
    `key_len = 520` (`iter = 4`) digests: checks every `key_len` in `1..=260`
    plus larger boundaries up to `513` for both `simd` settings.
  - PBKDF2 `BE32` block counter carry at block indices `255/256/257` with partial
    final block (`key_len = 8227`, `iter = 2`) checked against Python.
  - Unaligned subviews at password offsets `{0, 1, 3, 7, 15}` and salt offsets
    `{0, 1, 3, 7, 15}` (75 combinations across 3 anchors) with surrounding
    `0xAA`/`0x55` canary bytes and full-backing non-mutation assertions, each
    checked against Python oracle hex.
- `pbkdf2/api_test.mbt`: exact `InvalidIterationCount`/`InvalidKeyLength` variants,
  fields, `Eq`, `to_string()` text, `iter`-before-`key_len` precedence, minimum
  `Int32` values, hostile `key_len` (`2000000000`, `2147483647`, `16777217`)
  rejection without allocation, default parameters, empty password/salt cases,
  fresh non-aliasing output (`physical_equal` false), and caller input non-retention.
- `pbkdf2/pbkdf2_wbtest.mbt`:
  - All backends: `sha256_sum_into` against 21 Python `hashlib.sha256` digests
    (aligned and at 5 unaligned view offsets, plus output tail canary checks),
    SHA-256 compression `w[0..16]` preservation and in-place chaining,
    `fill_u1_block` independent SHA-256 padding invariants (message bytes, `0x80`
    position, zero run, exact bit-length `UInt64`, minimal block count),
    `write_words_be_partial` byte-prefix and canary checks.
  - `#cfg(any(target="native", target="wasm"))` gated tests: `sha256_k_vec` lane
    equality with `sha256_k`; `sha256_compress_block4` parity against independent
    per-lane scalar `sha256_compress_block_s` on 24 random non-initial chaining
    states with garbage-filled `w[16..64]` sentinels and in-place alias checks;
    `derive_simd_groups` parity with scalar reference and exact write-length
    canaries for partial `key_len`.
- `benchmarks/pbkdf2/crosscheck_wbtest.mbt`: cross-checks `own-scalar`, `own-simd`,
  and `core` (`@core_pbkdf.key` with `Sha256`) on **96** varied parameter tuples
  (unaligned views, empty and `> 64` passwords, multi-block salt lengths, `iter`
  up to `100`, 16 `key_len` boundaries) and on all **12** benchmark shapes across
  all four backends on CI.

CI tests keep total SHA-256 compression work modest so `js` finishes in seconds:
small `iter` dominates the closed-form tables, only four KAT tuples use
`iter = 1000` with small `key_len`, and `iter = 4096` appears only in the official
RFC 7914 vectors.

### Benchmark harness (`benchmarks/pbkdf2/`)

- Labels in exact forward order: `["own-scalar", "own-simd", "core"]` (`own-scalar`
  calls `key(..., simd=false)`, `own-simd` calls `key(..., simd=true)`, `core` calls
  bundled `crypto/pbkdf2` with `Sha256`).
- `<size>` is `iter` and `<param>` is `key_len`. The 12 shapes in exact order are:

| # | workload | `size` (`iter`) | `param` (`key_len`) | `nblocks` | `own-simd` on `native`/`wasm` |
| - | --- | --- | --- | --- | --- |
| 0 | `pbkdf2-k32` | 16 | 32 | 1 | scalar (`nblocks < 4`) |
| 1 | `pbkdf2-k32` | 256 | 32 | 1 | scalar (`nblocks < 4`) |
| 2 | `pbkdf2-k32` | 1024 | 32 | 1 | scalar (`nblocks < 4`) |
| 3 | `pbkdf2-k64` | 64 | 64 | 2 | scalar (`nblocks < 4`) |
| 4 | `pbkdf2-k64` | 256 | 64 | 2 | scalar (`nblocks < 4`) |
| 5 | `pbkdf2-k64` | 1024 | 64 | 2 | scalar (`nblocks < 4`) |
| 6 | `pbkdf2-k128` | 64 | 128 | 4 | 1 vector group, 0 tail |
| 7 | `pbkdf2-k128` | 256 | 128 | 4 | 1 vector group, 0 tail |
| 8 | `pbkdf2-k128` | 1024 | 128 | 4 | 1 vector group, 0 tail |
| 9 | `pbkdf2-k160` | 256 | 160 | 5 | 1 vector group, 1 tail block |
| 10 | `pbkdf2-c16-k128` | 16 | 128 | 4 | 1 vector group, 0 tail |
| 11 | `pbkdf2-c4096-k64` | 4096 | 64 | 2 | scalar (`nblocks < 4`) |

- Case names are `"{workload}:{label}:{size}:{param}"` giving exactly 36 unique
  cases per backend (4 colon-separated segments each). Setting environment
  variable `PBKDF2_BENCHMARK_REVERSE=1` iterates cases in reverse order without
  changing case names.
- Fixtures are fixed deterministic 16-byte `password` (`(i*73 + 41) & 0xFF` at
  index `i`, hex `2972bb044d96df2871ba034c95de2770`) and 16-byte `salt`
  (`(i*151 + 199) & 0xFF`, hex `c75ef58c23ba51e87f16ad44db7209a0`) pre-sliced as
  `BytesView` values outside timing. Both are `<= 64` bytes, so the HMAC key
  prehash branch (`> 64`) is not taken for benchmark fixtures (it is covered in
  tests); password zero-padding and `ipad`/`opad` midstate absorption run inside
  timing for all labels.
- Timed basis: each callback performs the full public one-shot derivation for its
  label — HMAC `ipad`/`opad` setup and midstate precompute, `U_1` and `U_{2..c}`
  PRF chains and XOR accumulation for all blocks, and fresh exact-`key_len` `Bytes`
  allocation/writes — and passes the result to a dedicated `bench.keep` sink.
- `verify()` runs outside timing (in both the inventory test and before each
  `bench.bench`) and asserts `own-scalar`, `own-simd`, and `core` results all have
  length `key_len` and equal embedded Python `hashlib.pbkdf2_hmac` expected hex.
- Report units are `ns` per derivation (`mean_us * 1000`); logical byte-count for
  GiB/s throughput is `0` (not reported as throughput). The generated CI report
  and unrounded CI statistics are published by the repository maintainer in
  `BENCHMARK.md` and `BENCHMARK-DATA.json`.

## References

- [RFC 8018 — PKCS #5 v2.1: Password-Based Cryptography Specification (Section 5.2 PBKDF2)](https://www.rfc-editor.org/rfc/rfc8018)
- [RFC 2104 — HMAC: Keyed-Hashing for Message Authentication](https://www.rfc-editor.org/rfc/rfc2104)
- [FIPS PUB 180-4 — Secure Hash Standard](https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.180-4.pdf)
- [RFC 7914 — The scrypt Password-Based Key Derivation Function (Section 11 PBKDF2-HMAC-SHA256 test vectors)](https://www.rfc-editor.org/rfc/rfc7914)
- [RustCrypto `password-hashes` `pbkdf2` crate](https://github.com/RustCrypto/password-hashes/tree/master/pbkdf2) (`0.12.2`, tag `pbkdf2-v0.12.2`, commit `165f4a8907354e89dbdc0cab0545f4d7fe8a89bd`)
- [MoonBit core SIMD documentation](https://mooncakes.io/docs/moonbitlang/core/simd)

## Performance summary (CI snapshot)

All numbers below come from the GitHub Actions CI snapshot (four backends `native`, `wasm`, `wasm-gc`, `js` across Linux, macOS, and Windows; 36 cases per backend, `432` summaries per module). `SIMD/scalar` = `mean(own-scalar)/mean(own-simd)`; `best/ref` = `best-ours vs fastest comparison`. Ratios above 1 mean ours (or SIMD) is faster. Full 12-environment tables, unrounded statistics, and CV markers are in [`BENCHMARK.md`](BENCHMARK.md); complete JSON is in [`BENCHMARK-DATA.json`](BENCHMARK-DATA.json).

- **SIMD shines only at `key_len >= 97`:** for `key_len=128` (1 full 4-block group), `SIMD/scalar` medians are `2.45x` native and `2.94x` on `wasm` (`best/ref` vs `core` `2.29x` native / `1.90x` `wasm`, lifting our slower scalar `0.91x`/`0.60x`). `key_len=160` (1 group + 1 tail) gives `1.90x` native `SIMD/scalar`.
- **Scalar on all labels for `key_len` 32/64:** 7 of 12 shapes (`k32`, `k64`, `c4096-k64`) dispatch to scalar for both `simd` flags (`SIMD/scalar` `1.00`). On those shapes we trail `core` on `wasm` (`best/ref` `0.63` median) and are near parity on native (`0.93`), `wasm-gc` (`~1.07`), while beating `core` on `js` (`~2.23`).
- **Noise and Windows `core` caveat:** median sample CV is `4.56-5.74%` on native/`wasm`/`wasm-gc` (`202/432` samples CV >= 5%), so near-1.0 ratios are noisy. `core` PBKDF2 is anomalously slow on Windows native (`core` ~`12.9 ms` for `iter=1024` vs `~0.35 ms` Linux native, non-SSSE3 `i8x16_shuffle` fallback in core SHA-256 schedule), producing `~24-47x` Windows `best/ref` medians that must not be read as SIMD speedups.

- Snapshot provenance: one GitHub Actions `workflow_dispatch` run [51835585862](https://github.com/justjavac/moonbit-simd/actions/runs/51835585862) (`run_attempt = 1`, `source_commit = f2970cb37d17bfd21c502bb296fb1c834c8c6fe6`, `working_tree_dirty = false`). All three OS records inside this module share that single `run_id`, commit, and attempt and cover all four backends (`native`, `wasm`, `wasm-gc`, `js`) with all 36 cases each (`3 x 4 x 36 = 432` summaries; core runner calibrated batching with `runs = 10` batch samples). Across the 10 new modules each module's snapshot comes from its own single-library dispatch, so `run_id` differs across modules while `source_commit` and toolchain are shared: CI pinned immutable toolchain `1.0.0-rc3+db98f2bb1-nightly` (`moon 0.1.20261223`), Node `v24.24.0` on all three OSes. Runner CPUs: Linux `Intel(R) Xeon(R) 6973P-C`, macOS `Apple M1 (Virtual)` (`arm64`), Windows `AMD EPYC 7763 64-Core Processor`. Median sample CV (`std_dev_pct`) per backend is native `4.56%`, `wasm` `5.49%`, `wasm-gc` `5.74%`, `js` `2.40%`; `202/432` summaries have CV >= 5% (native `50/108`, `wasm` `58/108`, `wasm-gc` `60/108`, `js` `34/108`). Upstream and comparison package versions, licenses, and adapter descriptions are recorded in the header and JSON of this module's report.
