#!/usr/bin/env python3
"""Turn a saved copy of a page that shows an MT79xx EEPROM dump as a hex table (the output of MediaTek's test tool,
`wifitest -H 1`: a column header 0 .. F, then one row per 16 bytes, the row's offset first) into the text form of
the c18 set's debugfs file, so efuse-read.py can compare the card's map with it (row 1019, continuation 11).

  efuse-reference-from-page.py PAGE.html > REFERENCE.txt

The page is untrusted input: run with python3 -I, from a folder of its own. Every run of six bytes that begins with
the first three bytes at 0x004 (the sample's own address, and a second one such as Bluetooth's) is blanked, so the
output carries no address. A row missing from the page is left out; the tool says how many rows it found.
"""
import html
import re
import sys


def rows_from_text(text):
    out = {}
    for line in text.splitlines():
        m = re.fullmatch(r"\s*([0-9a-fA-F]{1,4})((?:\s+[0-9a-fA-F]{2}){16})\s*", line)
        if m:
            off = int(m.group(1), 16)
            if off % 16 == 0 and off not in out:
                out[off] = [int(b, 16) for b in m.group(2).split()]
    return out


def blank_addresses(m):
    blank = set(range(4, 10))
    prefix = m[0][4:7] if 0 in m else [None] * 3
    if None in prefix or prefix in ([0, 0, 0], [0xff, 0xff, 0xff]):
        return blank, []
    flat = {}
    for off, row in m.items():
        for i, b in enumerate(row):
            flat[off + i] = b
    others = []
    for p in sorted(flat):
        if -2 < p < 10:
            continue
        if [flat.get(p), flat.get(p + 1), flat.get(p + 2)] == prefix:
            blank.update(range(p, p + 6))
            others.append(p)
    return blank, others


def main(argv):
    if len(argv) != 2:
        sys.exit(__doc__)
    t = open(argv[1], encoding="utf-8", errors="replace").read()
    t = html.unescape(re.sub(r"<[^>]+>", "\n", re.sub(r"<br\s*/?>", "\n", t)))
    m = rows_from_text(t)
    if 0 not in m:
        print("no hex table with a row at offset 0 was found", file=sys.stderr)
        return 1
    blank, others = blank_addresses(m)
    print("# reference: %s, %d rows of 16 bytes (%d expected for 0x000-0x9ff)" % (argv[1].rsplit("/", 1)[-1], len(m), 160))
    print("# blanked (--): the sample's address at 0x004-0x009%s" % (
        "; six bytes at " + ", ".join("0x%03x" % p for p in others) if others else ""))
    print("# offset valid: bytes (valid is not known for a page's table: '-')")
    for off in sorted(m):
        print("%03x -:%s" % (off, "".join(" --" if off + i in blank else " %02x" % b for i, b in enumerate(m[off]))))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
