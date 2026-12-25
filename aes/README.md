# justjavac/aes

Pure MoonBit AES-128, AES-192, and AES-256 block cipher and one-shot AES-CTR built
on a software fixsliced (fully bitsliced) implementation ported from RustCrypto
[`aes`](https://github.com/RustCrypto/block-ciphers/tree/aes-v0.9.4/aes) **0.9.4**
(`path_in_vcs = "aes"`, commit `f57bf6f1b94f67350def429296b7e0d47d386507`,
dual-licensed `MIT OR Apache-2.0` with the **MIT** option chosen; full upstream
license in `LICENSE-MIT` and file-level attribution in `NOTICE`).

The S-box is the bitsliced Boyar-Peralta-Calik Boolean circuit (with its four NOT
operations folded into the round-key schedule, as in upstream fixslice). Rounds
use only bitwise `AND`/`OR`/`XOR`/`NOT` and lane-local shifts/rotations: there are
no S-box lookup tables and no secret-dependent branches or table loads inside the
cipher rounds. No hardware AES-NI instructions are required.

## Upstream and ported scope

Ported from `_build` reference tree `aes/src/backends/fixslice/` (see `NOTICE`):

- `word.rs`: bit-plane transposition (`bitslice` / `inv_bitslice` and
  `bitslice_swaps` delta-swap network) and `u16`/`u32`/`u64` `Word` packing rules.
  Key expansion runs in `u16` (`MinWord = u16`), exactly like upstream `soft.rs`.
- `sbox.rs`: Boyar-Peralta-Calik S-box and inverse S-box circuits plus
  `sub_bytes_nots`.
- `mix_columns.rs` and `utils.rs`: non-compact fixsliced `mix_columns_0/1/2/3`,
  `inv_mix_columns_0/1/2/3`, `shift_rows_*`, `xor_columns`, `add_round_constant_bit`,
  and `memshift32`.
- `aes128.rs`, `aes192.rs`, `aes256.rs`: non-compact (`not(compact)`) key schedules
  and fully fixsliced rounds (`Nr = 10`, `12`, `14` for 16-, 24-, and 32-byte keys).
  In this representation ShiftRows is folded into the `mix_columns_*` rotations
  and pre-shifted round keys; AES-128 and AES-256 also apply `shift_rows_2` before
  the final `sub_bytes`, matching upstream `#[cfg(not(aes_backend_soft = "compact"))]`.

In scope:

- Raw independent 16-byte block encryption and decryption (`encrypt_block`,
  `decrypt_block`) and unpadded multi-block batch encryption/decryption
  (`encrypt_blocks`, `decrypt_blocks`).
- One-shot stateless full-width big-endian AES-CTR (`ctr_xor`).
- Deep copy of the schedule (`copy`) and an explicit `simd` selection flag.

Out of scope (by design):

- Hardware AES-NI / VAES / ARM Crypto extensions, AES-GCM/AEAD authentication tags,
  CBC/CFB/OFB streaming contexts, PKCS#7 padding, and XTS tweaks.
- Key erasure/wiping APIs (MoonBit reference arrays are copied; use `copy` for
  independent schedule values and drop references when done).

## Installation and imports

Add the module:

```bash
moon add justjavac/aes
```

Import the package in `moon.pkg`:

```text
import {
  "justjavac/aes",
}
```

Production code has no third-party dependencies and uses only core builtins and
`moonbitlang/core/simd` (experimental package permission is configured inside this
module's own `moon.pkg`, so callers importing `"justjavac/aes"` do not need to add
`moonbitlang/core/simd` to their own `moon.pkg`).

## Public API

| Declaration | Signature | Meaning |
| --- | --- | --- |
| `AesError` | `pub(all) suberror AesError` | `InvalidKeyLength(length~ : Int32)`, `InvalidBlockLength(length~ : Int32)`, or `InvalidIvLength(length~ : Int32)`; derives `Eq`, `Debug`, implements `Show` and `to_string()` |
| `Cipher` | opaque `type Cipher` in `pkg.generated.mbti` | Reference-typed cipher with immutable precomputed round-key schedule |
| `Cipher::new` | `(key : BytesView, simd~ : Bool = true) -> Cipher raise AesError` | Validates `key` length (`16`, `24`, or `32` bytes) and expands the full fixsliced schedule once into owned arrays |
| `Cipher::encrypt_block` | `(self : Cipher, input : BytesView) -> Bytes raise AesError` | Encrypts exactly one 16-byte block into a fresh 16-byte `Bytes` |
| `Cipher::decrypt_block` | `(self : Cipher, input : BytesView) -> Bytes raise AesError` | Decrypts exactly one 16-byte block into a fresh 16-byte `Bytes` |
| `Cipher::encrypt_blocks` | `(self : Cipher, input : BytesView) -> Bytes raise AesError` | Encrypts `input.length() / 16` independent unpadded blocks (`length % 16 == 0`; `0` returns `b""`) into a fresh exact-length `Bytes` |
| `Cipher::decrypt_blocks` | `(self : Cipher, input : BytesView) -> Bytes raise AesError` | Decrypts `input.length() / 16` independent blocks with the same length rules |
| `Cipher::ctr_xor` | `(self : Cipher, iv : BytesView, input : BytesView) -> Bytes raise AesError` | One-shot stateless AES-CTR XOR starting at 16-byte `iv`; any `input` length (`0` included) |
| `Cipher::copy` | `(self : Cipher) -> Cipher` | Deep independent copy of all schedule arrays and `simd` flag |

### KAT examples

- AES-128 FIPS-197 C.1: key `000102030405060708090a0b0c0d0e0f`, plaintext `00112233445566778899aabbccddeeff` -> ciphertext `69c4e0d86a7b0430d8cdb78070b4c55a`.
- AES-192 FIPS-197 C.2: key `000102030405060708090a0b0c0d0e0f1011121314151617`, plaintext `00112233445566778899aabbccddeeff` -> ciphertext `dda97ca4864cdfe06eaf70a0ec0d7191`.
- AES-256 FIPS-197 C.3: key `000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f`, plaintext `00112233445566778899aabbccddeeff` -> ciphertext `8ea2b7ca516745bfeafc49904b496089`.

See `README.mbt.md` for checked `mbt` examples.

## Raw block API and ECB security warning

`encrypt_blocks` and `decrypt_blocks` are **raw block operations**: block `i` is
encrypted or decrypted independently of every other block, with no chaining, no
padding, and no authentication. Consequences:

- `encrypt_blocks(p) == encrypt_blocks(p)` for identical plaintexts under the same
  key, and any two equal 16-byte blocks at any positions always map to the same
  16-byte ciphertext block (ECB determinism). Raw ECB leaks block patterns and is
  generally unsuitable for encrypting structured messages directly.
- `decrypt_blocks(encrypt_blocks(p)) == p` for every `p` whose byte length is a
  multiple of `16`, on every backend and for both `simd` settings.
- `encrypt_blocks` is equivalent to concatenating `encrypt_block` over each
  consecutive 16-byte slice (same for `decrypt_blocks` and `decrypt_block`).
- Inputs are never padded implicitly and non-multiples of `16` raise
  `InvalidBlockLength(length=input.length())` rather than being padded or truncated.

## AES-CTR counter and statelessness rules

`ctr_xor(iv, input)` is a **one-shot, stateless** function of `(self, iv, input)`:

1. `iv` must be exactly `16` bytes (`InvalidIvLength(length=iv.length())` otherwise,
   checked before `input` so an invalid IV fails even when `input` is empty).
2. The first keystream block is `AES_encrypt(iv)`. Before each following 16-byte
   keystream block, the **entire 128-bit counter block is incremented as one
   big-endian integer modulo `2^128`**: byte `15` (least significant) increments
   first, carrying into byte `14` ... byte `0`; `0xFF...FF` wraps to `0x00...00`.
   This matches NIST SP 800-38A's full-width convention and `mooncrypt` `Ctr`
   (`bump` in `cipher/mode`). SP 800-38A also permits protocols that split the
   counter into a fixed nonce prefix and a narrower counter field; this method
   deliberately increments all 128 bits and never wraps early inside a prefix.
3. Output byte `i` is `input[i] XOR keystream[i]` and the returned `Bytes` has
   exactly `input.length()` bytes. A final partial block uses only the first
   `input.length() % 16` bytes of the last keystream block. Empty `input` returns
   `b""`. Encryption and decryption are the same call:
   `c.ctr_xor(iv, c.ctr_xor(iv, p)) == p`.
4. Because `ctr_xor` is stateless, every call restarts at `iv` and never mutates
   `self` (or `iv` or `input`). To continue a stream in a later call, advance `iv`
   yourself by the number of whole counter blocks consumed: continuing from
   `iv + ceil(prev_len / 16)` discards the unused keystream tail of a partial last
   block. Prefix consistency within one stream always holds:
   `ctr_xor(iv, msg[:k]) == ctr_xor(iv, msg)[:k]`.

CTR keystream reuse under the same key destroys confidentiality (XOR of two
ciphertexts equals XOR of the two plaintexts), and CTR is malleable and
unauthenticated. Never reuse an `(key, iv)` pair for different messages, and use
an authenticated mode/protocol layer when integrity is required.

## State, ownership, and aliasing

- MoonBit structs have reference semantics. `Cipher` is declared as non-`pub`
  `struct Cipher` with private fields (`nr`, `simd`, `rk32`, `rk64`), so
  `pkg.generated.mbti` exports opaque `type Cipher`.
- `let b = a` aliases the same `Cipher` reference (`physical_equal(a, b)` is
  `true`). However, **no method ever mutates `self`**: the round-key arrays are
  written only during `Cipher::new` and `copy()` and are read-only thereafter.
  All three encryption methods and `ctr_xor` are therefore pure functions of their
  arguments and `copy()` is observationally identical to `self`.
- `copy()` allocates new `rk32` and `rk64` `FixedArray` arrays and a new struct
  reference (`physical_equal(a, a.copy())` is `false`). Even though schedules are
  immutable, `copy()` honors deep-copy value semantics and never shares arrays.
- `Cipher::new` copies `key` bytes immediately into a private buffer, expands the
  schedule, and **never retains `key`**. Mutating or reusing the caller's key
  buffer after `new` returns has no effect on the cipher. `iv` and `input` are
  borrowed read-only during each call, never mutated, and never retained; returned
  `Bytes` values are freshly allocated and independent of input storage.

## Errors and validation order

All length checks run before reading input/key/IV bytes or allocating output:

- `Cipher::new`: `InvalidKeyLength(length=key.length())` when `key.length()` is not
  `16`, `24`, or `32`.
- `encrypt_block` / `decrypt_block`: `InvalidBlockLength(length=input.length())`
  when `input.length() != 16`.
- `encrypt_blocks` / `decrypt_blocks`: `InvalidBlockLength(length=input.length())`
  when `input.length() % 16 != 0` (`0` is valid).
- `ctr_xor`: `InvalidIvLength(length=iv.length())` when `iv.length() != 16`; checked
  before inspecting `input`, so an invalid IV always raises `InvalidIvLength` even
  if `input` is empty.

In all three variants the `length` field is the rejected **byte length** of the
offending argument (`key.length()`, `input.length()`, or `iv.length()`), not a byte
offset. Suberror equality (`==` and `assert_eq`) compares variant and `length`;
`to_string()` and string interpolation format human-readable diagnostics.

## Backends, `simd` flag, and portability

The same package builds and passes tests on Windows, Linux, and macOS across
`native`, `wasm`, `wasm-gc`, and `js` (Linux/Windows/macOS native with a C compiler,
`wasm` via linear-memory Wasm SIMD128, `wasm-gc`, and `js` via Node.js).

- Scalar kernel (`simd=false` everywhere, and `simd=true` on `wasm-gc`/`js`):
  ports upstream `u32` `Word` (`Blocks = U2`, two blocks per 8 x `u32` plane set)
  using pure `UInt32` (`Number` 32-bit on JS) arithmetic and native 32-bit rotates.
  Key schedule broadcasts expand `u16` words via `double_bits_16_to_32`. Pairs of
  blocks advance together; an odd final block duplicates its words into both
  halves and writes only its own 16-byte result. No `UInt64` `BigInt` arithmetic is
  used in the scalar block loop on `js`.
- Vector kernel (`simd=true` on `native` and linear-memory `wasm`):
  ports upstream `u64` `Word` (`Blocks = U4`, four blocks per `u64` plane) onto
  `V128` `i64x2` so lane `0` holds the `u64` planes for blocks `0..4` and lane `1`
  holds an independent set of `u64` planes for blocks `4..8` (**8 blocks per `V128`
  pass**). Because upstream `u64` `mix_columns` rotations, `shift_rows_2`, and
  `bitslice` delta swaps use only lane-local `u64` shifts and bitwise ops, each
  64-bit lane evolves independently with zero cross-lane mixing:
  - `ror(n)` maps to `i64x2_shr_u(x, n) | i64x2_shl(x, 64 - n)` (all rotation
    amounts are constants in `1..63`).
  - S-box and inverse S-box circuits map purely to `v128_and_`, `v128_or_`, and
    `v128_xor` (no vector `NOT` op is needed in rounds because the deferred S-box
    NOTs are folded into the `u16` round-key schedule during `Cipher::new`).
  - Input packing and output unpacking convert `UInt64` words with pure scalar
    shifts/masks (`interleave_bytes_u64` and `pack4_lo`) and build vectors with
    `i64x2_splat` / `i64x2_replace_lane` (`pair_u64`), extracting lanes with
    `i64x2_extract_lane`. Round keys use `quad_bits_16_to_64` (`broadcast_rk64`)
    splatted per lane. No `i8x16_shuffle` or `i8x16_swizzle` is used anywhere (so
    native SSE2 baseline never hits software byte-shuffle fallbacks), and no
    scratch arrays, tuples, or heap allocations occur per batch or per round.
  - Batch width is exactly `B = 8` blocks (`128` bytes): `encrypt_blocks` and
    `decrypt_blocks` with `simd=true` on `native`/`wasm` run the `V128` kernel for
    every full 8-block group and use the scalar `u32` kernel for trailing `0..7`
    blocks and for single `encrypt_block`/`decrypt_block` calls (and for inputs
    smaller than 8 blocks). `ctr_xor` with `simd=true` runs `V128` keystream
    batches for full `128`-byte chunks, XORing counter words directly with input
    words, and uses one final `V128` pass (reusing one preallocated 128-byte
    buffer) for trailing `1..127` bytes.
- Both `simd=false` and `simd=true` always produce **byte-identical** outputs for
  the same `(key, input)` or `(key, iv, input)` on every backend. On `wasm-gc` and
  `js`, `simd=true` is an explicit documented scalar fallback.

Performance notes (local measurements vary by host and workload):

- Software bitsliced AES does not use AES-NI. It avoids secret-dependent table
  lookups (reducing cache-timing side channels compared with classic T-table
  implementations), but no formal constant-time or side-channel certification is
  claimed for the generated native C / Wasm / JS machine code or its timing.
- Batch throughput comes from parallel block lanes; single-block `encrypt_block`
  uses the scalar kernel on every backend and is intended for mode building blocks
  or KAT checks rather than bulk single-block loops.

## Tests

Run from the repository root with a scope on `./aes` (never unscoped workspace
commands in a shared checkout):

```text
moon check ./aes --target all --deny-warn
moon test ./aes --target all
moon test ./aes --target native --enable-coverage
```

The test suite embeds programmatically extracted known-answer vectors (never
hand-typed): FIPS-197 Appendix B and C.1-C.3, SP 800-38A ECB and CTR F.5.1/F.5.3/F.5.5,
Go-cross-checked zero/`0xFF`/Monte Carlo/wraparound vectors, and 450 vectors from
upstream RustCrypto `aes` NESSIE `tests/data/*.blb` files, cross-checked offline by
an independent FIPS-197 reference model. Additional tests cover `simd=false` vs
`simd=true` parity across block counts `0..100`, offsets `0..15`, counter wrap at
every lane offset, exact error variants and messages, key non-retention, deep
`copy()` semantics, unaligned views ending at buffer end, and whitebox SIMD canary
and scratch-free batch tests.

## Performance summary (CI snapshot)

All ratios below come from CI (`workflow_dispatch` [run 51722245977](https://github.com/justjavac/moonbit-simd/actions/runs/51722245977), `run_attempt=1`, source commit [`1e3deb5`](https://github.com/justjavac/moonbit-simd/commit/1e3deb5cf2f1bd126645176ae8787510bf4b91ae)) covering 3 OSes x 4 backends x 36 cases per backend. Full tables, means, CVs, and unrounded data are in [BENCHMARK.md](BENCHMARK.md) and [BENCHMARK-DATA.json](BENCHMARK-DATA.json). Within this module all three OS records share one `run_id`, attempt, and source commit; the five batch-6 modules were measured in separate per-module runs, so `run_id` differs across them.

Runners: Linux x86-64 (AMD EPYC 9V45), macOS ARM64 (`Apple M1 (Virtual)`), Windows x86-64 (AMD EPYC 9V45). CV >= 5% affects ~1/3 of cases per backend (36/108 native, 35/108 wasm, 36/108 wasm-gc, 33/108 js); multi-x gaps are consistent across OSes.

- **Beats `mooncrypt` everywhere**: `js` **`29.5-35.1x`** faster on every case (our scalar `u32` 2-block bit-planes vs `mooncrypt` CT64 `UInt64` bitslice which becomes BigInt on JS); `wasm` **8.5-8.9x** on bulk ECB and **9.4-10.0x** on CTR; `native` **2.59-3.96x** on 64 KiB-1 MiB ECB/CTR (and 1.42x at 64 B); `wasm-gc` **1.17-1.40x**.
- **SIMD speedup**: `SIMD/scalar` on `native`/`wasm` bulk is **~1.8-2.3x** (8 blocks per `V128` `i64x2` pass vs 2 blocks per scalar `u32` pass; input/output plane packing via shifts/lane extracts and output allocation temper the 4x width ratio).
- **Weak / flat cases and causes**: `ecb128-enc-64` (4 blocks) has `SIMD/scalar` ~1.0 because `< 8` blocks use the scalar tail kernel for both labels (`encrypt_block` single-block is also scalar by policy). `wasm-gc`/`js` `simd=true` is scalar fallback (`SIMD/scalar` ~1.0); on `wasm-gc` our margin over `mooncrypt` narrows to 1.17-1.40x (`ecb256` 1.17-1.21x) because native `i64` CT64 has no BigInt penalty there.

## Benchmarks

Comparison methodology, workload definitions, and measured results against
`mooncrypt` are documented in [BENCHMARK.md](BENCHMARK.md), with full
unrounded CI data in [BENCHMARK-DATA.json](BENCHMARK-DATA.json).

## License

MIT (see `LICENSE`). Upstream `aes` portions are dual-licensed `MIT OR Apache-2.0`;
this module chooses the MIT option (full text in `LICENSE-MIT`). Original upstream
fixslicing work by Alexandre Adomnicai (MIT / relicensed MIT+Apache-2.0 per upstream
`mod.rs`) and the Boyar-Peralta-Calik S-box circuit; see `NOTICE` for details.
