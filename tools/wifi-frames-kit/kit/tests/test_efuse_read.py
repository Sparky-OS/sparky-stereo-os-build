#!/usr/bin/env python3
"""efuse-read.py on made maps in set c18's text form (row 1019, continuation 11): the named fields decoded, every
address field left unprinted (also one the kernel did not blank), runs found by shape, and a comparison with a raw
.bin reference."""
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "efuse-read.py")
fails = 0


def check(name, ok):
    global fails
    print("%s %s" % ("PASS" if ok else "FAIL", name))
    fails += 0 if ok else 1


m = [0] * 0xa00
m[0:2] = [0x22, 0x79]                       # chip id 0x7922
m[4:10] = [0x02, 0x11, 0x22, 0x33, 0x44, 0x55]
m[0x0a:0x10] = [0x02, 0x66, 0x77, 0x88, 0x99, 0xaa]     # an address the kernel did not blank (another prefix)
m[0x034] = 0x22                             # TX mask 2, RX mask 2
m[0x037] = 0x40                             # TSSI 5 GHz on, 2.4 GHz off
m[0x197] = 0x05                             # TSSI path 0 2.4 and 5 GHz
m[0x252] = 0xc3                             # +1.5 dB
m[0x253] = 0x84                             # -2.0 dB
m[0x55b] = 0x01
for i in range(0x300, 0x30c):
    m[i] = 0x22                             # a target power run, 17 dBm
blank = set(range(4, 10))
lines = ["# mt1019 efuse, 0x000-0x9ff, MCU_EXT_QUERY(EFUSE_ACCESS), read only", "# offset valid: bytes"]
for off in range(0, 0xa00, 16):
    lines.append("%03x 1:%s" % (off, "".join(" --" if off + i in blank else " %02x" % m[off + i] for i in range(16))))
ref = list(m)
ref[0:2] = [0x61, 0x79]                     # the reference: chip id 0x7961, one more difference at 0x197
ref[0x197] = 0x03
with tempfile.TemporaryDirectory() as d:
    dump, refbin = os.path.join(d, "efuse.txt"), os.path.join(d, "ref.bin")
    open(dump, "w").write("\n".join(lines) + "\n")
    open(refbin, "wb").write(bytes(ref))
    out = subprocess.run([sys.executable, "-I", TOOL, dump, "--compare", refbin], capture_output=True, text=True,
                         check=True).stdout
print(out)
check("160 blocks read", "this map: 160 of 160 blocks read" in out)
check("chip id 0x7922, the reference 0x7961", "0x7922 | reference: 0x7961" in out)
check("path masks decoded", "TX mask 2, RX mask 2" in out)
check("TSSI bits decoded as leads", "TSSI 2.4 GHz off (external amplifier), TSSI 5 GHz on" in out and
      "TSSI path 0 2.4 GHz 1, path 0 5 GHz 1, path 1 5 GHz 0" in out)
check("rate deltas in the siblings' form", "0xc3 (+1.5 dB), 0x84 (-2.0 dB)" in out)
check("the target power run found by shape", "0x300-0x30b" in out)
check("no address printed, blanked or not", "66 77" not in out and "0x66" not in out and "11 22" not in out and
      out.count("an address field: not printed") >= 3)
check("blocks that differ, address fields left out", "differ from the reference (address fields left out): 2 of 160: "
      "0x000, 0x190" in out)
check("the lead caution printed", "a value is a lead, not a reading" in out)
print("%d failed" % fails)
sys.exit(1 if fails else 0)
