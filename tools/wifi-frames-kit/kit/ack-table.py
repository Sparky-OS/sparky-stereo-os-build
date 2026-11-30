#!/usr/bin/env python3
"""Which of the card's frames come back acknowledged, by rate, kind, queue, power, shared-antenna bit and the time
since the card's previous transmission and previous reception, from one or more mt1019 traces (row 1019,
continuation 8).

  ack-table.py [--queue all|altx|ac] [--frames all|fixed|rate-control] [--kind KIND] TRACE...

Continuation 11 added the fields the chip itself reports or could use per frame: the TX_DONE reason and flag, and
the time since the last beacon heard on the radio's channel (any access point: the receive probe keeps no address).

Counts every frame whose transmit status record (MT_TXS*, mt76_connac2_mac.h:141-174) came back: acknowledged, or an
ACK, RTS or queue timeout; prints, per key, "acknowledged N of M (P%)". On the station (2026-11-30), after
association on the AC queues: HE-SU data under rate control 87 of 99, CCK 1 Mb/s 21 of 319, OFDM 6 Mb/s 0 of 323.
Also prints how many descriptors asked for RTS protection (w2 bit 9) and how many statuses report an RTS timeout, and
per rate the transmission at which acknowledged frames got through (TX_DONE): on the station 20 of 23 CCK 1 Mb/s
acknowledgements came at the first transmission, against 26 of 59 for HE frames.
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


def is_beacon(fc):
    # frame control as the probe reads it (u16, little endian): type 0, subtype 8 in the first byte
    return fc is not None and (fc & 0xfc) == 0x80


def beacon_gap(t, rxs, beacons):
    """Milliseconds since the last beacon heard on the radio's channel at time t: the channel is the one of the last
    frame received before t (the radio hears only the channel it is on). The probe records no address, so the beacon
    may be any access point's on that channel."""
    j = bisect.bisect_left(rxs, (t,)) - 1
    if j < 0:
        return "no frame received before"
    freq = rxs[j][1]
    times = beacons.get(freq, [])
    k = bisect.bisect_left(times, t) - 1
    if k < 0:
        return "no beacon heard on its channel"
    return bucket((t - times[k]) * 1000)


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--queue", choices=("all", "altx", "ac"), default="all")
    ap.add_argument("--frames", choices=("all", "fixed", "rate-control"), default="all",
                    help="keep only frames given the fixed-rate fields (w2 bit 31), or only the others")
    ap.add_argument("--kind", help="keep only frames of this kind (auth, probe-resp, data, ...)")
    ap.add_argument("traces", nargs="+")
    a = ap.parse_args()
    tab = collections.defaultdict(collections.Counter)
    tot = collections.Counter()
    first = collections.defaultdict(collections.Counter)   # rate -> TX_DONE transmissions of acknowledged frames
    for path in a.traces:
        evs = rt.load_trace(path)
        txt = [e["t"] for e in evs if e["ev"] == "mt1019_txd"]
        rxt = [e["t"] for e in evs if e["ev"] == "mt1019_rx"]
        rxs = [(e["t"], e["f"].get("freq")) for e in evs if e["ev"] == "mt1019_rx"]
        beacons = collections.defaultdict(list)
        for e in evs:
            if e["ev"] == "mt1019_rx" and is_beacon(e["f"].get("fc")):
                beacons[e["f"].get("freq")].append(e["t"])
        for e in evs:
            if e["ev"] == "mt1019_txd" and "w2" in e["f"]:
                tot["descriptors"] += 1
                tot["descriptors asking for RTS"] += rt.bits(e["f"]["w2"], 9, 9)
            elif e["ev"] == "mt1019_txs" and e["f"].get("t0"):
                tot["status records"] += 1
                tot["RTS timeouts"] += rt.bits(e["f"]["t0"], 17, 17)
        for t, d, s, dn in rt.frames_between(evs, 0, 1e18):
            if (a.frames == "fixed" and not d.get("fixrate")) or (a.frames == "rate-control" and d.get("fixrate")):
                continue
            if a.kind and d.get("kind") != a.kind:
                continue
            if dn and dn.get("status") == 0:
                rate = d.get("rate", "")
                first["HE (rate control)" if rate == "rate control" else rate][dn.get("txcnt")] += 1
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
                "since the last beacon on the radio's channel": beacon_gap(t, rxs, beacons),
                "TX_DONE reason": dn.get("reason") if dn else "no TX_DONE",
                "TX_DONE flag": dn.get("flag") if dn else "no TX_DONE",
            }
            for k, v in keys.items():
                tab[k][(str(v), acked)] += 1
    print("# %s" % ", ".join("%s %d" % kv for kv in tot.items()))
    for k, c in tab.items():
        print("== by %s" % k)
        for v in sorted({v for v, _ in c}):
            y, n = c[(v, True)], c[(v, False)]
            print("   %-24s acknowledged %5d of %5d (%3.0f%%)" % (v, y, y + n, 100.0 * y / (y + n)))
    if first:
        # an independent chance per transmission puts most acknowledgements after the first transmission when the
        # chance is small; a frame that either gets through at once or not at all puts them at the first
        print("== transmissions an acknowledged frame used (the firmware's TX_DONE count)")
        for rate, c in sorted(first.items()):
            n = sum(c.values())
            print("   %-24s at the first %d of %d; %s" % (rate, c.get(1, 0), n, ", ".join(
                "%s x%d" % kv for kv in sorted(c.items()))))
    return 0


if __name__ == "__main__":
    sys.exit(main())
