#!/usr/bin/env python3
# Created by Daniel Ramos (Capitain Jack) and Claude Opus 5.5 2026/12/14
# Copyright 2026 under the GNU GPL3 License
# Row 790: the Cooling page of System Settings comes where Hardware Setup gives a computer's cooling to CoolerControl. Its package is in
# hardware-found.list and in make-lists.py (the list is generated: a name only in the list is lost at the next run), the list is sorted
# and its header counts it, no list takes the package out, make-meta.py leaves hardware-found.list out of every meta (the hardware setup
# installs those per machine), and the hardware layer's plan names it with the service, never upstream's window.
# Run: python3 -m unittest -v lists/tests/cooling-page-790-test.py
import pathlib, re, unittest

LISTS = pathlib.Path(__file__).resolve().parents[1]
HARDWARE = LISTS.parent / 'packages' / 'sparky-stereo-hardware'
NAME = 'sparky-stereo-cooling'


def names(path):
    return [l.split()[0] for l in path.read_text().splitlines() if l.strip() and not l.startswith('#')]


class CoolingPageByDetection(unittest.TestCase):
    def test_listed_and_generated(self):
        self.assertIn(NAME, names(LISTS / 'hardware-found.list'))
        self.assertRegex((LISTS / 'make-lists.py').read_text(), r"group\('hardware-found',(?s:.*?)'%s'" % re.escape(NAME))

    def test_sorted_without_duplicates_and_counted(self):
        listed = names(LISTS / 'hardware-found.list')
        self.assertEqual(listed, sorted(set(listed)))
        self.assertIn('(%d packages;' % len(listed), (LISTS / 'hardware-found.list').read_text().splitlines()[0])

    def test_no_list_takes_it_out(self):
        for out in ('base-remove.list', 'aptus.list', 'not-on-image.tsv'):
            taken = set(names(LISTS / out)) if out.endswith('.list') else {l.split('\t')[0] for l in (LISTS / out).read_text().splitlines() if l and not l.startswith('#')}
            self.assertNotIn(NAME, taken, out)

    def test_no_meta_installs_it_on_every_image(self):
        self.assertIn('Never listed: hardware-found.list', (LISTS / 'make-meta.py').read_text())

    def test_the_plan_names_it_with_the_service(self):
        detect = (HARDWARE / 'lib' / 'detect.py').read_text()
        self.assertIn('match("drives", ("CoolerControl", ", ".join(seen_cc)), "coolercontrold", "sparky-stereo-cooling")', detect)
        self.assertRegex((HARDWARE / 'lib' / 'plan-packages.sh').read_text(), r'\|sparky-stereo-cooling\) echo peripherals ;;')


if __name__ == '__main__':
    unittest.main()
