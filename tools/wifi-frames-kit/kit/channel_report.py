#!/usr/bin/env python3
"""One block per channel for ap-channel-test.sh (row 1019, continuation 4): the files of one channel's run, read and
laid out in the order a person reads them. Every input is already masked (no address).

  channel_report.py ap DIR CHANNEL FREQ       DIR/ap/{summary,peer}.txt, DIR/per-join.txt, DIR/snap/changes.txt
  channel_report.py mirror DIR CHANNEL FREQ   DIR/card-peer.txt, DIR/trace/attempts.txt, DIR/mirror.txt,
                                              DIR/snap/changes.txt
  channel_report.py windows PEER_TXT          the peer's join windows ("N START END" per line) from its output
  channel_report.py skew PEER_TXT             seconds the peer's clock runs ahead of this machine's (its "peer
                                              clock" line, stamped here at arrival; 0 when absent)
"""
import os
import re
import sys


def lines(path):
    try:
        return open(path, encoding="utf-8", errors="replace").read().splitlines()
    except OSError:
        return []


def body(line):
    """a line without the HH:MM:SS stamp say() puts in front"""
    return re.sub(r"^\d\d:\d\d:\d\d ", "", line)


def windows(peer_txt):
    out = []
    for l in lines(peer_txt):
        m = re.search(r"join (\d+): (\w+) after (\d+) ms.*\(window (\d+) (\d+)\)", l)
        if m:
            out.append("%s %s %s %s" % (m.group(1), m.group(4), m.group(5), m.group(2)))
    return out


def skew(peer_txt):
    for l in lines(peer_txt):
        m = re.search(r"peer clock: (\d+) station (\d+)", l)
        if m:
            return (int(m.group(1)) - int(m.group(2))) / 1e6
    return 0.0


def first(ls, pattern):
    return next((body(l) for l in ls if re.search(pattern, l)), None)


def ap(d, ch, freq):
    summ = lines(os.path.join(d, "ap", "summary.txt"))
    out = ["## channel %s (%s MHz): the card as access point, the peer joining" % (ch, freq)]
    ref = first(summ, r"^refused:")
    if ref:
        out.append(ref)
        return out
    peer = lines(os.path.join(d, "ap", "peer.txt"))
    lock = first(peer, r"could not get the bench lock|could not open the bench lock")
    if lock:
        out.append("the peer did not run: " + lock)
    med = first(peer, r"beacons: .*(median|none of)")
    out.append("beacons at the peer: " + (re.sub(r"^beacons: ", "", med) if med else "not read"))
    out.append(first(peer, r"peer joins:") or "peer joins: no line from the peer")
    steps = {}
    for l in peer:
        m = re.match(r"join (\d+), the peer's own lines: (.*)", body(l))
        if m:
            steps[m.group(1)] = m.group(2)
    station = {}
    for l in lines(os.path.join(d, "per-join.txt")):
        m = re.match(r"join (\S+): (.*)", l)
        if m:
            station[m.group(1)] = m.group(2)
    for n in sorted(set(steps) | set(station), key=lambda x: int(x) if x.isdigit() else 0):
        out.append("join %s: peer %s || station %s" % (n, steps.get(n, "(no line)"), station.get(n, "(no line)")))
    for pat in (r"^peer steps:", r"band card-ap:", r"peer baseline: "):
        x = first(peer, pat)
        if x:
            out.append(x)
    for l in summ:
        if re.match(r"(all peers:|peer \d+ heard|probe requests from)", l):
            out.append("access point's side: " + l)
    out += ["card " + l for l in lines(os.path.join(d, "snap", "changes.txt"))]
    base = first(summ, r"^access point baseline:")
    out.append("station's card " + (base.replace("access point ", "", 1) if base else
                                    "baseline: no line (see ap/summary.txt)"))
    return out


def mirror(d, ch, freq):
    out = ["## channel %s (%s MHz): the mirror, the A10 as access point, the card joining" % (ch, freq)]
    mir = lines(os.path.join(d, "mirror.txt"))
    ref = first(mir, r"^refused:|could not get the bench lock|could not open the bench lock")
    if ref:
        out.append("the A10 did not serve: " + ref)
        return out
    card = lines(os.path.join(d, "card-peer.txt"))
    med = first(card, r"beacons: .*(median|none of)")
    out.append("the A10's beacons at the card: " + (re.sub(r"^beacons: ", "", med) if med else "not read"))
    out.append((first(card, r"peer joins:") or "no join line").replace("peer joins", "card joins"))
    for l in card:
        m = re.match(r"join (\d+), the peer's own lines: (.*)", body(l))
        if m:
            out.append("join %s: card %s" % (m.group(1), m.group(2)))
    for l in lines(os.path.join(d, "trace", "attempts.txt")):
        if l.startswith(("attempt ", "band ", "records of attempt ")):
            out.append("card trace " + l)
    for l in mir:
        if re.match(r"(the card heard|the card asked|peer \d+|all peers:|probe requests from)", l):
            out.append("the A10 heard: " + l)
    for pat in (r"band card-ap:", r"peer baseline: "):
        x = first(card, pat)
        if x:
            out.append("card " + x)
    base = first(mir, r"^(\d\d:\d\d:\d\d )?baseline: ")
    out.append("the A10's " + (base or "baseline: no line (see mirror.txt)"))
    out += ["card " + l for l in lines(os.path.join(d, "snap", "changes.txt"))]
    return out


def main(argv):
    if len(argv) == 5 and argv[1] in ("ap", "mirror"):
        print("\n".join((ap if argv[1] == "ap" else mirror)(argv[2], argv[3], argv[4])))
        return 0
    if len(argv) == 3 and argv[1] == "windows":
        print("\n".join(windows(argv[2])))
        return 0
    if len(argv) == 3 and argv[1] == "skew":
        print("%.6f" % skew(argv[2]))
        return 0
    sys.exit(__doc__)


if __name__ == "__main__":
    sys.exit(main(sys.argv))
