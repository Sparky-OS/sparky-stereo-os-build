# SPDX-License-Identifier: MIT
"""The dh route's payload preservation plan (queue row 1119): which binary packages keep which payload files as built.
package.prepare's own tests cover what a plan does to one staging tree (test_package.py, preserved payload)."""
import json
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest import TestCase
from lean import debhelper

UNIT = '/usr/lib/systemd/user/pipewire.service'
REASON = 'both architectures of this Multi-Arch: same package ship it; dpkg compares their bytes'


class PayloadPlans(TestCase):
    def tree(self, plan):
        d = TemporaryDirectory()
        self.addCleanup(d.cleanup)
        root = Path(d.name)
        (root / 'debian').mkdir()
        if plan is not None:
            (root / debhelper.PAYLOAD_PLAN).write_text(json.dumps(plan))
        return root

    def test_no_plan_file_preserves_nothing(self):
        self.assertEqual(debhelper.payload_plans(self.tree(None), ['pipewire']), {})

    def test_plan_names_built_packages(self):
        plans = debhelper.payload_plans(self.tree({'pipewire': {UNIT: REASON}}), ['pipewire', 'pipewire-bin'])
        self.assertEqual(plans, {'pipewire': {UNIT: REASON}})
        self.assertIsNone(plans.get('pipewire-bin'))

    def test_plan_for_a_package_not_built_is_refused(self):
        with self.assertRaisesRegex(ValueError, 'does not make: pipewire-jack'):
            debhelper.payload_plans(self.tree({'pipewire-jack': {'/usr/bin/pw-jack': REASON}}), ['pipewire'])

    def test_malformed_plans_are_refused(self):
        for plan in ({}, {'pipewire': {}}, {'pipewire': ['x']}, ['pipewire']):
            with self.assertRaises(ValueError, msg=repr(plan)):
                debhelper.payload_plans(self.tree(plan), ['pipewire'])

    def test_relative_pattern_or_empty_reason_is_refused(self):
        for plan in ({'pipewire': {'usr/lib/x': REASON}}, {'pipewire': {UNIT: ' '}}):
            with self.assertRaises(ValueError, msg=repr(plan)):
                debhelper.payload_plans(self.tree(plan), ['pipewire'])
