# justjavac/md5

Pure MoonBit RFC 1321 MD5 hashing (64-byte blocks, 64 rounds in four 16-step
rounds, 16-byte digest, 64-bit little-endian bit-length padding) with incremental
streaming state, non-consuming `digest()`, deep `copy()`, and 4-lane `V128`
multi-buffer parallel batch hashing on `native` and `wasm`. Production code is
pure MoonBit: no C/C++ or Rust code, assembly, FFI, native stubs, or third-party
runtime dependencies, and production hashing never delegates to core
`moonbitlang/core/crypto/md5`.

> **Security warning**: MD5 is cryptographically broken. Practical collisions
> and chosen-prefix collisions exist. Use MD5 only for legacy interoperability
> (non-adversarial checksums, HTTP ETags, `Content-MD5` in trusted legacy flows,
> deterministic non-security fingerprints). Never use it for passwords,
> digital signatures, TLS certificate or session integrity, or any security
> boundary where an attacker can craft collisions.

## Upstream, license, and scope

The 4-lane `V128` multi-buffer SIMD kernel and round structure are adapted from
**`ashbob999/md5-simd`** (MIT):

- Repository: <https://github.com/ashbob999/md5-simd>
- Revision: `2291327a58d2cc3de3ac546bb80df9c2d78c4718` (`0.1.0-commit.2291327a`)
- Upstream license: **MIT**, `Copyright (c) 2021-2023 https://github.com/ashbob999`
  (full license text in `LICENSE-MIT`; attribution and details in `NOTICE`).
  Original MoonBit code and single-stream RFC 1321 implementation are MIT under
  `LICENSE` (`Copyright (c) 2026 justjavac`).
- Algorithm specification: R. Rivest, "The MD5 Message-Digest Algorithm", RFC 1321
  (<https://www.rfc-editor.org/rfc/rfc1321>) — 64-byte blocks, initial chaining
  words `0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476`, round constants
  `T[i] = floor(2^32 * abs(sin(i+1)))` (verified offline in Python against the
  sine formula and upstream `k[64]`), little-endian input/output words, and
  `0x80` + zero + 64-bit little-endian bit-length padding.

Upstream files adapted (upstream repository sources `md5-simd.h`, `md5-simd.cpp`,
`simd-functions.h` in the 128-bit SSE configuration `HASH_COUNT = 4`):

- `md5-simd.cpp` `MD5_SIMD::transform` and `F`/`G`/`H`/`I`: all 64 unrolled round
  steps, register rotation pattern, message word schedule (`i`, `(5i+1)%16`,
  `(3i+5)%16`, `7i%16`), rotation amounts (`7,12,17,22`, `5,9,14,20`, `4,11,16,23`,
  `6,10,15,21` groups), boolean identities, and feed-forward (`md5/simd.mbt`;
  shared scalar `UInt32` rounds in `md5/scalar.mbt`).
- `md5-simd.h` `state[4]` and `r[]`/`k[]`, `md5-simd.cpp` `decode`/`transpose`:
  lane-per-message vertical layout — lane `l` of every SIMD vector belongs to
  message `l` of a 4-message group — and lane-to-16-byte-digest mapping.

Intentional differences from upstream C++ and scope exclusions:

- **No equal-length restriction**: upstream `calculate<..., true>` throws when
  inputs do not share padded chunk counts (`check_lengths` -> `runtime_error`)
  and copies inputs into heap `input_buffers`. Here `hash_many` is non-raising and
  handles arbitrary unequal message lengths (including empty messages) by
  staging padded blocks per lane and applying masked feed-forward so finished
  lanes keep their exact chaining state.
- **No gather, SSE float transpose, or pointer casts**: upstream uses SSE4.1/AVX2
  `_i32gather_epi32` and float `unpack`/`movelh`/`movehl` `transpose`. This port
  uses only portable `V128` `i32x4` arithmetic/bitwise/shift ops, bounded scratch
  + `v128_load`, and literal-index `i32x4_extract_lane`.
- **Single-stream scalar policy**: upstream vectorizes across streams only; we
  also run `hash` and `Hasher` scalar on every backend because one MD5 message
  chains serially over blocks and its schedule is a pure input-word permutation
  (no cross-block recurrence like SHA-256's `sigma` schedule to amortize with SIMD).
- Out of scope: upstream AVX2 `USE_256_BITS` 8-lane mode (`HASH_COUNT = 8`), AVX2
  gathers, architecture-specific intrinsics/assembly, HMAC-MD5, hex/base64 digest
  string helpers (API returns `Bytes`), keyed authentication, and multithreading.
  Comparison against `moonbitlang/core/crypto/md5` lives only in `for "test"`
  differential tests and the development-only `benchmarks/` workspace.

## Installation and imports

```text
moon add justjavac/md5
```

In a package's `moon.pkg`:

```text
import {
  "justjavac/md5",
}
```

All public signatures use only core types (`BytesView`, `Bytes`, `Array`, `Bool`,
`Unit`), so consumers do not need to import `moonbitlang/core/simd` or enable
experimental packages themselves. This module's own `moon.pkg` imports
`moonbitlang/core/simd` with `allow-experimental-packages` for its internal
4-lane kernel and suppresses the experimental-unused-package alert for targets
where SIMD is compiled out. The root package alias is `@md5`.

## Public API

All public functions are **non-raising** and the module defines **no error
types** (`// Errors` is empty in `pkg.generated.mbti`). Exact signatures:

| Declaration | Signature | Semantics |
| --- | --- | --- |
| `hash` | `pub fn hash(input : BytesView, simd~ : Bool = true) -> Bytes` | One-shot RFC 1321 MD5 of the view bytes; returns a fresh 16-byte `Bytes` in little-endian word order. Never mutates or retains `input`. |
| `hash_many` | `pub fn hash_many(inputs : Array[BytesView], simd~ : Bool = true) -> Array[Bytes]` | Fresh `Array[Bytes]` of `inputs.length()` fresh, mutually non-aliasing 16-byte digests in input order (`[]` -> fresh `[]`). `result[j] == hash(inputs[j])` for every `j`, for arbitrary per-message lengths and view offsets. |
| `Hasher::new` | `pub fn Hasher::new(simd~ : Bool = true) -> Hasher` | Fresh hasher with RFC 1321 IV, zeroed 64-byte block buffer, `used = 0`, zero byte count, and stored `simd`. |
| `Hasher::write` | `pub fn Hasher::write(self : Hasher, data : BytesView) -> Unit` | Appends all `data` bytes in place; buffers `< 64` tail bytes and compresses full blocks immediately. 0-byte writes are no-ops. Never retains `data`. |
| `Hasher::digest` | `pub fn Hasher::digest(self : Hasher) -> Bytes` | Non-consuming fresh 16-byte digest computed on a copied chaining state and local padding block; receiver is unchanged. |
| `Hasher::reset` | `pub fn Hasher::reset(self : Hasher) -> Unit` | Restores IV, `used = 0`, and zero byte count, preserving the `simd` flag. |
| `Hasher::copy` | `pub fn Hasher::copy(self : Hasher) -> Hasher` | Deep independent copy with freshly copied chaining and buffer arrays and copied `used`, counters, and `simd`. |

`Hasher` is opaque in `pkg.generated.mbti` (`type Hasher`): its fields are
private and consumers use only `Hasher::new` and its five methods.

Known digest anchors (also verified with Python `hashlib.md5` in tests):

- `hash(b"")` = `d41d8cd98f00b204e9800998ecf8427e`
- `hash(b"a")` = `0cc175b9c0f1b6a831c399e269772661`
- `hash(b"abc")` = `900150983cd24fb0d6963f7d28e17f72`
- `hash` of 1,000,000 `'a'` bytes = `7707d6ae4e027c70eea2a935c2296f21`

Examples:

```moonbit
// One-shot and batch
let d = @md5.hash(b"abc")
let d_scalar = @md5.hash(b"abc", simd=false)
assert_eq(d, d_scalar)

let views : Array[BytesView] = [b"", b"abc", b"longer message of arbitrary length"]
let batch = @md5.hash_many(views, simd=true) // native/wasm: 4-lane kernel + scalar tail
assert_eq(batch[2], @md5.hash(views[2]))

// Streaming with non-consuming finalization and independent branching
let h = @md5.Hasher::new()
h.write(b"abc")
let first = h.digest()
let branch = h.copy()
h.write(b"def")
branch.reset()
assert_eq(first, @md5.hash(b"abc"))
assert_eq(h.digest(), @md5.hash(b"abcdef"))
assert_eq(branch.digest(), @md5.hash(b""))
```

## State, ownership, aliasing, and error semantics

- **Borrowed inputs**: `hash`, `hash_many`, and `Hasher::write` borrow `BytesView`
  values read-only during the call, read only bytes inside
  `[start_offset(), start_offset() + length())`, never write to `input` or its
  backing buffer, and never retain the view or its backing storage afterwards.
  Mutating a backing `FixedArray[Byte]` after `write` returns cannot change the
  hasher's subsequent digests.
- **Fresh outputs**: every `hash` and `hash_many` element allocates a fresh
  16-byte `FixedArray[Byte]` converted via `unsafe_reinterpret_as_bytes()` and
  never mutated afterwards, so results never alias inputs, internal scratch, or
  previously returned digests. `hash_many` also returns a fresh outer
  `Array[Bytes]` (and never retains `inputs`).
- **`Hasher` reference semantics**: MoonBit structs are reference types, so
  `let b = a` aliases the same hasher (`b.write`/`b.reset` affects `a`). Use
  `copy()` for independent branching; `copy()` duplicates `h` (4 `UInt32` words)
  and `buf` (64 bytes) into fresh arrays so no internal array is shared.
- **Non-consuming `digest()`**: copies `self.h` and `self.buf[0..<self.used]`
  into local scratch, pads and compresses the copy, and serializes a fresh
  result. Repeated calls return equal non-aliasing `Bytes`; subsequent `write`
  continues the stream exactly as if `digest()` had not been called.
- **`reset()`**: restores IV and zeroes `used`, `lo`, and `hi` in place, keeping
  `simd`. Stale bytes beyond `used` in `buf` are never read. Aliases see the
  reset; `copy()` instances and returned digests do not.
- **Errors and edge cases**: no function raises and no error type exists.
  Empty input, 0-byte writes, all tail lengths, unaligned views, and empty
  batches are valid. `hash_many` accepts arbitrary unequal message lengths and
  never throws on length mismatch (unlike upstream C++ `MD5_SIMD::calculate`).
  Message byte counts wrap modulo `2^64` and encoded bit lengths wrap modulo
  `2^64` per RFC 1321.

## `simd` and backend dispatch matrix

Single-stream `hash` and `Hasher` always run the scalar `UInt32` compression
kernel on all backends for both `simd` values. `hash_many` runs the 4-lane `V128`
kernel only on `native` and `wasm` with `simd = true`, and only for complete
groups of 4 messages.

| Backend | `hash` / `Hasher` (`simd=false`) | `hash` / `Hasher` (`simd=true`) | `hash_many` (`simd=false`) | `hash_many` (`simd=true`) |
| --- | --- | --- | --- | --- |
| `native` (x86_64 SSE2 baseline or ARM64 NEON via portable SIMD) | Scalar `UInt32` rounds | Scalar `UInt32` rounds (same kernel) | Scalar loop per message | 4-lane `V128` `i32x4` multi-buffer kernel for `inputs[4g + l]` in lane `l` of full groups of 4; scalar `hash` for remainder `N % 4` messages |
| `wasm` (linear-memory Wasm SIMD128) | Scalar `UInt32` rounds | Scalar `UInt32` rounds (same kernel) | Scalar loop per message | 4-lane `V128` `i32x4` multi-buffer kernel for full groups of 4 (`i32x4` SIMD128 instructions); scalar tail for `N % 4` |
| `wasm-gc` | Scalar `UInt32` rounds | Scalar `UInt32` rounds (scalar fallback) | Scalar loop per message | Scalar loop per message (scalar fallback) |
| `js` | Scalar `UInt32` rounds | Scalar `UInt32` rounds (scalar fallback) | Scalar loop per message | Scalar loop per message (scalar fallback) |

There is **no byte-length threshold**: dispatch depends on the `simd` flag,
target backend, and message count (`floor(N / 4)` full groups vectorize and
`N % 4` trailing messages run scalar). All settings return byte-identical RFC
1321 digests on every backend. `simd=true` fallback on `wasm-gc`/`js` is a
genuine scalar kernel (no `V128` type or instruction is compiled into those
paths — all SIMD declarations carry `#cfg(any(target="native", target="wasm"))`).
Because `Hasher` stores `simd`, `copy()` and `reset()` preserve it even though
single-stream compression is scalar in both modes.

### Exact `hash_many` lane packing and unequal-length handling

For group `g` (`inputs[4g + 0]` .. `inputs[4g + 3]`), upstream's vertical
structure-of-arrays layout is used:

- `st[0]` = `i32x4(a_0, a_1, a_2, a_3)`, `st[1]` = `(b_0, b_1, b_2, b_3)`,
  `st[2]` = `(c_0, c_1, c_2, c_3)`, `st[3]` = `(d_0, d_1, d_2, d_3)` — each `V128`
  holds one state word across the 4 messages, and message `l` occupies lane `l`.
- `xs[k]` (for `k = 0..15`) holds little-endian message word `k` of each of the
  four messages in lanes `0..3` (`xs[k]` lane `l` = `m_{4g+l}[k]`), matching
  upstream `decode` (which gathered word `k` at 64-byte stride across 4 buffers).
  No intra-message transpose or cross-lane shuffle occurs inside any round.
- Each 64-byte block step runs 64 unrolled steps on local `V128` variables
  `a, b, c, d` using constant per-round rotations `i32x4_shl`/`i32x4_shr_u` +
  `v128_or_` and `i32x4_add`, plus boolean identities `z ^ (v & (w ^ z))` (`F`),
  `w ^ (z & (v ^ w))` (`G`), `v ^ w ^ z` (`H`), and `w ^ (v | ~z)` (`I`), then adds
  feed-forward.

Padded block staging for arbitrary unequal lengths (`md5/simd.mbt`):

1. For each lane `l`, let `len_l` be the view byte length, `fl_l = len_l / 64`,
   `rem_l = len_l % 64`, and padded block count
   `nb_l = fl_l + 1` if `rem_l < 56` else `fl_l + 2` (so `rem_l == 56` produces
   two padding blocks, and empty messages produce one). State starts at splatted
   IV for all 4 lanes.
2. **Common full data blocks** `b` in `0 ..< min_full` (where
   `min_full = min(fl_0..fl_3)`): all 16 `xs[k]` vectors are built directly by
   `vec4` lane assembly from bounded `UInt32` reads of the four views (no byte
   scratch round trip), and `compress4_simd_into` applies normal feed-forward
   because every lane is active (`min_full < min(nblocks)`).
3. **Remaining blocks** `b` in `min_full ..< max_nb` (where
   `max_nb = max(nb_0..nb_3)`):
   - Active lanes with a full data block (`b < fl_l`) stage 16 words into `xbuf`
     at `k*16 + l*4`.
   - Active lanes in their first padding block (`b == fl_l`) copy `rem_l` tail
     bytes into a zero-filled 64-byte `pad_block`, write `0x80` at byte `rem_l`,
     and if `rem_l < 56` write the 64-bit little-endian bit length at bytes
     `56..64` (`u << 3` and `u >> 29` from `UInt32` byte count `u`).
   - Active lanes in their second padding block (`b == fl_l + 1`, only when
     `rem_l >= 56`) use a zero-filled `pad_block` with bit length at `56..64`.
   - Inactive lanes (`b >= nb_l`) are skipped during staging.
   - `xs[k]` is loaded via `v128_load(xbuf, k*16)` for `k = 0..15`, one 64-round
     block compression runs for all lanes, and if `b >= min(nblocks)` each state
     vector is merged with `v128_bitselect(new_state, prev_state, mask)` where
     `mask = i32x4_lt_s(i32x4_splat(b), nblocks_vec)` — lanes with `b < nb_l`
     take the new state, while finished lanes keep `prev_state` bit-exactly.
4. After `max_nb` blocks, each lane `l` digest is serialized by extracting lanes
   with literal indices `0, 1, 2, 3` (`i32x4_extract_lane`) from `st[0..4]` into
   a fresh 16-byte `Bytes` via little-endian `unsafe_write_uint32_le` at `0, 4, 8,
   12` (equivalent to upstream `transpose` + little-endian `encode` for lane `l`).
5. Remainder messages `inputs[4 * (N/4) ..< N]` are hashed by `hash_scalar_one`
   and written into their matching `out` indices.

## SIMD safety, bounds, alignment, and native SSSE3 avoidance

- **Native SSSE3/SSE4.1/AVX2 avoidance**: the source contains **zero** uses of
  `i8x16_shuffle`, `i8x16_swizzle`, gathers, `i32x4_mul`, or `_mm_sllv_epi32`
  variable shifts. Generic byte shuffle lowers to a slow scalar fallback on
  native x86 without SSSE3; this kernel never needs byte shuffles at all.
  On x86, `moonbit_simd.h` maps the used intrinsics to SSE2 baseline operations:
  `i32x4_add` (`paddd`), `v128_and_` (`pand`), `v128_or_` (`por`), `v128_xor`
  (`pxor`), `v128_not` (`pxor` with all-ones), `v128_bitselect` (`pand`/`pandn`/
  `por`), `i32x4_lt_s` (`pcmpgtd`), `i32x4_shl`/`i32x4_shr_u` (`pslld`/`psrld`
  with immediate constants at unrolled call sites), `i32x4_splat`
  (`movd`/`pshufd`), and `i32x4_replace_lane` (`pinsrw` x2). On ARM64 native the
  same portable `V128` intrinsics map to NEON `vaddq`/`vand`/`vbsl` etc.
  On Wasm they map to native Wasm SIMD128 instructions. `vec4` and all
  `i32x4_replace_lane`/`i32x4_extract_lane` calls use literal constant lane
  indices (`1, 2, 3` and `0..3`) because Wasm `replace_lane`/`extract_lane`
  require immediate lane operands.
- **View bounds**: every word read from a caller view satisfies `b < fl_l` and
  `0 <= k < 16`, hence backing byte range
  `[start_offset() + b*64 + k*4, start_offset() + b*64 + k*4 + 4)` lies inside
  `[start_offset(), start_offset() + len_l)` and therefore inside
  `src.length()`. Tail copies in staging and `write` copy at most `rem_l` or
  `room` bytes with `fl_l*64 + rem_l == len_l` and `room = 64 - used`.
  `xbuf` is 256 bytes and all accesses (`k*16 + l*4` writes, `k*16` 16-byte
  loads for `0 <= k < 16`, `0 <= l < 4`) stay within `0..256`. `pad_block` is
  64 bytes; `0 <= rem_l < 64` makes byte index `rem_l` valid and bit-length
  writes at `56`/`60` (4 bytes each) end at byte `64`.
- **Native C alignment UB avoidance**: on this toolchain's native C runtime,
  `READ_UINT32` on x86/ARM64 dereferences a `const uint32_t*` pointer.
  `read_u32_le_bytes` therefore calls `Bytes::unsafe_read_uint32_le` only when
  `(off & 3) == 0` and otherwise assembles from four alignment-1 `Byte` loads
  (which C compilers fold into unaligned loads). Every
  `FixedArray[Byte]::unsafe_write_uint32_le` offset in the module is a multiple
  of 4 (`0, 4, 8, 12`, `56, 60`, `k*16 + l*4`) on freshly allocated `FixedArray`
  storage. No cross-element pointer casts are used: the only `%identity`
  conversion is `FixedArray[Byte] -> Bytes` (`unsafe_reinterpret_as_bytes()`)
  over the same byte element type. `v128_load` is only called on our private
  `FixedArray[Byte]` staging buffer, never on caller `Bytes` at unaligned
  offsets, and `Bytes` byte offsets are never double-offset (`src = view.data()`,
  `base = view.start_offset()` are combined once per offset).
- **Zero heap allocation in block loops**: all scratch arrays (`xs` of 16
  `V128`, `st` of 4 `V128`, `xbuf`, `pad_block`, and lane metadata arrays) are
  allocated once per `hash_many_simd_fill` call before the group loop and
  reused. Round helpers (`op_fv`..`op_iv`, scalar `op_f`..`op_i`) return single
  `V128`/`UInt32` values with `#inline` — no tuple returns, no closure
  allocations, no `Array` construction inside any block loop. The only heap
  allocations during `hash_many` are the fresh output `Array[Bytes]` and each
  message's fresh 16-byte digest buffer (plus tiny fixed array wrappers for
  those fresh outputs).
- **JS `UInt32` arithmetic**: all MD5 rounds and byte-count bookkeeping use
  `UInt32` (`lo`/`hi` two-word byte counter with unsigned wrap carry), so the
  `js` backend uses 32-bit integer arithmetic rather than `BigInt` (`UInt64` is
  used only in whitebox test references, never in production).

## Limits and portability

- Supports `native`, `wasm`, `wasm-gc`, and `js` on Windows, Linux, and macOS
  without CPU feature checks: SSE2 is baseline on x86_64, ARM64 has NEON, and
  Wasm SIMD128 is part of the WebAssembly SIMD standard supported by modern
  runtimes (CI uses Node.js 24). Native builds require a platform C compiler
  (MSVC on Windows in CI); JS tests use Node.js.
- `md5/moon.mod` has `preferred_target = "wasm"`, `license = "MIT"`,
  `readme = "README.md"`, and `warnings = "+missing_doc+test_unqualified_package"`;
  production `moon.mod` has zero external module dependencies.
- Encoded length is a 64-bit little-endian bit count modulo `2^64` per RFC 1321
  (exact bit lengths up to `2^64 - 1` bits). `hash` input length is bounded by
  `BytesView` capacity (`Int32`); `Hasher` can stream arbitrarily many writes
  with modulo-`2^64` byte counting.

## Tests and CI benchmarking

Tests are pure MoonBit and run on GitHub Actions CI across `native`, `wasm`,
`wasm-gc`, and `js` (this section describes test coverage, not local run claims):

- **Blackbox KATs and Python oracle**: all 7 RFC 1321 appendix A.5 vectors,
  classic alphabet-delta string, UTF-8, and binary patterns with offline Python
  `hashlib.md5` hex digests; exhaustive lengths `0..300` at eight view offsets
  (`0, 1, 2, 3, 7, 15, 16, 31`) with sentinel canaries and backing non-mutation
  checks against 301 Python `hashlib.md5` digests; explicit boundary lengths
  `55/56/57/63/64/65/119/120/121`; large `4095/4096/4097`, `65535/65536/65537`,
  `1048575/1048576/1048577` byte vectors and 1,000,000 `'a'` bytes checked against
  embedded Python digests and streaming.
- **Streaming and state semantics**: fixed chunk sizes (`1, 2, 3, 7, 16, 31, 32,
  55, 56, 63, 64, 65, 127, 128, 129, 1024`), random splits with 0-byte writes,
  mid-stream `digest()` checks, non-aliasing outputs, `reset` for both `simd`
  modes, deep `copy()` divergence (and direct internal array non-aliasing in
  whitebox tests), reference aliasing of `let b = a`, and input non-retention
  under post-`write` backing mutation. Blackbox differential tests also compare
  against `moonbitlang/core/crypto/md5` (`sum` and `Md5`/`update`/`finish`).
- **`hash_many`**: batch sizes `0..=70`, `N % 4 = 1, 2, 3` tails, empty and
  all-empty batches, all-same-length batches, 224 per-message Python `hashlib.md5`
  anchors across 13 batch counts, 361 pairwise boundary-length 4-groups, large
  unequal multi-block groups (up to 131 KiB per message), unaligned views,
  canaries, and output non-aliasing.
- **Whitebox kernel tests** (`md5/kernels_wbtest.mbt`, at least one `*_wbtest.mbt`
  for coverage export): unrolled `compress_scalar_words` vs an independent
  loop-based RFC boolean reference on random non-IV states and edge words;
  `Hasher` counter carry and modulo-`2^64` bit-length wrap with `UInt64` oracle;
  on `native`/`wasm` (`#cfg`-gated), `compress4_simd_into` multi-block parity per
  lane against `compress_scalar_words` and direct `hash_many_simd_fill` parity
  with slot-sentinel replacement checks.
- **Benchmarks**: `benchmarks/md5` contains 12 shapes x 3 labels =
  `["own-scalar", "own-simd", "core"]` = 36 cases per backend with case names
  `"{workload}:{label}:{size}:{param}"`. Labels map to `hash(..., simd=false)`,
  `hash(..., simd=true)` / `hash_many(..., simd=true)`, and core
  `moonbitlang/core/crypto/md5` (`sum` for `hash-*`, a fresh `Array[Bytes]` +
  per-view `sum` loop for `batch-*`, and fresh `Md5()` + `update` + non-consuming
  `finish()` for `stream-*`). `verify()` runs outside timing against embedded
  Python `hashlib.md5` digests (and `hashlib.sha256` fingerprints of concatenated
  per-message MD5 digests for `batch-*`). `MD5_BENCHMARK_REVERSE=1` iterates
  cases in reverse order without changing names. Units: `hash-empty`,
  `hash-64`, and `batch-16x64` report nanoseconds per invocation; other cases
  report `GiB/s` computed from logical input byte counts (`size` for `hash-*`
  and `batch-*` total input bytes and `stream-*` total chunk bytes). Verified CI
  results are published from complete GitHub Actions snapshots to
  `BENCHMARK.md` and `BENCHMARK-DATA.json`.

## References

- RFC 1321, "The MD5 Message-Digest Algorithm":
  <https://www.rfc-editor.org/rfc/rfc1321>
- Upstream SIMD port source: <https://github.com/ashbob999/md5-simd> (commit
  `2291327a58d2cc3de3ac546bb80df9c2d78c4718`, MIT)
- MoonBit core MD5 (test/benchmark comparator only):
  `moonbitlang/core/crypto/md5`

## Performance summary (CI snapshot)

All numbers below come from the GitHub Actions CI snapshot (four backends `native`, `wasm`, `wasm-gc`, `js` across Linux, macOS, and Windows; 36 cases per backend, `432` summaries per module). `SIMD/scalar` = `mean(own-scalar)/mean(own-simd)`; `best/ref` = `best-ours vs fastest comparison`. Ratios above 1 mean ours (or SIMD) is faster. Full 12-environment tables, unrounded statistics, and CV markers are in [`BENCHMARK.md`](BENCHMARK.md); complete JSON is in [`BENCHMARK-DATA.json`](BENCHMARK-DATA.json).

- **Batch `hash_many` is the SIMD sweet spot:** `SIMD/scalar` medians are `1.54` native and `1.88` on `wasm`, and `best/ref` vs `core`'s per-message `sum` loop reaches `1.45` native (`1.43-1.69` range) and `1.68` on `wasm` (`1.49-1.81` range).
- **Single-stream `hash`/`Hasher` are scalar by design:** `SIMD/scalar` is `~1.00` on all backends; `best/ref` vs `core` is parity on native (`~1.00`), slightly behind on `wasm` (`0.95`) and `wasm-gc` (`0.91`).
- **Weak on `js` scalar streams and `wasm-gc` batches:** on `js`, `hash-*` `best/ref` median is `0.64` (bulk `1k`/`64k`/`1m` `0.54`/`0.67`/`0.62`) and `stream-*` is `~0.56` (`core` scalar V8 loop beats our unrolled 64-step kernel); on `wasm-gc` `batch-*` scalar fallback `best/ref` is `~0.89`.

- Snapshot provenance: one GitHub Actions `workflow_dispatch` run [51839706237](https://github.com/justjavac/moonbit-simd/actions/runs/51839706237) (`run_attempt = 1`, `source_commit = f2970cb37d17bfd21c502bb296fb1c834c8c6fe6`, `working_tree_dirty = false`). All three OS records inside this module share that single `run_id`, commit, and attempt and cover all four backends (`native`, `wasm`, `wasm-gc`, `js`) with all 36 cases each (`3 x 4 x 36 = 432` summaries; core runner calibrated batching with `runs = 10` batch samples). Across the 10 new modules each module's snapshot comes from its own single-library dispatch, so `run_id` differs across modules while `source_commit` and toolchain are shared: CI pinned immutable toolchain `1.0.0-rc3+db98f2bb1-nightly` (`moon 0.1.20261223`), Node `v24.24.0` on all three OSes. Runner CPUs: Linux `AMD EPYC 9V74 80-Core Processor`, macOS `Apple M1 (Virtual)` (`arm64`), Windows `AMD EPYC 9V45 96-Core Processor`. Median sample CV (`std_dev_pct`) per backend is native `1.36%`, `wasm` `1.16%`, `wasm-gc` `1.53%`, `js` `2.74%`; `96/432` summaries have CV >= 5% (native `21/108`, `wasm` `22/108`, `wasm-gc` `19/108`, `js` `34/108`). Upstream and comparison package versions, licenses, and adapter descriptions are recorded in the header and JSON of this module's report.
