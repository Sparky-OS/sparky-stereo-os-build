#!/usr/bin/env python3
"""Lay out each Wi-Fi join attempt (client role) and each management reply (access-point role) as one line, from a
trace recorded by trace-joins.sh (row 1019).

Input: trace.txt (tracefs text output; addresses already replaced by maskmap.py) and, with --kernel, the kernel's own
lines of the same run (journalctl -k -o short-monotonic). The two are put on one clock with the markers
"mt1019-trace: start" written to both by trace-joins.sh.

Client role, one line per attempt (an attempt starts at mac80211's "authenticate with", or at cfg80211's rdev_auth
when the kernel lines are not given), with what came before it:
  - seconds since the last deauthentication, since the last scan ended (or "scan running"), whether a scheduled
    scan was on, the low-power state last reported (mt792x lp_event);
  - the join remain-on-channel: mac80211's drv_mgd_prepare_tx to its drv_return_void (the time the driver waited
    for the firmware's grant, mt7921/main.c:421-449 in v7.3.4); with the dynamic probes, the request's token and
    channel, the grant's token, status, channel, band and length, and every abort and timer expiry in the attempt;
  - each try: its time, and with the probes its descriptor (wlan index, own-MAC index, fixed rate, PID) and its
    transmit status (acknowledged, ACK/RTS/queue timeout, power, antenna, shared-antenna bit, delay);
  - the outcome: answered at try N (and how long after it), or timed out.
Access-point role, one line per management frame the host sent through nl80211 (rdev_mgmt_tx) with its status
(cfg80211_mgmt_tx_status) and, with the probes, its kind (authentication, association response, probe response) and
transmit status. With --windows (the peer's join windows, realtime microseconds, "N START END" per line) and
--clock-offset (seconds to subtract to reach the trace's CLOCK_MONOTONIC: this machine's realtime minus monotonic,
plus how far the peer's clock runs ahead), one line per join: what the card heard (kinds, signal), what it sent
(kinds, acknowledged or not), the EAPOL frames over nl80211's control port, the highest station state the card
reached for a peer (mac80211 drv_sta_state: 2 authenticated, 3 associated, 4 authorized), and with the mt76 probes
the descriptors, status records and TX_DONE fields of the card's authentication and association replies.
The decoding of the descriptor and status words follows drivers/net/wireless/mediatek/mt76/mt76_connac2_mac.h.
"""
import argparse
import collections
import re
import struct
import sys

TRACE = re.compile(r"^\s*(?P<task>.+?)-(?P<pid>\d+)\s+(?:\(\s*[\d-]+\)\s+)?\[(?P<cpu>\d+)\]\s+"
                   r"(?:[\w.]{4,6}\s+)?(?P<ts>\d+\.\d+):\s+(?P<ev>[\w]+):\s?(?P<rest>.*)$")
KLINE = re.compile(r"^\[\s*(?P<ts>\d+\.\d+)\]\s+\S+\s+\S+?:\s+(?P<msg>.*)$")
FIELD = re.compile(r"(\w+)=(0x[0-9a-fA-F]+|-?\d+)")
# an address field of the record probes after maskmap.py: a name, never an address
LABEL = re.compile(r"(\w+)=(card|addr-\d+|broadcast|zero|\(fault\)|\{0x[0-9a-fA-F,x]+\})")
STA_STATE = {0: "none", 1: "authenticated", 2: "associated", 3: "port secure"}

PHY_MODE = {0: "CCK", 1: "OFDM", 2: "HT", 3: "HT-GF", 4: "VHT", 8: "HE-SU", 9: "HE-ER", 10: "HE-TB", 11: "HE-MU"}
OFDM_RATE = {11: 6, 15: 9, 10: 12, 14: 18, 9: 24, 13: 36, 8: 48, 12: 54}
CCK_RATE = {0: 1, 1: 2, 2: 5.5, 3: 11, 5: 2, 6: 5.5, 7: 11}
MGMT = {0x0: "assoc-req", 0x1: "assoc-resp", 0x2: "reassoc-req", 0x3: "reassoc-resp", 0x4: "probe-req",
        0x5: "probe-resp", 0x8: "beacon", 0xa: "disassoc", 0xb: "auth", 0xc: "deauth", 0xd: "action"}


def bits(v, hi, lo):
    return (v >> lo) & ((1 << (hi - lo + 1)) - 1)


def rate_text(r):
    mode, nss, idx = bits(r, 9, 6), bits(r, 12, 10) + 1, bits(r, 5, 0)
    name = PHY_MODE.get(mode, "mode%d" % mode)
    if mode == 0:
        return "%s %s Mb/s" % (name, CCK_RATE.get(idx, "idx%d" % idx))
    if mode == 1:
        return "%s %s Mb/s" % (name, OFDM_RATE.get(idx, "idx%d" % idx))
    return "%s MCS%d NSS%d" % (name, idx, nss)


def decode_txd(f):
    w = [f.get("w%d" % i) for i in range(8)]
    if w[1] is None or w[2] is None:
        return None
    d = {
        "wcid": bits(w[1], 9, 0), "omac": bits(w[1], 29, 24), "tgid": bits(w[1], 30, 30),
        "ftype": bits(w[2], 5, 4), "stype": bits(w[2], 3, 0), "fixrate": bits(w[2], 31, 31),
        "mcast": bits(w[2], 10, 10),
    }
    if w[0] is not None:
        d["q"] = bits(w[0], 31, 25)
    if w[3] is not None:
        d["remtx"], d["noack"] = bits(w[3], 15, 11), bits(w[3], 0, 0)
    if w[5] is not None:
        d["pid"], d["txs_host"] = bits(w[5], 7, 0), bits(w[5], 10, 10)
    if w[6] is not None:
        d["rate"] = rate_text(bits(w[6], 29, 16)) if d["fixrate"] else "rate control"
    if w[7] is not None:
        d["spe"] = bits(w[7], 15, 11)
    d["kind"] = MGMT.get(d["stype"], "mgmt%x" % d["stype"]) if d["ftype"] == 0 else (
        "ctrl" if d["ftype"] == 1 else "data")
    return d


def decode_txs(f):
    t = [f.get("t%d" % i) for i in range(5)]
    if t[0] is None:
        return None
    s = {
        "ack_timeout": bits(t[0], 16, 16), "rts_timeout": bits(t[0], 17, 17), "queue_timeout": bits(t[0], 18, 18),
        "fmt": bits(t[0], 24, 23), "rate": rate_text(bits(t[0], 13, 0)), "bw": 20 << bits(t[0], 30, 29),
    }
    if t[1] is not None:
        p = bits(t[1], 7, 0)
        s["power"] = p - 256 if p > 127 else p
        s["seq"] = bits(t[1], 31, 20)
    if t[2] is not None:
        s["wcid"], s["shared_ant"], s["delay"] = bits(t[2], 25, 16), bits(t[2], 26, 26), bits(t[2], 15, 0)
    if t[3] is not None:
        s["pid"], s["ant"] = bits(t[3], 31, 24), bits(t[3], 23, 0)
    if t[4] is not None:
        s["tsf"] = t[4]
    if s["queue_timeout"]:
        s["result"] = "queue-timeout"
    elif s["rts_timeout"]:
        s["result"] = "rts-timeout"
    elif s["ack_timeout"]:
        s["result"] = "ack-timeout"
    else:
        s["result"] = "acked"
    return s


def txs_text(s):
    if not s:
        return "no status"
    out = s["result"]
    extra = []
    if "power" in s:
        extra.append("pwr %s" % s["power"])
    extra.append(s["rate"])
    if "ant" in s:
        extra.append("ant 0x%x" % s["ant"])
    if s.get("shared_ant"):
        extra.append("SHARED-ANT")
    if "delay" in s:
        extra.append("delay %d" % s["delay"])
    return "%s (%s)" % (out, ", ".join(extra))


def load_trace(path):
    evs = []
    with open(path, encoding="utf-8", errors="replace") as fh:
        for line in fh:
            if line.startswith("#"):
                continue
            m = TRACE.match(line.rstrip("\n"))
            if not m:
                continue
            rest = m.group("rest")
            fields = {k: int(v, 0) for k, v in FIELD.findall(rest)}
            evs.append({"t": float(m.group("ts")), "ev": m.group("ev"), "pid": int(m.group("pid")),
                        "task": m.group("task").strip(), "rest": rest, "f": fields})
    return evs


def load_kernel(path):
    out = []
    if not path:
        return out
    with open(path, encoding="utf-8", errors="replace") as fh:
        for line in fh:
            m = KLINE.match(line.strip())
            if m:
                out.append((float(m.group("ts")), m.group("msg"), line.strip()))
    return out


def card_filter(evs, phy, netdev):
    """keep the events of the card: its wiphy (mac80211 and cfg80211 rdev_*), its netdev, its wdevs (learned from
    the rdev_* lines of its wiphy), and every event of mt76, mt792x and the probes; markers stay"""
    if not phy and not netdev:
        return evs
    wdevs = set()
    for e in evs:
        if phy and re.match(r"%s(?:[ ,]|$)" % re.escape(phy), e["rest"]):
            w = re.search(r"wdev\((\d+)\)", e["rest"])
            if w:
                wdevs.add(w.group(1))
    keep = []
    for e in evs:
        r = e["rest"]
        if e["ev"] in ("mt1019_mgmttx", "mt1019_mgmtrx"):
            # driver-independent probes: the radio's and the interface's names say whose frame it is; a copy for
            # the radio's P2P device (no netdev: dev=(fault)) is left out
            mp = re.search(r'phy="([^"]*)"', r)
            md = re.search(r'dev="([^"]*)"', r)
            if (not phy or (mp and mp.group(1) == phy)) and (not netdev or (md and md.group(1) == netdev)):
                keep.append(e)
        elif e["ev"].startswith("mt1019_") or e["ev"] in ("mac_txdone", "lp_event", "tracing_mark_write", "console",
                                                          "dev_irq", "reg_rr", "reg_wr"):
            keep.append(e)
        elif phy and re.match(r"%s(?:[ ,]|$)" % re.escape(phy), r):
            keep.append(e)
        elif netdev and re.search(r"netdev:%s\(" % re.escape(netdev), r):
            keep.append(e)
        elif re.match(r"wdev\((\d+)\)", r) and re.match(r"wdev\((\d+)\)", r).group(1) in wdevs:
            keep.append(e)
        elif not re.search(r"\bphy\d+\b|netdev:|wdev\(", r):
            # no radio named (cfg80211_scan_done, ...): kept; on a machine with one radio it is the card's
            keep.append(e)
    return keep


def clock_offset(evs, klines):
    """kernel time minus trace time, from the start marker written to both (0 when either lacks it)."""
    tt = next((e["t"] for e in evs if e["ev"] == "tracing_mark_write" and "mt1019-trace: start" in e["rest"]), None)
    kt = next((t for t, m, line in klines if "mt1019-trace: start" in line), None)
    if tt is None or kt is None:
        return 0.0, False
    return kt - tt, True


def client_attempts(evs, klines, off, netdev=None):
    # attempt boundaries from mac80211's own words: printk:console in the trace (one clock, preferred), else the
    # kernel lines put on the trace's clock by the markers, else cfg80211's rdev_auth and outcome events
    starts = []
    console = [(e["t"], e["rest"].strip(), e["rest"]) for e in evs if e["ev"] == "console"
               and (netdev is None or e["rest"].strip().startswith(netdev + ":"))]
    if any("authenticate with" in c[1] for c in console):
        klines, off = console, 0.0
    elif netdev is not None:
        # the kernel lines of this interface only: in a run where the card is the access point, the lines of a
        # peer radio on the same machine (a guest) are no attempt of the card's
        klines = [k for k in klines if k[1].startswith(netdev + ":")]
    if klines:
        cur = None
        for t, msg, _ in klines:
            body = msg.split(": ", 1)[-1] if ": " in msg else msg
            tt = t - off
            if body.startswith("authenticate with"):
                cur = {"start": tt, "tries": [], "end": None, "outcome": None}
                starts.append(cur)
            elif cur is None:
                continue
            elif body.startswith("send auth to"):
                cur["tries"].append(tt)
            elif body == "authenticated":
                cur["outcome"], cur["end"] = "answered", tt
            elif body.startswith("authentication with") and body.endswith("timed out"):
                cur["outcome"], cur["end"] = "timeout", tt
    else:
        cur = None
        for e in evs:
            if e["ev"] == "rdev_auth":
                cur = {"start": e["t"], "tries": [], "end": None, "outcome": None}
                starts.append(cur)
            elif cur is None:
                continue
            elif e["ev"] == "drv_mgd_prepare_tx" and "subtype:0xb0" in e["rest"].replace(" ", ""):
                cur["tries"].append(e["t"])
            elif e["ev"] == "cfg80211_rx_mlme_mgmt" and "0xb0" in e["rest"] and cur["outcome"] is None:
                cur["outcome"], cur["end"] = "answered", e["t"]
            elif e["ev"] == "cfg80211_send_auth_timeout" and cur["outcome"] is None:
                cur["outcome"], cur["end"] = "timeout", e["t"]
    return starts


def context_before(evs, t):
    ctx = {"deauth": None, "scan_end": None, "scan_running": False, "sched": False, "lp": None, "roc_hw": None}
    scan_on = False
    for e in evs:
        if e["t"] >= t:
            break
        ev = e["ev"]
        if ev in ("rdev_deauth", "rdev_disconnect"):
            ctx["deauth"] = e["t"]
        elif ev in ("drv_hw_scan", "drv_sw_scan_start", "rdev_scan", "mt1019_hwscan"):
            scan_on = True
        elif ev in ("api_scan_completed", "cfg80211_scan_done", "drv_sw_scan_complete"):
            scan_on = False
            ctx["scan_end"] = e["t"]
        elif ev in ("drv_sched_scan_start", "rdev_sched_scan_start"):
            ctx["sched"] = True
        elif ev in ("drv_sched_scan_stop", "api_sched_scan_stopped", "rdev_sched_scan_stop"):
            ctx["sched"] = False
        elif ev == "lp_event":
            ctx["lp"] = "ready" if "lp ready" in e["rest"] else "not ready"
        elif ev == "drv_remain_on_channel":
            ctx["roc_hw"] = e["t"]
    ctx["scan_running"] = scan_on
    return ctx


def roc_detail(evs, a):
    """the join ROC of the attempt's first try, and every ROC event inside the attempt"""
    lo = a["start"] - 0.001
    hi = (a["end"] or a["start"] + 2.0) + 0.001
    first_prep = None
    wait_ms = None
    for i, e in enumerate(evs):
        if e["t"] < lo:
            continue
        if e["t"] > hi:
            break
        if e["ev"] == "drv_mgd_prepare_tx" and first_prep is None:
            first_prep = e
            ret = next((x for x in evs[i + 1:] if x["ev"] == "drv_return_void" and x["pid"] == e["pid"]), None)
            if ret:
                wait_ms = (ret["t"] - e["t"]) * 1000
    notes = []
    for e in evs:
        if e["t"] < lo or e["t"] > hi:
            continue
        f = e["f"]
        rel = (e["t"] - a["start"]) * 1000
        if e["ev"] == "mt1019_setroc":
            notes.append("req tok %s %s MHz type %s +%.1f" % (f.get("token"), f.get("freq"), f.get("type"), rel))
        elif e["ev"] == "mt1019_mcurx" and f.get("eid") == 0x27 and f.get("option", 0) & 0x4:
            # MCU_UNI_EVENT_ROC (0x27) with MCU_UNI_CMD_UNSOLICITED_EVENT: the grant (mt76_connac_mcu.h:1100, 1114)
            notes.append("GRANT tok %s st %s ch %s band %s req %s dbdc %s len %s +%.1f" % (
                f.get("token"), f.get("status"), f.get("chan"), f.get("band"), f.get("reqtype"), f.get("dbdc"),
                f.get("maxint"), rel))
        elif e["ev"] == "mt1019_setroc_ret" and f.get("ret", 0) != 0:
            notes.append("set_roc returned %s +%.1f" % (f.get("ret"), rel))
        elif e["ev"] == "mt1019_abortroc":
            notes.append("abort tok %s +%.1f" % (f.get("token"), rel))
        elif e["ev"] in ("mt1019_roctimer", "mt1019_rocwork", "api_remain_on_channel_expired"):
            notes.append("%s +%.1f" % (e["ev"].replace("mt1019_", ""), rel))
        elif e["ev"] in ("drv_hw_scan", "drv_cancel_hw_scan", "api_scan_completed"):
            notes.append("%s +%.1f" % (e["ev"], rel))
    return wait_ms, notes


def label_of(e, key):
    m = dict(LABEL.findall(e["rest"]))
    v = m.get(key)
    if v is None:
        return None
    return "unmasked" if v.startswith("{") else v


def who(label, ap_label):
    """an address of a record, said against the attempt: never the address itself"""
    if label is None:
        return "not captured"
    if label == "(fault)":
        return "none (no station given)"
    if label == "unmasked":
        return "not masked (refused to read)"
    if ap_label and label == ap_label:
        return "the attempt's access point"
    if label == "card":
        return "the card's own address"
    return "another address"


def attempt_ap(evs, a):
    """the masked name of the access point an attempt went to: cfg80211's rdev_auth just before, or mac80211's line"""
    best = None
    for e in evs:
        if e["t"] > a["start"] + 0.5:
            break
        if e["ev"] == "rdev_auth" and e["t"] >= a["start"] - 1.0:
            m = re.search(r"bssid: (addr-\d+|card)", e["rest"])
            if m:
                best = m.group(1)
        elif e["ev"] == "console" and "authenticate with" in e["rest"] and abs(e["t"] - a["start"]) < 0.5:
            m = re.search(r"authenticate with (addr-\d+)", e["rest"])
            if m:
                best = m.group(1)
    return best


# The records' own bytes (probe mt1019_mcusend, continuation 11): layouts from mt76_connac_mcu.h (struct sta_req_hdr
# :304, struct sta_rec_basic :314, sta_rec_phy, sta_rec_ra_info, sta_rec_state; struct mt76_connac_bss_basic_tlv :1508)
# and the RLM TLV of mt76_connac_mcu_uni_add_bss (mt76_connac_mcu.c:1543-1555). No address byte is ever returned.
MCU_BSS_INFO_UPDATE, MCU_STA_REC_UPDATE = 0x20002, 0x20003
PHY_TYPE_NAMES = ["CCK (HR/DSSS)", "ERP", "ERP-P2P", "OFDM", "HT", "VHT", "HE", "EHT"]
PHY_MODE_NAMES = ["A", "B", "G", "GN", "AN", "AC", "AX 2.4 GHz", "AX 5 GHz"]
CCK_RATES = ["1", "2", "5.5", "11"]
OFDM_RATES = ["6", "9", "12", "18", "24", "36", "48", "54"]


def mcu_bytes(e):
    data = []
    for _, body in sorted(re.findall(r"\bb(\d)=\{([^}]*)\}", e["rest"])):
        data += [int(x, 16) for x in body.split(",") if x.strip()]
    n = e["f"].get("len")
    return bytes(data[:n] if isinstance(n, int) else data)


def bits_named(v, names):
    return "+".join(n for i, n in enumerate(names) if v >> i & 1) or "none"


MCU_FIELDS = ("wcid", "conn_state", "basic_rate", "phy_type", "legacy", "state", "active", "band_idx", "phymode",
              "nonht_basic_phy", "channel", "center", "bw", "band")


def mcu_record(e):
    """the named fields of one station or BSS record message, or None; a message maskmap.py already rewrote carries
    them as fields (rec=1 a station record, rec=2 a BSS record)"""
    rec = e["f"].get("rec")
    if rec in (1, 2):
        out = {"kind": "sta" if rec == 1 else "bss"}
        out.update({k: e["f"][k] for k in MCU_FIELDS if k in e["f"]})
        return out
    cmd, b = e["f"].get("cmd"), mcu_bytes(e)
    if cmd == MCU_STA_REC_UPDATE and len(b) >= 8:
        out, off = {"kind": "sta", "wcid": b[1] | b[6] << 8, "bss": b[0]}, 8
    elif cmd == MCU_BSS_INFO_UPDATE and len(b) >= 4:
        out, off = {"kind": "bss", "bss": b[0]}, 4
    else:
        return None
    while off + 4 <= len(b):
        tag, ln = struct.unpack_from("<HH", b, off)
        if ln < 4 or off + ln > len(b):
            out["cut"] = True
            break
        t = b[off:off + ln]
        if out["kind"] == "sta":
            if tag == 0x00 and ln >= 18:
                out["conn_state"] = t[8]
                out["_addr"] = off + 12      # peer_addr: for maskmap.py only, never printed
            elif tag == 0x15 and ln >= 7:
                out["basic_rate"] = struct.unpack_from("<H", t, 4)[0]
                out["phy_type"] = t[6]
            elif tag == 0x01 and ln >= 6:
                out["legacy"] = struct.unpack_from("<H", t, 4)[0]
            elif tag == 0x07 and ln >= 9:
                out["state"] = t[8]
        else:
            if tag == 0 and ln >= 30:
                out.update(active=t[4], band_idx=t[7], conn_state=t[12], phymode=t[25],
                           nonht_basic_phy=struct.unpack_from("<H", t, 28)[0])
                out["_addr"] = off + 14          # bssid: for maskmap.py only, never printed
            elif tag == 2 and ln >= 14:
                out.update(channel=t[4], center=t[5], bw=t[7], band=t[13])
        off += ln
    return out


def legacy_text(v):
    cck = [CCK_RATES[i] for i in range(4) if v >> i & 1]
    ofdm = [OFDM_RATES[i] for i in range(8) if v >> (6 + i) & 1]
    return ", ".join(x for x in ("CCK %s" % "/".join(cck) if cck else "", "OFDM %s" % "/".join(ofdm) if ofdm else "")
                     if x) or "none"


def mcu_records_text(evs, wcid, t_frame):
    """what the station and BSS records said in their own bytes, the last of each sent before the frame"""
    sta = bss_basic = bss_rlm = None
    seen = False
    for e in evs:
        if e["t"] > t_frame:
            break
        if e["ev"] != "mt1019_mcusend":
            continue
        seen = True
        r = mcu_record(e)
        if not r:
            continue
        if r["kind"] == "sta" and r["wcid"] == wcid and "phy_type" in r:
            sta = r
        elif r["kind"] == "bss" and "phymode" in r:
            bss_basic = r
        elif r["kind"] == "bss" and "band" in r:
            bss_rlm = r
    if not seen:
        return None
    parts = []
    if sta:
        parts.append("station record's bytes: PHY type %s, basic rates 0x%x, legacy rates %s, state %s" % (
            bits_named(sta["phy_type"], PHY_TYPE_NAMES), sta.get("basic_rate", 0),
            legacy_text(sta["legacy"]) if "legacy" in sta else "?", sta.get("state", "?")))
    else:
        parts.append("station record's bytes: none with its PHY TLV for entry %s before the frame" % wcid)
    if bss_basic:
        parts.append("BSS record's bytes: %s, PHY mode %s, non-HT basic PHY %s" % (
            "active" if bss_basic["active"] else "inactive", bits_named(bss_basic["phymode"], PHY_MODE_NAMES),
            bits_named(bss_basic["nonht_basic_phy"], PHY_TYPE_NAMES)))
    else:
        parts.append("BSS record's bytes: no basic TLV before the frame")
    if bss_rlm:
        parts.append("BSS channel: %d, band %s" % (bss_rlm["channel"], {1: "2.4 GHz", 2: "5 GHz", 3: "6 GHz"}.get(
            bss_rlm["band"], bss_rlm["band"])))
    return "; ".join(parts)


def records_text(evs, a, first_frame):
    """what the driver had told the firmware about the peer, the device and the BSS when the attempt's first frame
    left (probes mt1019_starec, mt1019_adddev, mt1019_addbss with their content; continuation 7)"""
    has = any(e["ev"] == "mt1019_starec" for e in evs)
    has_dev = any(e["ev"] == "mt1019_adddev" and "own=" in e["rest"] for e in evs)
    if not has and not has_dev:
        return "records: not captured (no record probes with content in this trace)"
    t_frame = first_frame[0] if first_frame else (a["tries"][0] if a["tries"] else a["start"])
    ap_label = attempt_ap(evs, a)
    sta = dev = bss = None
    for e in evs:
        if e["t"] > t_frame:
            break
        if e["ev"] == "mt1019_starec" and e["f"].get("enable") == 1 and e["t"] >= a["start"] - 1.0 and \
                label_of(e, "peer") not in (None, "(fault)"):
            sta = e
        elif e["ev"] == "mt1019_adddev" and e["f"].get("enable") == 1:
            dev = e
        elif e["ev"] == "mt1019_addbss":
            bss = e
    parts = []
    verdict = None
    if sta:
        f = sta["f"]
        peer = who(label_of(sta, "peer"), ap_label)
        parts.append("station record: entry %s, state %s, peer address in the record: %s" % (
            f.get("idx"), STA_STATE.get(f.get("state"), f.get("state")), peer))
        if first_frame:
            wcid = first_frame[1].get("wcid")
            if wcid == f.get("idx") and peer == "the attempt's access point":
                verdict = "station entry %s named the attempt's access point when the frame left" % wcid
            elif wcid == f.get("idx"):
                verdict = "station entry %s named %s when the frame left" % (wcid, peer)
            else:
                verdict = "the frame left on station entry %s, the record was for entry %s" % (wcid, f.get("idx"))
    else:
        parts.append("station record: none with a peer in the attempt before the frame")
    if dev:
        f = dev["f"]
        parts.append("device record: own address %s, own-MAC index %s, band index %s" % (
            who(label_of(dev, "own"), ap_label), f.get("omac"), f.get("bandidx")))
    else:
        parts.append("device record: none enabled before the frame")
    if bss:
        f = bss["f"]
        freq = f.get("ctxfreq") or f.get("phyfreq")
        parts.append("BSS record: %s, BSSID %s, conn_state field %d (the driver sends !enable), %s MHz%s" % (
            "enabled" if f.get("enable") == 1 else "disabled", who(label_of(bss, "bssid"), ap_label),
            0 if f.get("enable") == 1 else 1, freq if freq else "?",
            "" if f.get("ctxfreq") else " (the radio's; no channel context)"))
    else:
        parts.append("BSS record: none before the frame")
    if verdict is None:
        verdict = "station entry: not settled (no station record with its peer in the window)"
    wcid = first_frame[1].get("wcid") if first_frame else (sta["f"].get("idx") if sta else None)
    raw = mcu_records_text(evs, wcid, t_frame)
    if raw:
        parts.append(raw)
    return "records: %s | %s" % ("; ".join(parts), verdict)


def frames_between(evs, lo, hi):
    """descriptors written in [lo, hi), each with the first status record and the first TX_DONE event of its PID
    that follow it within a second (dynamic probes); a status record whose words are all zero counts as none"""
    out = []
    for i, e in enumerate(evs):
        if e["t"] < lo:
            continue
        if e["t"] >= hi:
            break
        if e["ev"] != "mt1019_txd":
            continue
        d = decode_txd(e["f"])
        if not d or "pid" not in d:
            continue
        s, done = None, None
        for x in evs[i + 1:]:
            if x["t"] > e["t"] + 1.0:
                break
            if x["ev"] == "mt1019_txs" and s is None:
                st = decode_txs(x["f"])
                if st and x["f"].get("t0") and st.get("pid") == d["pid"]:
                    s = st
            elif x["ev"] == "mt1019_txdone" and done is None and x["f"].get("pid") == d["pid"]:
                done = x["f"]
            elif x["ev"] == "mt1019_txd" and decode_txd(x["f"] or {}) and (decode_txd(x["f"]) or {}).get("pid") == d["pid"]:
                break
            if s is not None and done is not None:
                break
        out.append((e["t"], d, s, done))
    return out


def frame_text(fr):
    t, d, s, done = fr
    parts = []
    if s:
        parts.append(txs_text(s))
    if done:
        parts.append("tx_done status %s tx_cnt %s pwr %s reason %s flag %s" % (
            done.get("status"), done.get("txcnt"), done.get("txpwr"), done.get("reason"), done.get("flag")))
    if not parts:
        parts.append("no status")
    return "%s %s: %s" % (d.get("kind", "?"), d.get("rate", ""), "; ".join(parts))


def attempt_freq(evs, a):
    """the frequency the attempt's join ROC asked for, else the last channel context assigned before it"""
    for e in evs:
        if e["t"] < a["start"] - 0.001:
            continue
        if e["t"] > (a["end"] or a["start"] + 1.0):
            break
        if e["ev"] == "mt1019_setroc" and e["f"].get("freq"):
            return e["f"]["freq"]
    last = None
    for e in evs:
        if e["t"] > a["start"]:
            break
        if e["ev"] == "drv_assign_vif_chanctx":
            m = re.search(r"chandef\((\d+)", e["rest"])
            if m:
                last = int(m.group(1))
    return last


def band_of(freq):
    if not freq:
        return "unknown band"
    return "2.4GHz" if freq < 3000 else ("5GHz" if freq < 5935 else "6GHz")


def rx_table(evs):
    """received beacons and probe responses per frequency: count, median signal and per chain (probe mt1019_rx)"""
    import statistics
    by = {}
    for e in evs:
        if e["ev"] != "mt1019_rx":
            continue
        f = e["f"]
        freq = f.get("freq", 0) & 0x1fff
        r = by.setdefault(freq, {"n": 0, "sig": [], "c0": [], "c1": [], "chains": set()})
        r["n"] += 1
        r["sig"].append(f.get("signal", 0))
        r["chains"].add(f.get("chains", 0))
        if f.get("chains", 0) & 1:
            r["c0"].append(f.get("c0", 0))
        if f.get("chains", 0) & 2:
            r["c1"].append(f.get("c1", 0))
    lines = []
    for freq in sorted(by):
        r = by[freq]
        med = lambda v: ("%d" % statistics.median(v)) if v else "-"
        lines.append("rx %d MHz (%s): %d frames, signal %s dBm, chain 0 %s, chain 1 %s (chains mask %s)" % (
            freq, band_of(freq), r["n"], med(r["sig"]), med(r["c0"]), med(r["c1"]),
            ",".join("0x%x" % c for c in sorted(r["chains"]))))
    return lines


def ms(x):
    return "-" if x is None else "%.0f" % x


# names from mt76_connac_mcu.h of v7.3.4 (event, ext event and unified event tables, lines 1050-1110)
EVENT = {0x01: "FW_START/GENERIC", 0x02: "ACCESS_REG", 0x04: "MT_PATCH_SEM", 0x05: "REG_ACCESS", 0x07: "LP_INFO",
         0x0d: "SCAN_DONE", 0x0f: "TX_DONE", 0x10: "ROC", 0x11: "BSS_ABSENCE", 0x13: "BSS_BEACON_LOSS",
         0x18: "CH_PRIVILEGE", 0x23: "SCHED_SCAN_DONE", 0x27: "DBG_MSG", 0x96: "RSSI_NOTIFY", 0xd0: "TXPWR",
         0xed: "EXT", 0xef: "RESTART_DL", 0xf0: "COREDUMP"}
EXT_EVENT = {0x05: "PS_SYNC", 0x13: "FW_LOG_2_HOST", 0x22: "THERMAL_PROTECT", 0x23: "ASSERT_DUMP", 0x3a: "RDD_REPORT",
             0x4f: "CSA_NOTIFY", 0x74: "WA_TX_STAT", 0x75: "BCC_NOTIFY", 0x9a: "WF_RF_PIN_CTRL", 0x9f: "MURU_CTRL"}
UNI_EVENT = {0x01: "RESULT", 0x03: "HIF_CTRL", 0x06: "ACCESS_REG", 0x09: "IE_COUNTDOWN", 0x0a: "COREDUMP",
             0x0c: "BSS_BEACON_LOSS", 0x0d: "PS_SYNC", 0x0e: "SCAN_DONE", 0x11: "RDD_REPORT", 0x27: "ROC",
             0x28: "MBMC", 0x2d: "TX_DONE", 0x35: "THERMAL", 0x41: "RSSI_MONITOR", 0x43: "NIC_CAPAB"}


def event_table(evs):
    """every firmware event by id, unified or not (option bit 1, MCU_UNI_CMD_EVENT), extended id and length"""
    by = {}
    for e in evs:
        if e["ev"] != "mt1019_mcurx":
            continue
        f = e["f"]
        eid, opt, ext, ln = f.get("eid", -1), f.get("option", 0), f.get("ext"), f.get("len")
        uni = bool(opt & 2)
        if uni:
            name = "UNI " + UNI_EVENT.get(eid, "0x%02x" % eid)
        elif eid == 0xed:
            name = "EXT " + EXT_EVENT.get(ext, "0x%02x" % (ext if ext is not None else -1))
        else:
            name = EVENT.get(eid, "0x%02x" % eid)
        key = (eid, uni, ext if (eid == 0xed and not uni) else None, name)
        r = by.setdefault(key, {"n": 0, "lens": set(), "first": e["t"], "last": e["t"]})
        r["n"] += 1
        r["last"] = e["t"]
        if ln is not None:
            r["lens"].add(ln)
    out = []
    for (eid, uni, ext, name), r in sorted(by.items(), key=lambda kv: kv[1]["first"]):
        lens = sorted(r["lens"])
        out.append("event %s (eid 0x%02x%s%s): %d, length %s, first at %.3f s, last at %.3f s" % (
            name, eid, ", unified" if uni else "", (", ext 0x%02x" % ext) if ext is not None else "", r["n"],
            ("%d" % lens[0]) if len(lens) == 1 else ("%d to %d" % (lens[0], lens[-1])) if lens else "?",
            r["first"], r["last"]))
    return out


def kind_name(fc):
    return MGMT.get((fc >> 4) & 0xF, "mgmt-0x%x" % fc) if (fc & 0xC) == 0 else "type-0x%x" % fc


def ap_join_lines(evs, windows, off):
    """one line per peer join, from the events inside its window (widened by 0.3 s for the two machines' clocks)"""
    import statistics
    out = []

    def status_after(i, cookie, event):
        """the first status of COOKIE within 2 s after event i (cookies count per radio: proximity keeps another
        radio's equal cookie out)"""
        t = evs[i]["t"]
        for x in evs[i + 1:]:
            if x["t"] > t + 2.0:
                break
            if x["ev"] == event:
                m = re.search(r"cookie: (\d+), ack: (\w+)", x["rest"])
                if m and m.group(1) == str(cookie):
                    return m.group(2)
        return "no status"

    def returned_cookie(i):
        for x in evs[i + 1:i + 40]:
            if x["ev"] == "rdev_return_int_cookie" and x["pid"] == evs[i]["pid"]:
                m = re.search(r"cookie: (\d+)", x["rest"])
                return m.group(1) if m else None
        return None
    for n, w0, w1 in windows:
        lo, hi = w0 / 1e6 - off - 0.3, w1 / 1e6 - off + 0.3
        idx = [i for i, e in enumerate(evs) if lo <= e["t"] <= hi]
        inw = [evs[i] for i in idx]
        heard, sigs, sent, cp = {}, {}, {}, {"tx": 0, "acked": 0, "rx": 0}
        for i in idx:
            e = evs[i]
            f = e["f"]
            if e["ev"] == "mt1019_mgmtrx" and "fc" in f:
                k = kind_name(f["fc"])
                heard[k] = heard.get(k, 0) + 1
                sigs.setdefault(k, []).append(f.get("sig", 0))
            elif e["ev"] == "mt1019_mgmttx" and "fc" in f:
                k = kind_name(f["fc"])
                ack = status_after(i, f.get("cookie"), "cfg80211_mgmt_tx_status")
                d = sent.setdefault(k, {"n": 0, "true": 0, "false": 0, "no status": 0})
                d["n"] += 1
                d[ack if ack in d else "no status"] += 1
            elif e["ev"] == "rdev_tx_control_port":
                cp["tx"] += 1
                c = returned_cookie(i)
                if c is not None and status_after(i, c, "cfg80211_control_port_tx_status") == "true":
                    cp["acked"] += 1
            elif e["ev"] == "cfg80211_rx_control_port":
                cp["rx"] += 1
        if not sent:
            for e in inw:
                if e["ev"] == "rdev_mgmt_tx":
                    d = sent.setdefault("frame (kind not probed)", {"n": 0, "true": 0, "false": 0, "no status": 0})
                    d["n"] += 1
        states = [int(m.group(2)) for e in inw if e["ev"] == "drv_sta_state"
                  for m in [re.search(r"state: (\d+)->(\d+)", e["rest"])] if m]
        frames = [x for x in frames_between(evs, lo, hi) if x[1].get("kind") in ("auth", "assoc-resp", "reassoc-resp")]
        h = ", ".join("%s %d (%s dBm)" % (k, heard[k], "%d" % statistics.median(sigs[k])) for k in sorted(heard)) or "nothing"
        snt = ", ".join("%s %d (acked %d, not acked %d%s)" % (
            k, d["n"], d["true"], d["false"], (", no status %d" % d["no status"]) if d["no status"] else "")
            for k, d in sorted(sent.items())) or "nothing"
        line = "join %s: card heard %s | card sent %s | EAPOL over nl80211: sent %d (acked %d), heard %d | " \
               "station state reached %s" % (n, h, snt, cp["tx"], cp["acked"], cp["rx"],
                                             max(states) if states else "none")
        if frames:
            line += " | frames: " + "; ".join(frame_text(x) for x in frames[:6]) + (
                " (+%d more)" % (len(frames) - 6) if len(frames) > 6 else "")
        out.append(line)
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("trace")
    ap.add_argument("--kernel")
    ap.add_argument("--phy", help="the card's wiphy name (phy0): other radios' events are left out")
    ap.add_argument("--netdev", help="the card's interface name")
    ap.add_argument("--windows", help="the peer's join windows: N START_US END_US per line (realtime microseconds)")
    ap.add_argument("--clock-offset", type=float, default=0.0,
                    help="seconds to subtract from a window's realtime to reach the trace clock (CLOCK_MONOTONIC)")
    args = ap.parse_args()
    evs = card_filter(load_trace(args.trace), args.phy, args.netdev)
    klines = load_kernel(args.kernel)
    off, marked = clock_offset(evs, klines)
    names = collections.Counter(e["ev"] for e in evs)
    print("# %d trace events (%s); kernel lines %d; clock offset %s" % (
        len(evs), ", ".join("%s %d" % kv for kv in sorted(names.items())), len(klines),
        ("%.6f s from the markers" % off) if marked else "unknown (no markers): 0 assumed"))

    atts = client_attempts(evs, klines, off, args.netdev)
    if atts:
        print("# client role: one line per attempt")
    for n, a in enumerate(atts, 1):
        ctx = context_before(evs, a["start"])
        wait, notes = roc_detail(evs, a)
        since_deauth = (a["start"] - ctx["deauth"]) if ctx["deauth"] is not None else None
        since_scan = "running" if ctx["scan_running"] else (
            "%.2f s" % (a["start"] - ctx["scan_end"]) if ctx["scan_end"] is not None else "none seen")
        tries = []
        prev_t = None
        for i, t in enumerate(a["tries"]):
            gap = "" if prev_t is None else " gap %.0f" % ((t - prev_t) * 1000)
            prev_t = t
            nxt = a["tries"][i + 1] if i + 1 < len(a["tries"]) else (a["end"] or t + 0.6)
            fr = [x for x in frames_between(evs, t - 0.0005, nxt) if x[1].get("kind") == "auth"]
            st = "; ".join(frame_text(x) for x in fr)
            tries.append("try %d +%.0f ms%s%s" % (i + 1, (t - a["start"]) * 1000, gap, (" [" + st + "]") if st else ""))
        freq = attempt_freq(evs, a)
        a["freq"] = freq
        if a["outcome"] == "answered" and a["tries"]:
            outcome = "answered at try %d, %.0f ms after it" % (len(a["tries"]), (a["end"] - a["tries"][-1]) * 1000)
        else:
            outcome = a["outcome"] or "no outcome in the trace"
        first = None
        if a["tries"]:
            ff = [x for x in frames_between(evs, a["tries"][0] - 0.0005, (a["end"] or a["tries"][0] + 2.0))
                  if x[1].get("kind") == "auth"]
            first = ff[0] if ff else None
        print("attempt %d: %s MHz; since deauth %s s; last scan %s; sched scan %s; lp %s | ROC wait %s ms%s | %s | %s" % (
            n, freq or "?", "%.2f" % since_deauth if since_deauth is not None else "-", since_scan,
            "on" if ctx["sched"] else "off", ctx["lp"] or "-", ms(wait),
            (" (" + "; ".join(notes) + ")") if notes else "", "; ".join(tries) or "no try seen", outcome))
        print("records of attempt %d: %s" % (n, records_text(evs, a, first)[len("records: "):]))

    if atts:
        print("# per band, from the frequency of each attempt (never from the access point a run asked for)")
        bands = {}
        for a in atts:
            k = band_of(a.get("freq"))
            n_ans = bands.setdefault(k, [0, 0])
            n_ans[1] += 1
            n_ans[0] += a["outcome"] == "answered"
        for k in sorted(bands):
            print("band %s: %d of %d attempts answered" % (k, bands[k][0], bands[k][1]))
    ev_lines = event_table(evs)
    if ev_lines:
        print("# firmware events, in the order each kind first came (probe mt1019_mcurx)")
        print("\n".join(ev_lines))
    for e in evs:
        if e["ev"] == "mt1019_efuse":
            f = e["f"]
            print("efuse block 0x%x: valid %s, bytes %016x %016x (the firmware's answer to the driver's efuse read)" % (
                f.get("addr", 0), f.get("valid", "?"), f.get("d0", 0), f.get("d1", 0)))
    rx = rx_table(evs)
    if rx:
        print("# received beacons and probe responses, per frequency (probe mt1019_rx)")
        print("\n".join(rx))

    # access-point role: frames the host sent through nl80211, with their status
    sent = [e for e in evs if e["ev"] == "rdev_mgmt_tx"]
    if sent:
        print("# access-point role: one line per management frame sent through nl80211")
    for n, e in enumerate(sent, 1):
        i = evs.index(e)
        ret = next((x for x in evs[i + 1:] if x["ev"] == "rdev_return_int_cookie" and x["pid"] == e["pid"]), None)
        cookie = re.search(r"cookie: (\d+)", ret["rest"]).group(1) if ret and "cookie:" in ret["rest"] else None
        wdev = re.search(r"wdev\((\d+)\)", e["rest"])
        status = None
        if cookie and wdev:
            key = "wdev(%s), cookie: %s," % (wdev.group(1), cookie)
            status = next((x for x in evs[i + 1:] if x["ev"] == "cfg80211_mgmt_tx_status" and x["rest"].startswith(key)),
                          None)
        before = [x for x in evs[:i] if x["ev"] == "cfg80211_rx_mgmt"]
        rx = before[-1] if before else None
        fr = frames_between(evs, e["t"], (status["t"] if status else e["t"] + 0.6) + 0.0005)
        kinds = "; ".join(frame_text(x) for x in fr)
        probe = next((x for x in reversed(evs[max(0, i - 8):i + 1]) if x["ev"] == "mt1019_mgmttx"
                      and abs(x["t"] - e["t"]) < 0.005), None)
        if probe and "fc" in probe["f"]:
            kinds = (kind_name(probe["f"]["fc"]) + ((" | " + kinds) if kinds else ""))
        ack = re.search(r"ack: (\w+)", status["rest"]).group(1) if status else "no status"
        noack = "dont wait for ack: true" in e["rest"]
        print("reply %d: +%.0f ms after the last frame received%s | %s | nl80211 ack %s%s" % (
            n, (e["t"] - rx["t"]) * 1000 if rx else -1,
            (" (" + rx["rest"].split(",")[-1].strip() + ")") if rx else "",
            "no ack asked" if noack else "ack asked", ack, (" | " + kinds) if kinds else ""))

    if args.windows:
        wins = []
        for row in open(args.windows):
            f = row.split()
            if len(f) >= 3 and f[1].isdigit() and f[2].isdigit():
                wins.append((f[0], int(f[1]), int(f[2])))
        print("# access-point role, per peer join (the peer's windows on this trace's clock, offset %.6f s)" %
              args.clock_offset)
        for line in ap_join_lines(evs, wins, args.clock_offset):
            print(line)


if __name__ == "__main__":
    main()
