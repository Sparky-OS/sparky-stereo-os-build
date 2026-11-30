#!/usr/bin/env python3
"""Replace every hardware address in the given files by a stable name, the same name in every file of one run.

The card's own addresses (--own, repeatable) become "card"; every other address becomes "addr-1", "addr-2" ... in
the order it is first seen across the inputs. A dynamic probe's byte array of six ({0x2,0x0,0x0,0x0,0x1,0x1}) is an
address too and gets the same name as its colon form. The mapping lives in memory only: it is never printed or written, so
an output names which frames went to the same peer without saying who the peer is.

A record message the probe mt1019_mcusend captured (continuation 11) is rewritten into its decoded fields (rec=1 a
station record, rec=2 a BSS record, then wcid, phy_type, legacy ... as read-trace.py's mcu_record() names them, and
the peer or BSSID it holds as an address that the pass above renames): no byte of the message reaches the output.

Usage: maskmap.py [--own ADDR ...] IN1 OUT1 [IN2 OUT2 ...]
"""
import argparse
import importlib.util
import os
import re
import sys

_spec = importlib.util.spec_from_file_location("read_trace", os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                                                          "read-trace.py"))
rt = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(rt)
MCU_LINE = re.compile(r"^(?P<head>.*?\bmt1019_mcusend: .*?)\bcmd=(?P<cmd>-?\d+)\s.*$")


def rewrite_mcu(line):
    """a record message's line (probe mt1019_mcusend) with its bytes replaced by the decoded fields and the address
    inside it in its colon form (renamed by the pass that follows); a message that does not decode keeps no byte"""
    m = MCU_LINE.match(line)
    if not m:
        return line
    fields = {k: int(v, 0) for k, v in rt.FIELD.findall(line)}
    e = {"rest": line, "f": fields}
    r = rt.mcu_record(e)
    out = "%scmd=%s len=%s" % (m.group("head"), m.group("cmd"), fields.get("len", "?"))
    if not r:
        return out + " rec=0"
    out += " rec=%d" % (1 if r["kind"] == "sta" else 2)
    for k in rt.MCU_FIELDS:
        if k in r:
            out += " %s=%d" % (k, r[k])
    if "_addr" in r:
        b = rt.mcu_bytes(e)
        if r["_addr"] + 6 <= len(b):
            out += " %s=%s" % ("peer" if r["kind"] == "sta" else "bssid",
                               ":".join("%02x" % x for x in b[r["_addr"]:r["_addr"] + 6]))
    return out

# no hex digit right before or after; a colon before is allowed (mac80211 prints "sta:02:00:..."), and a dash form
# (02-00-00-...) is renamed too
MAC = re.compile(r"(?<![0-9A-Fa-f])([0-9A-Fa-f]{2}(?:([:-])[0-9A-Fa-f]{2})(?:\2[0-9A-Fa-f]{2}){4})(?![0-9A-Fa-f])")
# a dynamic probe's x8[6] array: {0x2,0x0,0x0,0x0,0x1,0x1}
ARR = re.compile(r"\{(0x[0-9A-Fa-f]{1,2}(?:,0x[0-9A-Fa-f]{1,2}){5})\}")
ZERO = "00:00:00:00:00:00"
BCAST = "ff:ff:ff:ff:ff:ff"


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--own", action="append", default=[])
    ap.add_argument("pairs", nargs="+")
    args = ap.parse_args()
    if len(args.pairs) % 2:
        sys.exit("maskmap.py: inputs and outputs come in pairs")
    names = {}
    for a in args.own:
        a = a.strip().lower().replace("-", ":")
        if MAC.fullmatch(a):
            names[a] = "card"
    names.setdefault(ZERO, "zero")
    names.setdefault(BCAST, "broadcast")
    counter = [0]

    def name(m):
        a = m.group(1).lower().replace("-", ":")
        if a not in names:
            counter[0] += 1
            names[a] = "addr-%d" % counter[0]
        return names[a]

    for i in range(0, len(args.pairs), 2):
        src, dst = args.pairs[i], args.pairs[i + 1]
        with open(src, encoding="utf-8", errors="replace") as fh:
            text = fh.read()
        if "mt1019_mcusend" in text:
            text = "\n".join(rewrite_mcu(l) for l in text.split("\n"))
        with open(dst, "w", encoding="utf-8") as fh:
            text = ARR.sub(lambda m: name(MAC.match(":".join("%02x" % int(b, 16) for b in m.group(1).split(",")))),
                           text)
            fh.write(MAC.sub(name, text))


if __name__ == "__main__":
    main()
