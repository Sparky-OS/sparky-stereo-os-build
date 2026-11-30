#!/usr/bin/env python3
"""The direct listener (row 1019, continuation 20) in this process: nl80211probe.listen_judge on synthetic scan
entries (a beacon heard in this scan, a probe answer, an entry from before the scan, the network at another
frequency, the control frequency's count and a dead control), visibility.judge_a10 reading the listener's lines, and a
count with a stand-in listener whose share heard per start is reported."""
import importlib.util
import io
import os
import struct
import sys
import tempfile
import time
from contextlib import redirect_stdout

HERE = os.path.dirname(os.path.abspath(__file__))


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, "..", path))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


np_ = load("np_", "nl80211probe.py")
vis = load("vis", "visibility.py")
bc = load("bc", "bringup-count.py")
fails = 0


def check(name, ok):
    global fails
    print("%s %s" % ("PASS" if ok else "FAIL", name))
    fails += 0 if ok else 1


def bss(freq, ssid, seen_ns, level=-43, presp=False, beacon=True):
    ies = bytes([0, len(ssid)]) + ssid.encode()
    d = {np_.BSS_FREQUENCY: struct.pack("I", freq), np_.BSS_INFORMATION_ELEMENTS: ies,
         np_.BSS_SIGNAL_MBM: struct.pack("i", level * 100), np_.BSS_LAST_SEEN_BOOTTIME: struct.pack("Q", seen_ns)}
    if beacon:
        d[np_.BSS_BEACON_IES] = ies
    if presp:
        d[np_.BSS_PRESP_DATA] = b""
    return d


t0 = time.clock_gettime_ns(time.CLOCK_BOOTTIME) - 50_000_000
S = "mt1019-bc-abcd1234"
out = np_.listen_judge([bss(5745, S, t0 + 35_000_000), bss(5220, "router", t0 + 10_000_000),
                        bss(5220, "other", t0 + 20_000_000)], S, 5745, 5220, t0)
print("\n".join(out))
check("a beacon heard in this scan: level, kind, time after the start",
      out[0] == "test 5745 MHz: heard in this scan (-43 dBm, from a beacon, last seen 35 ms after the start)")
check("the control's count is the liveness", "control 5220 MHz: 2 networks heard in this scan" in out and
      out[-1] == "verdict: heard")
check("no network name and no address in the lines", not any(x in "\n".join(out) for x in (S, "router", "other")))
out = np_.listen_judge([bss(5745, S, t0 - 5_000_000), bss(5220, "router", t0 + 1)], S, 5745, 5220, t0)
check("an entry from before the scan is not heard; a live control makes it 'not heard'",
      out[0] == "test 5745 MHz: not heard in this scan" and out[-1].startswith("verdict: not heard (listener alive: 1"))
out = np_.listen_judge([bss(5745, S, t0 + 5, presp=True, beacon=False)], S, 5745, 5220, t0)
check("a probe answer is named as such; the network heard proves the listener alive",
      "from a probe answer" in out[0] and out[-1] == "verdict: heard")
out = np_.listen_judge([], S, 5745, 5220, t0)
check("nothing heard anywhere gives no verdict, never 'not heard'",
      out[-1] == "verdict: no verdict (the control frequency heard nothing)")
out = np_.listen_judge([bss(5765, S, t0 + 5), bss(5220, "router", t0 + 1)], S, 5745, 5220, t0)
check("the network at another frequency is said", any(x.startswith("the network heard at another frequency: 5765")
                                                       for x in out) and out[-1].startswith("verdict: not heard"))
alive, hits = vis.judge_a10("listen: passive and flushed on 5745 and 5220 MHz; started after 0 busy retries; results "
                            "in 120 ms\ntest 5745 MHz: heard in this scan (-43 dBm, from a beacon, last seen 35 ms after "
                            "the start)\ncontrol 5220 MHz: 3 networks heard in this scan\nverdict: heard\n", 5745, 25)
check("visibility's A10 judge reads a listen: seen, alive 3", alive == 3 and hits and hits[0][0] == "seen")
alive, hits = vis.judge_a10("test 5745 MHz: not heard in this scan\ncontrol 5220 MHz: 0 networks heard in this scan\n"
                            "verdict: no verdict (the control frequency heard nothing)\n", 5745, 25)
check("a dead control reads as no verdict", "no verdict" in vis.read_text("A10", alive, hits))

n = {"k": 0}


def run(cmd):
    if cmd.startswith("listen"):
        n["k"] += 1
        heard = n["k"] % 3 != 0
        return ("test 5745 MHz: %s\ncontrol 5220 MHz: 3 networks heard in this scan\n" % (
            "heard in this scan (-43 dBm, from a beacon, last seen 35 ms after the start)" if heard
            else "not heard in this scan"))
    return ""


class NM:
    def start(self):
        return "wlan9 as found: Wi-Fi enabled, state 30, autoconnect yes, no connection"

    def add(self, con, ssid, ch):
        return True

    def activate(self, con):
        return True

    def up(self, con, ssid, ch):
        return True

    def delete(self, con):
        pass

    def disconnect(self):
        pass

    def end(self, cons):
        return True, "baseline: as found (Wi-Fi enabled, state 30, autoconnect yes, no connection)"


os.environ["MAIN_SESSION_RUNS_THIS"] = "1"
d = tempfile.mkdtemp()
with redirect_stdout(io.StringIO()):
    rc = bc.main(["--iface", "wlan9", "--channels", "149", "--modes", "cold", "--count", "2", "--out", d, "--no-mib",
                  "--a10", "listen {ssid} {freq} 5220"], run=run, sleep=lambda s: None, nm=NM(),
                 clock=time.monotonic, now=lambda: "12:00:00")
text = open(os.path.join(d, "summary.txt")).read()
print(text)
check("six listens per start by default, the share per start in each line", text.count("A10 heard 4 of 6") == 2)
check("the shares and the total in the counts", "share heard per start (A10 listens): 4/6, 4/6; in all 8 of 12 listens"
      in text)
per = open(os.path.join(d, "bringup-001", "summary.txt")).read()
check("each listen on its own line in the start's summary", per.count("listen ") == 6 and
      "A10: heard in 4 of 6 listens with a live control" in per)
print("%d failed" % fails)
sys.exit(1 if fails else 0)
