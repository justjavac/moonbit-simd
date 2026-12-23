# justjavac/chacha20

Pure MoonBit [RFC 8439](https://www.rfc-editor.org/rfc/rfc8439) IETF ChaCha20
stream cipher with portable `V128` SIMD kernels, ported from RustCrypto
[`chacha20` 0.10.2](https://github.com/RustCrypto/stream-ciphers/tree/6b236b758a0279f64d777797514813b2cb572c8b/chacha20)
(repository `https://github.com/RustCrypto/stream-ciphers`, `path_in_vcs = "chacha20"`,
revision `6b236b758a0279f64d777797514813b2cb572c8b`).

The implementation uses only MoonBit and standard library SIMD intrinsics
(`moonbitlang/core/simd` plus built-in `V128`) — no C, FFI, assembly, or external
dependencies. It builds, tests, and runs on `native`, `wasm` (linear memory),
`wasm-gc`, and `js`.

## Upstream port scope

Ported upstream pieces (`chacha20` 0.10.2):

- `src/lib.rs`: `CONSTANTS` (`"expand 32-byte k"`: `0x61707865, 0x3320646e,
  0x79622d32, 0x6b206574`), `R20` (10 double rounds = 20 rounds), `quarter_round`
  (rotations 16, 12, 8, 7 with wrapping `u32` additions), and `ChaChaCore::new_internal`
  key/nonce little-endian word layout.
- `src/backends/soft.rs`: `run_rounds` (four column quarter rounds
  `(0,4,8,12)`, `(1,5,9,13)`, `(2,6,10,14)`, `(3,7,11,15)`, four diagonal quarter
  rounds `(0,5,10,15)`, `(1,6,11,12)`, `(2,7,8,13)`, `(3,4,9,14)`, then feed-forward
  addition of the original state words) and `gen_ks_block` (32-bit block counter
  increment and little-endian 64-byte serialization).
- `src/backends/sse2.rs`: 128-bit vector layout (`add_xor_rot`, `rows_to_cols`,
  `cols_to_rows` lane permutations) adapted for linear-memory Wasm's native
  `i8x16.shuffle`, and four-blocks-at-a-time parallel counter layout (`PAR_BLOCKS = 4`
  with lane `b` holding counter `counter + b`) adapted into an in-register
  lane-parallel kernel without inter-round lane permutations.
- `src/chacha.rs` and `src/variants.rs`: `ChaCha20` IETF type (`Key` = 32 bytes,
  `Nonce` = 12 bytes, `Counter` = `u32`), where word 12 is the 32-bit block
  counter and words 13–15 are the three little-endian nonce words.

Intentional scope limits (kept tight and documented):

- Only the **IETF ChaCha20** variant (256-bit / 32-byte key, 96-bit / 12-byte nonce,
  32-bit block counter, 20 rounds) is implemented.
- Legacy DJB 64-bit nonce / 64-bit counter ChaCha20 (`legacy.rs`), ChaCha8/ChaCha12
  reduced-round variants, XChaCha20 / HChaCha20 (`xchacha.rs`), `rng` (`rng.rs`),
  and ChaCha20-Poly1305 AEAD are **not** ported.
- Upstream `cipher` traits (`StreamCipher` mutable seek cursor, `apply_keystream`)
  are replaced by an immutable, stateless `Cipher` with explicit `counter` and
  `nonce` on each call, plus checked `UInt64` counter-overflow rejection (upstream
  `remaining_blocks` caps remaining blocks without raising on byte slices).

## Installation

Add from the registry to a separate project:

```sh
moon add justjavac/chacha20
```

Then import `"justjavac/chacha20"` in the consuming package's `moon.pkg`:

```mbt nocheck
import {
  "justjavac/chacha20",
}
```

No experimental packages need to be enabled in consumers: `moonbitlang/core/simd`
is imported internally by `justjavac/chacha20` and never appears in its public
interface. For RFC 8439 AEAD use, pair encryption with a separate Poly1305
implementation (not included here).

## API

| Declaration | Signature | Behavior |
| --- | --- | --- |
| `ChaChaError` | `pub suberror ChaChaError` | Typed error raised on invalid key/nonce length or counter overflow; derives `Eq` and `Debug` |
| `ChaChaError::InvalidKeyLength` | variant | Key view length is not 32 bytes |
| `ChaChaError::InvalidNonceLength` | variant | Nonce view length is not 12 bytes |
| `ChaChaError::CounterOverflow` | variant | Requested byte range would require block counter > `0xFFFFFFFF` |
| `Cipher::new` | `pub fn Cipher::new(key : BytesView) -> Cipher raise ChaChaError` | Validates 32-byte key and stores eight immutable little-endian key words |
| `Cipher::block` | `pub fn Cipher::block(self : Cipher, counter : UInt32, nonce~ : BytesView, simd~ : Bool = true) -> Bytes raise ChaChaError` | Returns one 64-byte keystream block as fresh `Bytes` |
| `Cipher::xor` | `pub fn Cipher::xor(self : Cipher, data : BytesView, nonce~ : BytesView, counter~ : UInt32 = 0U, simd~ : Bool = true) -> Bytes raise ChaChaError` | Returns `data` XOR keystream starting at block `counter` as fresh `Bytes` |
| `xor` | `pub fn xor(data : BytesView, key~ : BytesView, nonce~ : BytesView, counter~ : UInt32 = 0U, simd~ : Bool = true) -> Bytes raise ChaChaError` | One-shot equivalent of `Cipher::new(key).xor(data, nonce=nonce, counter=counter, simd=simd)` |

In `catch` patterns, match variants as `@chacha20.InvalidKeyLength`,
`@chacha20.InvalidNonceLength`, and `@chacha20.CounterOverflow` (or compare a
caught error with `==` because `ChaChaError` implements `Eq`).

## Usage

```mbt nocheck
let key = b"01234567890123456789012345678901" // 32-byte key
let nonce = b"\x00\x00\x00\x00\x00\x00\x00\x4a\x00\x00\x00\x00" // 12-byte nonce

// Reuse one pre-keyed Cipher across messages (nonce must be fresh per message).
let cipher = try! @chacha20.Cipher::new(key)
let plaintext = b"Ladies and Gentlemen of the class of '99"
let ciphertext = try! cipher.xor(plaintext, nonce=nonce, counter=1U)
let decrypted = try! cipher.xor(ciphertext, nonce=nonce, counter=1U)
assert_eq(decrypted, plaintext)

// Single 64-byte keystream block (RFC 8439 section 2.3.2 block).
let key2 = Bytes::makei(32, i => i.to_byte())
let nonce2 = b"\x00\x00\x00\x09\x00\x00\x00\x4a\x00\x00\x00\x00"
let c2 = try! @chacha20.Cipher::new(key2)
let block = try! c2.block(1U, nonce=nonce2)
assert_eq(block[:4], b"\x10\xf1\xe7\xe4")

// One-shot encryption without keeping a Cipher value.
let ct = try! @chacha20.xor(plaintext, key=key, nonce=nonce, counter=1U)
assert_eq(try! @chacha20.xor(ct, key=key, nonce=nonce, counter=1U), plaintext)

// Unaligned subviews are accepted and never modified.
let buf = Bytes::make(64, b'\x00')
let view = buf[3:35]
let c3 = try! @chacha20.Cipher::new(view) // view.length() == 32
ignore(c3)
```

### Symmetry and `counter` units

`xor` XORs `data` with keystream blocks `counter`, `counter + 1`, …, so encryption
and decryption are the same operation: for fixed `key`, `nonce`, and `counter`,
`xor(xor(p)) == p`. `counter` is a **block index in 64-byte units**, not a byte
offset: a call always begins at the start of block `counter`. To begin mid-block,
pass an earlier block counter and slice the returned `Bytes` (`result[offset:]`).
Block `counter == 0` is used by raw keystream / Poly1305 key derivation, and block
`counter == 1` is commonly used for payload encryption (for example RFC 8439
section 2.4.2 and AEAD payloads).

## State, ownership, and aliasing semantics

`Cipher` has MoonBit reference semantics, but all eight of its `UInt32` key-word
fields are private and immutable and are never mutated after `Cipher::new`.

- **Key copying**: `Cipher::new` copies the eight 32-bit key words into the
  `Cipher`; it does not retain `key` or its backing buffer. Mutating or reusing the
  key buffer after construction cannot change an existing `Cipher`.
- **Aliasing and `copy()`**: assigning or passing a `Cipher` shares the same
  immutable key words. Because there is no mutable cursor or block position,
  independent copies via `copy()` are unnecessary.
- **Statelessness and concurrency**: `xor` and `block` never modify `self`. They do
  not advance a stored counter — every call explicitly takes `nonce` and `counter`
  (`counter` defaults to `0U` for `xor`). Reusing one `Cipher` across many calls or
  sharing it concurrently across threads/async tasks is safe and deterministic.
- **Outputs and inputs**: `xor` and `block` allocate and return a fresh `Bytes`
  value that never aliases the input buffer. `data`, `nonce`, and `key` views are
  read-only and may be unaligned subviews (`start_offset()` and offset within the
  view are handled on every load). Guard bytes outside any view are never read or
  written by bounded loads.

## Error, validation, and counter-overflow semantics

`counter` is `UInt32`. A non-empty `xor` of `length` bytes touches `ceil(length / 64)`
blocks (`0` blocks when `length == 0`). Validation uses `UInt64` arithmetic so large
`Int32` byte lengths never overflow 32-bit sums:

- Valid iff `length == 0` or `counter.to_uint64() + ceil(length / 64) <= 0x100000000UL`
  (equivalently `counter + ceil(length / 64) - 1 <= 0xFFFFFFFF`).
- Examples: `counter = 0xFFFFFFFFU` allows at most 64 bytes (`0` blocks or 1 block);
  65 bytes raises `CounterOverflow`. `counter = 0xFFFFFFFEU` allows at most 128
  bytes; 129 bytes raises `CounterOverflow`. A single `block(0xFFFFFFFFU, ...)`
  is always valid. Empty `xor` with `counter = 0xFFFFFFFFU` returns empty `Bytes`.
- Validation order and atomicity with respect to outputs:
  - `Cipher::new(key)`: checks `key.length() == 32`; raises `InvalidKeyLength`.
  - `Cipher::block(counter, nonce~)`: checks `nonce.length() == 12` before
    allocating the result; raises `InvalidNonceLength`. Does not raise
    `CounterOverflow` for any `UInt32` counter.
  - `Cipher::xor(data, nonce~, counter~)`: checks `nonce.length() == 12` first
    (even when `data` is empty), then checks `counter` range, and only then
    allocates the output buffer. Raises `InvalidNonceLength` or `CounterOverflow`.
  - One-shot `xor(data, key~, nonce~, ...)`: runs `Cipher::new(key)` first
    (`InvalidKeyLength` wins if both key and nonce are invalid), then `Cipher::xor`
    checks (`InvalidNonceLength`, then `CounterOverflow`).

Because every failure is raised before allocating or writing any result buffer,
callers never observe partial ciphertext, partial keystream, or partially
modified input. Input and nonce buffers are never mutated on any path.

## Nonce and security considerations (plain factual rules)

- **Never reuse a `(key, nonce)` pair for different plaintexts.** ChaCha20 XORs
  plaintext with a keystream determined by `(key, nonce, counter)`. Encrypting two
  different plaintexts with the same `(key, nonce, counter)` XORs them with the
  same keystream, so XORing the two ciphertexts reveals the XOR of the two
  plaintexts (`C1 ^ C2 = P1 ^ P2`), which leaks substantial plaintext information.
- **Distinguish callers/senders when sharing a key.** The 96-bit nonce space is
  small enough that random nonces can collide after many messages; protocol
  guidance (RFC 8439 section 2.3) is to assign unique nonces per key (for example
  partition the nonce field or use a per-sender prefix plus counter).
- **Per-`(key, nonce)` stream limit is `2^32` blocks (256 GiB).** At most
  `2^32 * 64 = 274,877,906,944` bytes can be generated for one `(key, nonce)` pair
  (blocks `0 ..= 0xFFFFFFFF`). This library rejects `xor` requests that would cross
  block `0xFFFFFFFF` instead of wrapping to block 0 (wrapping would repeat the
  keystream under the same `(key, nonce)`).
- **Raw ChaCha20 is unauthenticated.** `xor` provides confidentiality only.
  Anyone able to modify ciphertext can flip corresponding plaintext bits after
  decryption (malleability). Use an AEAD construction such as ChaCha20-Poly1305
  when integrity/authenticity is required.

## Backend portability and SIMD dispatch

All arithmetic wraps modulo `2^32` (`i32x4.add` lanes and `UInt32` `+` wrap
identically on all four backends). Byte serialization is explicitly little-endian.
Every load is bounded by the view (`at + 64 <= length` for full blocks, checked
`offset + 16 <= length` for vector loads, `rel + 4 <= length` for 32-bit loads);
partial tails use bounded byte stores into freshly owned output.

| Backend | `simd = false` | `simd = true` for `xor` | `simd = true` for `block` |
| --- | --- | --- | --- |
| `native` | Scalar 32-bit word kernel | Inputs `>= 256` bytes (4 full blocks): four-block lane-parallel `V128` `i32x4` batches (`simd_xor_4_extract`) with counter lanes `ctr+0..3` and no in-round lane shuffles, lane-extract XOR with 32-bit input words, scalar word/byte tail `< 256` bytes. Inputs `< 256` bytes use scalar kernel. | Scalar 32-bit word kernel (measured faster than lane-broadcast single block on native MSVC SSE2) |
| `wasm` (linear memory) | Scalar 32-bit word kernel | Inputs `>= 256` bytes: four-block lane-parallel `V128` `i32x4` batches (`simd_xor_4_vecstore`) with `i8x16.shuffle` 4×4 transpose, vector XOR with `v128.load` input chunks, `v128.store` output, scalar tail `< 256` bytes. Inputs `< 256` bytes use scalar kernel. | Row-layout `V128` kernel (`simd_block_row_wasm`) ported from `sse2.rs` row state with Wasm `i8x16.shuffle` `rows_to_cols`/`cols_to_rows` and `v128.store` |
| `wasm-gc` | Scalar 32-bit word kernel | Scalar 32-bit word kernel (scalar fallback) | Scalar 32-bit word kernel |
| `js` | Scalar 32-bit word kernel | Scalar 32-bit word kernel (scalar fallback) | Scalar 32-bit word kernel |

Why native and Wasm kernels differ (measured and inspected in native disassembly):

- On native MSVC with baseline SSE2 (no SSSE3 enabled by `moonc`), `moonbit_simd.h`
  maps `i8x16_shuffle` and `i8x16_swizzle` to scalar per-byte fallback code (native
  `i8x16_shuffle` allocates/calls per byte), and maps `i32x4_shl`/`i32x4_shr_u` to
  variable-count `_mm_sll_epi32`/`_mm_srl_epi32` (`pslld`/`psrld` with an XMM count
  register). A row-shuffle kernel therefore pays heavy per-shuffle costs on native,
  while a lane-parallel four-block kernel needs **zero** lane permutations during
  all 80 quarter rounds and wins from 256 bytes upward. A single block in
  lane-parallel layout computes four copies of one block and measured slower than
  our scalar word block kernel on native, so native `block(simd=true)` uses the
  scalar kernel below the four-block threshold.
- On linear-memory Wasm, `i32x4.shl`/`shr_u` compile to native Wasm vector shifts
  and `i8x16.shuffle` compiles to a single Wasm instruction, so the row-shuffle
  single-block kernel is fast for `block`, and `i8x16.shuffle` transpose +
  `v128.xor` + `v128.store` is fast for four-block `xor` batches.

### Benchmark summary

Local and CI comparisons against `mooncrypt` and between `own-scalar` and
`own-simd` are documented in [BENCHMARK.md](BENCHMARK.md) (filled from CI
snapshots). Qualitatively, `simd=true` is designed to beat scalar on bulk
four-block-aligned streams on `native` and `wasm`, while matching scalar on short
inputs (`< 256` bytes), single blocks on `native`, and scalar-only `wasm-gc`/`js`.

## Verification and tests

Tests never read files at test time; all official hex vectors are embedded in
`vectors_test.mbt` and `kernel_wbtest.mbt` and were cross-checked against an
independent Python ChaCha20 oracle before embedding.

Embedded official and upstream vectors:

- RFC 8439 section 2.1.1 (quarter round), section 2.2.1 (`QUARTERROUND(2,7,8,13)`
  on 16-word state), section 2.3.2 block (`10f1e7e4…`), section 2.4.2 encryption
  (`6e2e359a…`, plaintext "Ladies and Gentlemen…"), Appendix A.1 all five block
  test vectors, Appendix A.2 all three encryption test vectors (initial counters
  0, 1, 42), and Appendix A.4 ChaCha20-derived one-time key blocks.
- Upstream `tests/kats.rs` `chacha20test` key, IV, plaintext, keystream, and
  ciphertext hex strings, and all three `(key, nonce, plaintext, ciphertext)`
  vectors decoded from upstream `tests/data/chacha20.blb` (VLQ/blobby format,
  initial counter 0 verified against reference).

Additional tests cover error variants and exact counter boundaries, empty inputs,
all tail lengths around block/vector boundaries, unaligned `BytesView` offsets
`0, 1, 3, 7, 15` with non-zero guard bytes outside views, key and nonce subviews of
larger buffers, `Cipher` immutability/reuse across interleaved nonces/counters,
round-trip symmetry, block/xor keystream concatenation identity, thousands of
randomized scalar-vs-SIMD parity cases, and direct white-box tests of scalar and
`V128` kernels. On native, line coverage of the compiled production package is
100% (white-box coverage run via `moon test --target native --enable-coverage`).

Run from the repository root:

```sh
moon check ./chacha20 --target all --deny-warn
moon test ./chacha20 --target all
moon test ./chacha20 --target native --enable-coverage
```

## Performance summary (CI snapshot)

Measured across three OSes and four backends on CI (33 cases per backend, 396 measurements,
attempt 1 on source commit `e5dcc96`). Full tables, run URLs, and statistics are in
[BENCHMARK.md](BENCHMARK.md) and `BENCHMARK-DATA.json`.

**Strengths:**
- Bulk `xor` at >= 256 bytes uses four-block lane-parallel `i32x4` batches on native (zero
  in-round lane shuffles, avoiding native SSE2 scalarized byte shuffles) and row `V128` on
  `wasm`. CI `SIMD/scalar` medians on 256 B / 4 KiB streams are **~1.6–1.7x on native** and
  **~1.9x on `wasm`**, and `best-ours` medians are **~6x native / ~16x `wasm` over `mooncrypt`**
  on 256 B streams (~7x / ~19x at 4 KiB, ~5x cross-backend median at 1 MiB). `mooncrypt`
  assembles words byte-by-byte and copies its output buffer, which our direct 32-bit word
  XOR avoids.

**Weak cases and why:**
- **Single-block and short streams on native (`block`, `xor` < 256 B):** `SIMD/scalar` is
  **~1.0x** by measured dispatch policy — native single-block SIMD (variable-count `i32x4`
  shifts and scalarized lane shuffles) measured slower than scalar 32-bit words, so native
  `block` and short `xor` intentionally run the scalar kernel. Even on the scalar block
  path, ours beats `mooncrypt` by ~3.8x median on `block`. `wasm` runs row `V128` for `block`
  (`SIMD/scalar` ~1.06x median).
- **Tiny 64-byte `xor` on `js`:** `js` (and `wasm-gc`) routes `simd=true` through
  `dispatch_fallback.mbt` `xor_simd`, which wraps `scalar_xor` in an extra function call.
  On 64-byte calls on `js`, this non-inlined wrapper hop makes `own-simd` measure **~0.58x**
  of `own-scalar` latency (~1.7x slower) while producing identical bytes (`wasm-gc` is ~0.99x
  because the extra hop is cheaper there).
- **1 MiB streams:** fresh output allocation and memory traffic temper `SIMD/scalar` ratios
  relative to L2-resident sizes. `wasm-gc`/`js` use scalar fallback throughout.

## License

MIT (`license = "MIT"` in `moon.mod`, full text in [LICENSE](LICENSE)). Chosen from
upstream's dual `MIT OR Apache-2.0` license. `LICENSE` preserves both
`Copyright (c) 2026 justjavac` and upstream
`Copyright (c) 2019-2026 The RustCrypto Project Developers`, and records the
upstream crate version (`chacha20` 0.10.2), repository, revision
`6b236b758a0279f64d777797514813b2cb572c8b`, and adapted source files. Test vectors
also include RFC 8439 specification vectors.
