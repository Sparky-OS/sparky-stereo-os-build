#!/usr/bin/env python3
"""Is the card's access point seen, channel by channel, by watchers that are proved alive (row 1019, continuation 18).

usage: MAIN_SESSION_RUNS_THIS=1 visibility.py --iface IF --channels "149 44 40 1" --out FILE
           [--reads 3] [--settle 12] [--phone-scan CMD --phone-list CMD [--phone-wait 20]] [--a10 CMD]
           [--max-age 25] [--no-mib]

For each channel: a new network name (mt1019-vis- and random hex, never printed), an open, volatile access point on
the card (nmcli connection add save no, as ap-test.sh makes its own), SETTLE seconds, then READS reads. In each read:
  * the phone: PHONE_SCAN (e.g. `adb shell cmd wifi start-scan`), PHONE_WAIT seconds (default 20), PHONE_LIST
    (`adb shell cmd wifi list-scan-results`: BSSID, frequency, RSSI, age in seconds, SSID, flags);
  * the A10: A10 (e.g. `ssh a10 'nmcli device wifi rescan ifname wlan0; sleep 8; python3 -I -B KIT/nl80211probe.py
    ssid-seen wlan0 {ssid}'`); {ssid} and {freq} in any command are replaced by the run's name and frequency.
Each watcher's read is judged on its own: "seen" only for an entry of the run's name, at the channel's frequency, younger
than MAX_AGE seconds; an older entry is "stale, not counted"; an entry at another frequency is said so; when the
watcher listed no fresh entry of any network at all, the read gives no verdict (the watcher was not alive), never a
"not seen". Beside every read, the card's own transmit time over that read (0x820ed040, read-clear, through the reader
channel-view.py and mib-map.py use, inside mib-map's windows): on 5 GHz also as beacons a second, 0.40 ms each (OFDM 6,
measured on this card: 3.9 ms a second at 9.77 a second, report 15); probe answers to the watchers' scans count in it
too. On 2.4 GHz a beacon's airtime was never measured here, so only the milliseconds are given.
NetworkManager is handled with the kit's own lib.sh: the baseline read at the start, the device's autoconnect held
off during the run (so nothing joins between two channels), each channel's profile brought up over the previous one,
and at the end the card disconnected, the profiles deleted, the autoconnect flag and radio switch put back as found
and the baseline reported: also when the step stops early (an error, a signal), which the output says, exit 6. Only
{ssid} and {freq} are filled in a command; other braces stay as written. The output names no network and no address. Do not run channel-view.py or mib-map.py at the
same time: the word is read-clear.
"""
import argparse
import importlib.util
import os
import re
import secrets
import signal
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
TX_WORD = 0x820ed040
BEACON_MS_5G = 0.40
BEACONS_PER_S = 1000 / 102.4
MAC = re.compile(r"([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}")
PHONE_ROW = re.compile(r"^\s*(?:[0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}\s+(\d+)\s+(-?\d+)\s+(>?[0-9.,]+)\s+(.*?)\s+(\[.*)?$")


def parse_age(text):
    """An age in seconds as Android or a locale writes it (8.878, 8,878, 1.234,5, >1000.0); None when unreadable."""
    s = text.lstrip(">")
    if "," in s and "." in s:
        s = s.replace(".", "").replace(",", ".")
    else:
        s = s.replace(",", ".")
    try:
        return float(s)
    except ValueError:
        return None


def verdict(f, freq, age, max_age):
    if age is None:
        return ("of unreadable age, not counted",)
    if age > max_age:
        return ("stale, not counted",)
    if f != freq:
        return ("at another frequency",)
    return ("seen",)


def judge_phone(text, ssid, freq, max_age):
    """Android's list-scan-results table -> (count of fresh entries of any network, list of (state, freq, level, age))."""
    alive, hits = 0, []
    for line in text.splitlines():
        m = PHONE_ROW.match(line)
        if not m:
            continue
        f, level, name = int(m.group(1)), int(m.group(2)), m.group(4).strip()
        age = parse_age(m.group(3))
        if age is not None and age <= max_age:
            alive += 1
        if name == ssid:
            hits.append(verdict(f, freq, age, max_age) + (f, level, age))
    return alive, hits


def judge_a10(text, freq, max_age):
    """nl80211probe.py ssid-seen or listen output -> (fresh entries of any network, or the listener's control count;
    list of (state, freq, level, age)). A listen's entries are heard in that scan, so their age is 0."""
    alive, hits = 0, []
    for line in text.splitlines():
        m = re.match(r"test (\d+) MHz: heard in this scan \((-?\d+|\?) dBm, from ([a-z ()]+?)(,|\))", line)
        if m:
            hits.append(("seen" if int(m.group(1)) == freq else "at another frequency", int(m.group(1)), m.group(2), 0.0,
                         m.group(3)))
            continue
        m = re.match(r"the network heard at another frequency: (\d+) MHz \((-?\d+|\?) dBm", line)
        if m:
            hits.append(("at another frequency", int(m.group(1)), m.group(2), 0.0))
            continue
        m = re.match(r"control \d+ MHz: (\d+) networks heard in this scan", line)
        if m:
            alive = int(m.group(1))
            continue
        m = re.match(r"match at (\d+) MHz, (-?\d+|\?) dBm, age (\d+|\?) ms", line)
        if m:
            age = int(m.group(3)) / 1000.0 if m.group(3) != "?" else None
            hits.append(verdict(int(m.group(1)), freq, age, max_age) + (int(m.group(1)), m.group(2), age))
        m = re.match(r"fresh entries of any network: (\d+)", line)
        if m:
            alive = int(m.group(1))
    return alive, hits


def read_text(name, alive, hits):
    seen = [h for h in hits if h[0] == "seen"]
    others = [h for h in hits if h[0] != "seen"]
    if seen and len(seen[0]) > 4:
        out = "%s: seen (%s dBm, from %s, in this listen)" % (name, seen[0][2], seen[0][4])
    elif seen:
        out = "%s: seen (%s dBm, %.1f s old)" % (name, seen[0][2], seen[0][3])
    elif alive == 0:
        out = "%s: no verdict (the watcher listed nothing fresh: not alive in this read)" % name
    else:
        out = "%s: not seen (watcher alive: %d fresh entries)" % (name, alive)
    for h in others:
        out += "; an entry %s (%d MHz, %s)" % (h[0], h[1], "%.1f s old" % h[3] if h[3] is not None else "age ?")
    return out


def card_text(us, span, ch):
    ms = us / 1000.0 / max(span, 1e-3)
    if ms < BEACON_MS_5G * 0.5:
        return "card: %.1f ms of its own transmit time a second: by its own count it sent nothing in this read" % ms
    if ch > 14:
        return "card: %.1f ms of its own transmit time a second, about %.1f beacons a second at %.2f ms each " \
               "(9.8 expected; probe answers count in it too)" % (ms, ms / BEACON_MS_5G, BEACON_MS_5G)
    return "card: %.1f ms of its own transmit time a second (a 2.4 GHz beacon's airtime is not measured on this " \
           "card: no count)" % ms


def freq_of(ch):
    return 2407 + 5 * ch if ch <= 13 else (2484 if ch == 14 else 5000 + 5 * ch)


def fill(cmd, ssid, freq):
    """Only {ssid} and {freq} are filled in; every other brace (an awk program, a shell group) is left as written
    (row 1019, continuation 19: str.format raised KeyError on a caller's awk program)."""
    return cmd.replace("{ssid}", ssid).replace("{freq}", str(freq))


class Stopped(Exception):
    pass


def on_signal(signum, frame):
    raise Stopped("signal %d" % signum)


def sh(cmd, timeout=120):
    try:
        return subprocess.run(["bash", "-c", cmd], capture_output=True, text=True, timeout=timeout).stdout
    except subprocess.TimeoutExpired:
        return ""


class NM:
    """NetworkManager through the kit's lib.sh (baseline read, restore, report, journal) and nmcli."""

    def __init__(self, iface):
        self.iface = iface
        self.priv = tempfile.mkdtemp(prefix="mt1019-vis.", dir="/run" if os.access("/run", os.W_OK) else None)
        self.state = os.path.join(self.priv, "baseline")

    def lib(self, body):
        r = subprocess.run(["bash", "-c", '. "$0/lib.sh"; ' + body, HERE, self.iface, self.state],
                           capture_output=True, text=True)
        return r.returncode, (r.stdout + r.stderr).strip()

    def start(self):
        rc, out = self.lib('nm_baseline_read "$1"; declare -p BL_SETTLE BL_RADIO BL_STATE BL_AUTO BL_CON >"$2"; '
                           'kit_journal "do visibility $1"; '
                           'echo "$1 as found: $(nm_baseline_text "$BL_RADIO" "$BL_STATE" "$BL_AUTO" "$BL_CON")'
                           '${BL_SETTLE:+; $BL_SETTLE}"; '
                           'if [ "$BL_RADIO" = disabled ]; then nmcli radio wifi on && '
                           'echo "Wi-Fi switched on for the run (off again at the end)"; sleep 3; fi; '
                           'nmcli device set "$1" autoconnect no && echo "$1 autoconnect held off during the run"')
        return out

    def add(self, con, ssid, ch):
        band = "bg" if ch <= 14 else "a"
        return subprocess.run(["nmcli", "connection", "add", "save", "no", "type", "wifi", "con-name", con, "ifname",
                               self.iface, "autoconnect", "no", "ssid", ssid, "802-11-wireless.mode", "ap",
                               "802-11-wireless.band", band, "802-11-wireless.channel", str(ch), "ipv4.method",
                               "shared", "ipv6.method", "disabled"], capture_output=True, text=True).returncode == 0

    def activate(self, con):
        return subprocess.run(["nmcli", "--wait", "30", "connection", "up", con], capture_output=True,
                              text=True).returncode == 0

    def up(self, con, ssid, ch):
        return self.add(con, ssid, ch) and self.activate(con)

    def disconnect(self):
        subprocess.run(["nmcli", "device", "disconnect", self.iface], capture_output=True, text=True)

    def delete(self, con):
        subprocess.run(["nmcli", "connection", "delete", con], capture_output=True, text=True)

    def end(self, cons):
        subprocess.run(["nmcli", "device", "disconnect", self.iface], capture_output=True, text=True)
        for con in cons:
            self.delete(con)
        rc, out = self.lib('. "$2"; nm_baseline_restore "$1"; echo "$(nm_leave_disconnected "$1" "$BL_CON")"; '
                           'nm_settle "$1" 60 >/dev/null || echo "NetworkManager still between states after 60 s"; '
                           'r=0; nm_baseline_report "$1" || r=$?; kit_journal "undo visibility $1"; exit $r')
        subprocess.run(["rm", "-rf", "--", self.priv])
        return rc == 0, out


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, path))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def main(argv=None, run=sh, regs_factory=None, sleep=time.sleep, nm=None, clock=time.monotonic):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--iface", required=True)
    ap.add_argument("--channels", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--reads", type=int, default=3)
    ap.add_argument("--settle", type=float, default=12)
    ap.add_argument("--phone-scan", default="")
    ap.add_argument("--phone-list", default="")
    ap.add_argument("--phone-wait", type=float, default=20)
    ap.add_argument("--a10", default="")
    ap.add_argument("--max-age", type=float, default=25)
    ap.add_argument("--no-mib", action="store_true")
    a = ap.parse_args(argv)
    if os.environ.get("MAIN_SESSION_RUNS_THIS") != "1":
        sys.exit("visibility.py: refusing to start: set MAIN_SESSION_RUNS_THIS=1 (run by the main session on Daniel's word)")
    if not (a.phone_list or a.a10):
        sys.exit("visibility.py: give at least one watcher (--phone-list, --a10)")
    channels = [int(c) for c in a.channels.split()]
    if nm is None:
        if os.geteuid() != 0:
            sys.exit("visibility.py: needs root (NetworkManager changes and the card's counters)")
        nm = NM(a.iface)
    lines = ["# visibility.py on %s: channels %s, %d reads, %g s to settle, phone wait %g s, max age %g s" % (
        a.iface, a.channels, a.reads, a.settle, a.phone_wait, a.max_age)]
    regs, why = None, "not asked (--no-mib)"
    if not a.no_mib:
        if not load("mm", "mib-map.py").allowed(TX_WORD):
            sys.exit("visibility.py: 0x%08x is outside mib-map's windows" % TX_WORD)
        try:
            if regs_factory is None:
                cv = load("cv", "channel-view.py")
                phy = open("/sys/class/net/%s/phy80211/name" % a.iface).read().strip()
                path = "/sys/kernel/debug/ieee80211/%s/mt76" % phy
                if not os.path.isdir(path):
                    raise OSError("no mt76 debugfs for %s (%s)" % (a.iface, path))
                regs_factory = lambda: cv.Regs(path)
            regs = regs_factory()
            why = ""
        except OSError as e:
            why = "not available: %s" % e
    if why:
        lines.append("# the card's own count: %s; the reads below carry no card line" % why)
    cons = []
    stopped = None
    old = {}
    for sig in (signal.SIGTERM, signal.SIGHUP, signal.SIGINT):
        try:
            old[sig] = signal.signal(sig, on_signal)
        except ValueError:
            pass
    ok, out = False, "the end step did not run"
    try:
        lines.append("# " + MAC.sub("<mac>", nm.start()).replace("\n", "\n# "))
        for k, ch in enumerate(channels, 1):
            freq = freq_of(ch)
            ssid = "mt1019-vis-" + secrets.token_hex(4)
            con = "mt1019-vis-%d" % k
            cons.append(con)
            up = nm.up(con, ssid, ch)
            if len(cons) > 1:
                nm.delete(cons.pop(-2))
            lines.append("## channel %d (%d MHz): the run's network %s" % (ch, freq, "up" if up else "did not come up"))
            if not up:
                continue
            sleep(a.settle)
            for n in range(1, a.reads + 1):
                t0 = clock()
                counted = False
                if regs:
                    ok, _ = regs.control()
                    if ok:
                        regs.word(TX_WORD)
                        counted = True
                parts = []
                if a.phone_list:
                    if a.phone_scan:
                        run(fill(a.phone_scan, ssid, freq))
                    sleep(a.phone_wait)
                    alive, hits = judge_phone(run(fill(a.phone_list, ssid, freq)), ssid, freq, a.max_age)
                    parts.append(read_text("phone", alive, hits))
                if a.a10:
                    alive, hits = judge_a10(run(fill(a.a10, ssid, freq)), freq, a.max_age)
                    parts.append(read_text("A10", alive, hits))
                if regs:
                    ok, _ = regs.control()
                    if counted and ok:
                        parts.append(card_text(regs.word(TX_WORD) & 0xffffffff, clock() - t0, ch))
                    else:
                        parts.append("card: path not proved (control word), no figure")
                lines.append(MAC.sub("<mac>", "read %d: %s" % (n, " | ".join(parts))))
    except BaseException as e:
        stopped = "%s: %s" % (type(e).__name__, MAC.sub("<mac>", str(e)))
        lines.append("# the step stopped before its end (%s); the end step runs now" % stopped)
    finally:
        try:
            ok, out = nm.end(cons)
        except BaseException as e:
            ok, out = False, "the end step failed: %s: %s" % (type(e).__name__, e)
        if regs:
            try:
                regs.close()
            except OSError:
                pass
        lines.append("# " + MAC.sub("<mac>", out).replace("\n", "\n# "))
        for sig, h in old.items():
            signal.signal(sig, h)
    with open(a.out, "w") as fh:
        fh.write("\n".join(lines) + "\n")
    print("\n".join(lines))
    if stopped:
        return 6
    return 0 if ok else 5


if __name__ == "__main__":
    sys.exit(main())
