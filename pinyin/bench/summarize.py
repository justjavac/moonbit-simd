import collections


def parse(path):
    data = collections.defaultdict(dict)
    for line in open(path, encoding="utf-8"):
        line = line.strip()
        if "|" not in line:
            continue
        parts = line.split("|")
        if parts[0] not in ("CHUNKS", "CHAR", "SCALE"):
            continue
        kind, case, lib = parts[0], parts[1], parts[2]
        kv = dict(p.split("=", 1) for p in parts[3:])
        data[(kind, case)][lib] = (
            int(kv["chars"]),
            int(kv["iters"]),
            float(kv["us"]),
            float(kv["ns_per_char"]),
            float(kv["mchars_per_s"]),
        )
    return data


libs = ["justjavac/pinyin", "walkzzz/pinyin", "wjhfather/pinyin-toolkit"]
for target in ("js", "native"):
    d = parse(f"out_{target}.txt")
    print(f"===== {target} =====")
    print("| Case | chars | Lib | ns/char | Mchars/s | speedup |")
    print("|---|---:|---|---:|---:|---:|")
    for key in [
        ("CHUNKS", "prose"),
        ("CHUNKS", "phrase"),
        ("CHUNKS", "single"),
        ("CHUNKS", "mixed"),
        ("CHAR", "all_readings"),
    ]:
        row = d[key]
        mine = row["justjavac/pinyin"][3]
        others = [row[l][3] for l in libs if l != "justjavac/pinyin"]
        for lib in libs:
            chars, iters, us, ns, m = row[lib]
            sp = max(others) / ns if lib == "justjavac/pinyin" else mine / ns
            print(
                f"| {key[0]} {key[1]} | {chars} | {lib} | {ns:.1f} | {m:.2f} | {sp:.2f}x |"
            )
    print("SCALE:")
    print("| len | Lib | ns/char | Mchars/s |")
    print("|---:|---|---:|---:|")
    for ln in (1000, 2000, 4000, 8000):
        row = d[("SCALE", f"len={ln}")]
        for lib in libs:
            chars, iters, us, ns, m = row[lib]
            print(f"| {ln} | {lib} | {ns:.1f} | {m:.2f} |")
