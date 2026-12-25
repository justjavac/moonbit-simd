# justjavac/chachapoly

RFC 8439 Section 2.8 `AEAD_CHACHA20_POLY1305` authenticated encryption with
additional data (AEAD) in pure MoonBit. This is the IETF ChaCha20-Poly1305
construction: 256-bit (32-byte) key, 96-bit (12-byte) nonce, and a 128-bit
(16-byte) Poly1305 authentication tag appended to the ciphertext. `seal` returns
`ciphertext || tag`; `open` verifies the tag before decrypting and returns fresh
exact-length plaintext `Bytes`.

Payload ChaCha20 keystream uses four-block lane-parallel `V128` `i32x4` kernels on
`native` (SSE2 baseline, no byte shuffles) and linear-memory `wasm` (Wasm SIMD128
`i8x16.shuffle` transposes) when `simd=true`, and scalar `UInt32` rounds otherwise
or for `< 256`-byte payload spans. Poly1305 authentication uses scalar 5x26-bit
`UInt64` limb arithmetic modulo `2^130 - 5` on every backend, streamed directly
over `aad` and ciphertext views without concatenating a MAC input buffer.

## Algorithm and specification contract

Strictly RFC 8439 Section 2.8 (`AEAD_CHACHA20_POLY1305`), not the legacy 8-byte
nonce 64-bit counter draft variant, not XChaCha20-Poly1305, and not ChaCha8/12
reduced-round variants:

1. Initial ChaCha20 state (16 little-endian `UInt32` words): constants
   `"expand 32-byte k"` (`0x61707865, 0x3320646e, 0x79622d32, 0x6b206574`), eight
   key words from `key` (`UInt32` little-endian), 32-bit block counter at word 12,
   three nonce words from `nonce` at words 13..15. 20 rounds = 10 double rounds of
   column then diagonal quarter rounds with left rotations 16, 12, 8, 7, plus
   modular `2^32` feed-forward addition, serialized little-endian into 64 bytes.
2. One-time Poly1305 key: first 32 bytes of ChaCha20 block **0**
   (`block0[0:32]`): `block0[0:16]` is `r` (clamped with
   `0x0ffffffc_0ffffffc_0ffffffc_0fffffff`) and `block0[16:32]` is additive pad `s`.
   Bytes `block0[32:64]` are discarded. Every `seal`/`open` derives this key fresh
   for its `nonce` in local state.
3. Payload encryption: XOR plaintext with ChaCha20 keystream blocks starting at
   block counter **1** (`counter = 1, 2, ...`, `UInt32` word 12). For any MoonBit
   `Int32` view length `< 2^31` at most `2^25` blocks are needed, so the payload
   counter never wraps `UInt32`.
4. MAC input (RFC 8439 Section 2.8): `aad || pad16(aad) || ct || pad16(ct) ||
   le64(aad.length()) || le64(ct.length())`, where `pad16(n)` is
   `(16 - n % 16) % 16` zero bytes (so an empty `aad` or empty `ct` contributes 0
   pad bytes; a 12-byte `aad` gets 4 zero pad bytes; a 13-byte `aad` gets 3).
   `pad16` pads each section to a multiple of 16 bytes independently — it is not
   Poly1305's `0x01`-terminated partial-block encoding.
5. Poly1305 evaluation: over `p = 2^130 - 5`, each full 16-byte block `m` computes
   `h = (h + int_le(m) + 2^128) * r mod p`, and `(h_reduced + s) mod 2^128` is
   written as 16 little-endian bytes. Because the MAC input here is always a
   multiple of 16 bytes long, every block is a full block (`hibit = 2^128`) and no
   `0x01`-terminated partial block occurs in the AEAD tag path (general partial
   blocks are still implemented and tested in `PolyMac`).
6. `seal` returns `ciphertext || tag` of exactly `plain.length() + 16` bytes
   (RFC 8439 Section 2.8 appends the tag after ciphertext, matching upstream
   `chacha20poly1305` `Aead::encrypt` and `mooncrypt` `ChaChaPoly::seal`). `open`
   expects `cipher` = `ciphertext || tag` with the last 16 bytes as tag and returns
   `plain` of exactly `cipher.length() - 16` bytes.

## Upstream variant, revision, and license

- AEAD framing and per-nonce cipher lifecycle adapted from RustCrypto
  `chacha20poly1305` **0.10.1** (tag `chacha20poly1305-v0.10.1`, commit
  `c5c199953aba561261bed1c55f62b9c19d0f49cf`,
  [RustCrypto/AEADs](https://github.com/RustCrypto/AEADs) `chacha20poly1305/src/lib.rs`
  and `chacha20poly1305/src/cipher.rs`), MIT license (`Copyright (c) 2019 The
  RustCrypto Project Developers`, verbatim text in `LICENSE-MIT`).
- ChaCha20 round structure and 4-block lane-parallel `u32x4` layout adapted from
  RustCrypto `chacha20` **0.10.2** (`src/backends/soft.rs`, `src/backends/sse2.rs`,
  revision `6b236b758a0279f64d777797514813b2cb572c8b`,
  [RustCrypto/stream-ciphers](https://github.com/RustCrypto/stream-ciphers)),
  MIT chosen from `MIT OR Apache-2.0` (`Copyright (c) 2019-2026 The RustCrypto
  Project Developers`).
- Poly1305 5x26-bit `UInt64` limb arithmetic adapted from RustCrypto `poly1305`
  **0.9.1** `src/backend/soft/soft32.rs` (revision `eeae3f3ca8ec0000ff1d8c463357d6f1ed134f85`,
  [RustCrypto/universal-hashes](https://github.com/RustCrypto/universal-hashes);
  lineage noted there from `rust-crypto` and Andrew Moon's `poly1305-donna`), MIT
  chosen from `MIT OR Apache-2.0` (`Copyright (c) 2015-2026 The RustCrypto Project
  Developers`).

Exact adapted files, functions, differences, and verbatim MIT license texts with
every upstream copyright notice are recorded in [`NOTICE`](NOTICE). This module
is self-contained inside `chachapoly/` and has **no** `justjavac/*` imports (it
does not depend on `justjavac/chacha20` or `justjavac/poly1305`). Project license
is MIT (`moon.mod` `license = "MIT"`, `LICENSE`).

## Security notes and nonce hygiene

- **Never encrypt two different messages with the same `(key, nonce)` pair.**
  ChaCha20-Poly1305 is nonce-misuse sensitive: reusing `(key, nonce)` repeats the
  payload keystream (exposing XOR of plaintexts) and reuses the same Poly1305
  one-time key `r` (enabling algebraic forgery attacks). `ChaChaPoly` instances
  are stateless across calls and do not track used nonces — generating and
  tracking unique nonces is the caller's responsibility (e.g. a counter nonce
  with never-reused counter per key, or a fresh random 12-byte nonce from a CSPRNG
  with collision probability accounted for).
- **`open` authenticates before releasing plaintext.** On tag mismatch `open`
  raises `AuthenticationFailed` and returns nothing — no partial plaintext is
  allocated, decrypted, or exposed. Failed `open` calls leave `self` unchanged.
- **Tag comparison** folds all 16 bytes without early exit (`diff = diff | (got ^ want)`
  in `UInt32` over `0..<16`, single branch on `diff != 0` after the loop). Source
  has no data-dependent branch on tag position; as with any managed-runtime code,
  JIT/backend instruction scheduling is outside this library's control.
- **Key memory lifetime:** `ChaChaPoly` stores eight `UInt32` key words in a
  GC-managed MoonBit struct. Like sibling pure-MoonBit ciphers without a zeroize
  allocator hook, dropped instances are reclaimed by GC and key words are not
  explicitly wiped from heap memory on drop (upstream RustCrypto's optional
  `zeroize` feature is not emulated).
- **Benchmark fixtures:** benchmark cases reuse fixed key and nonce outside timing
  purely for deterministic measurement and pre-verified equality; doing that in a
  real protocol would be nonce misuse.

## Installation and imports

Add the module to a consuming module's `moon.mod` (registry version `0.1.0` once
published, or workspace path `"../chachapoly"`), and import `"justjavac/chachapoly"`
in the relevant `moon.pkg`:

```text
import {
  "justjavac/chachapoly",
}
```

Consumers do **not** need to enable experimental packages: `moonbitlang/core/simd`
is imported only internally and declared with
`"allow-experimental-packages": [ "moonbitlang/core/simd" ]` in this package's
`moon.pkg`, and `V128` never appears in `pkg.generated.mbti`.

## Public API

Exact signatures (defaults as in source; `Int32` is `Int`):

```text
pub(all) suberror ChaChaPolyError {
  InvalidKeyLength(length~ : Int32)
  InvalidNonceLength(length~ : Int32)
  InvalidCiphertextLength(length~ : Int32)
  AuthenticationFailed
} // derives Eq, Debug; implements Show and pub fn ChaChaPolyError::to_string(Self) -> String

type ChaChaPoly  // opaque in pkg.generated.mbti

pub fn ChaChaPoly::new(key : BytesView, simd~ : Bool = true) -> ChaChaPoly raise ChaChaPolyError
pub fn ChaChaPoly::seal(self : ChaChaPoly, nonce : BytesView, plain : BytesView, aad~ : BytesView = b"") -> Bytes raise ChaChaPolyError
pub fn ChaChaPoly::open(self : ChaChaPoly, nonce : BytesView, cipher : BytesView, aad~ : BytesView = b"") -> Bytes raise ChaChaPolyError
```

Argument label note: in `seal` and `open`, `nonce` and `plain` (or `cipher`) are
**positional** arguments, while `aad` is a **labeled** optional argument
(`aad=...`, default `b""`). Only `simd` in `new` (`simd~`) is labeled. By contrast,
`mooncrypt` `ChaChaPoly::seal`/`open` label `nonce~`, `plain~`/`cipher~`, and `aad~`.

| Declaration | Behavior summary |
| --- | --- |
| `ChaChaPoly::new(key, simd~ = true)` | Requires `key.length() == 32` (checked before reading any key byte or allocating state). Copies the eight little-endian `UInt32` key words into private immutable fields; never retains `key` or its backing `Bytes`. `key` may be an unaligned subview. Raises `InvalidKeyLength(length=key.length())` on any other length (including 16 or 24). |
| `ChaChaPoly::seal(self, nonce, plain, aad~ = b"")` | Requires `nonce.length() == 12` (checked first, before reading `plain` or `aad` or allocating `out`; raises `InvalidNonceLength(length=nonce.length())`). Derives Poly1305 one-time key from block 0, encrypts `plain` with counter 1 into a fresh exact `plain.length() + 16` `FixedArray`, writes tag at `plain.length()`, and returns it as fresh `Bytes` = `ciphertext || tag`. Never aliases or mutates `plain`, `nonce`, `aad`, or `self`. Empty `plain` returns just the 16-byte tag; empty `aad` (default) is allowed. |
| `ChaChaPoly::open(self, nonce, cipher, aad~ = b"")` | Checks in strict order: (1) `nonce.length() != 12` -> `InvalidNonceLength(length=nonce.length())`; (2) `cipher.length() < 16` -> `InvalidCiphertextLength(length=cipher.length())`; (3) computes expected tag over `aad` and `cipher[0:cipher.length()-16]` and compares all 16 bytes via constant-time fold -> raises `AuthenticationFailed` before allocating plaintext or decrypting on mismatch; (4) decrypts and returns fresh exact `cipher.length() - 16` `Bytes`. `cipher` and `nonce`/`aad` may be unaligned views; `aad` must equal the `seal` AAD. |
| `ChaChaPolyError` | `Eq` (`==`/`!=` compares variant and `length~` field), `Debug` (`#derive`), `Show` (`output` and `to_string()`), `pub extend ... with Show::{to_string}` so `err.to_string()` works directly. |

### Error variants and exact `to_string()` text

| Variant | Raised by | Exact `to_string()` |
| --- | --- | --- |
| `InvalidKeyLength(length~ : Int32)` | `ChaChaPoly::new` when `key.length() != 32` | `chachapoly: invalid key length {l}; expected 32 bytes` |
| `InvalidNonceLength(length~ : Int32)` | `seal`, `open` when `nonce.length() != 12` | `chachapoly: invalid nonce length {l}; expected 12 bytes` |
| `InvalidCiphertextLength(length~ : Int32)` | `open` when `cipher.length() < 16` (and nonce length is 12) | `chachapoly: invalid ciphertext length {l}; expected at least 16 bytes` |
| `AuthenticationFailed` | `open` when computed tag differs from last 16 bytes of `cipher` | `chachapoly: authentication failed` |

`{l}` above denotes interpolation of the rejected `Int32` byte length (for example
`InvalidKeyLength(length=16).to_string()` is `"chachapoly: invalid key length 16; expected 32 bytes"`).
If both `nonce` and `cipher` are invalid in `open`, `InvalidNonceLength` wins.
`AuthenticationFailed` is uniform across tag, ciphertext, and AAD mismatches and
carries no fields (does not leak which byte differed).

### Examples

Basic `seal`/`open` with known expected wire bytes (independently computed offline):

```moonbit
let key = b"01234567890123456789012345678901"
let nonce = b"0123456789ab"
let plain = b"pure MoonBit ChaCha20-Poly1305"
let c = try! @chachapoly.ChaChaPoly::new(key)
let wire = try! c.seal(nonce, plain, aad=b"hdr")
// wire.length() == plain.length() + 16 (wire is 46 bytes for this 30-byte plain):
// 78dae5fbc59dcab85edcbca8cac947832a1f187d35a0a73940552cd852bf96a52602cd1960697a94f6b37614eaa8
assert_eq(wire[plain.length():].to_owned(), b"\x96\xa5\x26\x02\xcd\x19\x60\x69\x7a\x94\xf6\xb3\x76\x14\xea\xa8")
let back = try! c.open(nonce, wire, aad=b"hdr")
assert_eq(back, plain)
```

Official RFC 8439 Section 2.8.2 vector with unaligned views and error handling:

```moonbit
fn unhex_demo(s : String) -> Bytes {
  let out = FixedArray::make(s.length() / 2, b'\x00')
  for i in 0..<(s.length() / 2) {
    let c0 = s[i * 2].to_int()
    let c1 = s[i * 2 + 1].to_int()
    let h0 = if c0 >= 97 { c0 - 87 } else { c0 - 48 }
    let h1 = if c1 >= 97 { c1 - 87 } else { c1 - 48 }
    out[i] = ((h0 << 4) | h1).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

let key = unhex_demo("808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9f")
let nonce = unhex_demo("070000004041424344454647")
let aad = unhex_demo("50515253c0c1c2c3c4c5c6c7") // 12 bytes
let plain = unhex_demo("4c616469657320616e642047656e746c656d656e206f662074686520636c617373206f66202739393a204966204920636f756c64206f6666657220796f75206f6e6c79206f6e652074697020666f7220746865206675747572652c2073756e73637265656e20776f756c642062652069742e")
let expected = unhex_demo("d31a8d34648e60db7b86afbc53ef7ec2a4aded51296e08fea9e2b5a736ee62d63dbea45e8ca9671282fafb69da92728b1a71de0a9e060b2905d6a5b67ecd3b3692ddbd7f2d778b8c9803aee328091b58fab324e4fad675945585808b4831d7bc3ff4def08e4b7a9de576d26586cec64b61161ae10b594f09e26a7e902ecbd0600691")
let c = try! @chachapoly.ChaChaPoly::new(key)
assert_eq(try! c.seal(nonce, plain, aad=aad), expected)
assert_eq(try! c.open(nonce, expected, aad=aad), plain)
```

`README.mbt.md` contains checked `mbt check` examples run by `moon test` in CI.

## State, ownership, and aliasing semantics

- `ChaChaPoly` is a reference-typed struct (`struct ChaChaPoly { ... }` in source,
  `type ChaChaPoly` opaque in `pkg.generated.mbti`) whose fields `k0..k7` and `simd`
  are private and **never mutated after construction**.
- `let b = a` aliases the same `ChaChaPoly` reference. Because `seal` and `open`
  never mutate `self` (each call builds its own local `PolyMac` state and uses only
  local arrays for key blocks and outputs), sharing an instance or alias across
  calls — including concurrent read-only calls — does not cause cross-call state
  leakage. No `copy()` method is needed; instances are immutable values.
- Key ownership: `ChaChaPoly::new` reads `key[0..32]` as eight `UInt32` words into
  scalar fields immediately and never stores `key`, `key.data()`, or any reference
  to caller buffers. Mutating the caller's key backing array after `new` has no
  effect on tags or plaintexts produced by the instance.
- Returned `Bytes` ownership: every `seal` allocates a new `FixedArray` of length
  `plain.length() + 16` and every successful `open` allocates a new `FixedArray`
  of length `cipher.length() - 16`, returned directly via zero-copy
  `unsafe_reinterpret_as_bytes()`. Returned `Bytes` never alias `plain`, `cipher`,
  `aad`, `nonce`, or each other (two calls produce separate allocations). Inputs
  are borrowed read-only and never mutated; sentinel bytes outside an unaligned
  input view are never read for keystream XOR or MAC.
- There is no streaming cursor state: `ChaChaPoly` has no `write`, `digest`, or
  `reset` method and no `copy()` cursor API, so independent `seal`/`open` calls on
  the same instance never interfere and non-consuming snapshot semantics are not
  applicable. Poly1305 one-time keys are derived per `nonce` internally and never
  exposed or reused across calls with distinct nonces.

## Backend and `simd` dispatch matrix

`simd` is chosen once per `ChaChaPoly` instance (`simd~ : Bool = true` in
`ChaChaPoly::new`) and applies to payload ChaCha20 keystream in `seal` and `open`.
All settings on all backends return byte-identical ciphertext, tags, and
plaintext.

| Stage / backend | `simd=false` | `simd=true` | Notes |
| --- | --- | --- | --- |
| Key setup (`new`) | Copy 8 `UInt32` words; store `simd=false` | Copy 8 `UInt32` words; store `simd=true` | No key schedule table; 8 scalar words copied on all backends |
| One-time key block 0 (OTK `r`, `s`) | Scalar `UInt32` ChaCha20 block 0 | Scalar `UInt32` ChaCha20 block 0 | Single 64-byte block, computed scalarly on all backends once per call; first 32 bytes used |
| Payload ChaCha20 on `native` | Scalar `UInt32` kernel for all `plain` bytes | 4-block lane-parallel `V128` `i32x4` kernel for each full 256-byte group; scalar `UInt32` kernel for remaining `< 256` bytes | `plain.length() < 256` runs entirely on scalar ChaCha20 even when `simd=true` (so `seal-64` and `open-64` use scalar ChaCha20) |
| Payload ChaCha20 on `wasm` (linear-memory Wasm) | Scalar `UInt32` kernel for all `plain` bytes | 4-block lane-parallel `V128` `i32x4` kernel for each full 256-byte group; scalar `UInt32` kernel for remaining `< 256` bytes | Vector path uses Wasm `i8x16.shuffle` transpose and `v128.load`/`v128.store` XOR |
| Payload ChaCha20 on `wasm-gc` | Scalar `UInt32` kernel for all `plain` bytes | Scalar fallback: scalar `UInt32` kernel for all `plain` bytes | `simd=true` is an explicit scalar fallback on `wasm-gc` |
| Payload ChaCha20 on `js` | Scalar `UInt32` kernel for all `plain` bytes | Scalar fallback: scalar `UInt32` kernel for all `plain` bytes | `simd=true` is an explicit scalar fallback on `js` |
| Poly1305 MAC (all backends) | Scalar 5x26-bit `UInt64` limb kernel | Scalar 5x26-bit `UInt64` limb kernel (same on all backends) | Poly1305 is not vectorized; serial polynomial evaluation. Streams `aad` and `ciphertext` views directly into 16-byte full-block limb absorption with a 16-byte pending buffer. On `js`, MoonBit `UInt64` maps to JS `BigInt` so Poly1305 runs on BigInt arithmetic; on `native`/`wasm`/`wasm-gc` it uses native `i64` arithmetic |

Exact SIMD loop structure: `xor_simd` on `native`/`wasm` loops `while len - at >= 256`
calling `simd_xor_4` with `counter + at/64` as lane base (lane `l` holds block
`counter + at/64 + l` for `l in 0..3` in state word `s12`, incremented by 4 blocks
per group). Any remaining `< 256` bytes (0 to 3 full blocks plus `< 64` partial
block) run `scalar_xor_into` starting at block counter `counter + at/64`. The final
`< 64`-byte partial block computes one scalar keystream block into a single
reused 16-word array and XORs exactly `len - at` bytes — no read or write past the
input or output view length.

Consequences for benchmark labels (see `scripts/benchmark_report.mbtx`
`method_text`): `own-simd` (`simd=true`) performs genuine `V128` `i32x4` ChaCha20
multi-block keystream generation on `native` and `wasm` for `seal-1k` (4 SIMD
groups), `seal-4k-off1` / `seal-aad13-4k` (16 groups each), `seal-64k` (256 groups),
`seal-1m` (4096 groups), and correspondingly on the decryption half of
`open-1k` (4 groups), `open-64k` (256 groups), and `open-aad13-4k` (16 groups) after
authentication. `seal-empty`, `seal-64`, `open-empty`, and `open-64` have `< 256`
payload bytes and therefore execute scalar ChaCha20 for both `own-scalar` and
`own-simd` on all backends; all MACs on all labels' `own-*` paths are scalar limbs.

## SIMD safety, bounds, alignment, and native SSSE3 avoidance

- **Native SSE2 baseline — no `i8x16_shuffle` / `i8x16_swizzle` on native:**
  `chachapoly/simd_native.mbt` uses only `i32x4_splat`, `i32x4_const`, `i32x4_add`,
  `v128_xor`, lane-local rotations built from `i32x4_shl` + `i32x4_shr_u` (shifts
  16/16, 12/20, 8/24, 7/25), and `i32x4_extract_lane`. No byte shuffle or swizzle is
  called on native, so native x86 builds never fall into a non-SSSE3 scalar
  `pshufb` emulation and never require SSSE3 (nor SSE4.1: no `i32x4_mul` or
  `i64x2_mul` is used anywhere in ChaCha20 or Poly1305).
- **Wasm shuffle confinement:** `@simd.i8x16_shuffle` appears only in
  `chachapoly/simd_wasm.mbt` (`moon.pkg` `options(targets: ...)` restricts
  `simd_wasm.mbt` and `dispatch_wasm.mbt` to `["wasm"]`; `simd_native.mbt` and
  `dispatch_native.mbt` to `["native"]`; `simd.mbt` to `["native", "wasm"]`; and
  `dispatch_fallback.mbt` to `["wasm-gc", "js"]`). On Wasm `i8x16.shuffle` is one
  native Wasm SIMD128 instruction.
- **Zero heap allocation in hot loops:** in `simd_native` and `simd_wasm` the 16
  state words live in 16 local `V128` variables (`s0..s15`, plus feed-forward
  `f0..f15`) and quarter rounds are straight-line statements inside a fixed
  10-iteration loop — no `FixedArray[V128]`, tuple returns, or heap arrays are
  allocated per group. On `native` XOR reads/writes 32-bit words via
  `Bytes::unsafe_read_uint32_le` / `FixedArray::unsafe_write_uint32_le`, which are
  byte-assembly operations with no alignment requirement and no pointer casts.
  On `wasm`, `bytes_as_fixedarray` (`= "%identity"` between `Bytes` and
  `FixedArray[Byte]`, identical byte element type) is used read-only for
  `@simd.v128_load`; `v128_store` writes only to our own freshly allocated output
  `FixedArray[Byte]` (never to caller storage). Wasm `v128.load`/`v128.store` are
  unaligned-safe by the WebAssembly specification.
- **View bounds and unaligned offsets:** every input access is bounded inside
  `[src_off, src_off + len)` where `src_off = view.start_offset()` (adjusted once by
  the caller and never double-added) and `len` is the exact view byte length.
  SIMD group `k` starts at `at = 256*k` with loop condition `len - at >= 256`, so
  each of the 16 vector loads per group touches `[src_off + at + off, src_off + at + off + 16)`
  strictly inside `[src_off, src_off + 256*k + 256)`. Scalar word reads stay inside
  `[src_off, src_off + len)` and partial-block byte reads touch only indices `< len`.
  Unaligned views (`start_offset()` 0, 1, 3, 7, 15, ...) are tested with canary
  bytes surrounding the view. Host endianness is never assumed: all `UInt32`
  loads/stores are explicit little-endian byte assembly (no raw `uint64_t*`
  alignment UB on `Bytes`).
- **Returned output exactness and slack:** `seal` allocates `FixedArray::make(plen + 16)`
  and `open` allocates `FixedArray::make(ct_len)` — exact output sizes with zero
  slack bytes ever exposed. Output vector stores in `simd_wasm` write only inside
  the 256-byte group windows (`out_at + 256*k .. out_at + 256*k + 256`); scalar tail
  writes only touch `[out_at + at, out_at + len)`. `open` writes plaintext only
  after MAC verification passes.
- **Poly1305 limb bounds and no in-loop allocation:** `r` limbs are `< 2^26` after
  clamping. After each full/partial block reduction `h0, h2, h3, h4 < 2^26` and
  `h1` stays within `2^26 + 64` (re-carried at the start of `poly_mac_finish_into`).
  Consequently message-plus-h limbs `t0..t4` stay below `2^28`, precomputed `5*r_j`
  below `5*2^26 < 2^29`, each product below `2^58`, and
  each five-term sum `d_i` below `2^60` (`< 2^64` by a wide margin — no `UInt64`
  overflow for messages of any length). Limbs are carried in local `UInt64`
  variables inside the 16-byte block loop with one store-back after the loop.
  `pad16` zeros come from one shared immutable top-level 16-byte `Bytes` constant
  (`poly_zero16`) borrowed read-only; MAC never concatenates `aad` and ciphertext.
- **Constant-time tag fold:** `open` accumulates `diff` (`UInt32`) as
  `diff = diff | (tag_buf[i] ^ got_tag[i])` over all 16 tag bytes via `unsafe_get`
  indices proven inside `[0, 16)` and `[ct_off + ct_len, ct_off + clen)`, then checks
  `if diff != 0U` once after the loop. Plaintext `out` is allocated strictly after
  that check.

## Limits and scope

- Supported inputs only: 32-byte key, 12-byte nonce, arbitrary `aad` and `plain`
  view lengths representable as non-negative `Int32` (`cipher.length()` in `open`
  must be at least 16). Key lengths other than 32 (including 16-byte legacy keys),
  nonce lengths other than 12 (including 24-byte XChaCha nonces or 8-byte
  64-bit-nonce draft nonces), and detached-tag APIs are out of scope.
- No XChaCha20-Poly1305 (`HChaCha20` subkey derivation), no ChaCha8/ChaCha12
  reduced-round ciphers, no streaming/in-place AEAD buffer mutation, no counter
  nonce management or CSPRNG included.
- Tag position is strictly the final 16 bytes of `cipher` in `open`. Any extra
  trailing bytes shift tag alignment and produce `AuthenticationFailed` (never
  ignored as trailing garbage). Concatenated ciphertext framing (multiple sealed
  messages in one buffer) must be framed by the caller by slicing exact
  `plain_len + 16` views before calling `open`.
- `ChaChaPoly` holds secret key words in GC memory without explicit zeroization on
  drop (see Security notes).

## Tests and CI benchmarking

Tests are executed on GitHub Actions CI (local development on this workspace uses
only scoped `moon check`/`moon info`/`moon fmt` and offline Python oracle checks;
no local test execution results are claimed here). CI matrix covers `native`,
`wasm`, `wasm-gc`, and `js` across Windows, Linux, and macOS.

Test coverage includes:

- Official vectors: RFC 8439 Section 2.3.2 and Appendix A.1 block vectors (which
  exercise the Section 2.1.1 quarter-round rotations and additions), Section
  2.5.2 and Appendix A.3 (all 11) Poly1305 vectors, Appendix A.4 one-time-key
  vectors, Section 2.8.2 AEAD vector (exact ciphertext, tag `1ae10b59...0691`,
  one-time key `7bac2b25...53ff`, and full `ciphertext || tag` wire), and Appendix
  A.5.1 decryption vector; plus RustCrypto `poly1305/tests/lib.rs` NaCl, donna
  self-tests, TLS, and padded-AAD Poly1305 vectors.
- Offline Python oracle vectors (pure-Python RFC 8439 implementation verified
  against those RFC vectors and cross-checked against `cryptography` OpenSSL
  `ChaCha20Poly1305` offline before embedding): 10 named AEAD vectors, 459 blackbox
  `seal` KAT vectors (`plain` cross product over `0, 1, 15, 16, 17, 31, 32, 33, 63, 64, 65, 127, 128, 129, 255, 256, 257, 1024`
  x AAD lengths `0, 1, 12, 13, 15, 16, 17, 63, 64, 65`, plus exhaustive `plain`
  lengths `0..260` with varied AAD lengths, plus SIMD group boundary lengths up to
  4096), 122 whitebox Poly1305 KATs, 8 `r=1` modulus-wrap KATs straddling
  `p = 2^130 - 5`, 14 block KATs including counter extremes `0xFFFFFFFE`/`0xFFFFFFFF`,
  and 39 small AEAD vectors for direct internal `xor_dispatch`/`compute_tag_into`
  offset/canary tests. All embedded expected hex tables and doc examples are also
  statically audited offline by Python scripts under `_build/agent_chachapoly/`.
- Edge cases and errors: exhaustive `< 130` lengths x AAD lengths, exhaustive
  `0..255` SIMD tail remainders at 4 group bases (1024 scalar/SIMD parity cases),
  large payloads around 16 KiB, 64 KiB, and 1 MiB at unaligned view offsets `1` and
  `3`, unaligned offsets `0, 1, 3, 7, 15` for every input view with surrounding
  canaries, caller input non-mutation, key non-retention after mutating caller key
  backing, non-aliasing repeated outputs, immutable `self` and alias sharing,
  failed-`open` recovery, bit flips in every tag byte, sampled ciphertext bytes,
  every AAD byte, nonce, and key, wrong AAD length, truncation/extension, and exact
  error variants, fields, precedence, `Eq`, `Show`, and `to_string()` text.
- Whitebox SIMD tests (`#cfg` gated for `native` and `wasm`) call `simd_xor_4_native`
  and `simd_xor_4_wasm` directly with `ctr` including wrap-around values and compare
  against an independent data-driven reference (`wb_ref_qr`/`wb_ref_block`) with
  canary checks; scalar Poly1305 tests verify limb bounds on all-`0xFF` inputs and
  `r` clamp limbs via a bit-by-bit extractor.
- Benchmark adapter cross-checks (`benchmarks/chachapoly/`, `*_wbtest.mbt`):
  290 `(plain_len, aad_len)` combinations across view offsets and lengths up to
  4097 comparing `seal` byte-for-byte and `open` roundtrips with
  `moonbitstack/mooncrypt/aead/chachapoly@0.5.2`, plus tamper, truncation, trailing
  byte, wrong-AAD, and bad-nonce rejection parity. Benchmark `verify()` additionally
  checks all three labels against RFC 8439 Section 2.8.2 and against Python oracle
  `SHA-256(seal_output)` fingerprints for all 12 shapes outside timing.

Benchmarks (`scripts/benchmark.mbtx`, CI report in [`BENCHMARK.md`](BENCHMARK.md)):

- Labels (forward order): `own-scalar` (`ChaChaPoly::new(key, simd=false)`),
  `own-simd` (`ChaChaPoly::new(key, simd=true)`), and `mooncrypt`
  (`moonbitstack/mooncrypt/aead/chachapoly@0.5.2` `ChaChaPoly::new(key)`).
- Prebuilt `ChaChaPoly` objects for all three labels are constructed once outside
  timing. Timed callback per `seal-*` case is one stateless `seal` returning fresh
  `ciphertext || tag` `Bytes` plus keep-sink store; timed callback per `open-*` case
  is one stateless `open` on pre-sealed `ciphertext || tag` view returning fresh
  plaintext `Bytes` plus keep-sink store (ours with `try!` on pre-verified inputs,
  `mooncrypt` `open` also `try!`; `mooncrypt` `seal` is non-raising and called with
  no `try!`). No timed input conversion (`to_owned`) occurs.
- Exactly 36 cases per backend (12 shapes x 3 labels):
  `seal-empty`, `seal-64`, `seal-1k`, `seal-4k-off1`, `seal-64k`, `seal-1m`,
  `seal-aad13-4k`, `open-empty`, `open-64`, `open-1k`, `open-64k`, `open-aad13-4k`.
  `size` is original plaintext byte length (`open` input view length is `size + 16`);
  `param` is input view byte offset inside backing `Bytes` (`0` or `1`, with `1` used
  on `seal-4k-off1` and `open-aad13-4k`); AAD is 13 bytes for `seal-aad13-4k` and
  `open-aad13-4k` and empty otherwise. `CHACHAPOLY_BENCHMARK_REVERSE=1` reverses case
  iteration order without changing case names.
- Units: `ns` per call for `seal-empty`, `seal-64`, `open-empty`, `open-64` and
  `GiB/s` for the remaining throughput cases, using original plaintext byte count
  as throughput basis for both `seal` and `open` (`open` also reads the extra 16 tag
  bytes, which is part of measured cost).

## References

- [RFC 8439: ChaCha20 and Poly1305 for IETF Protocols](https://www.rfc-editor.org/rfc/rfc8439)
- [RustCrypto `chacha20poly1305` 0.10.1](https://github.com/RustCrypto/AEADs/tree/c5c199953aba561261bed1c55f62b9c19d0f49cf/chacha20poly1305)
- [RustCrypto `chacha20` crate](https://github.com/RustCrypto/stream-ciphers)
- [RustCrypto `poly1305` crate](https://github.com/RustCrypto/universal-hashes/tree/eeae3f3ca8ec0000ff1d8c463357d6f1ed134f85/poly1305)
- [MoonBit `core/simd` API](https://mooncakes.io/docs/moonbitlang/core/simd)
- [`moonbitstack/mooncrypt` comparison crate](https://mooncakes.io/docs/moonbitstack/mooncrypt)

## Performance summary (CI snapshot)

All numbers below come from the GitHub Actions CI snapshot (four backends `native`, `wasm`, `wasm-gc`, `js` across Linux, macOS, and Windows; 36 cases per backend, `432` summaries per module). `SIMD/scalar` = `mean(own-scalar)/mean(own-simd)`; `best/ref` = `best-ours vs fastest comparison`. Ratios above 1 mean ours (or SIMD) is faster. Full 12-environment tables, unrounded statistics, and CV markers are in [`BENCHMARK.md`](BENCHMARK.md); complete JSON is in [`BENCHMARK-DATA.json`](BENCHMARK-DATA.json).

- **Best all-around competitor ratios:** `best-ours` beats `mooncrypt` in **12/12 cases on all 12 OS/backend environments**. `best/ref` medians for `>=1 KiB` payloads are `~5.2x` native, `~18x` `wasm`, `~3.3x` `wasm-gc` (`seal`) / `~3.0x` (`open`), and `~4.2-4.4x` on `js`.
- **Real but bounded SIMD gains:** ChaCha20 V128 4-block groups lift `SIMD/scalar` on `>=1 KiB` to `1.44` median native and `1.48` `wasm`. Gains cap around ~1.4-1.6x because Poly1305 MAC is scalar on all backends and block 0 OTK + `<256` tails are scalar.
- **Where SIMD does not run:** `<256` byte cases (`seal-64`, `open-64`, `empty`) and `wasm-gc`/`js` run scalar ChaCha20 under both labels (`SIMD/scalar` ~1.0), yet still beat `mooncrypt` via tighter scalar implementation. macOS native `best/ref` margin is smaller (`~2.26x` on `seal >=1k`) because `mooncrypt` performs relatively better on Apple M1.

- Snapshot provenance: one GitHub Actions `workflow_dispatch` run [51833566153](https://github.com/justjavac/moonbit-simd/actions/runs/51833566153) (`run_attempt = 1`, `source_commit = f2970cb37d17bfd21c502bb296fb1c834c8c6fe6`, `working_tree_dirty = false`). All three OS records inside this module share that single `run_id`, commit, and attempt and cover all four backends (`native`, `wasm`, `wasm-gc`, `js`) with all 36 cases each (`3 x 4 x 36 = 432` summaries; core runner calibrated batching with `runs = 10` batch samples). Across the 10 new modules each module's snapshot comes from its own single-library dispatch, so `run_id` differs across modules while `source_commit` and toolchain are shared: CI pinned immutable toolchain `1.0.0-rc3+db98f2bb1-nightly` (`moon 0.1.20261223`), Node `v24.24.0` on all three OSes. Runner CPUs: Linux `AMD EPYC 7763 64-Core Processor`, macOS `Apple M1 (Virtual)` (`arm64`), Windows `AMD EPYC 9V45 96-Core Processor`. Median sample CV (`std_dev_pct`) per backend is native `1.67%`, `wasm` `1.33%`, `wasm-gc` `1.33%`, `js` `1.93%`; `134/432` summaries have CV >= 5% (native `33/108`, `wasm` `34/108`, `wasm-gc` `38/108`, `js` `29/108`). Upstream and comparison package versions, licenses, and adapter descriptions are recorded in the header and JSON of this module's report.
