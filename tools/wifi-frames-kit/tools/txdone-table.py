#!/usr/bin/env python3
"""Every firmware TX_DONE event (MCU event id 0x0f) of a trace-joins.sh trace, decoded.

The kit's mt1019_mcurx probe reads bytes 28 (eid), 30 (option), 40-41, 44-47, 49-50, 53-54 and 56-59 of each event
from the firmware. For a TX_DONE event (struct mt7921_mcu_tx_done_event after the 36-byte header, mt7921/mcu.h:9-34
in v7.3.4) those bytes are: 40 wlan_idx, 41 tx_cnt, 44 flag, 45 tid, 46 rsp_rate, 47 mcs, 49 tx_pwr, 50 reason,
53-54 delay bytes 1-2, 56-59 timestamp. The record the driver passes on (txs, bytes 64-91) follows as mt1019_txs.
Each line: time, the channel of the last grant, the descriptor the PID points to (frame kind, rate), the event's own
fields, and the record's decoded words (all zero when the firmware fills only its own fields).
"""
import re
import sys

LINE = re.compile(r"^\s*(?P<task>.+?)-(?P<pid>\d+)\s+\[\d+\]\s+\S+\s+(?P<ts>\d+\.\d+):\s+(?P<ev>\w+):\s?(?P<rest>.*)$")
F = re.compile(r"(\w+)=(0x[0-9a-fA-F]+|-?\d+)")
KIND = {0x0: "assoc-req", 0x2: "reassoc-req", 0x4: "probe-req", 0xb: "auth", 0xc: "deauth", 0xa: "disassoc",
        0xd: "action"}


def b(v, hi, lo):
    return (v >> lo) & ((1 << (hi - lo + 1)) - 1)


def rate(r):
    mode, idx = b(r, 9, 6), b(r, 5, 0)
    if mode == 0:
        return "CCK %s" % {0: "1", 1: "2", 2: "5.5", 3: "11"}.get(idx, "idx%d" % idx)
    if mode == 1:
        return "OFDM %s" % {11: "6", 15: "9", 10: "12", 14: "18", 9: "24", 13: "36", 8: "48", 12: "54"}.get(idx, "idx%d" % idx)
    return "mode%d idx%d nss%d" % (mode, idx, b(r, 12, 10) + 1)


def main(path):
    chan = "?"
    txd = {}
    pending = None
    rows = []
    for line in open(path, encoding="utf-8", errors="replace"):
        m = LINE.match(line.rstrip("\n"))
        if not m:
            continue
        ev, f, t = m.group("ev"), {k: int(v, 0) for k, v in F.findall(m.group("rest"))}, float(m.group("ts"))
        if ev == "mt1019_mcurx" and f.get("eid") == 0x27 and f.get("option", 0) & 4:
            chan = "ch%d" % f.get("chan", 0)
        elif ev == "mt1019_txd":
            w2, w5, w6 = f.get("w2", 0), f.get("w5", 0), f.get("w6", 0)
            kind = KIND.get(b(w2, 3, 0), "mgmt%x" % b(w2, 3, 0)) if b(w2, 5, 4) == 0 else ("data" if b(w2, 5, 4) == 2 else "ctrl")
            txd[b(w5, 7, 0)] = (kind, rate(b(w6, 29, 16)) if b(w2, 31, 31) else "rate control", chan, t)
        elif ev == "mt1019_mcurx" and f.get("eid") == 0x0f:
            tag = f.get("tag", 0)
            pending = dict(t=t, wlan=tag & 0xff, tx_cnt=tag >> 8, flag=f.get("bss"), tid=f.get("token"),
                           rsp_rate=f.get("status"), mcs=f.get("chan"), tx_pwr=f.get("band"), reason=f.get("bw"),
                           ts=f.get("maxint"))
        elif ev == "mt1019_txs" and pending is not None:
            t0, t1, t2, t3 = (f.get("t%d" % i, 0) for i in range(4))
            pid = b(t3, 31, 24)
            d = txd.get(pid) if t0 else None
            if t0:
                res = "queue-timeout" if b(t0, 18, 18) else "rts-timeout" if b(t0, 17, 17) else "ack-timeout" if b(t0, 16, 16) else "acked"
                rec = "%s %s pwr %d shared %d wcid %d delay %d pid %d ant 0x%x lastrate %d resp %d" % (
                    res, rate(b(t0, 13, 0)), b(t1, 7, 0), b(t2, 26, 26), b(t2, 25, 16), b(t2, 15, 0), pid,
                    b(t3, 23, 0), b(t2, 29, 27), b(t1, 19, 16))
            else:
                rec = "record words all zero"
            ev_own = "wlan %d tx_cnt %d flag %d tid %d rsp_rate %d mcs %d tx_pwr %d reason %d" % (
                pending["wlan"], pending["tx_cnt"], pending["flag"], pending["tid"], pending["rsp_rate"],
                pending["mcs"], pending["tx_pwr"], pending["reason"])
            rows.append("%.6f %-5s %-28s | event: %s | record: %s" % (
                pending["t"], (d[2] if d else chan), ("%s %s" % (d[0], d[1])) if d else "(no descriptor: pid 0)",
                ev_own, rec))
            pending = None
    print("\n".join(rows))


if __name__ == "__main__":
    main(sys.argv[1])
