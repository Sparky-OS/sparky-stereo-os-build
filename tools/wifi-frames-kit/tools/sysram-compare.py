#!/usr/bin/env python3
"""Compare the CONN_INFRA SYSRAM span of the Windows driver's runtime data file with a sysram-read.py output, by
counts only: no byte of either side is printed (the Windows file holds the card's address and stays in the lane).

  sysram-compare.py WINDOWS_FILE SYSRAM_READ [--block N]

The Windows file's layout is the one tools/runtime-data-sections.py prints: a header, then sections of a count byte,
that many 16-byte {u32 address, u32 length, 8 more bytes} entries, a u32 total, and that much data in entry order,
then a 5-byte trailer.
Its SYSRAM entries (0x7c05xxxx) are laid on the page by address; the Linux read is taken from the connac2 page
0x1805xxxx when it is there (the host alias 0x7c05xxxx read all zero on 2026-11-30), offset for offset.
Per block of N bytes (default 64): bytes non-zero under Windows, under Linux, equal, and equal among the bytes non-zero
on either side; then the totals, and how the blocks split: filled on both, only under Windows, only under Linux, empty.
"""
import argparse
import re
import struct
import sys


def windows_sysram(path):
    data = open(path, "rb").read()
    out = {}
    i = 0x30
    while i < len(data) - 1:
        n = data[i]
        if n == 0 or i + 1 + 16 * n + 4 > len(data):
            break
        ents = [struct.unpack_from("<II", data, i + 1 + 16 * k) for k in range(n)]
        total = struct.unpack_from("<I", data, i + 1 + 16 * n)[0]
        if total != sum(l for _, l in ents):
            break
        p = i + 1 + 16 * n + 4
        for addr, ln in ents:
            if (addr & 0xffff0000) == 0x7c050000:
                for k in range(ln):
                    out[(addr & 0xffff) + k] = data[p + k]
            p += ln
        # each section's data is followed by a 5-byte trailer (0x01d5-0x01d9 before the section at 0x01da, and so on)
        i = p + 5
    return out


def linux_read(path):
    pages = {0x1805: {}, 0x7c05: {}}
    for line in open(path):
        m = re.match(r"0x([0-9a-f]{8})\s+((?:[0-9a-f]{2} ?)+)$", line.strip())
        if not m:
            continue
        a = int(m.group(1), 16)
        for k, b in enumerate(m.group(2).split()):
            if (a >> 16) in pages:
                pages[a >> 16][(a & 0xffff) + k] = int(b, 16)
    return pages


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("windows")
    ap.add_argument("sysram")
    ap.add_argument("--block", type=int, default=64)
    a = ap.parse_args()
    w = windows_sysram(a.windows)
    pages = linux_read(a.sysram)
    for page in (0x1805, 0x7c05):
        nz = sum(1 for v in pages[page].values() if v)
        print("Linux read, page 0x%04x0000: %d bytes, %d non-zero" % (page, len(pages[page]), nz))
    lx = pages[0x1805] if any(pages[0x1805].values()) else pages[0x7c05]
    offs = sorted(o for o in w if o in lx)
    print("Windows SYSRAM bytes: %d (offsets 0x%x-0x%x); compared with the Linux read at the same offsets: %d" % (
        len(w), min(w), max(w), len(offs)))
    split = {"both": 0, "windows only": 0, "linux only": 0, "empty": 0}
    tot = dict(wnz=0, lnz=0, eq=0, eq_nz=0, either=0)
    print("block      Windows-nz Linux-nz equal equal-among-non-zero")
    for b0 in range(offs[0] - offs[0] % a.block, offs[-1] + 1, a.block):
        blk = [o for o in offs if b0 <= o < b0 + a.block]
        if not blk:
            continue
        wnz = sum(1 for o in blk if w[o])
        lnz = sum(1 for o in blk if lx[o])
        eq = sum(1 for o in blk if w[o] == lx[o])
        either = [o for o in blk if w[o] or lx[o]]
        eq_nz = sum(1 for o in either if w[o] == lx[o])
        for k, v in (("wnz", wnz), ("lnz", lnz), ("eq", eq), ("eq_nz", eq_nz), ("either", len(either))):
            tot[k] += v
        kind = "both" if wnz and lnz else "windows only" if wnz else "linux only" if lnz else "empty"
        split[kind] += 1
        print("0x%04x+%-3d %10d %8d %5d %5d of %d  %s" % (b0, len(blk), wnz, lnz, eq, eq_nz, len(either), kind))
    print("totals: Windows non-zero %d, Linux non-zero %d, equal %d of %d, equal among the %d non-zero on either side: %d"
          % (tot["wnz"], tot["lnz"], tot["eq"], len(offs), tot["either"], tot["eq_nz"]))
    print("blocks of %d bytes: %s" % (a.block, ", ".join("%s %d" % kv for kv in split.items())))
    return 0


if __name__ == "__main__":
    sys.exit(main())
