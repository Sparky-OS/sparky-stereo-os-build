#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Created by Daniel Ramos (Capitain Jack) 2026/12/04. Copyright 2026 under the GNU GPL3 License.
"""Make mesa 26.3.1-1+stereo3d1(+lc1): Debian's 26.3.1-1 (experimental) with the edition's series and packaging, to
follow Mesa 26.3 (queue row 607, branch order607-263, never merged and never staged).

Usage: make-source-26.3.1-stereo3d1.py DEBIAN_DSC PUBLISHED29_DSC OUTDIR
DEBIAN_DSC is Debian's mesa_26.3.1-1.dsc (apt-get source --download-only mesa=26.3.1-1), PUBLISHED29_DSC the published
mesa_26.1.6-1+stereo3d29+lc1.dsc; both are checked against base-26.3.1/sources.sha256 and dpkg-source checks every file
they name, so the source is made from inputs named by their sums, never from a work tree. A new upstream tarball rules out
lc-successor.py (it keeps the published orig tarball), so this route takes the ffmpeg-dmo recipe's form
(make-source-stereo3d18.py), as make-source-26.2.8-stereo3d1.py does. Steps:
  1. Debian's 26.3.1-1 tree (its packaging taken whole, OpenGL ES 1 off as it has it);
  2. the edition's changes to debian/control and debian/control.in, debian/rules and mesa-vulkan-drivers.install, each
     applied exactly once or the script stops: the build dependencies sparky-stereo-problems [amd64], libudev-dev and
     libxcb-keysyms1-dev; sparky-stereo-problems and the Breaks of libegl-mesa0 and libglx-mesa0; the package
     mesa-vulkan-layer-stereo; the stereo layer on 64-bit LLVM architectures; the problems library's path; the journal
     catalogs of the ten languages; the Vulkan layers of mesa-vulkan-drivers named one by one (no anti-lag layer in 26.3);
  3. the edition's own files of debian/ taken from the published +stereo3d29 as they are (the notices in ten languages,
     the maintainer scripts and the stereo layer's package files, the autopkgtests and their control stanzas); none of
     them may exist in Debian's tree; and base-26.3.1/sparky-lean-retired-stereo-imports as
     debian/sparky-lean-retired-stereo-imports: the three libgallium imports Mesa 26.3 folded into other functions, which
     the link gate counts as stereo because Debian names libgallium after the package version;
  4. the series: Debian's 26.3.1-1 carries none, so the edition's 43 of base-26.3.1/patches (base-26.3.1/patches/series);
  5. the changelog: the +stereo3d1 entry, Debian's stanzas newer than 26.1.6-1 (26.3.1-1 and its 26.2 line), the published
     source's entries down to
     +stereo3d7 (the +lc1 entries among them, as published), then Debian's history from 26.1.6-1 down (checked equal to
     the published source's);
  6. the published source's Lean Code preserve plan carried by lean.debian_prepare, then dpkg-source -b next to the orig
     tarball and its signature, dated by the recipe's commit (ORDER 421).
"""
import hashlib
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

SPARKY_OS = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(SPARKY_OS))
sys.path.insert(0, str(SPARKY_OS / 'repo'))
from lean import debian_prepare  # noqa: E402
import reproducible  # noqa: E402

RECIPE = Path(__file__).resolve().parent / 'base-26.3.1'
NEXT = '26.3.1-1+stereo3d1'
DEBIAN = '26.3.1-1'
PUBLISHED = '26.1.6-1+stereo3d29+lc1'
SPLIT = '26.1.6-1'
ORIG = 'mesa_26.3.1.orig.tar.xz'

CONTROL = [
    (' debhelper-compat (= 13),\n', ' debhelper-compat (= 13),\n sparky-stereo-problems (>= 0.1.2) [amd64],\n'),
    (' libva-dev (>= 1.6.0) [linux-any],\n', ' libudev-dev [linux-any],\n libva-dev (>= 1.6.0) [linux-any],\n'),
    (' libxcb-present-dev,\n', ' libxcb-keysyms1-dev,\n libxcb-present-dev,\n'),
    ('''Package: libegl-mesa0
Section: libs
Architecture: any
Depends:
 libgbm1 (= ${binary:Version}) [!hurd-any],
 mesa-libgallium (= ${binary:Version}),
 ${misc:Depends},
 ${shlibs:Depends}
Provides: libegl-vendor
''', '''Package: libegl-mesa0
Section: libs
Architecture: any
Depends:
 sparky-stereo-problems (>= 0.1.2) [amd64],
 libgbm1 (= ${binary:Version}) [!hurd-any],
 mesa-libgallium (= ${binary:Version}),
 ${misc:Depends},
 ${shlibs:Depends}
Provides: libegl-vendor
Breaks:
 kwin-wayland (<< 4:6.7.4-2+stereo3d24~),
 libnvidia-egl-wayland1 (<< 1:1.1.21-1+stereo3d2~),
'''),
    ('''Depends:
 libgl1-mesa-dri,
 mesa-libgallium (= ${binary:Version}),
''', '''Depends:
 libgl1-mesa-dri,
 sparky-stereo-problems (>= 0.1.2) [amd64],
 mesa-libgallium (= ${binary:Version}),
'''),
    ('Breaks: glx-diversions (<< 0.8.4~), libopengl-perl (<< 0.6704+dfsg-2)\n',
     'Breaks: glx-diversions (<< 0.8.4~), libopengl-perl (<< 0.6704+dfsg-2), xwayland (<< 2:24.1.15-1+stereo3d2~)\n'),
    ('Package: mesa-opencl-icd\n', '''Package: mesa-vulkan-layer-stereo
Section: libs
Architecture: amd64
Pre-Depends: ${misc:Pre-Depends}
Depends: sparky-stereo-problems (>= 0.1.2), libvulkan1, mesa-vulkan-drivers (= ${binary:Version}), ${misc:Depends}, ${shlibs:Depends}
Description: Mesa Vulkan full side-by-side stereo layer
 This package provides the Mesa Vulkan layer that exposes two image
 array layers on compositor-supported X11 and Wayland surfaces and presents
 them as a full side-by-side stereo image.
 .
 The layer is enabled by default for compositor-announced stereo surfaces.
 Set DISABLE_LAYER_MESA_STEREO=1 to disable it for troubleshooting.

Package: mesa-opencl-icd
'''),
]
RULES = [
    ('\tVULKAN_DRIVERS += amd swrast virtio\n',
     '\tVULKAN_DRIVERS += amd swrast virtio\n\tifeq ($(DEB_HOST_ARCH_BITS),64)\n\tVULKAN_LAYERS += stereo\n\tendif\n'),
    ('\t-Dglvnd=enabled \\\n', '\t-Dglvnd=enabled \\\n'
     '\t-Dsparky-stereo-problems-library=/usr/lib/x86_64-linux-gnu/sparky-stereo-problems/libsparky-stereo-problems.so.0 \\\n'),
    ('\tdh_install -a\n\n', '''\tdh_install -a

\t# The messages of the problems GLX keeps, as journal catalogs (debian/lang, the ten languages). The engine is an
\t# amd64 package; a 32-bit program runs its command, which reads these.
  ifeq ($(DEB_HOST_ARCH), amd64)
\tinstall -m755 -d debian/libglx-mesa0/usr/lib/systemd/catalog
\tsparky-stereo-problems catalog libglx-mesa0 debian/lang debian/libglx-mesa0/usr/lib/systemd/catalog \\
\t\t--subject LOCAL1 --subject LOCAL3=LOCAL4
\tinstall -m755 -d debian/libegl-mesa0/usr/lib/systemd/catalog
\tsparky-stereo-problems catalog libegl-mesa0 debian/lang-pair debian/libegl-mesa0/usr/lib/systemd/catalog --subject LOCAL1
\tinstall -m755 -d debian/mesa-vulkan-layer-stereo/usr/lib/systemd/catalog
\tsparky-stereo-problems catalog mesa-vulkan-layer-stereo debian/lang-layer debian/mesa-vulkan-layer-stereo/usr/lib/systemd/catalog --subject LOCAL1 --subject LOCAL3=LOCAL4
  endif

'''),
]
VULKAN_INSTALL = [
    ('usr/lib/*/libVkLayer_*.so\n', 'usr/lib/*/libVkLayer_MESA_device_select.so\n'
     'usr/lib/*/libVkLayer_MESA_overlay.so\nusr/lib/*/libVkLayer_MESA_screenshot.so\nusr/lib/*/libVkLayer_INTEL_nullhw.so\n'),
    ('usr/share/vulkan/explicit_layer.d/*.json\n', 'usr/share/vulkan/explicit_layer.d/VkLayer_INTEL_nullhw.json\n'
     'usr/share/vulkan/explicit_layer.d/VkLayer_MESA_overlay.json\nusr/share/vulkan/explicit_layer.d/VkLayer_MESA_screenshot.json\n'),
    ('usr/share/vulkan/implicit_layer.d/*.json\n', 'usr/share/vulkan/implicit_layer.d/VkLayer_MESA_device_select.json\n'),
]
# the edition's own files of debian/, carried from the published +stereo3d29 as they are
EDITION_FILES = [
    'lang', 'lang-layer', 'lang-pair', 'libegl-mesa0.postrm', 'libglx-mesa0.postrm',
    'mesa-vulkan-layer-stereo.install', 'mesa-vulkan-layer-stereo.lintian-overrides', 'mesa-vulkan-layer-stereo.postrm',
    'mesa-vulkan-layer-stereo.triggers',
    'tests/egl-covered.c', 'tests/egl-pair-copied', 'tests/egl-surfaceless-sparse-tail.c', 'tests/egl-surfaceless-ssbo64.c',
    'tests/glx-back-both-eyes', 'tests/glx-covered.c', 'tests/glx-draw-buffers.c', 'tests/glx-pair-copied',
    'tests/zink-sparse-tail', 'tests/zink-ssbo64', 'tests/zink-surfaceless',
]


def once(text, old, new, what):
    if text.count(old) != 1:
        sys.exit(f'make-source-26.3.1-stereo3d1: {what}: expected exactly one {old!r}, found {text.count(old)}')
    return text.replace(old, new)


def sha256(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def stanzas(changelog):
    """[(version, text)] of a Debian changelog, in order."""
    out = []
    for part in re.split(r'(?m)^(?=mesa \()', changelog):
        if part.strip():
            m = re.match(r'mesa \(([^)]+)\)', part)
            if not m:
                sys.exit('make-source-26.3.1-stereo3d1: a changelog stanza without a version')
            out.append((m.group(1), part))
    return out


def edit(path, pairs, what):
    text = path.read_text()
    for old, new in pairs:
        text = once(text, old, new, what)
    path.write_text(text)


def main():
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    deb_dsc, p29_dsc, out = (Path(a).resolve() for a in sys.argv[1:4])
    wanted = dict(line.split()[::-1] for line in (RECIPE / 'sources.sha256').read_text().splitlines() if line.strip())
    for dsc in (deb_dsc, p29_dsc):
        if wanted.get(dsc.name) != sha256(dsc):
            sys.exit(f'make-source-26.3.1-stereo3d1: {dsc.name} does not have the sum the recipe names')
    try:
        stamp = reproducible.epoch([RECIPE, Path(__file__)])
    except reproducible.NoRecipeDate as error:
        sys.exit(f'make-source-26.3.1-stereo3d1: {error}')
    os.environ.update(DEBFULLNAME='Daniel Ramos (Capitain Jack)', DEBEMAIL='Capitain_Jack@yahoo.com', TZ='UTC',
                      SOURCE_DATE_EPOCH=str(stamp))
    out.mkdir(parents=True, exist_ok=True)
    work = Path(tempfile.mkdtemp(prefix='mk-mesa-', dir=out))
    new, p29 = work / 'new', work / 'p29'
    subprocess.run(['dpkg-source', '--skip-patches', '-x', str(deb_dsc), str(new)], check=True, stdout=subprocess.DEVNULL)
    subprocess.run(['dpkg-source', '--skip-patches', '-x', str(p29_dsc), str(p29)], check=True, stdout=subprocess.DEVNULL)
    version = subprocess.check_output(['dpkg-parsechangelog', '-l', str(new / 'debian/changelog'), '-SVersion'], text=True).strip()
    if version != DEBIAN:
        sys.exit(f'make-source-26.3.1-stereo3d1: {deb_dsc.name} gives {version}, not {DEBIAN}')
    # the published plan, as lean.debian_prepare wrote it, is handed back byte for byte
    plan = work / 'plan.json'
    shutil.copyfile(p29 / 'debian/sparky-lean-preserve.json', plan)
    deb, pub = new / 'debian', p29 / 'debian'
    for name in ('control', 'control.in'):
        edit(deb / name, CONTROL, f'debian/{name}')
    edit(deb / 'rules', RULES, 'debian/rules')
    edit(deb / 'mesa-vulkan-drivers.install', VULKAN_INSTALL, 'debian/mesa-vulkan-drivers.install')
    for rel in EDITION_FILES:
        if (deb / rel).exists():
            sys.exit(f'make-source-26.3.1-stereo3d1: Debian\'s tree already has debian/{rel}')
        if (pub / rel).is_dir():
            shutil.copytree(pub / rel, deb / rel)
        else:
            shutil.copy2(pub / rel, deb / rel)
    # the libgallium imports Mesa 26.3 folded into other functions, declared to the link gate with their reasons
    # (base-26.3.1/sparky-lean-retired-stereo-imports; lean/archive.md, "A stereo call retired on purpose")
    if (deb / 'sparky-lean-retired-stereo-imports').exists():
        sys.exit("make-source-26.3.1-stereo3d1: Debian's tree already has debian/sparky-lean-retired-stereo-imports")
    shutil.copy2(RECIPE / 'sparky-lean-retired-stereo-imports', deb / 'sparky-lean-retired-stereo-imports')
    # debian/tests/control: Debian's stanza is the published one's first; the edition's stanzas follow it
    debian_tests, published_tests = (deb / 'tests/control').read_text(), (pub / 'tests/control').read_text()
    if not published_tests.startswith(debian_tests):
        sys.exit('make-source-26.3.1-stereo3d1: the published debian/tests/control does not start with Debian\'s')
    (deb / 'tests/control').write_text(published_tests)
    pd = deb / 'patches'
    series = [p for p in (RECIPE / 'patches/series').read_text().split('\n') if p]
    debian_series = [p for p in (pd / 'series').read_text().split('\n') if p and not p.startswith('#')]
    if series[:len(debian_series)] != debian_series:
        sys.exit('make-source-26.3.1-stereo3d1: the recipe\'s series does not start with Debian\'s patches')
    for p in series[len(debian_series):]:
        if (pd / p).exists():
            sys.exit(f'make-source-26.3.1-stereo3d1: Debian\'s tree already has debian/patches/{p}')
        shutil.copy2(RECIPE / 'patches' / p, pd / p)
    shutil.copy2(RECIPE / 'patches/series', pd / 'series')
    missing = [p for p in series if not (pd / p).is_file()]
    if missing:
        sys.exit(f'make-source-26.3.1-stereo3d1: the series names patches the tree lacks: {missing}')
    deb_st = stanzas((deb / 'changelog').read_text())
    pub_st = stanzas((pub / 'changelog').read_text())
    if pub_st[0][0] != PUBLISHED:
        sys.exit(f'make-source-26.3.1-stereo3d1: the published changelog starts at {pub_st[0][0]}, not {PUBLISHED}')
    di = next(i for i, (v, _) in enumerate(deb_st) if v == SPLIT)
    pi = next(i for i, (v, _) in enumerate(pub_st) if v == SPLIT)
    if [t for _, t in deb_st[di:]] != [t for _, t in pub_st[pi:]]:
        sys.exit(f'make-source-26.3.1-stereo3d1: Debian\'s history from {SPLIT} down differs from the published source\'s')
    entry = (RECIPE / 'changelog.entry').read_text().replace('@VERSION@', NEXT).replace('@DATE@', reproducible.rfc2822(stamp))
    parts = [entry, *[t for _, t in deb_st[:di]], *[t for _, t in pub_st[:pi]], *[t for _, t in deb_st[di:]]]
    text = ''
    for part in parts:
        text += part.rstrip('\n') + '\n\n'
    (deb / 'changelog').write_text(text.rstrip('\n') + '\n')
    debian_prepare.prepare(new, NEXT + '+lc1', SPARKY_OS, carried_plan=plan)
    for f in deb_dsc.parent.glob(ORIG + '*'):
        if not (work / f.name).exists():    # dpkg-source -x links them beside the tree it unpacks
            os.symlink(f, work / f.name)
    shutil.rmtree(p29)
    reproducible.pack(work, 'new', stamp)
    for f in work.glob(f'mesa_{NEXT}+lc1*'):
        shutil.copyfile(f, out / f.name)
    for f in deb_dsc.parent.glob(ORIG + '*'):
        shutil.copyfile(f, out / f.name)
    shutil.rmtree(work)
    print(sorted(p.name for p in out.iterdir()))


if __name__ == '__main__':
    main()
