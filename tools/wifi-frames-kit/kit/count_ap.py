#!/usr/bin/env python3
"""Count an access point's side of joins from wpa_supplicant's AP-mode debug lines (NetworkManager's hotspot runs
hostapd's code inside wpa_supplicant; its lines need wpa_supplicant's debug level, which ap-test.sh sets for the run).

Per peer (numbered "peer 1", "peer 2" in order of appearance; addresses are never printed):
  auth requests      "authentication: STA=... auth_transaction=1"           (src/ap/ieee802_11.c, handle_auth)
  auth replies       "authentication reply: STA=..."                        (send_auth_reply)
  replies acked      "Frame TX status event A1=... stype=11 ... ack=1"       (nl80211 TX status of the reply)
  replies not acked  the same with ack=0, or "did not acknowledge authentication response"
  assoc requests     "association request: STA=..."                         (handle_assoc)
  connected          "AP-STA-CONNECTED ..."
and, for each peer that asked to authenticate or associate, the frames the access point heard from it with their
level, from the driver's debug line "nl80211: RX frame da=... sa=... ... ssi_signal=N ... stype=S"
(src/drivers/driver_nl80211_event.c, mlme_event_mgmt): probe requests (stype 4, sent without an acknowledgement),
authentication (11) and association requests (0, 2). The probe requests of devices that never asked to join are
only counted, never named; --card ADDR names one device "the card" whether or not it asked to join (the mirror test:
its probe requests and authentication frames as the access point heard them). --iface IF leaves out the lines
another interface of this machine prefixed with its name (an "IF: " prefix is taken as an interface only when
/sys/class/net has that name: hostapd's own lines begin with words such as "authentication: ").
Input: journal JSON (journalctl -o json) or plain lines. Output: one line per peer, one "heard" line per joining
peer and a total line.
"""
import collections
import json
import re
import statistics
import sys

MAC = r"((?:[0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2})"
RULES = [
    ("auth_req", re.compile(r"authentication: STA=%s auth_alg=\d+ auth_transaction=1\b" % MAC)),
    ("auth_reply", re.compile(r"authentication reply: STA=%s" % MAC)),
    ("tx_status_auth", re.compile(r"Frame TX status event A1=%s stype=11 .*ack=(\d)" % MAC)),
    ("assoc_req", re.compile(r"(?:association|reassociation) request: STA=%s" % MAC)),
    ("connected", re.compile(r"AP-STA-CONNECTED %s" % MAC)),
    ("disconnected", re.compile(r"AP-STA-DISCONNECTED %s" % MAC)),
    ("inactivity", re.compile(r"STA %s - deauthenticated due to inactivity" % MAC)),
]
RXFRAME = re.compile(r"nl80211: RX frame da=%s sa=%s .*?ssi_signal=(-?\d+) .*?stype=(\d+)" % (MAC, MAC))
STYPE = {4: "probe-req", 11: "auth", 0: "assoc-req", 2: "reassoc-req"}


def messages(stream):
    for line in stream:
        line = line.rstrip("\n")
        if line.startswith("{"):
            msg = json.loads(line).get("MESSAGE", "")
            if isinstance(msg, list):
                msg = bytes(msg).decode("utf-8", "replace")
            yield msg
        elif line:
            yield line


def main():
    args = sys.argv[1:]
    iface, card = None, None
    while args[:1] in (["--iface"], ["--card"]):
        if args[0] == "--iface":
            iface = args[1]
        else:
            card = args[1].lower()
        args = args[2:]
    import os
    netifs = set(os.listdir("/sys/class/net")) if os.path.isdir("/sys/class/net") else set()
    srcs = [open(p, encoding="utf-8", errors="replace") for p in args] or [sys.stdin]
    names = {}
    per = collections.OrderedDict()
    heard = collections.defaultdict(lambda: collections.defaultdict(list))
    for src in srcs:
        for msg in messages(src):
            pre = re.match(r"([\w.-]+): ", msg)
            if iface and pre and pre.group(1) in netifs and pre.group(1) != iface:
                continue
            m = RXFRAME.search(msg)
            if m:
                st = int(m.group(4))
                if st in STYPE:
                    heard[m.group(2).lower()][STYPE[st]].append(int(m.group(3)))
                continue
            for kind, rx in RULES:
                m = rx.search(msg)
                if not m:
                    continue
                addr = m.group(1).lower()
                peer = names.setdefault(addr, "peer %d" % (len(names) + 1))
                c = per.setdefault(peer, collections.Counter())
                if kind == "tx_status_auth":
                    c["auth_reply_acked" if m.group(2) == "1" else "auth_reply_not_acked"] += 1
                else:
                    c[kind] += 1
                break
    total = collections.Counter()
    others = 0
    for addr, kinds in heard.items():
        if addr not in names and addr != card:
            others += len(kinds.get("probe-req", []))
    if card:
        h = heard.get(card, {})
        print("the card heard (nl80211 RX frame): %s" % (", ".join(
            "%s %d (median %d dBm, lowest %d, highest %d)" % (k, len(h[k]), statistics.median(h[k]), min(h[k]), max(h[k]))
            for k in ("probe-req", "auth", "assoc-req", "reassoc-req") if h.get(k)) or "nothing from the card's address"))
        c = per.get(names.get(card), collections.Counter())
        print("the card asked: auth requests %d, replies %d (acked %d, not acked %d), assoc requests %d, connected %d" % (
            c["auth_req"], c["auth_reply"], c["auth_reply_acked"], c["auth_reply_not_acked"], c["assoc_req"],
            c["connected"]))
    for peer, c in per.items():
        total.update(c)
        print("%s: auth requests %d, replies %d (acked %d, not acked %d), assoc requests %d, connected %d, "
              "disconnected %d, removed for inactivity %d" % (
                  peer, c["auth_req"], c["auth_reply"], c["auth_reply_acked"], c["auth_reply_not_acked"],
                  c["assoc_req"], c["connected"], c["disconnected"], c["inactivity"]))
        addr = next(a for a, n in names.items() if n == peer)
        h = heard.get(addr, {})
        print("%s heard (nl80211 RX frame): %s" % (peer, ", ".join(
            "%s %d (median %d dBm, lowest %d, highest %d)" % (k, len(h[k]), statistics.median(h[k]), min(h[k]), max(h[k]))
            for k in ("probe-req", "auth", "assoc-req", "reassoc-req") if h.get(k)) or "no RX frame line (needs the debug level)"))
    print("all peers: auth requests %d, replies %d (acked %d, not acked %d), assoc requests %d, connected %d" % (
        total["auth_req"], total["auth_reply"], total["auth_reply_acked"], total["auth_reply_not_acked"],
        total["assoc_req"], total["connected"]))
    if others:
        print("probe requests from devices that never asked to join: %d (not named)" % others)
    return 0


if __name__ == "__main__":
    sys.exit(main())
