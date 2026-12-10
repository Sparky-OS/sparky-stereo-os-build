#!/usr/bin/env python3
# Created by Daniel Ramos (Capitain Jack) 2026/12/10
# Copyright 2026 under the GNU GPL3 License
# Queue rows 676 and 677: the edition's wallpaper type, Stereo Image, reaches every image. Its package is in image.list
# and in make-lists.py (the list is generated: a name only in the list is lost at the next run), the list is sorted and
# its header counts it, no list takes it out again, make-meta.py puts image.list into sparky-stereo-desktop, and
# check-programs-placed.py counts a Plasma wallpaper type as a program, so a wallpaper type on no list fails it.
# Run: python3 -m unittest -v lists/tests/stereo-image-677-test.py
import gzip, importlib.util, pathlib, re, tempfile, unittest

LISTS = pathlib.Path(__file__).resolve().parents[1]
NAME = 'plasma-wallpaper-stereo-image'
spec = importlib.util.spec_from_file_location('placed', LISTS / 'check-programs-placed.py')
placed = importlib.util.module_from_spec(spec)
spec.loader.exec_module(placed)


def names(path):
    return [l.split()[0] for l in path.read_text().splitlines() if l.strip() and not l.startswith('#')]


class StereoImageOnTheImage(unittest.TestCase):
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

    def test_the_desktop_meta_takes_the_image_list(self):
        self.assertRegex((LISTS / 'make-meta.py').read_text(), r"'sparky-stereo-desktop': \((?s:.*?)lst\('image'\)")


class TheCheckSeesWallpaperTypes(unittest.TestCase):
    def contents(self, rows):
        path = pathlib.Path(tempfile.mkdtemp()) / 'Contents-all.gz'
        with gzip.open(path, 'wt') as stream:
            stream.write(''.join('%s %s\n' % row for row in rows))
        return str(path)

    def test_a_wallpaper_type_is_a_program(self):
        found = placed.programs([self.contents([
            ('usr/share/plasma/wallpapers/org.sparky.stereoimage/metadata.json', 'kde/plasma-wallpaper-stereo-image'),
            ('usr/share/plasma/wallpapers/org.sparky.stereoimage/contents/ui/main.qml', 'kde/plasma-wallpaper-stereo-image'),
            ('usr/share/plasma/wallpapers/org.example.unlisted/metadata.json', 'kde/plasma-wallpaper-unlisted'),
            ('usr/share/wallpapers/SparkyStereoAvogadroCaffeine/metadata.json', 'system/sparkyos-artwork'),
        ])])
        self.assertEqual(set(found), {'plasma-wallpaper-stereo-image', 'plasma-wallpaper-unlisted'})
        have = placed.placed()
        self.assertIn('plasma-wallpaper-stereo-image', have)
        self.assertNotIn('plasma-wallpaper-unlisted', have)


if __name__ == '__main__':
    unittest.main()
