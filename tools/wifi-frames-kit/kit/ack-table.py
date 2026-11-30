#!/usr/bin/env python3
"""Which of the card's frames come back acknowledged, by rate, kind, queue, power, shared-antenna bit and the time
since the card's previous transmission and previous reception, from one or more mt1019 traces (row 1019,
continuation 8).

  ack-table.py [--queue all|altx|ac] TRACE...

Counts every frame whose transmit status record (MT_TXS*, mt76_connac2_mac.h:141-174) came back: acknowledged, or an
ACK, RTS or queue timeout; prints, per key, "acknowledged N of M (P%)". On the station (2026-11-30), after
association on the AC queues: HE-SU data under rate control 87 of 99, CCK 1 Mb/s 21 of 319, OFDM 6 Mb/s 0 of 323.
Also prints how many descriptors asked for RTS protection (w2 bit 9) and how many statuses report an RTS timeout.
Reads only the trace files; prints no address.
"""
import argparse
import bisect
import collections
import importlib.util
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("read_trace", os.path.join(HERE, "read-trace.py"))
rt = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(rt)


def bucket(ms):
    for lim, name in ((1, "<1 ms"), (5, "1-5 ms"), (20, "5-20 ms"), (100, "20-100 ms")):
        if ms < lim:
            return name
    return ">100 ms"


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--queue", choices=("all", "altx", "ac"), default="all")
    ap.add_argument("traces", nargs="+")
    a = ap.parse_args()
    tab = collections.defaultdict(collections.Counter)
    tot = collections.Counter()
    for path in a.traces:
        evs = rt.load_trace(path)
        txt = [e["t"] for e in evs if e["ev"] == "mt1019_txd"]
        rxt = [e["t"] for e in evs if e["ev"] == "mt1019_rx"]
        for e in evs:
            if e["ev"] == "mt1019_txd" and "w2" in e["f"]:
                tot["descriptors"] += 1
                tot["descriptors asking for RTS"] += rt.bits(e["f"]["w2"], 9, 9)
            elif e["ev"] == "mt1019_txs" and e["f"].get("t0"):
                tot["status records"] += 1
                tot["RTS timeouts"] += rt.bits(e["f"]["t0"], 17, 17)
        for t, d, s, dn in rt.frames_between(evs, 0, 1e18):
            if not s:
                continue
            altx = d.get("q") == 0x10
            if (a.queue == "altx" and not altx) or (a.queue == "ac" and altx):
                continue
            acked = s["result"] == "acked"
            i = bisect.bisect_left(txt, t)
            j = bisect.bisect_left(rxt, t)
            keys = {
                "rate": s["rate"].split(" NSS")[0],
                "kind": d.get("kind"),
                "queue": "ALTX0" if altx else "AC%s" % d.get("q"),
                "power (half dB)": s.get("power"),
                "shared-antenna bit": s.get("shared_ant"),
                "since the previous descriptor": bucket((t - txt[i - 1]) * 1000) if i > 0 else "none before",
                "since the previous received frame": bucket((t - rxt[j - 1]) * 1000) if j > 0 else "none before",
            }
            for k, v in keys.items():
                tab[k][(str(v), acked)] += 1
    print("# %s" % ", ".join("%s %d" % kv for kv in tot.items()))
    for k, c in tab.items():
        print("== by %s" % k)
        for v in sorted({v for v, _ in c}):
            y, n = c[(v, True)], c[(v, False)]
            print("   %-24s acknowledged %5d of %5d (%3.0f%%)" % (v, y, y + n, 100.0 * y / (y + n)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
