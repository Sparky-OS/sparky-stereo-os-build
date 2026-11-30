#!/usr/bin/env python3
"""compare-frames.py on a made trace: two joins on 2412 MHz, one answered and one not, whose authentication frames
differ only in the LMAC queue; the tool must name that field, keep the rest under "same in both", list the driver's
commands of each join, and print no address."""
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "compare-frames.py")
fails = 0


def check(name, ok):
    global fails
    print("%s %s" % ("PASS" if ok else "FAIL", name))
    fails += 0 if ok else 1


def line(t, ev, rest, task="wpa_supplicant", pid=245):
    return "%16s-%-5d [001] d.... %12.6f: %s: %s\n" % (task, pid, t, ev, rest)


def txd(t, pid, q):
    w0 = (q << 25) | 62
    w1 = (1 << 31) | 1
    w2 = (1 << 31) | (1 << 13) | 0xb
    w3 = (1 << 28) | (15 << 11)
    w5 = (1 << 10) | pid
    w6 = 4
    w7 = 0xb << 16
    return line(t, "mt1019_txd", "(mt76_connac_write_hw_txp+0x4/0x200 [mt76_connac_lib]) w0=0x%x w1=0x%x w2=0x%x "
                "w3=0x%x w5=0x%x w6=0x%x w7=0x%x" % (w0, w1, w2, w3, w5, w6, w7), "mt76-tx phy8", 99)


def txs(t, pid, acked):
    t0 = (1 << 31) | (1 << 15) | (0 if acked else 1 << 16)
    return line(t, "mt1019_txs", "(mt7921_mac_add_txs+0x4/0xa0 [mt7921_common]) t0=0x%x t1=0x%x t2=0x%x t3=0x%x "
                "t4=0x1" % (t0, 37, 1 << 16, pid << 24), "napi/phy8-0", 98)


def join(t, addr, q, answered):
    out = [
        line(t, "rdev_auth", "phy8, netdev:wlp6s0(41), auth type: 0, bssid: %s" % addr),
        line(t + 0.0001, "drv_sta_state", "phy8 vif:wlp6s0(2) sta:%s state: 0->1" % addr),
        line(t + 0.0001, "mt1019_staupdate", "(mt7921_mcu_sta_update+0x4/0xd0 [mt7921_common]) enable=1 state=0"),
        line(t + 0.002, "console", "wlp6s0: authenticate with %s (local address=card)" % addr),
        line(t + 0.020, "mt1019_setroc", "(mt7921_mcu_set_roc+0x4/0x110 [mt7921_common]) freq=2412 duration=1000 "
             "type=0 token=4"),
        line(t + 0.025, "console", "wlp6s0: send auth to %s (try 1/3)" % addr),
        txd(t + 0.026, 3, q),
        txs(t + 0.030, 3, answered),
    ]
    if answered:
        out.append(line(t + 0.040, "console", "wlp6s0: authenticated"))
    else:
        out.append(line(t + 0.300, "console", "wlp6s0: authentication with %s timed out" % addr))
    return out


with tempfile.TemporaryDirectory() as d:
    tr = os.path.join(d, "trace.txt")
    with open(tr, "w") as fh:
        fh.writelines(join(100.0, "02:00:00:00:01:01", 0x10, True) + join(110.0, "02:00:00:00:01:02", 0x03, False))
    r = subprocess.run([sys.executable, "-I", TOOL, "--a", tr + ":auth:answered", "--b", tr + ":auth:timeout",
                        "--name-a", "answered", "--name-b", "unanswered", "--joins"], capture_output=True, text=True)
    out = r.stdout
    check("exits 0", r.returncode == 0)
    check("one frame in each group", "answered (" in out and ": 1 frame(s)" in out)
    check("the queue named as the difference", any(l.strip().startswith("Q_IDX") and "ALTX0" in l and "AC3" in l
                                                   for l in out.split("fields that differ")[-1].splitlines()))
    check("the status's ACK-timeout bit named as a difference",
          any(l.strip().startswith("TXS0.ACK_TIMEOUT") for l in out.split("fields that differ")[-1].splitlines()))
    check("the fixed rate kept under same in both", "FIX_RATE" in out.split("same in both:")[-1].split("\n")[0])
    check("the join's commands listed", "mt7921 setroc freq=2412 duration=1000 type=0 token=4" in out)
    check("first attempts compared command by command: identical", "identical" in out.split("command by command")[-1])
    check("no address printed", "02:00:00" not in out and "<address>" in out)
print("%d failed" % fails)
sys.exit(1 if fails else 0)
