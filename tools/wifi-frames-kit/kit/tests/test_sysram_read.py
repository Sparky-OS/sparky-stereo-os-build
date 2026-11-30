#!/usr/bin/env python3
"""Unit test of sysram-read.py against a stand-in debugfs folder: the tool's main() runs in this process with a
stand-in open() for regidx and regval that answers per address (as mt7921_reg_get answers the address in regidx). The gate, the range check, the two control
words read first and last (a zero or wrong control refuses the run as "path not proved" and reads no range), regidx
put back, the output's shape. The real read (mt7921's L1 remap) needs the card."""
import builtins
import contextlib
import importlib.util
import io
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "sysram-read.py")


class Regs:
    """stands in for debugfs: regidx keeps the address written to it, regval answers the value of that address (as
    mt7921_reg_get answers the address in regidx); every other path goes to the real open"""

    def __init__(self, d, values, default=0x0a0b0c0d):
        self.d, self.values, self.default = d, values, default
        self.addr = 0x820d0000
        self.asked = []

    def open(self, path, mode="r", *a, **k):
        name = os.path.basename(str(path))
        if os.path.dirname(str(path)) == self.d and name == "regidx":
            regs = self

            class W(io.StringIO):
                def close(self):
                    v = self.getvalue().strip()
                    if "w" in mode and v:
                        regs.addr = int(v, 0)
                        with builtins.open(path, "w") as fh:
                            fh.write(v + "\n")
                    super().close()
            return W() if "w" in mode else builtins.open(path, mode, *a, **k)
        if os.path.dirname(str(path)) == self.d and name == "regval":
            self.asked.append(self.addr)
            return io.StringIO("0x%08x\n" % self.values.get(self.addr, self.default))
        return builtins.open(path, mode, *a, **k)


def call(d, regs, *args, gate=True):
    """runs the tool's main() in this process with regs standing in for debugfs; returns (exit, stdout, stderr)"""
    spec = importlib.util.spec_from_file_location("sysram_read", TOOL)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    mod.open = regs.open
    old_env = os.environ.pop("MAIN_SESSION_RUNS_THIS", None)
    if gate:
        os.environ["MAIN_SESSION_RUNS_THIS"] = "1"
    old_argv = sys.argv
    sys.argv = ["sysram-read.py", "--iface", "lo", "--debugfs", d] + list(args)
    o, e = io.StringIO(), io.StringIO()
    try:
        with contextlib.redirect_stdout(o), contextlib.redirect_stderr(e):
            try:
                rc = mod.main()
            except SystemExit as x:
                rc = x.code if isinstance(x.code, int) else 1
                if not isinstance(x.code, int):
                    print(x.code, file=sys.stderr)
    finally:
        sys.argv = old_argv
        os.environ.pop("MAIN_SESSION_RUNS_THIS", None)
        if old_env is not None:
            os.environ["MAIN_SESSION_RUNS_THIS"] = old_env
    return rc, o.getvalue(), e.getvalue()


def run(d, *args, gate=True):
    env = dict(os.environ)
    env.pop("MAIN_SESSION_RUNS_THIS", None)
    if gate:
        env["MAIN_SESSION_RUNS_THIS"] = "1"
    return subprocess.run([sys.executable, "-I", TOOL, "--iface", "lo", "--debugfs", d] + list(args),
                          capture_output=True, text=True, env=env, timeout=120)


GOOD = {0x70010200: 0x00007922, 0x18000140: 0x00000011}


def main():
    fails = 0

    def check(name, cond):
        nonlocal fails
        print(("PASS " if cond else "FAIL ") + name)
        fails += not cond

    def folder(values, default=0x0a0b0c0d):
        d = tempfile.mkdtemp()
        open(os.path.join(d, "regidx"), "w").write("0x820d0000\n")
        open(os.path.join(d, "regval"), "w").write("")
        return d, Regs(d, values, default)

    d, regs = folder(GOOD)
    out = os.path.join(d, "out.txt")
    r = run(d, "--out", out, gate=False)
    check("refuses without MAIN_SESSION_RUNS_THIS=1 (run as a program)", r.returncode != 0 and "refusing" in r.stderr)
    rc, so, se = call(d, regs, "--out", out, "--range", "0x820d0000:0x10")
    check("refuses a range outside the two pages", rc != 0 and "refused" in se)
    rc, so, se = call(d, regs, "--out", out, "--range", "0x7c05004e:0x10")
    check("refuses an unaligned range", rc != 0 and "refused" in se)
    regs.asked.clear()
    rc, so, se = call(d, regs, "--out", out, "--range", "0x7c05004c:0x20")
    lines = open(out).read().splitlines() if os.path.exists(out) else []
    body = [l for l in lines if not l.startswith("#")]
    check("controls proved, 8 words in two lines of 16 bytes", rc == 0 and len(body) == 2 and
          body[0].startswith("0x7c05004c  0d 0c 0b 0a"))
    check("the controls are read first and last", regs.asked[:2] == [0x70010200, 0x18000140] and
          regs.asked[-2:] == [0x70010200, 0x18000140] and len(regs.asked) == 12)
    check("the control lines are in the file", sum(1 for l in lines if l.startswith("# control") and "proved" in l) == 4)
    check("counts the words", lines[-1:] == ["# 8 words read, 8 non-zero; regidx put back to 0x820d0000"])
    check("regidx is put back", open(os.path.join(d, "regidx")).read().strip() == "0x820d0000")
    rc, so, se = call(d, regs, "--out", out, "--range", "0x1805004c:0x10")
    check("the connac2 bus page 0x18050000 is accepted", rc == 0 and "4 words read" in so)
    rc, so, se = call(d, regs, "--out", out)
    check("the default reads both spans of the Windows file (2 x 478 words)", rc == 0 and "956 words read" in so)

    for name, bad, default in (("MT_HW_CHIPID reading zero", {0x70010200: 0, 0x18000140: 0x11}, 0x0a0b0c0d),
                               ("the CONN_INFRA control reading zero", {0x70010200: 0x7922, 0x18000140: 0}, 0x0a0b0c0d),
                               ("every word zero (the first form's three runs)", {}, 0)):
        d, regs = folder(bad, default)
        out = os.path.join(d, "out.txt")
        rc, so, se = call(d, regs, "--out", out, "--range", "0x7c05004c:0x20")
        text = open(out).read() if os.path.exists(out) else ""
        check("%s: refused as path not proved, exit 3" % name, rc == 3 and "path not proved" in se)
        check("%s: no range read" % name, all(a in (0x70010200, 0x18000140) for a in regs.asked))
        check("%s: the file says why" % name, "NOT PROVED" in text and "path not proved" in text)
        check("%s: regidx put back" % name, open(os.path.join(d, "regidx")).read().strip() == "0x820d0000")
    print("%d failed" % fails)
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
