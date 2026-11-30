#!/usr/bin/env python3
"""channel-view.py in this process (row 1019, continuation 12): stand-ins for nl80211's survey, mt76's debugfs register
path and ethtool. Green: per-second increments, other networks' airtime as rx - bss_rx, the read-clear MIB words in
ms, the control word first and last, regidx put back, the summary's busy-against-airtime line. Red: a wrong control
word leaves the MIB words unread and exits 3."""
import importlib.util
import os
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("cv", os.path.join(HERE, "..", "channel-view.py"))
cv = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cv)
fails = 0


def check(name, ok):
    global fails
    print("%s %s" % ("PASS" if ok else "FAIL", name))
    fails += 0 if ok else 1


class FakeRegs:
    log = []

    def __init__(self, d, chip=0x7922):
        self.chip, self.old, self.n = chip, "0x0", {}

    def word(self, addr):
        FakeRegs.log.append(addr)
        if addr == cv.CHIPID:
            return 0x00007922 if self.chip == 0x7922 else 0x0
        self.n[addr] = self.n.get(addr, 0) + 1
        return {0x820ed048: 600000, 0x820ed04c: 20000, 0x820ed050: 450000, 0x820ed010: 10, 0x820ed020: 0x1234,
                0x820ed004: 0x300, 0x820e53c4: 0x40000000, 0x820e5380: 0, 0x820e40f4: 0x00cf323f,
                0x820fd004: 0, 0x820f53c4: 0, 0x820f5380: 0, 0x820f40f4: 0}[addr]

    def control(self):
        v = self.word(cv.CHIPID)
        return (v & 0xffff) in (0x7922, 0x7961), v

    def close(self):
        FakeRegs.log.append("closed")


def run(chip, extra=()):
    state = {"n": 0}

    def rows(sock, fam, iface):
        n = state["n"]
        state["n"] += 1
        # each second: 1000 ms active, 700 busy, rx 500 of which own BSS 100, tx 50
        return [{"freq": 5220, "in_use": True, "time": 1000 * n, "busy": 700 * n, "rx": 500 * n, "bss_rx": 100 * n,
                 "tx": 50 * n}, {"freq": 5180, "time": 5}]

    cv.probe.family = lambda s: 1
    cv.probe.link_freq = lambda s, f, i: 5220
    cv.probe.survey_rows = rows
    cv.Regs = lambda d: FakeRegs(d, chip)
    cv.time.sleep = lambda x: None
    clock = {"t": 0.0}

    def mono():
        clock["t"] += 0.5
        return clock["t"]
    cv.time.monotonic = mono
    counts = {"n": 0}

    class R:
        def __init__(self, out):
            self.returncode, self.stdout = 0, out

    def runner(cmd, **kw):
        counts["n"] += 1
        n = counts["n"]
        return R("NIC statistics:\n     tx_mpdu_attempts: %d\n     tx_mpdu_success: %d\n     other: 9\n" % (30 * n, 2 * n))

    os.environ["MAIN_SESSION_RUNS_THIS"] = "1"
    with tempfile.TemporaryDirectory() as d:
        out = os.path.join(d, "view.txt")
        rc = cv.main(["--iface", "wlan9", "--seconds", "3", "--out", out, "--debugfs", d] + list(extra), sock_factory=lambda: None,
                     runner=runner)
        return rc, open(out).read()


rc, text = run(0x7922)
print(text)
lines = [l for l in text.splitlines() if l.startswith("mono ")]
check("exit 0", rc == 0)
check("samples taken, one line each", len(lines) >= 2)
check("per-second increments: busy 700, rx 500, other networks 400, own BSS rx 100, tx 50",
      all("busy 700, rx 500, other networks 400, own BSS rx 100, tx 50" in l for l in lines))
check("the MIB words in ms (read-clear: each read is the span since the last)",
      all("cca_primary 600.0, cca_secondary 20.0, ed_primary 450.0" in l for l in lines))
check("ethtool increments", all("tx_mpdu_attempts +30, tx_mpdu_success +2" in l for l in lines))
check("control first and last, proved", text.count("(proved)") == 2)
check("regidx put back", "regidx put back" in text and FakeRegs.log[-1] == "closed")
check("the summary compares busy with other networks' airtime",
      "seconds with at least 50 ms of other networks' airtime" in text and
      "busy time is below the other networks' airtime received in them: 0 of" in text)
check("the MIB words named in the output", "0x820ed048 MT_MIB_SDR16 busy" in text)
check("the layout anchors printed raw each second", all("beacon_count_raw 0xa, idle_count_raw 0x1234" in l for l in lines))
check("no enables read without --enables", "# enables" not in text)
rc, text = run(0x7922, ["--enables"])
check("--enables: eight registers at the start and eight at the end", text.count("# enables at start") == 8 and
      text.count("# enables at end") == 8)
check("--enables: decoded bits", "MIB SCR1, band 0" in text and "TXDUR_EN 1, RXDUR_EN 1" in text and
      "RMAC MIB_TIME0, band 0" in text and "RXTIME_EN 1" in text and "RMAC MIB_AIRTIME0, band 0" in text and
      "RXTIME_EN 0" in text)
check("--enables: the CTCR0 witness with its REFTIME", "TMAC CTCR0, band 0 (witness)" in text and
      "INS_DDLMT_EN 1, INS_DDLMT_VHT_SMPDU_EN 1 (REFTIME 63)" in text)
check("--enables: read between the two control words", text.index("# control first") < text.index("# enables at start")
      and text.index("# enables at end") < text.index("# control last"))
FakeRegs.log = []
rc, text = run(0)
check("red: wrong control word, exit 3", rc == 3)
check("red: path not proved, no MIB word read", "path not proved" in text and
      not any(a in FakeRegs.log for a in (0x820ed048, 0x820ed04c, 0x820ed050)) and "cca_primary" not in text.split(
          "# MIB words read")[0])
check("red: the survey and ethtool still read", "busy 700" in text and "tx_mpdu_attempts +30" in text)
print("%d failed" % fails)
sys.exit(1 if fails else 0)
