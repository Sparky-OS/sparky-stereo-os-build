#!/usr/bin/env python3
"""Exploration watcher for row 1016's guest: nl80211 station events on one interface, read only.

  nlwatch.py IFACE SECONDS

Joins nl80211's "mlme" multicast group and prints every NEW_STATION and DEL_STATION of IFACE with the time since start;
while a station exists, reads its flags (GET_STATION, NL80211_STA_INFO_STA_FLAGS) every 0.2 s and prints each change:
authenticated, associated, authorized. Peers are "peer 1", "peer 2" in order of appearance; no address is printed.
Numbers are those of include/uapi/linux/nl80211.h (Linux 7.3 headers, read with a parser before use).
"""
import os
import select
import socket
import struct
import sys
import time

GENL_ID_CTRL, CTRL_CMD_GETFAMILY = 16, 3
CTRL_ATTR_FAMILY_ID, CTRL_ATTR_FAMILY_NAME, CTRL_ATTR_MCAST_GROUPS = 1, 2, 7
CTRL_ATTR_MCAST_GRP_NAME, CTRL_ATTR_MCAST_GRP_ID = 1, 2
NLM_F_REQUEST, NLM_F_ACK, NLM_F_DUMP = 1, 4, 0x300
NLMSG_ERROR, NLMSG_DONE = 2, 3
SOL_NETLINK, NETLINK_ADD_MEMBERSHIP = 270, 1
CMD_GET_STATION, CMD_NEW_STATION, CMD_DEL_STATION = 17, 19, 20
ATTR_IFINDEX, ATTR_MAC, ATTR_STA_INFO = 3, 6, 21
STA_INFO_STA_FLAGS = 17
FLAG_AUTHORIZED, FLAG_AUTHENTICATED, FLAG_ASSOCIATED = 1, 5, 7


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


def messages(data):
    i = 0
    while i + 16 <= len(data):
        n, t, _f, _s, _p = struct.unpack_from("IHHII", data, i)
        yield t, data[i + 16:i + n]
        i += (n + 3) & ~3


def request(sock, ftype, cmd, payload, dump=False):
    flags = NLM_F_REQUEST | (NLM_F_DUMP if dump else NLM_F_ACK)
    body = struct.pack("BBH", cmd, 1, 0) + payload
    sock.send(struct.pack("IHHII", 16 + len(body), ftype, flags, 1, 0) + body)
    out = []
    while True:
        for t, msg in messages(sock.recv(1 << 20)):
            if t == NLMSG_ERROR:
                err = struct.unpack_from("i", msg)[0]
                if err:
                    raise OSError(-err, os.strerror(-err))
                return out
            if t == NLMSG_DONE:
                return out
            out.append(msg[4:])


def family(sock):
    fam, groups = None, {}
    for m in request(sock, GENL_ID_CTRL, CTRL_CMD_GETFAMILY, attr(CTRL_ATTR_FAMILY_NAME, b"nl80211\0")):
        for t, d in attrs(m):
            if t == CTRL_ATTR_FAMILY_ID:
                fam = struct.unpack("H", d[:2])[0]
            elif t == CTRL_ATTR_MCAST_GROUPS:
                for _n, g in attrs(d):
                    ga = dict(attrs(g))
                    groups[ga[CTRL_ATTR_MCAST_GRP_NAME].rstrip(b"\0").decode()] = struct.unpack(
                        "I", ga[CTRL_ATTR_MCAST_GRP_ID][:4])[0]
    return fam, groups


def flags_of(sock, fam, idx, mac):
    try:
        msgs = request(sock, fam, CMD_GET_STATION, attr(ATTR_IFINDEX, struct.pack("I", idx)) + attr(ATTR_MAC, mac))
    except OSError:
        return None
    for m in msgs:
        si = dict(attrs(dict(attrs(m)).get(ATTR_STA_INFO, b"")))
        if STA_INFO_STA_FLAGS in si:
            _mask, setv = struct.unpack("II", si[STA_INFO_STA_FLAGS][:8])
            return tuple(n for b, n in ((FLAG_AUTHENTICATED, "authenticated"), (FLAG_ASSOCIATED, "associated"),
                                        (FLAG_AUTHORIZED, "authorized")) if setv & (1 << b))
    return ()


def main(argv):
    ifname, seconds = argv[1], float(argv[2])
    idx = socket.if_nametoindex(ifname)
    ev = socket.socket(socket.AF_NETLINK, socket.SOCK_RAW, 16)
    ev.bind((0, 0))
    q = socket.socket(socket.AF_NETLINK, socket.SOCK_RAW, 16)
    fam, groups = family(q)
    ev.setsockopt(SOL_NETLINK, NETLINK_ADD_MEMBERSHIP, groups["mlme"])
    t0 = time.monotonic()
    peers, live = {}, {}
    print("watching %s for %g s (mlme group %d)" % (ifname, seconds, groups["mlme"]), flush=True)
    while time.monotonic() - t0 < seconds:
        r, _w, _x = select.select([ev], [], [], 0.2)
        if r:
            for t, msg in messages(ev.recv(1 << 20)):
                if t < 16 or len(msg) < 4:
                    continue
                cmd = msg[0]
                a = dict(attrs(msg[4:]))
                if ATTR_IFINDEX not in a or struct.unpack("I", a[ATTR_IFINDEX][:4])[0] != idx:
                    continue
                if cmd in (CMD_NEW_STATION, CMD_DEL_STATION) and ATTR_MAC in a:
                    mac = a[ATTR_MAC][:6]
                    n = peers.setdefault(mac, len(peers) + 1)
                    if cmd == CMD_NEW_STATION:
                        live[mac] = None
                    else:
                        live.pop(mac, None)
                    print("%7.2f s peer %d %s" % (time.monotonic() - t0, n, "NEW_STATION" if cmd == CMD_NEW_STATION
                                                    else "DEL_STATION"), flush=True)
        for mac, last in list(live.items()):
            f = flags_of(q, fam, idx, mac)
            if f is not None and f != last:
                live[mac] = f
                print("%7.2f s peer %d flags: %s" % (time.monotonic() - t0, peers[mac], ", ".join(f) or "none"),
                      flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
