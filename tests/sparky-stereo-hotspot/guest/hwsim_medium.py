#!/usr/bin/env python3
"""A radio medium for mac80211_hwsim (the role wmediumd plays), for the kit's red and green runs in a guest.

  hwsim_medium.py pass                       deliver every frame to every other radio; unicast frames are acked
  hwsim_medium.py drop-auth RADIO [PROB [FREQ,...]]
                                             the same, except authentication frames sent by RADIO (its hwsim
                                             identity, the 42:... address) are dropped with probability PROB (1.0)
                                             and reported as not acknowledged, as the station's card saw them; with
                                             FREQ (MHz, comma separated) only frames sent on those frequencies
                                             (row 1016: the card's replies lost on one channel and heard on another)
  hwsim_medium.py drop RADIO KINDS [PROB]    the same for every kind in KINDS (comma separated): beacon, probe-resp,
                                             auth, assoc-req, assoc-resp (with reassoc-resp), eapol (a data frame
                                             carrying 802.1X, LLC/SNAP type 0x888e), data (any other data frame);
                                             each stops a peer at a known step of its join (row 1019, continuation 4)
Copied from row 1019's kit (lane mt7922-linux-side-1019, kit/guest/hwsim_medium.py); row 1016 added FREQ.
Counts go to standard output once a second when they change (frames seen, delivered, authentication frames dropped).

Protocol (drivers/net/wireless/virtual/mac80211_hwsim_main.c of Linux v7.3.4, constants from mac80211_hwsim.h):
HWSIM_CMD_REGISTER makes the kernel hand every transmitted frame to this socket as HWSIM_CMD_FRAME (transmitter
identity, frame, flags, rate tries, cookie, frequency); HWSIM_CMD_FRAME back delivers a copy to a receiver radio
(off-channel copies are dropped by the kernel, hwsim_cloned_frame_received_nl()); HWSIM_CMD_TX_INFO_FRAME reports
the transmit status, where HWSIM_TX_STAT_ACK gives IEEE80211_TX_STAT_ACK (hwsim_tx_info_frame_received_nl()).
"""
import random
import socket
import struct
import sys
import time

NETLINK_GENERIC = 16
GENL_ID_CTRL = 16
CTRL_CMD_GETFAMILY = 3
CTRL_ATTR_FAMILY_ID = 1
CTRL_ATTR_FAMILY_NAME = 2
NLM_F_REQUEST, NLM_F_ACK = 1, 4
NLMSG_ERROR = 2

CMD_REGISTER, CMD_FRAME, CMD_TX_INFO_FRAME = 1, 2, 3
A_RECEIVER, A_TRANSMITTER, A_FRAME, A_FLAGS, A_RX_RATE, A_SIGNAL, A_TX_INFO, A_COOKIE = 1, 2, 3, 4, 5, 6, 7, 8
A_FREQ = 19
TX_CTL_NO_ACK, TX_STAT_ACK = 2, 4
SIGNAL = -50


def attr(t, data):
    n = 4 + len(data)
    return struct.pack("HH", n, t) + data + b"\0" * ((4 - n % 4) % 4)


def attrs(buf):
    out = {}
    i = 0
    while i + 4 <= len(buf):
        n, t = struct.unpack_from("HH", buf, i)
        if n < 4:
            break
        out[t & 0x3FFF] = buf[i + 4:i + n]
        i += (n + 3) & ~3
    return out


class Genl:
    def __init__(self):
        self.s = socket.socket(socket.AF_NETLINK, socket.SOCK_RAW, NETLINK_GENERIC)
        self.s.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 1 << 22)
        self.s.bind((0, 0))
        self.seq = 0
        self.fam = self.family(b"MAC80211_HWSIM")

    def send(self, ftype, cmd, payload, ack=False):
        self.seq += 1
        body = struct.pack("BBH", cmd, 1, 0) + payload
        flags = NLM_F_REQUEST | (NLM_F_ACK if ack else 0)
        self.s.send(struct.pack("IHHII", 16 + len(body), ftype, flags, self.seq, 0) + body)

    def family(self, name):
        self.send(GENL_ID_CTRL, CTRL_CMD_GETFAMILY, attr(CTRL_ATTR_FAMILY_NAME, name + b"\0"))
        while True:
            for t, payload in self.messages():
                if t == GENL_ID_CTRL:
                    a = attrs(payload[4:])
                    if CTRL_ATTR_FAMILY_ID in a:
                        return struct.unpack("H", a[CTRL_ATTR_FAMILY_ID][:2])[0]
                if t == NLMSG_ERROR and struct.unpack_from("i", payload)[0]:
                    sys.exit("hwsim_medium: no MAC80211_HWSIM family (is mac80211_hwsim loaded?)")

    def messages(self):
        data = self.s.recv(1 << 20)
        i = 0
        while i + 16 <= len(data):
            n, t, _f, _seq, _pid = struct.unpack_from("IHHII", data, i)
            yield t, data[i + 16:i + n]
            i += (n + 3) & ~3


KINDS = ("beacon", "probe-resp", "auth", "assoc-req", "assoc-resp", "eapol", "data")


def kind_of(frame):
    """the frame's kind in the words of the drop rules (IEEE 802.11-2020 9.2.4.1.3, Table 9-1; 802.1X over LLC/SNAP)"""
    fc = frame[0]
    ftype, sub = (fc >> 2) & 3, fc >> 4
    if ftype == 0:
        return {8: "beacon", 5: "probe-resp", 11: "auth", 0: "assoc-req", 2: "assoc-req", 1: "assoc-resp",
                3: "assoc-resp"}.get(sub, "mgmt")
    if ftype == 2:
        hdr = 24 + (6 if (frame[1] & 3) == 3 else 0) + (2 if sub & 8 else 0)
        if frame[hdr:hdr + 8] == b"\xaa\xaa\x03\x00\x00\x00\x88\x8e":
            return "eapol"
        return "data"
    return "ctrl"


def main(argv):
    mode = argv[1] if len(argv) > 1 else "pass"
    drop_radio, prob, kinds, freqs = None, 1.0, set(), set()
    if mode == "drop-auth":
        drop_radio = bytes.fromhex(argv[2].replace(":", ""))
        prob = float(argv[3]) if len(argv) > 3 else 1.0
        kinds = {"auth"}
        freqs = {int(f) for f in argv[4].split(",")} if len(argv) > 4 else set()
    elif mode == "drop" and len(argv) > 3:
        drop_radio = bytes.fromhex(argv[2].replace(":", ""))
        kinds = set(argv[3].split(","))
        if not kinds <= set(KINDS):
            sys.exit("hwsim_medium: unknown kind in %s (known: %s)" % (argv[3], ", ".join(KINDS)))
        prob = float(argv[4]) if len(argv) > 4 else 1.0
    elif mode != "pass":
        sys.exit(__doc__)
    g = Genl()
    g.send(g.fam, CMD_REGISTER, b"", ack=True)
    radios = set()
    counts = {"frames": 0, "delivered": 0, "auth_from_radio": 0, "auth_dropped": 0}
    for k in sorted(kinds - {"auth"}):
        counts[k + "_from_radio"] = 0
        counts[k + "_dropped"] = 0
    last = dict(counts)
    print("hwsim_medium: registered, mode %s%s" % (mode, " radio %s kinds %s prob %.2f" % (
        argv[2], ",".join(sorted(kinds)), prob) if drop_radio else ""), flush=True)
    t_print = time.monotonic()
    while True:
        for t, payload in g.messages():
            if t == NLMSG_ERROR:
                err = struct.unpack_from("i", payload)[0]
                if err and err != -22:  # -EINVAL: a copy for a radio that is gone or off channel
                    print("hwsim_medium: kernel error %d" % err, flush=True)
                continue
            if t != g.fam or payload[0] != CMD_FRAME:
                continue
            a = attrs(payload[4:])
            src = a.get(A_TRANSMITTER)
            frame = a.get(A_FRAME, b"")
            if not src or len(frame) < 24:
                continue
            radios.add(src)
            counts["frames"] += 1
            flags = struct.unpack("I", a[A_FLAGS][:4])[0]
            tx_info = a.get(A_TX_INFO, b"\xff\x00" * 4)
            kind = kind_of(frame)
            dst = frame[4:10]
            multicast = bool(dst[0] & 1)
            dropped = False
            on_freq = not freqs or (A_FREQ in a and struct.unpack("I", a[A_FREQ][:4])[0] in freqs)
            if kind in kinds and src == drop_radio and on_freq:
                counts[kind + "_from_radio"] += 1
                if random.random() < prob:
                    dropped = True
                    counts[kind + "_dropped"] += 1
            if not dropped:
                rate = tx_info[0] if tx_info[0] < 0x80 else 0
                for r in radios | seeds(src):
                    if r == src:
                        continue
                    msg = (attr(A_RECEIVER, r) + attr(A_FRAME, frame) + attr(A_RX_RATE, struct.pack("I", rate)) +
                           attr(A_SIGNAL, struct.pack("i", SIGNAL)))
                    if A_FREQ in a:
                        msg += attr(A_FREQ, a[A_FREQ][:4])
                    g.send(g.fam, CMD_FRAME, msg)
                counts["delivered"] += 1
            acked = not dropped and not multicast and not (flags & TX_CTL_NO_ACK)
            tries = bytearray(tx_info[:8].ljust(8, b"\xff"))
            if tries[1] == 0 and tries[0] != 0xFF:
                tries[1] = 1
            g.send(g.fam, CMD_TX_INFO_FRAME,
                   attr(A_TRANSMITTER, src) + attr(A_FLAGS, struct.pack("I", flags | (TX_STAT_ACK if acked else 0))) +
                   attr(A_SIGNAL, struct.pack("i", SIGNAL)) + attr(A_TX_INFO, bytes(tries)) +
                   attr(A_COOKIE, a[A_COOKIE][:8]))
        now = time.monotonic()
        if now - t_print >= 1 and counts != last:
            print("hwsim_medium: " + ", ".join("%s %d" % kv for kv in counts.items()), flush=True)
            last, t_print = dict(counts), now


_SEEDS = {}


def seeds(src):
    """Radios that never transmitted yet: hwsim names radio N 42:00:00:00:N:00 (addresses[1] of the radio)."""
    if not _SEEDS:
        _SEEDS["all"] = {bytes([0x42, 0, 0, 0, n, 0]) for n in range(8)}
    return _SEEDS["all"]


if __name__ == "__main__":
    sys.exit(main(sys.argv))
