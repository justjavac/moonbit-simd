# Development benchmarks

The [StringZilla adapters](string) compare matching port and core
`StringView` operations on prepared UTF-16 views. See the
[StringZilla report](../string/BENCHMARK.md) for workloads, reproduction
commands, and runner context.

The [bytecount adapters](bytecount) compare dispatched and byte-wise counts
on the same prepared views. The byte-match workload also measures
`@memchr.memchr_iter(...).count()`, including cursor creation. See the
[bytecount report](../bytecount/BENCHMARK.md) for workloads and commands.

The [byte-search adapters](memchr) compare byte unions, both search directions,
counts, and lazy iteration against independent per-byte references. Single-byte
and substring searches also use bundled core `BytesView.find`/`rev_find` on the
same views. The 370-case inventory includes short/large input, offsets 0/1/15,
periodic patterns, reusable finders, empty needles, and directional non-overlap.
All adapters verify identical indices, counts, or index sums before timing.

Run `moon -C benchmarks test memchr --target all`, then
`moon run scripts/benchmark.mbtx memchr`, or select `memchr` in the Benchmarks
workflow. Inputs, views, needles, and reusable finders are prepared outside timing;
one-off construction and lazy consumption stay inside it. The
[search report validator](../scripts/memchr_benchmark_report.mbtx) verifies the
complete inventory, sampling statistics, and snapshot identity. Local rendering
uses `moon run scripts/benchmark_report.mbtx --local memchr _build/benchmarks/memchr/windows.json _build/memchr-report`.

The [Ryu adapters](ryu) compare shortest Float/Double formatting and decimal
parsing with bundled core public APIs. Core's conversion to the exact Ryu
scientific layout and its required Float parse narrowing stay inside timing.
The measured corpus has identical strings or independently specified IEEE bits.
Core has no equivalent fixed/scientific precision API here, so Ryu Printf is
measured separately. This port uses the same scalar integer algorithm on all
backends and makes no SIMD claim.

There are 85 Ryu cases per backend, including precision through 1074, carries,
non-normal values, signed zero, leading zeroes, invalid input, and offsets
1/3/15. Prepared values and views stay outside timing; public allocation,
adaptation, callback dispatch, and `bench.keep` are timed. Run
`moon -C benchmarks test ryu --target all`, then
`moon run scripts/benchmark.mbtx ryu`. Collection and the independent
[Ryu report validator](../scripts/ryu_benchmark_report.mbtx) check the exact
inventory and source/run/attempt/dependency identity. Explicit local rendering
uses `moon run scripts/benchmark_report.mbtx --local ryu _build/benchmarks/ryu/windows.json _build/ryu-report`.


This MIT-licensed module contains development-only CRC-32/ISO-HDLC, WHATWG URL,
UTF-8, Base64, decimal integer, extrema, UUID, and Ryu comparison adapters.
Its nested workspace
links the local libraries while keeping third-party dependencies out of the
published libraries.

Run `moon update` after installing MoonBit, then
`moon -C benchmarks test --target all` before measuring. Results are recorded
in [crc32/BENCHMARK.md](../crc32/BENCHMARK.md), with all statistics and pinned
dependency versions in the companion JSON snapshot.

URL results are recorded in [url/BENCHMARK.md](../url/BENCHMARK.md). The URL
adapters live in separate packages under `url/`, with one shared input inventory
and identical parsing/serialization checks. This keeps large Unicode tables from
different libraries out of one Wasm binary. `moonbitstack/moonurl` is measured
with `syntax=Whatwg`; its default RFC 3986 mode is not used. Required adapter
conversions, including StringView-to-String for urllib and UTF-8 form input for
moonurl, remain inside the timer. Run `moon run scripts/benchmark.mbtx url` to
measure these packages on each selected backend sequentially.

The suite compares identical bytes using each library's public API. Owned-byte
inputs and streaming chunks are prepared outside the timer; view-to-owned
conversion is included only in the separately labelled view workload. Digest
creation, byte-wise API loops, updates, and finalization are timed.

## UTF-8

The [UTF-8 adapters](utf8) compare `justjavac/utf8` basic scalar/SIMD and compat
validation against `tonyfettes/utf8@0.2.4` and the bundled core UTF-8 decoder.
Separate tests verify strict acceptance and identical UTF-16 decoded output.
Validation and decoding have separate measurements: tonyfettes' validating
constructor may materialize partial views, and core's acceptance baseline
necessarily allocates decoded strings. Those costs remain inside the timer.

The pinned tonyfettes package uses legacy JSON manifests and removed syntax, so
the benchmark workspace links a reproducible development-only
[compatibility copy](vendor/tonyfettes-utf8/UPSTREAM.md). Its algorithms, original
source hash, and Apache-2.0 license are preserved. The published UTF-8 library
has no third-party dependencies.

There are 158 UTF-8 cases per backend, covering short/large ASCII and multilingual
texts, early/late errors, incomplete input, offset-one views, and prepared owned
stream chunks. Run `moon -C benchmarks test utf8 --target all`, then
`moon run scripts/benchmark.mbtx utf8`. The collector checks every case name,
length, API variant, and offset; the report validator independently checks that
inventory and rejects incomplete or mixed CI runs. Explicit local reports use
`moon run scripts/benchmark_report.mbtx --local utf8 _build/benchmarks/utf8/windows.json _build/utf8-report`.

## Base64

The `base64/` package compares our scalar/V128 requests with bundled core,
`gmlewis/base64 0.16.15`, `moonbitstack/moonbase/base64 0.5.1`, and
`kujirahand/base64 0.1.1`. Independent bitstream expectations verify every
measured alphabet and padding policy before timing. Moonbase explicitly selects
strict decoding. Decoder permissiveness differs among competitors; canonical
corpus agreement does not imply equivalent rejection behavior.

The exact 200-case inventory covers allocating byte-to-string encoding and
string-to-byte decoding, byte/UTF-16 offset-1 views, direct byte decoding, reusable
output, in-place decoding, and validation. Case lengths label binary payload
bytes; collected metadata separately records actual encoded input bytes and
UTF-16 code units. Decoder throughput uses its actual encoded input length.

Required conversions remain timed: gmlewis needs FixedArray input for encoding
and owned String for decoding; kujirahand needs owned Bytes/String. Kujirahand
provides only a standard padded binary encoder, whose repeated string
concatenation is quadratic, so its encoding inputs stop at 4 KiB while large
decoding remains included. Tonyfettes/base64 0.1.0 has unsupported legacy module
metadata on this toolchain and is excluded.

Run `moon run scripts/benchmark.mbtx base64`. Results are recorded in
[base64/BENCHMARK.md](../base64/BENCHMARK.md), with every statistic and complete
CI provenance in its companion JSON. Workflow dispatch can select Base64 alone;
each selected module still requires the full three-OS/four-backend matrix.

## UUID

UUID results are recorded in [uuid/BENCHMARK.md](../uuid/BENCHMARK.md).
The `uuid/` package compares `bobzhang/uuidm@0.2.0`, `f4ah6o/uuidm@0.2.1`,
`moonbitstack/moonuuid@0.2.1`, and `wulisususu/moonuuid@0.1.0` against our scalar
and SIMD requests. All adapters validate independent binary values and canonical
results before timing. The 193-case inventory covers individual and 1024-UUID
batch parsing, canonical roundtrips, prepared-value formatting, rejected input,
partial string views, and our arbitrary-byte and reusable-buffer APIs.
Required view-to-String conversion and public API adaptation remain inside the
timer. Unsupported braced parsing in bobzhang/f4ah6o and compact formatting in
wulisususu are omitted explicitly; f4ah6o is a bobzhang fork.

Run `moon run scripts/benchmark.mbtx uuid` for local measurements, or select
`uuid` in the Benchmarks workflow to collect all twelve OS/backend environments.
Use `moon run scripts/benchmark.mbtx all` to measure every integrated library.

## Decimal integers

The [integer adapters](atoi) compare the six-operation decimal port's scalar and
SIMD requests with core string parsers and BigInt restricted to the same 128-bit
ranges. Full and prefix parsing are separate workloads. Core's required UTF-8
conversion, plus handling, missing-prefix scan, and wide range checks remain
inside timing; returned values are formatted only for equivalence tests.

There are 176 integer cases per backend, including one/eight/sixteen/thirty-two
digit inputs, 64/128-bit limits, prefix suffixes, malformed bytes, overflow,
offsets 1/3/15, and 4 KiB/1 MiB leading-zero runs. The excessive-size case measures
only this library because core has no equivalent digit budget. Run
`moon -C benchmarks test atoi --target all`, then `moon run scripts/benchmark.mbtx atoi`.
The collector and report validator independently check the exact case inventory.
Local rendering uses
`moon run scripts/benchmark_report.mbtx --local atoi _build/benchmarks/atoi/windows.json _build/atoi-report`.

## Extrema indices

The [extrema adapters](argminmax) compare `justjavac/argminmax` scalar and SIMD
requests with an independent linear MoonBit reference. All fourteen numeric
kinds use identical prepared typed views; half/wide wrappers and validity
bitmaps are prepared outside timing. Public calls, bitmap validation, callback
dispatch, optional-result adapters, and `bench.keep` remain timed. The pinned
Rust `argminmax@0.7.1` crate identifies the source contract and is not timed here.

The exact 162-case inventory covers short/large inputs, element-offset-one
views, single extrema, first/last NaNs under both policies, validity-bit-offset
three, dense/sparse/all-null bitmaps, and narrow index boundaries. Correctness
tests also use a sort-based oracle and exhaustive IEEE half-float formulas.
Run `moon -C benchmarks test argminmax --target all`, then
`moon run scripts/benchmark.mbtx argminmax`. Results are recorded in
[argminmax/BENCHMARK.md](../argminmax/BENCHMARK.md), with complete statistics in
its companion JSON. Select `argminmax` in the Benchmarks workflow to measure
all three systems and four backends in one run. Explicit local rendering uses
`moon run scripts/benchmark_report.mbtx --local argminmax _build/benchmarks/argminmax/windows.json _build/argminmax-report`.

## Word counts

The [word-count adapters](wc) compare scalar and SIMD requests with an
independent scalar implementation over the same six workloads. Four one-shot
workloads cover short text, offset views, and binary bytes. Two streaming
workloads use prepared 63-byte and 8 KiB chunks. Each adapter checks its LF,
word, and byte totals before timing. Streaming measurements include creating
the public counter, updating it, and reading the totals.

Run `moon -C benchmarks test wc --target all` and
`moon run scripts/benchmark.mbtx wc`. `WC_BENCHMARK_REVERSE=1` reverses
implementation order and saves a distinct local artifact. Render a local run
with `moon run scripts/benchmark_report.mbtx --local wc _build/benchmarks/wc/linux.json _build/wc-report`.
The [word-count benchmark report](../wc/BENCHMARK.md) summarizes the selected CI
snapshot.

## Hex codec

The [hex adapters](hex) compare `justjavac/hex` scalar and SIMD requests with
bundled core `encoding/hex` and `moonbitstack/moonbase/base16`, plus an independent
validator reference. Decode passes each package its native zero-conversion view
(`BytesView` for ours and moonbase, prepared `StringView` for core); results are
checked against an independent reference before timing. See the
[hex report](../hex/BENCHMARK.md).

## XXH32 and XXH64

The [xxhash adapters](xxhash) compare scalar and SIMD-request calls with
`moonbitstack/mooncrypt/sum/xxhash` and `tonyfettes/xxh64`, plus streaming updates.
`tonyfettes` takes owned `Bytes`, so its adapter's `to_owned()` materialization
stays inside the timer. Vector stripe kernels are implemented and parity-tested
but disabled in default dispatch because measured vector chains lost to four-way
scalar unrolling. See the [xxhash report](../xxhash/BENCHMARK.md).

## BLAKE3

The [BLAKE3 adapters](blake3) compare `justjavac/blake3` scalar and SIMD requests
with `moonbitstack/mooncrypt/hash/blake3` on one-shot hashing, XOF output, and
streaming writes with fixed prepared chunk sizes. All adapters take `BytesView`
directly and match expected digests before timing. See the
[BLAKE3 report](../blake3/BENCHMARK.md).

## ChaCha20

The [ChaCha20 adapters](chacha20) compare `justjavac/chacha20` scalar and SIMD
requests with `moonbitstack/mooncrypt/cipher/chacha20` on keystream XOR, XOR with
key setup included symmetrically, and single-block generation. RFC 8439 and
upstream vectors plus an independent reference verify every adapter before
timing. See the [ChaCha20 report](../chacha20/BENCHMARK.md).

## CSV parsing and separator indexing

The [CSV adapters](csv) compare strict RFC 4180 `parse` against bundled core
`encoding/csv` on identical CSV content (ours reads `BytesView`, core receives a
pre-decoded `StringView` with no timed conversion) and measure `find_separators`
against an independent scalar index scanner. All outputs are compared cell by
cell or index by index before timing. See the [CSV report](../csv/BENCHMARK.md).

## SIMD sorting networks

The [simsort adapters](simsort) compare `sort` and `sort_u32` with `simd=false`
and `simd=true` against core `Array.sort()` on `Int32` and `UInt32`. Each timed
callback copies a prepared array with `fresh_copy` inside timing, sorts in place,
and calls `bench.keep`, identically for all three labels. `<size>` is the element
count (4 bytes per element), not byte length. The 66-case inventory (22 workloads
times 3 labels) covers random, sorted, reverse-sorted, and heavy-duplicate
distributions plus unsigned random/reverse cases. See the
[simsort report](../simsort/BENCHMARK.md).

## Edit distance

The [levenshtein adapters](levenshtein) compare `distance` and `distance_within`
with `simd=false` and `simd=true` against core `diff` Levenshtein routines on the
same UTF-16 `String` inputs and the same `k` thresholds. Results are asserted
equal before timing. The 45-case inventory (15 workloads times 3 labels) covers
ASCII and Unicode strings, substitution/insertion mixes, and within-threshold
match/reject cases; `<param>` carries `k` for `within-*` workloads. See the
[levenshtein report](../levenshtein/BENCHMARK.md).

## JSON structural scan and unescape

The [jsonscan adapters](jsonscan) measure three families with family-specific
labels: `struct-*` compares `structural_positions` with an independent byte-wise
state-machine `reference`; `ws-*` compares `skip_whitespace` with core
`StringView.trim_start` skipped length on `core`; `unesc-*` compares `unescape`
from a UTF-8 `BytesView` with core JSON `parse` extracting `Json::String` from a
pre-decoded `StringView` on `core`. Core receives UTF-16 text without timed UTF-8
decoding while `unescape` decodes from UTF-8 bytes; this asymmetry is reported
explicitly. The inventory has 45 cases. See the
[jsonscan report](../jsonscan/BENCHMARK.md).

## UTF-8 / UTF-16LE transcoding

The [transcode adapters](transcode) compare `utf8_to_utf16le`, `utf16le_to_utf8`,
`is_valid_utf16le`, and `utf8_length_from_utf16le` with `simd=false` and
`simd=true` against bundled core `encoding/utf8` and `encoding/utf16` codecs.
Core conversions allocate an intermediate `String` (or full output for
validation and length adapters) inside timing; ours are zero-extra-copy on
success. `<size>` is view byte length and `<param>` is view byte offset (`0` or
`1`). The 60-case inventory (20 workloads times 3 labels) covers ASCII, Latin,
CJK, emoji, mixed scripts, and invalid tails. See the
[transcode report](../transcode/BENCHMARK.md).

## SwissTable hash map

The [hashbrown adapters](hashbrown) compare `HashMap` (`Int` and `String` keys)
with `simd=false` and `simd=true` against core `HashMap` created with matching
initial capacity. Operations cover hit/miss lookup, `contains`, insert/build,
mixed insert-remove, forced 16-bucket hash collisions, and string keys at sizes
64, 1024, and 16384. The 48-case inventory (16 workloads times 3 labels) builds
identical prepared key sets outside timing; hit/miss lookups run over prepared
probe sequences inside timing and keep accumulators observable with `bench.keep`.
See the [hashbrown report](../hashbrown/BENCHMARK.md).

## LZ4 block

The [LZ4 adapters](lz4) compare LZ4 raw block compression and bounded
decompression with `simd=false` and `simd=true` against `gaato/lz4@0.1.1`
(`compress_block` with `acceleration=1`, `decompress_block` with
`max_output=size`, default no dictionary). This is the LZ4 block format, not the
frame format. The 42-case inventory (14 workloads times 3 labels) measures
uncompressed-byte throughput (`GiB/s`): `size` is uncompressed input byte length
for both `c-*` and `d-*`, and `param` is the input view offset for `c-*` or the
compressed view offset for `d-*`. `d-*` decompresses one shared block stream
prepared by our scalar compressor outside timing. Set
`LZ4_BENCHMARK_REVERSE=1` to measure in reverse order. See the
[LZ4 report](../lz4/BENCHMARK.md).

## BLAKE2b hashing

The [BLAKE2 adapters](blake2) compare BLAKE2b `hash` and streaming
`Hasher` (`simd=false` and `simd=true`) against
`moonbitstack/mooncrypt/hash/blake2@0.5.2` (default `Blake2b` kind). The 51-case
inventory (17 workloads times 3 labels) covers unkeyed lengths 64, 32, and 64
bytes output, a 32-byte keyed case, view offsets 0 and 1, and streaming chunk
sizes 128 to 16384. `size` is total input bytes and `param` is view offset for
`hash-*` or chunk size for `stream-*`. Streaming callbacks construct a fresh
hasher inside timing, write pre-sliced chunks, and read non-consuming digests.
Throughput is `GiB/s`; set `BLAKE2_BENCHMARK_REVERSE=1` to reverse order. See
the [BLAKE2 report](../blake2/BENCHMARK.md).

## SHA-256 hashing

The [SHA-256 adapters](sha256) compare SHA-256 `hash` and streaming `Hasher`
(`simd=false` and `simd=true`) against `moonbitstack/mooncrypt/hash/sha2@0.5.2`
(default `Sha256` kind, software MoonBit code — no CPU SHA-NI in either
library). The 45-case inventory (15 workloads times 3 labels) covers empty and
64-byte short input, 1 KiB to 1 MiB views at offsets 0 and 1, and streaming
chunks from 128 to 16384 bytes. `size` is total input bytes and `param` is view
offset for `hash-*` or chunk size for `stream-*`. Units are `ns` for
`hash-empty` and `GiB/s` otherwise; set `SHA256_BENCHMARK_REVERSE=1` to reverse
order. See the [SHA-256 report](../sha256/BENCHMARK.md).

## Adler-32 checksum

The [Adler-32 adapters](adler32) compare one-shot `adler32` and streaming
`Adler32` (`simd=false` and `simd=true`) against
`moonbitstack/mooncrypt/sum/adler32@0.5.2`, all starting from `initial = 1`.
The 36-case inventory (12 workloads times 3 labels) covers 64 B to 1 MiB views
at offsets 0 and 1 and streaming chunks of 1024, 4096, and 16384 bytes. `size`
is total input bytes and `param` is view offset for `check-*` or update chunk
size for `stream-*`. Units are `GiB/s`; set `ADLER32_BENCHMARK_REVERSE=1` to
reverse order. See the [Adler-32 report](../adler32/BENCHMARK.md).

## Unsigned LEB128 varints

The [varint adapters](varint) compare `encode_u64`, `decode_u64`, `encode_u64s`,
and `decode_u64s` (`simd=false` and `simd=true`) against
`moonbitstack/moonvar/leb128@0.4.0` (`encode`, `decode(at=...)`, `write` into a
fresh `Buffer` plus `to_bytes` for bulk encode, and a loop of `decode` into a
fresh `Array[UInt64]` for bulk decode). The 72-case inventory (24 workloads
times 3 labels) is reported in `ns` per call. `size`/`param` mean canonical
byte length / value seed for `enc-one`, view length / `at` offset for `dec-one`,
and element count / distribution code (`0` tiny `0..255`, `1` mixed u64, `2`
u32-range) for `*-seq`. Inputs are canonical encodings; `moonvar`'s bit-dropping
behavior on overflowing 10th octets is excluded from timed inputs and documented
in the module README. Set `VARINT_BENCHMARK_REVERSE=1` to reverse order. See the
[varint report](../varint/BENCHMARK.md).

## Snappy raw block

The [Snappy adapters](snappy) compare Snappy raw block compression and bounded
decompression with `simd=false` and `simd=true` against `gaato/snappy@0.1.1`
(`compress_raw` and `decompress_raw` with `max_output=size`, raw format without
framing stream header or CRC32C checksums). The 36-case inventory (12 workloads
times 3 labels) reports uncompressed-byte throughput (`GiB/s`): `size` is
uncompressed byte count for both `c-*` and `d-*`, and `param` is the input view
offset for `c-*` or the compressed view offset for `d-*`. `d-*` labels decode one
shared compressed stream prepared by our scalar compressor outside timing and
cross-verified with `gaato` in `verify()`. Set `SNAPPY_BENCHMARK_REVERSE=1` to
reverse case order. See the [Snappy report](../snappy/BENCHMARK.md).

## Poly1305 MAC

The [Poly1305 adapters](poly1305) compare one-shot `mac(key, input)` and
streaming `Poly1305` (`simd=false` and `simd=true`) against
`moonbitstack/mooncrypt/mac/poly1305@0.5.2` with one shared 32-byte key. The
36-case inventory (12 workloads times 3 labels) uses `ns` per call for
`mac-empty` and `mac-64` and `GiB/s` otherwise; `size` is total input bytes and
`param` is view offset for `mac-*` or target chunk byte size for `stream-*` (the
65-byte target chunk case on 65535 bytes has a final 15-byte chunk).
`mooncrypt` `finish()` is one-time consuming whereas our `digest()` is
non-consuming, so `stream-*` callbacks construct a fresh state per timed call for
all three labels, write all pre-sliced chunks, and finalize exactly once, keeping
results with `bench.keep`. Expected tags come from an independent Python
big-integer RFC 8439 oracle offline. Set `POLY1305_BENCHMARK_REVERSE=1` to
reverse order. See the [Poly1305 report](../poly1305/BENCHMARK.md).

## Bitsliced AES

The [AES adapters](aes) compare `Cipher` block `encrypt_blocks`/`decrypt_blocks`
and stateless `ctr_xor` (`simd=false` and `simd=true`) against
`moonbitstack/mooncrypt/cipher/aes@0.5.2` (`Cipher::encrypt_blocks`/
`decrypt_blocks` on 4-lane CT64 batches) and `cipher/mode` `Ctr`. The 36-case
inventory (12 workloads times 3 labels) covers AES-128 and AES-256 ECB raw block
encryption/decryption and AES-CTR at offsets 0 and 1 including a 65537-byte
partial tail. All `Cipher` objects are prebuilt outside timing so key expansion
is excluded symmetrically; for CTR, our stateless `ctr_xor(iv, view)` initializes
a local counter inside each timed call while `mooncrypt` constructs a fresh
`Ctr::new(mc_cipher, iv)` inside each timed callback before `apply` (since
`mooncrypt` `Ctr` advances its stored counter). Units are `ns` for
`ecb128-enc-64` and `GiB/s` otherwise; set `AES_BENCHMARK_REVERSE=1` to reverse
order. See the [AES report](../aes/BENCHMARK.md).

## SHA-512 hashing

The [SHA-512 adapters](sha512) compare SHA-512 `hash` and streaming `Hasher`
(`simd=false` and `simd=true`) against `moonbitstack/mooncrypt/hash/sha2@0.5.2`
with explicit `kind=Sha512` on every call (default is `Sha256`). The 36-case
inventory (12 workloads times 3 labels) covers empty input, one 128-byte block,
1 KiB to 1 MiB views at offsets 0 and 1, and streaming chunk sizes 128 to 16384.
`size` is total input bytes and `param` is view offset for `hash-*` or chunk size
for `stream-*`. Units are `ns` for `hash-empty` and `hash-128` and `GiB/s`
otherwise; set `SHA512_BENCHMARK_REVERSE=1` to reverse order. See the
[SHA-512 report](../sha512/BENCHMARK.md).

## SHA3-256 hashing and batches

The [SHA3 adapters](sha3) compare SHA3-256 `hash`, batch `hash_many`, and
streaming `Hasher` (`simd=false` and `simd=true`) against bundled core
`moonbitlang/core/crypto/sha3` (`sum256`, `Sha3::new256`/`update`/`finish` where
`finish` works on a copy, and a `sum256` loop into a fresh `Array[Bytes]` for
batches). The 36-case inventory (12 workloads times 3 labels) covers one-shot
views at offsets 0 and 1, batches of equal-length messages (`size` total bytes,
`param` message count `N`, message byte length `size / N`), and streaming chunks
4096 and 16384. Units are `ns` for `hash-empty`, `hash-64`, and `batch-small` and
`GiB/s` otherwise; set `SHA3_BENCHMARK_REVERSE=1` to reverse order. See the
[SHA3 report](../sha3/BENCHMARK.md).

## BLAKE2s hashing

Labels: `own-scalar`, `own-simd`, `mooncrypt` (reverse order with `BLAKE2S_BENCHMARK_REVERSE=1`). 12 workload groups x 3 labels = 36 cases per backend across all four backends. Workloads, exact `<size>` and `<param>` meanings, timing rules, and CI ratios are documented in [../blake2s/BENCHMARK.md](../blake2s/BENCHMARK.md).

CI snapshot from [run 51839044273](https://github.com/justjavac/moonbit-simd/actions/runs/51839044273) (attempt 1, [`f2970cb`](https://github.com/justjavac/moonbit-simd/commit/f2970cb37d17bfd21c502bb296fb1c834c8c6fe6)): `best-ours` beats `mooncrypt` on all 12 cases on all four backends (bulk unkeyed `best/ref` median `5.33x` native, `14.83x` `wasm`, `2.75x` `wasm-gc`, `7.33x` `js`), but `own-scalar` is the winner because the SSSE3-free `u32x4` V128 row kernel is slower than our scalar (`SIMD/scalar` medians `0.57` native, `0.35` `wasm`).

## SHA-1 and batch SHA-1

Labels: `own-scalar`, `own-simd`, `core` (reverse order with `SHA1_BENCHMARK_REVERSE=1`). 12 workload groups x 3 labels = 36 cases per backend across all four backends. Workloads, exact `<size>` and `<param>` meanings, timing rules, and CI ratios are documented in [../sha1/BENCHMARK.md](../sha1/BENCHMARK.md).

CI snapshot from [run 51843987088](https://github.com/justjavac/moonbit-simd/actions/runs/51843987088) (attempt 1, [`f2970cb`](https://github.com/justjavac/moonbit-simd/commit/f2970cb37d17bfd21c502bb296fb1c834c8c6fe6)): 4-lane `hash_many` SIMD beats our scalar on `batch-*` (per-OS `SIMD/scalar` medians `~3.0x` Linux / `~1.9x` macOS / `~1.6x` Windows native, `~1.9-2.1x` `wasm`), but single-stream SIMD schedule loses (`SIMD/scalar` `0.84` native / `0.69` `wasm`) and `best-ours` trails `core` outside the Windows native `core` SSSE3-shuffle-fallback anomaly.

## MD5 and multi-buffer batch MD5

Labels: `own-scalar`, `own-simd`, `core` (reverse order with `MD5_BENCHMARK_REVERSE=1`). 12 workload groups x 3 labels = 36 cases per backend across all four backends. Workloads, exact `<size>` and `<param>` meanings, timing rules, and CI ratios are documented in [../md5/BENCHMARK.md](../md5/BENCHMARK.md).

CI snapshot from [run 51839706237](https://github.com/justjavac/moonbit-simd/actions/runs/51839706237) (attempt 1, [`f2970cb`](https://github.com/justjavac/moonbit-simd/commit/f2970cb37d17bfd21c502bb296fb1c834c8c6fe6)): SIMD accelerates only `hash_many` (`SIMD/scalar` `1.54` native / `1.88` `wasm` medians on `batch-*`, `best/ref` vs `core` `1.45x` / `1.68x`); single-stream is scalar on all labels, and on `js` scalar streams/hashes trail `core` (`stream-*` `best/ref` `0.56`).

## ChaCha20-Poly1305 AEAD

Labels: `own-scalar`, `own-simd`, `mooncrypt` (reverse order with `CHACHAPOLY_BENCHMARK_REVERSE=1`). 12 workload groups x 3 labels = 36 cases per backend across all four backends. Workloads, exact `<size>` and `<param>` meanings, timing rules, and CI ratios are documented in [../chachapoly/BENCHMARK.md](../chachapoly/BENCHMARK.md).

CI snapshot from [run 51833566153](https://github.com/justjavac/moonbit-simd/actions/runs/51833566153) (attempt 1, [`f2970cb`](https://github.com/justjavac/moonbit-simd/commit/f2970cb37d17bfd21c502bb296fb1c834c8c6fe6)): beats `mooncrypt` on 12/12 cases across all 12 environments (`best/ref` medians `~5.2x` native, `~18x` `wasm`, `~3.0-3.3x` `wasm-gc`, `~4.2-4.4x` `js`); ChaCha20 SIMD lifts bulk `SIMD/scalar` to `~1.44-1.48`, bounded by scalar Poly1305 and `<256` scalar tails.

## Argon2 password hashing

Labels: `own-scalar`, `own-simd`, `mooncrypt` (reverse order with `ARGON2_BENCHMARK_REVERSE=1`). 12 workload groups x 3 labels = 36 cases per backend across all four backends. Workloads, exact `<size>` and `<param>` meanings, timing rules, and CI ratios are documented in [../argon2/BENCHMARK.md](../argon2/BENCHMARK.md).

CI snapshot from [run 51840866918](https://github.com/justjavac/moonbit-simd/actions/runs/51840866918) (attempt 1, [`f2970cb`](https://github.com/justjavac/moonbit-simd/commit/f2970cb37d17bfd21c502bb296fb1c834c8c6fe6)): beats `mooncrypt` on all 12 cases on every backend (`best/ref` medians `2.02x` native, `4.13x` `wasm`, `1.52x` `wasm-gc`, `1.21x` `js`), but V128 BlaMka is slower than `own-scalar` on native (`SIMD/scalar` median `0.82`) and only ~`1.08x` on `wasm`.

## scrypt password KDF

Labels: `own-scalar`, `own-simd`, `mooncrypt` (reverse order with `SCRYPT_BENCHMARK_REVERSE=1`). 12 workload groups x 3 labels = 36 cases per backend across all four backends. Workloads, exact `<size>` and `<param>` meanings, timing rules, and CI ratios are documented in [../scrypt/BENCHMARK.md](../scrypt/BENCHMARK.md).

CI snapshot from [run 51835439576](https://github.com/justjavac/moonbit-simd/actions/runs/51835439576) (attempt 1, [`f2970cb`](https://github.com/justjavac/moonbit-simd/commit/f2970cb37d17bfd21c502bb296fb1c834c8c6fe6)): `best-ours` beats `mooncrypt` (`3.06x` native / `19.5x` `wasm` / `1.62x` `wasm-gc` / `2.61x` `js` medians) entirely via `own-scalar` - V128 BlockMix is slower than our scalar on 12/12 cases on both `native` (`SIMD/scalar` `0.38`) and `wasm` (`0.52`) due to canonical/pivot pack-unpack and lane-permute scratch round trips. Use `simd=false` on vector backends.

## PBKDF2-HMAC-SHA256 key derivation

Labels: `own-scalar`, `own-simd`, `core` (reverse order with `PBKDF2_BENCHMARK_REVERSE=1`). 12 workload groups x 3 labels = 36 cases per backend across all four backends. Workloads, exact `<size>` and `<param>` meanings, timing rules, and CI ratios are documented in [../pbkdf2/BENCHMARK.md](../pbkdf2/BENCHMARK.md).

CI snapshot from [run 51835585862](https://github.com/justjavac/moonbit-simd/actions/runs/51835585862) (attempt 1, [`f2970cb`](https://github.com/justjavac/moonbit-simd/commit/f2970cb37d17bfd21c502bb296fb1c834c8c6fe6)): 4-lane SHA-256 groups give `SIMD/scalar` `2.45x` native / `2.94x` `wasm` at `key_len=128` (`best/ref` vs `core` `2.29x` / `1.90x`), while `key_len` 32/64 shapes run scalar on all labels (`core` faster on `wasm` `k32/k64` `0.63`, ours faster on `js` `~2.2x`). High CV (`202/432` samples >= 5%) and Windows native `core` non-SSSE3 shuffle fallback outliers noted in the report.

## Raw DEFLATE decompression

Labels: `own-scalar`, `own-simd`, `gdeflate` (reverse order with `INFLATE_BENCHMARK_REVERSE=1`). 12 workload groups x 3 labels = 36 cases per backend across all four backends. Workloads, exact `<size>` and `<param>` meanings, timing rules, and CI ratios are documented in [../inflate/BENCHMARK.md](../inflate/BENCHMARK.md).

CI snapshot from [run 51836131605](https://github.com/justjavac/moonbit-simd/actions/runs/51836131605) (attempt 1, [`f2970cb`](https://github.com/justjavac/moonbit-simd/commit/f2970cb37d17bfd21c502bb296fb1c834c8c6fe6)): V128 `distance==1` splat copies give huge wins on zeros (`SIMD/scalar` `~17x` native / `~11-13x` `wasm`), and stored/small/random cases also beat `gdeflate` (`13.1x`/`12.4x` stored, `4.0-5.6x` small). Weak SIMD elsewhere (`SIMD/scalar` ~1.0) and clear losses to `gdeflate` on literal-heavy compressed streams on `wasm` (`d-fixed-4k` `0.37`, `text` median `0.64`, `mixed-64k` `0.41`) and `wasm-gc` (`text` `0.83`, `mixed` `0.75`).

## LSB-first bit unpacking

Labels: `own-scalar`, `own-simd`, `colenc` (reverse order with `BITUNPACK_BENCHMARK_REVERSE=1`). 12 workload groups x 3 labels = 36 cases per backend across all four backends. Workloads, exact `<size>` and `<param>` meanings, timing rules, and CI ratios are documented in [../bitunpack/BENCHMARK.md](../bitunpack/BENCHMARK.md).

CI snapshot from [run 51841136878](https://github.com/justjavac/moonbit-simd/actions/runs/51841136878) (attempt 1, [`f2970cb`](https://github.com/justjavac/moonbit-simd/commit/f2970cb37d17bfd21c502bb296fb1c834c8c6fe6)): specialized scalar fixed-stride `8`/`32`-bit loops beat `colenc` strongly without SIMD (`best/ref` medians `6.43x` native / `6.96x` `wasm` / `9.67x` `js`); V128 helps mid/large non-byte widths (`SIMD/scalar` ~`1.8x` native / `~1.3x` `wasm` medians), but `bit_width=1` and `wasm-gc` scalar fallback trail `colenc` on several shapes.

## CRC-32C checksum

Labels: `own-scalar`, `own-simd`, `gaato` (reverse order with `CRC32C_BENCHMARK_REVERSE=1`). 12 workload groups x 3 labels = 36 cases per backend across all four backends. Workloads, exact `<size>` and `<param>` meanings, timing rules, and CI ratios are documented in [../crc32c/BENCHMARK.md](../crc32c/BENCHMARK.md).

CI snapshot from [run 51843333627](https://github.com/justjavac/moonbit-simd/actions/runs/51843333627) (attempt 1, [`f2970cb`](https://github.com/justjavac/moonbit-simd/commit/f2970cb37d17bfd21c502bb296fb1c834c8c6fe6)): both `own-scalar` and `gaato` are slice-by-8, giving native/`wasm` parity (`best/ref` median `~1.00`); V128 braid does not beat slice-by-8 (`SIMD/scalar` medians `0.92` native / `0.85` `wasm` for `>=256 B` due to scalar lookups plus lane extract/repack without CLMUL or hardware `crc32`). On `wasm-gc` ours trails `gaato` slightly (`~0.89`).
