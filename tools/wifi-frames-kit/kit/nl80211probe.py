#!/usr/bin/env python3
"""Read-only nl80211 probe of the row 1019 kit: what the kernel already knows about a Wi-Fi link, without iw.

  nl80211probe.py station IFACE    each peer of IFACE: signal, signal per chain (last frame and average), rates,
                                   retries and failures (a client has one peer: its access point)
  nl80211probe.py wiphy IFACE      the radio's antennas: available and configured, per direction
  nl80211probe.py reg              the regulatory domains in force: the global one and each radio's own
  nl80211probe.py scan IFACE BSSID [N [FREQ]]
                                   the level of one access point's beacons in IFACE's scan results, N readings
                                   (default 10), each after a fresh scan (NetworkManager's rescan, or the kernel's
                                   own NL80211_CMD_TRIGGER_SCAN where NetworkManager does not manage IFACE): a second
                                   machine measures what the card sends without monitor mode; with FREQ (MHz) only
                                   entries at that frequency count (the card keeps one BSSID on every channel)
  nl80211probe.py survey IFACE [SECONDS [EVERY]]
                                   the radio's own channel survey (NL80211_CMD_GET_SURVEY): once, every channel with
                                   its active, busy, receive and transmit time; with SECONDS, the channel IFACE is on,
                                   sampled every EVERY s (default 1) with each sample's realtime and its increments,
                                   then the seconds whose busy time rose above the run's idle level. For a radio whose
                                   driver offers no counters through debugfs (an ath10k under a kernel without
                                   CONFIG_ATH10K_DEBUGFS): energy on the channel at the times the card transmitted,
                                   or none at all. Busy time counts any energy the radio sensed, decoded or not.
  nl80211probe.py elements IFACE BSSID [FREQ]
                                   what one access point says in its beacon and in the last frame IFACE kept from it,
                                   read from the scan results the kernel already holds (a dump; nothing is scanned):
                                   its rates with the basic ones marked, short preamble and slot, the ERP element's
                                   protection bits, the HT operation's protection field, the HE operation's TXOP
                                   duration RTS threshold (continuation 11: the peers' protection fields)
  nl80211probe.py elements-all IFACE [FREQ ...]
                                   every network in IFACE's scan results (a dump: nothing is scanned), numbered, never
                                   named or addressed: level, age, rates, HT, VHT and HE operation, the BSS colour,
                                   the spatial-reuse parameters, HE capabilities present, the BSS load's station count
                                   (continuation 16)
  nl80211probe.py occupancy IFACE [CHANNEL ...]
                                   read only: per candidate channel (default 36-48 and 149-165) the networks in the
                                   scan results whose primary, 40 MHz pair or 80/160 MHz block covers it, and the
                                   channel row 1016's rule chooses (the highest free one, 165 first; else the
                                   weakest overlap); channels the radio's table forbids are not candidates;
                                   continuation 22
  nl80211probe.py listen IFACE SSID FREQ CONTROL_FREQ [BUSY_WAIT_S]
                                   the reference watcher (root): a flushed scan that only listens on FREQ and on
                                   CONTROL_FREQ (no probe request sent), retried while the device is busy; says whether
                                   the network (SSID matched, never printed) was heard in this scan, its level and
                                   whether from a beacon or a probe answer, and how many networks the control
                                   frequency heard (the liveness); continuation 20
  nl80211probe.py ssid-seen IFACE SSID [MAX_AGE_MS]
                                   for a watcher: the entries of one network (SSID matched, never printed) with their
                                   frequency, level and age, and how many entries of any network are fresh (its
                                   liveness); read only (continuation 18)
  nl80211probe.py iface IFACE      IFACE's own operating frequency, channel width and centre frequencies (the card
                                   while it serves as access point; continuation 16)
  nl80211probe.py channels IFACE   every frequency the radio lists and what the kernel says of it: usable,
                                   disabled, no-IR (no access point may start there), radar (DFS), and its power limit

No address is printed: a peer is "peer 1", "peer 2" in the order the kernel lists them.
Attribute numbers are those of include/uapi/linux/nl80211.h of Linux v7.3.4 (read by compiling against it), and
nl80211 keeps numbers stable (it is userspace ABI).
"""
import errno
import os
import socket
import struct
import sys
import time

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


ATTR_WIPHY_BANDS, BAND_ATTR_FREQS = 22, 1
FREQ_ATTR_FREQ, FREQ_ATTR_DISABLED, FREQ_ATTR_NO_IR, FREQ_ATTR_RADAR, FREQ_ATTR_MAX_TX_POWER = 1, 2, 3, 5, 6
CMD_TRIGGER_SCAN = 33


def channels(sock, fam, ifname):
    """every frequency the radio lists, with what forbids using it (nl80211.h: NL80211_FREQUENCY_ATTR_*)"""
    idx = socket.if_nametoindex(ifname)
    ifs = talk(sock, fam, CMD_GET_INTERFACE, attr(ATTR_IFINDEX, struct.pack("I", idx)))
    phy = u32(dict(attrs(ifs[0]))[ATTR_WIPHY])
    msgs = talk(sock, fam, CMD_GET_WIPHY, attr(ATTR_WIPHY, struct.pack("I", phy)) + attr(ATTR_SPLIT_WIPHY_DUMP, b""),
                dump=True)
    seen = {}
    for m in msgs:
        for t, d in attrs(m):
            if t != ATTR_WIPHY_BANDS:
                continue
            for _band, bd in attrs(d):
                for bt, bdata in attrs(bd):
                    if bt != BAND_ATTR_FREQS:
                        continue
                    for _f, fd in attrs(bdata):
                        fa = dict(attrs(fd))
                        if FREQ_ATTR_FREQ not in fa:
                            continue
                        mhz = u32(fa[FREQ_ATTR_FREQ])
                        fl = [n for k, n in ((FREQ_ATTR_DISABLED, "disabled"), (FREQ_ATTR_NO_IR, "no-IR"),
                                             (FREQ_ATTR_RADAR, "radar")) if k in fa]
                        pw = u32(fa[FREQ_ATTR_MAX_TX_POWER]) / 100 if FREQ_ATTR_MAX_TX_POWER in fa else None
                        seen[mhz] = (fl, pw)
    for mhz in sorted(seen):
        fl, pw = seen[mhz]
        print("%d MHz %s%s" % (mhz, " ".join(fl) or "usable", "" if pw is None else ", max %.0f dBm" % pw))
    return 0


def channel_table(sock, fam, ifname):
    """{MHz: [flags]} of the radio's own channel list (disabled, no-IR, radar)"""
    idx = socket.if_nametoindex(ifname)
    ifs = talk(sock, fam, CMD_GET_INTERFACE, attr(ATTR_IFINDEX, struct.pack("I", idx)))
    phy = u32(dict(attrs(ifs[0]))[ATTR_WIPHY])
    msgs = talk(sock, fam, CMD_GET_WIPHY, attr(ATTR_WIPHY, struct.pack("I", phy)) + attr(ATTR_SPLIT_WIPHY_DUMP, b""),
                dump=True)
    table = {}
    for m in msgs:
        for t, d in attrs(m):
            if t != ATTR_WIPHY_BANDS:
                continue
            for _band, bd in attrs(d):
                for bt, bdata in attrs(bd):
                    if bt != BAND_ATTR_FREQS:
                        continue
                    for _f, fd in attrs(bdata):
                        fa = dict(attrs(fd))
                        if FREQ_ATTR_FREQ in fa:
                            table[u32(fa[FREQ_ATTR_FREQ])] = [n for k, n in (
                                (FREQ_ATTR_DISABLED, "disabled"), (FREQ_ATTR_NO_IR, "no-IR"),
                                (FREQ_ATTR_RADAR, "radar")) if k in fa]
    return table


def chan_of(mhz):
    return (mhz - 2407) // 5 if mhz < 2484 else (14 if mhz == 2484 else (mhz - 5000) // 5)


def mhz_of(ch):
    return 2407 + 5 * ch if ch <= 13 else (2484 if ch == 14 else 5000 + 5 * ch)


def coverage(freq, ies):
    """(primary channel, width in MHz, the set of 20 MHz channels a network's transmissions can cover), from its HT
    operation (primary, secondary offset) and VHT operation (width, centre segments; IEEE 802.11-2020 9.4.2.158)"""
    prim, width, cov = chan_of(freq), 20, {chan_of(freq)}
    for eid, body in elements_list(ies):
        if eid == EID_HT_OPERATION and len(body) >= 2:
            prim = body[0]
            cov.add(prim)
            off = body[1] & 3
            if off in (1, 3) and body[1] & 4:
                cov.add(prim + 4 if off == 1 else prim - 4)
                width = max(width, 40)
    for eid, body in elements_list(ies):
        if eid == EID_VHT_OPERATION and len(body) >= 3 and body[0] in (1, 2, 3):
            w, s0, s1 = body[0], body[1], body[2]
            if w == 2:
                centres, width = [s0], 160
            elif s1 and abs(s1 - s0) == 8:
                centres, width = [s1], 160
            elif s1 and abs(s1 - s0) > 16:
                centres, width = [s0, s1], 160
            else:
                centres, width = [s0], 80
            for c in centres:
                half = 14 if (width == 160 and len(centres) == 1) else 6
                cov.update(range(c - half, c + half + 1, 4))
    return prim, width, cov


def occupancy_lines(bsses, candidates, table, max_age_ms=60000):
    """Per candidate channel, the networks whose transmissions can cover it, and the channel row 1016's rule
    chooses (continuation 22, Daniel: "keep the channels as high as possible"): the highest channel no other network
    covers, 165 first; otherwise the one whose strongest overlapping network is weakest, then the fewest networks,
    then the highest. A channel the radio's table marks disabled, no-IR or radar is not a
    candidate. Lines name no network and no address."""
    nets = []
    for bss in bsses:
        age = u32(bss[BSS_SEEN_MS_AGO]) if BSS_SEEN_MS_AGO in bss else 0
        if age > max_age_ms or BSS_FREQUENCY not in bss:
            continue
        f = u32(bss[BSS_FREQUENCY])
        level = struct.unpack("i", bss[BSS_SIGNAL_MBM][:4])[0] / 100 if BSS_SIGNAL_MBM in bss else -100.0
        prim, width, cov = coverage(f, bss.get(BSS_BEACON_IES) or bss.get(BSS_INFORMATION_ELEMENTS) or b"")
        nets.append((prim, width, cov, level))
    out, scored = [], []
    for ch in candidates:
        flags = table.get(mhz_of(ch))
        if flags is None or flags:
            out.append("channel %d: not a candidate (%s in the radio's table)" % (
                ch, "absent" if flags is None else " ".join(flags)))
            continue
        over = sorted([n for n in nets if ch in n[2]], key=lambda n: -n[3])
        if not over:
            out.append("channel %d: no other network covers it" % ch)
        else:
            out.append("channel %d: covered by %d network%s: %s" % (ch, len(over), "s" if len(over) > 1 else "", "; ".join(
                "%s, primary %d, %d MHz, %.0f dBm" % ("its primary" if n[0] == ch else "inside its block", n[0], n[1],
                                                      n[3]) for n in over)))
        scored.append((0 if not over else 1, max((n[3] for n in over), default=-200), len(over), -ch))
    if not scored:
        out.append("chosen: none (no candidate channel the radio may serve on)")
        return out, None
    best = min(scored)
    if best[0] == 0:
        out.append("chosen: channel %d (no other network covers it; the highest free channel first)" % -best[3])
    else:
        out.append("chosen: channel %d (every candidate is covered; here the strongest overlapping network is the "
                   "weakest, %.0f dBm, %d network%s)" % (-best[3], best[1], best[2], "s" if best[2] > 1 else ""))
    return out, -best[3]


def occupancy(sock, fam, ifname, candidates, max_age_ms=60000):
    idx = socket.if_nametoindex(ifname)
    bsses = [dict(attrs(dict(attrs(m)).get(ATTR_BSS, b"")))
             for m in talk(sock, fam, CMD_GET_SCAN, attr(ATTR_IFINDEX, struct.pack("I", idx)), dump=True)]
    lines, _ = occupancy_lines(bsses, candidates, channel_table(sock, fam, ifname), max_age_ms)
    print("\n".join(lines))
    return 0


def trigger_scan(sock, fam, ifname):
    """ask the kernel for a scan directly (for a radio NetworkManager does not manage)"""
    try:
        talk(sock, fam, CMD_TRIGGER_SCAN, attr(ATTR_IFINDEX, struct.pack("I", socket.if_nametoindex(ifname))))
    except Exception:
        pass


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


def scan(sock, fam, ifname, bssid, n, freq=None):
    import subprocess
    import statistics
    import time
    want = bytes.fromhex(bssid.replace(":", "").lower())
    idx = socket.if_nametoindex(ifname)
    seen = []
    for i in range(n):
        if i or not seen:
            r = subprocess.run(["nmcli", "device", "wifi", "rescan", "ifname", ifname], capture_output=True)
            if r.returncode != 0:
                trigger_scan(sock, fam, ifname)
            time.sleep(4)
        for m in talk(sock, fam, CMD_GET_SCAN, attr(ATTR_IFINDEX, struct.pack("I", idx)), dump=True):
            bss = dict(attrs(dict(attrs(m)).get(ATTR_BSS, b"")))
            if bss.get(BSS_BSSID, b"")[:6] == want and BSS_SIGNAL_MBM in bss:
                age = u32(bss[BSS_SEEN_MS_AGO]) if BSS_SEEN_MS_AGO in bss else -1
                level = struct.unpack("i", bss[BSS_SIGNAL_MBM][:4])[0] / 100
                at = u32(bss[BSS_FREQUENCY])
                if freq and at != freq:
                    # the same BSSID on another channel: an entry left from an earlier run of the access point
                    print("reading %d: not counted: the access point's entry at %d MHz, not %d (seen %d ms ago)" % (
                        i + 1, at, freq, age))
                    continue
                seen.append(level)
                print("reading %d: the access point at %d MHz, %.0f dBm (seen %d ms ago)" % (i + 1, at, level, age))
    if not seen:
        print("the access point is in none of %d scans of %s%s" % (n, ifname, (" at %d MHz" % freq) if freq else ""))
        return 1
    print("the access point's beacons: median %.0f dBm, lowest %.0f, highest %.0f over %d readings" % (
        statistics.median(seen), min(seen), max(seen), len(seen)))
    return 0


# element ids and fields, include/linux/ieee80211.h, ieee80211-ht.h and ieee80211-he.h of Linux v7.3.4
EID_SUPP_RATES, EID_DS_PARAMS, EID_ERP_INFO, EID_EXT_SUPP_RATES, EID_HT_OPERATION = 1, 3, 42, 50, 61
EID_VHT_OPERATION, EID_EXTENSION, EID_EXT_HE_OPERATION = 192, 255, 36
BSS_CAPABILITY, BSS_INFORMATION_ELEMENTS, BSS_STATUS, BSS_BEACON_IES = 5, 6, 9, 11
EID_BSS_LOAD, EID_EXT_HE_CAPABILITY, EID_EXT_HE_SPR = 11, 35, 39
SELECTORS = {127: "HT PHY", 126: "VHT PHY", 123: "SAE hash-to-element only", 122: "HE PHY", 121: "EHT PHY"}
HT_PROTECTION = {0: "none", 1: "nonmember", 2: "20 MHz", 3: "non-HT mixed"}


def elements_list(ies):
    out, i = [], 0
    while i + 2 <= len(ies):
        eid, n = ies[i], ies[i + 1]
        out.append((eid, ies[i + 2:i + 2 + n]))
        i += 2 + n
    return out


def element_lines(cap, ies):
    """What a peer's beacon or probe response says about rates and protection, in words (no address, no name)."""
    lines = []
    if cap is not None:
        lines.append("capability: short preamble %s, short slot time %s" % (
            "yes" if cap & (1 << 5) else "no", "yes" if cap & (1 << 10) else "no"))
    rates = []
    for eid, body in elements_list(ies):
        if eid in (EID_SUPP_RATES, EID_EXT_SUPP_RATES):
            for b in body:
                v = b & 0x7f
                if b & 0x80 and v in SELECTORS:
                    rates.append("selector %s" % SELECTORS[v])
                else:
                    rates.append("%g%s" % (v / 2, " (basic)" if b & 0x80 else ""))
        elif eid == EID_DS_PARAMS and body:
            lines.append("DS parameter set: channel %d" % body[0])
        elif eid == EID_ERP_INFO and body:
            e = body[0]
            lines.append("ERP: NonERP_Present %d, Use_Protection %d, Barker_Preamble_Mode %d" % (
                e & 1, (e >> 1) & 1, (e >> 2) & 1))
        elif eid == EID_HT_OPERATION and len(body) >= 4:
            mode = struct.unpack("<H", body[2:4])[0]
            lines.append("HT operation: primary channel %d, secondary offset %d, any width %d, RIFS %d; "
                         "HT protection %d (%s), non-greenfield HT stations present %d, OBSS non-HT stations "
                         "present %d" % (body[0], body[1] & 3, (body[1] >> 2) & 1, (body[1] >> 3) & 1, mode & 3,
                                         HT_PROTECTION[mode & 3], (mode >> 2) & 1, (mode >> 4) & 1))
        elif eid == EID_BSS_LOAD and len(body) >= 3:
            lines.append("BSS load: %d stations, channel utilization %d of 255" % (
                struct.unpack("<H", body[0:2])[0], body[2]))
        elif eid == EID_EXTENSION and body and body[0] == EID_EXT_HE_CAPABILITY:
            lines.append("HE capabilities present")
        elif eid == EID_EXTENSION and body and body[0] == EID_EXT_HE_SPR and len(body) >= 2:
            c = body[1]
            extra = ""
            if c & 0x04 and len(body) >= 3:
                extra = ", non-SRG OBSS PD max offset %d" % body[2]
            lines.append("spatial reuse: PSR disallowed %d, non-SRG OBSS PD SR disallowed %d, non-SRG offset present "
                         "%d, SRG information present %d, HESIGA SR value 15 allowed %d%s" % (
                             c & 1, (c >> 1) & 1, (c >> 2) & 1, (c >> 3) & 1, (c >> 4) & 1, extra))
        elif eid == 221 and len(body) >= 7 and body[:4] == b"\x00\x50\xf2\x02" and body[4] in (0, 1):
            # WMM information (subtype 0) or parameter (subtype 1) element; an access point's QoS Info: bit 7
            # U-APSD, bits 0-3 the parameter set count (WMM specification 2.2.1; hostapd src/ap/wmm.c:122-126)
            q = body[6]
            lines.append("WMM %s element: QoS Info 0x%02x (U-APSD %d, parameter set count %d)" % (
                "parameter" if body[4] == 1 else "information", q, q >> 7, q & 0xf))
        elif eid == EID_VHT_OPERATION and len(body) >= 3:
            lines.append("VHT operation: channel width %d, centre segments %d and %d" % (body[0], body[1], body[2]))
        elif eid == EID_EXTENSION and body and body[0] == EID_EXT_HE_OPERATION and len(body) >= 7:
            params = struct.unpack("<I", body[1:5])[0]
            rts = (params & 0x3ff0) >> 4
            lines.append("HE operation: default PE duration %d, TWT required %d, TXOP duration RTS threshold %s, "
                         "VHT operation info present %d, co-hosted BSS %d, ER SU disable %d, BSS colour %d%s, "
                         "basic HE-MCS and NSS set 0x%04x" % (
                             params & 7, (params >> 3) & 1, "off (1023)" if rts == 1023 else "%d (x32 us)" % rts,
                             (params >> 14) & 1, (params >> 15) & 1, (params >> 16) & 1, (params >> 24) & 0x3f,
                             " (disabled)" if params >> 31 else "", struct.unpack("<H", body[5:7])[0]))
    if rates:
        lines.insert(1 if cap is not None else 0, "rates: %s" % ", ".join(rates))
    return lines


def elements(sock, fam, ifname, bssid, freq=None):
    """Read-only: the entries already in IFACE's scan results (NL80211_CMD_GET_SCAN, a dump: no scan is started)."""
    want = bytes.fromhex(bssid.replace(":", "").lower())
    idx = socket.if_nametoindex(ifname)
    found = 0
    for m in talk(sock, fam, CMD_GET_SCAN, attr(ATTR_IFINDEX, struct.pack("I", idx)), dump=True):
        bss = dict(attrs(dict(attrs(m)).get(ATTR_BSS, b"")))
        if bss.get(BSS_BSSID, b"")[:6] != want:
            continue
        at = u32(bss[BSS_FREQUENCY]) if BSS_FREQUENCY in bss else 0
        if freq and at != freq:
            continue
        found += 1
        age = u32(bss[BSS_SEEN_MS_AGO]) if BSS_SEEN_MS_AGO in bss else -1
        cap = struct.unpack("<H", bss[BSS_CAPABILITY][:2])[0] if BSS_CAPABILITY in bss else None
        state = "this interface's own peer" if BSS_STATUS in bss else "not joined"
        for label, key in (("beacon", BSS_BEACON_IES), ("last frame (beacon or probe response)",
                                                         BSS_INFORMATION_ELEMENTS)):
            if key not in bss:
                continue
            print("the access point at %d MHz (%s, seen %d ms ago), %s:" % (at, state, age, label))
            for line in element_lines(cap, bss[key]):
                print("   " + line)
    if not found:
        print("the access point is not in %s's scan results%s (nothing was scanned: this reads what the kernel "
              "already holds)" % (ifname, (" at %d MHz" % freq) if freq else ""))
        return 1
    return 0


def elements_all(sock, fam, ifname, freqs=()):
    """Read-only: every network in IFACE's scan results (a dump; nothing is scanned), numbered in the kernel's order,
    never named: frequency, level, age and the decoded elements of its beacon (or last frame)."""
    idx = socket.if_nametoindex(ifname)
    n = 0
    for m in talk(sock, fam, CMD_GET_SCAN, attr(ATTR_IFINDEX, struct.pack("I", idx)), dump=True):
        bss = dict(attrs(dict(attrs(m)).get(ATTR_BSS, b"")))
        at = u32(bss[BSS_FREQUENCY]) if BSS_FREQUENCY in bss else 0
        if freqs and at not in freqs:
            continue
        n += 1
        level = struct.unpack("i", bss[BSS_SIGNAL_MBM][:4])[0] / 100 if BSS_SIGNAL_MBM in bss else None
        age = u32(bss[BSS_SEEN_MS_AGO]) if BSS_SEEN_MS_AGO in bss else -1
        cap = struct.unpack("<H", bss[BSS_CAPABILITY][:2])[0] if BSS_CAPABILITY in bss else None
        ies = bss.get(BSS_BEACON_IES) or bss.get(BSS_INFORMATION_ELEMENTS) or b""
        print("network %d at %d MHz, %s, seen %d ms ago%s:" % (
            n, at, "%.0f dBm" % level if level is not None else "level unknown", age,
            " (this interface's own peer)" if BSS_STATUS in bss else ""))
        for line in element_lines(cap, ies):
            print("   " + line)
    if not n:
        print("no network in %s's scan results%s (nothing was scanned: this reads what the kernel already holds)" % (
            ifname, (" at %s MHz" % ", ".join(str(f) for f in freqs)) if freqs else ""))
        return 1
    return 0


def ssid_seen(sock, fam, ifname, ssid, max_age_ms=25000):
    """Read-only, for a watcher: the entries of one network (matched by SSID, never printed) in IFACE's scan results
    with their frequency, level and age, and how many entries of any network are fresh (the watcher's liveness)."""
    want = ssid.encode()
    idx = socket.if_nametoindex(ifname)
    fresh = 0
    for m in talk(sock, fam, CMD_GET_SCAN, attr(ATTR_IFINDEX, struct.pack("I", idx)), dump=True):
        bss = dict(attrs(dict(attrs(m)).get(ATTR_BSS, b"")))
        age = u32(bss[BSS_SEEN_MS_AGO]) if BSS_SEEN_MS_AGO in bss else None
        if age is not None and age <= max_age_ms:
            fresh += 1
        ies = bss.get(BSS_INFORMATION_ELEMENTS) or bss.get(BSS_BEACON_IES) or b""
        if any(eid == 0 and body == want for eid, body in elements_list(ies)):
            level = struct.unpack("i", bss[BSS_SIGNAL_MBM][:4])[0] / 100 if BSS_SIGNAL_MBM in bss else None
            print("match at %d MHz, %s dBm, age %s ms" % (
                u32(bss[BSS_FREQUENCY]) if BSS_FREQUENCY in bss else 0,
                "%.0f" % level if level is not None else "?", age if age is not None else "?"))
    print("fresh entries of any network: %d (age under %d ms)" % (fresh, max_age_ms))
    return 0


ATTR_SCAN_FREQUENCIES, ATTR_SCAN_FLAGS, SCAN_FLAG_FLUSH = 44, 158, 1 << 1
CMD_NEW_SCAN_RESULTS, CMD_SCAN_ABORTED = 34, 35
BSS_TSF, BSS_BEACON_TSF, BSS_PRESP_DATA, BSS_LAST_SEEN_BOOTTIME = 3, 13, 14, 15
CTRL_ATTR_MCAST_GROUPS, CTRL_ATTR_MCAST_GRP_NAME, CTRL_ATTR_MCAST_GRP_ID = 7, 1, 2
SOL_NETLINK, NETLINK_ADD_MEMBERSHIP = 270, 1


def scan_group(sock):
    """the id of nl80211's "scan" multicast group (where NEW_SCAN_RESULTS and SCAN_ABORTED are sent)"""
    for m in talk(sock, GENL_ID_CTRL, CTRL_CMD_GETFAMILY, attr(CTRL_ATTR_FAMILY_NAME, b"nl80211\0")):
        for t, d in attrs(m):
            if t == CTRL_ATTR_MCAST_GROUPS:
                for _, g in attrs(d):
                    gd = dict(attrs(g))
                    if gd.get(CTRL_ATTR_MCAST_GRP_NAME, b"").rstrip(b"\0") == b"scan":
                        return u32(gd[CTRL_ATTR_MCAST_GRP_ID])
    return None


def listen_judge(bsses, ssid, freq, control, t0_ns):
    """BSS attribute dicts of a flushed listening scan -> the listener's lines (no name, no address).
    Heard in this scan: last seen (CLOCK_BOOTTIME) at or after the scan's start; with no boot time, an age under the
    scan's own duration. From a beacon unless the entry's data came from a probe answer (NL80211_BSS_PRESP_DATA)."""
    want = ssid.encode()
    now_ns = time.clock_gettime_ns(time.CLOCK_BOOTTIME)
    test, other, ctl = [], [], 0
    for bss in bsses:
        f = u32(bss[BSS_FREQUENCY]) if BSS_FREQUENCY in bss else 0
        if BSS_LAST_SEEN_BOOTTIME in bss:
            seen_ns = struct.unpack("Q", bss[BSS_LAST_SEEN_BOOTTIME][:8])[0]
            now = seen_ns >= t0_ns
            after = (seen_ns - t0_ns) / 1e6
        else:
            age = u32(bss[BSS_SEEN_MS_AGO]) if BSS_SEEN_MS_AGO in bss else None
            now = age is not None and age * 1e6 <= now_ns - t0_ns
            after = None
        if not now:
            continue
        if f == control:
            ctl += 1
        ies = bss.get(BSS_INFORMATION_ELEMENTS) or bss.get(BSS_BEACON_IES) or b""
        if not any(eid == 0 and body == want for eid, body in elements_list(ies)):
            continue
        level = "%.0f" % (struct.unpack("i", bss[BSS_SIGNAL_MBM][:4])[0] / 100) if BSS_SIGNAL_MBM in bss else "?"
        kind = "a probe answer" if BSS_PRESP_DATA in bss else "a beacon"
        if BSS_PRESP_DATA in bss and BSS_BEACON_IES in bss:
            kind = "a probe answer (a beacon heard before)"
        line = "%s dBm, from %s%s" % (level, kind, ", last seen %d ms after the start" % after if after is not None else "")
        (test if f == freq else other).append((f, line))
    out = []
    if test:
        out.append("test %d MHz: heard in this scan (%s)" % (freq, test[0][1]))
    else:
        out.append("test %d MHz: not heard in this scan" % freq)
    for f, line in other:
        out.append("the network heard at another frequency: %d MHz (%s)" % (f, line))
    out.append("control %d MHz: %d networks heard in this scan" % (control, ctl))
    if test:
        out.append("verdict: heard")
    elif ctl:
        out.append("verdict: not heard (listener alive: %d networks on the control frequency)" % ctl)
    else:
        out.append("verdict: no verdict (the control frequency heard nothing)")
    return out


def listen(sock, fam, ifname, ssid, freq, control, busy_wait=15.0, timeout=12.0):
    """A flushed scan that only listens (no SSID, so no probe request is sent), on the test frequency and one control
    frequency, retried while the device is busy (another scan, NetworkManager's included); then the result read from
    the kernel's list. Needs CAP_NET_ADMIN. Row 1019, continuation 20: the reference watcher."""
    idx = socket.if_nametoindex(ifname)
    gid = scan_group(sock)
    ev = socket.socket(socket.AF_NETLINK, socket.SOCK_RAW, NETLINK_GENERIC)
    ev.bind((0, 0))
    if gid is None:
        print("verdict: no verdict (nl80211 offers no scan group)")
        return 3
    ev.setsockopt(SOL_NETLINK, NETLINK_ADD_MEMBERSHIP, gid)
    freqs = attr(1, struct.pack("I", freq)) + attr(2, struct.pack("I", control))
    req = attr(ATTR_IFINDEX, struct.pack("I", idx)) + attr(ATTR_SCAN_FREQUENCIES, freqs) + \
        attr(ATTR_SCAN_FLAGS, struct.pack("I", SCAN_FLAG_FLUSH))
    t_try, tries = time.monotonic(), 0
    while True:
        t0_ns = time.clock_gettime_ns(time.CLOCK_BOOTTIME)
        try:
            talk(sock, fam, CMD_TRIGGER_SCAN, req)
            break
        except OSError as e:
            if e.errno != errno.EBUSY or time.monotonic() - t_try > busy_wait:
                print("verdict: no verdict (the scan could not start: %s%s)" % (
                    e.strerror, ", busy for %.0f s" % busy_wait if e.errno == errno.EBUSY else ""))
                return 3
            tries += 1
            time.sleep(0.5)
    t_start = time.monotonic()
    ev.settimeout(timeout)
    result = None
    try:
        while result is None:
            data = ev.recv(1 << 16)
            i = 0
            while i + 20 <= len(data):
                n = struct.unpack_from("I", data, i)[0]
                cmd = data[i + 16]
                a = dict(attrs(data[i + 20:i + n]))
                if cmd in (CMD_NEW_SCAN_RESULTS, CMD_SCAN_ABORTED) and ATTR_IFINDEX in a and u32(a[ATTR_IFINDEX]) == idx:
                    result = cmd
                i += (n + 3) & ~3
    except socket.timeout:
        print("verdict: no verdict (no scan result within %.0f s)" % timeout)
        return 3
    ms = (time.monotonic() - t_start) * 1000
    print("listen: passive and flushed on %d and %d MHz; started after %d busy retries; %s in %.0f ms" % (
        freq, control, tries, "results" if result == CMD_NEW_SCAN_RESULTS else "aborted", ms))
    if result == CMD_SCAN_ABORTED:
        print("verdict: no verdict (the scan was aborted)")
        return 3
    bsses = [dict(attrs(dict(attrs(m)).get(ATTR_BSS, b"")))
             for m in talk(sock, fam, CMD_GET_SCAN, attr(ATTR_IFINDEX, struct.pack("I", idx)), dump=True)]
    print("\n".join(listen_judge(bsses, ssid, freq, control, t0_ns)))
    return 0


CHAN_WIDTH = ["20 MHz without HT", "20 MHz", "40 MHz", "80 MHz", "80+80 MHz", "160 MHz", "5 MHz", "10 MHz", "1 MHz",
              "2 MHz", "4 MHz", "8 MHz", "16 MHz", "320 MHz"]
ATTR_CHANNEL_WIDTH, ATTR_CENTER_FREQ1, ATTR_CENTER_FREQ2 = 159, 160, 161


def iface_info(sock, fam, ifname):
    """Read-only: the interface's own operating channel as the kernel holds it (NL80211_CMD_GET_INTERFACE): the
    frequency, the channel width and the centre frequencies; for the card while it serves as access point."""
    ifs = talk(sock, fam, CMD_GET_INTERFACE, attr(ATTR_IFINDEX, struct.pack("I", socket.if_nametoindex(ifname))))
    a = dict(attrs(ifs[0])) if ifs else {}
    if ATTR_WIPHY_FREQ not in a:
        print("%s: no operating channel (not serving or not connected)" % ifname)
        return 1
    w = u32(a[ATTR_CHANNEL_WIDTH]) if ATTR_CHANNEL_WIDTH in a else None
    print("%s: %d MHz, width %s, centre %s%s" % (
        ifname, u32(a[ATTR_WIPHY_FREQ]), CHAN_WIDTH[w] if w is not None and w < len(CHAN_WIDTH) else w,
        "%d MHz" % u32(a[ATTR_CENTER_FREQ1]) if ATTR_CENTER_FREQ1 in a else "?",
        (", second centre %d MHz" % u32(a[ATTR_CENTER_FREQ2])) if ATTR_CENTER_FREQ2 in a and u32(a[ATTR_CENTER_FREQ2])
        else ""))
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


CMD_GET_SURVEY, ATTR_SURVEY_INFO, ATTR_WIPHY_FREQ = 50, 84, 38
# struct nl80211_survey_info members (include/uapi/linux/nl80211.h, v7.3.4; printed by compiling against it)
SURVEY = {1: "freq", 3: "in_use", 4: "time", 5: "busy", 6: "ext_busy", 7: "rx", 8: "tx", 9: "scan", 11: "bss_rx"}
SURVEY_TIMES = ("time", "busy", "ext_busy", "rx", "tx", "scan", "bss_rx")


def survey_rows(sock, fam, ifname):
    idx = socket.if_nametoindex(ifname)
    rows = []
    for m in talk(sock, fam, CMD_GET_SURVEY, attr(ATTR_IFINDEX, struct.pack("I", idx)), dump=True):
        for t, d in attrs(m):
            if t != ATTR_SURVEY_INFO:
                continue
            row = {}
            for st, sd in attrs(d):
                name = SURVEY.get(st)
                if name == "freq":
                    row[name] = u32(sd)
                elif name == "in_use":
                    row[name] = True
                elif name:
                    row[name] = struct.unpack("<Q", sd[:8])[0] if len(sd) >= 8 else u32(sd)
            if "freq" in row:
                rows.append(row)
    return rows


def link_freq(sock, fam, ifname):
    ifs = talk(sock, fam, CMD_GET_INTERFACE, attr(ATTR_IFINDEX, struct.pack("I", socket.if_nametoindex(ifname))))
    a = dict(attrs(ifs[0])) if ifs else {}
    return u32(a[ATTR_WIPHY_FREQ]) if ATTR_WIPHY_FREQ in a else None


def survey(sock, fam, ifname, seconds=None, every=1.0):
    if not seconds:
        rows = survey_rows(sock, fam, ifname)
        if not rows:
            print("%s: the driver gives no survey" % ifname)
        for r in rows:
            print("%d MHz%s: %s" % (r["freq"], " (in use)" if r.get("in_use") else "", ", ".join(
                "%s %d ms" % (k, r[k]) for k in SURVEY_TIMES if k in r) or "no times"))
        return 0
    freq = link_freq(sock, fam, ifname)
    print("# survey of %s every %.1f s for %d s; the channel followed: %s" % (
        ifname, every, seconds, "%d MHz (the interface's own)" % freq if freq else "the one marked in use"))
    prev, per_s, n, moved = None, [], 0, False
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        rows = survey_rows(sock, fam, ifname)
        row = next((r for r in rows if freq and r["freq"] == freq), None) or next(
            (r for r in rows if r.get("in_use")), None)
        now = time.time()
        if row is None:
            print("sample %.3f: no survey row for the channel" % now)
        elif prev is not None and prev["freq"] == row["freq"]:
            dt = max(now - prev["at"], 1e-3)
            inc = {k: row[k] - prev[k] for k in SURVEY_TIMES if k in row and k in prev}
            print("sample %.3f: %d MHz %s" % (now, row["freq"], ", ".join("%s +%d ms" % kv for kv in inc.items())))
            if "busy" in inc:
                per_s.append((now, inc["busy"] / dt))
            moved = moved or inc.get("time", 0) > 0
        else:
            print("sample %.3f: %d MHz (first reading)" % (now, row["freq"]))
        if row is not None:
            prev = dict(row, at=now)
        n += 1
        time.sleep(every)
    if not per_s:
        print("busy time per second: not offered by this driver on this channel")
        return 0
    if not any(v for _, v in per_s) and not moved:
        print("busy time per second: the radio's counters did not move during the run (its active time stayed the "
              "same): this driver does not update the survey of the channel in use, so the run shows nothing either "
              "way")
        return 0
    vals = sorted(v for _, v in per_s)
    idle = vals[len(vals) // 2]
    high = [(t, v) for t, v in per_s if v > idle + 20]
    print("busy time per second: idle level %.0f ms/s (median of %d), highest %.0f ms/s; above the idle level by more "
          "than 20 ms/s at %d second(s)%s" % (idle, len(vals), vals[-1], len(high),
                                              ": " + ", ".join("%.3f (+%.0f)" % (t, v - idle) for t, v in high)
                                              if high else ""))
    return 0


def main(argv):
    if argv[1:2] == ["set-antenna"] and len(argv) == 4:
        sock = socket.socket(socket.AF_NETLINK, socket.SOCK_RAW, NETLINK_GENERIC)
        sock.bind((0, 0))
        return set_antenna(sock, family(sock), argv[2], int(argv[3], 0))
    if argv[1:2] == ["channels"] and len(argv) == 3:
        sock = socket.socket(socket.AF_NETLINK, socket.SOCK_RAW, NETLINK_GENERIC)
        sock.bind((0, 0))
        return channels(sock, family(sock), argv[2])
    if argv[1:2] == ["survey"] and len(argv) >= 3:
        sock = socket.socket(socket.AF_NETLINK, socket.SOCK_RAW, NETLINK_GENERIC)
        sock.bind((0, 0))
        return survey(sock, family(sock), argv[2], int(argv[3]) if len(argv) > 3 else None,
                      float(argv[4]) if len(argv) > 4 else 1.0)
    if argv[1:2] == ["elements-all"] and len(argv) >= 3:
        sock = socket.socket(socket.AF_NETLINK, socket.SOCK_RAW, NETLINK_GENERIC)
        sock.bind((0, 0))
        return elements_all(sock, family(sock), argv[2], tuple(int(f) for f in argv[3:]))
    if argv[1:2] == ["occupancy"] and len(argv) >= 3:
        sock = socket.socket(socket.AF_NETLINK, socket.SOCK_RAW, NETLINK_GENERIC)
        sock.bind((0, 0))
        cands = [int(c) for c in argv[3:]] or [36, 40, 44, 48, 149, 153, 157, 161, 165]
        return occupancy(sock, family(sock), argv[2], cands)
    if argv[1:2] == ["listen"] and len(argv) >= 6:
        sock = socket.socket(socket.AF_NETLINK, socket.SOCK_RAW, NETLINK_GENERIC)
        sock.bind((0, 0))
        return listen(sock, family(sock), argv[2], argv[3], int(argv[4]), int(argv[5]),
                      float(argv[6]) if len(argv) > 6 else 15.0)
    if argv[1:2] == ["ssid-seen"] and len(argv) >= 4:
        sock = socket.socket(socket.AF_NETLINK, socket.SOCK_RAW, NETLINK_GENERIC)
        sock.bind((0, 0))
        return ssid_seen(sock, family(sock), argv[2], argv[3], int(argv[4]) if len(argv) > 4 else 25000)
    if argv[1:2] == ["iface"] and len(argv) == 3:
        sock = socket.socket(socket.AF_NETLINK, socket.SOCK_RAW, NETLINK_GENERIC)
        sock.bind((0, 0))
        return iface_info(sock, family(sock), argv[2])
    if argv[1:2] == ["elements"] and len(argv) >= 4:
        sock = socket.socket(socket.AF_NETLINK, socket.SOCK_RAW, NETLINK_GENERIC)
        sock.bind((0, 0))
        return elements(sock, family(sock), argv[2], argv[3], int(argv[4]) if len(argv) > 4 else None)
    if argv[1:2] == ["scan"] and len(argv) >= 4:
        sock = socket.socket(socket.AF_NETLINK, socket.SOCK_RAW, NETLINK_GENERIC)
        sock.bind((0, 0))
        return scan(sock, family(sock), argv[2], argv[3], int(argv[4]) if len(argv) > 4 else 10,
                    int(argv[5]) if len(argv) > 5 else None)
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
