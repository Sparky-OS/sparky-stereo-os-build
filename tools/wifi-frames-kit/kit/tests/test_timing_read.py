#!/usr/bin/env python3
"""timing-read.py in this process with a stand-in open() for regidx and regval (as test_sysram_read.py): the gate,
the control first and last, the nine addresses and no other, the decoding against the driver's values, the watch
printing only changes with CLOCK_MONOTONIC stamps, a wrong control refusing the run."""
import builtins
import contextlib
import importlib.util
import io
import os
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "timing-read.py")


class Regs:
    def __init__(self, d, values):
        self.d, self.values, self.addr, self.asked = d, values, 0, []

    def open(self, path, mode="r", *a, **k):
        name = os.path.basename(str(path))
        if os.path.dirname(str(path)) == self.d and name == "regidx" and "w" in mode:
            regs = self

            class W(io.StringIO):
                def close(self):
                    v = self.getvalue().strip()
                    if v:
                        regs.addr = int(v, 0)
                        with builtins.open(path, "w") as fh:
                            fh.write(v + "\n")
                    super().close()
            return W()
        if os.path.dirname(str(path)) == self.d and name == "regval":
            self.asked.append(self.addr)
            v = self.values.get(self.addr, 0)
            if callable(v):
                v = v(len([x for x in self.asked if x == self.addr]))
            return io.StringIO("0x%08x\n" % v)
        return builtins.open(path, mode, *a, **k)


def call(d, regs, *args):
    spec = importlib.util.spec_from_file_location("timing_read", TOOL)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    mod.open = regs.open
    os.environ["MAIN_SESSION_RUNS_THIS"] = "1"
    old = sys.argv
    sys.argv = ["timing-read.py", "--iface", "lo", "--debugfs", d] + list(args)
    o, e = io.StringIO(), io.StringIO()
    try:
        with contextlib.redirect_stdout(o), contextlib.redirect_stderr(e):
            try:
                rc = mod.main()
            except SystemExit as x:
                rc = x.code if isinstance(x.code, int) else 1
    finally:
        sys.argv = old
        os.environ.pop("MAIN_SESSION_RUNS_THIS", None)
    return rc, o.getvalue(), e.getvalue()


def folder(values):
    d = tempfile.mkdtemp()
    open(os.path.join(d, "regidx"), "w").write("0x0\n")
    open(os.path.join(d, "regval"), "w").write("")
    return d, Regs(d, values)


fails = 0


def check(name, ok):
    global fails
    print("%s %s" % ("PASS" if ok else "FAIL", name))
    fails += 0 if ok else 1


ICR0_24 = 360 | (2 << 10) | (10 << 16) | (9 << 24)
ICR0_5 = 360 | (2 << 10) | (16 << 16) | (9 << 24)
GOOD = {0x70010200: 0x7922, 0x820e4090: (48 << 16) | 231, 0x820e4094: (28 << 16) | 60, 0x820e40a4: ICR0_24,
        0x820e3080: 0, 0x820e2084: 0x49}
d, regs = folder(GOOD)
out = os.path.join(d, "out.txt")
rc, so, se = call(d, regs, "--out", out)
text = open(out).read() if os.path.exists(out) else ""
check("once: exit 0", rc == 0)
check("the control first and last", regs.asked[0] == 0x70010200 and regs.asked[-1] == 0x70010200)
check("only the nine addresses read", set(regs.asked) <= {0x70010200} | {a for a, _ in [
    (0x820e4000, 0), (0x820e4090, 0), (0x820e4094, 0), (0x820e409c, 0), (0x820e40a4, 0), (0x820e40f4, 0),
    (0x820e3080, 0), (0x820e2084, 0)]} and len(set(regs.asked)) == 9)
check("CCK timeout decoded: PLCP 231, CCA 48", "PLCP timeout 231 us, CCA timeout 48 us" in text)
check("OFDM timeout decoded: PLCP 60, CCA 28", "PLCP timeout 60 us, CCA timeout 28 us" in text)
check("interframe spaces decoded: SIFS 10, slot 9", "EIFS 360 us, RIFS 2, SIFS 10 us, slot 9 us" in text)
check("arbiter: transmit and receive enabled", "transmit enabled, receive enabled" in text)
check("CF-END rate named", "CF-END rate 0x49 (OFDM 24" in text)
check("regidx put back", open(os.path.join(d, "regidx")).read().strip() == "0x0")
# the watch: ICR0 changes from SIFS 10 to 16 after its 3rd read
d, regs = folder({**GOOD, 0x820e40a4: lambda n: ICR0_24 if n < 3 else ICR0_5})
out = os.path.join(d, "out.txt")
rc, so, se = call(d, regs, "--out", out, "--watch", "0.3", "--every", "0.05")
text = open(out).read() if os.path.exists(out) else ""
ch = [l for l in text.splitlines() if l.startswith("changed ")]
check("watch: exit 0", rc == 0)
check("watch: the change printed once, with its monotonic stamp", len(ch) == 1 and "SIFS 16 us" in ch[0] and " mono " in ch[0])
check("watch: values seen per register list both", "0x%08x, 0x%08x" % (ICR0_24, ICR0_5) in text)
d, regs = folder({**GOOD, 0x70010200: 0})
out = os.path.join(d, "out.txt")
rc, so, se = call(d, regs, "--out", out)
check("a wrong control: path not proved, exit 3, no register read", rc == 3 and "path not proved" in se and
      set(regs.asked) == {0x70010200})
print("%d failed" % fails)
sys.exit(1 if fails else 0)
