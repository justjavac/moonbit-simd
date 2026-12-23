# justjavac/csv

Pure MoonBit SIMD RFC 4180 CSV structural indexing and row parsing, ported from
upstream **`simdcsv` 0.2.2** (package `simdcsv` in `Cargo.toml`, author **Jagtesh
Chadha**, Apache-2.0).

- Upstream repository: <https://github.com/jagtesh/simdcsv>
- Pinned revision:
  [`d4046e4f3375ee3fd53d81c5eee65420faed02d9`](https://github.com/jagtesh/simdcsv/tree/d4046e4f3375ee3fd53d81c5eee65420faed02d9)
- Upstream language and layout at this revision: **Rust** (`src/parser.rs`). The
  repository was originally a C++ SIMD CSV parser (inspired by
  [simdjson](https://github.com/lemire/simdjson) and Daniel Lemire / Geoff
  Langdale's CSV work) and was migrated to Rust before this commit; `MIGRATION.md`
  upstream documents that C++ to Rust rewrite. This port is based on the Rust
  `src/parser.rs` at the pinned commit, not the older C++ headers.
- Upstream scope: upstream's `parse_csv` is a fast **stage-1** structural pass
  that returns `ParsedCsv { indexes }` — positions of unquoted `,` and `\n`
  bytes — and leaves strict field-quote validation, `""` unescaping, CRLF
  materialization, and UTF-8 string decoding to higher-level consumers. The
  CLI's `--dump` loop slices consecutive raw `indexes` directly and does not
  unescape. Upstream `MIGRATION.md` explicitly lists CRLF support and field
  extraction as future work / not enabled in the Rust rewrite.

This MoonBit module keeps upstream's two-level structure explicit:

1. `find_separators` — upstream's stage-1 parity bitmask separator index pass.
2. `parse` — strict RFC 4180 decode to `Array[Array[String]]` built on the
   stage-1 separator index pass, with `""` unescaping, CRLF handling, strict
   quote validation (`CsvError`), and UTF-8 decoding via core `encoding/utf8`.

## Installation

```sh
moon add justjavac/csv
```

In `moon.pkg`:

```text
import {
  "justjavac/csv",
}
```

Production code imports `moonbitlang/core/simd` (experimental package, already
declared in this module's `moon.pkg`) and `moonbitlang/core/encoding/utf8`.

## Public API

| Declaration | Signature | Summary |
| --- | --- | --- |
| `CsvError` | `pub(all) suberror CsvError { UnclosedQuote(Int32), InvalidQuote(Int32), InvalidUtf8(Int32) }` | Strict `parse` failures; payload is view-relative byte offset (`Eq`, `Debug`). |
| `find_separators` | `pub fn find_separators(data : BytesView, delimiter~ : Byte = b',', simd~ : Bool = true) -> Array[Int32]` | Unquoted `delimiter` and `\n` byte positions (ascending, view-relative). |
| `parse` | `pub fn parse(data : BytesView, delimiter~ : Byte = b',', simd~ : Bool = true) -> Array[Array[String]] raise CsvError` | Strict RFC 4180 rows of owned strings. |

### Examples

```mbt nocheck
// Structural index positions only (stage 1, like upstream ParsedCsv.indexes).
let data = b",\"foo\"\"bar,\",x\r\n"
let seps : Array[Int32] = @csv.find_separators(data) // [0, 12, 15]

// Full RFC 4180 rows with strict validation, unescaping, and CRLF handling.
let rows : Array[Array[String]] = @csv.parse(b"\"a,b\",\"c\"\"d\"\r\nx,y\n")
// [["a,b", "c\"d"], ["x", "y"]]
```

All returned positions, and all `CsvError` offsets, are **byte offsets relative
to the supplied `BytesView`** (`0` is `data[0]`), never offsets into the backing
`Bytes` and never UTF-16 code-unit indices.

## `find_separators` contract (upstream stage 1)

`find_separators` matches the bitmask parity logic of upstream `parser.rs`
(`cmp_mask_against_input`, `find_quote_mask`, `flatten_bits`,
`process_tail_scalar`) and `parse_csv`'s `indexes` array:

- Returned positions are the separator **bytes themselves**: every unquoted
  `delimiter` byte (default `b','`) and every unquoted `b'\n'` byte.
- A `\r` of an unquoted `\r\n` pair is not a separator unless `delimiter` is
  `b'\r'`; the `\n` immediately after it is reported either way. A lone `\r` is
  not a separator unless `delimiter` is `b'\r'`.
- `\r` and `\n` inside quotes are **not** separators.
- Positions are ascending, strictly increasing view-relative `Int32` byte
  offsets. Empty or separator-free input returns an empty array (including
  non-UTF-8 input: this pass is pure byte-level and does not validate UTF-8).
- Every `"` toggles quote parity. Escaped quotes `""` inside a quoted field
  toggle twice (`inside -> outside -> inside`), so commas or newlines after a
  `""` pair remain correctly classified. In upstream's inclusive prefix-XOR
  mask (`clmul` of `q` with all-ones XOR carry), bit `i` of the inside mask is
  `1` on an opening quote and `0` on a closing quote, and on the two adjacent
  bytes of a `""` pair the bits are `0` then `1` — but both are `"` bytes, so no
  delimiter or newline position is affected. Non-quote positions strictly
  between opening and closing quotes always carry bit `1`.

**Unvalidated quote parity caveat.** Like upstream stage 1, `find_separators`
toggles on *every* `"` byte, including quotes appearing mid-way through an
unquoted field. For `b"ab\"cd,ef"` the comma is treated as inside quotes and
`find_separators` returns `[]`, whereas `parse` rejects the input with
`InvalidQuote(2)`. Upstream separates this fast index stage from
validation; this port preserves that separation and documents it rather than
silently changing `find_separators` into a grammar parser.

`find_separators` accepts any `delimiter` byte except `b'"'` (for which it
aborts, because a delimiter that is itself the parity-toggling quote byte makes
the stage-1 contract ambiguous). `b'\n'`, `b'\r'`, `b'\x00'`, `b'\t'`, `b';'`
are all accepted.

## `parse` contract (strict RFC 4180 decode)

`parse` runs the stage-1 separator index pass (`find_separators` logic selected
by `simd`) to locate unquoted `delimiter` and `\n` boundaries, then validates
and materializes every field slice strictly. On inputs accepted by `parse`,
every field slice contains an even number of `"` bytes and every preceding
field slice does too; therefore pure quote parity at every non-quote byte is
identical to a strict RFC 4180 state machine's inside/outside state, and the
stage-1 boundaries are exact. Conversely, any input that fails strict quote or
UTF-8 rules is rejected with `CsvError`.

### Line endings, whitespace, and edge rules

Rules below match core `moonbitlang/core/encoding/csv` `decode` called with
`fields_per_record=@core_csv.Variable`, default `lazy_quotes=false`,
`trim_leading_space=false`, and no `comment` (verified by `assert_eq` in tests):

- Record terminators outside quotes are `\n` and `\r\n`. Before an unquoted
  `\n` separator, a **single** immediately preceding `\r` is part of the line
  ending and is stripped (`b"a,b\r\n"` -> `[["a", "b"]]`, `b"a,\r\n"` ->
  `[["a", ""]]`). A `\r` before `delimiter` or a lone `\r` not followed by `\n`
  is ordinary field data (`b"a,b\rc,d\r\n"` -> `[["a", "b\rc", "d"]]`, `b"\r"` ->
  `[["\r"]]`, `b"a\r,b\n"` -> `[["a\r", "b"]]`). After a closing quote only
  `delimiter`, `\n`, `\r\n`, or end of input is allowed — a lone `\r` after a
  closing quote is `InvalidQuote` (matching core).
- Inside quoted fields `\r`, `\n`, and `\r\n` are preserved verbatim.
- Escaped quotes `""` unescape to one `"` (`b"\"\"\"\""` -> `[[ "\"" ]]`).
- Spaces and tabs are field data and are never trimmed (`b"aaa, bbb ,ccc"` ->
  `[["aaa", " bbb ", "ccc"]]`, `b"   \n"` -> `[["   "]]`). A space after a
  closing quote before delimiter is invalid (`b"\"a\" ,b"` raises `InvalidQuote`).
- Empty input `b""` returns `[]` (an outer array of length `0`).
- A final record without a trailing newline is included (`b"a,b"` ->
  `[["a", "b"]]`). A trailing newline does not create a trailing empty row
  (`b"a,b\n"` and `b"a,b\r\n"` both return `[["a", "b"]]`).
- Blank lines at the start of a record (`\n` or `\r\n` with no preceding field
  bytes) are skipped, matching core `decode`: `b"\n"` -> `[]`,
  `b"\r\n\r\n"` -> `[]`, `b"a,b\n\n"` -> `[["a", "b"]]`. By contrast `b",\n"` ->
  `[["", ""]]` and `b"\"\"\n"` -> `[[""]]`.
- A trailing delimiter produces a trailing empty field: `b"a,"` ->
  `[["a", ""]]`, `b",,"` -> `[["", "", ""]]`.
- Field widths may vary between rows (`parse` never checks column counts).
  Core `decode` defaults to `fields_per_record=Consistent` (requires uniform
  column counts); pass `fields_per_record=@core_csv.Variable` to core when
  comparing against `parse` on ragged corpora. On corpora with uniform column
  counts core's default `Consistent` and `parse` also return identical rows.
- `parse` accepts arbitrary byte strings and decodes each field's content to
  UTF-8. Fields must contain valid UTF-8, otherwise `InvalidUtf8` is raised.
  A leading UTF-8 BOM (`EF BB BF`) is not stripped (it decodes to U+FEFF in the
  first field, matching both `@utf8.decode` with default `ignore_bom=false` and
  core CSV `decode`).
- `delimiter` may be any byte except `b'"'`, `b'\n'`, or `b'\r'` (aborts on those
  three, mirroring core's rule that delimiter cannot be quote or line-ending
  characters). Custom single-byte delimiters such as `b';'` and `b'\t'` match
  core `decode(text, delimiter=';', ...)` / `delimiter='\t'` on shared inputs.

### `CsvError` variants and exact offsets

All offsets are view-relative byte indices in `data` (`0 <= offset < data.length()`):

| Variant | Meaning and `offset` value | Example |
| --- | --- | --- |
| `UnclosedQuote(offset)` | `offset` is the view-relative byte index of the opening `"` of a quoted field that never reached a closing quote (including a field ending in an `""` escape pair, or a single `"` byte). | `b"a,\"bc"` -> `UnclosedQuote(2)`, `b"\"\"\""` -> `UnclosedQuote(0)` |
| `InvalidQuote(offset)` | For `"` inside an unquoted field: `offset` is that `"` byte. For junk after a closing quote: `offset` is the first unexpected byte after the closing quote (not the quote). | `b"ab\"cd"` -> `InvalidQuote(2)`, `b"\"a\"x"` -> `InvalidQuote(3)`, `b"\"a\"\r"` -> `InvalidQuote(3)` |
| `InvalidUtf8(offset)` | `offset` is the view-relative byte index of the **first byte of the malformed UTF-8 sequence** in the original input, mapped back through `""` unescaping when present. Overlong encodings, surrogates, and out-of-range 4-byte sequences follow Unicode / core `encoding/utf8` rules. | `b"a,\xff"` -> `InvalidUtf8(2)`, `b"\"\"\"a\xff\""` -> `InvalidUtf8(4)` |

`simd=true` and `simd=false` produce identical rows and identical `CsvError`
variants and offsets on every input.

## How the SIMD bitmask pipeline works

Upstream `src/parser.rs` processes 64-byte blocks with two 256-bit AVX2 loads
(or four 128-bit NEON registers) and computes quote parity with carry-less
multiplication (`_mm_clmulepi64_si128` / PCLMULQDQ on x86, `vmull_p64` on ARM).

This port uses **portable 128-bit `V128`** on `native` and `wasm` only, with
**no byte swizzle/shuffle**, **no PCLMULQDQ**, and **no CPU-feature FFI or
runtime CPUID intrinsics**:

1. Four 16-byte loads `data.unsafe_extract_v128_aligned(rel + 16*k)` for
   `k = 0..4` inside a loop bounded by `rel + 64 <= data.length()`. Every load
   stays wholly inside the view; no padded buffer or trailing over-read like
   upstream's `CSV_PADDING` / `io.rs` allocation is needed. Unaligned views
   work identically.
2. `cmp_mask_against_input` compares each `V128` against a hoisted
   `@simd.i8x16_splat` needle via `@simd.i8x16_eq` and extracts bits with
   `@simd.i8x16_bitmask` (each result's low 16 bits), combining the four
   16-bit masks into one `UInt64` with `| (b1 << 16) | (b2 << 32) | (b3 << 48)`
   after masking with `0xFFFFUL`.
3. **Quote prefix XOR without `clmul`.** Multiplying a polynomial by all-ones
   carry-lessly computes an inclusive prefix XOR over its 64 bits. Six
   shift-fold stages compute the exact same `UInt64` in fixed shifts:
   `p = p ^ (p << 1); p ^= p << 2; p ^= p << 4; p ^= p << 8; p ^= p << 16; p ^= p << 32`.
   XOR with the 64-bit carry mask (`0UL` outside or `0xFFFFFFFFFFFFFFFFUL`
   inside, corresponding to upstream `prev_iter_inside_quote`) gives `inside`.
   Next carry is `(inside >> 63) * 0xFFFFFFFFFFFFFFFFUL` (equivalently parity
   of `q.popcnt()` XOR incoming carry — both cross-checked against bit-by-bit
   loops in tests). Because portable `V128` has no PCLMULQDQ intrinsic in core,
   scalar `UInt64` shifts avoid target-feature requirements and work across
   x86, ARM, and linear-memory Wasm.
4. Separator mask is `(delimiter_mask | newline_mask) & ~inside`. `flatten_bits`
   iterates set bits with `ctz` and `m = m & (m - 1UL)` pushing `base + ctz`
   positions in ascending order into a fresh `Array[Int32]` (MoonBit arrays
   auto-grow; initial capacity reserves an upstream-style `len / 10` estimate).
5. Loop structure: a 64-byte block loop using functional `for idx = 0, carry =
   0UL; ...` loop state on backing `Bytes` at `start_offset + idx`, then
   `process_tail_scalar` for the final `< 64` bytes carrying exact in-quote
   state from the vector loop's carry mask. Upstream's 4x (`BUFFER_SIZE = 4`)
   buffered batch loop and a tuple-returning `separator_block64` helper were
   benchmarked and rejected on native: tuple-returning block calls that are not
   inlined heap-allocate a tuple per block (~1.5 ms per MiB on this Windows
   toolchain), and the nested 4x loop was slower than the flat 64-byte loop once
   block math was inlined into the loop body (~330 µs vs ~354 µs per MiB for
   index + flatten).

`parse` then walks the ascending `seps` array once to slice fields and rows in
O(n) time: unquoted fields are checked for stray `"` (8-byte zero-byte SWAR
word scan on non-JS targets, byte loop on JS) and decoded with `@utf8.decode`
directly from the view subspan (no intermediate copy); quoted fields without
escapes decode `data[start+1 : closing]` directly; quoted fields containing
`""` unescape into a fresh exact-sized `FixedArray[Byte]` (retyped to `Bytes`
once) and decode that. Invalid UTF-8 offsets on the cold error path are
computed by matching core's well-formed UTF-8 sequence patterns and mapped back
to original input byte positions.

## Backend portability and `simd` dispatch

| Target / condition | `simd=false` | `simd=true` |
| --- | --- | --- |
| `native` (all OS/CPU arches with portable `V128`) | Scalar byte state machine on all lengths | 64-byte `V128` block loop from **128** input bytes (`SIMD_MIN_LEN = 128`, measured whole-operation choice), scalar pass below 128 bytes; scalar parity tail for `len % 64` bytes |
| `wasm` (linear-memory Wasm SIMD) | Scalar byte state machine on all lengths | Same `V128` block pipeline from **128** bytes; scalar below 128 bytes; scalar parity tail |
| `wasm-gc` | Scalar byte state machine on all lengths | Scalar byte state machine on all lengths |
| `js` | Scalar byte state machine on all lengths | Scalar byte state machine on all lengths |

Notes:

- The 128-byte threshold applies to the whole input view length (including the
  bytes handled by the scalar tail), and `simd=true` never uses vectors on
  `wasm-gc` or `js`. The `preferred_target = "wasm"` field in `moon.mod` only
  selects the default build target for tooling; `#cfg(target=...)` follows the
  actual compilation target.
- `parse` returns freshly allocated outer and inner arrays and freshly decoded
  `String` values that do not alias the input bytes. `find_separators` returns a
  freshly allocated `Array[Int32]`. Neither function retains mutable state or
  mutates `data`; repeated calls and concurrent reads of the same view are
  independent.

## Verification and benchmarks

Run from the repository root (or substitute paths for package filters):

```sh
moon check ./csv --target all --deny-warn
moon test ./csv --target all
moon test ./csv --target native --enable-coverage
moon -C benchmarks check csv --target all --deny-warn
moon -C benchmarks test csv --target all
moon -C benchmarks bench --target native --release --no-parallelize -p justjavac/benchmarks/csv
```

Correctness tests include RFC 4180 section 4 examples, `""` escaped-quote runs,
odd/even quote parity straddling every 64-byte boundary phase `0..63`, unaligned
views with hostile guard quotes/commas outside the view, custom delimiters,
25,000+ separator fuzz buffers, 20,000 arbitrary ASCII inputs checked against
core `encoding/csv` (`Variable`) on both acceptance and exact cells, 5,000
generated valid UTF-8 CSV documents, UTF-8 error offsets, and whitebox tests
for `UInt64` prefix XOR / carry math, lane-to-bitmask packing, `flatten_bits`,
and cold UTF-8 offset mapping.

Benchmarks in `benchmarks/csv` compare `own-scalar` (`simd=false`), `own-simd`
(`simd=true`), and `core` (`@core_csv.decode` on pre-decoded `StringView`) for
`parse`, and `own-scalar`, `own-simd`, and an independent scalar `reference`
scanner for `separators`, across short, 4 KiB mixed/unquoted/quoted-heavy,
64 KiB CRLF, and 1 MiB corpora at offsets `0` and `1`. Set
`CSV_BENCHMARK_REVERSE=1` to reverse implementation iteration order. Measured
results are published by maintainers in [BENCHMARK.md](BENCHMARK.md).

## Performance summary (CI snapshot)

Measured across three OSes and four backends on CI (72 cases per backend, 864 measurements,
attempt 1 on source commit `e5dcc96`). Full tables, run links, and unrounded statistics are
in [BENCHMARK.md](BENCHMARK.md) and `BENCHMARK-DATA.json`. `separators-*` compares against
an independent scalar parity `reference` (and `own-scalar`); `parse-*` compares strict RFC
4180 decoding against core `encoding/csv` (`core`).

**Strengths — stage-1 separator indexing (`find_separators`):**
- `V128` compares + `bitmask` and shift-fold prefix XOR (replacing upstream carry-less
  multiply to stay portable without `PCLMULQDQ`) scan 64 bytes per step and give strong
  `SIMD/scalar` speedups: **~3.9–4.0x on native** and **~3.2–3.8x on `wasm`** at 4 KiB and
  1 MiB, and ~3.2–4.5x over the independent `reference`.

**Weak cases — full `parse` vs core `encoding/csv` and `SIMD/scalar` on `parse`:**
- **Full `parse` is slower than `core` on native, `wasm-gc`, and especially `js`:** CI
  `best-ours` vs `core` medians are **~0.72–0.73x on native**, **~0.85–0.88x on `wasm-gc`**,
  and **~0.30–0.37x on `js`** (roughly 2.7–3.3x slower on `js`). On linear-memory `wasm`,
  ours is faster (`best-ours` vs `core` **~1.46–1.52x**).
- **Why `parse` does not inherit the separator SIMD win, and why it varies by backend:**
  1. *Input representation asymmetry:* `core` receives an already-decoded UTF-16 `StringView`
     outside timing and scans/slices UTF-16 directly with no UTF-8 transcoding. Ours reads
     raw UTF-8 `BytesView`, validates UTF-8, unescapes `""`, allocates per-field `String`s,
     and decodes UTF-8 to UTF-16 per field. Separator bitmasking is a small fraction of this
     end-to-end work, so `parse` `SIMD/scalar` stays around ~1.0–1.1x.
  2. *Platform `TextDecoder` per field on `js`:* our field decoding calls core
     `@utf8.decode`, which on `js` delegates to the platform `new TextDecoder(...)`
     (`core/encoding/utf8/decode_js.mbt`). Calling `TextDecoder` for every field of thousands
     of cells crosses the JS/host boundary repeatedly, explaining why `js` is by far the
     weakest backend relative to `core`'s UTF-16 `StringView` slicing. On linear-memory `wasm`,
     core's UTF-8 decode and `StringView` machinery are pure Wasm and `core` has no `TextDecoder`
     shortcut, so our direct byte-index field loop comes out ahead.
  3. *Scalar fallback backends and short inputs:* `separators` and `parse` SIMD bitmask
     paths run on native/`wasm`; on `wasm-gc`/`js` `simd=true` falls back to scalar, and CSV
     inputs below 128 bytes (like the 48-byte `csv-short` case) also run scalar.

## License and attribution

- Original MoonBit contributions and modifications: MIT (`LICENSE`).
- Adapted portions of `simdcsv` 0.2.2 by **Jagtesh Chadha** (`src/parser.rs`),
  commit `d4046e4f3375ee3fd53d81c5eee65420faed02d9`: Apache License 2.0
  (`LICENSE-APACHE`, verbatim upstream license text).
- Attribution details and adapted upstream symbols are listed in `NOTICE`.
