#!/usr/bin/env python3
"""Generate the pinyin-initials lookup table for `justjavac/pinyin_initials`.

Reads `kMandarin_8105.txt` from mozillazg/pinyin-data (MIT), keeps the
GB2312 level-1 characters plus a small curated exception list, and writes:

  * src/table.mbt            -- the base64-encoded `TABLE` constant
  * src/table_full_test.mbt  -- a full one-to-one assertion over every entry

Binary layout
-------------

Characters are sorted by Unicode code point and split into 82 buckets by the
high byte of the code point (0x4E..0x9F, i.e. U+4E00..U+9FFF).

Header: 11 coarse offsets followed by 82 fixed 2-byte bucket entries:

    coarse[0..10]          2 bytes big-endian each (22 bytes)
    [byte_len, first_low]  2 bytes per bucket (164 bytes)

  * coarse[k]  -- payload byte offset of bucket 8*k; a lookup starts there
                  and only sums the byte lengths of up to 7 preceding buckets
  * byte_len   -- number of payload bytes in this bucket (0 for an empty bucket)
  * first_low  -- low byte of the first code point in this bucket (0 if empty)

Payload: buckets concatenated in order.  Inside a bucket the code points are
strictly increasing, so each character after the first only stores the delta
from its predecessor.  Every character takes one byte, laid out as a mixed
radix over the 23 possible pinyin initials (a..z minus i, u, v):

    code < 230  ->  direct delta:  delta = code / 23 + 1 (1..10)
                                   letter = code % 23
    code >= 230 ->  escape:        letter = code - 230 (0..22)
                                   followed by a 7-bit LEB128 varint delta

The first character of a bucket is stored as its bare letter index (0..22).

The concatenation of header and payload is encoded with standard base64 and
emitted as `const TABLE : String`.  Only printable ASCII is used.
"""

from __future__ import annotations

import argparse
import base64
import os
import re
import sys
import unicodedata
from dataclasses import dataclass

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)

ALPHABET = "abcdefghjklmnopqrstwxyz"
assert len(ALPHABET) == 23

# Pinyin initials never use i, u or v, so the alphabet has 23 symbols.
# 10 direct delta classes * 23 letters = 230 direct codes.
MAX_DIRECT_DELTA = 10
DIRECT_CODES = MAX_DIRECT_DELTA * len(ALPHABET)  # 230

BUCKET_LO = 0x4E
BUCKET_HI = 0x9F
BUCKET_COUNT = BUCKET_HI - BUCKET_LO + 1  # 82
COARSE_STEP = 8
COARSE_COUNT = (BUCKET_COUNT + COARSE_STEP - 1) // COARSE_STEP  # 11
COARSE_SIZE = COARSE_COUNT * 2  # 22
HEADER_SIZE = COARSE_SIZE + BUCKET_COUNT * 2  # 186

# Curated exceptions: characters outside GB2312 level 1 that are common in
# technical writing, personal names, or everyday text.  Each must exist in
# kMandarin_8105.txt; the script fails loudly otherwise.
EXCEPTIONS = [
    # Technical / documentation vocabulary
    "浏",  # liú  浏览
    "渲",  # xuàn 渲染
    "熵",  # shāng 熵
    "阈",  # yù   阈值
    # Frequent characters in personal names and everyday words
    "鑫", "淼", "焱", "垚", "犇", "骉", "赟", "彧", "翀", "珺", "喆", "昇", "晟",
    "昊", "昱", "晔", "曦", "睿", "楠", "梓", "萱", "薇", "馨", "妍", "媛", "婷",
    "璇", "璐", "瑾", "瑜", "琛", "琦", "琪", "玥", "宸", "潇", "玮", "珈", "璟",
    "昀", "昕", "晗", "旻", "翊", "婧", "堃", "娅", "煜", "炜", "炫", "铠", "钰",
    "皓", "晖", "靓",
    # Everyday words
    "忐",  # tǎn  忐忑
    "忑",  # tè
    "尴",  # gān  尴尬
    "尬",  # gà
    "圳",  # zhèn 深圳
    "帷",  # wéi  帷幕
]


def parse_source(path: str) -> dict[int, str]:
    """Parse `kMandarin_8105.txt` into {code point: first pinyin initial}."""
    result: dict[int, str] = {}
    line_re = re.compile(r"^U\+([0-9A-Fa-f]+):\s*([^\s#]+)")
    with open(path, encoding="utf-8") as f:
        for lineno, raw in enumerate(f, 1):
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            m = line_re.match(line)
            if not m:
                raise ValueError(f"{path}:{lineno}: cannot parse {raw!r}")
            cp = int(m.group(1), 16)
            pinyin = m.group(2).split(",")[0]
            # NFD splits accented vowels (and ü) into base letter + marks;
            # the first ASCII [a-z] is the initial.
            initial = next(
                (ch for ch in unicodedata.normalize("NFD", pinyin) if "a" <= ch <= "z"),
                None,
            )
            if initial is None:
                raise ValueError(f"{path}:{lineno}: no ASCII initial in {pinyin!r}")
            result[cp] = initial
    return result


def gb2312_level1() -> set[int]:
    """The 3,755 GB2312 level-1 hanzi (rows 16..55)."""
    chars: set[int] = set()
    for hi in range(0xB0, 0xD8):
        for lo in range(0xA1, 0xFF):
            try:
                chars.add(ord(bytes([hi, lo]).decode("gb2312")))
            except UnicodeDecodeError:
                pass
    return chars


def letter_index(letter: str) -> int:
    return ALPHABET.index(letter)


def encode_varint(n: int) -> bytes:
    out = bytearray()
    while n >= 128:
        out.append((n & 0x7F) | 0x80)
        n >>= 7
    out.append(n)
    return bytes(out)


@dataclass
class Stats:
    chars: int
    base_chars: int
    exception_chars: int
    header_bytes: int
    payload_bytes: int
    blob_bytes: int
    base64_chars: int
    escapes: int
    max_bucket_chars: int
    max_bucket_bytes: int
    missing_level1: list[int]


def encode(entries: dict[int, str]) -> tuple[bytes, Stats]:
    """Encode {code point: initial} into the binary blob."""
    if not entries:
        raise ValueError("empty table")
    buckets: list[list[tuple[int, str]]] = [[] for _ in range(BUCKET_COUNT)]
    for cp in sorted(entries):
        if not (0x4E00 <= cp <= 0x9FFF):
            raise ValueError(f"code point U+{cp:04X} is outside U+4E00..U+9FFF")
        letter = entries[cp]
        if letter not in ALPHABET:
            raise ValueError(f"U+{cp:04X}: unsupported initial {letter!r}")
        buckets[(cp >> 8) - BUCKET_LO].append((cp, letter))

    payload = bytearray()
    coarse: list[int] = []
    byte_lens: list[int] = []
    first_lows: list[int] = []
    escapes = 0
    for bi, bucket in enumerate(buckets):
        start = len(payload)
        if bi % COARSE_STEP == 0:
            coarse.append(start)
        prev: int | None = None
        for cp, letter in bucket:
            li = letter_index(letter)
            if prev is None:
                payload.append(li)
            else:
                delta = cp - prev
                if 1 <= delta <= MAX_DIRECT_DELTA:
                    payload.append((delta - 1) * len(ALPHABET) + li)
                else:
                    payload.append(DIRECT_CODES + li)
                    payload += encode_varint(delta)
                    escapes += 1
            prev = cp
        byte_len = len(payload) - start
        if byte_len > 255:
            raise ValueError(f"bucket 0x{BUCKET_LO + bi:02X} is {byte_len} bytes (> 255)")
        byte_lens.append(byte_len)
        first_lows.append((bucket[0][0] & 0xFF) if bucket else 0)

    header = bytearray()
    for offset in coarse:
        if offset > 0xFFFF:
            raise ValueError(f"coarse offset {offset} does not fit in 16 bits")
        header.append((offset >> 8) & 0xFF)
        header.append(offset & 0xFF)
    for byte_len, first_low in zip(byte_lens, first_lows):
        header.append(byte_len)
        header.append(first_low)

    assert len(coarse) == COARSE_COUNT
    assert len(header) == HEADER_SIZE
    blob = bytes(header) + bytes(payload)
    stats = Stats(
        chars=len(entries),
        base_chars=0,
        exception_chars=0,
        header_bytes=len(header),
        payload_bytes=len(payload),
        blob_bytes=len(blob),
        base64_chars=len(base64.b64encode(blob)),
        escapes=escapes,
        max_bucket_chars=max(len(b) for b in buckets),
        max_bucket_bytes=max(byte_lens),
        missing_level1=[],
    )
    return blob, stats


def format_string_literal(s: str, *, ascii_only: bool = True) -> str:
    """Emit one single-line string literal (keeps JS output at 1.00x)."""
    if ascii_only and any(not (0x20 <= ord(ch) <= 0x7E) for ch in s):
        raise ValueError("string literal must contain printable ASCII only")
    if '"' in s or "\\" in s or "\n" in s:
        raise ValueError("unexpected quote/backslash/newline in literal")
    return f'"{s}"'


def table_mbt_content(blob: bytes, stats: Stats) -> str:
    b64 = base64.b64encode(blob).decode("ascii")
    return f'''///|
/// Generated by `tools/generate.py`. Do not edit by hand.
///
/// Base64-encoded lookup table for pinyin initials.
///
/// Layout (see `tools/generate.py` for the full specification):
/// - 11 coarse offsets of 2 bytes each (big-endian payload byte offset of
///   buckets 0, 8, ..., 80);
/// - 82 bucket entries of 2 bytes each: `[byte_len, first_low]` for code
///   point high bytes `0x4E..0x9F` (U+4E00..U+9FFF);
/// - payload buckets: 1 byte per character over the 23-letter alphabet
///   `{ALPHABET}` (i/u/v are not pinyin initials), 10 direct delta classes
///   (1..10) plus a LEB128 escape for larger gaps.
///
/// Entries: {stats.chars} characters ({stats.base_chars} GB2312 level-1
/// + {stats.exception_chars} curated exceptions).
/// Blob: {stats.blob_bytes} bytes, base64: {stats.base64_chars} chars.
const TABLE : String = {format_string_literal(b64)}
'''


def full_test_mbt_content(entries: dict[int, str]) -> str:
    chars = "".join(chr(cp) for cp in sorted(entries))
    letters = "".join(entries[cp] for cp in sorted(entries))
    return f'''///|
/// Generated by `tools/generate.py`. Do not edit by hand.
///
/// Every character in the generated table paired with the initial derived
/// from `kMandarin_8105.txt`.
const EXPECTED_CHARS : String = {format_string_literal(chars, ascii_only=False)}

///|
const EXPECTED_LETTERS : String = {format_string_literal(letters)}

///|
test "full table: every generated character maps to its source initial" {{
  let chars = EXPECTED_CHARS.to_array()
  let letters = EXPECTED_LETTERS.to_array()
  assert_eq(chars.length(), {len(chars)})
  assert_eq(letters.length(), {len(letters)})
  for i in 0..<chars.length() {{
    assert_eq(@pinyin_initials.first_letter(chars[i]), Some(letters[i]))
    assert_eq(
      @pinyin_initials.first_letters(chars[i].to_string()),
      letters[i].to_string(),
    )
  }}
}}
'''


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument(
        "--source",
        default=os.path.join(HERE, "kMandarin_8105.txt"),
        help="path to kMandarin_8105.txt (default: alongside this script)",
    )
    parser.add_argument(
        "--check",
        action="store_true",
        help="generate in memory and verify checked-in files are up to date",
    )
    args = parser.parse_args()

    source = parse_source(args.source)
    level1 = gb2312_level1()
    base = {cp: source[cp] for cp in level1 if cp in source}
    missing_level1 = sorted(cp for cp in level1 if cp not in source)

    exceptions: dict[int, str] = {}
    for ch in EXCEPTIONS:
        cp = ord(ch)
        if cp in level1:
            raise ValueError(f"exception {ch} (U+{cp:04X}) is already GB2312 level 1")
        if cp not in source:
            raise ValueError(f"exception {ch} (U+{cp:04X}) is missing from kMandarin_8105.txt")
        if cp in exceptions:
            raise ValueError(f"duplicate exception {ch} (U+{cp:04X})")
        exceptions[cp] = source[cp]

    entries = {**base, **exceptions}
    blob, stats = encode(entries)
    stats.base_chars = len(base)
    stats.exception_chars = len(exceptions)
    stats.missing_level1 = missing_level1

    outputs = {
        os.path.join(ROOT, "src", "table.mbt"): table_mbt_content(blob, stats),
        os.path.join(ROOT, "src", "table_full_test.mbt"): full_test_mbt_content(
            entries
        ),
    }
    if args.check:
        stale = []
        for path, content in outputs.items():
            if not os.path.exists(path):
                stale.append(f"{os.path.relpath(path, ROOT)} (missing)")
                continue
            with open(path, encoding="utf-8", newline="") as f:
                if f.read().replace("\r\n", "\n") != content:
                    stale.append(os.path.relpath(path, ROOT))
        if stale:
            print("out of date: " + ", ".join(stale), file=sys.stderr)
            print("run `python tools/generate.py` to regenerate", file=sys.stderr)
            return 1
        print("generated files are up to date")
        return 0
    for path, content in outputs.items():
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(content)

    print(f"source entries:      {len(source)}")
    print(f"GB2312 level 1:      {len(level1)} total, {len(base)} in source, {len(missing_level1)} missing")
    print("  missing from source: " + " ".join(f"U+{cp:04X} {chr(cp)}" for cp in missing_level1))
    print(f"exceptions added:    {stats.exception_chars}")
    print(f"table entries:       {stats.chars}")
    print(
        f"header:              {stats.header_bytes} bytes ({COARSE_COUNT} coarse offsets x 2 + {BUCKET_COUNT} buckets x 2)"
    )
    print(f"payload:             {stats.payload_bytes} bytes ({stats.escapes} escaped deltas)")
    print(f"binary blob:         {stats.blob_bytes} bytes")
    print(f"base64:              {stats.base64_chars} chars")
    print(f"max bucket:          {stats.max_bucket_chars} chars / {stats.max_bucket_bytes} bytes")
    print(f"bytes per char:      {stats.blob_bytes / stats.chars:.3f} (binary), {stats.base64_chars / stats.chars:.3f} (base64)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
