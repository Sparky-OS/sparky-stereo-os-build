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
    def kinds(self, step):
        out = run("--band", AP + "=test", stdin=journal(failed_attempt(1000, step)))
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
        self.assertIn("join 1 (2.4GHz): NM failed in 2000 ms; attempts 1, auth tries 3, outcome auth-timeout", out)
        self.assertIn("join 2 (2.4GHz): NM connected in 400 ms; attempts 1, auth tries 1, outcome associated", out)


if __name__ == "__main__":
    unittest.main(verbosity=1)
