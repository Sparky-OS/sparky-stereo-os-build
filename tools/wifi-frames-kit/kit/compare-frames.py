#!/usr/bin/env python3
"""Lay two groups of the card's frames side by side, descriptor and status word by word, from mt1019 traces.
  compare-frames.py --a SPEC --b SPEC [--name-a TEXT --name-b TEXT] [--joins] [--max N]
  SPEC = TRACE[:KIND[:SELECT]]
    KIND    auth, assoc-req, action, probe-resp, data, deauth, ... (as read-trace.py names them), or any
    SELECT  acked | ack-timeout | none (the frame's own status record: none = no record, or the TX_DONE event only)
            answered | timeout (auth frames of client attempts with that outcome, from mac80211's own lines)
            attempts=1,2,5-7 (auth frames of those client attempts, numbered as read-trace.py numbers them)
            freq=2412 (frames of client attempts on that frequency; combine with a comma: answered,freq=2412)
Prints, per group, every field of the connac2 transmit descriptor (mt76_connac2_mac.h:50-128, v7.3.4; word 4, the
packet number, is not captured by the probe), of the status record (MT_TXS*, :141-174) and of the TX_DONE event
(struct mt7921_mcu_tx_done_event, mt7921/mcu.h) with its values; then the fields whose values differ between the
groups. With --joins: for each client attempt of the group, every driver command and event from cfg80211's
rdev_auth to the first authentication frame's descriptor (the station record, the BSS and device records, the
channel request and its grant), and the differences between the first attempt of each group.
Reads only the trace files; no address is printed (any address left in a trace is printed as <address>).
"""
import argparse
import collections
import importlib.util
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("read_trace", os.path.join(HERE, "read-trace.py"))
rt = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(rt)

# (word, name, hi, lo) of the connac2 transmit descriptor, mt76_connac2_mac.h:50-128 (v7.3.4)
TXD = [
    (0, "TX_BYTES", 15, 0), (0, "ETH_TYPE_OFFSET", 22, 16), (0, "PKT_FMT", 24, 23), (0, "Q_IDX", 31, 25),
    (1, "WLAN_IDX", 9, 0), (1, "VTA", 10, 10), (1, "HDR_INFO", 15, 11), (1, "HDR_FORMAT", 17, 16),
    (1, "HDR_PAD", 19, 18), (1, "TID", 22, 20), (1, "AMSDU", 23, 23), (1, "OWN_MAC", 29, 24), (1, "TGID", 30, 30),
    (1, "LONG_FORMAT", 31, 31),
    (2, "SUB_TYPE", 3, 0), (2, "FRAME_TYPE", 5, 4), (2, "NDP", 6, 6), (2, "NDPA", 7, 7), (2, "SOUNDING", 8, 8),
    (2, "RTS", 9, 9), (2, "MULTICAST", 10, 10), (2, "BIP", 11, 11), (2, "DURATION", 12, 12), (2, "HTC_VLD", 13, 13),
    (2, "FRAG", 15, 14), (2, "MAX_TX_TIME", 23, 16), (2, "POWER_OFFSET", 29, 24), (2, "FIXED_RATE", 30, 30),
    (2, "FIX_RATE", 31, 31),
    (3, "NO_ACK", 0, 0), (3, "PROTECT_FRAME", 1, 1), (3, "EMRD", 2, 2), (3, "EEOSP", 3, 3), (3, "DAS", 4, 4),
    (3, "TIMING_MEASURE", 5, 5), (3, "TX_COUNT", 10, 6), (3, "REM_TX_COUNT", 15, 11), (3, "SEQ", 27, 16),
    (3, "BA_DISABLE", 28, 28), (3, "SW_POWER_MGMT", 29, 29), (3, "PN_VALID", 30, 30), (3, "SN_VALID", 31, 31),
    (5, "PID", 7, 0), (5, "TX_STATUS_FMT", 8, 8), (5, "TX_STATUS_MCU", 9, 9), (5, "TX_STATUS_HOST", 10, 10),
    (5, "ADD_BA", 14, 14), (5, "MD", 15, 15), (5, "PN_HIGH", 31, 16),
    (6, "BW", 1, 0), (6, "FIXED_BW", 2, 2), (6, "DYN_BW", 3, 3), (6, "ANT_ID", 7, 4), (6, "SPE_ID_IDX", 10, 10),
    (6, "LDPC", 11, 11), (6, "HELTF", 13, 12), (6, "SGI", 15, 14), (6, "TX_RATE", 29, 16), (6, "TX_EBF", 30, 30),
    (6, "TX_IBF", 31, 31),
    (7, "TX_TIME", 9, 0), (7, "HW_AMSDU", 10, 10), (7, "SPE_IDX", 15, 11), (7, "TYPE_SUB_TYPE(21:16)", 21, 16),
    (7, "IP_SUM", 28, 28), (7, "UDP_TCP_SUM", 29, 29), (7, "TXD_LEN", 31, 30),
]
# fields that change from frame to frame by nature: shown, never named as a difference between the groups
VOLATILE = {"TX_BYTES", "SEQ", "PID", "WLAN_IDX", "TXS1.SEQNO", "TXS1.RXV_SEQNO", "TXS2.TX_DELAY", "TXS3.PID",
            "TXS4.TIMESTAMP", "TXS2.WCID", "DONE.pid", "DONE.seq", "DONE.wlan", "DONE.timestamp", "DONE.delay"}
TXS = [
    (0, "TX_RATE", 13, 0), (0, "TX_STATUS_MCU", 14, 14), (0, "TX_STATUS_HOST", 15, 15), (0, "ACK_TIMEOUT", 16, 16),
    (0, "RTS_TIMEOUT", 17, 17), (0, "QUEUE_TIMEOUT", 18, 18), (0, "BIP_ERROR", 19, 19), (0, "TXOP_TIMEOUT", 20, 20),
    (0, "PS_FLAG", 21, 21), (0, "BA_ERROR", 22, 22), (0, "TXS_FORMAT", 24, 23), (0, "AMPDU", 25, 25),
    (0, "TID", 28, 26), (0, "BW", 30, 29), (0, "FIXED_RATE", 31, 31),
    (1, "TX_POWER_DBM", 7, 0), (1, "RXV_SEQNO", 15, 8), (1, "RESP_RATE", 19, 16), (1, "SEQNO", 31, 20),
    (2, "TX_DELAY", 15, 0), (2, "WCID", 25, 16), (2, "SHARED_ANTENNA", 26, 26), (2, "LAST_TX_RATE", 29, 27),
    (2, "BF_STATUS", 31, 30),
    (3, "ANT_ID", 23, 0), (3, "PID", 31, 24),
    (4, "TIMESTAMP", 31, 0),
]
DONE_FIELDS = ("status", "txcnt", "txrate", "flag", "tid", "rsprate", "mcs", "bw", "txpwr", "reason")
CMD_EVENTS = ("rdev_auth", "rdev_deauth", "drv_sta_state", "drv_sta_rc_update", "drv_link_info_changed",
              "drv_bss_info_changed", "drv_add_chanctx", "drv_change_chanctx", "drv_assign_vif_chanctx",
              "drv_unassign_vif_chanctx", "drv_remove_chanctx", "drv_config", "drv_conf_tx", "drv_mgd_prepare_tx",
              "drv_flush", "drv_set_key", "drv_sta_add", "drv_sta_remove", "drv_add_interface",
              "drv_change_interface", "drv_remove_interface", "drv_set_rts_threshold", "drv_set_coverage_class",
              "drv_cancel_hw_scan", "drv_hw_scan")
MCU_NAMES = {(0, 0x01): "FW_START/GENERIC", (0, 0x05): "REG_ACCESS", (0, 0x07): "LP_INFO", (0, 0x0d): "SCAN_DONE",
             (0, 0x0f): "TX_DONE", (0, 0x10): "ROC", (0, 0x11): "BSS_ABSENCE", (0, 0x96): "RSSI_NOTIFY",
             (4, 0x01): "UNI RESULT", (4, 0x27): "UNI ROC (grant)"}


def fields_of(words, table, prefix=""):
    out = collections.OrderedDict()
    for w, name, hi, lo in table:
        v = words.get(w)
        if v is not None:
            out[prefix + name] = rt.bits(v, hi, lo)
    return out


def describe(name, v):
    if name in ("TX_RATE", "TXS0.TX_RATE"):
        return "%d (%s)" % (v, rt.rate_text(v))
    if name == "Q_IDX":
        return "0x%x (%s)" % (v, {0x10: "ALTX0", 0x11: "BMC0", 0x12: "BCN0", 0x13: "PSMP0"}.get(
            v, "AC%d" % v if v < 4 else "?"))
    if name == "TXS1.TX_POWER_DBM":
        return "%d (%.1f dBm)" % (v, (v - 256 if v > 127 else v) / 2.0)
    return str(v)


def parse_spec(spec):
    parts = spec.split(":")
    path = parts[0]
    kind = parts[1] if len(parts) > 1 and parts[1] else None
    sel = parts[2] if len(parts) > 2 else ""
    opts = {}
    for s in sel.split(","):
        s = s.strip()
        if not s:
            continue
        if s.startswith("attempts="):
            want = set()
            for r in s[9:].split("+"):
                a, _, b = r.partition("-")
                want.update(range(int(a), int(b or a) + 1))
            opts["attempts"] = want
        elif s.startswith("freq="):
            opts["freq"] = int(s[5:])
        else:
            opts["result"] = s
    return path, kind, opts


def load(path):
    evs = rt.load_trace(path)
    kpath = os.path.join(os.path.dirname(path), "kernel.txt")
    kl = rt.load_kernel(kpath if os.path.exists(kpath) else None)
    off, _ = rt.clock_offset(evs, kl)
    atts = rt.client_attempts(evs, kl, off)
    return evs, atts


def attempt_windows(evs, atts, opts):
    out = []
    for n, a in enumerate(atts, 1):
        if "attempts" in opts and n not in opts["attempts"]:
            continue
        if "freq" in opts and rt.attempt_freq(evs, a) != opts["freq"]:
            continue
        if opts.get("result") in ("answered", "timeout") and a["outcome"] != opts["result"]:
            continue
        lo = a["start"] - 0.001
        hi = (a["end"] or a["start"] + 2.0) + 0.001
        out.append((n, a, lo, hi))
    return out


def select(spec):
    path, kind, opts = parse_spec(spec)
    evs, atts = load(path)
    frames = []
    joins = []
    by_attempt = any(k in opts for k in ("attempts", "freq")) or opts.get("result") in ("answered", "timeout")
    if by_attempt:
        for n, a, lo, hi in attempt_windows(evs, atts, opts):
            joins.append((n, a))
            for fr in rt.frames_between(evs, lo, hi):
                if kind and fr[1].get("kind") != kind:
                    continue
                frames.append((n,) + fr)
    else:
        for fr in rt.frames_between(evs, 0, 1e18):
            if kind and fr[1].get("kind") != kind:
                continue
            res = (fr[2] or {}).get("result", "none")
            if opts.get("result") and res != opts["result"]:
                continue
            frames.append((None,) + fr)
    return evs, frames, joins


def frame_record(fr, evs):
    n, t, d, s, done = fr
    e = next((x for x in evs if x["t"] == t and x["ev"] == "mt1019_txd"), None)
    words = {i: e["f"].get("w%d" % i) for i in range(8) if e and e["f"].get("w%d" % i) is not None}
    rec = fields_of(words, TXD)
    if s:
        x = next((y for y in evs if y["ev"] == "mt1019_txs" and y["t"] >= t and y["f"].get("t0")
                  and rt.decode_txs(y["f"]).get("pid") == d.get("pid")), None)
        if x:
            for w, name, hi, lo in TXS:
                v = x["f"].get("t%d" % w)
                if v is not None:
                    rec["TXS%d.%s" % (w, name)] = rt.bits(v, hi, lo)
    if done:
        for k in DONE_FIELDS:
            if k in done:
                rec["DONE." + k] = done[k]
    return words, rec


def summary(name, evs, frames, limit):
    print("== %s: %d frame(s)" % (name, len(frames)))
    hist = collections.defaultdict(collections.Counter)
    for i, fr in enumerate(frames):
        words, rec = frame_record(fr, evs)
        for k, v in rec.items():
            hist[k][v] += 1
        if i < limit:
            n, t, d, s, done = fr
            print("  %s%.6f %s %s | w0=%s w1=%s w2=%s w3=%s w5=%s w6=%s w7=%s | %s" % (
                "attempt %s, " % n if n else "", t, d.get("kind"), d.get("rate"),
                *("0x%08x" % words[i] if i in words else "-" for i in (0, 1, 2, 3, 5, 6, 7)),
                rt.frame_text(fr[1:])))
    return hist


def show_hist(hist):
    for k in hist:
        vals = ", ".join("%s x%d" % (describe(k, v), c) for v, c in hist[k].most_common(4))
        print("    %-26s %s" % (k, vals))


def join_commands(evs, a, first_frame_t):
    """every driver command and event from the attempt's rdev_auth to its first authentication descriptor"""
    start = None
    for e in evs:
        if e["t"] > a["start"] + 0.5:
            break
        if e["ev"] == "rdev_auth" and e["t"] <= a["start"] + 0.5 and e["t"] >= a["start"] - 1.0:
            start = e["t"]
    start = start if start is not None else a["start"] - 0.05
    out = []
    for e in evs:
        if e["t"] < start:
            continue
        if first_frame_t is not None and e["t"] > first_frame_t:
            break
        if first_frame_t is None and e["t"] > a["start"] + 1.0:
            break
        ev = e["ev"]
        if ev in CMD_EVENTS or (ev.startswith("mt1019_") and ev not in ("mt1019_drvown", "mt1019_fwown",
                                                                         "mt1019_rx", "mt1019_mgmtrx",
                                                                         "mt1019_txd", "mt1019_txs",
                                                                         "mt1019_txdone")):
            f = e["f"]
            if ev == "mt1019_mcurx":
                key = (f.get("option", 0) & 0x4, f.get("eid"))
                if f.get("eid") == 0x07:
                    continue  # LP_INFO: power-save notices, every few ms
                txt = "mcu event %s (eid 0x%02x, option 0x%x, ext 0x%02x)" % (
                    MCU_NAMES.get(key, "?"), f.get("eid", 0), f.get("option", 0), f.get("ext", 0))
                if key == (4, 0x27):
                    txt += " token %s status %s chan %s band %s bw %s reqtype %s dbdc %s maxint %s" % (
                        f.get("token"), f.get("status"), f.get("chan"), f.get("band"), f.get("bw"), f.get("reqtype"),
                        f.get("dbdc"), f.get("maxint"))
            else:
                rest = e["rest"]
                if ev.startswith("mt1019_") and ")" in rest:
                    rest = rest.split(")", 1)[1].strip()
                txt = "%s %s" % (ev.replace("mt1019_", "mt7921 "), rest.split(": ", 1)[-1] if ev.startswith(
                    ("drv_", "rdev_")) else rest)
            txt = re.sub(r"(?:[0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}", "<address>", txt)
            out.append(((e["t"] - start) * 1000.0, ev, txt.strip()))
    return out


def norm(txt):
    """a command's text without the values that change from attempt to attempt by nature"""
    import re
    txt = re.sub(r"token[ =]\d+", "token N", txt)
    txt = re.sub(r"vif:\S+", "vif", txt)
    txt = re.sub(r"addr-\d+", "addr", txt)
    return txt


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--a", required=True)
    ap.add_argument("--b", required=True)
    ap.add_argument("--name-a", default="A")
    ap.add_argument("--name-b", default="B")
    ap.add_argument("--joins", action="store_true")
    ap.add_argument("--max", type=int, default=6, help="frames listed word by word per group (all are counted)")
    a = ap.parse_args()
    ev_a, fr_a, j_a = select(a.a)
    ev_b, fr_b, j_b = select(a.b)
    h_a = summary("%s (%s)" % (a.name_a, a.a.split("evidence/")[-1]), ev_a, fr_a, a.max)
    show_hist(h_a)
    h_b = summary("%s (%s)" % (a.name_b, a.b.split("evidence/")[-1]), ev_b, fr_b, a.max)
    show_hist(h_b)
    print("== fields that differ between %s and %s (values seen; fields that change per frame by nature left out)" % (
        a.name_a, a.name_b))
    same = []
    for k in list(h_a) + [x for x in h_b if x not in h_a]:
        if k in VOLATILE or k.split(".", 1)[-1] in VOLATILE:
            continue
        va, vb = set(h_a.get(k, {})), set(h_b.get(k, {}))
        if va != vb:
            print("    %-26s %s: %s | %s: %s" % (k, a.name_a, ", ".join(describe(k, v) for v in sorted(va)) or "-",
                                                a.name_b, ", ".join(describe(k, v) for v in sorted(vb)) or "-"))
        else:
            same.append(k)
    print("    same in both: %s" % ", ".join(same))
    if a.joins:
        seqs = []
        for name, evs, frames, joins in ((a.name_a, ev_a, fr_a, j_a), (a.name_b, ev_b, fr_b, j_b)):
            print("== %s: the driver's commands from rdev_auth to the first authentication frame" % name)
            first = None
            for n, att in joins:
                ft = next((fr[1] for fr in frames if fr[0] == n and fr[2].get("kind") == "auth"), None)
                cmds = join_commands(evs, att, ft)
                print("  attempt %d (%s, %s MHz): %d commands and events" % (
                    n, att["outcome"] or "no outcome", rt.attempt_freq(evs, att), len(cmds)))
                for ms, ev, txt in cmds:
                    print("    +%7.1f ms  %s" % (ms, txt))
                if first is None:
                    first = [norm(t) for _, _, t in cmds]
            seqs.append((name, first or []))
        (na, sa), (nb, sb) = seqs
        print("== the first attempt of each group, command by command (values that change by nature masked)")
        import difflib
        diff = [d for d in difflib.unified_diff(sa, sb, fromfile=na, tofile=nb, lineterm="", n=0)]
        print("\n".join("    " + d for d in diff) if diff else "    identical")
    return 0


if __name__ == "__main__":
    sys.exit(main())
