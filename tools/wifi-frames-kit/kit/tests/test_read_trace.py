#!/usr/bin/env python3
"""Unit test of read-trace.py on a synthetic trace whose probe lines follow the kernel's documented output form
(Documentation/trace/kprobetrace.rst) and whose words follow mt76_connac2_mac.h; no MT7922 needed.
One attempt: a ROC request (token 7), a grant for token 6 (stale) then token 7 on channel 36 with status 0, three
tries whose status records say ACK timeout at 17 dBm on antenna 0x1 with the shared-antenna bit, then the timeout."""
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
READER = os.path.join(HERE, "..", "read-trace.py")


def line(t, ev, rest, task="wpa_supplicant", pid=245):
    return "%16s-%-5d [001] d.... %12.6f: %s: %s\n" % (task, pid, t, ev, rest)


def txd(pid):
    w1 = (1 << 31) | (0 << 24) | 5              # long format, own MAC 0, wlan index 5
    w2 = (1 << 31) | (0 << 4) | 0xb             # FIX_RATE, management, subtype 0xb (auth)
    w3 = 15 << 11                               # 15 tries left
    w5 = (1 << 10) | pid                        # status to host, PID
    w6 = (1 << 2) | ((1 << 6) | 11) << 16       # fixed bandwidth, OFDM 6 Mb/s (mode 1, index 11)
    return "(mt76_connac_write_hw_txp+0x0/0x1b0 [mt76_connac_lib]) w0=0x0 w1=0x%x w2=0x%x w3=0x%x w5=0x%x w6=0x%x w7=0x0" % (
        w1, w2, w3, w5, w6)


def txs(pid, acked):
    t0 = (0 if acked else (1 << 16)) | ((1 << 6) | 11)   # ACK_TIMEOUT unless acked, rate OFDM 6
    t1 = 17                                             # power 17
    t2 = (1 << 26) | (5 << 16) | 40                      # shared antenna, wcid 5, delay 40
    t3 = (pid << 24) | 0x1                              # PID, antenna 0x1
    return "(mt7921_mac_add_txs+0x0/0x150 [mt7921_common]) t0=0x%x t1=0x%x t2=0x%x t3=0x%x t4=0x0" % (t0, t1, t2, t3)


def grant(token):
    return ("(mt7921_mcu_rx_event+0x0/0x2a0 [mt7921_common]) eid=39 option=7 tag=0 bss=0 token=%d status=0 chan=36 "
            "band=2 bw=0 reqtype=0 dbdc=0 maxint=1000" % token)


def build(acked):
    out = ["# tracer: nop\n"]
    out.append(line(10.0, "tracing_mark_write", "mt1019-trace: start", "bash", 300))
    out.append(line(12.000, "rdev_deauth", "phy0, netdev:wlan0(3), bssid: addr-1, reason: 3, local_state_change:0"))
    out.append(line(14.000, "console", "wlan0: authenticate with addr-1 (local address=card)"))
    out.append(line(14.001, "drv_mgd_prepare_tx", "phy0 vif:wlan0(2) duration: 0, subtype:0xb0, success:0"))
    out.append(line(14.002, "mt1019_setroc", "(mt7921_mcu_set_roc+0x0/0x150 [mt7921_common]) freq=5180 duration=1000 type=0 token=7"))
    out.append(line(14.003, "mt1019_mcurx", grant(6), "irq/90", 90))
    out.append(line(14.017, "mt1019_mcurx", grant(7), "irq/90", 90))
    out.append(line(14.017, "drv_return_void", "phy0"))
    t = 14.018
    for i, pid in enumerate((10, 11, 12)):
        out.append(line(t, "console", "wlan0: send auth to addr-1 (try %d/3)" % (i + 1)))
        out.append(line(t + 0.0005, "mt1019_txd", txd(pid), "kworker/u8:2", 39))
        out.append(line(t + 0.010, "mt1019_txs", txs(pid, acked and i == 0), "irq/90", 90))
        if acked:
            break
        t += 0.011
    if acked:
        out.append(line(14.035, "console", "wlan0: authenticated"))
    else:
        out.append(line(t + 0.001, "console", "wlan0: authentication with addr-1 timed out"))
    return "".join(out)


def run(text):
    with tempfile.TemporaryDirectory() as d:
        p = os.path.join(d, "trace.txt")
        with open(p, "w") as fh:
            fh.write(text)
        return subprocess.run([sys.executable, "-I", READER, p, "--phy", "phy0", "--netdev", "wlan0"],
                              capture_output=True, text=True, check=True).stdout


def run_ap(text, kernel_text, windows_text, offset):
    with tempfile.TemporaryDirectory() as d:
        p, k, w = (os.path.join(d, n) for n in ("trace.txt", "kernel.txt", "windows.txt"))
        for path, body in ((p, text), (k, kernel_text), (w, windows_text)):
            with open(path, "w") as fh:
                fh.write(body)
        return subprocess.run([sys.executable, "-I", READER, p, "--kernel", k, "--phy", "phy0", "--netdev", "wlan0",
                               "--windows", w, "--clock-offset", str(offset)],
                              capture_output=True, text=True, check=True).stdout


def build_ap():
    """the card (phy0, wlan0) as access point; a peer radio (phy1, wlan1) on the same machine joins it twice: the first
    join is answered and reaches state 4, the second gets an authentication reply the peer never acknowledges"""
    out = ["# tracer: nop\n", line(10.0, "tracing_mark_write", "mt1019-trace: start", "bash", 300)]
    tx = "(cfg80211_mlme_mgmt_tx+0x4/0x510 [cfg80211]) fc=%d len=30 cookie=%d phy=\"%s\" dev=\"%s\""
    rx = "(cfg80211_rx_mgmt_ext+0x4/0x280 [cfg80211]) fc=%d freq=5180000 sig=-48 phy=\"%s\" dev=\"%s\""
    # the firmware's answer to the driver's efuse read at its start, for an unwritten block
    out.append(line(10.5, "mt1019_efuse", "(mt7921_mcu_parse_response+0x4/0x170 [mt7921_common]) cmd=66029 addr=0xa70 valid=0 d0=0x0 d1=0x0", "kworker/u8:3", 51))
    # firmware events: a unified command result, an extended thermal event, a legacy TX_DONE
    mcurx = "(mt7921_mcu_rx_event+0x0/0x2a0 [mt7921_common]) len=%d eid=%d option=%d ext=%d tag=0 bss=0 token=0 status=0 chan=0 band=0 bw=0 reqtype=0 dbdc=0 maxint=0"
    out.append(line(11.0, "mt1019_mcurx", mcurx % (40, 1, 2, 0), "irq/90", 90))
    out.append(line(11.1, "mt1019_mcurx", mcurx % (60, 0xed, 0, 0x22), "irq/90", 90))
    out.append(line(11.2, "mt1019_mcurx", mcurx % (64, 0xed, 0, 0x22), "irq/90", 90))
    out.append(line(11.3, "mt1019_mcurx", mcurx % (100, 0x0f, 0, 0), "irq/90", 90))
    # join 1, 14.0 to 15.0
    out.append(line(14.100, "mt1019_mgmtrx", rx % (0xb0, "phy0", "wlan0"), "irq/90", 90))
    out.append(line(14.101, "mt1019_mgmttx", tx % (0xb0, 5, "phy0", "wlan0")))
    out.append(line(14.101, "rdev_mgmt_tx", "phy0, wdev(1), freq: 5180, offchan: false, wait: 0, no cck: false, dont wait for ack: false"))
    out.append(line(14.1012, "mt1019_txd", txd(20), "kworker/u8:2", 39))
    out.append(line(14.102, "mt1019_txs", txs(20, True), "irq/90", 90))
    out.append(line(14.103, "cfg80211_mgmt_tx_status", "wdev(1), cookie: 5, ack: true"))
    out.append(line(14.104, "drv_sta_state", "phy0 vif:wlan0(3) sta:addr-1 state: 1->2"))
    out.append(line(14.110, "mt1019_mgmtrx", rx % (0x00, "phy0", "wlan0"), "irq/90", 90))
    out.append(line(14.111, "mt1019_mgmttx", tx % (0x10, 6, "phy0", "wlan0")))
    out.append(line(14.113, "cfg80211_mgmt_tx_status", "wdev(1), cookie: 6, ack: true"))
    out.append(line(14.114, "drv_sta_state", "phy0 vif:wlan0(3) sta:addr-1 state: 2->3"))
    out.append(line(14.150, "drv_sta_state", "phy0 vif:wlan0(3) sta:addr-1 state: 3->4"))
    # the card radio's P2P device gets a copy (no netdev: the kernel prints dev=(fault)): not counted twice
    out.append(line(14.1001, "mt1019_mgmtrx", "(cfg80211_rx_mgmt_ext+0x4/0x280 [cfg80211]) fc=176 freq=5180000 sig=-48 phy=\"phy0\" dev=(fault)", "irq/90", 90))
    # the peer radio's own frame on the same machine: not the card's
    out.append(line(14.120, "mt1019_mgmttx", tx % (0xd0, 5, "phy1", "wlan1")))
    # join 2, 20.0 to 21.0: the reply is never acknowledged
    out.append(line(20.100, "mt1019_mgmtrx", rx % (0xb0, "phy0", "wlan0"), "irq/90", 90))
    out.append(line(20.101, "mt1019_mgmttx", tx % (0xb0, 7, "phy0", "wlan0")))
    out.append(line(20.1012, "mt1019_txd", txd(21), "kworker/u8:2", 39))
    out.append(line(20.102, "mt1019_txs", txs(21, False), "irq/90", 90))
    out.append(line(20.110, "cfg80211_mgmt_tx_status", "wdev(1), cookie: 7, ack: false"))
    kernel = ("[   14.090000] guest kernel: wlan1: authenticate with addr-2 (local address=addr-3)\n"
              "[   14.091000] guest kernel: wlan1: send auth to addr-2 (try 1/3)\n"
              "[   14.105000] guest kernel: wlan1: authenticated\n")
    off = 1000.0
    windows = "1 %d %d connected\n2 %d %d failed\n" % ((14.0 + off) * 1e6, (15.0 + off) * 1e6, (20.0 + off) * 1e6,
                                                     (21.0 + off) * 1e6)
    return "".join(out), kernel, windows, off


def main():
    fails = 0

    def check(name, cond):
        nonlocal fails
        print(("PASS " if cond else "FAIL ") + name)
        fails += not cond

    red = run(build(acked=False))
    att = [l for l in red.splitlines() if l.startswith("attempt ")]
    check("one attempt", len(att) == 1)
    a = att[0] if att else ""
    check("ROC wait from prepare_tx to its return: 16 ms", "ROC wait 16 ms" in a)
    check("request token 7 on 5180 MHz", "req tok 7 5180 MHz type 0" in a)
    check("both grants listed, the stale token 6 first", a.find("GRANT tok 6") != -1 and a.find("GRANT tok 6") < a.find("GRANT tok 7"))
    check("grant fields: status 0, channel 36, band 2, length 1000", "GRANT tok 7 st 0 ch 36 band 2 req 0 dbdc 0 len 1000" in a)
    check("three tries, each with an ACK timeout at power 17, antenna 0x1, shared antenna",
          a.count("ack-timeout (pwr 17, OFDM 6 Mb/s, ant 0x1, SHARED-ANT, delay 40)") == 3)
    check("timeout outcome", a.endswith("| timeout"))
    check("since deauth 2.00 s", "since deauth 2.00 s" in a)
    green = run(build(acked=True))
    g = [l for l in green.splitlines() if l.startswith("attempt ")]
    check("green: answered at try 1 with an acked status", len(g) == 1 and "acked (pwr 17" in g[0] and "answered at try 1" in g[0])
    tr, kern, wins, off = build_ap()
    ap = run_ap(tr, kern, wins, off)
    check("access point run: the peer radio's kernel lines are no attempt of the card's",
          not [l for l in ap.splitlines() if l.startswith("attempt ")])
    j = {l.split(":", 1)[0]: l for l in ap.splitlines() if l.startswith("join ")}
    j1, j2 = j.get("join 1", ""), j.get("join 2", "")
    check("join 1: heard auth and assoc-req at -48 dBm", "card heard assoc-req 1 (-48 dBm), auth 1 (-48 dBm)" in j1)
    check("join 1: sent auth and assoc-resp, acknowledged (paired by cookie)",
          "card sent assoc-resp 1 (acked 1, not acked 0), auth 1 (acked 1, not acked 0)" in j1)
    check("join 1: the peer radio's own frame is left out", "deauth" not in j1)
    check("join 1: station state reached 4 (authorized)", "station state reached 4" in j1)
    check("join 1: the auth reply's descriptor and acked status attached", "frames: auth OFDM 6 Mb/s: acked (pwr 17" in j1)
    check("join 2: the auth reply not acknowledged, its status an ACK timeout",
          "card sent auth 1 (acked 0, not acked 1)" in j2 and "ack-timeout (pwr 17" in j2)
    check("join 2: no station state", "station state reached none" in j2)
    check("firmware events: the unified result named, with its length",
          "event UNI RESULT (eid 0x01, unified): 1, length 40, first at 11.000 s" in ap)
    check("firmware events: the extended thermal event named, two lengths",
          "event EXT THERMAL_PROTECT (eid 0xed, ext 0x22): 2, length 60 to 64" in ap)
    check("firmware events: TX_DONE named", "event TX_DONE (eid 0x0f): 1, length 100" in ap)
    check("the efuse answer laid out with its valid flag", "efuse block 0xa70: valid 0, bytes 0000000000000000 0000000000000000" in ap)
    print("%d failed" % fails)
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
