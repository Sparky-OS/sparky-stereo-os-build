#!/usr/bin/env python3
"""efuse-reference-from-page.py on a made page (row 1019, continuation 11): the hex table read row by row, the
sample's address and a second one of the same maker blanked, the output readable by efuse-read.py."""
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "efuse-reference-from-page.py")
READ = os.path.join(HERE, "..", "efuse-read.py")
fails = 0


def check(name, ok):
    global fails
    print("%s %s" % ("PASS" if ok else "FAIL", name))
    fails += 0 if ok else 1


rows = []
for off in range(0, 0xa00, 16):
    b = [(off + i) & 0x7f for i in range(16)]
    if off == 0:
        b[0:2] = [0x61, 0x79]
        b[4:10] = [0xe8, 0xcb, 0xf5, 0x00, 0x03, 0x5c]
    if off == 0x130:
        b[9:15] = [0xe8, 0xcb, 0xf5, 0x00, 0x03, 0x5d]
    rows.append("%x&nbsp;&nbsp;%s" % (off, "  ".join("%02x" % x for x in b)))
page = "<html><body><p>wifitest -H 1</p><pre>0   1   2   3   4   5   6   7   8   9   A   B   C   D   E   F<br>%s" \
       "</pre></body></html>" % "<br>".join(rows)
with tempfile.TemporaryDirectory() as d:
    p, ref = os.path.join(d, "page.html"), os.path.join(d, "ref.txt")
    open(p, "w").write(page)
    out = subprocess.run([sys.executable, "-I", TOOL, p], capture_output=True, text=True, check=True).stdout
    open(ref, "w").write(out)
    read = subprocess.run([sys.executable, "-I", READ, ref], capture_output=True, text=True, check=True).stdout
check("160 rows found", "160 rows of 16 bytes" in out)
check("the sample's address blanked", "\n000 -: 61 79 02 03 -- -- -- -- -- -- " in out)
check("the second address blanked and named", "six bytes at 0x139" in out and "\n130 -: " in out and
      out.split("\n130 -: ")[1].split("\n")[0].count("--") == 6)
check("no address bytes left", "e8 cb" not in out and "cb f5" not in out)
check("efuse-read.py reads it: chip id 0x7961", "0x7961" in read)
print("%d failed" % fails)
sys.exit(1 if fails else 0)
