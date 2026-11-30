#!/usr/bin/env python3
"""What the card thinks of the channel it is on, once a second, read only (row 1019, continuation 12).

usage: MAIN_SESSION_RUNS_THIS=1 channel-view.py --iface IF --seconds N --out FILE [--every S] [--no-mib]
                                               [--enables] [--debugfs DIR]

Meant for the card as access point on a clean channel (149) and on shared ones (44, 11): does the chip count the
channel busy while other networks transmit, and does it transmit anyway. Three sources, each the driver's own or a
place the driver never reads:

1. nl80211's survey of the channel in use (NL80211_CMD_GET_SURVEY; mt76_get_survey calls mt792x_update_channel,
   mt792x_mac.c:222-264, which adds the read-clear MIB counters to the channel's totals): busy (MT_MIB_SDR9, the
   time the chip's carrier sense held the channel busy), rx (MT_MIB_SDR37 plus the OBSS airtime,
   MT_WF_RMAC_MIB_AIRTIME14: everything received, other networks included), bss_rx (SDR37 alone: the card's own BSS),
   tx (MT_MIB_SDR36). So rx - bss_rx is other networks' airtime as the chip measured it. Milliseconds per sample.
   The survey's noise is not given: mt792x_phy_get_nf() returns 0 (mt792x_mac.c:216-219).
2. The driver's ethtool counters (mt792x_get_et_stats): tx_mpdu_attempts and tx_mpdu_success (MT_MIB_SDR14/15), the
   block-ack misses, received MPDUs; their increments per sample.
3. Unless --no-mib: three MIB words of band 0 that mt792x never reads, through mt76's debugfs register path (regidx,
   regval) as timing-read.py reads, so reading them takes nothing from the driver: 0x820ed048 (mt792x_regs.h:116
   MT_MIB_SDR16 "busy"; mt7915 names the same offset PRIMARY_CCA_BUSY_TIME, mt7915/regs.h, mmio.c:159), 0x820ed04c and
   0x820ed050 (mt7915: SECONDARY_CCA_BUSY_TIME and PRIMARY_ENERGY_DETECT_TIME, mmio.c:160-161; mt792x names neither,
   and its layout differs from mt7915's at 0x054, so these two names are leads). mt7915 adds each read into a total
   (mac.c:1759-1769): they clear on read, so each sample is the time since the previous read, in microseconds; the
   first read covers an unknown span and is not counted. The path is proved as timing-read.py proves it: MT_HW_CHIPID
   0x70010200 first and last; a wrong control refuses the MIB part ("path not proved", exit 3). regidx is put back.

4. --enables (continuation 13): the registers mt792x_mac_init_band() writes to switch the airtime and duration
   counters on (mt792x_mac.c:286-310, run once from mt7921_mac_init, mt7921/init.c:64-82), read at the start and the
   end on both hardware bands, decoded: MIB SCR1 (0x820ed004 / 0x820fd004: TXDUR_EN bit 8, RXDUR_EN bit 9,
   mt792x_regs.h:100-102), RMAC MIB_TIME0 (0x820e53c4 / 0x820f53c4) and MIB_AIRTIME0 (0x820e5380 / 0x820f5380)
   (RXTIME_EN bit 30, :253-259), and TMAC CTCR0 (0x820e40f4 / 0x820f40f4) as the witness that a write of the same
   function landed (REFTIME 0x3f in bits 5:0, bits 17 and 18 set; band 0 read 0x00cf323f on 2026-11-30). These are
   control words, not counters: reading them changes nothing. With the MIB part, two more words are read each
   second, raw, as anchors for which layout this chip's MIB follows: 0x820ed010 (mt7915's SDR0, beacon transmit
   count, mt7915/regs.h; mt792x names nothing there) and 0x820ed020 (mt7915's SDR6, channel idle count). If 0x010
   counts about 9.8 a second while the card beacons every 102.4 ms, mt7915's layout holds here, and then 0x054 (the
   driver's "tx time") is mt7915's CCK MDRDY time and 0x058 (its "rx time") the OFDM MDRDY time. mt7915 reads both
   anchors' neighbours as read-clear counters; neither is read by mt792x. The firmware's own use of them is not
   known.

Nothing is written to the chip; no module load, no restart. The output names no address and no network.
"""
import argparse
import importlib.util
import os
import socket
import statistics
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("nl80211probe", os.path.join(HERE, "nl80211probe.py"))
probe = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(probe)

CHIPID = 0x70010200
MIB = [
    (0x820ed048, "cca_primary", "MT_MIB_SDR16 busy (mt7915: primary CCA busy time)"),
    (0x820ed04c, "cca_secondary", "lead: mt7915's secondary CCA busy time"),
    (0x820ed050, "ed_primary", "lead: mt7915's primary energy-detect time"),
]
MIB_MASK = 0xffffff          # GENMASK(23, 0), as mt7915 reads each
ANCHORS = [(0x820ed010, "beacon_count_raw", "mt7915 SDR0, beacon transmit count"),
           (0x820ed020, "idle_count_raw", "mt7915 SDR6, channel idle count")]
ENABLES = [
    (0x820ed004, "MIB SCR1, band 0", ((8, "TXDUR_EN"), (9, "RXDUR_EN"))),
    (0x820e53c4, "RMAC MIB_TIME0, band 0", ((30, "RXTIME_EN"),)),
    (0x820e5380, "RMAC MIB_AIRTIME0, band 0", ((30, "RXTIME_EN"),)),
    (0x820e40f4, "TMAC CTCR0, band 0 (witness)", ((17, "INS_DDLMT_EN"), (18, "INS_DDLMT_VHT_SMPDU_EN"))),
    (0x820fd004, "MIB SCR1, band 1", ((8, "TXDUR_EN"), (9, "RXDUR_EN"))),
    (0x820f53c4, "RMAC MIB_TIME0, band 1", ((30, "RXTIME_EN"),)),
    (0x820f5380, "RMAC MIB_AIRTIME0, band 1", ((30, "RXTIME_EN"),)),
    (0x820f40f4, "TMAC CTCR0, band 1 (witness)", ((17, "INS_DDLMT_EN"), (18, "INS_DDLMT_VHT_SMPDU_EN"))),
]


def enables_lines(regs, when):
    out = []
    for addr, name, bits in ENABLES:
        v = regs.word(addr)
        flags = ", ".join("%s %d" % (b, v >> n & 1) for n, b in bits)
        extra = " (REFTIME %d)" % (v & 0x3f) if "CTCR0" in name else ""
        out.append("# enables %s: 0x%08x %-34s 0x%08x: %s%s" % (when, addr, name, v, flags, extra))
    return out
ETHTOOL = ("tx_mpdu_attempts", "tx_mpdu_success", "ba_miss_count", "rx_mpdu_cnt", "tx_retries", "tx_retry_failed")


def ethtool_stats(iface, runner=subprocess.run):
    try:
        r = runner(["ethtool", "-S", iface], capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.TimeoutExpired):
        return None
    if r.returncode:
        return None
    out = {}
    for line in r.stdout.splitlines():
        k, sep, v = line.strip().partition(":")
        if sep and k.strip() in ETHTOOL:
            try:
                out[k.strip()] = int(v.strip())
            except ValueError:
                pass
    return out


class Regs:
    """mt76's debugfs register path; put back regidx at close"""

    def __init__(self, d):
        self.idx, self.val = os.path.join(d, "regidx"), os.path.join(d, "regval")
        if not (os.path.exists(self.idx) and os.path.exists(self.val)):
            raise OSError("%s has no regidx/regval (not an mt76 radio, or debugfs not mounted)" % d)
        self.old = open(self.idx).read().strip()

    def word(self, addr):
        with open(self.idx, "w") as fh:
            fh.write("0x%x\n" % addr)
        with open(self.val) as fh:
            return int(fh.read().strip(), 0) & 0xffffffff

    def control(self):
        v = self.word(CHIPID)
        return (v & 0xffff) in (0x7922, 0x7961), v

    def close(self):
        with open(self.idx, "w") as fh:
            fh.write(self.old + "\n")


def survey_in_use(sock, fam, iface):
    freq = probe.link_freq(sock, fam, iface)
    rows = probe.survey_rows(sock, fam, iface)
    return next((r for r in rows if freq and r["freq"] == freq), None) or next((r for r in rows if r.get("in_use")),
                                                                                None)


def summarize(samples):
    lines = []
    if not samples:
        return ["# no sample"]

    def med(key):
        vals = [s[key] for s in samples if s.get(key) is not None]
        return statistics.median(vals) if vals else None

    def fmt(key, unit="ms"):
        m = med(key)
        return "%s %s" % ("%.0f" % m if m is not None else "-", unit)

    lines.append("# %d samples; medians per sample: busy %s, other networks' airtime %s, own BSS rx %s, tx %s" % (
        len(samples), fmt("busy"), fmt("obss"), fmt("bss_rx"), fmt("tx")))
    if any(s.get("cca_primary") is not None for s in samples):
        lines.append("# medians of the MIB words: primary CCA %s, secondary CCA (lead) %s, energy detect (lead) %s" % (
            fmt("cca_primary"), fmt("cca_secondary"), fmt("ed_primary")))
    loud = [s for s in samples if (s.get("obss") or 0) >= 50]
    if loud:
        lines.append("# seconds with at least 50 ms of other networks' airtime: %d; in them busy %s (median), tx %s, "
                     "tx attempts %s, successes %s" % (
                         len(loud), "%.0f ms" % statistics.median(s["busy"] for s in loud if s.get("busy") is not None)
                         if any(s.get("busy") is not None for s in loud) else "-",
                         "%.0f ms" % statistics.median(s.get("tx") or 0 for s in loud),
                         sum(s.get("tx_mpdu_attempts") or 0 for s in loud),
                         sum(s.get("tx_mpdu_success") or 0 for s in loud)))
        under = [s for s in loud if s.get("busy") is not None and s["busy"] + 1 < s["obss"]]
        lines.append("# seconds whose busy time is below the other networks' airtime received in them: %d of %d "
                     "(the chip received frames it did not count as busy)" % (len(under), len(loud)))
    else:
        lines.append("# no second with 50 ms or more of other networks' airtime")
    return lines


def main(argv=None, sock_factory=None, runner=subprocess.run):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--iface", required=True)
    ap.add_argument("--seconds", type=float, required=True)
    ap.add_argument("--every", type=float, default=1.0)
    ap.add_argument("--out", required=True)
    ap.add_argument("--no-mib", action="store_true")
    ap.add_argument("--enables", action="store_true", help="read the counters' enable registers at the start and end")
    ap.add_argument("--debugfs")
    a = ap.parse_args(argv)
    if os.environ.get("MAIN_SESSION_RUNS_THIS") != "1":
        sys.exit("channel-view.py: refusing to start: set MAIN_SESSION_RUNS_THIS=1 (run by the main session on "
                 "Daniel's word)")
    if a.seconds <= 0 or a.every < 0.2:
        sys.exit("channel-view.py: --seconds wants a positive number, --every at least 0.2")
    if sock_factory is None:
        def sock_factory():
            s = socket.socket(socket.AF_NETLINK, socket.SOCK_RAW, probe.NETLINK_GENERIC)
            s.bind((0, 0))
            return s
    sock = sock_factory()
    fam = probe.family(sock)
    regs = None
    lines = ["# channel-view.py on %s, every %.1f s for %.0f s; survey in ms, MIB words in ms (read-clear, "
             "microseconds / 1000)" % (a.iface, a.every, a.seconds)]
    rc = 0
    if not a.no_mib:
        d = a.debugfs
        if not d:
            try:
                d = "/sys/kernel/debug/ieee80211/%s/mt76" % open(
                    "/sys/class/net/%s/phy80211/name" % a.iface).read().strip()
            except OSError:
                sys.exit("channel-view.py: no interface %s" % a.iface)
        try:
            regs = Regs(d)
        except OSError as e:
            lines.append("# MIB words not read: %s" % e)
    samples = []
    mib_read = False
    try:
        if regs:
            ok, v = regs.control()
            lines.append("# control first, MT_HW_CHIPID 0x%08x: 0x%08x (%s)" % (CHIPID, v,
                                                                              "proved" if ok else "NOT PROVED"))
            if not ok:
                regs.close()
                regs, rc = None, 3
                lines.append("# path not proved: the MIB words are not read")
            else:
                if a.enables:
                    lines.extend(enables_lines(regs, "at start"))
                for addr, _, _ in MIB + ANCHORS:
                    regs.word(addr)          # the first read covers an unknown span: not counted
        prev_s, prev_e = survey_in_use(sock, fam, a.iface), ethtool_stats(a.iface, runner)
        if prev_e is None:
            lines.append("# ethtool counters not read (no ethtool, or the driver gives none)")
        end = time.monotonic() + a.seconds
        while time.monotonic() < end:
            time.sleep(a.every)
            t = time.clock_gettime(time.CLOCK_MONOTONIC)
            s = {"t": t}
            row = survey_in_use(sock, fam, a.iface)
            if row and prev_s and row.get("freq") == prev_s.get("freq"):
                s["freq"] = row["freq"]
                for k in ("busy", "rx", "bss_rx", "tx", "time"):
                    if k in row and k in prev_s:
                        s[k] = row[k] - prev_s[k]
                if s.get("rx") is not None and s.get("bss_rx") is not None:
                    s["obss"] = s["rx"] - s["bss_rx"]
            elif row:
                s["freq"] = row.get("freq")
                s["note"] = "channel changed"
            prev_s = row
            if regs:
                mib_read = True
                for addr, key, _ in MIB:
                    s[key] = (regs.word(addr) & MIB_MASK) / 1000.0
                for addr, key, _ in ANCHORS:
                    s[key] = regs.word(addr)
            e = ethtool_stats(a.iface, runner)
            if e is not None and prev_e is not None:
                for k in ETHTOOL:
                    if k in e and k in prev_e:
                        s[k] = e[k] - prev_e[k]
            prev_e = e
            samples.append(s)
            parts = ["mono %.3f" % t, "%s MHz" % s.get("freq", "?")]
            for k, label in (("time", "active"), ("busy", "busy"), ("rx", "rx"), ("obss", "other networks"),
                             ("bss_rx", "own BSS rx"), ("tx", "tx")):
                if s.get(k) is not None:
                    parts.append("%s %d" % (label, s[k]))
            for addr, key, _ in MIB:
                if s.get(key) is not None:
                    parts.append("%s %.1f" % (key, s[key]))
            for addr, key, _ in ANCHORS:
                if s.get(key) is not None:
                    parts.append("%s 0x%x" % (key, s[key]))
            for k in ETHTOOL:
                if s.get(k):
                    parts.append("%s +%d" % (k, s[k]))
            if s.get("note"):
                parts.append(s["note"])
            lines.append(", ".join(parts))
        if regs and a.enables:
            lines.extend(enables_lines(regs, "at end"))
        if regs:
            ok, v = regs.control()
            lines.append("# control last, MT_HW_CHIPID 0x%08x: 0x%08x (%s)" % (CHIPID, v,
                                                                             "proved" if ok else "NOT PROVED"))
            if not ok:
                rc, mib_read = 3, False
                for s in samples:
                    for _, key, _ in MIB + ANCHORS:
                        s.pop(key, None)
                lines.append("# path not proved at the end: the MIB words of this run are not counted")
    finally:
        if regs:
            regs.close()
            lines.append("# regidx put back to %s" % regs.old)
    lines += summarize(samples)
    lines.append("# MIB words read: %s" % ("; ".join("0x%08x %s" % (addr, name) for addr, _, name in MIB)
                                           if mib_read else "none (--no-mib)" if a.no_mib else "none"))
    with open(a.out, "w") as fh:
        fh.write("\n".join(lines) + "\n")
    print("\n".join(l for l in lines if l.startswith("#")))
    return rc


if __name__ == "__main__":
    sys.exit(main())
