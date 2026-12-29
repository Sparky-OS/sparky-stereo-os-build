#!/usr/bin/env python3
# Created by Daniel Ramos (Capitain Jack) 2026/12/24
# Copyright 2026 under the GNU GPL3 License
"""release/follow-debian-revision.py on three small source packages made here: what is carried, and what has to stop it.
Run in a container with dpkg-dev, git and patch, as a normal user, no network:  python3 -B test.py"""
import difflib
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

SPARKY_OS = Path(__file__).resolve().parents[2]
TOOL = SPARKY_OS / 'release/follow-debian-revision.py'
ENV = {**os.environ, 'SOURCE_DATE_EPOCH': '1790000000', 'LC_ALL': 'C.UTF-8'}
UPSTREAM = {'a.c': ''.join(f'line {i}\n' for i in range(1, 41)), 'b.c': ''.join(f'row {i}\n' for i in range(1, 21))}
CONTROL = 'Source: demo\nSection: misc\nPriority: optional\nMaintainer: A <a@example.org>\nBuild-Depends: debhelper\nStandards-Version: 4.7.4\n\nPackage: demo\nArchitecture: all\nDescription: demo\n a demo\n'
WHO = ' -- A <a@example.org>  Mon, 01 Jun 2026 00:00:00 +0000\n'


def diff(changes, base=UPSTREAM):
    """changes: {file: (old text, new text)} as one patch"""
    out = ''
    for name, (old, new) in changes.items():
        text = base[name]
        assert old in text
        out += ''.join(difflib.unified_diff(text.splitlines(True), text.replace(old, new, 1).splitlines(True), f'a/{name}', f'b/{name}'))
    return out


OURS = diff({'a.c': ('line 10\n', 'line ten\n')})


class Follow(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.addCleanup(self.tmp.cleanup)
        self.log = {}

    def source(self, kind, version, patches, control=CONTROL, before=''):
        folder = self.root / kind
        tree = folder / 'demo-1.0'
        for name, text in UPSTREAM.items():
            (tree / name).parent.mkdir(parents=True, exist_ok=True)
            (tree / name).write_text(text)
        subprocess.run(['tar', '--sort=name', '--mtime=@0', '--owner=0', '--group=0', '-cJf', '../demo_1.0.orig.tar.xz', '-C', '..', 'demo-1.0'], cwd=tree, check=True)
        d = tree / 'debian'
        for name, text in {'control': control, 'source/format': '3.0 (quilt)\n', 'rules': '#!/usr/bin/make -f\n%:\n\tdh $@\n',
                           'patches/series': ''.join(n + '\n' for n in patches), **{'patches/' + n: t for n, t in patches.items()},
                           'changelog': f'demo ({version}) unstable; urgency=medium\n\n  * {kind}\n\n{WHO}' + (('\n' + before) if before else '')}.items():
            (d / name).parent.mkdir(parents=True, exist_ok=True)
            (d / name).write_text(text)
        self.log[kind] = (d / 'changelog').read_text()
        if kind == 'edition':
            kit = d / 'sparky-lean-toolkit/lean'
            kit.mkdir(parents=True)
            (kit / '__init__.py').write_text('')
        subprocess.run(['dpkg-source', '-b', 'demo-1.0'], cwd=folder, check=True, capture_output=True, env=ENV)
        return f'demo_{version}.dsc'

    def follow(self, old, new, ours, control=None, series=None, **manifest):
        """old, new: Debian's patches of the two revisions; ours: the edition's own; series: the edition's whole series when it is not old + ours"""
        control = control or (CONTROL,) * 3
        names = {'old': self.source('old', '1.0-1', old, control[0])}
        names['new'] = self.source('new', '1.0-2', new, control[1], self.log['old'])
        names['edition'] = self.source('edition', '1.0-1+stereo3d1+lc1', series if series is not None else {**old, **ours}, control[2], self.log['old'])
        here = self.root / 'manifest'
        here.mkdir()
        for name, text in manifest.pop('files', {}).items():
            (here / name).write_text(text)
        m = {'version': '1.0-2+stereo3d1', 'items': ['Follow Debian 1.0-2.'], **names, **manifest,
             **{k + '_sha256': hashlib.sha256((self.root / k / n).read_bytes()).hexdigest() for k, n in names.items()}}
        (here / 'successor.json').write_text(json.dumps(m))
        self.out = self.root / 'out'
        r = subprocess.run([sys.executable, '-B', str(TOOL), str(here / 'successor.json'), *(str(self.root / k) for k in ('old', 'new', 'edition')), str(self.out)],
                           capture_output=True, text=True, env=ENV)
        table = self.out / 'fates.tsv'
        self.fates = {row.split('\t')[0]: row.split('\t') for row in table.read_text().splitlines()[1:]} if table.is_file() else {}
        return r

    def stops(self, r, why):
        self.assertNotEqual(r.returncode, 0, r.stdout)
        self.assertIn(why, r.stderr)
        self.assertEqual(list(self.out.glob('*.dsc')), [])

    def carried(self, r):
        self.assertEqual(r.returncode, 0, r.stderr)
        tree = self.root / 'result'
        subprocess.run(['dpkg-source', '-x', str(self.out / 'demo_1.0-2+stereo3d1+lc1.dsc'), str(tree)], check=True, capture_output=True, env=ENV)
        return tree

    def test_a_patch_is_carried_after_debians(self):
        tree = self.carried(self.follow({}, {'debian.patch': diff({'b.c': ('row 5\n', 'row five\n')})}, {'ours.patch': OURS}))
        self.assertIn('line ten\n', (tree / 'a.c').read_text())
        self.assertIn('row five\n', (tree / 'b.c').read_text())
        self.assertEqual([l for l in (tree / 'debian/patches/series').read_text().splitlines() if not l.startswith('#')], ['debian.patch', 'ours.patch'])
        log = (tree / 'debian/changelog').read_text()
        order = [log.index(f'demo ({v})') for v in ('1.0-2+stereo3d1+lc1', '1.0-2+stereo3d1', '1.0-2', '1.0-1+stereo3d1+lc1', '1.0-1')]
        self.assertEqual(order, sorted(order))
        self.assertEqual(self.fates['ours.patch'][1:5], ['unchanged', '', 'applies', ''])

    def test_a_change_debian_already_carries_stops_and_is_not_taken_back(self):
        self.stops(self.follow({}, {'debian.patch': OURS}, {'ours.patch': OURS}), 'do not apply with no fuzz')
        self.assertEqual(self.fates['ours.patch'][3], 'DOES NOT APPLY')

    def test_the_same_change_is_dropped_when_the_manifest_says_so(self):
        tree = self.carried(self.follow({}, {'debian.patch': OURS}, {'ours.patch': OURS}, patches={'ours.patch': {'drop': "Debian's debian.patch"}}))
        self.assertIn('line ten\n', (tree / 'a.c').read_text())
        self.assertFalse((tree / 'debian/patches/ours.patch').exists())

    def test_fuzz_stops(self):
        near = diff({'a.c': ('line 8\n', 'line eight\n')})      # inside the three lines of context of ours
        self.stops(self.follow({}, {'debian.patch': near}, {'ours.patch': OURS}), 'do not apply with no fuzz')

    def test_a_patch_that_only_moved_is_told(self):
        above = diff({'a.c': ('line 1\n', 'line 0\nline 1\n')})
        self.carried(self.follow({}, {'debian.patch': above}, {'ours.patch': OURS}))
        self.assertEqual(self.fates['ours.patch'][3], 'applies, 1 hunk(s) moved')
        self.assertEqual(self.fates['ours.patch'][4], 'a.c (debian.patch)')

    def test_a_rebased_patch_takes_the_place(self):
        near = diff({'a.c': ('line 8\n', 'line eight\n')})
        base = {**UPSTREAM, 'a.c': UPSTREAM['a.c'].replace('line 8\n', 'line eight\n')}
        tree = self.carried(self.follow({}, {'debian.patch': near}, {'ours.patch': OURS}, files={'ours.patch': diff({'a.c': ('line 10\n', 'line ten\n')}, base)},
                                        patches={'ours.patch': {'replace': 'ours.patch', 'why': 'one line of context'}}))
        self.assertIn('line eight\nline 9\nline ten\n', (tree / 'a.c').read_text())
        self.assertEqual(self.fates['ours.patch'][1:3], ['rebased', 'one line of context'])

    def test_a_patch_less_the_file_debian_now_changes(self):
        both = diff({'a.c': ('line 10\n', 'line ten\n'), 'b.c': ('row 5\n', 'row five\n')})
        tree = self.carried(self.follow({}, {'debian.patch': diff({'b.c': ('row 5\n', 'row five\n')})}, {'ours.patch': both},
                                        patches={'ours.patch': {'without': ['b.c'], 'why': "Debian's now"}}))
        self.assertIn('line ten\n', (tree / 'a.c').read_text())
        self.assertNotIn('b.c', (tree / 'debian/patches/ours.patch').read_text())

    def test_a_patch_of_debians_the_edition_had_lost_stops(self):
        lost = {'debian.patch': diff({'b.c': ('row 5\n', 'row five\n')})}
        self.stops(self.follow(lost, lost, {}, series={'ours.patch': OURS}), "Debian's patch debian.patch is not in the edition's series")

    def test_a_patch_of_debians_the_edition_had_lost_comes_back_when_said(self):
        lost = {'debian.patch': diff({'b.c': ('row 5\n', 'row five\n')})}
        tree = self.carried(self.follow(lost, lost, {}, series={'ours.patch': OURS}, debian_patches={'debian.patch': 'back in the series'}))
        self.assertIn('row five\n', (tree / 'b.c').read_text())

    def test_packaging_both_sides_changed_in_one_place_stops(self):
        ours, theirs = (CONTROL.replace('debhelper\n', f'debhelper, {x}\n') for x in ('ours-dev', 'theirs-dev'))
        self.stops(self.follow({}, {}, {'ours.patch': OURS}, control=(CONTROL, theirs, ours)), 'debian/ does not merge: control')

    def test_packaging_resolved_by_hand(self):
        ours, theirs = (CONTROL.replace('debhelper\n', f'debhelper, {x}\n') for x in ('ours-dev', 'theirs-dev'))
        tree = self.carried(self.follow({}, {}, {'ours.patch': OURS}, control=(CONTROL, theirs, ours),
                                        files={'control': CONTROL.replace('debhelper\n', 'debhelper, ours-dev, theirs-dev\n')},
                                        resolved={'control': {'file': 'control', 'why': 'both'}}))
        self.assertIn('debhelper, ours-dev, theirs-dev\n', (tree / 'debian/control').read_text())


if __name__ == '__main__':
    unittest.main()
