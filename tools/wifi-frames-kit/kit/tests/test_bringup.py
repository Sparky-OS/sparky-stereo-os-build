#!/usr/bin/env python3
"""bringup-records.py and bringup-count.py in this process (row 1019, continuation 19): a trace reduced to its steps
(commands with their tags, a refused answer, the record calls, power ownership collapsed, frames from the air kept out
of the sequence), two records compared to their first difference, and whole counts with stand-ins for NetworkManager,
the tracer, the registers and watchers that see every other bring-up: the order of the steps in each mode, the
verdicts and counts, the records compared, nothing private written, the end step on a stop."""
import importlib.util
import io
import os
import sys
import tempfile
from contextlib import redirect_stdout

HERE = os.path.dirname(os.path.abspath(__file__))


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, "..", path))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


br = load("br", "bringup-records.py")
bc = load("bc", "bringup-count.py")
fails = 0


def check(name, ok):
    global fails
    print("%s %s" % ("PASS" if ok else "FAIL", name))
    fails += 0 if ok else 1


def tl(ts, ev, rest):
    return "    kworker/u8:1-123 [002] b.... %.6f: %s: %s\n" % (ts, ev, rest)


def trace(refuse=False):
    t = tl(100.0, "mt1019_hwscan", "(mt76_connac_mcu_hw_scan+0x4/0x200 [mt76_connac_lib])")
    t += tl(100.001, "mt1019_cancelscan", "(mt76_connac_mcu_cancel_hw_scan+0x4/0x80 [mt76_connac_lib])")
    t += tl(100.002, "mt1019_fwown", "(mt792xe_mcu_fw_pmctrl+0x4/0x80 [mt792x_lib])")
    t += tl(100.003, "mt1019_drvown", "(__mt792xe_mcu_drv_pmctrl+0x4/0x80 [mt792x_lib])")
    t += tl(100.004, "mt1019_drvown", "(__mt792xe_mcu_drv_pmctrl+0x4/0x80 [mt792x_lib])")
    t += tl(100.010, "mt1019_adddev", "(mt76_connac_mcu_uni_add_dev+0x4/0x300 [mt76_connac_lib]) enable=1 omac=0 "
                                      "bandidx=0 wcid=19 own=card")
    t += tl(100.011, "mt1019_rx", "(ieee80211_rx_list+0x4/0x80 [mac80211]) freq=5745 band=1 signal=-50 fc=128")
    t += tl(100.020, "mt1019_addbss", "(mt76_connac_mcu_uni_add_bss+0x4/0x300 [mt76_connac_lib]) enable=1 wcid=19 "
                                      "vtype=3 bssid=card ctxfreq=5745 phyfreq=5745")
    t += tl(100.021, "mt1019_mcucmd", "(mt76_mcu_skb_send_and_get_msg+0x4/0x80 [mt76]) cmd=131074 len=72 wait=1 "
                                      "btag=0 stag=0")
    t += tl(100.022, "mt1019_mcurx", "(mt7921_mcu_rx_event+0x4/0x410 [mt7921_common]) len=20 eid=1 seq=5 option=2 "
                                     "ext=0 cid=2 st=%d tag=%d" % ((0xc0000001, 1) if refuse else (0, 0)))
    t += tl(100.030, "drv_return_int", "phy0 - 0")
    t += tl(100.031, "drv_return_int", "phy0 - -16")
    t += tl(100.040, "mt1019_mcucmd", "(mt76_mcu_skb_send_and_get_msg+0x4/0x80 [mt76]) cmd=131074 len=560 wait=1 "
                                      "btag=7 stag=0")
    t += tl(100.041, "mt1019_mcurx", "(mt7921_mcu_rx_event+0x4/0x410 [mt7921_common]) len=20 eid=1 seq=6 option=2 "
                                     "ext=0 cid=2 st=0 tag=0")
    t += tl(100.050, "mt1019_mcucmd", "(mt76_mcu_skb_send_and_get_msg+0x4/0x80 [mt76]) cmd=262166 len=12 wait=0 "
                                      "btag=0 stag=0")
    return t


with tempfile.TemporaryDirectory() as d:
    p = os.path.join(d, "trace.txt")
    open(p, "w").write(trace())
    text = br.write_record(p, os.path.join(d, "a.txt"))
    print(text)
    check("reduce: frames from the air counted, kept out of the sequence",
          "frames received from the air 1" in text and "fc=128" not in text and "5745 band" not in text)
    check("reduce: power ownership runs collapsed", "power: the driver takes the chip (x 2)" in text)
    check("reduce: a beacon template upload named by its tag", "UNI BSS_INFO_UPDATE len 560, tag beacon content, waits"
          in text and "beacon template uploads 1" in text)
    check("reduce: a CE command named", "CE SET_BSS_CONNECTED len 12, no wait" in text)
    check("reduce: the BSS record call with its frequencies", "BSS record: enable 1, type 3, channel context 5745 MHz"
          in text)
    check("reduce: a zero return left out, a non-zero one kept", "drv_return_int -16" in text and
          "drv_return_int 0" not in text)
    check("reduce: no address", "card" not in text.replace("by the card", ""))
    open(p, "w").write(trace(refuse=True))
    text_b = br.write_record(p, os.path.join(d, "b.txt"))
    check("reduce: a refused answer marked with its command and whole status",
          "UNI RESULT for UNI BSS_INFO_UPDATE, status 0xc0000001 REFUSED" in text_b and "firmware refusals 1" in text_b)
    out = br.compare(br.read_record(os.path.join(d, "a.txt")), br.read_record(os.path.join(d, "b.txt")), "seen 1",
                     "unseen 2")
    print("\n".join(out))
    check("compare: the first difference after the equal steps, both sides shown",
          any(x.startswith("first difference after") for x in out) and
          any("unseen 2" in x and "REFUSED" in x for x in out) and any("seen 1" in x and "status 0x00000000" in x
                                                                       for x in out))
    out = br.compare(br.read_record(os.path.join(d, "a.txt")), br.read_record(os.path.join(d, "a.txt")))
    check("compare: two equal records said to be equal", "the two sequences are the same" in out[-1])

check("verdict: a dead watcher gives no verdict, a live one 'unseen', any sighting 'seen'",
      bc.verdict_of([[("phone", 0, False)]]) == "no verdict" and bc.verdict_of([[("phone", 3, False)]]) == "unseen"
      and bc.verdict_of([[("phone", 3, False)], [("A10", 0, True)]]) == "seen")
check("hop channel defaults", bc.hop_default(149) == 157 and bc.hop_default(157) == 149 and bc.hop_default(6) == 1
      and bc.hop_default(1) == 6)

HEAD = "    BSSID              Frequency      RSSI           Age(sec)     SSID                                 Flags\n"
state = {"seen": True}


def row(f, rssi, age, ssid):
    return "  02:11:22:33:44:%02x  %d  %d  %s  %s  [ESS]\n" % (f % 256, f, rssi, age, ssid)


def run(cmd):
    if cmd.startswith("list"):
        ssid = cmd.split("SSID=")[1].split()[0]
        return HEAD + (row(5745, -35, "2.5", ssid) if state["seen"] else "") + row(5220, -61, "3.0", "router")
    if cmd.startswith("a10"):
        return "fresh entries of any network: 4 (age under 25000 ms)\n"
    return ""


def tracer(iface, outdir, con, seconds):
    n = int(os.path.basename(outdir).split("-")[1])
    state["seen"] = n % 2 == 1
    os.makedirs(os.path.join(outdir, "trace"), exist_ok=True)
    open(os.path.join(outdir, "trace", "trace.txt"), "w").write(trace(refuse=not state["seen"]))
    return True, True


class NM:
    def __init__(self, boom_at=None):
        self.calls, self.boom_at = [], boom_at

    def start(self):
        self.calls.append(("start",))
        return "wlan9 as found: Wi-Fi enabled, state 30, autoconnect yes, no connection"

    def add(self, con, ssid, ch):
        self.calls.append(("add", con, ch))
        if self.boom_at and con == self.boom_at:
            raise RuntimeError("nmcli vanished")
        return True

    def activate(self, con):
        self.calls.append(("activate", con))
        return True

    def up(self, con, ssid, ch):
        self.calls.append(("up", con, ch))
        return True

    def delete(self, con):
        self.calls.append(("delete", con))

    def disconnect(self):
        self.calls.append(("disconnect",))

    def end(self, cons):
        self.calls.append(("end", tuple(cons)))
        return True, "baseline: as found (Wi-Fi enabled, state 30, autoconnect yes, no connection)"


class Regs:
    def control(self):
        return True, 0x7922

    def word(self, a):
        return 3900

    def close(self):
        pass


def count(extra, nm, use_trace=True):
    t = [0.0]

    def clock():
        t[0] += 1.0
        return t[0]
    os.environ["MAIN_SESSION_RUNS_THIS"] = "1"
    d = tempfile.mkdtemp()
    args = ["--iface", "wlan9", "--channels", "149", "--modes", "cold hop", "--count", "2", "--out", d, "--reads", "1",
            "--phone-scan", "scan", "--phone-list", "list SSID={ssid} | awk '{print}'", "--a10", "a10 {ssid}"] + extra
    if use_trace:
        args.append("--trace")
    with redirect_stdout(io.StringIO()):
        rc = bc.main(args, run=run, regs_factory=Regs, sleep=lambda s: None, nm=nm, clock=clock, tracer=tracer,
                     now=lambda: "12:00:00")
    return rc, d, open(os.path.join(d, "summary.txt")).read()


nm = NM()
rc, d, text = count([], nm)
print(text)
check("four bring-ups, one line each", text.count("| channel 149 |") == 4)
check("counts per mode: seen 1, unseen 1", "channel 149, cold: seen 1, unseen 1" in text and
      "channel 149, hop: seen 1, unseen 1" in text)
check("records compared per mode, the refusal is the first difference",
      text.count("records compared: bring-up") == 2 and "REFUSED" in text and "first difference after" in text)
c = nm.calls
i_add1 = c.index(("add", "mt1019-bc-1", 149))
check("cold: the card disconnected before the bring-up", c.index(("disconnect",)) < i_add1)
i_help = c.index(("up", "mt1019-bc-3-h", 157))
check("hop: the helper on 157 brought up over the previous network, then the network over the helper",
      i_help < c.index(("add", "mt1019-bc-3", 149)) and c.index(("delete", "mt1019-bc-2")) > i_help and
      c.index(("delete", "mt1019-bc-3-h")) > c.index(("add", "mt1019-bc-3", 149)))
check("the end step gets what is left, exit 0", c[-1] == ("end", ("mt1019-bc-4",)) and rc == 0)
per = open(os.path.join(d, "bringup-002", "summary.txt")).read()
check("each bring-up's own summary and record", "mode cold" in per and "unseen" in per and
      os.path.isfile(os.path.join(d, "bringup-002", "record.txt")))
alltext = text + "".join(open(os.path.join(d, x, "summary.txt")).read() for x in os.listdir(d) if x.startswith("bring"))
check("no network name and no address anywhere",
      "mt1019-bc-" not in alltext and "router" not in alltext and not bc.vis.MAC.search(alltext))
check("the card's own count beside every read", alltext.count("ms of its own transmit time") >= 4)
rc, d, text = count([], NM(boom_at="mt1019-bc-3"))
check("a stop mid-count: the end step runs, the stop is said, exit 6",
      rc == 6 and "the count stopped before its end (RuntimeError" in text and "# baseline: as found" in text)
rc, d, text = count([], NM(), use_trace=False)
check("without --trace: no record, nothing compared, the counts still made",
      "records compared" not in text and "channel 149, cold: seen" in text)
print("%d failed" % fails)
sys.exit(1 if fails else 0)
