#!/usr/bin/env python3
"""The card's band 0 MIB block and its RMAC airtime words, read raw as a map (row 1019, continuation 14).

usage: MAIN_SESSION_RUNS_THIS=1 mib-map.py --iface IF --seconds N --out FILE.tsv [--every S] [--debugfs DIR]

Why: under mt7921 the survey's busy and rx times read zero on the MT7922, the word mt792x_regs.h calls the tx time
is not a time, and the anchor mt7915's layout puts at 0x010 is a constant: the names cannot be trusted, so the block
is read whole and each word is judged by how it behaves (mib-map-read.py): constant, counting up, or read-clear;
its rate on a clean channel against a shared one; its relation to the frames received.

What is read, through mt76's debugfs register path (regidx, regval) as timing-read.py reads:
  0x820ed000-0x820ed7fc  band 0 WF_MIB, the whole window mt7921e's fixed map gives it (mt7921/pci.c:74)
  0x820e5380-0x820e53c8  band 0 WF_RMAC's airtime words (mt792x_regs.h:253-259), inside the RMAC window (:80)
plus ethtool's rx_mpdu_cnt (the driver's count of frames received) beside each sample. Any address outside these two
windows is refused before the first read. The path is proved by MT_HW_CHIPID 0x70010200 first and last (exit 3 when
it reads wrong); regidx is put back.

What the run takes from the driver: the driver itself reads these words and accumulates them as read-clear counters,
so a read here takes their counts since its last read from the driver's statistics for this run (acceptable for a
test run): 0x02c SDR9 busy, 0x054 SDR36 tx time, 0x058 SDR37 rx time (mt792x_mac.c:230-235, the survey);
0x518 MB_BSDR2, 0x520 MB_BSDR3, 0x558 SDR12, 0x55c SDR31, 0x564 SDR14, 0x568 SDR15, 0x688 MB_BSDR0, 0x690 MB_BSDR1,
0x698 SDR3, 0x770 SDR22, 0x774 SDR23, 0x780 SDR5, 0x7a8 SDR32, 0x7dc-0x7e8 TX_AGG_CNT, 0x7ec-0x7f8 TX_AGG_CNT2
(mt792x_mac_update_mib_stats, mt792x_mac.c:76-135); RMAC 0x3b8 AIRTIME14 (the survey's other-network time; the driver
also clears 0x380 and 0x3c4 through their bit 31). Every other word is read by nobody on the host; the firmware's own
use of any of them is not known. Nothing is written to the chip. The output holds hexadecimal words and times only.
"""
import argparse
import os
import subprocess
import sys
import time

CHIPID = 0x70010200
WINDOWS = [(0x820ed000, 0x800, "WF_MIB band 0"), (0x820e5000, 0x800, "WF_RMAC band 0")]
MIB = list(range(0x820ed000, 0x820ed800, 4))
RMAC = list(range(0x820e5380, 0x820e53cc, 4))
DRIVER_READS = {0x820ed02c, 0x820ed054, 0x820ed058, 0x820ed518, 0x820ed520, 0x820ed558, 0x820ed55c, 0x820ed564,
                0x820ed568, 0x820ed688, 0x820ed690, 0x820ed698, 0x820ed770, 0x820ed774, 0x820ed780, 0x820ed7a8,
                0x820e53b8} | set(range(0x820ed7dc, 0x820ed7fc, 4))


def allowed(addr):
    return any(base <= addr < base + size for base, size, _ in WINDOWS)


def rx_mpdu(iface, runner=subprocess.run):
    try:
        r = runner(["ethtool", "-S", iface], capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.TimeoutExpired):
        return None
    for line in (r.stdout or "").splitlines():
        k, sep, v = line.strip().partition(":")
        if sep and k.strip() == "rx_mpdu_cnt":
            try:
                return int(v.strip())
            except ValueError:
                return None
    return None


def main(argv=None, regs_factory=None, runner=subprocess.run, clock=time.monotonic, sleep=time.sleep):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--iface", required=True)
    ap.add_argument("--seconds", type=float, required=True)
    ap.add_argument("--every", type=float, default=0.5)
    ap.add_argument("--out", required=True)
    ap.add_argument("--debugfs")
    a = ap.parse_args(argv)
    if os.environ.get("MAIN_SESSION_RUNS_THIS") != "1":
        sys.exit("mib-map.py: refusing to start: set MAIN_SESSION_RUNS_THIS=1 (run by the main session on Daniel's word)")
    if a.seconds <= 0 or a.every < 0.25:
        sys.exit("mib-map.py: --seconds wants a positive number, --every at least 0.25")
    words = MIB + RMAC
    bad = [w for w in words + [CHIPID] if w != CHIPID and not allowed(w)]
    if bad:
        sys.exit("mib-map.py: refusing addresses outside the fixed-map windows: %s" % ", ".join("0x%08x" % w for w in bad))
    if regs_factory is None:
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import importlib.util
        spec = importlib.util.spec_from_file_location("cv", os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                                                          "channel-view.py"))
        cv = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(cv)
        d = a.debugfs
        if not d:
            try:
                d = "/sys/kernel/debug/ieee80211/%s/mt76" % open(
                    "/sys/class/net/%s/phy80211/name" % a.iface).read().strip()
            except OSError:
                sys.exit("mib-map.py: no interface %s" % a.iface)
        regs_factory = lambda: cv.Regs(d)
    try:
        regs = regs_factory()
    except OSError as e:
        sys.exit("mib-map.py: %s" % e)
    head = ["# mib-map.py on %s, every %.2f s for %.0f s; words raw (hex); rx_mpdu is ethtool's cumulative count" % (
        a.iface, a.every, a.seconds),
            "# words the driver itself reads and clears (their counts since its last read go to this file): %s" %
            " ".join("0x%08x" % w for w in sorted(DRIVER_READS))]
    rows, rc = [], 0
    try:
        ok, v = regs.control()
        head.append("# control first, MT_HW_CHIPID 0x%08x: 0x%08x (%s)" % (CHIPID, v, "proved" if ok else "NOT PROVED"))
        if not ok:
            rc = 3
        else:
            end = clock() + a.seconds
            while clock() < end:
                t = clock()
                rx = rx_mpdu(a.iface, runner)
                vals = [regs.word(w) for w in words]
                rows.append("%.3f\t%s\t%s" % (t, rx if rx is not None else "-", "\t".join("%x" % x for x in vals)))
                sleep(a.every)
            ok, v = regs.control()
            head.append("# control last, MT_HW_CHIPID 0x%08x: 0x%08x (%s)" % (CHIPID, v,
                                                                            "proved" if ok else "NOT PROVED"))
            if not ok:
                rc, rows = 3, []
                head.append("# path not proved at the end: no sample kept")
    finally:
        regs.close()
        head.append("# regidx put back to %s" % regs.old)
    with open(a.out, "w") as fh:
        fh.write("\n".join(head) + "\n")
        fh.write("mono\trx_mpdu\t%s\n" % "\t".join("0x%08x" % w for w in words))
        fh.write("\n".join(rows) + ("\n" if rows else ""))
    print("mib-map.py: %d samples of %d words written to %s%s" % (len(rows), len(words), a.out,
                                                                  "" if rc == 0 else " (path not proved)"))
    return rc


if __name__ == "__main__":
    sys.exit(main())
