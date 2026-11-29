# SPDX-License-Identifier: GPL-3.0-or-later

import unittest

from findings import derive, ordered_path, unusual
from fstab_edit import entries


class FindingTests(unittest.TestCase):
    def timed(self, index, duration, sign_in=20):
        return {
            "boot_id": str(index), "automatic_login": False,
            "greeter_from_kernel_us": 5, "session_from_kernel_us": sign_in,
            "usable_from_kernel_us": sign_in + duration,
        }

    def test_history_uses_spread_and_excludes_people_waiting_at_sign_in(self):
        prior = [self.timed(i, 15 + i % 4, sign_in=10 + i * 100) for i in range(10)]
        self.assertEqual(derive(self.timed(10, 15, sign_in=999), prior), [])
        current = self.timed(10, 50)
        self.assertEqual(derive(current, prior[:9]), [])
        findings = derive(current, prior)
        self.assertEqual(findings[0]["duration_us"], 55)
        self.assertEqual(findings[0]["samples"], 10)
        self.assertEqual(findings[0]["kind"], "slow-boot")
        self.assertIsNone(unusual(101, [100] * 10))

    def test_ordered_path_excludes_background_and_later_activations(self):
        def unit(name, start, finish, after=""):
            return {"Id": name, "InactiveExitTimestampMonotonic": str(start),
                    "ActiveEnterTimestampMonotonic": str(finish), "After": after}
        system = {
            "login.service": unit("login.service", 400, 500, r'early.service late.service "some\\x2ddata.mount"'),
            "early.service": unit("early.service", 100, 300),
            "late.service": unit("late.service", 900, 1300),
            "background.service": unit("background.service", 1, 3000),
            r"some\x2ddata.mount": unit(r"some\x2ddata.mount", 0, 0, "dev-data.device"),
            "dev-data.device": unit("dev-data.device", 0, 0),
        }
        path = ordered_path("login.service", lambda names: [system[n] for n in names], 500)
        self.assertEqual({unit["unit"] for unit in path},
                         {"login.service", "early.service", r"some\x2ddata.mount", "dev-data.device"})

    def test_exact_mount_change_preserves_other_fields(self):
        contents = b"UUID=root / ext4 defaults 0 1\nUUID=disk /mnt/archive ext4  defaults 0 2  # keep\n"
        [(line, source, _, _, before, after)] = entries(contents)
        self.assertEqual(line, 2)
        self.assertEqual(source, "UUID=disk")
        self.assertEqual(before, b"UUID=disk /mnt/archive ext4  defaults 0 2  # keep\n")
        self.assertEqual(after, b"UUID=disk /mnt/archive ext4  defaults,nofail,x-systemd.automount 0 2  # keep\n")
        self.assertFalse(list(entries(after)))


if __name__ == "__main__":
    unittest.main()
