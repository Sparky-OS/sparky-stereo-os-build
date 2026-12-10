#!/usr/bin/env python3
# Created by Daniel Ramos (Capitain Jack) 2026/12/10
# Copyright 2026 under the GNU GPL3 License
# The once-per-account move of a desktop on Plasma's Image to Stereo Image (queue rows 676 and 677), on the account's
# own files: an Image desktop moves with every setting of the type; Slideshow and any other type are left; a desktop
# already on Stereo Image and a second login change nothing; a new account (no file yet) is only marked; a file that
# cannot be written is a kept problem, not silence; KConfig reads the moved file as the program wrote it. The target is
# the type the global theme's defaults name (the one place it is named), found through XDG_DATA_DIRS as KDE finds it.
# The move keeps a desktop's flat look where the stereo layer would make a pair of its own picture only by the picture's
# shape or colours (continuation 5): FlatLook, with a stand-in for plasma-stereo-wallpaper's stereo-decision.
# Run: python3 -m unittest -v tests/wallpaper-type/test-move.py (from the recipe folder; kreadconfig6 for the last test)
from importlib.machinery import SourceFileLoader
import os, pathlib, shutil, subprocess, tempfile, unittest

RECIPE = pathlib.Path(__file__).resolve().parents[2]
mover = SourceFileLoader('mover', str(RECIPE / 'default' / 'first-login-wallpaper-type')).load_module()

IMAGE_DESKTOP = '''[ActionPlugins][0]
RightButton;NoModifier=org.kde.contextmenu

[Containments][1]
activityId=a1
formfactor=0
immutability=1
lastScreen=0
location=0
plugin=org.kde.plasma.folder
wallpaperplugin=org.kde.image

[Containments][1][General]
arrangement=1

[Containments][1][Wallpaper][org.kde.image][General]
Color=30,40,50
FillMode=1
Image=file:///home/person/Pictures/own picture.jpg
PreviewImage=file:///home/person/Pictures/own picture.jpg
SlidePaths=/usr/share/wallpapers/

[Containments][2]
activityId=
formfactor=2
location=4
plugin=org.kde.panel
wallpaperplugin=org.kde.image

[Containments][2][Applets][3]
immutability=1
plugin=org.kde.plasma.kicker

[Containments][4]
activityId=a2
lastScreen=0
plugin=org.kde.plasma.folder
wallpaperplugin=org.kde.slideshow

[Containments][4][Wallpaper][org.kde.slideshow][General]
SlideInterval=600
SlidePaths=/home/person/Pictures/

[ScreenMapping]
itemsOnDisabledScreens=
'''


def groups(text):
    found, name = {}, None
    for line in text.splitlines():
        if line.startswith('['):
            name = line
            found[name] = {}
        elif name and '=' in line:
            key, _, value = line.partition('=')
            found[name][key] = value
    return found


class Move(unittest.TestCase):
    def setUp(self):
        self.home = pathlib.Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.home)
        self.bin = self.home / 'bin'
        self.bin.mkdir()
        self.calls = self.home / 'problems.txt'
        problems = self.bin / 'sparky-stereo-problems'
        problems.write_text('#!/bin/sh\nprintf "%%s\\n" "$*" >> %s\n' % self.calls)
        problems.chmod(0o755)
        (self.home / '.config').mkdir()
        self.rc = self.home / '.config' / 'plasma-org.kde.plasma.desktop-appletsrc'
        # the recipe's global theme, where an installed system has it (share/plasma/look-and-feel/NAME)
        self.share = self.home / 'share'
        (self.share / 'plasma/look-and-feel').mkdir(parents=True)
        (self.share / 'plasma/look-and-feel/org.sparkystereo.desktop').symlink_to(RECIPE / 'default/org.sparkystereo.desktop')
        self.env = dict(os.environ, HOME=str(self.home), XDG_CONFIG_HOME=str(self.home / '.config'),
                        XDG_STATE_HOME=str(self.home / '.local/state'), PATH='%s:%s' % (self.bin, os.environ['PATH']),
                        XDG_DATA_DIRS=str(self.share))

    def run_login(self):
        return subprocess.run([str(RECIPE / 'default' / 'first-login-wallpaper-type')], env=self.env,
                              capture_output=True, text=True)

    def test_image_desktop_moves_with_its_settings(self):
        self.rc.write_text(IMAGE_DESKTOP)
        self.assertEqual(self.run_login().returncode, 0)
        after = groups(self.rc.read_text())
        self.assertEqual(after['[Containments][1]']['wallpaperplugin'], 'org.sparky.stereoimage')
        self.assertEqual(after['[Containments][1][Wallpaper][org.sparky.stereoimage][General]'],
                         after['[Containments][1][Wallpaper][org.kde.image][General]'])
        self.assertEqual(after['[Containments][1][Wallpaper][org.sparky.stereoimage][General]']['FillMode'], '1')
        self.assertEqual(after['[Containments][1][Wallpaper][org.sparky.stereoimage][General]']['Image'],
                         'file:///home/person/Pictures/own picture.jpg')
        # every other group as it was: the panel (Plasma 6.7 writes wallpaperplugin=org.kde.image for a panel too, as
        # the account rows read; no wallpaper is drawn there), its widget, the Slideshow desktop, the other groups
        before = groups(IMAGE_DESKTOP)
        for name, keys in before.items():
            if name != '[Containments][1]':
                self.assertEqual(after[name], keys, name)
        self.assertEqual(after['[Containments][4]']['wallpaperplugin'], 'org.kde.slideshow')
        self.assertTrue((self.home / '.local/state/sparky-stereo-look/wallpaper-type-v1').exists())
        self.assertEqual(self.calls.read_text().split()[:3], ['clear', 'sparky-stereo-look', 'wallpaper-type'])

    def test_second_login_changes_nothing(self):
        self.rc.write_text(IMAGE_DESKTOP)
        self.run_login()
        # the person chose Plasma's Image again after the move: theirs
        self.rc.write_text(IMAGE_DESKTOP)
        self.assertEqual(self.run_login().returncode, 0)
        self.assertEqual(self.rc.read_text(), IMAGE_DESKTOP)

    def test_stereo_image_and_slideshow_left(self):
        text = IMAGE_DESKTOP.replace('wallpaperplugin=org.kde.image', 'wallpaperplugin=org.sparky.stereoimage')
        self.rc.write_text(text)
        self.assertEqual(self.run_login().returncode, 0)
        self.assertEqual(self.rc.read_text(), text)

    def test_new_account_is_only_marked(self):
        self.assertEqual(self.run_login().returncode, 0)
        self.assertFalse(self.rc.exists())
        self.assertTrue((self.home / '.local/state/sparky-stereo-look/wallpaper-type-v1').exists())

    def test_an_old_stereo_image_group_gives_way_to_what_the_person_sees(self):
        text = IMAGE_DESKTOP + '\n[Containments][1][Wallpaper][org.sparky.stereoimage][General]\nImage=file:///old.png\nFillMode=6\n'
        self.rc.write_text(text)
        self.run_login()
        after = groups(self.rc.read_text())
        self.assertEqual(after['[Containments][1][Wallpaper][org.sparky.stereoimage][General]']['Image'],
                         'file:///home/person/Pictures/own picture.jpg')
        self.assertEqual(self.rc.read_text().count('[Containments][1][Wallpaper][org.sparky.stereoimage][General]'), 1)

    def test_a_move_that_cannot_be_written_is_kept(self):
        if os.geteuid() == 0:
            self.skipTest('root writes anywhere')
        self.rc.write_text(IMAGE_DESKTOP)
        (self.home / '.config').chmod(0o500)
        self.addCleanup((self.home / '.config').chmod, 0o700)
        result = self.run_login()
        self.assertEqual(result.returncode, 1)
        call = self.calls.read_text().split('\n')[0]
        self.assertTrue(call.startswith('keep --repair '), call)
        self.assertIn('sparky-stereo-look wallpaper-type LOCAL2', call)
        self.assertEqual(self.rc.read_text(), IMAGE_DESKTOP)
        self.assertFalse((self.home / '.local/state/sparky-stereo-look/wallpaper-type-v1').exists())

    def other_look(self, defaults):
        look = self.home / 'other' / 'plasma/look-and-feel/org.sparkystereo.desktop/contents'
        look.mkdir(parents=True)
        (look / 'defaults').write_text(defaults)
        self.env['XDG_DATA_DIRS'] = '%s:%s' % (self.home / 'other', self.share)

    def test_the_target_is_the_type_the_global_theme_names(self):
        self.other_look('[Wallpaper]\nImage=SparkyOSOxygen\n\n[Desktop][org.kde.plasma.desktop]\nWallpaperPlugin=org.example.named\n')
        self.rc.write_text(IMAGE_DESKTOP)
        self.assertEqual(self.run_login().returncode, 0)
        after = groups(self.rc.read_text())
        self.assertEqual(after['[Containments][1]']['wallpaperplugin'], 'org.example.named')
        self.assertIn('[Containments][1][Wallpaper][org.example.named][General]', after)

    def test_a_global_theme_that_names_no_type_is_kept_and_said(self):
        self.other_look('[Wallpaper]\nImage=SparkyOSOxygen\n')
        self.rc.write_text(IMAGE_DESKTOP)
        result = self.run_login()
        self.assertEqual(result.returncode, 1)
        self.assertIn('names no wallpaper type', result.stderr)
        self.assertTrue(self.calls.read_text().startswith('keep --repair '))
        self.assertEqual(self.rc.read_text(), IMAGE_DESKTOP)
        self.assertFalse((self.home / '.local/state/sparky-stereo-look/wallpaper-type-v1').exists())

    @unittest.skipUnless(shutil.which('kreadconfig6'), 'kreadconfig6 (libkf6config-bin)')
    def test_kconfig_reads_the_moved_file(self):
        self.rc.write_text(IMAGE_DESKTOP)
        self.run_login()
        def read(*groups_and_key):
            *names, key = groups_and_key
            args = ['kreadconfig6', '--file', str(self.rc)]
            for name in names:
                args += ['--group', name]
            return subprocess.run(args + ['--key', key], capture_output=True, text=True, env=self.env).stdout.strip()
        self.assertEqual(read('Containments', '1', 'wallpaperplugin'), 'org.sparky.stereoimage')
        self.assertEqual(read('Containments', '1', 'Wallpaper', 'org.sparky.stereoimage', 'General', 'FillMode'), '1')
        self.assertEqual(read('Containments', '1', 'Wallpaper', 'org.sparky.stereoimage', 'General', 'Color'), '30,40,50')
        self.assertEqual(read('Containments', '4', 'wallpaperplugin'), 'org.kde.slideshow')


class FlatLook(unittest.TestCase):
    """The move keeps how the desktop looked (rows 677 and 676, continuations 5 and 6): the layer's decision for the
    desktop's own picture, read with plasma-stereo-wallpaper's stereo-decision (a stand-in here, which answers by the
    file's name as the layer answers for such a picture), says whether Stereo Image is moved with that picture named in
    KeepFlatPicture (shown as the file is while it is the wallpaper); Enable 3D is never written by the move."""
    run_login = Move.run_login

    def setUp(self):
        Move.setUp(self)
        decision = self.bin / 'stereo-decision'
        decision.write_text('#!/bin/sh\n'
                            'case "$1" in\n'
                            '  *unmarked-ultrawide*) echo "pair shape" ;;\n'
                            '  *anaglyph-colours*) echo "pair detection" ;;\n'
                            '  *marked-pair*) echo "pair file-mark" ;;\n'
                            '  *chosen*) echo "pair user" ;;\n'
                            '  *unreadable*) echo "stereo-decision: $1 cannot be read as a picture" >&2; exit 2 ;;\n'
                            '  *crashing*) echo "Segmentation fault" >&2; exit 139 ;;\n'
                            '  *) echo "flat none" ;;\n'
                            'esac\n')
        decision.chmod(0o755)
        self.env['SPARKY_STEREO_DECISION'] = str(decision)
        (self.home / 'Pictures').mkdir()

    def moved_with(self, name):
        picture = self.home / 'Pictures' / name
        picture.write_bytes(b'a picture')
        self.rc.write_text(IMAGE_DESKTOP.replace('file:///home/person/Pictures/own picture.jpg', 'file://%s' % picture))
        result = self.run_login()
        return result, groups(self.rc.read_text())

    def stereo_general(self, after):
        return after['[Containments][1][Wallpaper][org.sparky.stereoimage][General]']

    def test_unmarked_picture_in_the_band_keeps_its_flat_look(self):
        result, after = self.moved_with('unmarked-ultrawide 3440x1440.jpg')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(after['[Containments][1]']['wallpaperplugin'], 'org.sparky.stereoimage')
        general = self.stereo_general(after)
        # that picture, as the desktop names it, is kept flat; the desktop's own Enable 3D is left to the person
        self.assertEqual(general['KeepFlatPicture'], general['Image'])
        self.assertIn('unmarked-ultrawide', general['KeepFlatPicture'])
        self.assertNotIn('Enable3D', general)
        # the Image group as it was, the picture and every other setting carried
        self.assertNotIn('KeepFlatPicture', after['[Containments][1][Wallpaper][org.kde.image][General]'])
        self.assertEqual(general['FillMode'], '1')

    def test_anaglyph_colours_keep_the_flat_look(self):
        result, after = self.moved_with('anaglyph-colours.png')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('anaglyph-colours.png', self.stereo_general(after)['KeepFlatPicture'])
        self.assertNotIn('Enable3D', self.stereo_general(after))

    def test_marked_pair_moves_with_3d_on(self):
        result, after = self.moved_with('marked-pair.pns')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn('KeepFlatPicture', self.stereo_general(after))

    def test_unmarked_16_9_picture_has_nothing_to_keep_flat(self):
        result, after = self.moved_with('holiday 1920x1080.jpg')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn('KeepFlatPicture', self.stereo_general(after))
        self.assertNotIn('Enable3D', self.stereo_general(after))

    def test_a_per_file_choice_moves_with_3d_on(self):
        result, after = self.moved_with('chosen as side by side.jpg')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn('KeepFlatPicture', self.stereo_general(after))
        self.assertNotIn('Enable3D', self.stereo_general(after))

    def test_a_picture_that_is_gone_moves_with_3d_on(self):
        self.rc.write_text(IMAGE_DESKTOP)
        self.assertEqual(self.run_login().returncode, 0)
        self.assertNotIn('KeepFlatPicture', self.stereo_general(groups(self.rc.read_text())))

    def test_a_picture_the_layer_cannot_read_has_nothing_to_keep_flat(self):
        # a damaged file: the layer shows no pair of it on either type, so the desktop moves with 3D on
        result, after = self.moved_with('unreadable.jpg')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(after['[Containments][1]']['wallpaperplugin'], 'org.sparky.stereoimage')
        self.assertNotIn('KeepFlatPicture', self.stereo_general(after))
        self.assertNotIn('Enable3D', self.stereo_general(after))

    def test_a_decision_that_cannot_be_had_is_kept_and_said(self):
        result, after = self.moved_with('crashing.jpg')
        self.assertEqual(result.returncode, 1)
        # nothing moved, nothing marked: tried again at the next login, the problem kept with the layer's reason
        self.assertEqual(after['[Containments][1]']['wallpaperplugin'], 'org.kde.image')
        self.assertFalse((self.home / '.local/state/sparky-stereo-look/wallpaper-type-v1').exists())
        kept = self.calls.read_text()
        self.assertIn('keep', kept)
        self.assertIn('Segmentation fault', kept)

    def test_a_missing_decision_program_is_kept_and_said(self):
        self.env['SPARKY_STEREO_DECISION'] = str(self.bin / 'no-such-program')
        result, after = self.moved_with('holiday 1920x1080.jpg')
        self.assertEqual(result.returncode, 1)
        self.assertEqual(after['[Containments][1]']['wallpaperplugin'], 'org.kde.image')
        self.assertIn('could not say what it shows', self.calls.read_text())

    def test_the_repair_keeps_the_picture_of_the_desktops_it_names_flat(self):
        script = mover.repair_script('org.sparky.stereoimage', ['1'])
        self.assertIn('["1"].indexOf(String(d.id))', script)
        self.assertIn('d.writeConfig("KeepFlatPicture", d.readConfig("Image"))', script)
        self.assertNotIn('"Enable3D"', script)
        self.assertIn('[].indexOf', mover.repair_script('org.sparky.stereoimage'))


class Pieces(unittest.TestCase):
    def test_the_types_share_their_settings(self):
        # every key the Image type keeps is a key of Stereo Image (plasma-stereo-wallpaper's main.xml has the same
        # entries as plasma-workspace's wallpapers/image/imagepackage/contents/config/main.xml), so nothing is lost
        self.assertIn('d.wallpaperPlugin = "org.sparky.stereoimage"', mover.repair_script('org.sparky.stereoimage'))
        self.assertEqual(mover.move('[Containments][1]\nwallpaperplugin=org.kde.color\n', 'org.sparky.stereoimage')[1], 0)

    def test_the_type_is_named_once_in_the_global_theme(self):
        # Plasma's shell (plasma-workspace with the later-desktops patch) reads [Desktop][org.kde.plasma.desktop] WallpaperPlugin for every
        # desktop it creates, a new account's first ones included: the layout script and this move name no type
        defaults = (RECIPE / 'default/org.sparkystereo.desktop/contents/defaults').read_text()
        self.assertEqual(defaults.count('[Desktop][org.kde.plasma.desktop]\nWallpaperPlugin=org.sparky.stereoimage\n'), 1)
        layout = (RECIPE / 'default/org.sparkystereo.desktop/contents/layouts/org.kde.plasma.desktop-layout.js').read_text()
        self.assertNotIn('wallpaperPlugin =', layout)
        # the icons' arrangement too: the theme's [General] group for every desktop the shell creates, none in the layout
        self.assertEqual(defaults.count('[Desktop][org.kde.plasma.desktop][General]\narrangement=1\n'), 1)
        self.assertNotIn('writeConfig("arrangement"', layout)
        code = (RECIPE / 'default/first-login-wallpaper-type').read_text().split('"""', 2)[2]  # after the module's text
        self.assertNotIn('org.sparky.stereoimage', code)

    def test_env_script_runs_the_move(self):
        env = (RECIPE / 'default/xdg/plasma-workspace/env/30-sparky-stereo-wallpaper-type.sh').read_text()
        self.assertIn('/usr/lib/sparky-stereo-look/first-login-wallpaper-type', env)


if __name__ == '__main__':
    unittest.main()
