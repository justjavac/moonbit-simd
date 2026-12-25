# justjavac/argon2

Argon2d, Argon2i, and Argon2id password hashing (RFC 9106, version `19` / `0x13`)
in 100% pure MoonBit, with a scalar `UInt64` BlaMka kernel and a portable `V128`
(`i64x2`) BlaMka block kernel on `native` and linear-memory `wasm`.

BLAKE2b-512 (for the initial hash `H0`) and variable-length BLAKE2b `H'`
(`blake2b_long`, for seed blocks and the final tag) are implemented locally in
pure MoonBit inside this package. Production code imports only
`moonbitlang/core/simd` and standard core builtins — no `justjavac/blake2`,
no C/C++/Rust sources, no FFI stubs, and no native libraries.

## Security and usage notes

- **Default variant:** `hash` defaults to `kind=Argon2id`, the hybrid variant
  recommended by RFC 9106 §4. `Argon2d` uses password-dependent addresses and is
  exposed to cache-timing side channels on shared hardware; `Argon2i` uses
  data-independent addresses throughout.
- **Salt:** must be at least `8` bytes (`ARGON2_MIN_SALT_LENGTH`, RFC 9106 §3.2
  minimum). RFC 9106 recommends **16 bytes or more** of fresh random salt per
  password. The function never generates salt for you.
- **Raw tags, not PHC strings:** `hash` returns raw tag `Bytes` of exact length
  `out_len` (default `32`). It does not emit or parse `$argon2id$v=19$m=...,t=...,p=...`
  PHC encoded strings, and does not include a constant-time password-verify
  helper. Callers storing tags should apply their own constant-time comparison
  and encode parameters/salt explicitly.
- **Parameter examples:** defaults (`memory=64` KiB, `passes=3`, `lanes=1`) and
  tiny memories such as `memory=8` KiB exist for convenience and testing. Real
  password storage should follow current OWASP / RFC 9106 §4 cost guidance and
  size memory to the deployment budget.
- **Version:** only version `19` (`0x13`, Argon2 v1.3) is implemented. Version
  `16` (`0x10`, which overwrites blocks instead of XORing on later passes) is not
  exposed.
- **No secret wiping flags:** caller password/secret views are borrowed
  read-only and never mutated or wiped. Internal memory arena, scratch blocks,
  seed buffers, and `H0` buffer are zeroed before `hash` returns on success.

## Algorithm and specification contract

### Initial hash `H0` and memory geometry

Given requested `memory` in KiB (`m`, where 1 KiB = 1024 bytes = 128 `UInt64`
words), `lanes` (`p`), `passes` (`t`), `out_len` (`T`), and `kind` code
(`0` for `Argon2d`, `1` for `Argon2i`, `2` for `Argon2id`):

1. `H0` is BLAKE2b with `digest_length = 64` over:
   `LE32(p) || LE32(T) || LE32(m) || LE32(t) || LE32(19) || LE32(type) ||
   LE32(|pwd|) || pwd || LE32(|salt|) || salt || LE32(|secret|) || secret ||
   LE32(|ad|) || ad`.
   **Crucially, `LE32(m)` in `H0` is the original requested `memory` before block
   rounding** — identical to upstream `argon2.c`/`core.c` `initial_hash`,
   mooncrypt `initial_digest`, and RustCrypto `initial_hash`.
2. Rounded memory blocks and per-lane geometry (computed after validation in
   `Int64`, matching upstream `argon2.c` and RFC 9106 §3.2):
   - `m' = 4 * p * floor(m / (4 * p))` (total 1 KiB memory blocks allocated).
   - `lane_length` (`q`) `= m' / p = 4 * floor(m / (4 * p))` (blocks per lane).
   - `segment_length` (`seg`) `= lane_length / 4` (blocks per slice; always an
     integer `>= 2` because `m >= 8 * p` is validated first).
3. First two blocks of each lane `l` (`0 <= l < p`) are `B[l][0] = H'(H0 || LE32(0) || LE32(l), 1024)`
   and `B[l][1] = H'(H0 || LE32(1) || LE32(l), 1024)`, interpreted as 128
   little-endian `u64` words.

### Block compression `G` and BlaMka `P`

`G(prev, ref)` computes `R = prev XOR ref` and `held = R XOR target` on passes
`pass >= 1` (version 19 rule) or `held = R` on pass `0`, applies the 16-word
BlaMka permutation `P` to the eight rows and then the eight column pairs of the
8x16 word matrix, and stores `target = permuted_R XOR held`. `P` uses BlaMka
`fBlaMka(x, y) = x + y + 2 * low32(x) * low32(y)` modulo `2^64` and `UInt64`
rotations by `32, 24, 16, 63` with no message words. This matches upstream
`ref.c` `fill_block` and `opt.c` SSE2 `fill_block` exactly.

### Passes, slices, lanes, and addressing

- Outer loops run in strict order `pass` (`0..passes`) -> `slice` (`0..4`) ->
  `lane` (`0..lanes`), and within each segment `index` runs from `starting_index`
  to `segment_length - 1`.
- **Parallelism structure (sequential lanes, SIMD inside each block):** lanes in
  the same slice are filled **sequentially lane-by-lane** (`lane` loop), not by
  parallel threads and not by spreading different lanes across `V128` lanes.
  Cross-lane reads are allowed only for blocks in *earlier* slices (or, on
  `pass > 0`, earlier-slice windows) and `index == 0` exclusions of the current
  slice — exactly the slice-barrier discipline enforced by threads in upstream
  `fill_memory_blocks_mt`. Consequently sequential `pass -> slice -> lane` order
  is byte-for-byte identical to upstream single-threaded `fill_memory_blocks_st`
  and multi-threaded execution with slice barriers, with zero thread overhead
  and determinism on all backends. SIMD acceleration instead vectorizes the
  BlaMka permutation *inside* each 1024-byte block (two `u64` words per `V128`
  lane), which is where over 99% of Argon2 CPU time is spent.
- `Argon2d`: `J_1` (low 32 bits) and `J_2` (high 32 bits) come from `prev_block[0]`.
- `Argon2i`: `pseudo_rand` comes from a 128-word `address_block` generated by two
  `G` compressions against an all-zero block of the `input_block` containing
  `v[0..5] = [pass, lane, slice, m' (rounded blocks!), passes, kind_code]` and
  counter `v[6]` starting at `0` per segment. Counter increments by `1` per
  `address_block` generation. On pass `0`, slice `0`, `starting_index = 2` and
  `next_addresses` is called once before the loop (so block indices `2..` read
  words `v[2..]` of address counter `1`), and again whenever `index % 128 == 0`
  (`index = 128, 256, ...`), reading `address_block[index % 128]`.
- `Argon2id`: data-independent (`Argon2i` rules) iff `pass == 0 && slice < 2`,
  otherwise data-dependent (`Argon2d` rules).
- Reference lane: `ref_lane = (pseudo_rand >> 32) % p`, forced to the current
  lane on `pass == 0 && slice == 0`. Reference index within the reference lane
  follows `index_alpha` (port of upstream `core.c`): `reference_area_size`
  excludes the immediately previous block (`index - 1` adjustment when
  `same_lane` and on slice 0), `J_1` maps via `rel = J_1^2 >> 32` and
  `area - 1 - (area * rel >> 32)`, and `start_position` is `0` on pass `0` or
  slice `3`, otherwise `(slice + 1) * segment_length`; the result is
  `(start_position + relative_position) % lane_length`.
- Final tag: `acc` is the XOR of block `lane_length - 1` from every lane;
  tag is `H'(LE128(acc_words), out_len)` (1024-byte little-endian serialization).

### Variable-length hash `H'` (`blake2b_long`)

Ported from upstream `blake2b.c` `blake2b_long` (and cross-checked against
RustCrypto `blake2b_long.rs` and mooncrypt `h_prime`):

- Prepend `LE32(out_len)` to the input message.
- `out_len <= 64`: run one unkeyed BLAKE2b instance initialized with parameter
  `digest_length = out_len` (parameter block word `h[0] ^= 0x01010000 ^ out_len`,
  **not** BLAKE2b-512 truncated to `out_len`). Both seed blocks (`out_len = 1024`)
  and short tags (`4..64`) use their exact parameter byte.
- `out_len > 64`: compute `V1 = BLAKE2b-512(LE32(out_len) || input)`, emit the
  first 32 bytes of `V1`, set `toproduce = out_len - 32`. While `toproduce > 64`,
  compute `V_{k+1} = BLAKE2b-512(V_k)`, emit its first 32 bytes, subtract `32`
  from `toproduce`. Finally compute BLAKE2b with parameter
  `digest_length = toproduce` (`33..64`) over `V_last` and emit all `toproduce`
  bytes. Total emitted bytes equal exactly `out_len`.

## Installation and imports

Add from Mooncakes to a consuming module:

```sh
moon add justjavac/argon2
```

Import `"justjavac/argon2"` in the consuming package's `moon.pkg` (default alias
`@argon2`):

```mbt nocheck
import {
  "justjavac/argon2",
}
```

Consumers do **not** need to enable experimental packages: this package imports
`moonbitlang/core/simd` internally and declares
`"allow-experimental-packages": [ "moonbitlang/core/simd" ]` locally. The
experimental `simd` package never appears in `pkg.generated.mbti`.

## Public API

Exact public interface from `pkg.generated.mbti` (all functions and types are in
package root `justjavac/argon2`, imported as `@argon2`):

| Declaration | Source signature / variants | Behavior |
| --- | --- | --- |
| `Argon2Kind` | `pub(all) enum Argon2Kind { Argon2d; Argon2i; Argon2id }` deriving `Eq, Debug` | Variant selector (`type` codes `0`, `1`, `2` respectively in `H0` and address blocks) |
| `Argon2Error` | `pub(all) suberror Argon2Error` deriving `Eq, Debug`, `Show` impl and `to_string()` method | Raised on invalid parameters before arena allocation or input byte reads |
| `hash` | `pub fn hash(password : BytesView, salt : BytesView, kind~ : Argon2Kind = Argon2id, memory~ : Int = 64, passes~ : Int = 3, lanes~ : Int = 1, out_len~ : Int = 32, secret~ : BytesView = b"", ad~ : BytesView = b"", simd~ : Bool = true) -> Bytes raise Argon2Error` | One-shot derivation returning fresh exact `out_len` `Bytes` tag (`.mbti` prints `Int` as `Int32` and optional labeled args with `?`) |

`Argon2Error` variants and `Show`/`to_string` formatting:

- `InvalidMemory(memory~ : Int32)` — message `argon2: invalid memory ...`
- `InvalidPasses(passes~ : Int32)` — message `argon2: invalid passes ...`
- `InvalidLanes(lanes~ : Int32)` — message `argon2: invalid lanes ...`
- `InvalidSaltLength(length~ : Int32)` — message `argon2: invalid salt length ...`
- `InvalidOutputLength(length~ : Int32)` — message `argon2: invalid output length ...`

`Argon2Kind` and `Argon2Error` are the only public types; there are no public
mutable structs or opaque handles (`.mbti` exposes no public struct fields).

### `hash` parameters and defaults

- `password : BytesView` (positional): password bytes. Empty (`0` bytes) is valid
  per upstream `ARGON2_MIN_PWD_LENGTH = 0` and mooncrypt.
- `salt : BytesView` (positional): salt bytes, length must be `>= 8`.
- `kind~ : Argon2Kind = Argon2id`: variant (`Argon2d`, `Argon2i`, `Argon2id`).
- `memory~ : Int = 64`: requested memory cost in KiB (1024-byte blocks), valid
  range `8 * lanes <= memory <= 1048576` (1 GiB cap). Rounded arena blocks are
  `m' = 4 * lanes * floor(memory / (4 * lanes))` KiB.
- `passes~ : Int = 3`: iteration count `t`, valid range `1..=16777216` (`2^24`).
  `16777216` is a defensive upper bound; upstream C only caps at `2^32 - 1`.
- `lanes~ : Int = 1`: parallelism `p`, valid range `1..=16777215` (`2^24 - 1`).
  Combined with the 1 GiB memory cap and `memory >= 8 * lanes`, lanes above
  `131072` (`1048576 / 8`) cannot fit in the 1 GiB arena cap, so they fail the
  `memory` check (`InvalidMemory`) after passing the `lanes` range check.
- `out_len~ : Int = 32`: tag byte length, valid range `4..=16777216` (16 MiB cap;
  `4` is RFC 9106 / upstream `ARGON2_MIN_OUTLEN`).
- `secret~ : BytesView = b""`: optional pepper/secret key bytes (`0` bytes and
  non-empty both supported and hashed with a `LE32` length prefix).
- `ad~ : BytesView = b""`: optional associated data bytes (`0` bytes and
  non-empty both supported and hashed with a `LE32` length prefix).
- `simd~ : Bool = true`: vector kernel request on supported backends (see
  dispatch matrix below).

## Examples

One-shot derivation and deterministic parity between kernels (checked examples
also live in `README.mbt.md` and `api.mbt` doc comments):

```mbt nocheck
let password = b"correct horse battery staple"
let salt = b"0123456789abcdef" // 16 random bytes in production

let tag_simd = try! @argon2.hash(password, salt) // Argon2id, m=64 KiB, t=3, p=1, 32-byte tag
let tag_scalar = try! @argon2.hash(password, salt, simd=false)
assert_eq(tag_simd, tag_scalar)
assert_eq(tag_simd.length(), 32)

// Variant, pepper (`secret`), associated data (`ad`), and long tag (`out_len > 64`):
let long_tag = try! @argon2.hash(
  password,
  salt,
  kind=@argon2.Argon2id,
  memory=100, // non-multiple of 4*lanes for lanes=3: rounds arena to 96 blocks
  passes=2,
  lanes=3,
  out_len=65, // exercises the `out_len > 64` H' chaining branch
  secret=b"server-pepper",
  ad=b"user:42",
)
assert_eq(long_tag.length(), 65)
```

Error handling (compare with `==`/`assert_eq` or match variants as
`@argon2.InvalidMemory`, etc.):

```mbt nocheck
let result = try @argon2.hash(b"pw", b"short", memory=32, passes=2) catch {
  @argon2.InvalidSaltLength(length=l) => "bad salt length \{l}"
  err => "other argon2 error: \{err.to_string()}"
} noraise {
  tag => "ok: \{tag.length()} bytes"
}
assert_eq(result, "bad salt length 5")
```

## State, ownership, and aliasing semantics

- **Stateless one-shot API:** `hash` creates no long-lived object and exposes no
  mutable state handle. There is no streaming writer or incremental digest
  type; `password`, `salt`, `secret`, and `ad` are streamed directly into the
  scalar BLAKE2b `H0` hasher via their views without concatenating them into an
  intermediate buffer.
- **Borrowing and non-retention:** all four `BytesView` inputs are borrowed
  read-only for the duration of `hash` only. Their `.data()` backing `Bytes` and
  `.start_offset()` are honored (`start_offset` is never double-added; unaligned
  offsets such as `1, 3, 7, 15, 31` are safe). Views are never stored, retained,
  or mutated, and neighboring bytes outside each view are never read.
- **Fresh return buffer:** the returned tag is a newly allocated `FixedArray[Byte]`
  of exactly `out_len` bytes reinterpreted as `Bytes`. Two calls with identical
  arguments return equal but distinct (`physical_equal == false`) `Bytes` values.
  Mutating caller-owned backing storage after `hash` returns cannot change any
  previously returned tag, and cannot affect future calls unless those future
  calls observe the changed input bytes.
- **Input non-mutation and non-aliasing:** `hash` never writes to caller views and
  never returns `Bytes` backed by caller input storage.
- **Internal arena lifetime and wiping:** the memory arena (`(m' + 3) * 64`
  `V128` vectors on the SIMD path or `(m' + 3) * 128` `UInt64` words on the scalar
  path) plus three extra blocks (zero block, input counter block, address block)
  are allocated once per `hash` call. Permutation scratch (`work`) and BLAKE2b
  chaining buffers are also allocated once per call — **zero heap allocations
  occur per block or inside the permutation/segment block loops**. Before `hash`
  returns normally, the arena, scratch arrays, 1024-byte serialization buffer,
  and 72-byte `H0` seed buffer are overwritten with zeros. Compiler or GC
  behavior means callers must still treat `Bytes` inputs as ordinary immutable
  memory; wiping applies to internal buffers only.

## Error semantics and validation order

Validation runs **before** computing `m'`, before allocating the arena or any
output buffer, and before reading any byte of `password`, `salt`, `secret`, or
`ad` (only `salt.length()` is inspected, at the final step). All `8 * lanes` and
block count multiplications run in `Int64` first so hostile `Int` inputs never
overflow `Int32` silently.

Exact validation precedence (first failing check raises; later checks do not run):

| Order | Check | Raised variant (`Eq` payload) |
| --- | --- | --- |
| 1 | `lanes < 1` or `lanes > 16777215` (`0xFFFFFF`, RFC `2^24 - 1`) | `InvalidLanes(lanes=lanes)` |
| 2 | `passes < 1` or `passes > 16777216` | `InvalidPasses(passes=passes)` |
| 3 | `out_len < 4` or `out_len > 16777216` | `InvalidOutputLength(length=out_len)` |
| 4 | `memory < 8 * lanes` (`Int64` product) or `memory > 1048576` KiB (or `memory < 0`) | `InvalidMemory(memory=memory)` |
| 5 | `salt.length() < 8` | `InvalidSaltLength(length=salt.length())` |

Notes and deliberate contract choices:

- **Memory below `8 * lanes` raises instead of clamping:** upstream C
  `argon2_ctx` also has a post-validation clamp to `8*lanes`, which is dead code
  for validated inputs because `validate_inputs` rejects `m_cost < 8*lanes`.
  Mooncrypt `Params::new` likewise aborts on `memory < 8*lanes`. Ours raises
  `InvalidMemory` cleanly as a typed error rather than clamping or aborting.
- **Salt minimum 8 bytes:** upstream `validate_inputs` enforces
  `ARGON2_MIN_SALT_LENGTH = 8` (RFC 9106 §3.2). Mooncrypt `key` does not enforce
  a minimum salt length (it accepts `< 8` bytes). Our module therefore differs
  from mooncrypt only on salts shorter than 8 bytes: ours raises
  `InvalidSaltLength`, mooncrypt hashes them. All cross-checks and benchmarks
  use salt `>= 8` bytes where both implementations accept and must agree.
- **Pass and output caps:** upstream `uint32_t` parameter maximums are looser
  (`2^32 - 1`); we cap `passes` at `16777216`, `out_len` at `16777216` bytes, and
  `memory` at `1048576` KiB (1 GiB) so hostile `Int` arguments can never wrap
  `Int32` arena-size calculations or force unbounded allocations. Tests assert
  `memory=2_000_000_000` raises `InvalidMemory` immediately without OOM.
- **Vs mooncrypt error behavior:** mooncrypt aborts (panics) on invalid params;
  ours raises `Argon2Error` which callers can `catch`. On all mutually valid
  inputs both compute identical tags (cross-checked on CI across all 4 backends).

## SIMD kernel design and native SSSE3 avoidance

### Vector `fill_block` (`compress_simd`)

`argon2/simd_block.mbt` ports `opt.c` SSE2 `fill_block` and `blamka-round-opt.h`:

- A 1024-byte block is 64 `V128` vectors; vector `k` holds words `(2k, 2k+1)` in
  `i64x2` lanes `(0, 1)`. Arena is `FixedArray[V128]` (64 vectors per block).
- `compress_simd` computes `work[i] = prev[i] ^ ref[i]` and
  `work[64 + i] = held` for `i in 0..64` into a preallocated 128-vector scratch
  array, permutes `work[0..64]` with eight row calls `permute16_simd(work, 8*i, 1)`
  and eight column-group calls `permute16_simd(work, i, 8)` (exact `opt.c` slot
  indices), and writes `mem[target + i] = work[i] ^ work[64 + i]` at the end.
  Because every `prev`/`ref`/`target` read happens before any `target` write,
  `target` aliasing `ref` (used in `next_addresses` second pass) is completely safe.
- `permute16_simd` runs two `G` columns per lane pair on local `let mut` `V128`
  variables (8 registers `a_a, a_b, b_a, b_b, c_a, c_b, d_a, d_b` = word pairs
  `[w0,w1]`, `[w2,w3]`, `[w4,w5]`, `[w6,w7]`, `[w8,w9]`, `[w10,w11]`, `[w12,w13]`,
  `[w14,w15]`). After column mixing, diagonal inputs are paired via `align64x2_simd`
  and `c` register bindings swap (equivalent to SSE2 `DIAGONALIZE`); after diagonal
  mixing, inverse `align64x2_simd` pairs restore canonical `[2k, 2k+1]` slots.
  Only `V128` local variables and `unsafe_get`/`unsafe_set` on preallocated arrays
  are used — no tuple returns, no closures, zero heap allocation.

### BlaMka multiply and rotations (SSE2 baseline, zero SSSE3 on native)

- `fBlaMka` low-32 multiply: `blamka_v(x, y)` masks `x` and `y` with
  `i64x2` splat `0xFFFFFFFF` (`v128.and`), multiplies with `@simd.i64x2_mul`, and
  computes `x + y + (z + z)`. Since both masked 64-bit lane values are `< 2^32`,
  their 64-bit product is exact (`< 2^64`) and equals `low32(x) * low32(y)`
  directly in each `i64` lane — no cross-lane packing needed.
  Lowering from toolchain `moonbit_simd.h`:
  - On `native` x86_64 SSE2: `moonbit_simd_i64x2_mul` expands to `_mm_mul_epu32`
    (`pmuludq`, which already multiplies 32-bit even slots 0 and 2 of each vector),
    `_mm_srli_epi64` (`psrlq`), `_mm_add_epi64` (`paddq`), `_mm_slli_epi64` (`psllq`).
    Because the inputs are pre-masked to 32 bits, the shifted high halves are zero
    and cross-product terms are mathematically zero (and fold away under
    optimization). No `i32x4_mul` (`pmulld`, SSE4.1) and no `i64` scalar fallback.
  - On `wasm`: single native Wasm SIMD128 `i64x2.mul` opcode.
  - On ARM64 macOS `native`: core's portable NEON `uint64x2` sequence (`vmlal_u32`
    etc.) — pure vector intrinsics, no FFI or CPU feature check needed.
- Rotations (`rotr32_v`, `rotr24_v`, `rotr16_v`, `rotr63_v`) use
  `i64x2_shr_u` + `i64x2_shl` + `v128_or_` with shift amounts in `1..63` (`32/32`,
  `24/40`, `16/48`, `63/1`) — SSE2 `psrlq`/`psllq`/`por` and Wasm `i64x2.shr_u`/`shl`/`v128.or`.
- **`i8x16_shuffle` never runs on native:** diagonal word pairing `align64x2_simd`
  has two `#cfg` definitions:
  - `native`: `i64x2_extract_lane` + `i64x2_splat` + `i64x2_replace_lane` —
    pure SSE2 XMM register moves (`movq`, `unpckhpd`, `movlhps`/`unpcklpd`), with
    no `pshufb`, no `pshufb` scalar fallback, and no stack scratch arrays.
  - `wasm`: single `@simd.i8x16_shuffle(x, y, 8..23)` which lowers to one Wasm
    `i8x16.shuffle` instruction (Wasm SIMD128 always includes byte shuffle).
- No CPU feature detection is required because the kernel uses only baseline
  SIMD (`SSE2` on x86_64, NEON on ARM64, Wasm SIMD128 on `wasm`).

## Backend and `simd` dispatch matrix

`H0` (BLAKE2b-512) and `H'` (`blake2b_long` BLAKE2b) always use the local scalar
BLAKE2b implementation on all backends and both `simd` settings (they run only
`2 * lanes + 1` times per call on small fixed-size inputs, so vectorizing them
does not pay). `simd` selects the Argon2 memory block `G` / `fill_block` kernel
(including address-block generation) as follows:

| Target backend | `simd=false` | `simd=true` | Vector block threshold | Short-input scalar cutoff |
| --- | --- | --- | --- | --- |
| `native` (Windows MSVC, Linux x86_64, macOS ARM64) | Scalar `UInt64` BlaMka (`compress_scalar`) for all blocks | `V128` `i64x2` BlaMka (`compress_simd`) for **all** memory and address blocks | `0` extra blocks (every filled block vectorizes) | None — minimum valid `m = 8*p` KiB already fills full 1024-byte vector blocks |
| `wasm` (linear-memory WebAssembly SIMD128) | Scalar `UInt64` BlaMka for all blocks | `V128` `i64x2` BlaMka (`compress_simd`) for **all** memory and address blocks | `0` extra blocks | None |
| `wasm-gc` | Scalar `UInt64` BlaMka | Scalar fallback (scalar `UInt64` BlaMka; `simd_block.mbt`/`driver_simd.mbt` excluded via `moon.pkg` `targets`) | n/a | n/a |
| `js` | Scalar `UInt64` BlaMka | Scalar fallback (scalar `UInt64` BlaMka; `UInt64` lowers to JS `BigInt`) | n/a | n/a |

All four backends and both `simd` values produce **identical** tag bytes.
SIMD-only files (`simd_block.mbt`, `driver_simd.mbt`) are restricted to
`["native", "wasm"]` via `moon.pkg` `options(targets: ...)` and guarded with
`#cfg` attributes so `wasm-gc` and `js` builds contain only scalar code and
compile with `--deny-warn` (including `-unused` checks).

## Bounds, alignment, and overflow safety

- **Arena and scratch indexing:** all hot loops use `FixedArray` `unsafe_get` /
  `unsafe_set` under explicit, documented index invariants:
  - `permute16_simd` callers pass `(base, stride)` = `(8*i, 1)` or `(i, 8)` for
    `i` in `0..8` on arrays of length `>= 64`, so `0 <= base + 7*stride < length`
    and intermediate offsets `base + k*stride` for `k` in `0..8` all lie inside
    the same 8-slot group (`0..64` within `work[0..64]`; column groups touch
    indices `i + 56` max `63 < 128`). `scalar_perm_row`/`scalar_perm_col` index
    `work` words `0..128` only (`2*col + 16*(p>>1) + (p&1)` max `127`).
  - `compress_scalar` and `compress_simd` block bases are multiples of `128`
    (words) or `64` (vectors) for block indices in `0..=blocks + 2` and arena
    length is `(blocks + 3) * block_width`, so every `base + offset` access lies
    strictly inside `mem` and every scratch index lies in `0..256` / `0..128`.
  - `blake2b_sigma` accesses are `r*16 + 0..15` for `r` in `0..<12` (`0..191`
    inside 192-entry table); message indices `sigma` values are `0..15` into
    16-word `m`; BLAKE2b state `v` indices are `0..15`.
- **View-bounded input reads:** caller `BytesView` bytes are read only inside
  `blake2b_write_view` (`v.data()` with `start = v.start_offset()`, `len = v.length()`),
  never beyond `start_offset + length` and never past backing `Bytes.length()`.
- **Alignment:** `v128_load` is called only on our private 1024-byte aligned-length
  `FixedArray[Byte]` `seed_bytes` at byte offsets `i * 16` (`i` in `0..<64`, so
  `offset + 16 <= 1024`). On native it maps to unaligned `_mm_loadu_si128`, so no
  alignment assumption is made. 64-bit scalar word loads from `Bytes`
  (`load_u64_le_bytes`) assemble from two `unsafe_read_uint32_le` reads rather
  than casting arbitrary byte pointers to `uint64_t*`, avoiding C alignment UB
  on unaligned offsets. 32-bit little-endian shifts (`UInt64` shifts by `32, 40, 48, 1`)
  never shift by `64`.
- **Overflow checks before allocation:** `validate_params` checks `lanes`,
  `passes`, `out_len`, then `memory` in `Int64` (`memory64 < 8L * lanes64` or
  `memory64 > 1048576`), before `geometry_of` computes `m'`. Arena element count
  `(m' + 3) * 128 <= (1048576 + 3) * 128 = 134218112` fits `Int32` (`Int`) with
  wide margin.

## Limits and non-goals

- Only version `19` (`0x13`); no Argon2 v1.0 (`0x10`) and no `argon2d` with custom
  version flags.
- Raw tag `Bytes` output only; no PHC `$argon2...` string encoding/decoding or
  password-verification API.
- Single-threaded execution (no OS threads spawned; `lanes` controls Argon2 lane
  layout, not host thread count).
- Upper bounds: `lanes <= 16777215` (`memory` cap effectively limits to
  `131072`), `memory <= 1048576` KiB (1 GiB), `passes <= 16777216`,
  `out_len <= 16777216` bytes. Input view lengths are `Int` (`Int32`) so password,
  salt, secret, and ad byte lengths automatically fit `UInt32` length fields in `H0`.
- Timing side channels: scalar and SIMD paths both follow RFC 9106 addressing
  rules (`Argon2i` and the first half of `Argon2id` pass 0 use data-independent
  address generation; `Argon2d` and the rest of `Argon2id` read memory in a
  password-dependent order, which is inherent to the algorithm).

## Tests and CI benchmarking

All MoonBit unit tests, doc examples, and benchmarks run on GitHub Actions CI
(they are not executed on the local development machine).

Module test coverage (`argon2/`):

- **Official ground truth:** all three RFC 9106 §5 vectors (`Argon2d`, `Argon2i`,
  `Argon2id` with `32*0x01` password, `16*0x02` salt, `8*0x03` secret, `12*0x04`
  ad, `m=32`, `t=3`, `p=4`), four upstream `test.c` version 19 KATs with
  `m = 256` KiB (`m_exp = 8`, `Argon2i`/`Argon2id`, `p = 1` and `2`, `t = 2` —
  multi-MiB `m_exp = 16/18` cases from `test.c` are intentionally excluded to
  keep JS tests fast), and additional small reference vectors. All KAT hex
  strings were extracted programmatically or generated and cross-verified with
  a pure Python `hashlib.blake2b` + `ref.c` oracle and an independent Python
  reference script (`0` mismatches). All `*_test.mbt` / non-bench test cases use
  `memory <= 256` KiB (and typically `8..64` KiB).
- **112 custom Python oracle vectors** across `Argon2d`/`i`/`id`, `m` from `8` to
  `256` KiB including non-multiples of `4*lanes` (`25`, `33`, `36`, `37`, `100`,
  etc.), `lanes` in `1..8`, `passes` in `1..4`, `out_len` covering `4`, `16`,
  `31`, `32`, `33`, `63`, `64`, `65`, `96`, `97`, `128`, `200`, `1024` (both `H'`
  branches and multi-round chaining), empty and non-empty passwords, minimum
  `8`-byte salts, non-empty `secret` and `ad`, unaligned subview offsets, and both
  `simd=false` and `simd=true`.
- **Rounding convention:** `m = 100` vs `m = 96` at `lanes = 3` (same `m' = 96`
  arena blocks, different requested `m` in `H0`) pinned against oracle hex.
- **Kernel whitebox tests (`kernels_wbtest.mbt`):** BLAKE2b streaming against
  `hashlib.blake2b` digests at block boundaries (`0`, `128`, `129`, `300` bytes)
  and variable digest sizes (`20`, `32`, `64`), `H'` direct vectors at
  `4, 32, 64, 65, 96, 97, 128, 1024` bytes, scalar block compression against a
  Python `fill_block` oracle digest (with and without `with_xor` and canary block
  checks), `index_alpha` range/window sweeps, and (`#cfg` native/wasm) direct
  `compress_simd` vs `compress_scalar` parity on random/extreme `UInt64` states
  including aliasing and `permute16_simd` slot-layout parity.
- **Errors and ownership (`argon2_test.mbt`):** exact `Argon2Error` variants and
  payloads, `Show`/`to_string`, full precedence chain pairs, hostile overflow
  values without allocation, inclusive max bounds reaching salt check before
  allocation, salt lengths `0..7` rejected and `8` accepted, canary bytes
  around unaligned views (canary bytes verified unchanged), non-mutation,
  non-aliasing, and no view retention.

Benchmark adapter (`benchmarks/argon2/`):

- Labels `["own-scalar", "own-simd", "mooncrypt"]`; 12 fixed `(workload, size, param)`
  shapes x 3 labels = 36 unique case names `"{workload}:{label}:{size}:{param}"`
  matching `scripts/benchmark.mbtx` and `scripts/benchmark_report.mbtx` inventory.
- `mooncrypt` calls `moonbitstack/mooncrypt/kdf/argon2@0.5.2` `key` non-raising API
  (`Params::new(memory~, passes~, lanes~)`, `out_len=32`, empty `secret`/`ad`).
- Every timed call is a fresh public derivation including `H0`, arena
  allocation, passes, and `H'` finalization (symmetric across all three labels).
- Fixed deterministic inputs: 32-byte password `bytes(i => (37*i + 11) & 0xFF)`
  and 16-byte salt `bytes(i => (53*i + 29) & 0xFF)`. Expected 32-byte tags are
  pinned in `verify()` against offline Python oracle hex (also cross-checked
  against mooncrypt's Python reference offline) and checked across all three
  labels outside timing. `verify()` never runs inside `bench.bench`.
- Set `ARGON2_BENCHMARK_REVERSE=1` to iterate cases in reverse order (names
  unchanged). Exactly one `test "bench ..." (bench : @bench.T)` prints
  `BENCHMARK_RESULTS` once from `bench.dump_summaries()`.
- `benchmarks/argon2/crosscheck_wbtest.mbt` cross-checks ours (`simd=false` and
  `simd=true`) against mooncrypt `key` on CI across all 4 backends for multiples
  and non-multiples of `4*lanes` (`memory=100, lanes=3`, `25/3`, `37/2`, etc.),
  `lanes` `1..5`, `out_len` `{4, 16, 32, 48, 63, 64, 65, 66, 95, 96, 97, 128, 256}`
  plus boundary widths, non-empty `secret`/`ad`, unaligned views, and official
  RFC 9106 KAT hex anchors.

CI (not local runs) publishes the verified three-OS (`linux`, `windows`,
`macos`) by four-backend (`native`, `wasm`, `wasm-gc`, `js`) benchmark snapshot
into `BENCHMARK.md` (kept as parent's placeholder here until CI data lands).
No benchmark timings or local pass counts are claimed in this README.

## References

- RFC 9106 — Argon2 Memory-Hard Function for Password Hashing and Proof-of-Work Applications:
  <https://www.rfc-editor.org/rfc/rfc9106.html>
- Upstream reference implementation `phc-winner-argon2` (commit `f57e61e19229e23c4445b85494dbf7c07de721cb`,
  CC0-1.0 OR Apache-2.0 upstream options; CC0-1.0 selected):
  <https://github.com/P-H-C/phc-winner-argon2>
- BLAKE2b specification (RFC 7693): <https://www.rfc-editor.org/rfc/rfc7693.html>
- mooncrypt Argon2 comparator (`moonbitstack/mooncrypt/kdf/argon2`, Apache-2.0):
  <https://mooncakes.io/docs/moonbitstack/mooncrypt>
- RustCrypto `argon2` crate (`0.5.3`, MIT OR Apache-2.0, cross-reference for
  `blake2b_long` and block layout): <https://crates.io/crates/argon2>
- Repository agent and benchmark guides: `../AGENTS.md`, `BENCHMARK.md`,
  `NOTICE`, `LICENSE` (MIT), `LICENSE-CC0`, `LICENSE-UPSTREAM`.

## Performance summary (CI snapshot)

All numbers below come from the GitHub Actions CI snapshot (four backends `native`, `wasm`, `wasm-gc`, `js` across Linux, macOS, and Windows; 36 cases per backend, `432` summaries per module). `SIMD/scalar` = `mean(own-scalar)/mean(own-simd)`; `best/ref` = `best-ours vs fastest comparison`. Ratios above 1 mean ours (or SIMD) is faster. Full 12-environment tables, unrounded statistics, and CV markers are in [`BENCHMARK.md`](BENCHMARK.md); complete JSON is in [`BENCHMARK-DATA.json`](BENCHMARK-DATA.json).

- **Wins vs `mooncrypt` at benchmark sizes (`m = 32-128 KiB`):** `best/ref` medians are `2.02x` native, `4.13x` `wasm`, `1.52x` `wasm-gc`, and **`1.21x` on `js` (weakest)** (BigInt `UInt64` on both sides limits JS margin).
- **Weak SIMD on native:** V128 BlaMka inside each 1 KiB block has `SIMD/scalar` median `0.82` on native (`0.69-0.93` range; per-OS `[0.95, 0.81, 0.75]`), so `own-scalar` is the `best-ours` winner on native (`sc/ref` `2.02` vs `simd/ref` `1.81`). On `wasm` SIMD gain is modest (`1.08`).
- **Cause:** SIMD only vectorizes BlaMka inside blocks (lanes sequential per slice); scalar `H0`/`H'` BLAKE2b, address generation, `index_alpha`, and arena allocation are unvectorized and significant at `32-128 KiB` arena sizes, and V128 rotates/lane permutes lose to scalar `ror` registers.

- Snapshot provenance: one GitHub Actions `workflow_dispatch` run [51840866918](https://github.com/justjavac/moonbit-simd/actions/runs/51840866918) (`run_attempt = 1`, `source_commit = f2970cb37d17bfd21c502bb296fb1c834c8c6fe6`, `working_tree_dirty = false`). All three OS records inside this module share that single `run_id`, commit, and attempt and cover all four backends (`native`, `wasm`, `wasm-gc`, `js`) with all 36 cases each (`3 x 4 x 36 = 432` summaries; core runner calibrated batching with `runs = 10` batch samples). Across the 10 new modules each module's snapshot comes from its own single-library dispatch, so `run_id` differs across modules while `source_commit` and toolchain are shared: CI pinned immutable toolchain `1.0.0-rc3+db98f2bb1-nightly` (`moon 0.1.20261223`), Node `v24.24.0` on all three OSes. Runner CPUs: Linux `AMD EPYC 9V74 80-Core Processor`, macOS `Apple M1 (Virtual)` (`arm64`), Windows `AMD EPYC 9V74 80-Core Processor`. Median sample CV (`std_dev_pct`) per backend is native `0.65%`, `wasm` `3.28%`, `wasm-gc` `4.81%`, `js` `1.86%`; `144/432` summaries have CV >= 5% (native `30/108`, `wasm` `37/108`, `wasm-gc` `52/108`, `js` `25/108`). Upstream and comparison package versions, licenses, and adapter descriptions are recorded in the header and JSON of this module's report.
