#!/usr/bin/env python3
"""mib-map.py and mib-map-read.py in this process (row 1019, continuation 14): a stand-in chip whose MIB block holds a
constant word, a counting word, a read-clear word that follows the frames received, and a driver-read word; a clean
and a shared run; the reader's classes, rates, correlation and ranking; an address outside the windows refused; a
wrong control word keeps no sample; regidx put back."""
import importlib.util
import io
import os
import sys
import tempfile
from contextlib import redirect_stdout

HERE = os.path.dirname(os.path.abspath(__file__))


def load(name, file):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, "..", file))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


mm = load("mm", "mib-map.py")
rd = load("rd", "mib-map-read.py")
fails = 0


def check(name, ok):
    global fails
    print("%s %s" % ("PASS" if ok else "FAIL", name))
    fails += 0 if ok else 1


CONST, UP, RC, DRV = 0x820ed010, 0x820ed020, 0x820ed048, 0x820ed054


class Chip:
    def __init__(self, frames, chip=0x7922):
        self.frames, self.chip, self.old, self.i, self.up, self.closed = frames, chip, "0x0", 0, 1000, False

    def control(self):
        return (self.chip & 0xffff) == 0x7922, self.chip

    def word(self, a):
        if a == CONST:
            return 0xff3f4100
        if a == UP:
            self.up += 500
            return self.up
        if a == RC:
            return self.frames[min(self.i, len(self.frames) - 1)] * 100 + 4000
        if a == DRV:
            return 7
        return 0

    def close(self):
        self.closed = True


def run(frames, out, chip=0x7922):
    state = {"t": 0.0, "rx": 0}
    c = Chip(frames, chip)

    def clock():
        return state["t"]

    def sleep(s):
        state["t"] += s
        c.i += 1

    class R:
        def __init__(self, n):
            self.stdout = "     rx_mpdu_cnt: %d\n" % n

    def runner(cmd, **kw):
        n = frames[min(c.i, len(frames) - 1)]
        state["rx"] += n
        return R(state["rx"])

    os.environ["MAIN_SESSION_RUNS_THIS"] = "1"
    with redirect_stdout(io.StringIO()):
        rc = mm.main(["--iface", "wlan9", "--seconds", "5", "--every", "0.5", "--out", out],
                     regs_factory=lambda: c, runner=runner, clock=clock, sleep=sleep)
    return rc, c


with tempfile.TemporaryDirectory() as d:
    clean, shared = os.path.join(d, "map-ch149.tsv"), os.path.join(d, "map-ch44.tsv")
    rc1, c1 = run([1, 0, 2, 0, 1, 0, 1, 2, 0, 1, 0, 1], clean)
    rc2, c2 = run([10, 25, 14, 30, 8, 22, 17, 28, 12, 20, 15, 26], shared)
    check("both runs exit 0 and put regidx back", rc1 == 0 and rc2 == 0 and c1.closed and c2.closed)
    text = open(shared).read()
    check("header names the words the driver reads", "0x820ed054" in text.split("the driver itself reads")[1].split("\n")[0])
    check("every MIB word and the RMAC airtime words are columns",
          text.count("\t0x820ed") == 512 and "\t0x820e5380" in text and "\t0x820e53c8" in text)
    out = io.StringIO()
    with redirect_stdout(out):
        rd.main([clean, shared])
    o = out.getvalue()
    print(o)
    res, frames, n, drv = rd.analyse(shared)
    check("constant word found constant", res[CONST]["kind"] == "constant" and res[CONST]["value"] == 0xff3f4100)
    check("counting word found counting, 1000 a second", res[UP]["kind"] == "counting" and abs(res[UP]["rate"] - 1000) < 1)
    check("read-clear word found read-clear and following the frames", res[RC]["kind"] == "read-clear" and
          res[RC]["corr"] is not None and res[RC]["corr"] > 0.9)
    check("the driver-read word marked", (DRV in drv))
    lines = [l for l in o.splitlines() if l.startswith("0x")]
    check("the word that follows the frames ranks first", lines and lines[0].startswith("0x%08x" % RC))
    check("its rate rises from the clean run to the shared one", " x" in lines[0])
    check("the four named words summarized", all(("# 0x%08x" % w) in o for w in (0x820ed02c, 0x820ed048, 0x820ed054,
                                                                                0x820ed058)))
    # red: a wrong control word keeps no sample
    bad = os.path.join(d, "map-bad.tsv")
    rc3, c3 = run([1, 2, 3], bad, chip=0)
    check("red: wrong control word, exit 3, no sample, regidx put back", rc3 == 3 and c3.closed and
          len([l for l in open(bad) if l[:1].isdigit()]) == 0)
    # red: an address outside the fixed-map windows is refused before the first read
    saved = mm.RMAC
    mm.RMAC = saved + [0x820e6000]
    try:
        with redirect_stdout(io.StringIO()):
            mm.main(["--iface", "wlan9", "--seconds", "1", "--out", os.path.join(d, "x.tsv")],
                    regs_factory=lambda: Chip([1]), runner=lambda *a, **k: None)
        refused = False
    except SystemExit as e:
        refused = "outside the fixed-map windows" in str(e)
    mm.RMAC = saved
    check("red: an address outside the windows refused", refused)
print("%d failed" % fails)
sys.exit(1 if fails else 0)
