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
Input: journal JSON (journalctl -o json) or plain lines. Output: one line per peer and a total line.
"""
import collections
import json
import re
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
    srcs = [open(p, encoding="utf-8", errors="replace") for p in sys.argv[1:]] or [sys.stdin]
    names = {}
    per = collections.OrderedDict()
    for src in srcs:
        for msg in messages(src):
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
    for peer, c in per.items():
        total.update(c)
        print("%s: auth requests %d, replies %d (acked %d, not acked %d), assoc requests %d, connected %d, "
              "disconnected %d, removed for inactivity %d" % (
                  peer, c["auth_req"], c["auth_reply"], c["auth_reply_acked"], c["auth_reply_not_acked"],
                  c["assoc_req"], c["connected"], c["disconnected"], c["inactivity"]))
    print("all peers: auth requests %d, replies %d (acked %d, not acked %d), assoc requests %d, connected %d" % (
        total["auth_req"], total["auth_reply"], total["auth_reply_acked"], total["auth_reply_not_acked"],
        total["assoc_req"], total["connected"]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
