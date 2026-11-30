#!/usr/bin/env python3
"""Read the card's MAC timing registers (SIFS, slot, the CCK and OFDM acknowledgement timeouts) through mt7921's own
debugfs register path, read only (row 1019, continuation 8).

usage: MAIN_SESSION_RUNS_THIS=1 timing-read.py --iface IF --out FILE [--watch SECONDS [--every S]] [--debugfs DIR]

Why: in v7.3.4 the driver writes these registers only in mt792x_mac_set_timeing() (mt792x_mac.c:35-75), called by
mt7921_set_channel() (mt7921/main.c:477-489, reached from mt7921_config() on IEEE80211_CONF_CHANGE_CHANNEL, which
mac80211 does not send to a driver with channel contexts, mt7921/main.c:1602-1604) and by the coverage-class setter
(mt792x_core.c:736-749). With SIFS 10 us on 2.4 GHz and 16 us on 5 GHz taken from phy->mt76->chandef, whatever band
that holds. So what the hardware uses on each band, and whether the firmware sets it at a channel switch, is read
here: once (connected on one band), or every --every seconds for --watch seconds while a join on the other band runs
(the stamps are CLOCK_MONOTONIC, the clock trace-joins.sh's record uses).

Registers (mt792x_regs.h, band 0; the fixed map puts them at BAR offsets 0x21000, 0x20c00 and 0x20800, so no remap
window moves): TMAC TCR0 0x820e4000, CDTR 0x820e4090 (CCK: PLCP timeout bits 15:0, CCA timeout 31:16), ODTR 0x820e4094
(OFDM, the same fields), TRCR0 0x820e409c, ICR0 0x820e40a4 (EIFS 8:0, RIFS 14:10, SIFS 22:16, slot 30:24), CTCR0
0x820e40f4, ARB SCR 0x820e3080 (TX disable bit 8, RX disable bit 9), AGG ACR0 0x820e2084 (CF-END rate 13:0). The
driver writes CDTR 231/48 us, ODTR 60/28 us (each plus 3 x the coverage class), ICR0 EIFS 360, RIFS 2, SIFS 10 or 16,
slot 9 or 20, and CF-END 0x49 (OFDM 24) or 0x03 (11b 11M, long slot on 2.4 GHz).
The path is proved as sysram-read.py proves it: MT_HW_CHIPID 0x70010200 first and last (low 16 bits 0x7922 or
0x7961); a wrong control refuses the run ("path not proved", exit 3). Only these nine addresses are read; regidx is
put back. Each read wakes the chip (the driver's own power-management wake), so --watch keeps it awake while it runs.
No module load, no restart, nothing written to the chip.
"""
import argparse
import os
import sys
import time

CHIPID = 0x70010200
REGS = [
    (0x820e4000, "TMAC TCR0"),
    (0x820e4090, "TMAC CDTR, the CCK acknowledgement timeout"),
    (0x820e4094, "TMAC ODTR, the OFDM acknowledgement timeout"),
    (0x820e409c, "TMAC TRCR0"),
    (0x820e40a4, "TMAC ICR0, the interframe spaces"),
    (0x820e40f4, "TMAC CTCR0"),
    (0x820e3080, "ARB SCR, transmit and receive disable"),
    (0x820e2084, "AGG ACR0, the CF-END rate"),
]


def decode(addr, v):
    if addr in (0x820e4090, 0x820e4094):
        plcp, cca = v & 0xffff, v >> 16
        want = "231 and 48" if addr == 0x820e4090 else "60 and 28"
        return "PLCP timeout %d us, CCA timeout %d us (the driver writes %s, plus 3 x the coverage class)" % (
            plcp, cca, want)
    if addr == 0x820e40a4:
        return "EIFS %d us, RIFS %d, SIFS %d us, slot %d us (the driver writes EIFS 360, RIFS 2, SIFS 10 on 2.4 GHz " \
               "or 16 on 5 GHz, slot 9 or 20)" % (v & 0x1ff, (v >> 10) & 0x1f, (v >> 16) & 0x7f, (v >> 24) & 0x7f)
    if addr == 0x820e3080:
        return "transmit %s, receive %s" % ("disabled" if v & (1 << 8) else "enabled",
                                            "disabled" if v & (1 << 9) else "enabled")
    if addr == 0x820e2084:
        r = v & 0x3fff
        return "CF-END rate 0x%x (%s)" % (r, {0x49: "OFDM 24, the driver's default", 0x03: "11b 11M, long slot"}.get(
            r, "not a value the driver writes"))
    return "raw"


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--iface", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--watch", type=float, default=0.0)
    ap.add_argument("--every", type=float, default=0.05)
    ap.add_argument("--debugfs", help="the mt76 debugfs folder (default: the interface's phy's)")
    a = ap.parse_args()
    if os.environ.get("MAIN_SESSION_RUNS_THIS") != "1":
        sys.exit("timing-read.py: refusing to start: set MAIN_SESSION_RUNS_THIS=1 (run by the main session on Daniel's word)")
    if a.watch < 0 or a.every < 0.01:
        sys.exit("timing-read.py: --watch wants seconds, --every at least 0.01")
    d = a.debugfs
    if not d:
        try:
            phy = open("/sys/class/net/%s/phy80211/name" % a.iface).read().strip()
        except OSError:
            sys.exit("timing-read.py: no interface %s" % a.iface)
        d = "/sys/kernel/debug/ieee80211/%s/mt76" % phy
    idx, val = os.path.join(d, "regidx"), os.path.join(d, "regval")
    if not (os.path.exists(idx) and os.path.exists(val)):
        sys.exit("timing-read.py: %s has no regidx/regval (not an mt76 radio, or debugfs not mounted)" % d)
    old = open(idx).read().strip()

    def word(addr):
        with open(idx, "w") as fh:
            fh.write("0x%x\n" % addr)
        with open(val) as fh:
            return int(fh.read().strip(), 0) & 0xffffffff

    def control(when):
        v = word(CHIPID)
        ok = (v & 0xffff) in (0x7922, 0x7961)
        return ok, "# control %s, MT_HW_CHIPID 0x%08x: 0x%08x (%s; wanted low 16 bits 0x7922 (or 0x7961))" % (
            when, CHIPID, v, "proved" if ok else "NOT PROVED")

    lines, seen = [], {}
    try:
        ok1, t1 = control("first")
        lines.append(t1)
        ok2 = True
        if ok1:
            last = {}
            end = time.monotonic() + a.watch
            first = True
            while True:
                now_m, now_r = time.clock_gettime(time.CLOCK_MONOTONIC), time.time()
                for addr, name in REGS:
                    v = word(addr)
                    if v not in seen.setdefault(addr, []):
                        seen[addr].append(v)
                    if first or last.get(addr) != v:
                        lines.append("%s mono %.6f real %.3f  0x%08x %-44s 0x%08x  %s" % (
                            "at start" if first else "changed", now_m, now_r, addr, name, v, decode(addr, v)))
                        last[addr] = v
                first = False
                if time.monotonic() >= end:
                    break
                time.sleep(a.every)
            ok2, t2 = control("last")
            lines.append(t2)
    finally:
        with open(idx, "w") as fh:
            fh.write(old + "\n")
    with open(a.out, "w") as out:
        out.write("\n".join(lines) + "\n")
        if ok1 and ok2:
            out.write("# values seen per register: %s\n" % "; ".join(
                "0x%08x %s" % (addr, ", ".join("0x%08x" % v for v in seen.get(addr, []))) for addr, _ in REGS))
        out.write("# regidx put back to %s\n" % old)
    if not (ok1 and ok2):
        print("timing-read.py: path not proved (MT_HW_CHIPID read wrong); written to %s" % a.out, file=sys.stderr)
        return 3
    print("timing-read.py: %d registers read%s, written to %s; regidx put back" % (
        len(REGS), (" for %.0f s" % a.watch) if a.watch else "", a.out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
