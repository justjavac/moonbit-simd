# justjavac/varint

SIMD-accelerated unsigned LEB128 (`UInt64`) encoding and decoding in pure
MoonBit, adapted from Rust [`varint-simd` 0.4.1](https://github.com/as-com/varint-simd)
for protobuf Base-128 Varints and DWARF unsigned LEB128.

- Pure MoonBit using `moonbitlang/core/simd` and standard intrinsics/bit ops: no
  C/C++/Rust stubs, no FFI, no external module dependencies in `moon.mod`, and no
  BMI2 (`pdep`/`pext`) or CPU-specific instruction assumptions.
- Wire format: unsigned LEB128 -- 7 data bits per octet, least significant group
  first, continuation bit `0x80` set on every octet except the last. Canonical
  encodings use `1..10` octets, with 10th octet `0x00` or `0x01`.
- Backends: `native`, `wasm`, `wasm-gc`, and `js` on Windows, Linux, and macOS.

## Upstream and ported scope

Upstream provenance is recorded in [`NOTICE`](NOTICE) and [`LICENSE`](LICENSE);
the upstream MIT license text is in [`LICENSE-MIT`](LICENSE-MIT) (upstream is
`MIT OR Apache-2.0`, copyright 2020 Andrew Sun; MIT option chosen for adapted
portions). Original MoonBit code is MIT.

Adapted from upstream:

- Unsigned LEB128 7-bit group wire decomposition and canonical minimal sizing
  (`src/num.rs`, `src/encode/mod.rs`).
- Continuation-MSB bitmask scanning and first-terminator location (`src/decode/mod.rs`),
  adapted from unbounded pointer reads (`read_unaligned` of two `u64` words) and
  16-byte zero-padded scratch copies to strict `BytesView`-relative length guards
  (`input.length() - pos >= 16` / `>= 8`) plus scalar tails that never read past
  `input.length()`.
- Strict `u64` overflow taxonomy (`Overflow` vs `NotEnoughBytes` in
  `src/lib.rs`, surfaced as `VarIntError.Overflow` and `VarIntError.Truncated`)
  and boundary test vector structure (7-bit group boundaries up to `u64::MAX`).

Intentionally out of scope (not ported): ZigZag and signed LEB128
(`encode_zigzag`, `decode_zigzag`, `zigzag`/`unzigzag`, `*_signed`), `u8`/`u16`/
`u32` generic targets, BMI2 `pdep`/`pext` and CPUID `native-optimizations` build
dispatch (`build.rs`), AVX2/SSSE3/AVX-512-specific intrinsic paths, and raw-
pointer `*_unsafe` entry points that read beyond slice length. Lookup-table
pair compaction ideas from `src/decode/lookup.rs` were analyzed and benchmarked
in prototypes, then replaced by measured `V128` block classification/widening
and direct scalar loops (see [Performance notes](#performance-notes)).

## Installation and import

```sh
moon add justjavac/varint
```

In your package `moon.pkg`:

```text
import {
  "justjavac/varint",
}
```

Consumers do not need to enable experimental packages themselves;
`justjavac/varint` encapsulates its own `moonbitlang/core/simd` import and
`allow-experimental-packages` option. Production `moon.mod` declares no external
dependencies.

## Public API

All offsets are zero-based **byte offsets relative to the supplied `BytesView`**
(never absolute indices into a backing `Bytes`). `Int` is `Int32` on MoonBit's
current native/wasm/js integer representation.

| Declaration | Signature | Summary |
| --- | --- | --- |
| `VarIntError` | `pub(all) suberror` deriving `Eq`, `Debug`, with `Show` and `to_string()` | `Truncated(offset~ : Int)`, `Overflow(offset~ : Int)`, `InvalidCount(count~ : Int)` |
| `encode_u64` | `(value : UInt64, simd~ : Bool = true) -> Bytes` | Canonical minimal LEB128 in fresh exact-length `Bytes` (`1..10` bytes) |
| `decode_u64` | `(input : BytesView, at~ : Int = 0, simd~ : Bool = true) -> (UInt64, Int) raise VarIntError` | Decodes one value starting at view byte `at`; returns `(value, bytes_consumed)` |
| `encode_u64s` | `(values : Array[UInt64], simd~ : Bool = true) -> Bytes` | Concatenated canonical LEB128 of `values` in one exact-length fresh `Bytes` |
| `decode_u64s` | `(input : BytesView, count : Int, simd~ : Bool = true) -> Array[UInt64] raise VarIntError` | Decodes exactly `count` values from view byte `0` into a fresh `Array[UInt64]` |

`bytes_consumed` is the **number of octets consumed** (`1..10`), **not** the next
offset. To iterate values manually:

```mbt check
///|
test "iterate values by accumulated byte offset" {
  let stream = @varint.encode_u64s([10UL, 300UL, 0UL])
  let (a, ua) = try! @varint.decode_u64(stream, at=0)
  let (b, ub) = try! @varint.decode_u64(stream, at=ua)
  assert_eq((a, b), (10UL, 300UL))
  assert_eq(ua + ub, stream.length() - 1)
}
```

There is intentionally no separate `size` function (canonical length of `v` is
`encode_u64(v).length()`). If you only need the wire length without allocating,
it is `1` for `0` and `(bit_length(v) + 6) / 7` otherwise (up to `10`).

## State, ownership, and aliasing

- **Pure and non-consuming**: no function mutates `input`, `values`, or any global
  state. Lookup tables (`mask7_u64`) are module-level immutable-after-init tables
  allocated once at program startup, never mutated.
- **Fresh outputs, caller-owned**: every `encode_u64`, `encode_u64s`, and
  `decode_u64s` returns a newly allocated `Bytes` or `Array[UInt64]`. Returned
  arrays from separate calls never share backing storage, and no returned value
  aliases `input` or `values`. Mutating a returned `Array[UInt64]` affects only
  that array.
- **Zero-copy transfer without aliasing**: `encode_u64` and `encode_u64s` compute
  exact byte length in a pass 1, allocate ONE exact-length `FixedArray[Byte]`,
  write into it in pass 2, and convert with `unsafe_reinterpret_as_bytes()`. That
  conversion is zero-copy; safety holds because the mutable `FixedArray` is a
  local variable that is never mutated or aliased after conversion (the same
  ownership-transfer idiom used in core `compress`/`buffer` internals). Nothing
  is padded, sliced, or copied afterward.
- **`decode_u64` aliasing**: reads `input` in place through its backing `Bytes`
  at `input.start_offset() + relative_index` (or view-relative unsafe readers),
  respecting view bounds. Unaligned subviews (`start_offset()` not a multiple of
  8 or 16) are fully supported and tested.

## Error rules and exact offsets

For `u64` LEB128, octets `0..8` carry 7 data bits each (bits `0..62`), and octet 9
(the 10th octet) may only be `0x00` (bit 63 is `0`) or `0x01` (bit 63 is `1`).
Any other 10th octet (`0x02..0x7F` data overflow or `0x80..0xFF` continuation set)
cannot encode a `UInt64`. Canonical writers never emit non-minimal octet runs,
but decoders **accept valid overlong encodings** up to 10 octets.

### `decode_u64(input, at~, simd~)` rules

View bounds are checked **before** reading each octet `i` (`i = 0..9`), at
view-relative position `pos = at + i`:

1. **Entry check**: if `at < 0` or `at >= input.length()`, raise
   `Truncated(offset=at)` -- `offset` is the supplied `at` itself:
   - `at = -1` on any view (including empty): `Truncated(offset=-1)`.
   - `at = 0` on empty view (`length = 0`): `Truncated(offset=0)`.
   - `at = input.length()` on non-empty view: `Truncated(offset=input.length())`.
   - `at = input.length() + 1` (`> input.length()`): `Truncated(offset=at)`
     (so `offset` is `at`, which can exceed `input.length()`).
2. **Missing next octet inside value**: if view ended before octet `i` is
   present (`pos >= input.length()` after continuing bytes), raise
   `Truncated(offset=pos)` where `pos == input.length()`. Because octets are
   read sequentially, `Truncated.offset` equals `input.length()` whenever the
   view runs out mid-value (it is view-relative, never `start_offset() + length`).
3. **10th octet check (`i == 9`, present inside view at `at + 9`)**:
   - `octet` is `0x00` or `0x01`: returns `(value_with_bit63, 10)`.
   - Any other byte (`0x02..0x7F` or `0x80..0xFF`): raises
     `Overflow(offset=at + 9)`, **even if `at + 10 == input.length()`** (the 10th
     octet is present, so `Overflow` applies once read).
4. **Terminator (`i < 9`)**: if `(octet & 0x80) == 0`, return
   `(value, i + 1)`; otherwise continue to next octet.

Precedence summary: **missing 10th octet -> `Truncated`; present invalid 10th
octet -> `Overflow`**. Nine `0x80` continuation octets at the end of the view
raise `Truncated(offset=input.length())`; ten `0x80` octets raise
`Overflow(offset=at + 9)` even when the view ends immediately after them.

Worked examples (`at = 0` unless stated):

| Input bytes | Result (`simd` either) |
| --- | --- |
| `b""` | `Truncated(offset=0)` |
| `b"\x00"` | `(0UL, 1)` |
| `b"\xAC\x02"` | `(300UL, 2)` |
| `b"\x80"` | `Truncated(offset=1)` |
| `b"\x80\x00"` | `(0UL, 2)` (valid overlong) |
| `0x80` x 9 (`length = 9`) | `Truncated(offset=9)` (10th octet missing) |
| `0x80` x 9 + `0x00` | `(0UL, 10)` (valid overlong 10th octet `0`) |
| `0x80` x 9 + `0x01` | `(0x8000000000000000UL, 10)` (bit 63 set) |
| `0x80` x 9 + `0x02` | `Overflow(offset=9)` |
| `0x80` x 9 + `0x80` | `Overflow(offset=9)` (present 10th octet not `0`/`1`, even at exact view end) |
| `0x80` x 9 + `0xFF` | `Overflow(offset=9)` |
| `0xFF` x 9 + `0x01` | `(0xFFFFFFFFFFFFFFFFUL, 10)` |
| `b"\x81\x01"` at `at = -1` | `Truncated(offset=-1)` |
| `b"\x81\x01"` at `at = 2` (`length = 2`) | `Truncated(offset=2)` |

### `decode_u64s(input, count, simd~)` rules

- `count < 0`: raises `InvalidCount(count=count)` **before inspecting `input`**
  (even on an empty `input`).
- `count == 0`: returns `[]` immediately **without touching `input`**.
- Decodes exactly `count` consecutive values starting at view-relative byte
  offset `0`. **Trailing bytes after the `count`-th value are ignored entirely**
  (not read or validated -- trailing unterminated `0x80` bytes or garbage after
  the requested values do not cause an error).
- On any error, raises `VarIntError` and returns **no partial array**:
  - `Truncated.offset` is the **view-relative stream byte position where the next
    octet was needed**. Because decoding advances contiguously from byte `0` and
    `pos` only advances by 1 while `< input.length()`, `pos` never exceeds
    `input.length()`, so this equals `input.length()` (for example, `count = 1`
    on empty `input` gives `Truncated(offset=0)`; a truncated `k`-th value gives
    `Truncated(offset=input.length())`). Truncated vs Overflow precedence on a
    10th octet is identical to `decode_u64`: nine continuation octets followed
    by view end give `Truncated(offset=input.length())`, while a present 10th
    octet `0x80` gives `Overflow` at that 10th octet's stream byte index.
  - `Overflow.offset` is the view-relative stream byte index of the overflowing
    10th octet (`value_start + 9`, where `value_start` is the byte offset in
    `input` where that value began).
- Errors and returned values are identical for `simd=true` and `simd=false` on
  every backend.

## Comparison with `moonbitstack/moonvar/leb128` (`@mv`, 0.4.0)

`moonbitstack/moonvar` 0.4.0 (`leb128` subpackage, Apache-2.0, copyright Leo
Cheng) is a development-only comparison dependency in `benchmarks/varint/`. It
is never imported by `justjavac/varint` or by `varint/*_test.mbt` tests. All
cross-checks below run on all four backends in `benchmarks/varint/moonvar_cross_wbtest.mbt`.

### API differences

| Feature | `justjavac/varint` | `moonbitstack/moonvar/leb128` (`@mv`) |
| --- | --- | --- |
| Single encode | `encode_u64(UInt64, simd~) -> Bytes` | `encode(UInt64) -> Bytes` (canonical output identical for all `UInt64`) |
| Canonical size | via `encode_u64(v).length()` | `size(UInt64) -> Int32` public API |
| Buffer append | not provided (returns owned `Bytes` or bulk `Bytes`) | `write(@buffer.Buffer, UInt64) -> Unit` appends into caller `Buffer` |
| Single decode | `decode_u64(BytesView, at~ : Int, simd~) -> (UInt64, Int) raise VarIntError` | `decode(BytesView, at~ : Int32 = 0) -> (UInt64, Int32) raise Refused` -- `at=` call label and `(value, used_octets)` tuple layout match ours (`at` view-relative byte offset, `used` octets consumed) |
| Bulk sequences | `encode_u64s(Array[UInt64]) -> Bytes`, `decode_u64s(BytesView, Int, simd~)` | No bulk array API in `leb128`; bulk `moonvar` benchmark adapters loop `@mv.write` into a `Buffer` or `@mv.decode` per element |
| Signed / ZigZag | Out of scope | `encode_signed`, `decode_signed`, `size_signed`, `zigzag`, `unzigzag` |
| Error type | `VarIntError` (`Eq`, `Debug`, `Show`, `to_string`) with `offset~` / `count~` fields | `Refused` suberror: `Truncated(String)` (message string, no byte offset field) and `Exceeded(limit~ : Int32, got~ : Int32)` |

### Semantic differences on overflow

- **10th octet `0x02..0x7F` (MSB clear, value bits above bit 63)**:
  - Ours raises `Overflow(offset=at + 9)` (strict `u64` overflow, matching
    upstream `varint-simd`).
  - `@mv.decode` computes `out | ((octet & 0x7f) << 63)` in `UInt64`. In a 64-bit
    shift left by `63`, all bits above bit 0 of `(octet & 0x7f)` are shifted out
    of the 64-bit register, so high data bits are **silently dropped** (for
    example `0x02` contributes `0` and `moonvar` returns `(value_without_top_bits, 10)`
    without error; odd 10th octets like `0x03` contribute only bit 63). This is
    explicitly tested in `benchmarks/varint/moonvar_cross_wbtest.mbt`.
- **10th octet `0x80..0xFF` (continuation bit set on 10th octet)**:
  - Ours raises `Overflow(offset=at + 9)` as soon as the 10th octet is read and
    found not to be `0x00`/`0x01` (even if the view ends right after it).
  - `@mv.decode` checks `used >= limit` (`10`) at the **top of the next loop
    iteration**, so after reading a 10th continuation octet it loops once more
    and raises `Exceeded(limit=10, got=11)` -- a different error variant
    (`Exceeded` rather than `Overflow`) and payload (`limit`/`got` rather than
    byte `offset`). Its `used >= limit` check also runs before its EOF check on
    that extra iteration.
- **Where semantics agree (verified on all 4 backends)**: all canonical `u64`
  encodings and all valid overlong encodings of `<= 10` octets whose 10th octet is
  `0x00` or `0x01` produce identical `(value, bytes_consumed)` results.

## Backend portability and `simd` dispatch matrix

`simd=false` never executes `V128` vector instructions in our kernels (it uses
scalar loops/SWAR-free byte logic on all backends). `simd=true` is a **request**:
short remainders and non-vector backends can take documented scalar paths, and
vector loads are only executed when their full width fits inside the `BytesView`.

| Function | `native` (`simd=true`) | `wasm` (`simd=true`) | `wasm-gc` (`simd=true`) | `js` (`simd=true`) | `simd=false` (all backends) |
| --- | --- | --- | --- | --- | --- |
| `encode_u64` | Exact-size byte loop (`leb128_size_loop` + direct byte stores) | Same exact-size byte loop | Same exact-size byte loop | Same exact-size byte loop | Same exact-size byte loop |
| `decode_u64` | `V128` 16B load + `i8x16_bitmask` when `>= 16` view bytes remain (plus `pext56` extraction); 8B SWAR load + MSB mask when `8..15` remain; scalar loop for `< 8` remaining and 8B all-continuation prefixes | Same `V128` + SWAR + scalar structure (`i8x16.bitmask` is a native Wasm instruction) | Scalar byte loop (`simd` ignored) | Scalar byte loop (`simd` ignored) | Scalar byte loop |
| `encode_u64s` | Pass 1 `V128` `i32x4` length kernel for groups of 4 `u32` values (scalar `leb128_size_loop` for groups with values `>= 2^32` and `< 4` tail); pass 2 shared exact-size inline byte-store loop | Same `V128` `i32x4` pass 1 + shared pass 2 | Scalar pass 1 + shared pass 2 | Scalar pass 1 + shared pass 2 | Scalar pass 1 + shared pass 2 |
| `decode_u64s` | `decode_u64s_vector_linear`: `V128` 16B load + `i8x16_bitmask` per 16-value block when `>= 16` values and `>= 16` bytes remain; `m == 0` blocks widen 16 bytes to 16 `u64`s with `V128` `i16x8`/`i32x4`/`i64x2` extension chains; mixed blocks decode inline 16-value scalar spans; inline scalar loop for remaining `< 16` values | Same `decode_u64s_vector_linear` (`V128` block scan + `m == 0` widening + inline scalar spans/tail) | Scalar inline loop (`simd` ignored) | Scalar inline loop (`simd` ignored) | Scalar inline loop |

Every `V128` load is guarded by `n - pos >= 16` (or `n - at >= 16`) on view-relative
positions, so a vector load never touches bytes outside `input` even when `input`
is a small slice of a larger backing buffer. 8-byte SWAR reads (`unsafe_read_uint64_le`
at view offset inside backing) are guarded by `rem >= 8` and never cross the view
end. Masked table reads (`mask7_u64.unsafe_get(used)`) use fixed length-9 tables
with `used` proven in `1..8` beside the call (`unsafe_get` index in `1..8` is a
subset of `0..8`).

Note on native lowering: on Windows MSVC native C, portable `moonbitlang/core/simd`
wrappers and `UInt64::clz` can lower through scalar C helper bodies rather than
direct single hardware instructions (`clz` uses a non-inlined software binary
search when `__builtin_clz` is unavailable). Dispatch choices below follow
measured whole-operation timings on this toolchain rather than assuming
intrinsic costs.

## Algorithm and kernel notes

- **`leb128_size_loop`**: canonical octet count via `value >> 7` until `< 0x80`
  (`1..10`). On native MSVC this measured ~3x faster than `clz`-based bit-length
  sizing (`(64 - clz(value | 1) + 6) / 7`) because MSVC's non-builtin `clz` path
  is a non-inlined software function with a nibble table. Correctness of sizing
  is verified against an independent loop oracle and `@mv.size` / Python oracle.
- **`encode_u64s` pass-1 `V128` `i32x4` length kernel**: for four `u32`-fitting
  values packed into `i32x4` lanes, computes `1 + (x > 127) + (x > 16383) +
  (x > 2097151) + (x > 268435455)` using sign-bit bias XOR (`0x80000000`) with
  `i32x4_gt_s` (signed compare on biased lanes = unsigned compare on original
  `u32`) and `i32x4` add/sub on `-1` masks. Accumulates up to 4096 vectors per
  horizontal sum (max lane sum `20480`, no overflow). Values `>= 2^32` are sized
  by `leb128_size_loop` so mixed `u64` sequences are exact.
- **`pext56` 3-stage butterfly** (used in `decode_u64_vector`): branchless SWAR
  equivalent of `pext(w, 0x7F7F7F7F7F7F7F7F)` specialized to the constant
  7-bit-per-byte mask. Three mask-and-shift-right-or stages (`>> 1`, `>> 2`,
  `>> 4`) compress eight 7-bit byte fields into 56 contiguous bits with pure
  shifts and masks (no BMI2 `pext`, no lookup table memory in the butterfly).
  `pext56` plus `mask7_u64[len]` extracts `1..8` octet groups in one operation
  without an octet loop. Derived and verified bit-by-bit in unit tests on all
  64 input bit positions plus 50,000 random `UInt64` words.
- **`decode_u64` `V128` path**: loads 16 view-bounded bytes into `V128` and takes
  `i8x16_bitmask` (bit `k` = byte `k` MSB = continuation bit). `m == 0` is an
  immediate 1-byte return; `m == 0xFFFF` or `used > 10` is an immediate proven
  `Overflow(offset=at + 9)` (byte 9 has MSB set and `at + 9 < at + 16 <= n`);
  otherwise `used = ((~m) & 0xFFFF).ctz() + 1` locates the first terminator.
- **`decode_u64s` `V128` block widening**: when 16 consecutive bytes have no MSB
  set (`m == 0`), they are 16 independent 1-octet values (`0..127`) already
  aligned at lane positions `0..15`, so `V128` zero-extension widening
  (`i16x8` -> `i32x4` -> `i64x2`) converts all 16 bytes to `UInt64` values without
  any byte compaction or shuffle.

## Performance notes

Measured numbers for publication belong in [`BENCHMARK.md`](BENCHMARK.md) and
[`BENCHMARK-DATA.json`](BENCHMARK-DATA.json) (generated from complete CI runs).
The figures below are **local dry-run context only** from this Windows machine's
native MSVC release build and local Wasm release runs (`--release
--no-parallelize`, core ~100 ms calibration with 10 batch samples), with
forward and reversed (`VARINT_BENCHMARK_REVERSE=1`) native runs checked to
ensure conclusions do not depend on measurement order. Local numbers are not a
CI snapshot and CV >= 5% values are noisy.

Honest strengths observed locally:

- **Bulk decode (`dec-seq`) vs `moonvar`**: `own-simd` was roughly **10x to 31x
  faster than `moonvar`** on native (and `own-scalar` ~15x to 27x faster), and
  roughly **3.8x to 8.5x faster than `moonvar`** on Wasm across all 12 `dec-seq`
  cases (all CVs mostly 2-5%). Main reason: `moonvar` decodes via a raising
  single-value call `@mv.decode` per element inside `try!` (with per-element
  error-union tuple allocation on native MSVC), whereas `decode_u64s` decodes
  `count` values in one call with inline loops and `Array[UInt64]` allocation
  amortized across the whole call.
- **Bulk encode (`enc-seq`) vs `moonvar`**: `own-simd` beat `moonvar` on all 12
  cases on both native and Wasm (native `own-simd/moonvar` ratios ~0.20-0.30 on
  `0..255` and `u32` distributions and ~0.44-0.52 on mixed `UInt64`; Wasm ratios
  ~0.35-0.77). `own-simd` beat `own-scalar` on all 12 `enc-seq` cases in native
  forward runs (~0.28x at `4096:0` and ~0.60x at `4096:2` where the `V128` pass-1
  length kernel shines; ~0.81-0.94 on mixed `param=1`).
- **Single encode (`enc-one`)**: both `own-scalar` and `own-simd` were ~2.7x to
  3.3x faster than `moonvar` `encode` on native (~58-63 ns vs ~158-206 ns) and
  ~2.4x to 3.7x faster on Wasm (~38-45 ns vs ~98-168 ns), because one exact-size
  `FixedArray` allocation replaces `Buffer()` growth plus `to_bytes()`.
- **Wasm single decode (`dec-one`)**: `own-simd` (`i8x16.bitmask` path) beat
  `moonvar` on all 6 cases (~0.73-0.88 ratio, ~31-37 ns vs ~41-43 ns) and was
  faster than `own-scalar` on 4 of 6 cases.
- **Pure 1-byte (`< 0x80`) bulk runs**: local micro-benchmarks showed the `V128`
  `m == 0` widening block decoding ~16 one-byte values in one pass at roughly
  2x the throughput of the scalar loop (~2.2 us vs ~4.6 us per 4096 values).

Honest weak cases and caveats:

- **Single-value `dec-one` on native MSVC is allocation-bound**: a function
  returning `(UInt64, Int) raise VarIntError` returns its tuple through the C
  error union pointer, allocating the tuple with `moonbit_malloc` on every
  success, on top of benchmark `try!` and `bench.keep` costs. Local `dec-one`
  times cluster near ~66-70 ns for all three implementations (`own-simd`,
  `own-scalar`, `moonvar`) with ratios near 1.0 (mostly within noise). Do not
  expect single-value native decode SIMD to show a large ratio there.
- **`own-simd` vs `own-scalar` on mixed bulk decode**: for random `0..255` or
  `u32` mixes that are not all-`<0x80`, `m == 0` blocks are infrequent, so
  `decode_u64s(simd=true)` mostly executes its inline scalar spans with a `V128`
  bitmask check per 16 values. Locally on native it was mostly tied or modestly
  faster/slower than `own-scalar` (ratios roughly 0.86-1.07, with `4096:2`
  ~1.07 on one local run); on Wasm `dec-seq` `own-simd` was close to `own-scalar`
  (~1.0-1.18). The `V128` block scan is kept for its large win on `< 0x80`-heavy
  streams and because `V128` scan overhead once per 16 values is small.
- **`enc-seq` on Wasm with `u64`-heavy `param=1`**: when every group of four
  values contains a value `>= 2^32` (as in benchmark `param=1` with `i % 4`),
  `encode_u64s` `V128` pass-1 `u32` fast path is bypassed by the `else` scalar
  fallback for those groups. On Wasm this made `own-simd` ~1.18-1.34x `own-scalar`
  time on `param=1` (while still ~1.3-2x faster than `moonvar`).
- **Overlong inputs are not rejected for non-minimality**: callers requiring
  canonical-only wire forms must compare `bytes_consumed` with
  `encode_u64(value).length()` themselves.

## Benchmark methodology summary

Comparison adapter code lives in
`benchmarks/varint/benchmark_wbtest.mbt` (72 cases per backend = 24 shapes x 3
labels `own-scalar`, `own-simd`, `moonvar`, names
`<workload>:<implementation>:<size>:<param>`; reverse order via
`VARINT_BENCHMARK_REVERSE=1`). Inputs are deterministic and prebuilt outside
timed closures; every case runs `verify()` outside timing before `bench.bench`
and asserts equivalence against independent concatenations of `@mv.encode` or
original `values`. Case results are kept with `bench.keep`.

- `enc-one` (`size` = canonical length `L` in `{1,2,3,5,8,10}`, `param` = variant
  `0`/`1`): prebuilt `value` of exact length `L` at `1/4` or `3/4` of `[lo, hi]`.
  `own-scalar` `encode_u64(v, simd=false)`, `own-simd` `encode_u64(v, simd=true)`,
  `moonvar` `@mv.encode(v)`. All three allocate their returned `Bytes` inside the
  timer (symmetric) and `bench.keep` the `Bytes`.
- `dec-one` (`size` = view length `V` in `{10,16,32}`, `param` = `at` in `{0,1}`):
  fixed canonical 7-octet value at byte `at`, other bytes filled with `0x55`.
  All three decode `input[:]` at `at` returning `(UInt64, Int)` (`Int32` for
  `@mv`), with `try!` unwrapping raising decodes uniformly and `bench.keep` on
  the result tuple inside the timer (symmetric).
- `enc-seq` (`size` = `N` in `{128,4096,65536}`, `param` = distribution `0,1,2`):
  prebuilt `values` from seeded xorshift64 (`param=0` `r & 0xFF`; `param=1` by
  `i % 4` `r & 0x7F`, `r & 0x3FFF`, `r & 0xFFFFFFFF`, `r`; `param=2`
  `r & 0xFFFFFFFF`). `own-scalar`/`own-simd` call `encode_u64s` returning fresh
  exact `Bytes`. `moonvar` adapter `moonvar_encode_seq` allocates a fresh
  `@core_buf.Buffer()` inside the timer, calls `@mv.write(buf, v)` for each value,
  and returns `buf.to_bytes()`. Fresh output allocation is inside the timer for
  all three labels, and `verify()` also compares all three outputs to a fresh
  concatenation of per-value `@mv.encode` results.
- `dec-seq` (`size` = `N`, `param` = distribution): prebuilt `stream` outside
  timing. All three allocate a fresh `Array[UInt64]` of length `N` inside each
  timed iteration (`decode_u64s(stream[:], N, simd=...)` vs
  `moonvar_decode_seq` looping `try! @mv.decode(view, at=offset)` with running
  stream byte offset) and `bench.keep` the array.

Core benchmark summaries report microseconds; report conversion to nanoseconds
multiplies by `1000`.

## Tests and verification

Production black-box tests (`varint/*_test.mbt`) use only `@varint` and core
builtins (no third-party packages; `varint/moon.mod` has zero external imports):

- `vectors_test.mbt`: **2,821** independent Python-oracle vectors (191 group-edge
  boundaries, 630 exact-length min/mid/max/random vectors across lengths `1..10`,
  2,000 seeded random distributions) generated by an offline Python script and
  cross-checked by an independent Python LEB128 decoder. Tested for `encode_u64`
  byte equality (`simd=true/false`), `decode_u64` round trips from plain views
  and unaligned subviews (`start_offset() != 0`), and **poisoned-backing prefix
  truncation** (a `0x00` terminator placed immediately outside the view slice
  proves no load ever crosses `input.length()`).
- `varint_test.mbt`: canonical boundaries, valid overlong forms up to 10 octets
  (`b"\x80\x00"`, 10-octet `0`), exact `Truncated`/`Overflow`/`InvalidCount`
  variants and `offset`/`count` fields, `at` offsets `-1, 0, 1, n-1, n, n+1`,
  10th octets `0x00, 0x01, 0x02, 0x7F, 0x80, 0xFF`, `Truncated`-before-`Overflow`
  precedence, length sweeps `1..40` with every interior terminator position,
  bulk partial counts, ignored trailing garbage, mid-stream bulk error stream
  offsets on SIMD and scalar paths, and exact error-offset checks across all
  65,536 16-bit continuation-mask patterns. Fuzz tests cover **50,000** random
  byte buffers across multiple `at` offsets (never panicking outside
  `VarIntError`, asserting exact `simd=true == simd=false == reference oracle`
  equality) plus **3,000** random value sequences round-tripped at view offsets
  `0, 1, 3, 15` with random corruption/truncation oracles.
- Whitebox tests (`varint/*_wbtest.mbt`): bit-by-bit `pext56` and `mask7_u64`
  formula checks, `leb128_size_loop` vs independent oracle over 100,000 values,
  `store_sixteen_u8_as_u64` lane/neighbor bounds checks, `encode_u64s_size_vector`
  parity with scalar sums across chunk-flush boundaries, and direct private
  parity of `decode_u64_vector`/`decode_u64s_vector_linear` with scalar kernels.
- Cross-package `moonvar` checks (`benchmarks/varint/moonvar_cross_wbtest.mbt`,
  run via `moon -C benchmarks test --target all varint` on all 4 backends):
  60,000+ canonical value encode/size/decode comparisons against `@mv`, valid
  overlong and 10th-octet `0`/`1` comparisons against `@mv.decode`, canonical
  stream `at` progression and bulk sequence parity against `@mv.decode`, and
  explicit tests of the documented overflow semantic differences.

Local verification performed:

- `moon check ./varint --target all --deny-warn` (0 warnings on all 4 targets).
- `moon test ./varint --target all`: all pass -- **26** tests on `native`, **26**
  on `wasm`, **21** on `wasm-gc`, **21** on `js` (whitebox SIMD-only tests are
  gated to `native`/`wasm` targets by `moon.pkg` `targets`, so `wasm-gc`/`js` run
  the black-box, vector-size-free, and shared size whitebox tests).
- `moon test ./varint --target native --enable-coverage`: production native line
  coverage **99.50%** (`200/201` covered production lines from filtered
  Cobertura over the explicit `varint` `.trace.source` files and current native
  runtime logs; the single uncovered production line is the intentional `abort`
  guard for encoded totals above `Int32` maximum byte length, which cannot be
  exercised without terminating the test process).
- Scoped benchmark checks/tests pass on all 4 backends; native `--release
  --no-parallelize` dry run exits `0` and emits exactly the **72** expected
  unique `BENCHMARK_RESULTS` case names (verified in forward and reverse order).


## Performance summary (CI snapshot)

Measured on GitHub Actions across three systems (`linux` x86-64, `macos` ARM64 Apple M1,
`windows` x86-64) and four backends (`native`, `wasm`, `wasm-gc`, `js`), 72 cases per
backend (864 measurements) on source commit
[`c2160bd`](https://github.com/justjavac/moonbit-simd/commit/c2160bd95a413e1f2b3a8b77ed53c73049a985bb)
from [CI run 51632018512](https://github.com/justjavac/moonbit-simd/actions/runs/51632018512)
(attempt 1, all three OS records from this one run). Full data is in
[BENCHMARK.md](BENCHMARK.md) and [BENCHMARK-DATA.json](BENCHMARK-DATA.json).
All units are ns per call; ratios above 1 mean ours faster. Single-varint cases have
high CV noise (`*` marks CV >= 5%; on `js` ~44% of cases have CV >= 5%).

- **Strong:** Bulk decode `dec-seq` beats `moonvar` by **3.8-10.2x native** medians (8.9-10.2x tiny values), **4.1-8.0x `wasm`**, and **1.5-2.6x `wasm-gc`**, because ours decodes `count` values in one inline loop with no per-element raising call or boxed `(UInt64, Int32)` tuple, whereas `moonvar` is called once per element in a loop. Single `enc-one` encode beats `moonvar` by **2.6-3.3x native** and **2.6-4.1x `wasm`** (exact-size single buffer + zero-copy return vs `moonvar` encode).
- **Weak / SIMD not helping:**
  - **Bulk decode gains almost nothing from SIMD over our own scalar** (`SIMD/sc` ~0.95-1.04): the vector `m == 0` widening path needs 16 consecutive 1-octet values, but `param=0` values are `0..255` (half are 128-255, two-octet LEB128 starting with `0x80..0xFF`), so `m == 0` occurs in ~1 of 65,536 blocks. Mixed blocks run the same scalar loop as `own-scalar` plus a `V128` bitmask check. The `dec-seq` win over `moonvar` is from bulk API structure, not SIMD. `dec-one` is also near parity (~1.0-1.14x on native, ~1.0x on `js`) due to per-call error-union tuple return overhead.
  - **`enc-seq` bulk encode on `js` is ~1.15-1.45x slower than `moonvar`** (`0.69-0.87x`): our two-pass exact sizing adds a full extra pass of `UInt64` `>> 7` loops which on `js` are BigInt operations per value, outweighing single-allocation benefits over `Buffer` + `to_bytes()`.
  - **Mixed `param=1` disables vector pass-1 sizing by alignment:** full-`u64` values sit at indices `i % 4 == 3` while SIMD groups are `[4k, 4k+3]`, so **every group of 4 has a value `>= 2^32` and 0% of groups enter the vector kernel**  -  SIMD/scalar pass-1 gains drop to ~1.08-1.12x on native and fall to **0.75-0.82x (slower)** on `wasm` from wasted group prechecks (overall `enc-seq` still beats `moonvar` on native/`wasm` by ~1.3-2.8x). `encode_u64` uses the same byte loop for both `simd` settings by measurement (`SIMD/sc` ~1.0).

## License

MIT (`LICENSE`), copyright 2026 justjavac, with required upstream attribution in
`LICENSE` and `NOTICE`. Upstream `varint-simd` portions are adapted under the
MIT license option from upstream `MIT OR Apache-2.0`; the verbatim upstream MIT
license text (Copyright (c) 2020 Andrew Sun) is in `LICENSE-MIT`.
