#!/usr/bin/env python3
"""visibility.py in this process (row 1019, continuation 18): stand-in watchers (fresh, stale, another frequency, a
list with nothing fresh, ages with either decimal mark), the A10's ssid-seen output, and whole runs with a stand-in
NetworkManager, registers and clock: verdicts per read, the card's own transmit time beside every read (beacons on
5 GHz, none counted on 2.4 GHz, "sent nothing" at zero), a counter that is not there said so, no network name and no
address in the output, each profile brought up over the previous one, the end step called with what is left, and
exit 5 when the baseline is not as found."""
import importlib.util
import io
import os
import sys
import tempfile
from contextlib import redirect_stdout

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("vis", os.path.join(HERE, "..", "visibility.py"))
vis = importlib.util.module_from_spec(spec)
spec.loader.exec_module(vis)
fails = 0


def check(name, ok):
    global fails
    print("%s %s" % ("PASS" if ok else "FAIL", name))
    fails += 0 if ok else 1


HEAD = "    BSSID              Frequency      RSSI           Age(sec)     SSID                                 Flags\n"


def row(f, rssi, age, ssid):
    return "  02:11:22:33:44:%02x  %d  %d  %s  %s  [ESS]\n" % (f % 256, f, rssi, age, ssid)


check("ages: 8,878 and 8.878 and 1.234,5 and >1000.0 and junk",
      vis.parse_age("8,878") == 8.878 and vis.parse_age("8.878") == 8.878 and vis.parse_age("1.234,5") == 1234.5
      and vis.parse_age(">1000.0") == 1000.0 and vis.parse_age("x") is None)
S = "mt1019-vis-abcd1234"
alive, hits = vis.judge_phone(HEAD + row(5745, -36, "3,2", S) + row(5220, -60, "4.0", "other"), S, 5745, 25)
check("phone: a fresh entry at the channel's frequency is seen", alive == 2 and hits[0][0] == "seen")
alive, hits = vis.judge_phone(HEAD + row(5745, -36, "120.5", S) + row(5220, -60, "4.0", "other"), S, 5745, 25)
check("phone: an old entry is stale, not counted (the stale-list trap)", hits[0][0] == "stale, not counted" and alive == 1)
alive, hits = vis.judge_phone(HEAD + row(5220, -40, "2.0", S), S, 5745, 25)
check("phone: an entry at another frequency is said so (a reused name)", hits[0][0] == "at another frequency")
alive, hits = vis.judge_phone(HEAD + row(5220, -60, ">1000.0", "other"), S, 5745, 25)
check("phone: nothing fresh listed gives no verdict", alive == 0 and "no verdict" in vis.read_text("phone", alive, hits))
alive, hits = vis.judge_phone("", S, 5745, 25)
check("phone: an empty list gives no verdict", "no verdict" in vis.read_text("phone", alive, hits))
alive, hits = vis.judge_a10("match at 5745 MHz, -38 dBm, age 1200 ms\nfresh entries of any network: 7 (age under 25000 ms)\n",
                            5745, 25)
check("A10: a fresh match is seen, the watcher alive", alive == 7 and hits[0][0] == "seen")
alive, hits = vis.judge_a10("fresh entries of any network: 5 (age under 25000 ms)\n", 5220, 25)
check("A10: alive and no match is 'not seen'", "not seen (watcher alive: 5" in vis.read_text("A10", alive, hits))


class Regs:
    def __init__(self, us):
        self.us, self.closed = us, False

    def control(self):
        return True, 0x7922

    def word(self, a):
        assert a == vis.TX_WORD
        return self.us

    def close(self):
        self.closed = True


class NM:
    def __init__(self, end_ok=True):
        self.calls, self.end_ok = [], end_ok

    def start(self):
        self.calls.append(("start",))
        return "wlan9 as found: Wi-Fi enabled, state 30, autoconnect yes, no connection\nwlan9 autoconnect held off"

    def up(self, con, ssid, ch):
        self.calls.append(("up", con, ssid, ch))
        return True

    def delete(self, con):
        self.calls.append(("delete", con))

    def end(self, cons):
        self.calls.append(("end", tuple(cons)))
        return self.end_ok, "baseline: as found (Wi-Fi enabled, state 30, autoconnect yes, no connection)" \
            if self.end_ok else "baseline: NOT as found: a Wi-Fi connection is up after the run"


def run(cmd):
    if cmd.startswith("list"):
        ssid = cmd.split("SSID=")[1].split()[0]
        return HEAD + row(5745, -35, "2,5", ssid) + row(5220, -61, "3.0", "router")
    if cmd.startswith("a10"):
        return "fresh entries of any network: 4 (age under 25000 ms)\n"
    return ""


def whole(channels, us=3900, regs_factory=None, nm=None, extra=()):
    t = [0.0]

    def clock():
        t[0] += 1.0
        return t[0]
    nm = nm or NM()
    regs = Regs(us)
    os.environ["MAIN_SESSION_RUNS_THIS"] = "1"
    with tempfile.TemporaryDirectory() as d:
        out = os.path.join(d, "vis.txt")
        with redirect_stdout(io.StringIO()):
            rc = vis.main(["--iface", "wlan9", "--channels", channels, "--out", out, "--reads", "2", "--phone-scan",
                           "scan", "--phone-list", "list SSID={ssid}", "--a10", "a10 {ssid} {freq}"] + list(extra),
                          run=run, regs_factory=regs_factory or (lambda: regs), sleep=lambda s: None, nm=nm, clock=clock)
        return rc, open(out).read(), nm, regs


rc, text, nm, regs = whole("149 1")
print(text)
check("two channels, two reads each", text.count("## channel") == 2 and text.count("read ") == 4)
check("149: phone seen, A10 alive and not seen", "read 1: phone: seen (-35 dBm, 2.5 s old)" in text and
      "A10: not seen (watcher alive: 4" in text)
check("1: the phone's entry at 5745 MHz is said to be at another frequency",
      "an entry at another frequency (5745 MHz" in text)
check("5 GHz: the card's transmit time beside every read, as beacons", text.count("about 9.8 beacons a second") == 2
      and "3.9 ms of its own transmit time" in text)
check("2.4 GHz: milliseconds only, no beacon count", text.count("a 2.4 GHz beacon's airtime is not measured") == 2)
check("no network name and no address in the output", "mt1019-vis-" not in text and "router" not in text and
      not vis.MAC.search(text))
ups = [c for c in nm.calls if c[0] == "up"]
check("a new name for every channel", len(ups) == 2 and ups[0][2] != ups[1][2])
check("each profile brought up over the previous one, then the previous deleted",
      nm.calls.index(("up",) + ups[1][1:]) < nm.calls.index(("delete", "mt1019-vis-1")))
check("the end step gets what is left, the baseline lines are in the output, exit 0",
      nm.calls[-1] == ("end", ("mt1019-vis-2",)) and "# baseline: as found" in text and "# wlan9 as found" in text
      and rc == 0 and regs.closed)
rc, text, _, _ = whole("44", us=0)
check("zero transmit time: 'sent nothing' said beside the read", text.count("by its own count it sent nothing") == 2)


def no_debugfs():
    raise OSError("no mt76 debugfs for wlan9 (/sys/kernel/debug/ieee80211/phy9/mt76)")


rc, text, _, _ = whole("149", regs_factory=no_debugfs)
check("a counter that is not there is said, the reads carry no card line",
      "# the card's own count: not available: no mt76 debugfs" in text and "card:" not in text)
rc, text, _, _ = whole("149", nm=NM(end_ok=False))
check("baseline not as found: said and exit 5", rc == 5 and "NOT as found" in text)
check("fill: only {ssid} and {freq} are filled, an awk program's braces stay",
      vis.fill("adb shell cmd wifi list-scan-results | awk '{f=1} {print $1}' # {ssid} {freq}", "N", 5745)
      == "adb shell cmd wifi list-scan-results | awk '{f=1} {print $1}' # N 5745")


rc, text, nm, _ = whole("149", extra=["--phone-list", "list SSID={ssid} | awk '{f=1} {print}'"])
check("a watcher command holding braces runs (continuation 19's KeyError)", "read 1: phone: seen" in text and rc == 0)


def boom(cmd):
    if cmd.startswith("a10"):
        raise RuntimeError("watcher exploded")
    return run(cmd)


t = [0.0]
nm2 = NM()
with tempfile.TemporaryDirectory() as d:
    out = os.path.join(d, "vis.txt")
    with redirect_stdout(io.StringIO()):
        rc = vis.main(["--iface", "wlan9", "--channels", "149 36", "--out", out, "--reads", "2", "--phone-scan", "scan",
                       "--phone-list", "list SSID={ssid}", "--a10", "a10 {ssid}"],
                      run=boom, regs_factory=lambda: Regs(3900), sleep=lambda s: None, nm=nm2,
                      clock=lambda: t.__setitem__(0, t[0] + 1) or t[0])
    text = open(out).read()
check("an error mid-run: the end step still runs, the file is written, the stop said, exit 6",
      rc == 6 and nm2.calls[-1] == ("end", ("mt1019-vis-1",)) and "the step stopped before its end (RuntimeError" in text
      and "# baseline: as found" in text)
print("%d failed" % fails)
sys.exit(1 if fails else 0)
