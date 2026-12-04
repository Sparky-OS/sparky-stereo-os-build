#!/usr/bin/env python3
# Created by Daniel Ramos (Capitain Jack) and Claude Opus 5.5 2026/12/03
# Copyright 2026 under the GNU GPL3 License
# Queue row 602: the Lights entry comes wherever OpenRGB is (OpenRGB is on every image). Its package is in image.list and in make-lists.py (the list
# is generated: a name only in the list is lost at the next run), the list is sorted and its header counts it, no list
# takes the package out again, and make-meta.py puts image.list into sparky-stereo-desktop.
# Run: python3 -m unittest -v lists/tests/lights-entry-602-test.py
import pathlib, re, unittest

LISTS = pathlib.Path(__file__).resolve().parents[1]
NAME = 'sparky-stereo-lights'


def names(path):
    return [l.split()[0] for l in path.read_text().splitlines() if l.strip() and not l.startswith('#')]


class LightsEntryOnTheImage(unittest.TestCase):
    def test_listed_and_generated(self):
        self.assertIn(NAME, names(LISTS / 'image.list'))
        self.assertRegex((LISTS / 'make-lists.py').read_text(), r"group\('image',(?s:.*?)'%s'" % re.escape(NAME))

    def test_sorted_without_duplicates_and_counted(self):
        listed = names(LISTS / 'image.list')
        self.assertEqual(listed, sorted(set(listed)))
        self.assertIn('(%d packages;' % len(listed), (LISTS / 'image.list').read_text().splitlines()[0])

    def test_no_list_takes_it_out(self):
        for out in ('base-remove.list', 'aptus.list', 'not-on-image.tsv'):
            taken = set(names(LISTS / out)) if out.endswith('.list') else {l.split('\t')[0] for l in (LISTS / out).read_text().splitlines() if l and not l.startswith('#')}
            self.assertNotIn(NAME, taken, out)

    def test_beside_openrgb(self):
        # the entry's own program is on the same list: no entry without its program
        self.assertIn('openrgb', names(LISTS / 'image.list'))
        self.assertRegex((LISTS / 'make-lists.py').read_text(), r"'openrgb',(?s:\s*#[^\n]*\n)*\s*'%s'" % re.escape(NAME))

    def test_the_desktop_meta_takes_the_image_list(self):
        self.assertRegex((LISTS / 'make-meta.py').read_text(), r"'sparky-stereo-desktop': \((?s:.*?)lst\('image'\)")


if __name__ == '__main__':
    unittest.main()
