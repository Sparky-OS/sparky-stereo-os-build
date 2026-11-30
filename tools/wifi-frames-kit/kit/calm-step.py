#!/usr/bin/env python3
"""One calm run of the card's hotspot, as a person uses it (row 1019, continuation 22): the verdict step.

usage: MAIN_SESSION_RUNS_THIS=1 calm-step.py --iface IF --profile NAME --out FILE
           [--channel N] [--candidates "36 40 44 48 149 153 157 161 165"] [--minute 60]
           [--a10-listen CMD [--listen-seconds 60]] [--a10-join CMD]
           [--phone-list CMD] [--phone-state CMD] [--phone-minutes 10]

The candidate driver stays loaded; this step changes no module and is run once in the morning and once in the evening.
NAME is the saved hotspot profile the phone knows: its network name and passphrase (read as root, never printed or
logged) are given to one volatile profile on the chosen channel, so the phone sees the network it already knows.
In this order, each part under its own heading in FILE:
  1. the card's own scan: a rescan, then every network of 36 to 48 and 149 to 165 with its primary, width, centre
     and level (nl80211probe.py elements-all), and per candidate channel what covers it (nl80211probe.py occupancy);
  2. the channel: --channel, or the one the occupancy reading chooses (row 1016's rule); the network up once;
  3. a minute: the card's own channel view (channel-view.py: busy time, its own transmit time) while it serves;
  4. the listener (--a10-listen, e.g. "ssh A10 'sudo python3 -I -B KIT/nl80211probe.py listen wlan0 {ssid} {freq}
     5220'") for --listen-seconds: each listen's verdict and the share heard;
  5. one join by the A10 through NetworkManager (--a10-join, e.g. "ssh A10 'sudo KIT/peer-join.sh --iface wlan0
     --joins 3 --hold 300 --ip dhcp --deadline 900'": up to three calm tries, the first that connects held five
     minutes with ping, TCP both ways and a steady stream); it gets the name, passphrase, the card's address and the
     frequency on its standard input, as peer-join.sh reads them; an iperf3 server listens on the access point's
     address meanwhile (when iperf3 is installed here);
  6. the phone: the network stays up --phone-minutes more; every minute the phone's list (--phone-list, the table of
     `cmd wifi list-scan-results`, judged as visibility.py judges it: seen at the channel's frequency and fresh, or not,
     or no verdict), its state (--phone-state: only whether it names this network and says connected, never echoed)
     and the card's own count of joined devices.
At the end the card is disconnected, the volatile profile deleted, the autoconnect flag and radio switch put back as
found (lib.sh), also on an error or a signal (exit 6). No network name, passphrase or address in FILE.
"""
import argparse
import importlib.util
import os
import re
import signal
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("vis", os.path.join(HERE, "visibility.py"))
vis = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(vis)
CON = "mt1019-calm"
FREQS = ["5180", "5200", "5220", "5240", "5745", "5765", "5785", "5805", "5825"]


class Station:
    """The station side's actions (stand-ins replace it in the tests)."""

    def __init__(self, iface):
        self.iface = iface
        self.nm = vis.NM(iface)
        self.priv = tempfile.mkdtemp(prefix="mt1019-calm.", dir="/run" if os.access("/run", os.W_OK) else None)
        self.iperf = None

    def sh(self, args, stdin=None, timeout=None):
        try:
            r = subprocess.run(args, input=stdin, capture_output=True, text=True, timeout=timeout)
            return r.returncode, r.stdout + r.stderr
        except subprocess.TimeoutExpired:
            return 124, ""

    def secrets(self, profile):
        rc, out = self.sh(["nmcli", "-s", "-g", "802-11-wireless.ssid,802-11-wireless-security.psk,"
                           "802-11-wireless-security.key-mgmt", "connection", "show", profile])
        parts = out.rstrip("\n").split("\n")
        if rc != 0 or len(parts) < 3:
            return None
        return {"ssid": parts[0], "psk": parts[1], "key_mgmt": parts[2] or "wpa-psk"}

    def scan(self, candidates):
        self.sh(["nmcli", "device", "wifi", "rescan", "ifname", self.iface])
        time.sleep(6)
        _, el = self.sh(["python3", "-I", "-B", os.path.join(HERE, "nl80211probe.py"), "elements-all", self.iface]
                        + FREQS)
        _, oc = self.sh(["python3", "-I", "-B", os.path.join(HERE, "nl80211probe.py"), "occupancy", self.iface]
                        + [str(c) for c in candidates])
        return el, oc

    def up(self, sec, ch):
        band = "bg" if ch <= 14 else "a"
        self.nm.delete(CON)
        args = ["nmcli", "connection", "add", "save", "no", "type", "wifi", "con-name", CON, "ifname", self.iface,
                "autoconnect", "no", "ssid", sec["ssid"], "802-11-wireless.mode", "ap", "802-11-wireless.band", band,
                "802-11-wireless.channel", str(ch), "wifi-sec.key-mgmt", sec["key_mgmt"], "wifi-sec.psk-flags", "2",
                "ipv4.method", "shared", "ipv6.method", "disabled"]
        if self.sh(args)[0] != 0:
            return False
        pf = os.path.join(self.priv, "secrets")
        fd = os.open(pf, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w") as fh:
            fh.write("802-11-wireless-security.psk:%s\n" % sec["psk"])
        ok = self.sh(["nmcli", "--wait", "30", "connection", "up", CON, "passwd-file", pf])[0] == 0
        os.unlink(pf)
        return ok

    def iface_lines(self):
        return self.sh(["python3", "-I", "-B", os.path.join(HERE, "nl80211probe.py"), "iface", self.iface])[1]

    def channel_view(self, seconds):
        out = os.path.join(self.priv, "view.txt")
        self.sh(["python3", "-I", "-B", os.path.join(HERE, "channel-view.py"), "--iface", self.iface, "--seconds",
                 str(seconds), "--out", out], timeout=seconds + 60)
        try:
            return open(out).read()
        except OSError:
            return "the channel view wrote nothing"

    def run(self, cmd, stdin=None, timeout=1200):
        return self.sh(["bash", "-c", cmd], stdin=stdin, timeout=timeout)[1]

    def address(self):
        try:
            return open("/sys/class/net/%s/address" % self.iface).read().strip()
        except OSError:
            return ""

    def iperf_server(self, start):
        if start:
            rc, out = self.sh(["nmcli", "-g", "IP4.ADDRESS", "device", "show", self.iface])
            addr = out.split("\n")[0].split("/")[0].strip()
            if not addr:
                return "no address on the access point: no iperf3 server"
            if subprocess.run(["bash", "-c", "command -v iperf3"], capture_output=True).returncode != 0:
                return "iperf3 is not installed here: no server for the held link's throughput"
            self.iperf = subprocess.Popen(["iperf3", "-s", "-B", addr], stdout=subprocess.DEVNULL,
                                          stderr=subprocess.DEVNULL)
            return "an iperf3 server listens on the access point's address"
        if self.iperf:
            self.iperf.terminate()
            self.iperf.wait(10)
            self.iperf = None
        return ""

    def stations(self):
        rc, out = self.sh(["iw", "dev", self.iface, "station", "dump"])
        return sum(1 for line in out.splitlines() if line.startswith("Station "))

    def end(self):
        self.iperf_server(False)
        ok, out = self.nm.end([CON])
        return ok, out


def listen_share(texts):
    """(listens that heard the network, listens with a verdict: heard or not heard with a live control)"""
    verdicts = [next((x for x in t.splitlines() if x.startswith("verdict:")), "") for t in texts]
    heard = sum(1 for v in verdicts if v == "verdict: heard")
    valid = sum(1 for v in verdicts if v == "verdict: heard" or v.startswith("verdict: not heard"))
    return heard, valid


def main(argv=None, st=None, sleep=time.sleep, clock=time.monotonic):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--iface", required=True)
    ap.add_argument("--profile", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--channel", type=int, default=0)
    ap.add_argument("--candidates", default="36 40 44 48 149 153 157 161 165")
    ap.add_argument("--minute", type=int, default=60)
    ap.add_argument("--a10-listen", default="")
    ap.add_argument("--listen-seconds", type=int, default=60)
    ap.add_argument("--a10-join", default="")
    ap.add_argument("--phone-list", default="")
    ap.add_argument("--phone-state", default="")
    ap.add_argument("--phone-minutes", type=int, default=10)
    a = ap.parse_args(argv)
    if os.environ.get("MAIN_SESSION_RUNS_THIS") != "1":
        sys.exit("calm-step.py: refusing to start: set MAIN_SESSION_RUNS_THIS=1 (run by the main session on Daniel's word)")
    if st is None:
        if os.geteuid() != 0:
            sys.exit("calm-step.py: needs root (the profile's secret, NetworkManager, the card's counters)")
        st = Station(a.iface)
    lines = ["# calm-step.py on %s, %s UTC: one run as a person uses the network; the loaded driver is not changed" % (
        a.iface, time.strftime("%Y-%m-%d %H:%M", time.gmtime()))]
    say = lines.append
    sec = st.secrets(a.profile)
    if not sec or not sec["ssid"] or not sec["psk"]:
        say("stopped before anything changed: the saved profile's network name or passphrase could not be read as "
            "root (a passphrase kept in the person's wallet is not readable here); nothing was done")
        open(a.out, "w").write("\n".join(lines) + "\n")
        print("\n".join(lines))
        return 2
    mask = lambda t: vis.MAC.sub("<mac>", t).replace(sec["ssid"], "<the network>").replace(sec["psk"], "<secret>")
    stopped = None
    old = {}
    for sig in (signal.SIGTERM, signal.SIGHUP, signal.SIGINT):
        try:
            old[sig] = signal.signal(sig, vis.on_signal)
        except ValueError:
            pass
    ok, out = False, "the end step did not run"
    try:
        say("# " + mask(st.nm.start()).replace("\n", "\n# "))
        say("")
        say("## 1. the card's own scan (36 to 48, 149 to 165), before the network is up")
        candidates = [int(c) for c in a.candidates.split()]
        el, oc = st.scan(candidates)
        say(mask(el.rstrip()))
        say(mask(oc.rstrip()))
        ch = a.channel
        if not ch:
            m = re.search(r"^chosen: channel (\d+)", oc, re.M)
            ch = int(m.group(1)) if m else 0
        if not ch:
            raise RuntimeError("no channel chosen and none given")
        freq = vis.freq_of(ch)
        say("")
        say("## 2. the network up once on channel %d (%d MHz)%s" % (ch, freq, " (given)" if a.channel else ""))
        if not st.up(sec, ch):
            raise RuntimeError("the network did not come up")
        say(mask(st.iface_lines().rstrip()))
        say("")
        say("## 3. a minute: the card's own channel view while it serves")
        say(mask(st.channel_view(a.minute).rstrip()))
        if a.a10_listen:
            say("")
            say("## 4. the listener for %d s" % a.listen_seconds)
            texts, t_end = [], clock() + a.listen_seconds
            while clock() < t_end:
                t = st.run(vis.fill(a.a10_listen, sec["ssid"], freq), timeout=60)
                texts.append(t)
                verdict = next((x for x in t.splitlines() if x.startswith("verdict:")), "verdict: no output")
                say("listen %d: %s" % (len(texts), mask(verdict[9:])))
                sleep(4)
            heard, valid = listen_share(texts)
            say("share heard: %d of %d listens with a live control (%d listens)" % (heard, valid, len(texts)))
        if a.a10_join:
            say("")
            say("## 5. one join by the A10 through NetworkManager, calm tries, held and measured")
            say(st.iperf_server(True))
            peer = st.run(a.a10_join, stdin="%s\n%s\n%s\n%d\n" % (sec["ssid"], sec["psk"], st.address(), freq))
            st.iperf_server(False)
            say(mask(peer.rstrip()))
        say("")
        say("## 6. the phone: the network left up %d minutes, read every minute" % a.phone_minutes)
        for m in range(1, a.phone_minutes + 1):
            t0 = clock()
            parts = ["joined devices (the card's own count): %d" % st.stations()]
            if a.phone_list:
                alive, hits = vis.judge_phone(st.run(vis.fill(a.phone_list, sec["ssid"], freq), timeout=60),
                                              sec["ssid"], freq, 25)
                parts.append(vis.read_text("phone's list", alive, hits))
            if a.phone_state:
                s = st.run(a.phone_state, timeout=60)
                named = sec["ssid"] in s
                conn = bool(re.search(r"CONNECTED|COMPLETED|connected", s))
                parts.append("phone's state: %s" % ("connected to this network" if named and conn else
                                                    "names this network, not connected" if named else
                                                    "not on this network"))
            say("minute %d: %s" % (m, " | ".join(parts)))
            sleep(max(0.0, 60 - (clock() - t0)))
    except BaseException as e:
        stopped = "%s: %s" % (type(e).__name__, mask(str(e)))
        say("# the step stopped before its end (%s); the end step runs now" % stopped)
    finally:
        try:
            ok, out = st.end()
        except BaseException as e:
            ok, out = False, "the end step failed: %s: %s" % (type(e).__name__, e)
        for sig, h in old.items():
            signal.signal(sig, h)
        say("")
        say("# " + mask(out).replace("\n", "\n# "))
    with open(a.out, "w") as fh:
        fh.write("\n".join(lines) + "\n")
    print("\n".join(lines))
    if stopped:
        return 6
    return 0 if ok else 5


if __name__ == "__main__":
    sys.exit(main())
