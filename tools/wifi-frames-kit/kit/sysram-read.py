#!/usr/bin/env python3
"""Read the card's CONN_INFRA SYSRAM through mt7921's own debugfs register path, read only (row 1019, continuation 5).

usage: MAIN_SESSION_RUNS_THIS=1 sysram-read.py --iface IF --out FILE [--range ADDR:LEN ...] [--debugfs DIR]

The Windows driver keeps a calibration cache of this card (its mtkRunTimeDataWdi.bin): ranges of the firmware's
memory and of CONN_INFRA SYSRAM, 0x7c05004c-0x7c0507c3 (mt7925/pci.c:219 names the 0x7c050000 page "CONN_INFRA
SYSRAM"). The same SYSRAM, read under Linux, says whether the firmware filled it the same way there. Default range:
that span, 0x7c05004c:0x778.

How: for every 32-bit word, the address goes to debugfs `regidx` (a variable of the driver) and the word comes back
from `regval` (mt7921_reg_get, mt7921/debugfs.c:19-28, under the driver's lock). For 0x7c000000-0x7c3fffff outside
the fixed map, mt7921 moves its L1 remap window to the word's 64 KB page and reads it there (mt7921/pci.c:136-139,
mt7921/mt7921.h:227-237), as it does for its own power control (mt7921/pci_mcu.c:9).
What it changes, and how it is undone: `regidx` (put back to what it was at the end, also on an error); the L1 remap
window (the driver sets it again before each of its own remapped accesses). Nothing is written to the chip's memory:
`regval` is only read. Only addresses inside the two pages below and the two control words are read (no register
with a side effect on read). No module load, no restart.
Output: FILE with one line per 16 bytes, "ADDRESS  bytes...", and a last line counting the non-zero words. Any place
the card's own address (its permanent one, from sysfs) would appear is blanked.

The path is proved in every run before anything else is read (continuation 6: three runs of the first form returned
only zeros, the whole 0x7c050000 page included, and a zeros-only read proves nothing). Two control words, read through
the same regidx/regval path and the same L1 remap, first and again last:
  MT_HW_CHIPID 0x70010200 (mt792x_regs.h:429): the driver reads it at probe through the L1 window for its
    "ASIC revision" line (mt7921/pci.c:410-415); its low 16 bits are 0x7922 on this card (0x7961 on an MT7921);
  0x18000140, CONN_INFRA's WFSYS software reset on connac2 (mt792x_dma.c:603-613; 0x7c000140 on mt7925): while the
    card runs, WFSYS_SW_RST_B (bit 0) and WFSYS_SW_INIT_DONE (bit 4, mt792x_regs.h:515-516) are set; it proves the
    window reaches CONN_INFRA in the 0x18000000 space the connac2 driver itself uses for it.
When either control reads otherwise, the run is refused as "path not proved": no range is read, FILE says why.
Ranges: the host alias 0x7c050000-0x7c05ffff (mt7925's name for the page; for mt7921, MT_CONN_STATUS 0x7c053c10,
mt792x_regs.h:497, lies in it) and the connac2 bus page 0x18050000-0x1805ffff (CONN_INFRA as mt792x_dma.c and
mt7915/regs.h:1013-1014 address it); both default spans are read, 0x7c05004c:0x778 and 0x1805004c:0x778.
"""
import argparse
import os
import struct
import sys

PAGES = ((0x7c050000, 0x7c060000), (0x18050000, 0x18060000))
DEFAULT = ("0x7c05004c:0x778", "0x1805004c:0x778")
CONTROLS = (
    (0x70010200, "MT_HW_CHIPID", lambda v: (v & 0xffff) in (0x7922, 0x7961), "low 16 bits 0x7922 (or 0x7961)"),
    (0x18000140, "CONN_INFRA WFSYS reset", lambda v: (v & 0x11) == 0x11, "bits 0 and 4 set"),
)


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--iface", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--range", action="append", default=[])
    ap.add_argument("--debugfs", help="the mt76 debugfs folder (default: the interface's phy's)")
    a = ap.parse_args()
    if os.environ.get("MAIN_SESSION_RUNS_THIS") != "1":
        sys.exit("sysram-read.py: refusing to start: set MAIN_SESSION_RUNS_THIS=1 (run by the main session on Daniel's word)")
    ranges = []
    for r in a.range or list(DEFAULT):
        s, _, n = r.partition(":")
        start, length = int(s, 0), int(n, 0)
        if start % 4 or length % 4 or length <= 0 or not any(lo <= start and start + length <= hi for lo, hi in PAGES):
            sys.exit("sysram-read.py: %s refused: 4-byte aligned ranges inside %s only" % (
                r, " or ".join("0x%x-0x%x" % (lo, hi - 1) for lo, hi in PAGES)))
        ranges.append((start, length))
    d = a.debugfs
    if not d:
        try:
            phy = open("/sys/class/net/%s/phy80211/name" % a.iface).read().strip()
        except OSError:
            sys.exit("sysram-read.py: no interface %s" % a.iface)
        d = "/sys/kernel/debug/ieee80211/%s/mt76" % phy
    idx, val = os.path.join(d, "regidx"), os.path.join(d, "regval")
    if not (os.path.exists(idx) and os.path.exists(val)):
        sys.exit("sysram-read.py: %s has no regidx/regval (not an mt76 radio, or debugfs not mounted)" % d)
    try:
        mac = bytes.fromhex(open("/sys/class/net/%s/phy80211/macaddress" % a.iface).read().strip().replace(":", ""))
    except (OSError, ValueError):
        mac = b""
    old = open(idx).read().strip()

    def word(addr):
        with open(idx, "w") as fh:
            fh.write("0x%x\n" % addr)
        with open(val) as fh:
            return int(fh.read().strip(), 0) & 0xffffffff

    def controls(when):
        res = []
        for addr, name, ok, want in CONTROLS:
            v = word(addr)
            res.append((ok(v), "# control %s, %s 0x%08x: 0x%08x (%s; wanted %s)" % (
                when, name, addr, v, "proved" if ok(v) else "NOT PROVED", want)))
        return res

    data = {}
    after = []
    try:
        before = controls("first")
        if all(ok for ok, _ in before):
            for start, length in ranges:
                buf = bytearray()
                for addr in range(start, start + length, 4):
                    buf += struct.pack("<I", word(addr))
                data[start] = buf
            after = controls("last")
    finally:
        with open(idx, "w") as fh:
            fh.write(old + "\n")
    if not all(ok for ok, _ in before + after):
        with open(a.out, "w") as out:
            out.write("\n".join(t for _, t in before + after) + "\n")
            out.write("# path not proved: %s; regidx put back to %s\n" % (
                "nothing read" if not after else "the ranges read are not kept", old))
        print("sysram-read.py: path not proved (a control word read wrong); %s; written to %s" % (
            "nothing read" if not after else "the ranges read are not kept", a.out), file=sys.stderr)
        return 3
    nz = total = 0
    with open(a.out, "w") as out:
        out.write("\n".join(t for _, t in before) + "\n")
        for start, buf in sorted(data.items()):
            if mac:
                k = buf.find(mac)
                while k != -1:
                    buf[k:k + 6] = b"\0" * 6
                    k = buf.find(mac, k + 1)
            for o in range(0, len(buf), 16):
                out.write("0x%08x  %s\n" % (start + o, " ".join("%02x" % b for b in buf[o:o + 16])))
            words = [buf[o:o + 4] for o in range(0, len(buf), 4)]
            total += len(words)
            nz += sum(1 for w in words if any(w))
        out.write("\n".join(t for _, t in after) + "\n")
        out.write("# %d words read, %d non-zero; regidx put back to %s\n" % (total, nz, old))
    print("sysram-read.py: %d words read, %d non-zero, written to %s; regidx put back" % (total, nz, a.out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
