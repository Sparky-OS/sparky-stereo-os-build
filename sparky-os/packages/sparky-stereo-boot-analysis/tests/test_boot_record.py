# SPDX-License-Identifier: GPL-3.0-or-later

import json
from pathlib import Path
import tempfile
import unittest

from boot_record import DESKTOP_MESSAGE, MeasurementError, make_record, save_record


BOOT = "a" * 32
USERS = {
    "Seat": "seat0", "Class": "user", "Service": "plasmalogin",
    "TimestampMonotonic": "23000000",
}
MANAGER = {
    "FirmwareTimestampMonotonic": "1000000",
    "LoaderTimestampMonotonic": "250000",
    "KernelTimestamp": "Sun 2026-11-29 12:00:00 UTC",
    "InitRDTimestampMonotonic": "1250000",
    "UserspaceTimestampMonotonic": "3000000",
    "FinishTimestampMonotonic": "240000000",
}


def event(unit, message, timestamp, boot=BOOT):
    return {
        "_SYSTEMD_USER_UNIT": unit,
        "_BOOT_ID": boot,
        "__MONOTONIC_TIMESTAMP": str(timestamp),
        "MESSAGE": message,
    }


class MeasurementTests(unittest.TestCase):
    def setUp(self):
        self.desktop = event("plasma-plasmashell.service", DESKTOP_MESSAGE, 27000000)
        self.greeter = event(
            "plasma-login.service",
            "qt.scenegraph.time.renderloop: [window 0x0][gui thread] syncAndRender: frame rendered in 5ms",
            5000000,
        )

    def test_uses_own_records_for_first_late_events(self):
        before_session = {**self.desktop, "__MONOTONIC_TIMESTAMP": "100"}
        old_boot = {**self.desktop, "_BOOT_ID": "b" * 32}
        later = {**self.desktop, "__MONOTONIC_TIMESTAMP": "27000100"}
        r = make_record(BOOT, MANAGER, USERS, [before_session, old_boot, self.desktop, later], [self.greeter])
        self.assertEqual(r["firmware_us"], 750000)
        self.assertEqual(r["loader_us"], 250000)
        self.assertEqual(r["kernel_us"], 1250000)
        self.assertEqual(r["initrd_us"], 1750000)
        self.assertEqual(r["greeter_from_kernel_us"], 5000000)
        self.assertEqual(r["session_from_kernel_us"], 23000000)
        self.assertEqual(r["desktop_from_kernel_us"], 27000000)

    def test_automatic_login_skips_greeter(self):
        session = {**USERS, "Service": "plasmalogin-autologin"}
        record = make_record(BOOT, {}, session, [self.desktop], [self.greeter])
        self.assertTrue(record["automatic_login"])
        self.assertIsNone(record["greeter_from_kernel_us"])
        self.assertIsNone(record["firmware_us"])
        self.assertIsNone(record["loader_us"])
        self.assertIsNone(record["kernel_us"])

    def test_missing_desktop_never_gets_a_number(self):
        with self.assertRaisesRegex(MeasurementError, "plasma-desktop-marker-missing"):
            make_record(BOOT, MANAGER, USERS, [], [self.greeter])

    def test_records_once_and_keeps_the_latest_32(self):
        with tempfile.TemporaryDirectory() as temp:
            state = Path(temp) / "state"
            for i in range(33):
                self.assertTrue(save_record(state, {"boot_id": str(i), "value": i}))
            self.assertFalse(save_record(state, {"boot_id": "32", "value": 100}))
            payload = json.loads((state / "history.json").read_text())
            self.assertEqual([r["value"] for r in payload], list(range(1, 33)))

    def test_a_failed_write_leaves_the_previous_history(self):
        with tempfile.TemporaryDirectory() as temp:
            state = Path(temp) / "state"
            save_record(state, {"boot_id": BOOT})
            data = state / "history.json"
            data.write_text("unexpected history content")
            with self.assertRaises(ValueError):
                save_record(state, {"boot_id": "b" * 32})
            self.assertEqual(data.read_text(), "unexpected history content")


if __name__ == "__main__":
    unittest.main()
