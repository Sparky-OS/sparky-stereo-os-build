# SPDX-License-Identifier: MIT
"""The relations a source declares for a generated HR companion: an authored text that another package's companion shipped
before needs Breaks and Replaces on that companion (Debian Policy 7.6), and nobody writes a companion's control by hand."""
import json
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
from unittest import TestCase
from lean import debhelper, package

RELATIONS = {'Breaks': 'demo-lc-hr (<< 2)', 'Replaces': 'demo-lc-hr (<< 2)'}
SCRIPT = '#!/bin/sh\n' + '# A comment for the developer, which the companion keeps.\n' * 12 + 'echo demo\n'


class CompanionRelations(TestCase):
    def setUp(self):
        d = TemporaryDirectory()
        self.addCleanup(d.cleanup)
        self.base = Path(d.name)

    def source(self, relations):
        root = self.base / 'source'
        (root / 'debian').mkdir(parents=True)
        if relations is not None:
            (root / debhelper.COMPANION_RELATIONS).write_text(json.dumps(relations))
        return root

    def stage(self, text=SCRIPT):
        root = self.base / 'stage'
        (root / 'DEBIAN').mkdir(parents=True)
        (root / 'DEBIAN/control').write_text('Package: demo-data\nVersion: 2\nArchitecture: all\n'
                                             'Maintainer: Example <dev@example.org>\nDescription: Test package\n')
        (root / 'usr/bin').mkdir(parents=True)
        (root / 'usr/bin/demo').write_text(text)
        return root

    def test_no_file_gives_no_relations(self):
        self.assertEqual(debhelper.companion_relations(self.source(None), ['demo-data']), {})

    def test_the_file_names_built_packages(self):
        self.assertEqual(debhelper.companion_relations(self.source({'demo-data': RELATIONS}), ['demo', 'demo-data']),
                         {'demo-data': RELATIONS})

    def test_a_package_not_built_is_refused(self):
        with self.assertRaisesRegex(ValueError, 'does not make: demo-doc'):
            debhelper.companion_relations(self.source({'demo-doc': RELATIONS}), ['demo-data'])

    def test_malformed_relations_are_refused(self):
        for value in ({}, [], {'Depends': 'x'}, {'Breaks': ' '}, {'Breaks': 'a\nPackage: b'}, {'Breaks': 1}):
            with self.assertRaises(package.Invalid, msg=repr(value)):
                package.companion_relations(value)

    def test_the_companion_carries_them_beside_its_own_breaks(self):
        root, hr = self.stage(), self.base / 'hr'
        package.prepare(root, hr, companion=RELATIONS)
        fields = package.control(hr)
        self.assertEqual(fields['breaks'], 'demo-lc-hr (<< 2), dpkg-stereo (<< 0.1.6)')
        self.assertEqual(fields['replaces'], 'demo-lc-hr (<< 2)')
        self.assertNotIn('demo-lc-hr', package.control(root).get('breaks', ''))
        out = self.base / 'hr.deb'
        subprocess.run(['dpkg-deb', '--root-owner-group', '-b', str(hr), str(out)], check=True, stdout=subprocess.DEVNULL)

    def test_a_package_without_a_companion_refuses_them(self):
        with self.assertRaisesRegex(package.Invalid, 'no file of the package has one'):
            package.prepare(self.stage('#!/bin/sh\necho demo\n'), self.base / 'hr', companion=RELATIONS)
