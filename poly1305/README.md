# justjavac/poly1305

Poly1305 one-time message authentication code (RFC 8439 Section 2.5) in pure
MoonBit with a scalar 5x26-bit limb kernel and four-lane `V128` polynomial SIMD
kernels on `native` (SSE2 baseline) and linear-memory `wasm` (SIMD128).

## Security: strictly one-time keys

**Never use one 32-byte Poly1305 key to authenticate two different messages.**
Poly1305 is a one-time authenticator, not a conventional reusable MAC like HMAC.
Reusing a key across distinct messages reveals linear equations in the secret
multiplier `r` and permits forgery.

This API intentionally supports non-consuming `digest()`, `reset()`, and `copy()`
for inspection, testing, deterministic state restoration, and same-message
snapshots. **None of these methods makes key reuse safe across different
messages.** Use a fresh key (for example from a ChaCha20 key derivation for each
message as in RFC 8439 Section 2.6, or another CSPRNG) for every authenticated
message.

Tags are returned as ordinary MoonBit `Bytes` and compared with ordinary
`Bytes` equality (`==` / `assert_eq`) unless the caller uses a constant-time
comparator. For authentication verification against attacker-supplied tags,
compare with a constant-time equality check in the application layer.

## Algorithm and specification contract

Given a 32-byte key `key = r_bytes || s` (`key[0:16]` and `key[16:32]`):

- `r = int_le(key[0:16]) & 0x0ffffffc0ffffffc0ffffffc0fffffff` (clears byte 3, 7,
  11, 15 high nibble bits via `& 15` and bytes 4, 8, 12 low two bits via `& 252`).
- `s = int_le(key[16:32])` (128-bit additive pad).
- Field modulus `p = 2^130 - 5`. Accumulator `h` starts at `0`.
- Every complete 16-byte block `m` adds `int_le(m) + 2^128` (`hibit = 1 << 24` in
  26-bit limb 4) and multiplies by `r` modulo `p`:
  `h = (h + m + 2^128) * r mod p`.
- A final partial chunk of `k` bytes (`1 <= k <= 15`) is encoded with byte `0x01`
  appended at index `k` and `hibit = 0`:
  `n = int_le(chunk || [0x01])`, `h = (h + n) * r mod p`.
  A message whose length is an exact multiple of 16 adds no extra block after its
  last full block. An empty message keeps `h = 0`.
- The tag is `(h + s) mod 2^128` written as exactly 16 little-endian bytes.

The implementation follows RFC 8439 Section 2.5 (verified against the official
Section 2.5.2 vector and all eleven Appendix A.3 vectors, plus upstream NaCl,
poly1305-donna, and draft-agl TLS test vectors).

## Installation and imports

This module is `justjavac/poly1305` (version `0.1.0`, license `MIT`). Add it to
your module's `moon.mod` dependencies and import `"justjavac/poly1305"` in the
relevant `moon.pkg`. Consumers do not need to enable experimental packages
themselves: only this package imports `moonbitlang/core/simd` internally and
declares `"allow-experimental-packages": [ "moonbitlang/core/simd" ]` locally.

```text
import {
  "justjavac/poly1305",
}
```

## Public API

```text
pub(all) suberror Poly1305Error {
  InvalidKeyLength(length~ : Int)   // Int is Int32; Eq, Debug, Show, to_string
}

pub fn mac(key : BytesView, input : BytesView, simd~ : Bool = true) -> Bytes raise Poly1305Error

type Poly1305  // opaque in pkg.generated.mbti; struct Poly1305 in source
pub fn Poly1305::new(key : BytesView, simd~ : Bool = true) -> Poly1305 raise Poly1305Error
pub fn Poly1305::write(self : Poly1305, data : BytesView) -> Unit
pub fn Poly1305::digest(self : Poly1305) -> Bytes
pub fn Poly1305::reset(self : Poly1305) -> Unit
pub fn Poly1305::copy(self : Poly1305) -> Poly1305
```

- `mac(key, input, simd~ = true)`:
  - Computes the tag in one call. `key` is the first positional argument and
    `input` the second.
  - Validates `key.length() == 32` before reading any key byte, reading
    `input.length()`, or allocating the tag. Raises
    `Poly1305Error::InvalidKeyLength(length=key.length())` with the rejected key
    byte length when invalid.
  - Borrows `key` and `input` read-only during the call and never mutates them.
    Works at any view byte offset (unaligned subviews supported).
  - Returns a freshly allocated exact 16-byte `Bytes` value that never aliases
    `key` or `input`.
  - `simd=true` and `simd=false` always produce identical tags on every backend.

- `Poly1305::new(key, simd~ = true)`:
  - Validates `key.length() == 32` first, raising `InvalidKeyLength` otherwise.
  - Clamps and copies `r`, precomputes the SIMD powers of `R` when the SIMD path is
    active, and copies `s` into private owned arrays immediately. It never
    retains the caller's `key` view; mutating caller key storage after `new` has
    no effect on this authenticator.

- `Poly1305::write(data)`:
  - Absorbs arbitrary chunks (`0` bytes is a no-op, unaligned offsets fine).
    Mutates this authenticator and every reference alias of it.
  - Full 16-byte blocks are absorbed with `hibit = 2^128`; leftover `< 16` bytes
    (scalar path) or `< 64` bytes (SIMD path) stay buffered for continuation.

- `Poly1305::digest()`:
  - Non-consuming and idempotent: computes on local limb copies and a local
    16-byte tail buffer, never mutating `self.h`, `self.lanes`, `self.buf`,
    `self.used`, `self.initialized`, `self.r`, `self.mults`, or `self.pad`.
  - Repeated calls return equal but separately allocated `Bytes`. Writing more
    bytes afterwards continues from the same state, and a digest snapshot from
    earlier remains unchanged.

- `Poly1305::reset()`:
  - Zeros `h`, SIMD lanes, `initialized`, `used`, and all 64 pending buffer bytes
    back to the post-`new` state while retaining the clamped key schedule,
    precomputed multipliers, pad `s`, and `simd` flag.

- `Poly1305::copy()`:
  - Returns an independent deep copy (`physical_equal(a, a.copy())` is false, and
    all six backing arrays `r`, `pad`, `mults`, `h`, `lanes`, `buf` are newly
    allocated). Writing or resetting either instance never affects the other.
  - Reference semantics: `let b = a` aliases the same mutable state; use `copy()`
    to branch state explicitly.

### Examples

```moonbit
let key = b"0123456789abcdef0123456789abcdef"
let tag = try! @poly1305.mac(key, b"message")
assert_eq(tag.length(), 16)
assert_eq(try! @poly1305.mac(key, b"message", simd=false), tag)
assert_eq(try! @poly1305.mac(key, b""), key[16:32].to_owned())
```

```moonbit
let key = b"0123456789abcdef0123456789abcdef"
let h = try! @poly1305.Poly1305::new(key)
h.write(b"hello ")
let snapshot = h.digest()
h.write(b"world")
assert_eq(h.digest(), try! @poly1305.mac(key, b"hello world"))
assert_eq(snapshot, try! @poly1305.mac(key, b"hello "))
```

See `README.mbt.md` for checked `mbt check` examples (tested by `moon test`).

## Backend portability and `simd` dispatch matrix

| Backend | `simd=false` | `simd=true` in `mac` | `simd=true` in `Poly1305` |
|---|---|---|---|
| `native` | Scalar 5x26 `UInt64` limb kernel everywhere | `< 1024` input bytes: scalar short-input path. `>= 1024` bytes: 4-lane `V128` `i32x4` limb kernel on bulk groups + scalar `< 64` byte tail | Complete 64-byte groups run the 4-lane `V128` kernel (including groups built from smaller writes); final `< 64` buffered bytes absorbed scalarly at `digest`. Fewer than 64 total bytes never touch SIMD lanes |
| `wasm` (linear memory) | Scalar 5x26 `UInt64` limb kernel everywhere | `< 128` input bytes: scalar short-input path. `>= 128` bytes: 4-lane `V128` SIMD128 kernel (`i8x16.shuffle` load transpose and narrow) + scalar `< 64` byte tail | Complete 64-byte groups run the 4-lane `V128` kernel; `< 64` buffered tail scalar at `digest` |
| `wasm-gc` | Scalar 5x26 `UInt64` limb kernel | Scalar fallback (identical to `simd=false`) | Scalar fallback (identical to `simd=false`) |
| `js` | Scalar 5x26 `UInt64` limb kernel (`UInt64` lowers to JS BigInt arithmetic) | Scalar fallback (identical to `simd=false`) | Scalar fallback (identical to `simd=false`) |

No runtime CPU feature detection is needed: the `native` SIMD kernel is written
strictly for the SSE2 baseline that the native C compiler targets (`x86_64` MSVC
SSE2; also compiles for SSE2 `x86_64` elsewhere) and uses no SSSE3, AVX2, or BMI2
instructions. On `native` hot loops it never calls `i8x16_shuffle` or
`i8x16_swizzle`.

## SIMD kernel design and native lowering verification

- **Four-lane polynomial Horner (Goll-Gueron / RustCrypto `simd.rs` lineage)**:
  Each `V128` holds four 32-bit limbs (one limb of each of four integers). Four
  16-byte blocks load in chronological order into lanes `0..3` (`lane 0` = oldest
  block of the group, `lane 3` = newest) across five 26-bit limbs per integer.
  - First group initializes `P = blocks`.
  - 4-block step computes `P = reduce(R^4 * P) + blocks` (`mul_add`).
  - 8-block step computes `P = reduce(R^8 * P + R^4 * first) + second`
    (`mul_add_two`), summing both products into shared 64-bit limb accumulators
    with balanced binary trees before a single reduction.
  - Lane merge at `digest` computes
    `R^4 * p_lane0 + R^3 * p_lane1 + R^2 * p_lane2 + R * p_lane3` with merger
    multipliers `(R^4, R^3, R^2, R)` matching upstream `simd.rs` `merge` and
    `neon/helpers.rs` `Multiplier4x130::spaced`, then reduces once. Cached full
    16-byte blocks left in the `< 64` byte buffer receive `hibit = 2^128` and the
    final `< 16` byte partial chunk receives `0x01` at index `rem` with `hibit = 0`.
  - Powers `R^2, R^3, R^4, R^8` are computed once per SIMD constructor into one
    `FixedArray[UInt32]` (`mults`, 25 words) with no temporary power arrays.
- **Multiplication and reduction primitives**:
  - Products use `@simd.i64x2_extmul_low_i32x4_u` and
    `@simd.i64x2_extmul_high_i32x4_u` (unsigned 32x32 -> 64 widening products).
    On native MSVC SSE2 these expand inline via `moonbit_simd.h` to `pshufd`
    (`0x54` / `0xfe`, both SSE2 `pshufd`, not SSSE3 `pshufb`) plus `pmuludq`.
  - Reduction uses the interleaved `reduce_pair` carry chain from upstream
    `neon/helpers.rs` with the `2^130 = 5 (mod p)` fold into limb 0. Reduced limbs
    are below `2^26 + 2^11`; after adding a loaded block (`< 2^26`, limb 4
    `< 2^25 + 2^24`) `p` limbs remain below `2^27` (asserted in whitebox tests).
    With multipliers below `2^26 + 2^11` (`5 * m` below `2^28.4`), each product is
    below `2^55.5`; 5-term sums stay below `2^57.6`, 10-term `mul_add_two` sums
    below `2^58.7` (and merge sums across 4 lanes below `2^59.5`), all far below
    `2^64`.
  - Input limb loads on native use `@simd.v128_load32_zero` and
    `@simd.v128_load32_lane` (SSE2 `movd` / `pinsrw` from unaligned-safe
    `READ_UINT32_LE` byte pointers); `fa` is a read-only zero-copy view of the
    backing `Bytes` and all offsets passed to it are backing-relative
    (`base + view_offset`, never double-offset). Scalar block loads use
    `Bytes::unsafe_read_uint32_le`, which is a compiler intrinsic that lowers to
    inline `READ_UINT32_LE` loads (unlike the non-inlined `BytesView` wrapper
    observed during probing).
  - On `wasm`, four `v128.load` plus eight `i8x16.shuffle` transpose the 4x4 word
    matrix and a single `i8x16.shuffle` narrows each pair of reduced `i64x2` limbs
    to one `i32x4` limb vector, with multipliers pre-splatted outside loops.
- **Final canonical reduction**: `digest`/`mac` reduce the final 5-limb
  accumulator with exact 64-bit `UInt64` arithmetic: 32-bit word-split assembly
  of the exact integer into three 64-bit limbs, four `2^130 = 5` fold passes to a
  value below `2^130` congruent modulo `p`, branchless `value + 5 - 2^130`
  conditional selection (`value >= p` exactly when no borrow occurs), and
  `UInt64` pad addition modulo `2^128`. This avoids any non-canonical limb
  overlap assumption and was verified in Python on 100,000 random and extreme
  limb inputs against big-integer arithmetic before code emission.
- **Zero allocations and flat SSA code in block loops**: an early prototype used
  helpers returning tuples of `V128`; inspecting generated native C showed moonc
  emitted heap-allocated tuple structs (`struct _M0TU...*`) and
  `moonbit_drop_object` calls on every 64-byte group even with `#inline`, costing
  ~16 ms per MiB. The final kernels are generated as straight-line `let` bindings
  of local `V128` values inside one function per backend with no tuple returns,
  no helper calls per block, and fixed-size array accesses via intrinsic
  `unsafe_get`/`unsafe_set` with proven-in-range constant indices. Inspecting
  native `dumpbin -disasm` confirmed `pmuludq`/`paddq`/`pshufd`/`psrlq`/`psllq` and
  SSE2 unpack instructions with zero `pshufb` and zero calls or `malloc` inside
  the block loops. Multipliers are inlined as `i32x4_splat` expressions on native
  (so `extmul` shuffles on splats fold away) and hoisted as `V128` locals on Wasm.

## Local benchmark observations (local, not CI snapshot)

The numbers below are **local measurements on this Windows development machine**
(i7-13650HX, MSVC native compiler, `moon 0.1.20261223`,
`moonc v1.0.0-rc3+db98f2bb1-nightly (2026-12-23)`), **not** the published CI
snapshot. The published CI report lives in [BENCHMARK.md](BENCHMARK.md) and
[BENCHMARK-DATA.json](BENCHMARK-DATA.json). The numbers in this section were
collected locally with:

```text
moon -C benchmarks bench --target native --release --no-parallelize -p justjavac/benchmarks/poly1305
POLY1305_BENCHMARK_REVERSE=1 moon -C benchmarks bench --target native --release --no-parallelize -p justjavac/benchmarks/poly1305
```

(and matching `wasm` and `js` `--release --no-parallelize` local runs). Core's
runner calibrated ~100 ms batches with 10 samples (`runs = 10`) and 5%
winsorization. Both forward and `POLY1305_BENCHMARK_REVERSE=1` runs produced the
exact 36 case names in the expected (and reverse) order with finite means.
Because other tasks shared the machine during local measurement, some short or
mid-size cases show CV >= 5% or forward/reverse disagreement; per project policy,
CV >= 5% is flagged as possible noise and not treated as a real ranking.

Benchmark equivalence and timing symmetry:

- All three labels use the same fixed 32-byte key and identical pre-sliced input
  views. Every shape's result was checked outside timing against a Python RFC
  8439 big-integer oracle and across all three labels (`verify()` runs before
  timing and in a normal test).
- `mac-*` times state creation, public `mac(key, view)` call, and tag allocation
  on a prebuilt view (for `mac-4k-off1` offset is `1`, a partial view).
- `stream-*` times constructing a **fresh** authenticator inside every timed
  callback, writing all pre-sliced `BytesView` chunks, and finalizing **once**.
  For `mooncrypt`, `finish()` is consuming/mutating (it spends `h`, `buf`, and
  `used` in place), so a fresh `mooncrypt` instance per callback is mandatory.
  For ours, streaming `run` finalizes via non-consuming `digest()` on a fresh
  instance; internally our `digest()` copies limb state and pending tail into
  locals rather than mutating the instance in place. Thus all three labels
  measure one complete fresh-instance message authentication per callback, with
  this small internal finalization difference noted.

### Native (forward means, reverse `SIMD/sc` ratio in parentheses)

| Case (`<workload>:<size>:<param>`) | `own-scalar` (us) | `own-simd` (us) | `mooncrypt` (us) | SIMD/sc fwd (rev) | sc vs mooncrypt | CV >= 5% flags |
|---|---:|---:|---:|---:|---:|---|
| `mac-empty:0:0` | 0.359 | 0.382 | 0.427 | 0.94x (0.94x) | 1.19x | sc CV 12.1%, simd CV 6.5% |
| `mac-64:64:0` | 0.364 | 1.691 | 2.276 | 0.22x (1.55x) | 6.25x | sc CV 6.3% |
| `mac-1k:1024:0` | 3.172 | 2.935 | 6.566 | 1.08x (0.92x) | 2.07x | simd CV 12.3%, mc CV 8.2% |
| `mac-4k:4096:0` | 5.624 | 2.229 | 7.967 | 2.52x (1.02x) | 1.42x | sc CV 48.9%, simd CV 9.5%, mc CV 5.8% |
| `mac-4k-off1:4096:1` | 2.672 | 2.230 | 6.966 | 1.20x (1.02x) | 2.61x | sc CV 17.8%, simd CV 10.5% |
| `mac-64k:65536:0` | 29.216 | 24.536 | 90.426 | 1.19x (1.13x) | 3.10x | none (all < 5%) |
| `mac-1m:1048576:0` | 416.472 | 373.145 | 1429.819 | 1.12x (1.13x) | 3.43x | none (all < 5%) |
| `stream-64k:65536:1024` | 28.192 | 25.794 | 93.476 | 1.09x (1.09x) | 3.32x | none (all < 5%) |
| `stream-64k:65536:4096` | 28.100 | 24.364 | 90.269 | 1.15x (1.12x) | 3.21x | sc CV 5.8% |
| `stream-1m:1048576:16384` | 420.068 | 377.652 | 1465.330 | 1.11x (1.05x) | 3.49x | none (all < 5%) |
| `stream-small-chunks:65536:64` | 32.558 | 46.549 | 94.404 | 0.70x (0.73x) | 2.90x | none (all < 5%) |
| `stream-unaligned-chunks:65535:65` | 43.993 | 56.401 | 150.917 | 0.78x (0.79x) | 3.43x | none (all < 5%) |

### Wasm (local release means)

| Case | `own-scalar` (us) | `own-simd` (us) | `mooncrypt` (us) | SIMD/sc |
|---|---:|---:|---:|---:|
| `mac-64:64:0` | 0.349 | 0.345 | 1.275 | 1.01x |
| `mac-1k:1024:0` | 0.914 | 0.765 | 10.570 | 1.20x |
| `mac-4k:4096:0` | 2.535 | 1.826 | 39.821 | 1.39x |
| `mac-64k:65536:0` | 35.010 | 23.450 | 653.858 | 1.49x |
| `mac-1m:1048576:0` | 610.173 | 378.865 | 10733.579 | 1.61x |
| `stream-64k:65536:4096` | 39.276 | 25.743 | 636.430 | 1.53x |
| `stream-small-chunks:65536:64` | 46.445 | 48.461 | 661.774 | 0.96x |
| `stream-unaligned-chunks:65535:65` | 68.848 | 72.356 | 749.854 | 0.95x |

### JavaScript (`js`, local release means; `UInt64` via BigInt)

| Case | `own-scalar` (us) | `own-simd` (us) | `mooncrypt` (us) | SIMD/sc |
|---|---:|---:|---:|---:|
| `mac-64:64:0` | 2.298 | 2.300 | 4.308 | 1.00x |
| `mac-1k:1024:0` | 10.413 | 11.129 | 35.827 | 0.94x |
| `mac-4k:4096:0` | 41.941 | 37.784 | 139.506 | 1.11x |
| `mac-64k:65536:0` | 575.455 | 575.527 | 2034.805 | 1.00x |
| `mac-1m:1048576:0` | 9507.107 | 9046.940 | 37607.754 | 1.05x |
| `stream-64k:65536:4096` | 595.507 | 585.116 | 2048.538 | 1.02x |
| `stream-small-chunks:65536:64` | 602.349 | 596.819 | 2245.716 | 1.01x |
| `stream-unaligned-chunks:65535:65` | 621.514 | 596.083 | 2243.755 | 1.04x |

### Strengths, weak cases, and dispatch conclusions

- **Native strengths (`simd=true` recommended for bulk/streaming with large
  chunks)**: at 64 KiB and 1 MiB and in `stream-*` with 1024-4096 byte chunks,
  `own-simd` beats `own-scalar` by `1.12x`-`1.19x` (confirmed in reverse runs with
  CV mostly under 5%). At 64 KiB that is ~28.1 us (`~2.2 GiB/s` effective in these
  local runs) vs ~29-30 us scalar and ~90 us `mooncrypt`; at 1 MiB `own-simd` is
  ~3.8x faster than `mooncrypt`. Both of our labels beat `mooncrypt` on every
  shape (`1.2x`-`6.3x`); `mooncrypt`'s per-block `BytesView` slicing,
  byte-indexed loads, array-indexed limb state, and finalization allocations
  cost substantially more than our local-register `UInt64` block loop.
- **Native weak SIMD cases (documented, not hidden)**:
  - 64-byte and 65-byte chunk streaming (`stream-small-chunks`,
    `stream-unaligned-chunks`): `own-simd` is consistently slower than
    `own-scalar` (`0.70x` and `0.78x` forward; `0.73x` and `0.79x` reverse, all CV
    < 3.5%). Each small write still forms a 64-byte group (genuine `V128` kernel
    runs for every complete group), but every `write` reloads the five `V128`
    lane vectors from the struct's `lanes` array and stores them back after the
    group, plus per-call dispatch setup. That per-group register round-trip
    outweighs parallel arithmetic gains on tiny chunks; `simd=false` avoids it
    and is still ~2.8x faster than `mooncrypt` on these shapes. Even the slower
    `own-simd` beats `mooncrypt` by ~2.0x-2.7x here.
  - Short inputs on `native` (`mac-empty`, `mac-64`): `mac` uses the documented
    scalar short-input path below 1024 bytes for both `own-scalar` and
    `own-simd`, so both labels execute identical scalar work. The large forward
    `mac-64` spread (`0.22x` vs `1.55x` reverse on the `simd/sc` ratio, and
    opposite in `own-scalar` reverse) is measurement/code-layout noise on
    sub-microsecond calls, not a real SIMD cost -- `own-simd` runs scalar code
    there. The 1024-byte (`mac-1k`) and 4096-byte (`mac-4k`) cases were noisy
    locally (CV up to 48.9% on `sc` and 12.3% on `simd`, with reverse ratios
    ~0.92x-1.02x), so we treat 1-4 KiB as near parity locally rather than
    claiming the forward spikes. SIMD setup (clamping plus `R^2..R^8` scalar
    power precomputation and `merger` vectors) also adds fixed per-call overhead
    on short calls.
- **Wasm**: SIMD128 with single-instruction `i8x16.shuffle` transpose/narrow is
  clearly faster than scalar on bulk and large-chunk streaming (`1.20x` at 1 KiB
  up to `1.61x` at 1 MiB). The same 64/65-byte tiny chunk streaming weakness
  appears mildly (`0.96x` and `0.95x`, ~4-5% slower than scalar) for the same
  per-write lane load/store reason. `mac-64` uses the `< 128` byte scalar short
  path for both labels (1.01x is parity within noise). Both our labels are
  14x-29x faster than `mooncrypt` on bulk `wasm` inputs locally.
- **`js` weak case (expected BigInt cost)**: on `js` `UInt64` arithmetic lowers to
  JavaScript `BigInt` operations, and `simd=true` is a documented scalar fallback
  (`SIMD/sc` is ~1.00x within noise). Bulk throughput is much lower in absolute
  terms (~9 ms per MiB, roughly ~0.11 GiB/s) than native or Wasm. Even so, our
  scalar `UInt64` local-register loop beats `mooncrypt` by ~3.2x-4.2x on `js`.
- **`mac` vs `Poly1305` default (`simd=true`)**: `mac` chooses the scalar path
  below 1024 bytes on `native` and below 128 bytes on `wasm` because measurement
  showed short-input scalar is equal or faster there; at or above those
  thresholds `mac` runs real SIMD on vector backends. `Poly1305::new(simd=true)`
  runs SIMD on complete 64-byte groups and buffers tails, which performs well
  for contiguous writes and larger streaming chunks; callers streaming tiny
  64-byte writes on `native` can pass `simd=false` for best throughput.

## Limits

- Raw Poly1305 one-time MAC only: no built-in ChaCha20-Poly1305 AEAD wrapper, no
  `universal_hash` closure/padded-segment API (`absorb_padded`), and no upstream
  `compute_unpadded` padded-block variant beyond standard RFC 8439 chunk
  encoding. (Standard Poly1305 *is* the unpadded-chunk `compute_unpadded`
  encoding; zero-padded `update_padded` segments as used internally by some AEAD
  constructions are a different padding rule and not exposed here.)
- `soft64` / `hazmat` three-limb 64-bit scalar arithmetic was not used because
  this toolchain has no built-in `UInt128` (`UInt64` products in 5x26 limbs need
  no `UInt128` and stay fast on all backends including BigInt-free native/Wasm).
- No runtime AVX2/AVX-512/NEON-specific kernels and no CPU feature autodetection:
  vector code uses portable `V128` operations mapped to SSE2 baseline (`native`)
  and Wasm SIMD128 (`wasm`).
- No zeroize-on-drop of key material: state lives in ordinary managed
  `FixedArray` buffers with garbage-collected lifetime (matching upstream's
  default when its optional `zeroize` feature is off).
- Ordinary `Bytes` equality is used for tags; use a constant-time comparison in
  your verification layer where timing side channels matter.

## Tests, cross-checks, and local coverage

Scoped verification run during development (all passing):

- `moon fmt ./poly1305` and `moon info ./poly1305` (regenerates
  `pkg.generated.mbti` with opaque `type Poly1305` and no private field leaks).
- `moon check ./poly1305 --target all --deny-warn` (zero warnings on `native`,
  `wasm`, `wasm-gc`, and `js`).
- `moon test ./poly1305 --target all`:
  - Blackbox tests plus whitebox tests plus doc `mbt check` and `README.mbt.md`
    examples pass on all four backends (23 tests on `native` and `wasm`, 20 on
    `wasm-gc` and `js` where native/wasm-only whitebox blocks are `#cfg` gated).
  - Includes the official RFC 8439 Section 2.5.2 vector and all 11 Appendix A.3
    vectors, three additional named vectors (`nacl-131`, `donna-r2`, and
    `tls-draft-agl`), 270 additional
    boundary/edge vectors, 2,400 closed-form `(seed_k, seed_m, len, lo, hi)`
    cases computed offline by a Python big-integer oracle (verified against the
    RFC vectors first), 1 MiB+ closed-form cases, view offsets `0,1,2,3,7,8,15,
    16,31` with `0xA5` sentinels, unaligned key views, fixed and random chunk
    splits with empty writes and mid-stream `digest()` snapshots, non-consuming
    `digest`, `reset`, deep `copy` (`physical_equal` and behavioral divergence),
    caller key mutation non-retention (key bytes mutated through a shared
    `FixedArray` backing after `new`), tag non-aliasing, exact `InvalidKeyLength`
    variant/`length`/`Eq`/`Show`/`to_string` checks, and whitebox limb bounds
    (`lanes` below `2^27`) and merger lane-weight checks.
- `moon test ./poly1305 --target native --enable-coverage` (also run with an
  isolated `--target-dir` so only this run's two coverage runtime `.txt` logs
  were passed via `-t` with the explicit `poly1305` `.trace.source`,
  `.whitebox_test.trace.source`, and `.internal_test.trace.source` files):
  - Native-compiled production line coverage: **100.00%** (all 1,165 native-
    compiled instrumented production lines hit; the only 5 zero-hit `<line>`
    entries in the XML are uncompiled `#cfg` fallback lines in `dispatch.mbt`).
  - Raw Cobertura XML `line-rate` (`coverage.xml` saved locally): **99.57%**
    (`0.995726`, 1165/1170 lines); every production file except those 5 fallback
    lines is 100%.
- `moon -C benchmarks fmt poly1305`, `moon -C benchmarks info poly1305`,
  `moon -C benchmarks check --target all --deny-warn poly1305` (zero warnings),
  and `moon -C benchmarks test --target all poly1305` (passes on all 4 backends).
  Cross-check tests verify identical tags with `@mc_poly.mac` and
  `@mc_poly.Poly1305` across all RFC vectors and 260 random lengths/offsets/chunk
  splits on all 4 backends, fresh `mooncrypt` instances per `finish()` call, and
  non-consuming behavior of ours `digest()`.
- Native release benchmark dry runs (forward and
  `POLY1305_BENCHMARK_REVERSE=1`) exit 0; Python validation confirmed exact 36
  unique case names in forward and reverse order with finite non-negative means
  and `runs`/`batch_size` metadata.

## Performance summary (CI snapshot)

All ratios below come from CI (`workflow_dispatch` [run 51725126404](https://github.com/justjavac/moonbit-simd/actions/runs/51725126404), `run_attempt=1`, source commit [`1e3deb5`](https://github.com/justjavac/moonbit-simd/commit/1e3deb5cf2f1bd126645176ae8787510bf4b91ae)) covering 3 OSes x 4 backends x 36 cases per backend. Full tables, means, CVs, and unrounded data are in [BENCHMARK.md](BENCHMARK.md) and [BENCHMARK-DATA.json](BENCHMARK-DATA.json). Within this module all three OS records share one `run_id`, attempt, and source commit; the five batch-6 modules were measured in separate per-module runs, so `run_id` differs across them.

Runners: Linux x86-64 (Intel Xeon 6975P-C), macOS ARM64 (`Apple M1 (Virtual)`), Windows x86-64 (AMD EPYC 9V74). CV >= 5% appears on 35/108 native, 34/108 wasm, 51/108 wasm-gc, and 51/108 js summaries (mostly tiny `ns` and macOS cases); Linux bulk ratios below have CV <= 0.5%.

- **Beats `mooncrypt` on every case on all four backends**: `best-ours` medians span 1.26-3.07x native, 1.88-46.95x wasm, 1.23-1.52x wasm-gc, and 1.61-5.24x js. Even `own-scalar` wins ~14x on `wasm` bulk because `mooncrypt` slices a fresh `BytesView` (`data[at:at+16]`) and calls `block` per 16-byte block with checked array indexing while ours keeps limbs in registers over intrinsic word loads.
- **SIMD wins on `wasm` and ARM64 `native` bulk**: `wasm` `SIMD/scalar` is **1.71-2.11x** on >= 4 KiB inputs and 4 KiB+ streams (`mac-1m` 2.08x; ~1.59 Linux / ~3.60 macOS / ~2.08 Windows); macOS native `mac-1m` reaches **4.02x** (NEON `umull` wide multiplies; 840 -> 209 us, CV 6.7%/2.7%). x86 native SSE2 bulk `SIMD/scalar` is **~1.40-1.42x** (SSE2 `pmuludq` only multiplies even lanes, forcing extra lane shuffles).
- **Weak SIMD case - 64-65 byte native writes**: `stream-small-chunks` (`param=64`) `SIMD/scalar` is **0.82 Linux / 0.80 Windows native** (Linux CV 0.2-0.3%), and `stream-unaligned-chunks` (`param=65`) is **0.93 / 0.91**. Every 64-byte group reloads and stores all 20 `V128` lane words into `lanes` plus buffer copies, costing more on x86 SSE2 than scalar register limb loops (still ~2.03x faster than `mooncrypt`). Prefer `simd=false` for tiny native writes.
- **Scalar-policy short inputs and non-SIMD backends**: `mac` below 1024 B on native / 128 B on `wasm` runs scalar for both labels, so `mac-empty`/`mac-64` `SIMD/scalar` ~1.0 (sub-us spreads are layout noise). `wasm-gc`/`js` `simd=true` falls back to scalar (`SIMD/scalar` ~1.0).

## References and attribution

- RFC 8439: <https://www.rfc-editor.org/rfc/rfc8439> (Section 2.5 Poly1305,
  Section 2.5.2 and Appendix A.3 test vectors).
- RustCrypto `poly1305` crate `0.9.1` in `universal-hashes`, revision
  `eeae3f3ca8ec0000ff1d8c463357d6f1ed134f85`
  (<https://github.com/RustCrypto/universal-hashes>, `path_in_vcs = "poly1305"`).
  Upstream license `MIT OR Apache-2.0`; **MIT option chosen** for adapted
  portions (verbatim text in `LICENSE-MIT`, project MIT license in `LICENSE`).
  Detailed file-by-file adaptation provenance is listed in `NOTICE`.
- Goll and Gueron, *Vectorization of Poly1305 Message Authentication Code*
  (IEEE 2015), and Bhattacharyya and Sarkar, *Improved SIMD Implementation of
  Poly1305* (IACR ePrint 2019/842), as cited in upstream `backend/simd.rs`.
- Andrew Moon's poly1305-donna (referenced via upstream `backend/soft/soft32.rs`).
- `mooncrypt` comparison crate `moonbitstack/mooncrypt@0.5.2` (Apache-2.0,
  development-only benchmark dependency, not linked into this library).
