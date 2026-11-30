#!/usr/bin/env python3
"""Unit test of sysram-read.py against a stand-in debugfs folder (regidx and regval as plain files): the gate, the
range check, regidx put back, the output's shape. The real read (mt7921's L1 remap) needs the card."""
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "sysram-read.py")


def run(d, *args, gate=True):
    env = dict(os.environ)
    env.pop("MAIN_SESSION_RUNS_THIS", None)
    if gate:
        env["MAIN_SESSION_RUNS_THIS"] = "1"
    return subprocess.run([sys.executable, "-I", TOOL, "--iface", "lo", "--debugfs", d] + list(args),
                          capture_output=True, text=True, env=env)


def main():
    fails = 0

    def check(name, cond):
        nonlocal fails
        print(("PASS " if cond else "FAIL ") + name)
        fails += not cond

    with tempfile.TemporaryDirectory() as d:
        open(os.path.join(d, "regidx"), "w").write("0x820d0000\n")
        open(os.path.join(d, "regval"), "w").write("0x0a0b0c0d\n")
        out = os.path.join(d, "out.txt")
        r = run(d, "--out", out, gate=False)
        check("refuses without MAIN_SESSION_RUNS_THIS=1", r.returncode != 0 and "refusing" in r.stderr)
        r = run(d, "--out", out, "--range", "0x820d0000:0x10")
        check("refuses a range outside CONN_INFRA SYSRAM", r.returncode != 0 and "refused" in r.stderr)
        r = run(d, "--out", out, "--range", "0x7c05004e:0x10")
        check("refuses an unaligned range", r.returncode != 0 and "refused" in r.stderr)
        r = run(d, "--out", out, "--range", "0x7c05004c:0x20")
        lines = open(out).read().splitlines() if os.path.exists(out) else []
        check("reads 8 words in two lines of 16 bytes", r.returncode == 0 and len(lines) == 3 and
              lines[0].startswith("0x7c05004c  0d 0c 0b 0a"))
        check("counts the words", lines[-1:] == ["# 8 words read, 8 non-zero; regidx put back to 0x820d0000"])
        check("regidx is put back", open(os.path.join(d, "regidx")).read().strip() == "0x820d0000")
        r = run(d, "--out", out)
        check("the default range is the Windows file's SYSRAM span (0x778 bytes, 478 words)",
              r.returncode == 0 and "478 words read" in r.stdout)
    print("%d failed" % fails)
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
