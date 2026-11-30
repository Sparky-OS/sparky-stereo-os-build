#!/usr/bin/env python3
"""Unit test of peer_steps.py: one synthetic journal (journalctl -o json form) per step a join can stop at, with the
kernel's words of net/mac80211/mlme.c (v7.3.4), wpa_supplicant's and NetworkManager's; plus lines of another
interface and lines outside the window, which must not count."""
import json
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "peer_steps.py")
BASE = 1_700_000_000_000_000


def k(t_ms, msg, iface="wlan2"):
    return {"__REALTIME_TIMESTAMP": str(BASE + t_ms * 1000), "_SOURCE_MONOTONIC_TIMESTAMP": str(t_ms * 1000),
            "_TRANSPORT": "kernel", "MESSAGE": "%s: %s" % (iface, msg)}


def sup(t_ms, msg, iface="wlan2"):
    return {"__REALTIME_TIMESTAMP": str(BASE + t_ms * 1000), "_COMM": "wpa_supplicant", "_TRANSPORT": "syslog",
            "MESSAGE": "%s: %s" % (iface, msg)}


def nm(t_ms, msg, iface="wlan2"):
    return {"__REALTIME_TIMESTAMP": str(BASE + t_ms * 1000), "_COMM": "NetworkManager", "_TRANSPORT": "stdout",
            "MESSAGE": "<info>  [1.0] device (%s): %s" % (iface, msg)}


def auth_tries(t0, n, gap, answered):
    out = [k(t0, "authenticate with addr-1 (local address=addr-2)")]
    for i in range(n):
        out.append(k(t0 + 1 + i * gap, "send auth to addr-1 (try %d/3)" % (i + 1)))
    if answered:
        out.append(k(t0 + 1 + (n - 1) * gap + 2, "authenticated"))
    else:
        out.append(k(t0 + 1 + n * gap, "authentication with addr-1 timed out"))
    return out


JOINS = {
    # join: (window start ms, lines, result, expected text)
    1: (0, [sup(500, "CTRL-EVENT-NETWORK-NOT-FOUND"),
            nm(900, "state change: config -> failed (reason 'ssid-not-found', managed-type: 'full')")],
        "failed", "stopped at step 1 (did not see the network)"),
    2: (10_000, auth_tries(10_100, 3, 150, False) + [
        nm(19_000, "state change: config -> failed (reason 'supplicant-timeout', managed-type: 'full')")],
        "failed", "stopped at step 2 (saw the network, got no answer to authentication)"),
    3: (20_000, auth_tries(20_100, 1, 0, True) + [
        k(20_110, "associate with addr-1 (try 1/3)"), k(20_310, "associate with addr-1 (try 2/3)"),
        k(20_510, "associate with addr-1 (try 3/3)"), k(20_710, "association with addr-1 timed out")],
        "failed", "stopped at step 3 (authenticated, was not associated)"),
    4: (30_000, auth_tries(30_100, 1, 0, True) + [
        k(30_110, "associate with addr-1 (try 1/3)"),
        k(30_112, "RX AssocResp from addr-1 (capab=0x1011 status=0 aid=1)"), k(30_113, "associated"),
        sup(34_000, "WPA: 4-Way Handshake failed - pre-shared key may be incorrect"),
        sup(34_001, "CTRL-EVENT-DISCONNECTED bssid=addr-1 reason=15")],
        "failed", "stopped at step 4 (associated, got no key exchange)"),
    5: (40_000, auth_tries(40_100, 1, 0, True) + [
        k(40_113, "associated"), sup(40_200, "WPA: Key negotiation completed with addr-1 [PTK=CCMP GTK=CCMP]"),
        sup(40_201, "CTRL-EVENT-CONNECTED - Connection to addr-1 completed [id=0 id_str=]"),
        nm(48_000, "state change: ip-config -> failed (reason 'ip-config-unavailable', managed-type: 'full')")],
        "failed", "stopped at step 5 (key exchange done, got no address)"),
    7: (60_000, auth_tries(60_100, 3, 2_000, False), "failed",
        "stopped at step 2 (saw the network, got no answer to authentication)"),
    6: (50_000, auth_tries(50_100, 1, 0, True) + [
        k(50_113, "associated"), sup(50_200, "WPA: Key negotiation completed with addr-1 [PTK=CCMP GTK=CCMP]")],
        "connected", "connected"),
}


def main():
    fails = 0

    def check(name, cond):
        nonlocal fails
        print(("PASS " if cond else "FAIL ") + name)
        fails += not cond

    lines, windows = [], []
    for n, (t0, ls, result, _exp) in sorted(JOINS.items()):
        lines += ls
        windows.append("%d %d %d %s" % (n, BASE + t0 * 1000, BASE + (t0 + 9_500) * 1000, result))
    # another interface (the card's, in a guest) and a line between windows: neither may count
    lines.append(k(10_200, "authenticated", iface="wlan0"))
    lines.append(k(9_700, "associated"))
    with tempfile.TemporaryDirectory() as d:
        w = os.path.join(d, "windows")
        with open(w, "w") as fh:
            fh.write("\n".join(windows) + "\n")
        out = subprocess.run([sys.executable, "-I", TOOL, "--iface", "wlan2", "--windows", w, "--freq", "5180"],
                             input="\n".join(json.dumps(x) for x in lines), capture_output=True, text=True,
                             check=True).stdout
        # the same lines on 2.4 GHz, and with no frequency: a 150 ms gap is no witness of an acknowledgement there
        # (row 1019, 2026-11-30: the card's unacknowledged tries at 1 Mb/s reported after 41 to 104 ms)
        out24 = subprocess.run([sys.executable, "-I", TOOL, "--iface", "wlan2", "--windows", w, "--freq", "2412"],
                               input="\n".join(json.dumps(x) for x in lines), capture_output=True, text=True,
                               check=True).stdout
        outnone = subprocess.run([sys.executable, "-I", TOOL, "--iface", "wlan2", "--windows", w],
                                 input="\n".join(json.dumps(x) for x in lines), capture_output=True, text=True,
                                 check=True).stdout
    got = {l.split(",", 1)[0]: l for l in out.splitlines() if l.startswith("join ")}
    for n, (_t0, _ls, _r, exp) in sorted(JOINS.items()):
        check("join %d: %s" % (n, exp), exp in got.get("join %d" % n, ""))
    check("join 2: three tries, the gaps read as acknowledged and not answered",
          "auth tries 3, authenticated 0 (retry gaps: acked-no-answer 2)" in got.get("join 2", ""))
    g24 = {l.split(",", 1)[0]: l for l in out24.splitlines() if l.startswith("join ")}
    gnone = {l.split(",", 1)[0]: l for l in outnone.splitlines() if l.startswith("join ")}
    check("join 2 on 2.4 GHz: the 150 ms gaps read as unclear, not as acknowledged",
          "(retry gaps: unclear 2)" in g24.get("join 2", ""))
    check("join 2 with no frequency given: unclear", "(retry gaps: unclear 2)" in gnone.get("join 2", ""))
    check("join 7 on 2.4 GHz: SAE's 2 s gaps still read as acknowledged",
          "acked-no-answer 2" in g24.get("join 7", ""))
    check("join 2: the other interface's 'authenticated' did not count", "authenticated 0" in got.get("join 2", ""))
    check("join 1: NetworkManager's reason given", "NetworkManager: failed (ssid-not-found)" in got.get("join 1", ""))
    check("join 4: the supplicant's disconnect reason 15 (4-way handshake timeout)",
          "disconnect reasons 15" in got.get("join 4", ""))
    check("join 7: SAE's 2 s gaps after acknowledged tries read as acknowledged, not as no status",
          "auth tries 3, authenticated 0 (retry gaps: acked-no-answer 2)" in got.get("join 7", ""))
    check("the count line", "peer steps: connected 1, step 1 1, step 2 2, step 3 1, step 4 1, step 5 1" in out)
    check("no address printed", "addr-" not in out)
    print("%d failed" % fails)
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
