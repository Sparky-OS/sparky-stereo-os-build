#!/usr/bin/env python3
"""Read mib-map.py's files: what each word of the card's MIB block does (row 1019, continuation 14).

usage: mib-map-read.py RUN.tsv [RUN2.tsv ...] [--top N]

For each word of each run: constant (one value throughout), counting (never falls, apart from a wrap at 2^24 or
2^32), or read-clear (rises and falls: each read is what accrued since the previous one); its rate per second
(counting: the increase; read-clear: the values themselves); its correlation with the frames received in the same
interval (ethtool's rx_mpdu_cnt, recorded beside each sample). Words the driver itself reads are marked "drv": their
values are what accrued since the driver's last read, not since ours. With several runs (name them after their
channel: view-ch149.tsv, map-ch44.tsv), the rates are put side by side with each run's ratio to the first, so a
word that moves with the other networks' traffic shows as one whose rate rises from the clean channel to the shared
one and follows the frames received. Reads only the files; prints addresses and numbers.
"""
import argparse
import math
import os
import re
import statistics
import sys


def load(path):
    head, cols, rows = [], None, []
    for line in open(path, encoding="utf-8"):
        line = line.rstrip("\n")
        if line.startswith("#"):
            head.append(line)
        elif line.startswith("mono\t"):
            cols = line.split("\t")
        elif line and cols:
            rows.append(line.split("\t"))
    if not cols:
        raise ValueError("%s: no column header" % path)
    drv = set()
    for h in head:
        if "the driver itself reads" in h:
            drv = set(int(x, 16) for x in re.findall(r"0x[0-9a-f]{8}", h))
    t = [float(r[0]) for r in rows]
    rx = [int(r[1]) if r[1] != "-" else None for r in rows]
    words = [int(c, 16) for c in cols[2:]]
    vals = {w: [int(r[i + 2], 16) for r in rows] for i, w in enumerate(words)}
    return t, rx, words, vals, drv


def classify(v):
    if len(set(v)) == 1:
        return "constant", None
    falls = [i for i in range(1, len(v)) if v[i] < v[i - 1]]
    if not falls:
        return "counting", None
    wrap_ok = all(v[i - 1] > 0x800000 and v[i] < 0x800000 for i in falls) and len(falls) <= max(1, len(v) // 20)
    if wrap_ok:
        return "counting", 1 << (32 if max(v) > 0xffffff else 24)
    return "read-clear", None


def per_interval(kind, v, wrap):
    if kind == "counting":
        out = []
        for i in range(1, len(v)):
            d = v[i] - v[i - 1]
            if d < 0 and wrap:
                d += wrap
            out.append(d)
        return out
    return v[1:]


def corr(a, b):
    pairs = [(x, y) for x, y in zip(a, b) if x is not None and y is not None]
    if len(pairs) < 3:
        return None
    xs, ys = zip(*pairs)
    mx, my = statistics.mean(xs), statistics.mean(ys)
    sx = math.sqrt(sum((x - mx) ** 2 for x in xs))
    sy = math.sqrt(sum((y - my) ** 2 for y in ys))
    if sx == 0 or sy == 0:
        return None
    return sum((x - mx) * (y - my) for x, y in pairs) / (sx * sy)


def analyse(path):
    t, rx, words, vals, drv = load(path)
    dt = [t[i] - t[i - 1] for i in range(1, len(t))]
    rxd = [(rx[i] - rx[i - 1]) if rx[i] is not None and rx[i - 1] is not None else None for i in range(1, len(rx))]
    span = sum(dt) or 1.0
    res = {}
    for w in words:
        kind, wrap = classify(vals[w])
        if kind == "constant":
            res[w] = {"kind": kind, "value": vals[w][0]}
            continue
        pi = per_interval(kind, vals[w], wrap)
        rate = sum(pi) / span
        res[w] = {"kind": kind, "rate": rate, "corr": corr(pi, rxd), "drv": w in drv}
    frames = sum(x for x in rxd if x is not None) / span if any(x is not None for x in rxd) else None
    return res, frames, len(t), drv


def label(path):
    m = re.search(r"ch(\d+)", os.path.basename(path))
    return "ch%s" % m.group(1) if m else os.path.basename(path)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("runs", nargs="+")
    ap.add_argument("--top", type=int, default=40)
    a = ap.parse_args(argv)
    runs = [(label(p), analyse(p)) for p in a.runs]
    for name, (res, frames, n, _) in runs:
        kinds = {}
        for r in res.values():
            kinds[r["kind"]] = kinds.get(r["kind"], 0) + 1
        print("# %s: %d samples, frames received %s a second; words: %s" % (
            name, n, "%.1f" % frames if frames is not None else "?",
            ", ".join("%s %d" % kv for kv in sorted(kinds.items()))))
    first = runs[0][1][0]
    moving = sorted({w for _, (res, _, _, _) in runs for w, r in res.items() if r["kind"] != "constant"})
    def key(w):
        cs = [abs(r[w]["corr"]) for _, (r, _, _, _) in runs if w in r and r[w].get("corr") is not None]
        return -(max(cs) if cs else 0)
    print("# words that move, ordered by their strongest correlation with the frames received in any run")
    print("# address    " + "  ".join("%-34s" % name for name, _ in runs))
    for w in sorted(moving, key=key)[:a.top]:
        cells = []
        for name, (res, _, _, _) in runs:
            r = res.get(w)
            if not r:
                cells.append("%-34s" % "-")
            elif r["kind"] == "constant":
                cells.append("%-34s" % ("constant 0x%x" % r["value"]))
            else:
                base = first.get(w, {}).get("rate")
                ratio = (" x%.1f" % (r["rate"] / base)) if base and r is not first.get(w) and base > 0 else ""
                cells.append("%-34s" % ("%s %.0f/s r=%s%s%s" % (
                    "rc" if r["kind"] == "read-clear" else "up", r["rate"],
                    "%.2f" % r["corr"] if r["corr"] is not None else "-", ratio, " drv" if r["drv"] else "")))
        print("0x%08x  %s" % (w, "  ".join(cells)))
    for w in (0x820ed02c, 0x820ed048, 0x820ed054, 0x820ed058):
        print("# 0x%08x: %s" % (w, "; ".join(
            "%s %s" % (name, ("constant 0x%x" % res[w]["value"]) if res.get(w, {}).get("kind") == "constant" else
                       ("%s %.0f/s r=%s" % (res[w]["kind"], res[w]["rate"],
                                             "%.2f" % res[w]["corr"] if res[w]["corr"] is not None else "-"))
                       if w in res else "not read") for name, (res, _, _, _) in runs)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
