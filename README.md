# MoonBit SIMD Libraries

[![CI](https://github.com/justjavac/moonbit-simd/actions/workflows/ci.yml/badge.svg)](https://github.com/justjavac/moonbit-simd/actions/workflows/ci.yml)
[![coverage](https://img.shields.io/codecov/c/github/justjavac/moonbit-simd/main?label=coverage)](https://codecov.io/gh/justjavac/moonbit-simd)
[![linux](https://img.shields.io/codecov/c/github/justjavac/moonbit-simd/main?flag=linux&label=linux)](https://codecov.io/gh/justjavac/moonbit-simd)
[![macos](https://img.shields.io/codecov/c/github/justjavac/moonbit-simd/main?flag=macos&label=macos)](https://codecov.io/gh/justjavac/moonbit-simd)
[![windows](https://img.shields.io/codecov/c/github/justjavac/moonbit-simd/main?flag=windows&label=windows)](https://codecov.io/gh/justjavac/moonbit-simd)
[![MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Independent pure [MoonBit](https://docs.moonbitlang.com) libraries for bytes,
text, and numbers, with portable SIMD and scalar fallbacks. Follow each guide
for installation, APIs, and examples; [moon.work](moon.work) links local sources.

## Libraries

| Module / guide | Purpose | Benchmarks |
| --- | --- | --- |
| [justjavac/crc32](crc32/README.md) | IEEE CRC-32, streaming, combination | [Results](crc32/BENCHMARK.md) |
| [justjavac/url](url/README.md) | WHATWG URLs and form queries | [Results](url/BENCHMARK.md) |
| [justjavac/utf8](utf8/README.md) | UTF-8 validation, decoding, streaming | [Results](utf8/BENCHMARK.md) |
| [justjavac/base64](base64/README.md) | RFC 4648 Base64 and forgiving decoding | [Results](base64/BENCHMARK.md) |
| [justjavac/atoi](atoi/README.md) | Decimal byte parsing, signed/unsigned 8–128 bits | [Results](atoi/BENCHMARK.md) |
| [justjavac/argminmax](argminmax/README.md) | Extrema indices, NaN policies, validity masks | [Results](argminmax/BENCHMARK.md) |
| [justjavac/uuid](uuid/README.md) | UUID parsing, formatting, reusable buffers | [Results](uuid/BENCHMARK.md) |
| [justjavac/ryu](ryu/README.md) | Float formatting and experimental decimal parsing | [Results](ryu/BENCHMARK.md) |
| [justjavac/memchr](memchr/README.md) | Byte and substring search, finders, iteration | [Results](memchr/BENCHMARK.md) |
| [justjavac/wc](wc/README.md) | LF, ASCII-delimited words, and byte counts with streaming | [Results](wc/BENCHMARK.md) |
| [justjavac/bytecount](bytecount/README.md) | Occurrences of a byte and UTF-8 code point counts | [Benchmarks](bytecount/BENCHMARK.md) |
| [justjavac/string](string/README.md) | StringZilla UTF-16 search, comparison, split, and replacement | [Benchmarks](string/BENCHMARK.md) |
| [justjavac/pinyin](pinyin/README.md) | Chinese-to-pinyin conversion with tones, polyphones, and phrase disambiguation | [Results](pinyin/BENCHMARK.md) |
| [justjavac/hex](hex/README.md) | Hex encoding, decoding, and validation | [Results](hex/BENCHMARK.md) |
| [justjavac/xxhash](xxhash/README.md) | XXH32 and XXH64 hashing with streaming state | [Results](xxhash/BENCHMARK.md) |
| [justjavac/blake3](blake3/README.md) | BLAKE3 hashing, streaming, and XOF | [Results](blake3/BENCHMARK.md) |
| [justjavac/chacha20](chacha20/README.md) | RFC 8439 ChaCha20 stream cipher | [Results](chacha20/BENCHMARK.md) |
| [justjavac/csv](csv/README.md) | RFC 4180 CSV separator indexing and parsing | [Results](csv/BENCHMARK.md) |
| [justjavac/simsort](simsort/README.md) | SIMD sorting networks and block sorting | [Results](simsort/BENCHMARK.md) |
| [justjavac/levenshtein](levenshtein/README.md) | Bit-parallel Levenshtein edit distance and bounded search | [Results](levenshtein/BENCHMARK.md) |
| [justjavac/jsonscan](jsonscan/README.md) | JSON structural indexing, whitespace skip, and string unescape | [Results](jsonscan/BENCHMARK.md) |
| [justjavac/transcode](transcode/README.md) | UTF-8 and UTF-16LE byte transcoding, sizing, and validation | [Results](transcode/BENCHMARK.md) |
| [justjavac/hashbrown](hashbrown/README.md) | SwissTable hash map with SIMD group probing | [Results](hashbrown/BENCHMARK.md) |
| [justjavac/lz4](lz4/README.md) | LZ4 block compression and bounded decompression | [Results](lz4/BENCHMARK.md) |
| [justjavac/blake2](blake2/README.md) | BLAKE2b hashing (keyed and unkeyed, streaming) | [Results](blake2/BENCHMARK.md) |
| [justjavac/sha256](sha256/README.md) | SHA-256 hashing and streaming digests | [Results](sha256/BENCHMARK.md) |
| [justjavac/adler32](adler32/README.md) | Adler-32 checksum and streaming state | [Results](adler32/BENCHMARK.md) |
| [justjavac/varint](varint/README.md) | Unsigned LEB128 varint scalar and bulk codecs | [Results](varint/BENCHMARK.md) |
| [justjavac/snappy](snappy/README.md) | Snappy raw block compression and bounded decompression | [Results](snappy/BENCHMARK.md) |
| [justjavac/poly1305](poly1305/README.md) | Poly1305 one-time MAC with parallel SIMD lanes | [Results](poly1305/BENCHMARK.md) |
| [justjavac/aes](aes/README.md) | Bitsliced AES-128/192/256 and AES-CTR without AES-NI | [Results](aes/BENCHMARK.md) |
| [justjavac/sha512](sha512/README.md) | SHA-512 hashing and streaming digests | [Results](sha512/BENCHMARK.md) |
| [justjavac/sha3](sha3/README.md) | SHA3-256 and parallel batch Keccak hashing | [Results](sha3/BENCHMARK.md) |
| [justjavac/blake2s](blake2s/README.md) | BLAKE2s keyed and unkeyed hashing with V128 u32x4 kernels | [Results](blake2s/BENCHMARK.md) |
| [justjavac/sha1](sha1/README.md) | SHA-1 hashing and 4-way parallel batch hashing | [Results](sha1/BENCHMARK.md) |
| [justjavac/md5](md5/README.md) | MD5 hashing and 4-way SIMD multi-buffer batch hashing | [Results](md5/BENCHMARK.md) |
| [justjavac/chachapoly](chachapoly/README.md) | RFC 8439 ChaCha20-Poly1305 AEAD | [Results](chachapoly/BENCHMARK.md) |
| [justjavac/argon2](argon2/README.md) | Argon2d/i/id password hashing with BlaMka SIMD blocks | [Results](argon2/BENCHMARK.md) |
| [justjavac/scrypt](scrypt/README.md) | scrypt password KDF with SIMD Salsa20/8 BlockMix | [Results](scrypt/BENCHMARK.md) |
| [justjavac/pbkdf2](pbkdf2/README.md) | PBKDF2-HMAC-SHA256 with 4-lane SHA-256 block chains | [Results](pbkdf2/BENCHMARK.md) |
| [justjavac/inflate](inflate/README.md) | Raw DEFLATE (RFC 1951) decompression | [Results](inflate/BENCHMARK.md) |
| [justjavac/bitunpack](bitunpack/README.md) | LSB-first packed integer bit unpacking | [Results](bitunpack/BENCHMARK.md) |
| [justjavac/crc32c](crc32c/README.md) | CRC-32C Castagnoli checksum and continuation | [Results](crc32c/BENCHMARK.md) |

## Portability

Libraries support Windows, Linux, and macOS (ARM64) on `native`, `wasm`,
`wasm-gc`, and `js`. Push and pull-request CI runs four-backend tests on Linux
and Windows plus `Shared checks`; macOS tests run on opt-in manual CI dispatch
(`include_macos=true`, best one module per dispatch on a branch) because hosted
macOS runners on this account can leave queued jobs unassigned until queue TTL
cancellation. Where implemented, `V128` kernels run on native and linear-memory
Wasm; Wasm GC/JS use scalar code. Ryu is scalar on every target. Guides document
dispatch and limits.

Use [MoonBit](https://www.moonbitlang.com/download) (CI pins the immutable toolchain
`1.0.0-rc3+db98f2bb1-nightly`), a platform C compiler for native builds, and Node.js for JavaScript
(CI uses Node.js 24).

## Build and benchmark

From the repository root:

```text
moon update
moon check --target all --deny-warn
moon test --target all
moon info
moon fmt
moon -C benchmarks test --target all
moon run scripts/benchmark.mbtx crc32
```

Replace `crc32` with any library. [Benchmark reports](benchmarks/README.md)
compare matching operations within each OS/backend and retain complete CI
snapshots in `BENCHMARK-DATA.json`. Local results stay labelled local.
See [AGENTS.md](AGENTS.md) for development and coverage instructions, and the
[benchmark workflow](.github/workflows/benchmark.yml) for the full CI matrix.

Push benchmarks measure changed libraries in separate OS/library jobs.
Select the manual scope `all` for a collection-wide performance run.

Repository contributions are licensed under [MIT](LICENSE). Each module's
`LICENSE` preserves required upstream copyrights and license notices.
