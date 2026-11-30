#!/usr/bin/env python3
"""One bring-up's record, reduced to what the driver told the firmware and what came back, and two records compared to
their first difference (row 1019, continuation 19).

usage: bringup-records.py reduce TRACE.txt [--out RECORD.txt]
       bringup-records.py compare RECORD_A RECORD_B [--label-a seen --label-b unseen]

reduce reads a trace-joins.sh trace (addresses already named by maskmap.py) and writes one line per step, in order,
with its time from the trace's first line: every firmware command (probe mt1019_mcucmd: its name, length, first TLV
tag, whether the driver waits), the decoded BSS and station records (mt1019_mcusend: active, channel, centre, width,
band, PHY mode, state), the driver's record calls (adddev, addbss, starec, staupdate), every firmware event (mt1019_mcurx;
a unified RESULT with its command id and its whole status, a non-zero one marked "REFUSED"), remain-on-channel and scan
calls, the chip's power ownership (driver or firmware), the status records of frames the card sent (mt1019_txs,
mt1019_txdone), the management frames hostapd sent (mt1019_mgmttx) and mac80211's driver calls (drv_*; their return
values only when not 0). Frames received from the air (mt1019_rx, mt1019_mgmtrx, cfg80211_rx_*) depend on the
neighbours, not on the card, so they are counted in the header, never put in the sequence. Runs of the same line are
collapsed ("x N"). No byte of any message, no network name and no address is written.

compare puts two records side by side: their headers, then the first step where the two sequences part (times and
run lengths left out of the comparison, shown in the lines), with up to six steps of each side from there.
"""
import argparse
import difflib
import importlib.util
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("rt", os.path.join(HERE, "read-trace.py"))
rt = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(rt)

UNI = {0x01: "DEV_INFO_UPDATE", 0x02: "BSS_INFO_UPDATE", 0x03: "STA_REC_UPDATE", 0x04: "EDCA_UPDATE", 0x05: "SUSPEND",
       0x06: "OFFLOAD", 0x07: "HIF_CTRL", 0x08: "BAND_CONFIG", 0x09: "REPT_MUAR", 0x0b: "WSYS_CONFIG",
       0x0d: "REG_ACCESS", 0x0e: "CHIP_CONFIG", 0x0f: "POWER_CTRL", 0x12: "RX_HDR_TRANS", 0x13: "SER", 0x14: "TWT",
       0x15: "SET_DOMAIN_INFO", 0x16: "SCAN_REQ", 0x19: "RDD_CTRL", 0x22: "GET_MIB_INFO", 0x23: "GET_STAT_INFO",
       0x24: "SNIFFER", 0x25: "SR", 0x27: "ROC", 0x28: "SET_DBDC_PARMS", 0x2b: "TXPOWER", 0x2c: "SET_POWER_LIMIT",
       0x2d: "EFUSE_CTRL", 0x2f: "RA", 0x31: "MURU", 0x33: "BF", 0x34: "CHANNEL_SWITCH", 0x35: "THERMAL", 0x37: "VOW",
       0x40: "FIXED_RATE_TABLE", 0x41: "RSSI_MONITOR", 0x58: "OFFCH_SCAN_CTRL"}
CE = {0x01: "TEST_CTRL", 0x03: "START_HW_SCAN", 0x05: "SET_PS_PROFILE", 0x0a: "SET_RX_FILTER", 0x0f: "SET_CHAN_DOMAIN",
      0x16: "SET_BSS_CONNECTED", 0x17: "SET_BSS_ABORT", 0x1b: "CANCEL_HW_SCAN", 0x1c: "SET_ROC", 0x1d: "SET_EDCA_PARMS",
      0x33: "SET_P2P_OPPPS", 0x5c: "SET_CLC", 0x5d: "SET_RATE_TX_POWER", 0x61: "SCHED_SCAN_ENABLE",
      0x62: "SCHED_SCAN_REQ", 0x8a: "GET_NIC_CAPAB", 0xa1: "RSSI_MONITOR", 0xb0: "SET_MU_EDCA_PARMS", 0xc0: "REG_ACCESS",
      0xca: "CHIP_CONFIG", 0xc5: "FWLOG_2_HOST", 0xcd: "GET_WTBL", 0xd0: "GET_TXPWR", 0xd1: "SET_REGD_CH"}
EXT = {0x01: "EFUSE_ACCESS", 0x05: "RADIO_ON_OFF_CTRL", 0x07: "PM_STATE_CTRL", 0x08: "CHANNEL_SWITCH",
       0x11: "SET_TX_POWER_CTRL", 0x13: "FW_LOG_2_HOST", 0x25: "STA_REC_UPDATE", 0x26: "BSS_INFO_UPDATE",
       0x2a: "DEV_INFO_UPDATE", 0x32: "WTBL_UPDATE", 0x46: "MAC_INIT_CTRL", 0x49: "BCN_OFFLOAD", 0x4e: "SET_RX_PATH",
       0x95: "FW_DBG_CTRL"}
BSS_TAG = {0: "basic", 1: "RA", 2: "channel (RLM)", 3: "protection", 4: "BSS colour", 5: "HE basic", 6: "MBSSID",
           7: "beacon content", 8: "beacon CSA", 9: "beacon BCC", 10: "beacon MBSSID", 11: "rate", 15: "QBSS",
           16: "security", 17: "beacon protection", 18: "TX command", 19: "UAPSD", 21: "power save",
           22: "beacon filter", 23: "IFS time", 25: "offload", 26: "MLD", 27: "PM disable", 30: "EHT"}
AIR = ("mt1019_rx", "mt1019_mgmtrx", "cfg80211_rx_mgmt", "cfg80211_rx_control_port", "console_rx")


def cmd_name(cmd):
    if cmd & 0x20000:
        return "UNI " + UNI.get(cmd & 0xff, "0x%02x" % (cmd & 0xff))
    if cmd & 0x40000:
        return "CE " + CE.get(cmd & 0xff, "0x%02x" % (cmd & 0xff))
    if cmd & 0xff == 0xed:
        return "EXT " + EXT.get((cmd >> 8) & 0xff, "0x%02x" % ((cmd >> 8) & 0xff))
    return "CMD 0x%02x" % (cmd & 0xff)


def event_name(f):
    eid, opt, ext = f.get("eid", -1), f.get("option", 0), f.get("ext")
    if opt & 2:
        return "UNI " + rt.UNI_EVENT.get(eid, "0x%02x" % eid)
    if eid == 0xed:
        return "EXT " + rt.EXT_EVENT.get(ext, "0x%02x" % (ext if ext is not None else -1))
    return rt.EVENT.get(eid, "0x%02x" % eid)


def step(e):
    """one trace event -> (kind, text) or None"""
    ev, f = e["ev"], e["f"]
    if ev == "mt1019_mcucmd":
        cmd = f.get("cmd", 0)
        t = "%s len %d" % (cmd_name(cmd), f.get("len", 0))
        if cmd == 0x20002:
            t += ", tag %s" % BSS_TAG.get(f.get("btag", -1), f.get("btag", -1))
        elif cmd == 0x20003:
            t += ", tag 0x%x" % f.get("stag", -1)
        return "command", t + (", waits" if f.get("wait") else ", no wait")
    if ev == "mt1019_mcusend":
        r = rt.mcu_record(e)
        if not r:
            return None
        keys = [k for k in rt.MCU_FIELDS if k in r and k != "wcid"]
        return "record", "%s record: %s" % ("BSS" if r["kind"] == "bss" else "station",
                                           ", ".join("%s %d" % (k, r[k]) for k in keys))
    if ev == "mt1019_mcurx":
        name = event_name(f)
        if name == "UNI RESULT":
            st = f.get("st", f.get("tag", 0)) & 0xffffffff
            cid = f.get("cid")
            return "event", "UNI RESULT for %s, status 0x%08x%s" % (
                ("UNI " + UNI.get(cid, "0x%02x" % cid)) if cid is not None else "a command", st,
                " REFUSED" if st else "")
        if name == "UNI ROC":
            return "event", "UNI ROC grant: status %d, channel %d, band %d, token %d" % (
                f.get("status", -1), f.get("chan", -1), f.get("band", -1), f.get("token", -1))
        return "event", name
    if ev == "mt1019_adddev":
        return "call", "device record: enable %d, own MAC index %d, band %d" % (
            f.get("enable", -1), f.get("omac", -1), f.get("bandidx", -1))
    if ev == "mt1019_addbss":
        return "call", "BSS record: enable %d, type %d, channel context %d MHz, radio %d MHz" % (
            f.get("enable", -1), f.get("vtype", -1), f.get("ctxfreq", 0), f.get("phyfreq", 0))
    if ev == "mt1019_starec":
        return "call", "station record: enable %d, state %d, newly %d" % (
            f.get("enable", -1), f.get("state", -1), f.get("newly", -1))
    if ev == "mt1019_staupdate":
        return "call", "station update: enable %d, state %d" % (f.get("enable", -1), f.get("state", -1))
    if ev == "mt1019_setroc":
        return "roc", "remain on channel: %d MHz, %d ms, type %d" % (f.get("freq", 0), f.get("duration", 0),
                                                                     f.get("type", -1))
    if ev in ("mt1019_setroc_ret", "mt1019_abortroc", "mt1019_rocwork", "mt1019_roctimer", "mt1019_rocabortsync"):
        return "roc", ev[7:] + (" returned %d" % f["ret"] if "ret" in f else "")
    if ev in ("mt1019_hwscan", "mt1019_cancelscan", "mt1019_schedscan"):
        return "scan", ev[7:] + (" enable %d" % f["enable"] if "enable" in f else "")
    if ev == "mt1019_drvown":
        return "power", "power: the driver takes the chip"
    if ev == "mt1019_fwown":
        return "power", "power: the firmware takes the chip"
    if ev == "mt1019_txs":
        return "status", "status record: " + rt.txs_text(rt.decode_txs(f))
    if ev == "mt1019_txdone":
        return "status", "TX_DONE: status %d, tries %d, rate 0x%x, power %d" % (
            f.get("status", -1), f.get("txcnt", -1), f.get("txrate", -1), f.get("txpwr", -1))
    if ev == "mt1019_mgmttx":
        return "frame", "management frame sent by hostapd: " + rt.kind_name(f.get("fc", 0))
    if ev.startswith("drv_") or ev.startswith("rdev_") or ev.startswith("api_"):
        if ev in ("drv_return_void", "drv_return_bool", "drv_return_u32", "drv_return_u64", "rdev_return_void"):
            return None
        if ev in ("drv_return_int", "rdev_return_int"):
            m = re.search(r"returned:? (-?\d+)|- (-?\d+)\s*$", e["rest"])
            v = int(next(x for x in m.groups() if x is not None)) if m else 0
            return ("call", "%s %d" % (ev, v)) if v else None
        return "call", ev
    return None


def reduce(evs):
    """-> (header lines, [(ms, text)]) with runs collapsed"""
    seq, air = [], 0
    t0 = evs[0]["t"] if evs else 0.0
    for e in evs:
        if e["ev"] in AIR:
            air += 1
            continue
        s = step(e)
        if not s:
            continue
        ms, text = (e["t"] - t0) * 1000.0, s[1]
        if seq and seq[-1][1] == text:
            seq[-1][2] += 1
            continue
        seq.append([ms, text, 1])
    refused = sum(1 for x in seq if x[1].endswith("REFUSED"))
    beacons = sum(x[2] for x in seq if "tag beacon content" in x[1])
    header = ["# steps %d, frames received from the air %d (not in the sequence), firmware refusals %d, beacon "
              "template uploads %d" % (len(seq), air, refused, beacons)]
    return header, [(ms, text if n == 1 else "%s (x %d)" % (text, n)) for ms, text, n in seq]


def write_record(path_trace, out):
    header, seq = reduce(rt.load_trace(path_trace))
    lines = header + ["+%9.1f ms  %s" % (ms, t) for ms, t in seq]
    text = "\n".join(lines) + "\n"
    if out:
        with open(out, "w") as fh:
            fh.write(text)
    return text


def read_record(path):
    head, seq = [], []
    for line in open(path):
        line = line.rstrip("\n")
        if line.startswith("#"):
            head.append(line)
            continue
        m = re.match(r"^\+\s*(-?[\d.]+) ms  (.*)$", line)
        if m:
            seq.append((float(m.group(1)), m.group(2)))
    return head, seq


def compare(a, b, la="A", lb="B"):
    (ha, sa), (hb, sb) = a, b
    out = ["%s: %s" % (la, ha[0][2:] if ha else "?"), "%s: %s" % (lb, hb[0][2:] if hb else "?")]
    runs = re.compile(r" \(x \d+\)$")
    ta, tb = [runs.sub("", t) for _, t in sa], [runs.sub("", t) for _, t in sb]
    ops = [o for o in difflib.SequenceMatcher(None, ta, tb, autojunk=False).get_opcodes() if o[0] != "equal"]
    if not ops:
        out.append("the two sequences are the same, step for step (times aside)")
        return out
    tag, i1, i2, j1, j2 = ops[0]
    out.append("first difference after %d equal steps (%s):" % (i1, tag))
    for lab, s, i in ((la, sa, i1), (lb, sb, j1)):
        if i >= len(s):
            out.append("  %s: ends here" % lab)
        for ms, t in s[i:i + 6]:
            out.append("  %s +%.1f ms  %s" % (lab, ms, t))
    out.append("differences in all: %d" % len(ops))
    return out


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = ap.add_subparsers(dest="what", required=True)
    r = sub.add_parser("reduce")
    r.add_argument("trace")
    r.add_argument("--out")
    c = sub.add_parser("compare")
    c.add_argument("a")
    c.add_argument("b")
    c.add_argument("--label-a", default="A")
    c.add_argument("--label-b", default="B")
    a = ap.parse_args(argv)
    if a.what == "reduce":
        text = write_record(a.trace, a.out)
        if not a.out:
            sys.stdout.write(text)
        return 0
    print("\n".join(compare(read_record(a.a), read_record(a.b), a.label_a, a.label_b)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
