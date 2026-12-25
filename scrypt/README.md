# justjavac/scrypt

`scrypt` is the RFC 7914 password-based key derivation function in pure MoonBit,
with a scalar `UInt32` Salsa20/8 `BlockMix` kernel and a portable four-vector
`V128` (`i32x4`) Salsa20/8 `BlockMix` kernel on `native` and linear-memory `wasm`.
Everything is self-contained inside this package: FIPS 180-4 SHA-256 compression,
RFC 2104 HMAC-SHA256 with precomputed pad states, RFC 8018 PBKDF2 (with `c = 1` for
scrypt), `BlockMix`, `ROMix` (`SMix`), and parameter validation.

- **Pure MoonBit**: no C/C++/Rust, assembly, FFI bindings, native stubs, or
  native-library dependencies. Production imports only `moonbitlang/core/simd`
  (experimental-package acknowledgement is declared in this package's own
  `moon.pkg`, so downstream packages do not need to enable it).
- **Backends**: `native`, `wasm`, `wasm-gc`, and `js` on Windows, Linux, and macOS.
- **Upstream reference**: RustCrypto `password-hashes` `scrypt` **0.12.0**
  (tag `scrypt-v0.12.0`, commit
  `a795bf6f2dea6b9700fcc78f82a2ceaa19f36da7`, path `scrypt/`, MIT license —
  see `LICENSE-MIT` and `NOTICE`).
- **Comparator in benchmarks**: `moonbitstack/mooncrypt/kdf/scrypt` (`0.5.2`).

## Algorithm and variant

`key` computes RFC 7914 section 6 `scrypt(P, S, N, r, p, dkLen)`:

1. Initial key expansion with `PBKDF2-HMAC-SHA256` (PRF = HMAC-SHA256, iteration
   count `c = 1`):
   `B = PBKDF2-HMAC-SHA256(P, S, 1, 128 * r * p)`, producing `p` blocks
   `B_0, ..., B_{p-1}` of `128 * r` bytes each.
2. For each `i` in `0 .. p` (executed sequentially in one thread), `ROMix`
   (`SMix`, RFC 7914 section 6) transforms `B_i` in place using an arena `V` of
   `N` blocks (`128 * N * r` bytes):
   - `X = B_i`.
   - First pass (`j` from `0` to `N - 1`): `V[j] = X`; `X = BlockMix(X)`.
   - Second pass (`N` iterations): `j = Integerify(X) mod N`;
     `X = BlockMix(X xor V[j])`.
3. Concatenate the mixed blocks `B' = B'_0 || ... || B'_{p-1}` and derive the
   final key with a second `PBKDF2-HMAC-SHA256` at `c = 1`:
   `DK = PBKDF2-HMAC-SHA256(P, B', 1, out_len)`.

### BlockMix, Salsa20/8, and even/odd permutation

`BlockMix` (RFC 7914 section 5) takes `2 * r` 64-byte sub-blocks `B_0, ..., B_{2r-1}`:

- Initialize `X` to the last sub-block `B_{2r-1}`.
- For `i` from `0` to `2r - 1`: `X = Salsa20/8(X xor B_i)` and save `Y_i = X`.
- Output order is `Y_0, Y_2, ..., Y_{2r-2}, Y_1, Y_3, ..., Y_{2r-1}`: even-indexed
  results occupy the first `r` sub-blocks (`pos = (i/2) * 64` for even `i`) and
  odd-indexed results occupy the second `r` sub-blocks (`pos = (i/2) * 64 + r * 64`
  for odd `i`).

`Salsa20/8` (RFC 7914 section 3) runs four double rounds (column quarter rounds
then row quarter rounds) of add-xor-rotate with rotation offsets **7, 9, 13, 18**,
followed by feedforward addition of the input 16 words. All word arithmetic uses
`UInt32`, which compiles to 32-bit integer/bitwise operations on every backend
(including `js` without `BigInt`).

### `Integerify` modulo power-of-two `N` via low 32-bit mask

`Integerify(X)` is the little-endian integer encoded by the last 64-byte sub-block
`X_{2r-1}` (first 8 bytes little-endian, 64-bit value; RFC 7914 section 6). For
any power-of-two `N = 2^k` representable in positive `Int32` (`N <= 2^30`, so
`k <= 30 < 32`), reducing modulo `N` depends only on the low `k` bits of the
64-bit integer. Those bits lie entirely in the **first 4 bytes (low `u32`)** of
that sub-block, so:

`Integerify(X) mod N = lo_u32_le(last_64_bytes) & (N - 1)`

is exact and never needs `UInt64` modulo or `BigInt`. Because `N - 1` is
non-negative and has high bit 0, the masked value is guaranteed in `0 .. N - 1`
and converts to a non-negative array index.

### Upstream layout adaptation (canonical `B`/`V` without whole-block shuffles)

RustCrypto's `sse2.rs`/`simd128.rs` backends call `shuffle_in` before `ROMix` and
`shuffle_out` after `ROMix` to keep `V` and `B` in `PIVOT_ABCD` diagonal word order
inside each 64-byte sub-block. This package instead keeps **canonical RFC 7914
byte layout** everywhere in `B` and `V` (like upstream `soft.rs`) and packs/unpacks
each 64-byte sub-block locally inside `block_mix_simd`:

- Pivoted vectors loaded before rounds are
  `a = [x0, x5, x10, x15]`, `b = [x4, x9, x14, x3]`,
  `c = [x8, x13, x2, x7]`, `d = [x12, x1, x6, x11]` (lane `l` holds column `l` of
  the Salsa20 state, so the four quarter-round steps vectorize all four column
  quarter rounds at once).
- Each of the 8 round iterations executes
  `b ^= rol(a+d, 7)`, `c ^= rol(b+a, 9)`, `d ^= rol(c+b, 13)`, `a ^= rol(d+c, 18)`,
  then the `sse2.rs` permutations: `d` rotated left by 1 lane (`0x39`), `c` rotated
  left by 2 lanes (`0x4E`), `b` rotated right by 1 lane (`0x93`), and the
  `(b, d) = (d, b)` swap — which maps to `b_new = (d1,d2,d3,d0)` and
  `d_new = (b3,b0,b1,b2)`. After the permute, lanes hold Salsa20 **rows**, so the
  same quarter-round steps on the next iteration compute row quarter rounds.
- Two permutations compose to the identity on `(a, b, c, d)` positions, so after
  8 iterations the four vectors are back in the exact `PIVOT_ABCD` positions.
  Adding the saved initial vectors and unpacking word `k` to canonical word
  `PIVOT_ABCD[k]` therefore yields the exact canonical Salsa20/8 output without
  any whole-block `shuffle_in`/`shuffle_out` pass. Word 0 (`PIVOT_ABCD[0] = 0`) is
  also unchanged, so `Integerify` is identical in both layouts.

## Installation and imports

Add the module to your `moon.mod` dependencies (or use it inside this workspace):

```text
import {
  "justjavac/scrypt",
}
```

In MoonBit source, refer to the package with its default alias `@scrypt`.

## Public API

Generated interface is in `pkg.generated.mbti` (produced by `moon info`).

| Declaration | Signature / shape | Description |
| --- | --- | --- |
| `key` | `pub fn key(password : BytesView, salt : BytesView, n~ : Int = 1024, r~ : Int = 8, p~ : Int = 1, out_len~ : Int = 32, simd~ : Bool = true) -> Bytes raise ScryptError` | One-shot RFC 7914 scrypt derivation returning fresh `out_len` bytes |
| `ScryptError` | `pub(all) suberror ScryptError` (`#derive(Eq, Debug)`) | Typed parameter validation error; supports `==`, `Debug`, `Show`, and `.to_string()` |
| `InvalidN` | `InvalidN(n~ : Int32)` | `n` is not a power of two `>= 2` |
| `InvalidR` | `InvalidR(r~ : Int32)` | `r` is out of range or `128 * n * r` exceeds the per-chain arena cap |
| `InvalidP` | `InvalidP(p~ : Int32)` | `p` is less than 1 or `r * p` exceeds counter/`B` byte caps |
| `InvalidKeyLength` | `InvalidKeyLength(length~ : Int32)` | `out_len` is less than 1 or exceeds the output byte cap |

### Basic example

```moonbit
let dk = try! @scrypt.key(b"password", b"NaCl", n=16, r=1, p=1, out_len=32)
// Python hashlib.scrypt(b"password", salt=b"NaCl", n=16, r=1, p=1, dklen=32):
// aec6b7483ed26e08802b41f4032086a0e886be7ac48fcfd92ff0cef8109752f4
assert_eq(dk.length(), 32)
assert_eq(
  try! @scrypt.key(b"password", b"NaCl", n=16, r=1, p=1, out_len=32, simd=false),
  dk,
)
```

For real password storage, use production parameters such as `n = 16384` (or
higher, budget permitting), a fresh random salt of at least 16 bytes per
password, and `out_len = 32`. Do not use the tiny `n = 16` values above (chosen
for fast deterministic examples and tests) to protect real passwords.

## Parameter validation and error semantics

All validation runs **before allocating any buffer and before reading any byte
of `password` or `salt`**, in this exact precedence order: **`n` -> `r` -> `p` ->
`out_len`**. All bounds use `Int64` arithmetic or integer division so even
`Int32` extremes (`-2147483648`, `2147483647`) cannot wrap `Int32` or `Int64`
products or cause an out-of-memory abort.

| Variant raised | Exact condition | Rationale |
| --- | --- | --- |
| `InvalidN(n~)` | `n < 2 \|\| (n & (n - 1)) != 0` | RFC 7914 requires `N` power of two greater than 1 |
| `InvalidR(r~)` | `r < 1`, or `r.to_int64() > 16777216`, or `r.to_int64() > 67108864L / (128L * n.to_int64())` | `r >= 1` per RFC; standalone `r <= 2^24` guard; per-chain arena `128 * n * r <= 67108864` bytes (64 MiB) cap |
| `InvalidP(p~)` | `p < 1`, or `p.to_int64() > max_rp` where `max_rp = min(8388607, 16777216L / (128L * r.to_int64()))` | `p >= 1`; `r * p <= 8388607` is exactly `128 * r * p < 2^30` (RFC/RustCrypto/mooncrypt counter bound); `128 * r * p <= 16777216` (16 MiB initial `B` cap, equivalently `r * p <= 131072`) |
| `InvalidKeyLength(length~)` | `out_len < 1 \|\| out_len > 16777216` | `dkLen >= 1` per RFC; 16 MiB documented cap prevents hostile OOM |

Consequences of these caps after validation succeeds (all `Int32` byte lengths
fit with wide margin on linear-memory Wasm as well as native):

- `n` is a power of two in `2 .. 2^30`, and `n <= 524288` whenever `r = 1` (smaller
  for larger `r`: `n * r <= 524288`).
- `block_bytes = 128 * r <= 33554432` (32 MiB, since `n >= 2` and arena <= 64 MiB).
- `b_len = 128 * r * p <= 16777216` (16 MiB) and `v_len = 128 * n * r <= 67108864`
  (64 MiB). `r * p <= 131072` implies `4 * r * p <= 524288` PBKDF2 blocks for `B`,
  far below the PBKDF2 `(2^32 - 1)` 32-byte block counter limit.

Other input edges:

- Empty password (`password.length() == 0`) and empty salt (`salt.length() == 0`)
  are valid per RFC 7914 and supported (including zero-length views at non-zero
  backing offsets). Salt uniqueness/entropy, not salt non-emptiness in the KDF,
  is the caller's security responsibility.
- Unaligned `BytesView` slices (`start_offset()` of `0, 1, 2, 3, 7, 15, 16, 31`,
  etc.) are handled through `data()` and `start_offset()` consistently; loads are
  bounded by the view length.

### Comparison with mooncrypt parameter handling

`moonbitstack/mooncrypt/kdf/scrypt` `Params::new` and `key` are non-raising and
`abort` on invalid `n`, `r`, or `p` (`r * p` check `r * p < (1 << 30) / 128`).
This package raises typed `ScryptError` values instead of aborting and applies
stricter memory-safety caps (64 MiB per-chain arena, 16 MiB `B`, 16 MiB output).
Benchmark and crosscheck calls pass only parameters accepted by both libraries.

## State, ownership, aliasing, and lifetime semantics

- **One-shot API**: there is no public mutable hasher/state object, so aliasing
  between copies of a state struct does not arise. All working state (`B` buffer,
  `V` arena, ping-pong block buffers, Salsa20/HMAC/SHA-256 scratch) is local to
  `key` and becomes unreachable after it returns.
- **Borrowed inputs**: `password` and `salt` are borrowed read-only, never
  mutated, and never retained. `hmac_pads_new` copies the key block (or its
  SHA-256 digest when longer than 64 bytes) into fresh arrays and precomputes
  derived inner/outer chaining states immediately; mutating the caller's password
  or salt backing storage after `key` returns cannot change the returned key.
- **Fresh result**: each call allocates a fresh result array and returns its
  `Bytes` view of exact length `out_len`. Two calls never satisfy
  `physical_equal`, and the result never aliases `password` or `salt`.
- **Arena reuse across `p`**: `key` allocates one `V` arena and reuses it across
  all `p` chains sequentially (matching upstream `romix_sequential` and
  mooncrypt's per-call arena use). This saves repeated large allocations while
  keeping total `ROMix` work at `p` full passes. All arena, block, and scratch
  allocations happen inside the public `key` call.

## Backend and `simd` dispatch matrix

| Target | `simd=false` | `simd=true` | File / gating mechanism |
| --- | --- | --- | --- |
| `native` (Windows, Linux, macOS) | Scalar `UInt32` Salsa20/8 BlockMix for every BlockMix | 4-vector `V128` (`i32x4`) BlockMix for every BlockMix (`r >= 1`; **no short-input threshold**) | `simd.mbt` enabled via `moon.pkg` `options.targets` = `["native", "wasm"]`; `#cfg` in `romix.mbt` |
| `wasm` (linear-memory Wasm with SIMD128) | Scalar `UInt32` Salsa20/8 BlockMix | 4-vector `V128` (`i32x4`) BlockMix for every BlockMix (`r >= 1`; no short-input threshold) | Same as `native` |
| `wasm-gc` | Scalar `UInt32` Salsa20/8 BlockMix | Scalar fallback (`simd=true` uses scalar kernel) | `block_mix_dispatch` `#cfg(not(any(target="native", target="wasm")))` |
| `js` | Scalar `UInt32` Salsa20/8 BlockMix (no `BigInt` words) | Scalar fallback (`simd=true` uses scalar kernel) | Same scalar fallback branch |

`simd=true` on `native`/`wasm` always runs the vector kernel for all valid `r`
(including `r = 1`, which already has two Salsa20/8 sub-blocks per BlockMix) and
`simd=false` always runs the scalar kernel on every backend. Both paths share
the exact same `romix_chain` and PBKDF2/HMAC/SHA-256 code and produce byte-for-byte
identical keys.

## SIMD kernel and portability notes

- **Four `i32x4` vectors per Salsa20/8 state**: `BlockMix` keeps its chaining state
  `X` in four `V128` registers across sub-blocks (loaded once from the last
  sub-block in `PIVOT_ABCD` order). Rotates use `@simd.i32x4_shl`,
  `@simd.i32x4_shr_u`, and `@simd.v128_or_`; additions use `@simd.i32x4_add`;
  mixing uses `@simd.v128_xor`. No multiply instructions are used at all.
- **No SSSE3 / byte-shuffle dependence on `native`**: the code never calls
  `@simd.i8x16_shuffle` or `@simd.i8x16_swizzle` (generic byte shuffle on native
  x86 without SSSE3 lowers to a slow scalar fallback). `_mm_shuffle_epi32` lane
  permutes (`0x39`, `0x4E`, `0x93`) are built from two overlapping 16-byte
  `@simd.v128_store` calls (offsets `0` and `16`) and one `@simd.v128_load` at
  offset `4`, `8`, or `12` inside a preallocated 32-byte scratch buffer. On SSE2
  these are baseline `movdqu` loads/stores (and LLVM may fold constant-offset
  forwarding into `pshufd`); no SSSE3 instruction or CPU feature check is needed.
- **Input packing and output unpacking**: input chunks are packed into a
  preallocated 64-byte scratch buffer via 16 `unsafe_read_uint32_le` loads and 16
  `unsafe_write_uint32_le` stores using `pivot_abcd`, then loaded with four
  `v128_load` calls. Outputs are extracted with `i32x4_extract_lane` (constant
  lanes `0..3`) and written to canonical even/odd positions via
  `unsafe_write_uint32_le`. No `Bytes` `u64` pointer casts or alignment
  assumptions are made; unaligned byte offsets are safe on all backends.
- **Zero heap allocation in hot loops**: arena `V`, `B`, block ping-pong buffers,
  Salsa20 16-word scratch, 64-byte `pack_buf`, 32-byte `perm_buf`, `Sha256Stream`
  (state, 64-word schedule, 64-byte block buffer), and `HmacPads` scratch buffers
  are all allocated **once per `key` call before loops**. `ROMix` passes, every
  `BlockMix` call, every SHA-256 compression, every HMAC evaluation, and every
  PBKDF2 iteration loop perform zero heap allocations, no tuple returns, and no
  closures. SIMD scratch helper accesses stay inside bytes `0..64` of `pack_buf`
  and `0..32` of `perm_buf`; whitebox tests with oversized sentinel-filled
  scratch buffers verify tails remain untouched on `native` and `wasm`.

## Limits and security notes

- `n` must be a power of two `>= 2`; `r >= 1`; `p >= 1`; `out_len` in
  `1 .. 16777216`. Combined caps: per-chain arena `128 * n * r <= 64 MiB` and
  initial `B` `128 * r * p <= 16 MiB` (so maximum arena for `p = 1` is 64 MiB, e.g.
  `N = 1048576, r = 8` would need 1 GiB and is rejected with `InvalidR` before
  allocation). Only sequential single-threaded `p` execution is implemented;
  `p` multiplies CPU work linearly without multiplying peak arena memory.
- RFC 7914 and upstream note derived keys should be compared in constant time
  when used for password verification (`==` on `Bytes` is not constant-time).
- scrypt's memory hardness assumes an honest random salt; using constant salts
  or reusing password-derived salts weakens password storage.

## Tests and CI benchmarking

Tests and benchmarks are executed on **GitHub Actions CI** across the full
`native` / `wasm` / `wasm-gc` / `js` matrix (not run locally on the Windows
development machine). Test coverage includes:

- RFC 7914 section 12 official vectors: vector 1 (`N = 16, r = 1, p = 1`) and
  vector 2 (`N = 1024, r = 8, p = 16`) on all four backends in both `simd` modes,
  and vector 3 (`N = 16384, r = 8, p = 1`, 16 MiB arena) in a `native`-only test.
  The 1 GiB `N = 1048576` vector is intentionally excluded from CI tests.
- 200 offline Python `hashlib.scrypt` (OpenSSL C) expected-hex cases covering
  password lengths including `0, 1, 63, 64, 65, 130`, salt lengths including
  `0, 1, 8, 16, 32`, `out_len` including `1, 16, 31, 32, 33, 64, 100`, `r` in
  `1, 2, 3, 4, 5, 8`, `p` in `1, 2, 3, 4`, and power-of-two `n` from `2` to `4096`,
  each checked in both `simd=false` and `simd=true` modes.
- Self-contained primitive vectors cross-checked against Python `hashlib` and
  `hmac` (142 SHA-256 length/boundary KATs plus the FIPS million-`a` vector, 20
  HMAC-SHA256 KATs including RFC 4231 cases, 37 PBKDF2-HMAC-SHA256 KATs with `c = 1`
  and `c > 1`) and pure-Python Salsa20/8, BlockMix, and `ROMix` KATs (validated
  against `hashlib.scrypt`), scalar vs SIMD BlockMix parity on random states,
  scratch canary checks, unaligned input canaries, non-mutation, fresh result
  non-aliasing, exact `ScryptError` variants/fields and precedence, and `Show`
  strings. An offline Python audit script re-verifies every embedded expected hex
  string directly from the `.mbt` sources.

The comparison adapter in `benchmarks/scrypt/` benchmarks 12 `(workload, N, p)`
shapes (`r` encoded in workload names `scrypt-r1-p1` through `scrypt-r8-p2`,
`out_len = 32`) with labels `own-scalar`, `own-simd`, and `mooncrypt` (36 cases).
Timed callbacks measure the full public one-shot `key` derivation including
arena allocation and PBKDF2 rounds (`ns` per derivation), and `verify()` checks
all three labels against Python `hashlib.scrypt` expected keys outside timing.
CI snapshots and generated comparison tables live in `BENCHMARK-DATA.json` and
`BENCHMARK.md`.

## References

- [RFC 7914 — The scrypt Password-Based Key Derivation Function](https://www.rfc-editor.org/rfc/rfc7914)
- [FIPS 180-4 — Secure Hash Standard (SHA-256)](https://csrc.nist.gov/pubs/fips/180-4/final)
- [RFC 2104 — HMAC](https://www.rfc-editor.org/rfc/rfc2104)
- [RFC 8018 — PKCS #5 / PBKDF2](https://www.rfc-editor.org/rfc/rfc8018)
- [RustCrypto password-hashes `scrypt` 0.12.0](https://github.com/RustCrypto/password-hashes/tree/scrypt-v0.12.0/scrypt) (commit `a795bf6f2dea6b9700fcc78f82a2ceaa19f36da7`)
- [mooncrypt `kdf/scrypt`](https://mooncakes.io/packages/moonbitstack/mooncrypt)

## Performance summary (CI snapshot)

All numbers below come from the GitHub Actions CI snapshot (four backends `native`, `wasm`, `wasm-gc`, `js` across Linux, macOS, and Windows; 36 cases per backend, `432` summaries per module). `SIMD/scalar` = `mean(own-scalar)/mean(own-simd)`; `best/ref` = `best-ours vs fastest comparison`. Ratios above 1 mean ours (or SIMD) is faster. Full 12-environment tables, unrounded statistics, and CV markers are in [`BENCHMARK.md`](BENCHMARK.md); complete JSON is in [`BENCHMARK-DATA.json`](BENCHMARK-DATA.json).

- **Strong vs `mooncrypt`, but only from `own-scalar`:** `best/ref` medians are `3.06x` native, `19.5x` `wasm`, `1.62x` `wasm-gc`, and `2.61x` `js`. On `native`/`wasm` `own-scalar` is the `best-ours` label (`sc/ref` `3.06`/`19.49` vs `simd/ref` `1.62`/`13.16`).
- **Clear SIMD loss (`SIMD/scalar` < 1 on all 12 groups on both vector backends):** V128 BlockMix is `0.38` of scalar speed on native (`2.6x` slower) and `0.52` on `wasm` (`1.9x` slower). **Recommendation from measurement: pass `simd=false` on `native`/`wasm` for scrypt.**
- **Why SIMD BlockMix loses:** canonical-to-`PIVOT_ABCD` pack/unpack on every 64-byte sub-block through scalar scratch buffers plus 3 overlapping `v128_store`/`v128_load` permutations per double round add memory/store-forwarding traffic to a serial ROMix chain, whereas scalar Salsa20/8 keeps 16 words in registers with hardware `rol`/`ror`.

- Snapshot provenance: one GitHub Actions `workflow_dispatch` run [51835439576](https://github.com/justjavac/moonbit-simd/actions/runs/51835439576) (`run_attempt = 1`, `source_commit = f2970cb37d17bfd21c502bb296fb1c834c8c6fe6`, `working_tree_dirty = false`). All three OS records inside this module share that single `run_id`, commit, and attempt and cover all four backends (`native`, `wasm`, `wasm-gc`, `js`) with all 36 cases each (`3 x 4 x 36 = 432` summaries; core runner calibrated batching with `runs = 10` batch samples). Across the 10 new modules each module's snapshot comes from its own single-library dispatch, so `run_id` differs across modules while `source_commit` and toolchain are shared: CI pinned immutable toolchain `1.0.0-rc3+db98f2bb1-nightly` (`moon 0.1.20261223`), Node `v24.24.0` on all three OSes. Runner CPUs: Linux `Intel(R) Xeon(R) 6975P-C`, macOS `Apple M1 (Virtual)` (`arm64`), Windows `AMD EPYC 7763 64-Core Processor`. Median sample CV (`std_dev_pct`) per backend is native `0.97%`, `wasm` `0.74%`, `wasm-gc` `1.95%`, `js` `1.79%`; `84/432` summaries have CV >= 5% (native `22/108`, `wasm` `25/108`, `wasm-gc` `26/108`, `js` `11/108`). Upstream and comparison package versions, licenses, and adapter descriptions are recorded in the header and JSON of this module's report.
