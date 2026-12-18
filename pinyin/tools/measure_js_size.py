#!/usr/bin/env python3
"""Measure the JS bundle size of the pinyin tables and library.

Method:

1. Build an empty MoonBit executable to JS (baseline).
2. Build a minimal executable that calls `@pinyin.pinyin("你好")` to JS.
3. Build `examples/basic` to JS.

Reports the raw and gzip-compressed JS sizes, the incremental size of the
library (probe minus baseline), the ratio to the base64 payload, and checks
that every base64 chunk appears exactly once in the output (no duplicated
tables from inlining).
"""

from __future__ import annotations

import gzip
import os
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

EMPTY_MOD = """name = "probe/empty"

version = "0.1.0"

source = "src"

supported_targets = "js"
"""

EMPTY_PKG = """pkgtype(kind: "executable")
"""

EMPTY_MAIN = """fn main {
  println("ok")
}
"""

PROBE_PKG = """import {
  "justjavac/pinyin",
}

pkgtype(kind: "executable")
"""

PROBE_MAIN = """fn main {
  println(@pinyin.pinyin("你好"))
}
"""


def find_single_js(target_dir: str) -> str:
    js_files = []
    for dirpath, _dirnames, filenames in os.walk(target_dir):
        for name in filenames:
            if name.endswith(".js"):
                js_files.append(os.path.join(dirpath, name))
    if len(js_files) != 1:
        raise SystemExit(f"expected one JS artifact, found {js_files}")
    return js_files[0]


def build_empty() -> tuple[int, bytes]:
    probe_dir = tempfile.mkdtemp(prefix="pinyin-empty-")
    try:
        os.makedirs(os.path.join(probe_dir, "src"), exist_ok=True)
        with open(os.path.join(probe_dir, "moon.mod"), "w", encoding="utf-8") as f:
            f.write(EMPTY_MOD)
        with open(
            os.path.join(probe_dir, "src", "moon.pkg"), "w", encoding="utf-8"
        ) as f:
            f.write(EMPTY_PKG)
        with open(
            os.path.join(probe_dir, "src", "main.mbt"), "w", encoding="utf-8"
        ) as f:
            f.write(EMPTY_MAIN)
        result = subprocess.run(
            ["moon", "build", "--target", "js", "--release"],
            cwd=probe_dir,
            capture_output=True,
            text=True,
        )
        if result.returncode != 0:
            sys.stderr.write(result.stdout)
            sys.stderr.write(result.stderr)
            raise SystemExit("moon build failed for the empty probe")
        data = open(find_single_js(os.path.join(probe_dir, "_build")), "rb").read()
        return len(data), data
    finally:
        shutil.rmtree(probe_dir, ignore_errors=True)


def build_example(path: str, create_probe: bool = False) -> tuple[int, bytes]:
    out_dir = tempfile.mkdtemp(prefix="pinyin-js-")
    probe_dir = os.path.join(ROOT, "examples", "_size_probe")
    try:
        if create_probe:
            os.makedirs(probe_dir, exist_ok=True)
            with open(os.path.join(probe_dir, "moon.pkg"), "w", encoding="utf-8") as f:
                f.write(PROBE_PKG)
            with open(os.path.join(probe_dir, "main.mbt"), "w", encoding="utf-8") as f:
                f.write(PROBE_MAIN)
        result = subprocess.run(
            [
                "moon",
                "build",
                "--target",
                "js",
                "--release",
                "--target-dir",
                out_dir,
                path,
            ],
            cwd=ROOT,
            capture_output=True,
            text=True,
        )
        if result.returncode != 0:
            sys.stderr.write(result.stdout)
            sys.stderr.write(result.stderr)
            raise SystemExit(f"moon build failed for {path}")
        data = open(find_single_js(out_dir), "rb").read()
        return len(data), data
    finally:
        shutil.rmtree(out_dir, ignore_errors=True)
        if create_probe:
            shutil.rmtree(probe_dir, ignore_errors=True)


def extract_blobs() -> tuple[list[str], int]:
    """Return (all base64 chunks, decoded byte total) from table.mbt."""
    text = open(os.path.join(ROOT, "table.mbt"), encoding="utf-8").read()
    chunks = re.findall(
        r'^const\s+[A-Z][A-Z0-9_]*_\d+\s*:\s*String\s*=\s*"([A-Za-z0-9+/=]*)"\s*$',
        text,
        re.M,
    )
    decoded = sum(len(c) // 4 * 3 for c in chunks)
    return chunks, decoded


def gzip_size(data: bytes) -> int:
    return len(gzip.compress(data, compresslevel=9))


def main() -> int:
    base_bytes, base_data = build_empty()
    probe_bytes, probe_data = build_example("examples/_size_probe", True)
    example_bytes, example_data = build_example("examples/basic")
    chunks, decoded = extract_blobs()
    b64_chars = sum(len(c) for c in chunks)
    increment = probe_bytes - base_bytes
    missing = [i for i, c in enumerate(chunks) if probe_data.count(c.encode()) != 1]
    example_missing = [
        i for i, c in enumerate(chunks) if example_data.count(c.encode()) != 1
    ]

    print(f"base64 chars:             {b64_chars}")
    print(f"decoded blob bytes:       {decoded}")
    print(f"baseline JS bytes:        {base_bytes} (gzip {gzip_size(base_data)})")
    print(f"minimal probe JS bytes:   {probe_bytes} (gzip {gzip_size(probe_data)})")
    print(f"example JS bytes:         {example_bytes} (gzip {gzip_size(example_data)})")
    print(f"JS increment (raw):       {increment} bytes")
    print(f"JS increment (gzip):      {gzip_size(probe_data) - gzip_size(base_data)} bytes")
    print(f"ratio to base64 chars:    {increment / b64_chars:.4f}x")
    print(f"ratio to decoded bytes:   {increment / decoded:.4f}x")
    print(f"probe chunks present once: {len(chunks) - len(missing)}/{len(chunks)}")
    print(f"example chunks present once: {len(chunks) - len(example_missing)}/{len(chunks)}")
    ok = not missing and not example_missing
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
