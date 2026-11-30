#!/usr/bin/env python3
"""Tests of count_ap.py: the station's access point capture of 2026-11-29 (addresses replaced) and synthetic lines."""
import os
import subprocess
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
KIT = os.path.dirname(HERE)


def run(*args, stdin=None):
    return subprocess.run([sys.executable, "-I", os.path.join(KIT, "count_ap.py"), *args], input=stdin,
                          capture_output=True, text=True, check=True).stdout


PEER = "02:00:00:00:01:09"
GOOD = "\n".join([
    "wpa_supplicant[1]: authentication: STA=%s auth_alg=0 auth_transaction=1 status_code=0 wep=0" % PEER,
    "wpa_supplicant[1]: authentication reply: STA=%s auth_alg=0 auth_transaction=2 resp=0" % PEER,
    "wpa_supplicant[1]: nl80211: Frame TX status event A1=%s stype=11 cookie=0x1 ack=1" % PEER,
    "wpa_supplicant[1]: association request: STA=%s capab_info=0x1431 listen_interval=10" % PEER,
    "wpa_supplicant[1]: wlan0: AP-STA-CONNECTED %s" % PEER,
]) + "\n"


class Capture(unittest.TestCase):
    def test_station_capture(self):
        out = run(os.path.join(HERE, "fixtures", "ap-capture-2026-11-29.log"))
        self.assertIn("peer 1: auth requests 2, replies 2 (acked 0, not acked 2), assoc requests 0, connected 0, "
                      "disconnected 0, removed for inactivity 1", out)

    def test_acknowledged_join(self):
        out = run(stdin=GOOD)
        self.assertIn("all peers: auth requests 1, replies 1 (acked 1, not acked 0), assoc requests 1, connected 1", out)

    def test_negative_control(self):
        # the counter must be able to fail: an acked reply is never counted as not acked
        self.assertNotIn("not acked 1", run(stdin=GOOD))

    def test_no_address_printed(self):
        out = run(os.path.join(HERE, "fixtures", "ap-capture-2026-11-29.log")) + run(stdin=GOOD)
        self.assertNotRegex(out, r"([0-9a-f]{2}:){5}[0-9a-f]{2}")


if __name__ == "__main__":
    unittest.main(verbosity=1)
