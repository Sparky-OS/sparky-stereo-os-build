#!/usr/bin/env python3
"""ack-table.py on a made trace: one acknowledged HE frame on AC1 and one CCK frame on ALTX0 with an ACK timeout;
the counts per rate and queue, the RTS counters, and --queue keeping one side."""
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "ack-table.py")
fails = 0


def check(name, ok):
    global fails
    print("%s %s" % ("PASS" if ok else "FAIL", name))
    fails += 0 if ok else 1


def line(t, ev, rest):
    return "%16s-%-5d [001] d.... %12.6f: %s: %s\n" % ("mt76-tx phy8", 99, t, ev, rest)


def frame(t, pid, q, fix, rate, acked):
    w0 = (q << 25) | 62
    w2 = ((1 << 31) if fix else 0) | (0x28 if not fix else 0xb)
    w6 = rate << 16
    t0 = (1 << 15) | (0 if acked else (1 << 16)) | rate
    return [line(t, "mt1019_txd", "(x) w0=0x%x w1=0x80000001 w2=0x%x w3=0x0 w5=0x%x w6=0x%x w7=0x0" % (
        w0, w2, (1 << 10) | pid, w6)),
            line(t + 0.001, "mt1019_txs", "(x) t0=0x%x t1=0x24 t2=0x4000000 t3=0x%x t4=0x1" % (t0, pid << 24))]


with tempfile.TemporaryDirectory() as d:
    tr = os.path.join(d, "trace.txt")
    he = (8 << 6) | 4            # HE-SU MCS4
    with open(tr, "w") as fh:
        fh.writelines(frame(10.0, 3, 0x01, False, he, True) + frame(11.0, 4, 0x10, True, 0, False))
    out = subprocess.run([sys.executable, "-I", TOOL, tr], capture_output=True, text=True).stdout
    check("HE frame acknowledged 1 of 1", any("HE-SU MCS4" in l and "acknowledged     1 of     1" in l for l in out.splitlines()))
    check("CCK frame acknowledged 0 of 1", any("CCK 1 Mb/s" in l and "acknowledged     0 of     1" in l for l in out.splitlines()))
    check("queues named", "ALTX0" in out and "AC1" in out)
    check("RTS counters", "descriptors asking for RTS 0" in out and "RTS timeouts 0" in out)
    ac = subprocess.run([sys.executable, "-I", TOOL, "--queue", "ac", tr], capture_output=True, text=True).stdout
    check("--queue ac keeps the AC frame only", "ALTX0" not in ac and "AC1" in ac)
print("%d failed" % fails)
sys.exit(1 if fails else 0)
