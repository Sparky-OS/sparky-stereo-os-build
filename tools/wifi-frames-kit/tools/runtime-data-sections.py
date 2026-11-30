#!/usr/bin/env python3
"""Lay out a MediaTek Windows driver's runtime data file (mtkRunTimeDataWdi.bin) by its structure alone (row 1019,
continuation 5). Prints no address of the card: the six bytes at offset 20 and every other place they recur are
blanked before anything is read further, and no data byte is printed.

usage: runtime-data-sections.py FILE

What it shows: the header's chip id (offset 1, 16 bits little-endian) and the printable build stamp; then every
section, found as the driver lays them out: a count byte, that many 16-byte entries {u32 address, u32 length,
8 zero bytes}, a u32 total equal to the sum of the lengths, then that many bytes of data read from those addresses.
For each section: its address ranges, where its data lies in the file, and which address space each range is in
(0x7c05xxxx: CONN_INFRA SYSRAM as mt7925/pci.c:219 names that page; an address inside the RAM code's region list
given with --regions START:LEN,...: that firmware region). Then the checks that tell one memory image from
several moments: every address read twice, compared.
"""
import struct
import sys


def main(argv):
    if len(argv) < 2:
        sys.exit(__doc__)
    d = bytearray(open(argv[1], "rb").read())
    regions = []
    for a in argv[2:]:
        if a.startswith("--regions="):
            for r in a.split("=", 1)[1].split(","):
                s, n = r.split(":")
                regions.append((int(s, 0), int(n, 0)))
    mac = bytes(d[20:26])
    k = d.find(mac)
    while k != -1:
        d[k:k + 6] = b"\0" * 6
        k = d.find(mac, k + 1)
    u32 = lambda o: struct.unpack_from("<I", d, o)[0]
    stamp = bytes(d[28:42]).decode("ascii", "replace")
    print("size %d; chip id 0x%04x at offset 1; text at 28: %r; the card's address at 20 (not shown)" % (
        len(d), struct.unpack_from("<H", d, 1)[0], stamp))
    secs = []
    o = 0
    while o < len(d) - 40:
        n = d[o]
        ok = 1 <= n <= 12
        ents = []
        if ok:
            for i in range(n):
                e = o + 1 + 16 * i
                a, ln = u32(e), u32(e + 4)
                if not (0 <= ln < 0x4000) or a < 0x10000 or any(d[e + 8:e + 16]):
                    ok = False
                    break
                ents.append((a, ln))
        t = o + 1 + 16 * n
        if ok and sum(ln for _, ln in ents) > 0 and u32(t) == sum(ln for _, ln in ents):
            secs.append((o, ents, t + 4))
            o = t + 4 + sum(ln for _, ln in ents)
            continue
        o += 1

    def space(a):
        if 0x7c050000 <= a < 0x7c060000:
            return "CONN_INFRA SYSRAM"
        for i, (s, n) in enumerate(regions):
            if s <= a < s + n:
                return "RAM code region %d" % i
        return "unplaced"

    img = []
    for o, ents, start in secs:
        m, p = {}, start
        for a, ln in ents:
            for k in range(ln):
                m[a + k] = d[p + k]
            p += ln
        img.append(m)
        print("section at 0x%04x: %s; data 0x%04x-0x%04x" % (o, ", ".join(
            "0x%08x+0x%x (%s)" % (a, ln, space(a)) for a, ln in ents), start, p - 1))
    end = secs[-1][2] + sum(ln for _, ln in secs[-1][1]) if secs else 0
    print("%d sections, the last ending at 0x%x of 0x%x" % (len(secs), end - 1, len(d)))
    seen = {}
    twice = same = 0
    for m in img:
        for a, v in m.items():
            if a in seen:
                twice += 1
                same += seen[a] == v
            else:
                seen[a] = v
    print("addresses read in more than one section: %d bytes, equal in all: %d" % (twice, same))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
