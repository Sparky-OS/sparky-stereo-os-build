#!/usr/bin/env python3
# Created by Daniel Ramos (Capitain Jack) 2026/12/24
# Copyright 2026 under the GNU GPL3 License
"""Make 26.1.0 +stereo3d1 from the published 24.1.15 +stereo3d4 source and Debian's packaging of 26.1.0-1.

Run in the build container: rebase-source-26.1.0.py PUBLISHED.dsc UPSTREAM.tar.xz DEBIAN.tar.xz OUT
UPSTREAM's signature (.asc) is taken from beside it.
The input archives stay unchanged. OUT must not exist. The source date belongs to this recipe.
"""
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tarfile
import tempfile

HERE = Path(__file__).resolve().parent
TOOLKIT = HERE.parent.parent
sys.path.insert(0, str(TOOLKIT / 'repo'))
import reproducible


def run(*args, cwd=None):
    subprocess.run(args, cwd=cwd, check=True)


def checked(path, digest):
    if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
        sys.exit(f'input SHA-256 mismatch: {path}')


def main():
    if len(sys.argv) != 5:
        sys.exit(__doc__)
    published, upstream, packaging, out = [Path(a).resolve() for a in sys.argv[1:]]
    checked(published, '7904cb419e059db96841aaafa4411ee847f11a87b63eb572b756243b3e8b8623')
    checked(upstream, '3ae08c201dd7fcdb6bb4f34a9dda502431b3b4159fa5f7ddc5dd78af43445850')
    checked(packaging, '4a81fcb69de07606df02351ef866786396373b29ce1dbc0295bc183a677c7a03')
    stamp = reproducible.recipe_epoch([HERE])
    os.environ.update(SOURCE_DATE_EPOCH=str(stamp), DEBFULLNAME='Daniel Ramos (Capitain Jack)',
                      DEBEMAIL='Capitain_Jack@yahoo.com')
    out.mkdir()
    with tempfile.TemporaryDirectory(prefix='xwayland-rebase-', dir=out) as scratch:
        work = Path(scratch)
        old = work / 'published'
        run('dpkg-source', '--skip-patches', '-x', str(published), str(old))
        with tarfile.open(upstream) as archive:
            archive.extractall(work, filter='data')
        tree = work / 'xwayland-26.1.0'
        with tarfile.open(packaging) as archive:
            archive.extractall(tree, filter='data')
        deb = tree / 'debian'
        # Debian's stanzas newer than the published base go on top of the published changelog, which keeps the whole history.
        changelog = (deb / 'changelog').read_text()
        anchor = 'xwayland (2:24.1.15-1)'
        assert changelog.count(anchor) == 1
        (deb / 'changelog').write_text(changelog.split(anchor)[0] + (old / 'debian/changelog').read_text())
        series = (old / 'debian/patches/series').read_text()
        (deb / 'patches/series').write_text(series)
        for name in series.splitlines():
            if name and not name.startswith('#'):
                shutil.copy2(HERE / 'patches' / name, deb / 'patches' / name)
        control = (deb / 'control').read_text()
        anchor = ' wayland-protocols,\n'
        assert control.count(anchor) == 1
        added = ''.join(f' {p} <!nocheck>,\n' for p in (
            'libxcb-composite0-dev', 'libxcb-present-dev', 'libxcb1-dev',
            'weston', 'x11-xkb-utils', 'xkb-data'))
        (deb / 'control').write_text(control.replace(anchor, added + anchor))
        entry = (HERE / 'changelog-26.1.0-stereo3d1.txt').read_text().rstrip('\n')
        trailer = f' -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  {reproducible.rfc2822(stamp)}'
        (deb / 'changelog').write_text(f"{entry}\n\n{trailer}\n\n{(deb / 'changelog').read_text()}")
        # Carry the source-consumer plan if the pinned predecessor has one; never silently drop it.
        plan = old / 'debian/sparky-lean-preserve.json'
        args = ['--preserve-plan', str(plan)] if plan.exists() else []
        run('python3', '-m', 'lean.debian_prepare', str(tree), '2:26.1.0-1+stereo3d1+lc1',
            '--toolkit', str(TOOLKIT), *args, cwd=TOOLKIT)
        run('python3', str(TOOLKIT / 'repo/provenance-files.py'), str(tree), '*.patch')
        shutil.copy2(upstream, work / 'xwayland_26.1.0.orig.tar.xz')
        shutil.copy2(f'{upstream}.asc', work / 'xwayland_26.1.0.orig.tar.xz.asc')
        run('dpkg-source', '--before-build', str(tree))
        reproducible.normalize_tree(tree, stamp)
        run('dpkg-source', '-b', str(tree), cwd=work)
        for path in work.glob('xwayland_26.1.0*'):
            if path.is_file():
                shutil.move(str(path), out / path.name)


if __name__ == '__main__':
    main()
