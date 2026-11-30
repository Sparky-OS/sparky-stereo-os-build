#!/usr/bin/env python3
"""Read-only nl80211 probe of the row 1019 kit: what the kernel already knows about a Wi-Fi link, without iw.

  nl80211probe.py station IFACE    each peer of IFACE: signal, signal per chain (last frame and average), rates,
                                   retries and failures (a client has one peer: its access point)
  nl80211probe.py wiphy IFACE      the radio's antennas: available and configured, per direction
  nl80211probe.py reg              the regulatory domains in force: the global one and each radio's own
  nl80211probe.py scan IFACE BSSID [N]
                                   the level of one access point's beacons in IFACE's scan results, N readings
                                   (default 10) with NetworkManager asked to rescan between them: a second machine
                                   measures what the card sends without monitor mode

No address is printed: a peer is "peer 1", "peer 2" in the order the kernel lists them.
Attribute numbers are those of include/uapi/linux/nl80211.h of Linux v7.3.4 (read by compiling against it), and
nl80211 keeps numbers stable (it is userspace ABI).
"""
import os
import socket
import struct
import sys

NETLINK_GENERIC = 16
GENL_ID_CTRL = 16
CTRL_CMD_GETFAMILY = 3
CTRL_ATTR_FAMILY_ID = 1
CTRL_ATTR_FAMILY_NAME = 2
NLM_F_REQUEST, NLM_F_ACK, NLM_F_DUMP = 1, 4, 0x300
NLMSG_ERROR, NLMSG_DONE = 2, 3

CMD_SET_WIPHY = 2
CMD_GET_WIPHY, CMD_GET_INTERFACE, CMD_GET_STATION, CMD_GET_REG, CMD_GET_SCAN = 1, 5, 17, 31, 32
ATTR_BSS, BSS_BSSID, BSS_FREQUENCY, BSS_SIGNAL_MBM, BSS_SEEN_MS_AGO = 47, 1, 2, 7, 10
ATTR_WIPHY, ATTR_IFINDEX, ATTR_STA_INFO = 1, 3, 21
ATTR_ANT_TX, ATTR_ANT_RX, ATTR_ANT_AVAIL_TX, ATTR_ANT_AVAIL_RX = 105, 106, 113, 114
ATTR_SPLIT_WIPHY_DUMP = 174
ATTR_REG_ALPHA2, ATTR_REG_RULES = 33, 34
STA_RX_PACKETS, STA_TX_PACKETS, STA_TX_RETRIES, STA_TX_FAILED = 9, 10, 11, 12
STA_SIGNAL, STA_SIGNAL_AVG, STA_TX_BITRATE, STA_RX_BITRATE = 7, 13, 8, 14
STA_CHAIN_SIGNAL, STA_CHAIN_SIGNAL_AVG, STA_CONNECTED_TIME, STA_ACK_SIGNAL = 25, 26, 16, 34
RATE_BITRATE, RATE_MCS, RATE_BITRATE32 = 1, 2, 5
RATE_VHT_MCS, RATE_VHT_NSS, RATE_HE_MCS, RATE_HE_NSS = 6, 7, 13, 14
RATE_40, RATE_80 = 3, 8
RULE_FLAGS, RULE_START, RULE_END, RULE_BW, RULE_EIRP = 1, 2, 3, 4, 6
FLAGS = {1 << 0: "NO-OFDM", 1 << 1: "NO-CCK", 1 << 2: "NO-INDOOR", 1 << 3: "NO-OUTDOOR", 1 << 4: "DFS",
         1 << 7: "NO-IR", 1 << 11: "AUTO-BW"}


def attr(t, data):
    n = 4 + len(data)
    return struct.pack("HH", n, t) + data + b"\0" * ((4 - n % 4) % 4)


def attrs(buf):
    i = 0
    while i + 4 <= len(buf):
        n, t = struct.unpack_from("HH", buf, i)
        if n < 4:
            break
        yield t & 0x3FFF, buf[i + 4:i + n]
        i += (n + 3) & ~3


def u32(d):
    return struct.unpack("I", d[:4])[0]


def s8(d):
    return struct.unpack("b", d[:1])[0]


def talk(sock, ftype, cmd, payload=b"", dump=False):
    flags = NLM_F_REQUEST | (NLM_F_DUMP if dump else NLM_F_ACK)
    body = struct.pack("BBH", cmd, 1, 0) + payload
    sock.send(struct.pack("IHHII", 16 + len(body), ftype, flags, 1, 0) + body)
    out = []
    while True:
        data = sock.recv(1 << 20)
        i = 0
        while i + 16 <= len(data):
            n, t, _f, _seq, _pid = struct.unpack_from("IHHII", data, i)
            msg = data[i + 16:i + n]
            if t == NLMSG_ERROR:
                err = struct.unpack_from("i", msg)[0]
                if err:
                    raise OSError(-err, os.strerror(-err))
                return out
            if t == NLMSG_DONE:
                return out
            out.append(msg[4:])
            i += (n + 3) & ~3


def family(sock):
    for m in talk(sock, GENL_ID_CTRL, CTRL_CMD_GETFAMILY, attr(CTRL_ATTR_FAMILY_NAME, b"nl80211\0")):
        for t, d in attrs(m):
            if t == CTRL_ATTR_FAMILY_ID:
                return struct.unpack("H", d[:2])[0]
    sys.exit("nl80211: family not found")


def rate(d):
    r = dict(attrs(d))
    mbit = u32(r[RATE_BITRATE32]) / 10 if RATE_BITRATE32 in r else (
        struct.unpack("H", r[RATE_BITRATE][:2])[0] / 10 if RATE_BITRATE in r else None)
    kind = ""
    if RATE_HE_MCS in r:
        kind = "HE-MCS %d NSS %d" % (r[RATE_HE_MCS][0], r[RATE_HE_NSS][0] if RATE_HE_NSS in r else 0)
    elif RATE_VHT_MCS in r:
        kind = "VHT-MCS %d NSS %d" % (r[RATE_VHT_MCS][0], r[RATE_VHT_NSS][0] if RATE_VHT_NSS in r else 0)
    elif RATE_MCS in r:
        kind = "HT-MCS %d" % r[RATE_MCS][0]
    else:
        kind = "legacy"
    width = "80" if RATE_80 in r else ("40" if RATE_40 in r else "20")
    return "%s Mb/s %s %s MHz" % ("?" if mbit is None else "%g" % mbit, kind, width)


def chains(d):
    return "[" + ", ".join(str(s8(v)) for _t, v in attrs(d)) + "]"


def station(sock, fam, ifname):
    idx = socket.if_nametoindex(ifname)
    peers = talk(sock, fam, CMD_GET_STATION, attr(ATTR_IFINDEX, struct.pack("I", idx)), dump=True)
    if not peers:
        print("station %s: no peer (not associated)" % ifname)
        return 1
    for n, m in enumerate(peers, 1):
        a = dict(attrs(m))
        si = dict(attrs(a.get(ATTR_STA_INFO, b"")))
        parts = ["peer %d" % n]
        if STA_SIGNAL in si:
            parts.append("signal %d dBm" % s8(si[STA_SIGNAL]))
        if STA_CHAIN_SIGNAL in si:
            parts.append("chains %s" % chains(si[STA_CHAIN_SIGNAL]))
        if STA_SIGNAL_AVG in si:
            parts.append("avg %d dBm" % s8(si[STA_SIGNAL_AVG]))
        if STA_CHAIN_SIGNAL_AVG in si:
            parts.append("chains avg %s" % chains(si[STA_CHAIN_SIGNAL_AVG]))
        if STA_ACK_SIGNAL in si:
            parts.append("ack signal %d dBm" % s8(si[STA_ACK_SIGNAL]))
        if STA_TX_BITRATE in si:
            parts.append("tx %s" % rate(si[STA_TX_BITRATE]))
        if STA_RX_BITRATE in si:
            parts.append("rx %s" % rate(si[STA_RX_BITRATE]))
        for key, label in ((STA_TX_PACKETS, "tx packets"), (STA_TX_RETRIES, "tx retries"),
                           (STA_TX_FAILED, "tx failed"), (STA_RX_PACKETS, "rx packets"),
                           (STA_CONNECTED_TIME, "connected s")):
            if key in si:
                parts.append("%s %d" % (label, u32(si[key])))
        print("; ".join(parts))
    return 0


def wiphy(sock, fam, ifname):
    idx = socket.if_nametoindex(ifname)
    ifs = talk(sock, fam, CMD_GET_INTERFACE, attr(ATTR_IFINDEX, struct.pack("I", idx)))
    phy = u32(dict(attrs(ifs[0]))[ATTR_WIPHY])
    msgs = talk(sock, fam, CMD_GET_WIPHY, attr(ATTR_WIPHY, struct.pack("I", phy)) + attr(ATTR_SPLIT_WIPHY_DUMP, b""),
                dump=True)
    seen = {}
    for m in msgs:
        for t, d in attrs(m):
            if t in (ATTR_ANT_TX, ATTR_ANT_RX, ATTR_ANT_AVAIL_TX, ATTR_ANT_AVAIL_RX):
                seen[t] = u32(d)
    print("wiphy %d of %s: antennas available tx 0x%x rx 0x%x; configured tx 0x%x rx 0x%x" % (
        phy, ifname, seen.get(ATTR_ANT_AVAIL_TX, 0), seen.get(ATTR_ANT_AVAIL_RX, 0),
        seen.get(ATTR_ANT_TX, 0), seen.get(ATTR_ANT_RX, 0)))
    return 0


def reg(sock, fam):
    for m in talk(sock, fam, CMD_GET_REG, dump=True):
        a = dict(attrs(m))
        who = "wiphy %d" % u32(a[ATTR_WIPHY]) if ATTR_WIPHY in a else "global"
        print("%s: country %s" % (who, a.get(ATTR_REG_ALPHA2, b"?").rstrip(b"\0").decode()))
        for _t, rule in attrs(a.get(ATTR_REG_RULES, b"")):
            r = {t: u32(d) for t, d in attrs(rule)}
            fl = [n for b, n in FLAGS.items() if r.get(RULE_FLAGS, 0) & b]
            print("   %d - %d MHz, width %d, %d dBm %s" % (r.get(RULE_START, 0) // 1000, r.get(RULE_END, 0) // 1000,
                                                       r.get(RULE_BW, 0) // 1000, r.get(RULE_EIRP, 0) // 100,
                                                       " ".join(fl)))
    return 0


def scan(sock, fam, ifname, bssid, n):
    import subprocess
    import statistics
    import time
    want = bytes.fromhex(bssid.replace(":", "").lower())
    idx = socket.if_nametoindex(ifname)
    seen = []
    for i in range(n):
        if i:
            subprocess.run(["nmcli", "device", "wifi", "rescan", "ifname", ifname], capture_output=True)
            time.sleep(4)
        for m in talk(sock, fam, CMD_GET_SCAN, attr(ATTR_IFINDEX, struct.pack("I", idx)), dump=True):
            bss = dict(attrs(dict(attrs(m)).get(ATTR_BSS, b"")))
            if bss.get(BSS_BSSID, b"")[:6] == want and BSS_SIGNAL_MBM in bss:
                age = u32(bss[BSS_SEEN_MS_AGO]) if BSS_SEEN_MS_AGO in bss else -1
                level = struct.unpack("i", bss[BSS_SIGNAL_MBM][:4])[0] / 100
                seen.append(level)
                print("reading %d: the access point at %d MHz, %.0f dBm (seen %d ms ago)" % (
                    i + 1, u32(bss[BSS_FREQUENCY]), level, age))
    if not seen:
        print("the access point is in none of %d scans of %s" % (n, ifname))
        return 1
    print("the access point's beacons: median %.0f dBm, lowest %.0f, highest %.0f over %d readings" % (
        statistics.median(seen), min(seen), max(seen), len(seen)))
    return 0


def set_antenna(sock, fam, ifname, mask):
    """Set the radio's transmit and receive antenna mask (mt7921 takes 0x1, WF0 only, or 0x3, both: main.c:1117-1140).
    mt7921 hands it to the firmware as the stream count of the channel and of the BSS (mt7921/mcu.c:914-915,
    mt76_connac_mcu.c:1567-1569); mac80211 accepts it only while every interface of the radio is down."""
    if os.environ.get("MAIN_SESSION_RUNS_THIS") != "1":
        print("nl80211probe.py set-antenna: refusing to start: set MAIN_SESSION_RUNS_THIS=1", file=sys.stderr)
        return 64
    idx = socket.if_nametoindex(ifname)
    ifs = talk(sock, fam, CMD_GET_INTERFACE, attr(ATTR_IFINDEX, struct.pack("I", idx)))
    phy = u32(dict(attrs(ifs[0]))[ATTR_WIPHY])
    try:
        talk(sock, fam, CMD_SET_WIPHY, attr(ATTR_WIPHY, struct.pack("I", phy)) + attr(ATTR_ANT_TX, struct.pack("I", mask))
             + attr(ATTR_ANT_RX, struct.pack("I", mask)))
    except OSError as e:
        hint = {95: "the radio is running or its driver has no antenna setting: take every interface of it down first "
                    "(the hotspot down, then `nmcli radio wifi off`), set, then `nmcli radio wifi on`",
                22: "the driver refused this mask (mt7921 takes 0x1 or 0x3)",
                1: "needs root"}.get(e.errno, "")
        print("set-antenna 0x%x on wiphy %d failed: %s%s" % (mask, phy, e.strerror, "; " + hint if hint else ""))
        return 1
    print("set-antenna: wiphy %d of %s set to tx 0x%x rx 0x%x" % (phy, ifname, mask, mask))
    return wiphy(sock, fam, ifname)


def main(argv):
    if argv[1:2] == ["set-antenna"] and len(argv) == 4:
        sock = socket.socket(socket.AF_NETLINK, socket.SOCK_RAW, NETLINK_GENERIC)
        sock.bind((0, 0))
        return set_antenna(sock, family(sock), argv[2], int(argv[3], 0))
    if argv[1:2] == ["scan"] and len(argv) >= 4:
        sock = socket.socket(socket.AF_NETLINK, socket.SOCK_RAW, NETLINK_GENERIC)
        sock.bind((0, 0))
        return scan(sock, family(sock), argv[2], argv[3], int(argv[4]) if len(argv) > 4 else 10)
    if len(argv) < 2 or argv[1] not in ("station", "wiphy", "reg") or (argv[1] != "reg" and len(argv) < 3):
        sys.exit(__doc__)
    sock = socket.socket(socket.AF_NETLINK, socket.SOCK_RAW, NETLINK_GENERIC)
    sock.bind((0, 0))
    fam = family(sock)
    if argv[1] == "station":
        return station(sock, fam, argv[2])
    if argv[1] == "wiphy":
        return wiphy(sock, fam, argv[2])
    return reg(sock, fam)


if __name__ == "__main__":
    sys.exit(main(sys.argv))
