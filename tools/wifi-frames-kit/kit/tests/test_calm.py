#!/usr/bin/env python3
"""The calm step (row 1019, continuation 22) in this process: nl80211probe.occupancy_lines and coverage on synthetic
scans (an 80 MHz block over 36 to 48, a 40 MHz pair, a network on 157's block, a no-IR channel, every channel
covered), calm-step.py with a stand-in station (its six parts, the listen share, the phone's minutes, nothing private
in the file, the end step), and its stop when the profile's secret cannot be read (peer-join.sh's refusal of --hold
without an address needs root: guest scenario calm)."""
import importlib.util
import io
import os
import struct
import subprocess
import sys
import tempfile
from contextlib import redirect_stdout

HERE = os.path.dirname(os.path.abspath(__file__))


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, "..", path))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


np_ = load("np_", "nl80211probe.py")
cs = load("cs", "calm-step.py")
fails = 0


def check(name, ok):
    global fails
    print("%s %s" % ("PASS" if ok else "FAIL", name))
    fails += 0 if ok else 1


def el(eid, body):
    return bytes([eid, len(body)]) + body


def bss(freq, level, ht=None, vht=None, age=1000):
    ies = b""
    if ht:
        ies += el(61, bytes([ht[0], ht[1]]) + bytes(20))
    if vht:
        ies += el(192, bytes(vht) + bytes(2))
    return {np_.BSS_FREQUENCY: struct.pack("I", freq), np_.BSS_SIGNAL_MBM: struct.pack("i", level * 100),
            np_.BSS_SEEN_MS_AGO: struct.pack("I", age), np_.BSS_BEACON_IES: ies}


check("coverage: HT with no 40 MHz use is its primary only", np_.coverage(5180, el(61, bytes([36, 0x01]) + bytes(20)))[2]
      == {36})
check("coverage: a 40 MHz pair above", np_.coverage(5220, el(61, bytes([44, 0x05]) + bytes(20)))[2] == {44, 48})
check("coverage: an 80 MHz block centred on 42", np_.coverage(5220, el(61, bytes([44, 0x05]) + bytes(20)) +
                                                              el(192, bytes([1, 42, 0, 0, 0])))[2] == {36, 40, 44, 48})
table = {np_.mhz_of(c): [] for c in (36, 40, 44, 48, 149, 153, 157, 161, 165)}
table[np_.mhz_of(165)] = ["no-IR"]
router = bss(5220, -58, (44, 0x05), (1, 42, 0))
weak = bss(5180, -88, (36, 0x05), (1, 42, 0))
lines, ch = np_.occupancy_lines([router, weak], [36, 40, 44, 48, 149, 153, 157, 161, 165], table)
print("\n".join(lines))
check("36 to 48 covered by both networks, the router's primary named", "channel 44: covered by 2 networks: its primary, "
      "primary 44, 80 MHz, -58 dBm" in "\n".join(lines))
check("the highest free channel chosen (165 is no-IR here, so 161)", ch == 161 and lines[-1].startswith(
    "chosen: channel 161 (no other network covers it; the highest free channel first"))
lines165, ch165 = np_.occupancy_lines([router, weak], [36, 44, 149, 161, 165], {**table, np_.mhz_of(165): []})
check("with 165 usable, 165 first", ch165 == 165)
check("a no-IR channel is not a candidate", "channel 165: not a candidate (no-IR in the radio's table)" in lines)
on157 = bss(5785, -80, (157, 0x07), (1, 155, 0))
lines, ch = np_.occupancy_lines([router, weak, on157], [36, 40, 44, 48, 149, 153, 157, 161], table)
check("with 149 to 161 covered too, the weakest overlap is chosen, the highest of equals",
      ch == 161 and "every candidate is covered; here the strongest overlapping network is the weakest, -80 dBm"
      in lines[-1])
lines, ch = np_.occupancy_lines([bss(5745, -40, (149, 0x05), (1, 155, 0), age=120000)], [149], table)
check("an entry older than a minute is not counted", ch == 149 and "no other network covers it" in lines[0])

SSID, PSK, MAC = "HomeHotspot", "correct horse battery", "02:11:22:33:44:55"
HEAD = "    BSSID              Frequency      RSSI           Age(sec)     SSID                                 Flags\n"


class NM:
    def __init__(self):
        self.started = False

    def start(self):
        self.started = True
        return "wlan9 as found: Wi-Fi enabled, state 30, autoconnect yes, no connection"


class St:
    def __init__(self, readable=True):
        self.nm, self.readable, self.calls, self.n = NM(), readable, [], 0

    def secrets(self, profile):
        return {"ssid": SSID, "psk": PSK, "key_mgmt": "wpa-psk"} if self.readable else None

    def scan(self, cands):
        return ("network 1 at 5220 MHz, -58 dBm, seen 900 ms ago:\n   HT operation: primary channel 44",
                "channel 149: no other network covers it\nchosen: channel 149 (no other network covers it)")

    def up(self, sec, ch):
        self.calls.append(("up", ch))
        return True

    def iface_lines(self):
        return "wlan9: 5745 MHz, width 20 MHz, centre 5745 MHz"

    def channel_view(self, s):
        return "busy 1.2 %% of the time; own transmit 4.6 ms a second (%d s)" % s

    def run(self, cmd, stdin=None, timeout=0):
        self.calls.append(("run", cmd.split()[0], stdin))
        if cmd.startswith("listen"):
            self.n += 1
            return "test 5745 MHz: %s\ncontrol 5220 MHz: 3 networks heard in this scan\nverdict: %s\n" % (
                ("heard in this scan (-43 dBm, from a beacon)", "heard") if self.n % 3 else
                ("not heard in this scan", "not heard (listener alive: 3 networks on the control frequency)"))
        if cmd.startswith("join"):
            return "join 1: connected after 3100 ms; held 300 s\nhold: ping 300 of 300 answered, 0 %% lost\n" \
                   "peer joined %s at %s\n" % (SSID, MAC)
        if cmd.startswith("list"):
            return HEAD + "  %s  5745  -35  3.0  %s  [WPA2-PSK-CCMP][ESS]\n" % (MAC, SSID)
        if cmd.startswith("state"):
            return "mWifiInfo SSID: \"%s\", ... Supplicant state: COMPLETED" % SSID
        return ""

    def address(self):
        return MAC

    def iperf_server(self, start):
        return "an iperf3 server listens on the access point's address" if start else ""

    def stations(self):
        return 1

    def end(self):
        self.calls.append(("end",))
        return True, "baseline: as found (Wi-Fi enabled, state 30, autoconnect yes, no connection)"


os.environ["MAIN_SESSION_RUNS_THIS"] = "1"
t = [0.0]


def clock():
    t[0] += 5.0
    return t[0]


d = tempfile.mkdtemp()
st = St()
with redirect_stdout(io.StringIO()):
    rc = cs.main(["--iface", "wlan9", "--profile", "Hotspot", "--out", os.path.join(d, "calm.txt"), "--a10-listen",
                  "listen {ssid} {freq}", "--listen-seconds", "20", "--a10-join", "join", "--phone-list",
                  "list {ssid}", "--phone-state", "state", "--phone-minutes", "2"], st=st, sleep=lambda s: None,
                 clock=clock)
text = open(os.path.join(d, "calm.txt")).read()
print(text)
check("the six parts, in order", all(("## %d." % k) in text for k in range(1, 7)) and text.index("## 1.") <
      text.index("## 6."))
check("the channel the occupancy chose, the network up once", ("up", 149) in st.calls and
      sum(1 for c in st.calls if c[0] == "up") == 1)
check("the listen share", "share heard: 2 of 3 listens with a live control (3 listens)" in text)
join = [c for c in st.calls if c[0] == "run" and c[1] == "join"]
check("the join gets name, passphrase, address and frequency on its input", join and
      join[0][2] == "%s\n%s\n%s\n5745\n" % (SSID, PSK, MAC))
check("the phone: seen in its list, connected, the card's own count, every minute",
      text.count("minute ") == 2 and "phone's list: seen (-35 dBm" in text and
      "phone's state: connected to this network" in text and "joined devices (the card's own count): 1" in text)
check("no network name, passphrase or address in the file", SSID not in text and PSK not in text and MAC not in text
      and "<the network>" in text)
check("the end step ran, exit 0", st.calls[-1] == ("end",) and rc == 0 and "# baseline: as found" in text)
st2 = St(readable=False)
with redirect_stdout(io.StringIO()):
    rc = cs.main(["--iface", "wlan9", "--profile", "Hotspot", "--out", os.path.join(d, "calm2.txt")], st=st2,
                 sleep=lambda s: None, clock=clock)
text2 = open(os.path.join(d, "calm2.txt")).read()
check("an unreadable secret stops before anything changes (exit 2)", rc == 2 and not st2.nm.started and not st2.calls
      and "nothing was done" in text2)
print("%d failed" % fails)
sys.exit(1 if fails else 0)
