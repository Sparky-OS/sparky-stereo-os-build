#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Make the edition's Wine 11.0 source (row 609) from Debian's wine 11.0~repack-1.

Run on a fresh `dpkg-source -x` of Debian's signed 11.0~repack-1 descriptor (Debian's own patches applied).
It adds the series in patches/wine-11.0 (applied with fuzz 0), the libstereo-declare dependencies of
the published +stereo3d8, one changelog entry for +stereo3d1, then Lean Code (+lc1) with the WIDL/WRC
header preservation, and keeps debian/control.in in step with debian/control.
Nothing else of Debian's packaging is changed: Debian's 11.0 already carries the launcher's prefix-matched
loader, /usr/bin/wineserver and the temporary-directory fix, and testing has its build inputs.
"""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'repo'))
import reproducible

BASE = '11.0~repack-1'
STEREO = BASE + '+stereo3d1'
NEXT = STEREO + '+lc1'
DECLARE = '1.8.0-1'
PRESERVE = (
    '--preserve-source', '*.h',
    'WIDL and WRC also preprocess shared headers and reject filename-less line directives; preserve their exact inputs',
    '--preserve-source', 'dlls/user32/tests/sysparams.c',
    'Wine 11.0 has a comment line inside the TEST_NONCLIENTMETRICS_REG macro; without it GCC records the macro '
    'body without the space the comment gave, so the lean file is refused (a test; Debian configures --disable-tests)',
)
ENTRIES = [
    'Sparky Stereo OS on Debian\'s Wine 11.0: the stereo patches ported to Wine 11.0\'s shared client surfaces '
    '(debian/patches/stereo3d/0001 to 0007): the client window of a window declared full side by side holds both '
    'views for OpenGL and Vulkan, also when the Vulkan surface is made after the doubling, and while Wine\'s own '
    'resize of the window waits for the window manager (twice the window\'s width, so the first frame after a resize '
    'is not lost); a GLX drawable\'s stereo '
    'declaration is carried to the whole window; quad-buffer drawables keep one view\'s size; popups carry their '
    'window types and menu parents; a DXVK stereo swapchain\'s surface is a declared native child of its window, '
    'never redirected by Wine while the compositor redirects it, and gone from the X server when its surface is '
    'destroyed.',
    'winex11.drv keeps GLX as the default OpenGL backend (stereo3d/0008): Wine 11.0\'s EGL backend offers no stereo '
    'pixel format, so a quad-buffer program would lose its pair; UseEGL=Y under HKCU\\Software\\Wine\\X11 Driver '
    'still selects EGL, and Wine\'s log then says that a quad-buffer program draws one view there.',
    'winebus and dinput on Wine 11.0 (input/0001 to 0003): a joystick\'s buttons from the kernel\'s EV_BTN event '
    '(the idea of Wine merge request 9853, Tomasz Pakula), only eventN nodes of the input subsystem, and HID '
    'button 128.',
    'libwine depends on libstereo-declare1 and the build on libstereo-declare-dev, as in 10.0~repack-12+stereo3d8.',
    'Debian\'s packaging now carries what +stereo3d1 to +stereo3d6 added: the wine launcher\'s prefix-matched loader '
    'and the temporary-directory fix (10.0~repack-12.2) and /usr/bin/wineserver (10.0~repack-12.1); testing has '
    'the unicode, LDAP and Vulkan registry inputs, so the trixie pins, the registry pin and -Wno-error are gone.',
]


def add_after(text, anchor, line, what):
    """Add line after anchor in the first stanza of text (the stanza a Package: line just opened)."""
    stanza, separator, rest = text.partition('\n\n')
    if stanza.count(anchor) != 1:
        raise ValueError('Debian changed ' + what + '; review the anchor')
    return stanza.replace(anchor, anchor + line) + separator + rest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('--toolkit', type=Path, default=Path(__file__).resolve().parents[2])
    args = parser.parse_args()
    source = args.source.resolve()
    toolkit = args.toolkit.resolve()
    recipe = Path(__file__).resolve().parent
    stamp = reproducible.recipe_epoch([recipe])
    env = os.environ | {'DEBFULLNAME': 'Daniel Ramos (Capitain Jack)', 'DEBEMAIL': 'Capitain_Jack@yahoo.com',
                        'QUILT_PATCHES': 'debian/patches', 'PYTHONPATH': str(toolkit), 'SOURCE_DATE_EPOCH': str(stamp)}
    old = subprocess.check_output(['dpkg-parsechangelog', '-SVersion'], cwd=source, text=True).strip()
    if old != BASE or (source / '.sparky-lc').exists() or (source / 'debian/sparky-lean-toolkit').exists():
        raise ValueError('Expected a fresh extraction of Debian\'s wine ' + BASE + ', found ' + old)
    rules = (source / 'debian/rules').read_text()
    if '--enable-archs=x86_64,i386' not in rules or '--enable-werror' not in rules:
        raise ValueError('Expected Debian\'s WoW64 and -Werror configuration')
    patches = recipe / 'patches/wine-11.0'
    names = [line.strip() for line in (patches / 'series').read_text().splitlines() if line.strip()]
    series = source / 'debian/patches/series'
    present = series.read_text().split()
    for name in names:
        if name in present or (source / 'debian/patches' / name).exists():
            raise ValueError('Refusing to replace an existing Wine patch: ' + name)
    for name in names:
        target = source / 'debian/patches' / name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(patches / name, target)
    with series.open('a') as stream:
        stream.write(''.join(name + '\n' for name in names))
    subprocess.run(['quilt', 'push', '-a', '--fuzz=0'], cwd=source, env=env, check=True)

    control = source / 'debian/control'
    text = control.read_text().replace('Build-Depends:\n', 'Build-Depends:\n libstereo-declare-dev (>= ' + DECLARE + '),\n', 1)
    anchor = 'Package: libwine\n'
    head, sep, rest = text.partition(anchor)
    rest = add_after(rest, '\nDepends:\n', ' libstereo-declare1 (>= ' + DECLARE + '),\n', 'the libwine stanza')
    control.write_text(head + sep + rest)
    template = source / 'debian/control.in'
    text = template.read_text().replace('Build-Depends:\n', 'Build-Depends:\n libstereo-declare-dev (>= ' + DECLARE + '),\n', 1)
    head, sep, rest = text.partition('Package: libwineVERSION\n')
    rest = add_after(rest, '\nDepends:\n', ' libstereo-declare1 (>= ' + DECLARE + '),\n', 'the libwine template')
    template.write_text(head + sep + rest)
    subprocess.run(['sh', 'debian/scripts/check-control'], cwd=source, env=env, check=True)

    date = reproducible.rfc2822(stamp)
    subprocess.run(['dch', '--date', date, '--newversion', STEREO, '--distribution', 'unstable', ENTRIES[0]], cwd=source, env=env, check=True)
    for message in ENTRIES[1:]:
        subprocess.run(['dch', '--date', date, '--append', message], cwd=source, env=env, check=True)
    subprocess.run([sys.executable, '-m', 'lean.debian_prepare', str(source), NEXT, '--toolkit', str(toolkit),
                    '--build-dependency', 'bubblewrap', *PRESERVE], env=env, check=True)
    subprocess.run([sys.executable, str(recipe / 'sync-control.py'), str(source)], env=env, check=True)
    reproducible.normalize_tree(source, stamp)


if __name__ == '__main__':
    main()
