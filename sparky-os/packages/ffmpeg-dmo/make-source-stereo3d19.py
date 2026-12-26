#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Make ffmpeg-dmo 10:9.1-dmo1+stereo3d19+lc1: the published +stereo3d18 source with Fraunhofer's AAC encoders in the
normal build, to be built against shine 4 (libshine4).

Usage: make-source-stereo3d19.py PUBLISHED18_DSC DMO_DSC OUTDIR
PUBLISHED18_DSC is the published ffmpeg-dmo_9.1-dmo1+stereo3d18+lc1.dsc, DMO_DSC deb-multimedia's newest source of the
same FFmpeg release (ffmpeg-dmo_9.1-dmo5.dsc); both are checked against media/ffmpeg/stereo3d19/sources.sha256, and
their packaging tarballs against the sums they name.
The source starts from the published one, not from deb-multimedia's: the patch series, the side data numbers and the
exports are then the published bytes, and only debian/control, debian/rules, debian/copyright, the changelog and the
Lean Code toolkit can differ (repo/lc-successor.py --in-place --overlay stops on anything else). Steps:
  1. debian/control: libfdk-aac-dev and libfdk-xhe-aac-dev without a build profile;
  2. debian/rules: --enable-libfdk-aac, --enable-libfdk-xhe-aac and --enable-nonfree in the main option list, at the
     places deb-multimedia's rules have them, and no profile block;
  3. debian/copyright: Fraunhofer's two licences, complete (media/ffmpeg/stereo3d19/fraunhofer-licences.copyright),
     and the paragraph about non-free libraries says what these packages link;
  4. deb-multimedia's own control and rules are read, and the script stops unless they name the two libraries the same way;
  5. lc-successor.py adds the changelog entries and this tree's toolkit and packs the source, dated by the recipe's commit.
"""
import hashlib
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

SPARKY_OS = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(SPARKY_OS / 'repo'))
import reproducible

RECIPE = SPARKY_OS / 'media/ffmpeg/stereo3d19'
NEXT = '10:9.1-dmo1+stereo3d19'
PROFILE = 'pkg.ffmpeg-dmo.fdk'
OPTIONS = ['--enable-libfdk-aac', '--enable-libfdk-xhe-aac', '--enable-nonfree']

CONTROL = [
    ('libfdk-aac-dev <pkg.ffmpeg-dmo.fdk>,', 'libfdk-aac-dev,'),
    ('libfdk-xhe-aac-dev <pkg.ffmpeg-dmo.fdk>,', 'libfdk-xhe-aac-dev,'),
]
RULES = [
    ('\t--enable-libdvdread \\\n\t--enable-libflite \\\n',
     '\t--enable-libdvdread \\\n\t--enable-libfdk-aac \\\n\t--enable-libfdk-xhe-aac \\\n\t--enable-libflite \\\n'),
    ('\t--enable-lv2 \\\n\t--enable-openal \\\n', '\t--enable-lv2 \\\n\t--enable-nonfree \\\n\t--enable-openal \\\n'),
]
PROFILE_BLOCK = re.compile(r"# Fraunhofer's AAC encoder \(libfdk-aac\)(?:.*\n)+?ifneq \(,\$\(filter "
                           + re.escape(PROFILE) + r",\$\(DEB_BUILD_PROFILES\)\)\)\n.*\nendif\n\n")
COPYRIGHT = [
    (''' FFmpeg can also be combined with non-free libraries, which would make the
 resulting binaries unredistributable.
 But this is not done for the Debian packages.
''', ''' libavcodec63 links Fraunhofer's AAC libraries (libfdk-aac2 and libfdk-xhe-aac0),
 as deb-multimedia's build does; their complete licences are at the end of this
 file.
'''),
]
ITEMS = [
    'Build against shine 4 (libshine4): Debian testing replaced libshine3, so libavcodec63 of +stereo3d18 could not be '
    'installed on a new system any more. FFmpeg\'s libshine encoder builds unchanged on shine\'s 3.x names, as in '
    'deb-multimedia\'s 10:9.1-dmo5 ("Build with libshine4", Christian Marillat).',
    'Build with Fraunhofer\'s AAC encoder (libfdk-aac) and xHE-AAC encoder (libfdk-xhe-aac), as deb-multimedia\'s own '
    'ffmpeg-dmo is built: ffmpeg -c:a libfdk_aac and libfdk_xhe_aac work as installed. The build profile that enabled '
    'them in a build on one computer is gone, and so is the build that sparky-stereo-ffmpeg-fdk made there.',
    'debian/copyright: the complete licences of the two libraries, from the NOTICE files of deb-multimedia\'s '
    'fdk-aac-dmo 3.0.0.',
    'The patch series, the side data values and the libraries\' exports are those of +stereo3d18.',
]


def stop(message):
    sys.exit(f'make-source-stereo3d19: {message}')


def once(text, old, new, what):
    if text.count(old) != 1:
        stop(f'{what}: expected exactly one {old!r}, found {text.count(old)}')
    return text.replace(old, new)


def debian_tarball(dsc):
    return dsc.with_name(dsc.name.removesuffix('.dsc') + '.debian.tar.xz')


def debian_file(dsc, name):
    return subprocess.check_output(['tar', '-xJOf', str(debian_tarball(dsc)), f'debian/{name}']).decode()


def options(rules):
    """The words of the main option list: the CONFIG_ALL assignment, from its first line to the first without a backslash."""
    m = re.search(r'^CONFIG_ALL\s*[:+]?=(?:.*\\\n)*.*\n', rules, re.M)
    if not m:
        stop('debian/rules has no CONFIG_ALL list')
    return re.findall(r'--[\w=+.,-]+', m.group(0))


def main():
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    published, dmo, out = (Path(a).resolve() for a in sys.argv[1:4])
    wanted = dict(line.split()[::-1] for line in (RECIPE / 'sources.sha256').read_text().splitlines() if line.strip())
    for dsc in (published, dmo):
        if wanted.get(dsc.name) != hashlib.sha256(dsc.read_bytes()).hexdigest():
            stop(f'{dsc.name} does not have the sum the recipe names')
        tarball = debian_tarball(dsc)
        sums = dsc.read_text(encoding='utf-8').split('Checksums-Sha256:', 1)[1].split('\nFiles:', 1)[0]
        if hashlib.sha256(tarball.read_bytes()).hexdigest() not in sums.split():
            stop(f'{tarball.name} does not have the sum {dsc.name} names')
    try:
        stamp = reproducible.epoch([RECIPE, Path(__file__)])
    except reproducible.NoRecipeDate as error:
        stop(error)

    control = debian_file(published, 'control')
    for old, new in CONTROL:
        control = once(control, old, new, 'debian/control')
    before = debian_file(published, 'rules')
    rules, blocks = PROFILE_BLOCK.subn('', before)
    if blocks != 1:
        stop(f'debian/rules: expected one block of the {PROFILE} profile, found {blocks}')
    for old, new in RULES:
        rules = once(rules, old, new, 'debian/rules')
    for name, text in (('control', control), ('rules', rules)):
        if PROFILE in text:
            stop(f'debian/{name} still names the {PROFILE} profile')
    if sorted(set(options(rules)) - set(options(before))) != sorted(OPTIONS) or set(options(before)) - set(options(rules)):
        stop('the main option list changed by more than ' + ' '.join(OPTIONS))
    theirs = debian_file(dmo, 'rules')
    if [o for o in options(theirs) if o in OPTIONS] != [o for o in options(rules) if o in OPTIONS]:
        stop('deb-multimedia\'s debian/rules names the Fraunhofer options another way')
    deps = debian_file(dmo, 'control')
    for name in ('libfdk-aac-dev', 'libfdk-xhe-aac-dev'):
        if not re.search(rf'[ ,]{name},', deps):
            stop(f'deb-multimedia\'s debian/control does not build-depend on {name} unconditionally')
    copyright_ = debian_file(published, 'copyright')
    for old, new in COPYRIGHT:
        copyright_ = once(copyright_, old, new, 'debian/copyright')
    copyright_ = copyright_.rstrip('\n') + '\n\n' + (RECIPE / 'fraunhofer-licences.copyright').read_text(encoding='utf-8')

    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='mk19-', dir=out) as work:
        overlay = Path(work) / 'overlay'
        overlay.mkdir()
        for name, text, mode in (('control', control, 0o644), ('rules', rules, 0o755), ('copyright', copyright_, 0o644)):
            (overlay / name).write_text(text, encoding='utf-8')
            (overlay / name).chmod(mode)
        command = [sys.executable, str(SPARKY_OS / 'repo/lc-successor.py'), '--in-place', '--overlay', str(overlay),
                   '--work', work, '--source-date-epoch', str(stamp), '--next', NEXT]
        for item in ITEMS:
            command += ['--item', item]
        subprocess.run([*command, str(published), str(out)], check=True)
    for f in published.parent.glob('ffmpeg-dmo_9.1.orig.tar.xz*'):
        shutil.copyfile(f, out / f.name)
    print(sorted(p.name for p in out.iterdir()))


if __name__ == '__main__':
    main()
