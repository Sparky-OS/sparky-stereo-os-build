#!/usr/bin/env python3
"""Name the step each join of the peer stopped at, from the peer's own lines (row 1019, continuation 4).

usage: journalctl -o json --after-cursor=C | peer_steps.py --iface IF --windows FILE

FILE has one line per join: "N START_US END_US RESULT [LAST_STATE]" (realtime microseconds, RESULT connected or
failed, LAST_STATE the supplicant's last wpa_state when the join was run through a private wpa_supplicant).
Only lines of IF inside a join's window count: the kernel's (mac80211, net/mac80211/mlme.c of v7.3.4), the
supplicant's ("IF: ..." from wpa_supplicant) and NetworkManager's ("device (IF): ...").

The steps, in the order a join goes through them:
  1 did not see the network          no "authenticate with" in the window (the supplicant found no matching network)
  2 saw it, no answer to authentication   "send auth to" tries and no "authenticated" (or "denied authentication")
  3 authenticated, not associated    "authenticated" and no "associated" ("associate with" tries, a refusal code)
  4 associated, no key exchange      "associated" and no "Key negotiation completed" / "CTRL-EVENT-CONNECTED"
  5 key exchange done, no address    the supplicant connected and NetworkManager did not finish (DHCP, addresses)
A join with several attempts inside its window is named by the furthest step any attempt reached; the counts say
how many attempts there were. The retry gaps between authentication tries tell an unacknowledged try (under 90 ms)
from one acknowledged and not answered (90 to 400 ms, or 1.5 to 2.6 s with SAE) and one with no transmit status
(400 ms to 1.5 s): mac80211 chooses the next try's time from the transmit status (mlme.c:9013-9031, 9110-9122, as
count_joins.py reads them).
Prints no address: the kernel's lines are reduced to what they say, never quoted.
"""
import argparse
import json
import re
import sys

STEP_TEXT = {
    1: "did not see the network",
    2: "saw the network, got no answer to authentication",
    3: "authenticated, was not associated",
    4: "associated, got no key exchange",
    5: "key exchange done, got no address",
}


def load(stream, iface):
    out = []
    for raw in stream:
        try:
            j = json.loads(raw)
        except ValueError:
            continue
        msg = j.get("MESSAGE")
        if not isinstance(msg, str):
            continue
        t = int(j.get("__REALTIME_TIMESTAMP", 0))
        mono = int(j.get("_SOURCE_MONOTONIC_TIMESTAMP") or j.get("__MONOTONIC_TIMESTAMP") or 0)
        comm = j.get("_COMM") or j.get("SYSLOG_IDENTIFIER") or ""
        if j.get("_TRANSPORT") == "kernel" and msg.startswith(iface + ": "):
            out.append((t, mono, "kernel", msg[len(iface) + 2:]))
        elif comm.startswith("wpa_supplicant") and msg.startswith(iface + ": "):
            out.append((t, mono, "supplicant", msg[len(iface) + 2:]))
        elif comm.startswith("NetworkManager") and ("device (%s)" % iface) in msg:
            out.append((t, mono, "nm", msg))
    out.sort()
    return out


def gaps_kind(ms, freq=None):
    """as count_joins.py: an acknowledged SAE try waits IEEE80211_AUTH_TIMEOUT_SAE, 2 s (mlme.c:9110-9122).
    An acknowledged try waits IEEE80211_AUTH_TIMEOUT_SHORT (100 ms) after its status, so a gap under 90 ms is always
    "no-ack". A longer gap means "acknowledged" only when an unacknowledged try's status comes back fast: true on
    5 GHz (the card: 10-11 ms), not at 1 Mb/s on 2.4 GHz, where 15 transmissions with their backoff took 41 to 104 ms
    and once 477 ms to report, each with an ACK-timeout status (row 1019, 2026-11-30, mirror on channel 1). There, and
    when the band is not known, such a gap is "unclear"."""
    if ms < 90:
        return "no-ack"
    if 1500 <= ms < 2600:
        return "acked-no-answer"
    if freq is None or freq < 3000:
        return "unclear" if ms < 600 else "no-status"
    if ms < 400:
        return "acked-no-answer"
    return "no-status"


def read_join(lines, freq=None):
    k = {"attempts": 0, "auth_tries": 0, "authed": 0, "auth_denied": [], "auth_timeouts": 0, "assoc_tries": 0,
         "assoc_status": [], "associated": 0, "assoc_timeouts": 0, "key_done": 0, "key_failed": 0,
         "disconnect_reasons": [], "not_found": 0, "nm_states": [], "nm_failed": [], "gaps": {}}
    last_try = None
    for _t, mono, src, msg in lines:
        if src == "kernel":
            if msg.startswith("authenticate with"):
                k["attempts"] += 1
                last_try = None
            elif msg.startswith("send auth to"):
                k["auth_tries"] += 1
                m = re.search(r"\(try (\d+)/", msg)
                if m and m.group(1) != "1" and last_try is not None and mono:
                    g = gaps_kind((mono - last_try) / 1000.0, freq)
                    k["gaps"][g] = k["gaps"].get(g, 0) + 1
                last_try = mono
            elif msg == "authenticated":
                k["authed"] += 1
            elif "denied authentication" in msg:
                m = re.search(r"status (\d+)", msg)
                k["auth_denied"].append(int(m.group(1)) if m else -1)
            elif msg.startswith("authentication with") and msg.endswith("timed out"):
                k["auth_timeouts"] += 1
            elif msg.startswith("associate with"):
                k["assoc_tries"] += 1
            elif re.match(r"RX (Re)?[Aa]ssocResp", msg):
                m = re.search(r"status=(\d+)", msg)
                if m:
                    k["assoc_status"].append(int(m.group(1)))
            elif msg == "associated":
                k["associated"] += 1
            elif msg.startswith("association with") and msg.endswith("timed out"):
                k["assoc_timeouts"] += 1
        elif src == "supplicant":
            if "Key negotiation completed" in msg or msg.startswith("CTRL-EVENT-CONNECTED"):
                k["key_done"] += 1
            elif "4-Way Handshake failed" in msg or "reason=WRONG_KEY" in msg:
                k["key_failed"] += 1
            elif msg.startswith("CTRL-EVENT-DISCONNECTED"):
                m = re.search(r"reason=(\d+)", msg)
                if m:
                    k["disconnect_reasons"].append(int(m.group(1)))
            elif msg.startswith("CTRL-EVENT-NETWORK-NOT-FOUND"):
                k["not_found"] += 1
        else:
            m = re.search(r"state change: (\S+) -> (\S+)(?: \(reason '([^']*)')?", msg)
            if m:
                k["nm_states"].append(m.group(2))
                if m.group(2) == "failed" and m.group(3):
                    k["nm_failed"].append(m.group(3))
    return k


def step_of(k, result, last_state):
    if result == "connected":
        return 0
    if k["key_done"]:
        return 5
    if k["associated"]:
        return 4
    if k["authed"]:
        return 3
    if k["attempts"] or k["auth_tries"]:
        return 2
    if last_state in ("AUTHENTICATING",):
        return 2
    if last_state in ("ASSOCIATING",):
        return 3
    if last_state in ("ASSOCIATED", "4WAY_HANDSHAKE", "GROUP_HANDSHAKE"):
        return 4
    return 1


def evidence(k):
    parts = []
    if k["attempts"] or k["auth_tries"]:
        g = ", ".join("%s %d" % kv for kv in sorted(k["gaps"].items()))
        parts.append("attempts %d, auth tries %d, authenticated %d%s%s" % (
            k["attempts"], k["auth_tries"], k["authed"], (" (retry gaps: %s)" % g) if g else "",
            (", refused with status %s" % ",".join(map(str, k["auth_denied"]))) if k["auth_denied"] else ""))
    if k["assoc_tries"] or k["assoc_status"]:
        parts.append("assoc tries %d, answers %s, associated %d" % (
            k["assoc_tries"], ",".join("status %d" % s for s in k["assoc_status"]) or "none", k["associated"]))
    if k["key_done"] or k["key_failed"] or k["disconnect_reasons"]:
        parts.append("key exchange %s%s" % (
            "done" if k["key_done"] else ("failed %d" % k["key_failed"] if k["key_failed"] else "not finished"),
            (", disconnect reasons %s" % ",".join(map(str, k["disconnect_reasons"]))) if k["disconnect_reasons"]
            else ""))
    if k["not_found"]:
        parts.append("supplicant: network not found %d times" % k["not_found"])
    if k["nm_failed"]:
        parts.append("NetworkManager: failed (%s)" % ", ".join(sorted(set(k["nm_failed"]))))
    elif k["nm_states"]:
        parts.append("NetworkManager last state %s" % k["nm_states"][-1])
    return "; ".join(parts) or "no line of this interface in the window"


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--iface", required=True)
    ap.add_argument("--windows", required=True)
    ap.add_argument("--freq", type=int, default=None,
                    help="the access point's frequency in MHz: without it, or on 2.4 GHz, a retry gap of 90 to 600 ms "
                         "reads as unclear, not as acknowledged")
    a = ap.parse_args()
    lines = load(sys.stdin, a.iface)
    counts = {}
    for row in open(a.windows):
        f = row.split()
        if len(f) < 4:
            continue
        n, w0, w1, result = f[0], int(f[1]), int(f[2]), f[3]
        last_state = f[4] if len(f) > 4 else ""
        k = read_join([x for x in lines if w0 <= x[0] < w1], a.freq)
        step = step_of(k, result, last_state)
        counts[step] = counts.get(step, 0) + 1
        if step == 0:
            print("join %s, the peer's own lines: connected | %s" % (n, evidence(k)))
        else:
            print("join %s, the peer's own lines: stopped at step %d (%s) | %s" % (
                n, step, STEP_TEXT[step], evidence(k)))
    print("peer steps: connected %d, %s" % (counts.get(0, 0), ", ".join(
        "step %d %d" % (s, counts.get(s, 0)) for s in sorted(STEP_TEXT))))
    return 0


if __name__ == "__main__":
    sys.exit(main())
