#!/usr/bin/env python3
# Created by Daniel Ramos (Capitain Jack) and Claude Opus 5.5 2026/12/06
# Copyright 2026 under the GNU GPL3 License
# Queue row 635: Jeromy Streets's 3D loop clips, the first video wallpapers, come on the image beside the video wallpaper
# plugin that plays them. Their package is in image.list and in make-lists.py's image group (the list is generated: a
# name only in the list is lost at the next run), the list is sorted and its header counts it, no list takes the package
# out again, and make-meta.py puts image.list into sparky-stereo-desktop.
# Run: python3 -m unittest -v lists/tests/video-wallpapers-635-test.py
import pathlib, re, unittest

LISTS = pathlib.Path(__file__).resolve().parents[1]
NAME = 'sparky-stereo-video-wallpapers'
PLUGIN = 'qml-module-org-kde-video-wallpaper'


def names(path):
    return [l.split()[0] for l in path.read_text().splitlines() if l.strip() and not l.startswith('#')]


class VideoWallpapersOnTheImage(unittest.TestCase):
    def test_listed_and_generated_beside_the_plugin(self):
        listed = names(LISTS / 'image.list')
        self.assertIn(NAME, listed)
        self.assertIn(PLUGIN, listed)
        self.assertRegex((LISTS / 'make-lists.py').read_text(),
                         r"group\('image',(?s:[^\]]*?)'%s'(?s:[^\]]*?)'%s'" % (re.escape(PLUGIN), re.escape(NAME)))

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


if __name__ == '__main__':
    unittest.main()
