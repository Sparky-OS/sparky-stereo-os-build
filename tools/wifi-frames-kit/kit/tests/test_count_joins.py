#!/usr/bin/env python3
"""Tests of count_joins.py: the station's own log (addresses replaced) and synthetic journal records."""
import json
import os
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
KIT = os.path.dirname(HERE)
FIX = os.path.join(HERE, "fixtures")


def run(*args, stdin=None):
    r = subprocess.run([sys.executable, "-I", os.path.join(KIT, "count_joins.py"), *args], input=stdin,
                       capture_output=True, text=True, check=True)
    return r.stdout


def bands():
    out = []
    with open(os.path.join(FIX, "bands.txt"), encoding="utf-8") as f:
        for line in f:
            out += ["--band", line.strip()]
    return out


def journal(events):
    """events: (milliseconds, message) -> journal JSON lines as journalctl -k -o json writes them."""
    return "".join(json.dumps({"MESSAGE": m, "_SOURCE_MONOTONIC_TIMESTAMP": str(int(t * 1000)),
                               "__MONOTONIC_TIMESTAMP": str(int(t * 1000) + 7)}) + "\n" for t, m in events)


AP = "02:00:00:00:00:0a"


def failed_attempt(t0, step):
    return [(t0, "wlan0: authenticate with %s (local address=02:00:00:00:00:0b)" % AP),
            (t0 + 1, "wlan0: send auth to %s (try 1/3)" % AP),
            (t0 + 1 + step, "wlan0: send auth to %s (try 2/3)" % AP),
            (t0 + 1 + 2 * step, "wlan0: send auth to %s (try 3/3)" % AP),
            (t0 + 1 + 3 * step, "wlan0: authentication with %s timed out" % AP)]


class StationLog(unittest.TestCase):
    def test_count_made_on_the_station(self):
        # the brief's numbers, counted by the main session from the same lines before 20:01:30
        out = run("--iface", "wlp6s0", *bands(), "--until", "20:01:30",
                  os.path.join(FIX, "kernel-wifi-2026-11-29.log"))
        self.assertIn("band 2.4GHz: attempts 21, answered 13 (at the first frame 10)", out)
        self.assertIn("band 5GHz: attempts 20, answered 0 (at the first frame 0)", out)

    def test_whole_log(self):
        out = run("--iface", "wlp6s0", *bands(), os.path.join(FIX, "kernel-wifi-2026-11-29.log"))
        self.assertIn("band 2.4GHz: attempts 26, answered 16 (at the first frame 12), auth timeouts 10", out)
        self.assertIn("band 5GHz: attempts 24, answered 0 (at the first frame 0), auth timeouts 24", out)
        # second-resolution lines: every gap is counted and none is classified
        self.assertIn("unknown 72", out)

    def test_other_interface_ignored(self):
        out = run("--iface", "wlan9", *bands(), os.path.join(FIX, "kernel-wifi-2026-11-29.log"))
        self.assertEqual(out.strip(), "")

    def test_no_address_printed(self):
        with tempfile.TemporaryDirectory() as d:
            att = os.path.join(d, "a.tsv")
            out = run("--iface", "wlp6s0", *bands(), "--attempts", att, os.path.join(FIX, "kernel-wifi-2026-11-29.log"))
            with open(att, encoding="utf-8") as f:
                text = out + f.read()
        self.assertNotRegex(text, r"([0-9a-f]{2}:){5}[0-9a-f]{2}")


class Gaps(unittest.TestCase):
    def kinds(self, step, band="5GHz"):
        out = run("--band", AP + "=" + band, stdin=journal(failed_attempt(1000, step)))
        return out

    def test_no_ack(self):
        self.assertIn("no-ack 3, acked-no-answer 0, no-tx-status 0", self.kinds(30))

    def test_acked_no_answer(self):
        self.assertIn("no-ack 0, acked-no-answer 3, no-tx-status 0", self.kinds(105))

    def test_no_tx_status(self):
        self.assertIn("no-ack 0, acked-no-answer 0, no-tx-status 3", self.kinds(510))

    def test_answered_at_first_frame(self):
        ev = [(0, "wlan0: authenticate with %s (local address=02:00:00:00:00:0b)" % AP),
              (2, "wlan0: send auth to %s (try 1/3)" % AP), (9, "wlan0: authenticated"),
              (10, "wlan0: associate with %s (try 1/3)" % AP), (14, "wlan0: associated")]
        out = run("--band", AP + "=test", stdin=journal(ev))
        self.assertIn("attempts 1, answered 1 (at the first frame 1), auth timeouts 0, associated 1 (first frame 1)", out)
        self.assertIn("no-ack 0, acked-no-answer 0, no-tx-status 0, unknown 0", out)

    def test_slow_status_off_5ghz_is_unclear(self):
        # row 1019, 2026-11-30: on channel 1 at 1 Mb/s the card's unacknowledged tries reported after 41 to 104 ms,
        # each with an ACK-timeout status; a gap of that length is no witness of an acknowledgement there
        out = self.kinds(95, "2.4GHz")
        self.assertIn("acked-no-answer 0", out)
        self.assertIn("unclear 3", out)

    def test_unknown_band_is_unclear(self):
        out = self.kinds(105, "card-ap")
        self.assertIn("acked-no-answer 0", out)
        self.assertIn("unclear 3", out)

    def test_short_gap_is_no_ack_on_any_band(self):
        self.assertIn("no-ack 3", self.kinds(30, "2.4GHz"))

    def test_negative_control(self):
        # the classifier must be able to fail: 30 ms gaps are not "acked, no answer"
        self.assertNotIn("acked-no-answer 3", self.kinds(30))

    def test_windows(self):
        ev = failed_attempt(1000, 30) + [(3000, "wlan0: authenticate with %s (local address=x)" % AP),
                                         (3001, "wlan0: send auth to %s (try 1/3)" % AP),
                                         (3005, "wlan0: authenticated"),
                                         (3006, "wlan0: associate with %s (try 1/3)" % AP),
                                         (3010, "wlan0: associated")]
        with tempfile.TemporaryDirectory() as d:
            w = os.path.join(d, "w.tsv")
            with open(w, "w", encoding="utf-8") as f:
                f.write("#id\tband\tstart\tend\tresult\tms\n")
                f.write("1\t2.4GHz\t%d\t%d\tfailed\t2000\n" % (900 * 1000, 1900 * 1000))
                f.write("2\t2.4GHz\t%d\t%d\tconnected\t400\n" % (2900 * 1000, 3900 * 1000))
            out = run("--windows", w, stdin=journal(ev))
        self.assertIn("join 1 (pinned 2.4GHz): NM failed in 2000 ms; attempts 1 (bands unknown band (no frequency "
                      "read)), auth tries 3, outcome auth-timeout", out)
        self.assertIn("join 2 (pinned 2.4GHz): NM connected in 400 ms; attempts 1 (bands unknown band (no frequency "
                      "read)), auth tries 1, outcome associated", out)

    def test_band_from_frequency_not_from_the_pin(self):
        # row 1019: a join pinned to the 5 GHz access point; its first attempt (5220 MHz) times out, NetworkManager
        # then goes to the same network's 2.4 GHz access point (2412 MHz), which answers. The answer belongs to 2.4 GHz.
        AP5 = "02:00:00:00:00:0c"
        ev = [(1000, "wlan0: authenticate with %s (local address=x)" % AP5),
              (1001, "wlan0: send auth to %s (try 1/3)" % AP5),
              (1012, "wlan0: send auth to %s (try 2/3)" % AP5),
              (1023, "wlan0: send auth to %s (try 3/3)" % AP5),
              (1034, "wlan0: authentication with %s timed out" % AP5),
              (1400, "wlan0: authenticate with %s (local address=x)" % AP),
              (1401, "wlan0: send auth to %s (try 1/3)" % AP),
              (1410, "wlan0: authenticated"),
              (1411, "wlan0: associate with %s (try 1/3)" % AP),
              (1420, "wlan0: associated")]
        sup = "\n".join(json.dumps({"__MONOTONIC_TIMESTAMP": str(t * 1000), "MESSAGE": m}) for t, m in [
            (999, "wlan0: SME: Trying to authenticate with %s (SSID='x' freq=5220 MHz)" % AP5),
            (1399, "wlan0: SME: Trying to authenticate with %s (SSID='x' freq=2412 MHz)" % AP)])
        with tempfile.TemporaryDirectory() as d:
            w = os.path.join(d, "w.tsv")
            with open(w, "w", encoding="utf-8") as f:
                f.write("#id\tband\tstart\tend\tresult\tms\n")
                f.write("1\t5GHz\t%d\t%d\tconnected\t420\n" % (900 * 1000, 1900 * 1000))
            sp = os.path.join(d, "sup.json")
            with open(sp, "w", encoding="utf-8") as f:
                f.write(sup + "\n")
            out = run("--windows", w, "--supplicant", sp, stdin=journal(ev))
        self.assertIn("band 5GHz: attempts 1, answered 0", out)
        self.assertIn("band 2.4GHz: attempts 1, answered 1", out)
        self.assertIn("attempts on another band than the one the join was pinned to: 1", out)
        self.assertIn("join 1 (pinned 5GHz): NM connected in 420 ms; attempts 2 (bands 5GHz,2.4GHz)", out)


if __name__ == "__main__":
    unittest.main(verbosity=1)
