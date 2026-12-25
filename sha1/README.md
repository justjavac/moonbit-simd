# justjavac/sha1

Pure MoonBit SHA-1 hashing (FIPS 180-4, 20-byte / 160-bit digest, 64-byte block)
with incremental streaming state, non-consuming finalization, parallel
multi-buffer batch hashing (`hash_many`) over independent messages, and portable
`V128` (`i32x4`) kernels for `native` and `wasm`. Production code uses only MoonBit
and `moonbitlang/core/simd` — no C stubs, FFI, assembly, hardware SHA-NI
instructions, or third-party dependencies, and it never delegates hashing to
`moonbitlang/core/crypto/sha1`.

> **Security notice:** SHA-1 is cryptographically broken for collision
> resistance: practical chosen-prefix collisions have been demonstrated
> (SHAttered 2017, SHAmbles 2020). Do not use SHA-1 for new digital signatures,
> certificates, or collision-resistant integrity guarantees. This module is
> provided for legacy interoperability (Git object IDs, UUIDv5, WebSocket
> handshakes, legacy HMAC-SHA1 protocols). This module implements plain SHA-1,
> not collision-detecting `sha1dc`.

## Upstream and ported scope

Algorithm structure, round constants, boolean functions, padding, and state
model are adapted from RustCrypto's `sha1` crate:

- Package: RustCrypto `sha1` **0.10.7** (tag `sha1-v0.10.7`)
- Repository: <https://github.com/RustCrypto/hashes> (`path_in_vcs = "sha1"`)
- Revision: `0b32162344ab2bbc3749889370927ae49137d4ae`
- Upstream license: **MIT** (verbatim license text and upstream copyright
  notices for Graydon Hoare, Mozilla Foundation, and Artyom Pavlov in
  `LICENSE-MIT`; original MoonBit contributions under MIT in `LICENSE`;
  file-by-file provenance in `NOTICE`).

Ported components:

- `src/lib.rs`: FIPS 180-4 initial hash values
  `0x67452301, 0xEFCDAB89, 0x98BADCFE, 0x10325476, 0xC3D2E1F0`, block size 64,
  digest size 20, `0x80` + zero + 64-bit big-endian bit-length padding, and
  incremental update / non-consuming finalize / reset / clone state model
  (`sha1/constants.mbt`, `sha1/api.mbt`).
- `src/compress.rs`: 64-byte block compression boundary and algorithm selection
  separated from public state (`sha1/dispatch.mbt`).
- `src/compress/soft.rs`: round constants `K` (`0x5A827999`, `0x6ED9EBA1`,
  `0x8F1BBCDC`, `0xCA62C1D6`), `Ch`/`Parity`/`Maj` boolean functions,
  `rotate_left(5)` / `rotate_left(30)` round structure, wrapping `u32`
  arithmetic, feed-forward state addition, and the 80-word message schedule
  recurrence `W[t] = ROTL1(W[t-3] ^ W[t-8] ^ W[t-14] ^ W[t-16])`
  (`sha1/scalar.mbt`).

Upstream `src/compress/soft.rs` is a scalar software model of x86 SHA-NI
instructions (`sha1rnds4`/`sha1msg1`/`sha1msg2` semantics with packed
`[b, c, d, e]` intermediate state). This module uses the standard FIPS 180-4
`TEMP = ROTL5(a) + f(b, c, d) + e + W[t] + K` round equations directly (with
`e = d; d = c; c = ROTL30(b); b = a; a = TEMP`) and writes its own portable
`V128` kernels; it does not emulate SHA-NI packed states.

Out of scope: hardware SHA-NI (`src/x86.rs`), AArch64 SHA1 crypto extensions,
LoongArch crypto instructions, runtime `cpufeatures` CPU feature dispatch, Rust
`digest` traits / `CoreWrapper`, OID export, `zeroize`, `hazmat` raw compression
API, HMAC-SHA1 / keyed modes, and SHA-1 collision detection (`sha1dc`).

## Algorithm summary (FIPS 180-4)

- Chaining state: five big-endian 32-bit words `H0..H4` initialized to the SHA-1
  IV above.
- Message schedule: sixteen 32-bit big-endian words `W[0..16]` per 64-byte
  block, expanded to eighty words with
  `W[t] = ROTL1(W[t-3] ^ W[t-8] ^ W[t-14] ^ W[t-16])` for `t` in `16..80`.
- 80 rounds per block in four 20-round segments (`Ch`, `Parity`, `Maj`,
  `Parity`) with round constants `K0..K3` and modular `2^32` (`UInt32`
  wrapping) addition. Feed-forward adds the 80-round result back into `H0..H4`.
- Padding: append `0x80`, then `0x00` bytes until message length is `56 mod 64`,
  then the 64-bit big-endian message bit length. The 55/56 boundary determines
  whether finalization needs 1 or 2 blocks (`len % 64 < 56` -> 1 block,
  `len % 64 >= 56` -> 2 blocks; total padded block count is
  `len / 64 + (if len % 64 < 56 { 1 } else { 2 })`).
- Output: 20 bytes, the five final chaining words serialized big-endian.

## Installation and imports

```text
moon add justjavac/sha1
```

In a package's `moon.pkg`:

```text
import {
  "justjavac/sha1",
}
```

All public signatures use only standard core types (`BytesView`, `Bytes`,
`Array`, `Bool`, `Unit`), so consumers do not import or enable experimental
`moonbitlang/core/simd` themselves. This package's own `moon.pkg` imports
`moonbitlang/core/simd` with `allow-experimental-packages` and suppresses
`alert_experimental-unused_package` on scalar-only targets. The root package
alias is `@sha1`.

## Public API

| Declaration | Signature | Semantics |
| --- | --- | --- |
| `hash` | `hash(input : BytesView, simd~ : Bool = true) -> Bytes` | One-shot FIPS SHA-1 of all view bytes; fresh 20-byte `Bytes`. Non-raising, never mutates or aliases `input`. |
| `hash_many` | `hash_many(inputs : Array[BytesView], simd~ : Bool = true) -> Array[Bytes]` | Independent SHA-1 for each `inputs[j]`; fresh `Array[Bytes]` of length `inputs.length()` with fresh non-aliasing 20-byte digests. Arbitrary unequal lengths allowed; `[]` returns `[]`. Non-raising. |
| `Hasher` (opaque type) | `type Hasher` | Streaming SHA-1 state with private 5-word chaining array, 64-byte buffer, byte counter, and `simd` flag. |
| `Hasher::new` | `Hasher::new(simd~ : Bool = true) -> Hasher` | Fresh hasher at FIPS IV, `used = 0`, `n_bytes = 0`, storing `simd`. |
| `Hasher::write` | `Hasher::write(self : Hasher, data : BytesView) -> Unit` | Appends all `data` bytes in place; compresses full 64-byte blocks and buffers `< 64` tail bytes. Non-raising, never mutates or retains `data`. |
| `Hasher::digest` | `Hasher::digest(self : Hasher) -> Bytes` | Non-consuming 20-byte digest of all bytes written so far computed on local copies; `self` unchanged; fresh `Bytes` per call. |
| `Hasher::reset` | `Hasher::reset(self : Hasher) -> Unit` | Restores FIPS IV chaining words, `used = 0`, `n_bytes = 0`, keeping `simd`. |
| `Hasher::copy` | `Hasher::copy(self : Hasher) -> Hasher` | Deep independent copy with fresh chaining array and fresh block buffer. |

### View offset and alignment convention

For `input : BytesView`, `input.data()` is the backing `Bytes` and
`input.start_offset()` is the absolute byte offset of view byte `0` inside that
backing. Only `data[start + i]` for `i` in `[0, input.length())` is hashed.
Bytes before `start` or at or after `start + input.length()` are never read or
included. View offsets never need to be multiples of 4, 16, or 64 (unaligned
offsets such as `1`, `3`, `7`, `15`, `31` are tested with surrounding canary
bytes).

### Examples

```moonbit
let digest = @sha1.hash(b"abc") // 20-byte SHA-1 of "abc"
let scalar = @sha1.hash(b"abc", simd=false)
let batch = @sha1.hash_many([b"", b"abc"], simd=true)
let h = @sha1.Hasher::new()
h.write(b"a")
let first = h.digest() // SHA-1("a"), non-consuming
h.write(b"bc")
let full = h.digest() // SHA-1("abc")
```

Runnable `mbt check` examples are in `api.mbt` doc comments and in
`README.mbt.md`.

## State, ownership, and aliasing

- `hash` allocates its local 5-word chaining state, 128-byte zeroed padding
  buffer, and 20-byte output `FixedArray[Byte]` per call and returns the output
  as `Bytes` via `unsafe_reinterpret_as_bytes()` (zero-copy view of a freshly
  allocated buffer never mutated or shared afterwards). Repeated calls never
  return aliased `Bytes` (`physical_equal` is false).
- `hash_many` allocates a fresh `Array[Bytes]` of `inputs.length()` elements and
  a fresh 20-byte `FixedArray[Byte]` (reinterpreted as `Bytes`) for each element
  `j`. No two elements share a `Bytes` buffer, and no element aliases any input
  view's backing buffer. Input views may overlap or share one backing; all are
  treated as read-only and left byte-for-byte unchanged. Input views and their
  backings are not retained after the call returns.
- `Hasher` is a MoonBit struct and has reference semantics: `let b = a` aliases
  the same state, so `b.write(...)` or `b.reset()` changes `a.digest()` too. Use
  `a.copy()` for an independent branch. `copy()` allocates fresh `h` (5-word
  `FixedArray[UInt32]`) and `buf` (64-byte `FixedArray[Byte]`) via
  `FixedArray.copy()` and copies `used`, `n_bytes`, and `simd`; `physical_equal`
  is false on `h` and `buf` between a hasher and its copy (whitebox-verified).
- `Hasher::write` never retains `data`: complete 64-byte blocks are compressed
  immediately into `self.h` and leftover `< 64` bytes are copied into `self.buf`.
  Caller `data` is never mutated.
- `digest()` is non-consuming. It copies `self.h` into a fresh 5-word local
  array, copies `self.used` bytes of `self.buf` into a fresh zeroed 128-byte
  local `pad_buf`, pads `pad_buf`, compresses 1 or 2 final blocks into the local
  `state`, and serializes a fresh 20-byte `Bytes`. `self.h`, `self.buf`,
  `self.used`, and `self.n_bytes` are never modified. Consequently repeated
  `digest()` calls on unchanged state are equal, earlier returned `Bytes` stay
  unchanged after later `write()` calls, and later `write()` calls continue the
  exact pre-`digest()` message.
- `reset()` restores the IV into `self.h`, sets `used = 0` and `n_bytes = 0`,
  and preserves `simd`. Stale bytes in `self.buf` past index `0` are ignored
  because only `0..<used` bytes are ever read before overwriting.

## Errors and edge rules

All public functions are **non-raising**: there is no error type, no `suberror`,
and no `Result` return. SHA-1 defines a digest for every in-memory byte string,
so there is no invalid length error. Specific edge behavior:

- Empty input (`hash(b"")` or an empty subview at any valid nonzero byte offset
  such as `backing[10:10]`) returns the standard 20-byte SHA-1 empty digest
  `da39a3ee5e6b4b0d3255bfef95601890afd80709`.
- `write` with a zero-length view is a no-op on chaining words and buffered bytes
  and adds `0` to `n_bytes` (only `n_bytes + 0` is evaluated), even at nonzero
  view offsets.
- `hash_many([])` returns an empty `Array[Bytes]` of length `0` on every backend
  and for both `simd` values.
- `hash_many` supports arbitrary unequal lengths including `0`, lengths straddling
  55/56/63/64/65 and 119/120/121, and multi-megabyte messages mixed with empty
  messages in the same 4-message lane group.
- `n_bytes` is `UInt64` and accumulates modulo `2^64`; the padded 64-bit bit
  length is `(n_bytes * 8) mod 2^64` written big-endian. Per FIPS 180-4 the
  message domain is strictly `< 2^61` bytes (`< 2^64` bits). In-memory MoonBit
  view lengths are `Int` (`Int32`, `< 2^31` bytes per single view).

## Backend and `simd` dispatch matrix

Exact dispatch is implemented by `#cfg` in `sha1/dispatch.mbt` and
`sha1/api.mbt` and in `hash_many_simd4` / `hash_many_fill`:

| API | Backend | `simd = false` | `simd = true` (default) |
| --- | --- | --- | --- |
| `hash`, `Hasher::write`, `Hasher::digest` | `native` (SSE2 baseline, no SSSE3/SHA-NI) | Scalar 80-word schedule + 80 scalar `UInt32` rounds for all blocks (bulk and padded final) | `V128` `i32x4` 4-word schedule expansion + 80 scalar `UInt32` rounds for **all full 64-byte blocks** (message blocks and padded final 1–2 blocks). **No minimum byte length threshold** (even 1 full block uses `V128` schedule). `< 64` buffered tail bytes padded into full block(s). |
| `hash`, `Hasher::write`, `Hasher::digest` | `wasm` (linear-memory Wasm SIMD128) | Scalar schedule + scalar rounds for all blocks | Same `V128` `i32x4` schedule + scalar `UInt32` rounds kernel on **all full 64-byte blocks** (no minimum byte length threshold). |
| `hash`, `Hasher::write`, `Hasher::digest` | `wasm-gc`, `js` | Scalar schedule + scalar rounds | **Scalar fallback**: identical scalar schedule + scalar rounds (`simd` ignored by `compress_dispatch`). |
| `hash_many` | `native`, `wasm` | Every element `0..<N` hashed via scalar `hash(..., simd=false)` | Complete consecutive groups of **4** messages `inputs[4*g .. 4*g+3]` for `g` in `0..<(N / 4)` run on the **4-lane multi-buffer `V128` kernel**; the final `N % 4` (`0..3`) messages run scalar `hash(..., simd=false)`. **No message-length threshold** for a complete 4-message group (an all-empty 4-message group runs one vector block step). |
| `hash_many` | `wasm-gc`, `js` | Scalar `hash(..., simd=false)` per element | Scalar `hash(..., simd=false)` per element (`simd` ignored). |

`Hasher::new(simd~)` stores `simd` for the lifetime of the instance; `reset()`
and `copy()` preserve it. All settings and backends produce the exact same
FIPS 180-4 digest bytes.

### `hash_many` grouping and masked feed-forward rule

On `native` and `wasm` with `simd=true`:

1. Only consecutive groups of exactly 4 messages (`4 * (N / 4)` messages
   total) enter `hash_many_simd4`'s vector path. Group boundaries are strictly
   consecutive in `inputs` order (messages are **not** reordered or sorted by
   length). Remaining `N % 4` messages at indices `N / 4 * 4 .. N` are hashed
   scalarly.
2. For each group, lane `l` (`0..<4`) corresponds to message
   `inputs[base_idx + l]`. `lane_nblocks[l]` (padded block count, `1` even for
   empty messages) and `max_nb = max(lane_nblocks[0..4])` are computed once per
   group. Chaining vectors `va..ve` start at the IV splatted to all 4 lanes.
3. For block index `b` in `0..<max_nb`, `stage` (256 bytes = 4 x 64-byte lane
   slots) is completely written for **all four lanes**:
   - If `b < lane_nblocks[l]` and block `b` is fully inside the message
     (`bp + 64 <= len_l`, where `bp = b * 64` computed in `Int64`): 64 bytes are
     copied from `lane_data` at `lane_base + bp` into `stage[l*64..]`.
   - If `b < lane_nblocks[l]` but block `b` is a tail or padding block: lane
     `l`'s 64-byte slot is zero-filled, `tail_rem` message tail bytes are copied
     (`tail_rem = len_l - bp` when `bp < len_l`, else `0`), `0x80` is written at
     `tail_rem` iff `bp <= len_l` (so the `0x80` byte is placed exactly in the
     `len_l / 64` block and never duplicated into a trailing pure-length block),
     and the 64-bit big-endian bit length is written at byte offset `56` of the
     slot iff `b == lane_nblocks[l] - 1`.
   - If `b >= lane_nblocks[l]` (lane already finished): lane `l`'s 64-byte slot
     is zero-filled.
4. The 16 initial schedule words for block `b` are packed from `stage` into a
   16-byte `pack` buffer via `unsafe_write_uint32_le(l*4, word)` and loaded with
   `@simd.v128_load(pack, 0)` into `w[0..16]` (`w` is a `FixedArray[V128]` of 80
   vectors allocated once before the group loop). `w[16..80]` is expanded one
   vector per step: `rotl1_v(w[t-3] ^ w[t-8] ^ w[t-14] ^ w[t-16])` — 4 lanes'
   schedule words expanded in parallel with pure lane-local ops.
5. All 80 rounds execute on 5 `V128` state vectors (`a, b, c, d, e` each holding
   `[lane0, lane1, lane2, lane3]`): rotations are `i32x4_shl` + `i32x4_shr_u` +
   `v128_or_`, boolean functions use `v128_and_` / `v128_or_` / `v128_xor`,
   additions use `i32x4_add`. There are **no cross-lane shuffles in any round**.
6. **Masked feed-forward:** `oa..oe` (pre-round state) are saved, feed-forward
   sums `va + oa` etc. are computed, and `v128_bitselect(new, old, mask)` is
   applied with `mask = i32x4_lt_s(splat(b), nblocks_vec)` (all-ones in lane `l`
   iff `b < lane_nblocks[l]`). Active lanes adopt their new chaining state;
   already-finished lanes keep `oa..oe` unchanged (the dummy zero-block rounds
   they computed are discarded). By induction on `b`, after block `max_nb - 1`
   every lane `l` holds the exact chaining state after `lane_nblocks[l]` blocks
   — i.e. the final SHA-1 digest of message `l`.
7. The five final state vectors are stored once each into a hoisted 80-byte
   `hbuf` via `v128_store` and read back per lane with little-endian byte
   assembly, then written big-endian into a fresh 20-byte `FixedArray[Byte]`
   per message `l` in `0..<4`.

## Single-stream `V128` schedule kernel details

`hash` and `Hasher` single-stream rounds are serially dependent (each round's
`a` feeds the next round's `rotl5(a)`), so single-stream SIMD accelerates the
**message schedule** while rounds execute on scalar `UInt32` locals:

- `fill_schedule_simd` writes initial words `W[0..16]` as little-endian `UInt32`
  values in `wbuf` (a 336-byte `FixedArray[Byte]` allocated once per block run).
- For each group of 4 new words at `s = 16, 20, ..., 76`, four overlapping
  unaligned `v128_load` windows at byte offsets `(s-16)*4`, `(s-14)*4`,
  `(s-8)*4`, and `(s-3)*4` give lane vectors whose lanes `0, 1, 2` hold exactly
  `W[t-16], W[t-14], W[t-8], W[t-3]` (and cyclic shifts of the same four terms
  for lanes `1` and `2`). XORing them and applying `rotl1_v` produces exact
  `W[s]`, `W[s+1]`, `W[s+2]` in lanes `0, 1, 2`. One `v128_store` stores the
  group at `s*4`, and lane 3 (`W[s+3]`, which depends on `W[s]`) is computed
  scalarly as `ROTL1(W[s] ^ W[s-5] ^ W[s-11] ^ W[s-13])` from the just-stored
  `wbuf` values and written at `(s+3)*4`.
- 80 scalar `UInt32` rounds read `W[i]` from `wbuf` with byte-assembly loads
  and run on locals `a..e` with `ch`/`maj`/`parity` and `K0..K3`, adding back
  into `state`.

## Native SSSE3 / SSSE3+ avoidance and portability

- **No `i8x16_shuffle` or `i8x16_swizzle` is used on any backend** — neither in
  `native` code nor in `wasm` code. On `native` x86 without SSSE3, generic byte
  shuffle in MoonBit lowers to a slow scalar byte fallback and `pshufb` cannot
  be assumed. Our kernels never need byte permutations at all:
  - All round operations in `hash_many_simd4` are lane-local `i32x4` shifts,
    XOR, AND, OR, and `i32x4_add`.
  - `i32x4_lt_s` and `v128_bitselect` map to SSE2 `pcmpgtd` / bitwise logic on
    `native` and `i32x4.lt_s` / `v128.bitselect` on `wasm` (no SSE4.1 `pblendvb`
    assumption is required from source; MoonBit's `V128` bitselect lowers to
    portable vector logic/intrinsics).
  - Multiplication instructions (`i32x4_mul`, `i64x2_mul`) are never used
    (SHA-1 only uses modular 32-bit addition).
  - `vec4_u32` uses `i32x4_splat` + constant-index `i32x4_replace_lane` and is
    called only once per 4-message group outside block/round loops (to pack
    `nblocks_vec`); rounds and schedule expansion never call `extract_lane` or
    `replace_lane`.
- No hardware SHA-NI (`sha1rnds4`, `sha1msg1`, `sha1msg2`), no ARMv8 crypto
  extensions, no runtime CPU feature detection needed — only baseline SSE2 on
  x86 `native` (also valid on ARM64 `native` via compiler vector lowering of
  `V128` intrinsics) and standard WebAssembly SIMD128 on `wasm`.

## Memory bounds, alignment, endianness, and allocation safety

- **No `V128` load or store ever touches caller `Bytes` or `BytesView` memory.**
  `v128_load` and `v128_store` operate exclusively on private scratch arrays:
  `wbuf` (336 bytes, `v128_load` offsets in `0..=292`, stores in `0..=304` with
  16-byte width — max byte access `< 320 <= 336`), `pack` (16 bytes, always
  `offset = 0`), `stage` (256 bytes, accessed only via 64-byte `blit_from_bytes`
  and bounded `fill`/byte/word writes inside `l*64 .. l*64+64`), and `hbuf`
  (80 bytes, five 16-byte stores at `0, 16, 32, 48, 64` and 4-byte reads in
  `0..=76`). Schedule writes to `wbuf` never pass byte offset `320` (verified
  by canary tests).
- Caller input is read only through `Bytes::blit_from_bytes` and
  `Bytes::unsafe_read_uint32_be` (a byte-assembly intrinsic with no alignment
  requirement), strictly at offsets proven inside
  `[view.start_offset(), view.start_offset() + view.length())`. For full block
  `b`, `bp + 64 <= lane_len` guarantees `lane_base + bp + 64 <= lane_base +
  lane_len <= ld.length()`. For partial blocks, `bp < ln64` guarantees
  `bp + tail_rem == ln64` bytes copied.
- **Endianness:** core `simd` specifies `v128_load` and `v128_store` as
  **little-endian** on every backend. Scratch `pack` and `wbuf` are therefore
  written with `unsafe_write_uint32_le` (or LE byte-assembly reads from `wbuf`)
  and read back with `read_u32_le_fa` (four explicit byte shifts/ORs) — exact on
  both little-endian and big-endian hosts. Digest serialization always uses
  explicit big-endian `unsafe_write_uint32_be` and bit-length
  `unsafe_write_uint64_be`.
- **Zero heap allocation inside block and round loops:** in
  `compress_scalar_blocks` the 80-word `w` array is allocated once before the
  block loop; in `compress_simd_blocks` `wbuf` is allocated once before the
  block loop; in `hash_many_simd4` `w` (80 `V128`s), `stage`, `pack`, `hbuf`,
  and the four 4-element lane metadata arrays are all allocated once before
  the group loop. Round loops use only `V128` / `UInt32` SSA locals and flat
  statements (no tuple-returning helpers). `FixedArray` writes use
  `unsafe_set`/`unsafe_get` only where indices are proven in range (literal
  bounds `0..<80`, `0..<16`, `0..<4`, `0..<5` documented at each call site).
  Fresh 20-byte output buffers are allocated once per output message outside
  block loops.
- Buffered partial blocks in `Hasher::write` pass through `self.buf` (64-byte
  private `FixedArray[Byte]` reinterpreted as `Bytes` read-only via
  `unsafe_reinterpret_as_bytes()`).

## Limits and non-goals

- Unkeyed SHA-1 only: no HMAC-SHA1, no keyed prefix-MAC API, no Git
  collision-detection extensions, no SHA-256/SHA-512 family variants.
- Maximum single-view byte length is bounded by MoonBit's `Int32` view length
  (`< 2^31` bytes); FIPS 180-4's message length limit is `< 2^61` bytes
  (`< 2^64` bits) across cumulative streaming writes. `n_bytes` wraps modulo
  `2^64` and encodes `(n_bytes * 8) mod 2^64`.
- `simd` is a hint with specified behavior: it never changes digest values and
  never uses CPU instructions unavailable on the selected backend (on
  `wasm-gc` and `js` it falls back to scalar unconditionally; on `native` and
  `wasm` it uses only baseline SSE2 / Wasm SIMD128 operations).

## Tests and CI coverage

All MoonBit correctness tests, doc `mbt check` examples, `README.mbt.md`
examples, benchmark adapter tests, and coverage collection execute on GitHub
Actions CI across `native`, `wasm`, `wasm-gc`, and `js` (local development on
the authoring machine runs scoped `moon fmt`, `moon info`, and `moon check`
typechecks plus offline Python oracle scripts only, not local test binaries).

Test coverage in `sha1/`:

- **Independent Python oracle tables (`vectors_test.mbt`):** every expected
  digest was computed offline with Python `hashlib.sha1` and cross-checked at
  generation time against an independent pure-Python big-endian FIPS 180-4
  SHA-1 implementation (and audited back statically by a Python script).
  Tables comprise 14 classic KAT `(message_hex, digest_hex)` pairs (including
  FIPS 56-byte and 112-byte standard messages, `abc`, empty, quick-brown-fox and
  `cog`, `"hello world"`, binary `0x00`/`0xFF` and `0..255` ramp) and 332 LCG
  `(length, digest_hex)` oracle entries covering **every length `0..=300`** plus
  31 large and block/padding boundary lengths up to `1_048_577`, plus the 1 MiB
  `i & 255` ramp digest and the 1,000,000-`'a'` digest.
- **Blackbox tests (`sha1_test.mbt`):** classic KATs through `hash`,
  `hash_many`, and `Hasher`; exhaustive lengths `0..300` at eight view offsets
  `0, 1, 2, 3, 7, 15, 16, 31` with `0xA5` canary bytes verified untouched
  (2,408 offset-length cases per `simd` mode); all `n > 300` LCG oracle vectors;
  million-`'a'` and 1 MiB ramp vectors (one-shot and multi-chunk streaming);
  fixed chunk sizes `1, 2, 3, 7, 16, 64, 65, 127, 128, 129` with explicit
  0-byte writes and mid-stream repeated non-consuming `digest()` calls whose
  earlier results are re-checked after later writes; `Hasher` reference
  aliasing, `reset()`, deep `copy()` divergence, non-aliasing `Bytes` outputs;
  `hash_many` batch sizes `0, 1, 2, 3, 4, 5, 7, 8, 13, 64, 257` with unequal and
  empty lengths checked directly against Python oracle hex and `hash`, and
  overlapping views sharing one backing.
- **Whitebox tests (`kernels_wbtest.mbt`):** constant and boolean-function
  identities against textbook formulas; `fill_schedule_scalar` against an
  independent reference schedule and known padded `abc` words; scalar and
  `compress_dispatch` compression against an independent rotating-array
  reference compressor on non-IV chaining states (including all-zero,
  all-`0xFF`, alternating, and random states) and `nblocks = 0`; `Hasher`
  internal `used` bounds (`0..<64`), `n_bytes` totals, `reset()` retaining
  `simd`, and `physical_equal` array independence; on `native`/`wasm` direct
  `V128` tests for endian readers, `vec4_u32`/rotation/boolean lane ops,
  `fill_schedule_simd` parity plus `wbuf[320..352]` canaries, non-IV scalar vs
  SIMD block/rounds parity, and `hash_many_simd4` masked feed-forward parity
  under extreme length spreads (e.g. lengths `0` and `10000` in the same lane
  group, forcing short lanes to stay frozen for >150 extra block steps) and
  tail batch sizes `N % 4`.

## Benchmarking (`benchmarks/sha1/`)

Development-only adapter (not linked into published `sha1`) comparing three
labels `["own-scalar", "own-simd", "core"]` over the exact 12 `sha1_shapes`
triples (36 cases per backend, case names
`"{workload}:{label}:{size}:{param}"`):

- `hash-*`: passes borrowed `BytesView` `backing[param:param + size]` (view
  offset `0` or `1`); `own-scalar` calls `@sha1.hash(view, simd=false)`,
  `own-simd` calls `@sha1.hash(view, simd=true)`, and `core` calls
  `@core_sha1.sum(view)`. All allocate fresh 20-byte `Bytes` inside timing.
  `hash-empty` and `hash-64` report in `ns`; other `hash-*` cases report
  throughput in `GiB/s` on `size` input bytes.
- `batch-*`: pre-sliced `views : Array[BytesView]` of `param` messages of
  `size / param` bytes (`size % param == 0`) captured outside timing.
  `own-scalar` / `own-simd` call `@sha1.hash_many(views, simd=...)` allocating
  a fresh `Array[Bytes]` and 20-byte digests inside timing. `core` calls the
  `core_sha1_batch` adapter `Array::makei(views.length(), i =>
  @core_sha1.sum(views[i]))`, which has symmetric fresh `Array[Bytes]` and
  per-message `Bytes` allocation inside timing. `batch-small` (`512` bytes,
  `16` messages of `32` B) reports in `ns` per batch; `batch-64x64`,
  `batch-256x64`, and `batch-64x1k` report `GiB/s` on total input bytes `size`.
  Core has no batch SIMD API and calls `sum` per message.
- `stream-*`: pre-sliced `chunks` (`4096`-byte writes for `stream-64k`, and
  `16384`-byte writes for `stream-1m`) captured outside timing. Every label
  constructs a fresh hasher inside timing (`@sha1.Hasher::new(simd=...)` or
  `@core_sha1.Sha1()`), writes all chunks (`write` vs `update`), and finalizes
  once non-consumingly (`digest()` vs `finish()`, which copies state and block
  buffer in bundled core). Reported in `GiB/s` on `size` bytes.
- All results are kept observable through `bench_keep_sink.keep(...)`. Every
  `verify()` runs **outside timing** (both in the non-bench inventory test for
  all 36 cases and in `test "bench sha1 public APIs"` before `bench.bench`) and
  checks outputs against offline Python `hashlib.sha1` expected hex (all 12
  `hash-*`/`stream-*` digests and all 400 per-message digests across the four
  `batch-*` shapes, plus cross-label and `@core_sha1.sum` checks). Core's own
  baseline and streaming non-consuming `finish()` are additionally anchored
  to Python `hashlib.sha1` vectors in `core_crosscheck_wbtest.mbt`.
- Case iteration runs in forward order by default, or in reverse case order
  (case names unchanged) when environment variable
  `SHA1_BENCHMARK_REVERSE=1` (`@env.get_env_var("SHA1_BENCHMARK_REVERSE") ==
  Some("1")`). Exactly one benchmark test emits `BENCHMARK_RESULTS` via
  `bench.dump_summaries()`.
- Note on bundled core internals: on this toolchain, `moonbitlang/core/crypto/sha1`
  uses a `V128` schedule with `i8x16.shuffle` on `native`/`wasm` and scalar
  rounds (`sha1_simd.mbt` in core), and scalar compression on `wasm-gc`/`js`.
  Parent `bottleneck_text` notes in report metadata are qualitative initial
  notes; measured CI ratios and verified backend analysis are recorded in the
  published `BENCHMARK.md` CI snapshot.

No local benchmark numbers are stated here; see `BENCHMARK.md` for the verified
GitHub Actions CI report once generated from `BENCHMARK-DATA.json`.

## References

- [NIST FIPS 180-4: Secure Hash Standard](https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.180-4.pdf)
  (sections 4.1, 4.2.1, 5.1.1, 5.3.1, 6.1)
- [RFC 3174: US Secure Hash Algorithm 1 (SHA1)](https://www.rfc-editor.org/rfc/rfc3174)
- [RustCrypto/hashes `sha1` at commit `0b32162344ab2bbc3749889370927ae49137d4ae`](https://github.com/RustCrypto/hashes/tree/0b32162344ab2bbc3749889370927ae49137d4ae/sha1)
  (MIT license)
- [MoonBit `moonbitlang/core/simd` package](https://mooncakes.io/docs/moonbitlang/core/simd)
- [SHAttered: SHA-1 is a shambles / collision research](https://shattered.it/)
  and [SHAmbles chosen-prefix collision research](https://sha-mbles.github.io/)

## Performance summary (CI snapshot)

All numbers below come from the GitHub Actions CI snapshot (four backends `native`, `wasm`, `wasm-gc`, `js` across Linux, macOS, and Windows; 36 cases per backend, `432` summaries per module). `SIMD/scalar` = `mean(own-scalar)/mean(own-simd)`; `best/ref` = `best-ours vs fastest comparison`. Ratios above 1 mean ours (or SIMD) is faster. Full 12-environment tables, unrounded statistics, and CV markers are in [`BENCHMARK.md`](BENCHMARK.md); complete JSON is in [`BENCHMARK-DATA.json`](BENCHMARK-DATA.json).

- **`hash_many` SIMD works well vs our scalar:** 4-lane `i32x4` multi-buffer compression gives `SIMD/scalar` per-OS medians around `3.0x` (Linux), `1.9x` (macOS), `1.6x` (Windows) on native and `~1.9-2.1x` on `wasm` across `batch-*`.
- **Single-stream SIMD is slower than our scalar:** `hash-*`/`stream-*` `SIMD/scalar` medians are `0.84` native and `0.69` `wasm` because schedule vectors spill to `wbuf` and rounds re-read 80 words via byte assembly (~320 byte loads/block). `simd=false` is the faster single-stream choice on `native`/`wasm`.
- **Vs `core` `crypto/sha1`:** `best-ours` trails `core` on Linux native (`hash-*` ~`0.25x` per-OS median) and macOS native (`~0.40x`), on `wasm` (`~0.41x`), and on `wasm-gc`/`js` (`~0.62-0.63x`); on `batch-*` `hash_many` gets close to parity (`best/ref` native median `0.84`, `wasm` `0.89`). **Windows native outlier:** `core` native is ~15-50x slower on Windows native than on Linux native or Windows `wasm` (`hash-1m` `core` mean `~49,229 us` vs `~1,016 us` Linux native / `~2,058 us` Windows `wasm`) due to non-SSSE3 scalar `i8x16_shuffle` lowering hitting `core`'s vector schedule; that inflates Windows native `best/ref` to `~16x` and is not a SIMD win.

- Snapshot provenance: one GitHub Actions `workflow_dispatch` run [51843987088](https://github.com/justjavac/moonbit-simd/actions/runs/51843987088) (`run_attempt = 1`, `source_commit = f2970cb37d17bfd21c502bb296fb1c834c8c6fe6`, `working_tree_dirty = false`). All three OS records inside this module share that single `run_id`, commit, and attempt and cover all four backends (`native`, `wasm`, `wasm-gc`, `js`) with all 36 cases each (`3 x 4 x 36 = 432` summaries; core runner calibrated batching with `runs = 10` batch samples). Across the 10 new modules each module's snapshot comes from its own single-library dispatch, so `run_id` differs across modules while `source_commit` and toolchain are shared: CI pinned immutable toolchain `1.0.0-rc3+db98f2bb1-nightly` (`moon 0.1.20261223`), Node `v24.24.0` on all three OSes. Runner CPUs: Linux `AMD EPYC 9V45 96-Core Processor`, macOS `Apple M1 (Virtual)` (`arm64`), Windows `AMD EPYC 9V74 80-Core Processor`. Median sample CV (`std_dev_pct`) per backend is native `1.70%`, `wasm` `4.74%`, `wasm-gc` `4.58%`, `js` `2.50%`; `177/432` summaries have CV >= 5% (native `39/108`, `wasm` `50/108`, `wasm-gc` `52/108`, `js` `36/108`). Upstream and comparison package versions, licenses, and adapter descriptions are recorded in the header and JSON of this module's report.
