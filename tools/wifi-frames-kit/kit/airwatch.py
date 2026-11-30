#!/usr/bin/env python3
"""Listen to one channel with a second machine and count what the card and a peer put on the air.

  airwatch.py --iface IF --freq MHZ --seconds S --card MAC --peer MAC [--release | --anchor]

Built on the main session's airwatch.py of 2026-11-30 (a monitor interface made over nl80211, a packet socket,
counts per frame kind); changed after its first run heard 1 frame on an ath10k card:
  * Default: the listener keeps its own link. Its managed interface must already be associated on MHZ, because
    some drivers start a monitor only on a channel in use: ath10k does not ask mac80211 for a monitor interface, so
    a monitor channel alone makes no channel context (net/mac80211/cfg.c, ieee80211_set_monitor_channel(), v7.3.4)
    and ath10k_mac_monitor_vdev_is_needed() wants one (ath10k/mac.c:1260-1265). The script refuses, with a plain
    message, when the link is on another frequency.
  * --release: the managed interface is taken from NetworkManager and set down, and the monitor is tuned to MHZ
    (drivers that ask for a monitor interface: mt76's mt792x, mac80211_hwsim). Given back at the end, whatever happens.
  * --anchor: the listener raises its own hidden, volatile access point on MHZ (nmcli connection add save no; WPA2
    with a random passphrase made for the run and never shown, so nobody joins it) so that its radio has a channel context there, which ath10k's monitor needs; at the end the
    access point is deleted and the connection that was active on IF before is brought up again.
  * Radiotap read with the kernel's own field table (net/wireless/radiotap.c, rtap_namespace_sizes[]): the frame's
    level, each antenna's level when the listener reports them, the rate (legacy, HT or VHT index), bad checksums.
  * An acknowledgement carries only its receiver: one sent to the peer right after the peer's frame to the card is
    counted as the card's, one sent to the card right after the card's frame as the peer's.
Output: per kind of frame, count, median level (and per antenna), rates, retries, bad checksums; no address.
Needs root and MAIN_SESSION_RUNS_THIS=1 (it adds an interface to the listener's radio).
"""
import argparse
import collections
import os
import socket
import statistics
import struct
import subprocess
import sys
import time

CMD_GET_IF, CMD_NEW_IF, CMD_DEL_IF, CMD_SET_WIPHY = 5, 7, 8, 2
A_WIPHY, A_IFINDEX, A_IFNAME, A_IFTYPE, A_FREQ, A_CHTYPE = 1, 3, 4, 5, 38, 39
IFTYPE_MONITOR = 6
MON = "mt1019mon0"
# (align, size) of radiotap fields 0-21, from the kernel's rtap_namespace_sizes[]
RT = {0: (8, 8), 1: (1, 1), 2: (1, 1), 3: (2, 4), 4: (2, 2), 5: (1, 1), 6: (1, 1), 7: (2, 2), 8: (2, 2), 9: (2, 2),
      10: (1, 1), 11: (1, 1), 12: (1, 1), 13: (1, 1), 14: (2, 2), 15: (2, 2), 16: (1, 1), 17: (1, 1), 19: (1, 3),
      20: (4, 8), 21: (2, 12)}
F_FCS, F_BADFCS = 0x10, 0x40
MGMT = {0: "association request", 1: "association response", 2: "reassociation request", 3: "reassociation response",
        4: "probe request", 5: "probe response", 8: "beacon", 10: "disassociation", 11: "authentication",
        12: "deauthentication", 13: "action"}


def attr(t, d):
    n = 4 + len(d)
    return struct.pack("HH", n, t) + d + b"\0" * ((4 - n % 4) % 4)


def attrs(b):
    i = 0
    while i + 4 <= len(b):
        n, t = struct.unpack_from("HH", b, i)
        if n < 4:
            break
        yield t & 0x3FFF, b[i + 4:i + n]
        i += (n + 3) & ~3


def talk(s, ft, cmd, payload=b""):
    body = struct.pack("BBH", cmd, 1, 0) + payload
    s.send(struct.pack("IHHII", 16 + len(body), ft, 5, 1, 0) + body)
    out = []
    while True:
        d = s.recv(65536)
        i = 0
        while i + 16 <= len(d):
            n, t, _f, _s, _p = struct.unpack_from("IHHII", d, i)
            m = d[i + 16:i + n]
            if t == 2:
                e = struct.unpack_from("i", m)[0]
                if e:
                    raise OSError(-e, os.strerror(-e))
                return out
            if t == 3:
                return out
            out.append(m[4:])
            i += (n + 3) & ~3


def radiotap(p):
    """-> (header length, info dict). Stops at the first field it cannot size; later fields are then left out."""
    ln = struct.unpack_from("<H", p, 2)[0]
    words = []
    off = 4
    while True:
        w = struct.unpack_from("<I", p, off)[0]
        words.append(w)
        off += 4
        if not w & (1 << 31):
            break
    info = {"ant": {}}
    ns = "rt"
    antenna = None
    for w in words:
        if ns == "vendor":
            off = (off + 1) & ~1
            skip = struct.unpack_from("<H", p, off + 4)[0]
            off += 6 + skip
        elif ns == "rt-ext":
            if w & 0x1FFFFFFF:
                return ln, info
        else:
            sig = None
            for bit in range(29):
                if not w & (1 << bit):
                    continue
                if bit not in RT:
                    return ln, info
                align, size = RT[bit]
                off = (off + align - 1) & ~(align - 1)
                if bit == 1:
                    info["flags"] = p[off]
                elif bit == 2:
                    info["rate"] = "%g" % (p[off] / 2)
                elif bit == 5:
                    sig = struct.unpack_from("b", p, off)[0]
                elif bit == 11:
                    antenna = p[off]
                elif bit == 19:
                    info["rate"] = "HT-MCS %d" % p[off + 2]
                elif bit == 21:
                    nss = p[off + 4] & 0x0F
                    info["rate"] = "VHT-MCS %d NSS %d" % (p[off + 4] >> 4, nss)
                off += size
            if sig is not None:
                if antenna is None and "signal" not in info:
                    info["signal"] = sig
                elif antenna is not None:
                    info["ant"][antenna] = sig
            antenna = None
        ns = "rt" if w & (1 << 29) else ("vendor" if w & (1 << 30) else ("rt-ext" if ns == "rt" else ns))
    return ln, info


def macs(f):
    return f[4:10].hex(), (f[10:16].hex() if len(f) >= 16 else None)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--iface", required=True)
    ap.add_argument("--freq", type=int, required=True)
    ap.add_argument("--seconds", type=int, default=45)
    ap.add_argument("--card", required=True)
    ap.add_argument("--peer", required=True)
    ap.add_argument("--release", action="store_true")
    ap.add_argument("--anchor", action="store_true")
    a = ap.parse_args()
    if os.environ.get("MAIN_SESSION_RUNS_THIS") != "1":
        print("airwatch.py: refusing to start: set MAIN_SESSION_RUNS_THIS=1 (run by the main session on Daniel's word)",
              file=sys.stderr)
        return 64
    if os.geteuid() != 0:
        print("airwatch.py: needs root", file=sys.stderr)
        return 65
    card = a.card.lower().replace(":", "")
    peer = a.peer.lower().replace(":", "")
    if len(card) != 12 or len(peer) != 12:
        print("airwatch.py: --card and --peer want addresses", file=sys.stderr)
        return 2

    nl = socket.socket(socket.AF_NETLINK, socket.SOCK_RAW, 16)
    nl.bind((0, 0))
    fam = None
    for m in talk(nl, 16, 3, attr(2, b"nl80211\0")):
        for t, d in attrs(m):
            if t == 1:
                fam = struct.unpack("H", d[:2])[0]
    ifi = socket.if_nametoindex(a.iface)
    info = dict(attrs(talk(nl, fam, CMD_GET_IF, attr(A_IFINDEX, struct.pack("I", ifi)))[0]))
    wiphy = struct.unpack("I", info[A_WIPHY])[0]
    link_freq = struct.unpack("I", info[A_FREQ])[0] if A_FREQ in info else None
    if a.release and a.anchor:
        print("airwatch.py: --release and --anchor exclude each other", file=sys.stderr)
        return 2
    if not a.release and not a.anchor and link_freq != a.freq:
        print("airwatch.py: %s is on %s, not %d MHz. Some drivers (ath10k) start a monitor only on a channel in use:"
              " connect %s to a network on %d MHz first, or use --release on a driver that tunes a monitor by itself"
              " (mt76, mac80211_hwsim)." % (a.iface, "%d MHz" % link_freq if link_freq else "no channel", a.freq,
                                           a.iface, a.freq), file=sys.stderr)
        return 3

    kinds = collections.Counter()
    levels = collections.defaultdict(list)
    antlv = collections.defaultdict(lambda: collections.defaultdict(list))
    rates = collections.defaultdict(collections.Counter)
    retries = collections.Counter()
    badfcs = collections.Counter()
    total = 0
    peer_to_card = 0
    acked_by_card = 0
    sh = lambda *c: subprocess.run(c, capture_output=True, text=True)
    made = False
    was_managed = sh("nmcli", "-g", "GENERAL.STATE", "device", "show", a.iface).stdout.strip()
    was_managed = bool(was_managed) and "unmanaged" not in was_managed
    anchor_before = ""
    anchor_made = False
    restored = True
    try:
        if a.anchor:
            if not was_managed:
                print("airwatch.py: --anchor needs %s managed by NetworkManager" % a.iface, file=sys.stderr)
                return 2
            anchor_before = "" if os.environ.get("MT1019_TEST_SKIP_CONUUID") == "1" else \
                sh("nmcli", "-g", "GENERAL.CON-UUID", "device", "show", a.iface).stdout.strip().split("\n")[0]
            if not anchor_before:  # read two ways: the first came back empty on the A10 (NetworkManager 1.58)
                for line in sh("nmcli", "-t", "-f", "UUID,DEVICE", "connection", "show", "--active").stdout.splitlines():
                    u, _, d = line.partition(":")
                    if d == a.iface:
                        anchor_before = u
                        break
            if not anchor_before and sh("nmcli", "-g", "GENERAL.STATE", "device", "show", a.iface).stdout.startswith("100"):
                print("airwatch.py: %s is connected but its connection could not be named; nothing was changed" % a.iface,
                      file=sys.stderr)
                return 2
            ch = (a.freq - 2407) // 5 if a.freq < 3000 else (a.freq - 5000) // 5
            sh("nmcli", "connection", "delete", "mt1019-anchor")
            anchor_made = True
            r = sh("nmcli", "connection", "add", "save", "no", "type", "wifi", "con-name", "mt1019-anchor", "ifname",
                   a.iface, "autoconnect", "no", "ssid", "mt1019-anchor-%s" % os.urandom(3).hex(),
                   "802-11-wireless.mode", "ap", "802-11-wireless.hidden", "yes",
                   "802-11-wireless.band", "bg" if a.freq < 3000 else "a", "802-11-wireless.channel", str(ch),
                   "ipv4.method", "manual", "ipv4.addresses", "10.255.255.1/30", "ipv6.method", "disabled",
                   "wifi-sec.key-mgmt", "wpa-psk", "wifi-sec.psk", os.urandom(18).hex())
            if r.returncode or sh("nmcli", "--wait", "30", "connection", "up", "mt1019-anchor").returncode:
                print("airwatch.py: the anchor access point on %d MHz did not start" % a.freq, file=sys.stderr)
                return 4
            print("anchor access point up on %d MHz (hidden, WPA2, no client)" % a.freq)
        if a.release and was_managed:
            sh("nmcli", "device", "set", a.iface, "managed", "no")
            sh("ip", "link", "set", a.iface, "down")
        talk(nl, fam, CMD_NEW_IF, attr(A_WIPHY, struct.pack("I", wiphy)) + attr(A_IFNAME, MON.encode() + b"\0") +
             attr(A_IFTYPE, struct.pack("I", IFTYPE_MONITOR)))
        made = True
        sh("ip", "link", "set", MON, "up")
        if a.release:
            talk(nl, fam, CMD_SET_WIPHY, attr(A_IFINDEX, struct.pack("I", socket.if_nametoindex(MON))) +
                 attr(A_FREQ, struct.pack("I", a.freq)) + attr(A_CHTYPE, struct.pack("I", 0)))
        print("listening on %d MHz for %d s (%s)" % (a.freq, a.seconds,
                                                   "monitor tuned, link released" if a.release else
                                                   ("on the anchor's channel" if a.anchor else "on the link's channel")))
        s = socket.socket(socket.AF_PACKET, socket.SOCK_RAW, socket.htons(3))
        s.bind((MON, 0))
        s.settimeout(1)
        end = time.monotonic() + a.seconds
        last = None  # (time, sender, receiver) of the last frame that asks for an acknowledgement
        while time.monotonic() < end:
            try:
                p = s.recv(65536)
            except socket.timeout:
                continue
            now = time.monotonic()
            total += 1
            try:
                ln, ri = radiotap(p)
            except (struct.error, IndexError):
                kinds["radiotap unreadable"] += 1
                continue
            f = p[ln:]
            if ri.get("flags", 0) & F_FCS:
                f = f[:-4]
            if len(f) < 10:
                continue
            fc = struct.unpack_from("<H", f, 0)[0]
            typ, sub, retry = (fc >> 2) & 3, (fc >> 4) & 15, bool(fc & 0x800)
            a1, a2 = macs(f)
            who = None
            if typ == 1 and sub in (12, 13):
                name = "acknowledgement" if sub == 13 else "clear-to-send"
                if a1 == peer and last and last[1] == peer and last[2] == card and now - last[0] < 0.005:
                    who = "card: %s to the peer" % name
                    acked_by_card += sub == 13
                elif a1 == card and last and last[1] == card and last[2] == peer and now - last[0] < 0.005:
                    who = "peer: %s to the card" % name
                elif a1 in (card, peer):
                    who = "%s to the %s (sender not told)" % (name, "card" if a1 == card else "peer")
                last = None
            elif a2 in (card, peer):
                src = "card" if a2 == card else "peer"
                dst = {card: "the card", peer: "the peer", "ffffffffffff": "all"}.get(a1, "another")
                kind = MGMT.get(sub, "management %d" % sub) if typ == 0 else ("data" if typ == 2 else "control %d" % sub)
                who = "%s: %s to %s" % (src, kind, dst)
                if a1 in (card, peer) and typ != 1:
                    last = (now, a2, a1)
                    if a2 == peer and a1 == card:
                        peer_to_card += 1
            if not who:
                continue
            kinds[who] += 1
            retries[who] += retry
            badfcs[who] += bool(ri.get("flags", 0) & F_BADFCS)
            if "signal" in ri:
                levels[who].append(ri["signal"])
            elif ri["ant"]:
                levels[who].append(max(ri["ant"].values()))
            for ant, lv in ri["ant"].items():
                antlv[who][ant].append(lv)
            rates[who][ri.get("rate", "?")] += 1
    finally:
        if made:
            sh("ip", "link", "set", MON, "down")
            try:
                talk(nl, fam, CMD_DEL_IF, attr(A_IFINDEX, struct.pack("I", socket.if_nametoindex(MON))))
            except OSError as e:
                print("monitor interface removal: %s" % e)
        if anchor_made:
            sh("nmcli", "connection", "down", "mt1019-anchor")
            sh("nmcli", "connection", "delete", "mt1019-anchor")
            print("anchor access point removed")
            restored = reconnect(sh, a.iface, anchor_before)
        if a.release:
            sh("ip", "link", "set", a.iface, "up")
            if was_managed:
                sh("nmcli", "device", "set", a.iface, "managed", "yes")
                print("%s given back to NetworkManager" % a.iface)
    print("frames heard in all: %d" % total)
    for k in sorted(kinds):
        lv = levels.get(k, [])
        per_ant = ", ".join("antenna %d %d" % (ant, statistics.median(v)) for ant, v in sorted(antlv[k].items()))
        print("  %-58s %5d  level %s dBm%s  rates %s  retries %d  bad checksums %d" % (
            k, kinds[k], statistics.median(lv) if lv else "?", " (%s)" % per_ant if per_ant else "",
            ", ".join("%s x%d" % (r, n) for r, n in rates[k].most_common(3)), retries[k], badfcs[k]))
    print("the peer's frames to the card that ask for an acknowledgement: %d; acknowledgements of them heard from the "
          "card: %d" % (peer_to_card, acked_by_card))
    if not restored:
        return 5
    return 0


def reconnect(sh, iface, uuid):
    """Bring back the connection IFACE had before the anchor, and say plainly whether it is back.

    On the A10 (QCA9377, 2026-11-30) one `nmcli connection up` after the anchor left the interface disconnected, so:
    three tries of the connection itself, then the device handed to NetworkManager's own choice, each step checked
    by the device's state. A failure is said with what to run; the exit status is 5."""
    def state():
        return sh("nmcli", "-g", "GENERAL.STATE", "device", "show", iface).stdout.strip()

    def connected():
        s = state()
        return s.startswith("100") or ("connected" in s and "disconnected" not in s and "connecting" not in s)

    sh("nmcli", "device", "set", iface, "autoconnect", "yes")
    if not uuid:
        print("%s had no active connection before; NetworkManager may connect it by itself (autoconnect on)" % iface)
        return True
    why = ""
    for _ in range(3):
        r = sh("nmcli", "--wait", "45", "connection", "up", "uuid", uuid, "ifname", iface)
        if r.returncode == 0 and connected():
            print("the connection active on %s before is up again" % iface)
            return True
        err = (r.stderr or "").lower()
        why = ("secrets were required (a secret agent of the desktop session may hold them)" if "secret" in err else
               "timed out" if "timeout" in err or "timed out" in err else
               "no suitable device" if "no suitable" in err or "not available" in err else
               "exit %d" % r.returncode)
        time.sleep(3)
    r = sh("nmcli", "--wait", "45", "device", "connect", iface)
    if r.returncode == 0 and connected():
        print("the connection active on %s before did not come up (%s); NetworkManager connected %s by its own choice"
              % (iface, why, iface))
        return True
    print("NOT RESTORED: %s is %s; the connection active before did not come up (%s). Run: nmcli connection up uuid %s"
          % (iface, state() or "in an unknown state", why, uuid))
    return False


if __name__ == "__main__":
    sys.exit(main())
