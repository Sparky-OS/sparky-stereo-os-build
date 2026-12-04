#!/usr/bin/env python3
# Sparky Stereo OS: the amd64 and i386 packages of one source side by side (network-manager, row 1016; pipewire, row 935).
# Created by Daniel Ramos (Capitain Jack) 2026/12/01
# Copyright 2026 under the GNU GPL3 License
"""Every Multi-Arch: same package of the i386 build against its amd64 twin, as dpkg installs them side by side.

dpkg accepts a path that two architectures of one Multi-Arch: same package both ship only when it is the same bytes
(a regular file) or names the same target (a symbolic link); a path only one of them ships (/usr/lib/TRIPLET/..., the
Lean Code record /usr/share/dpkg-stereo/lc/PACKAGE/ARCH.json, an -lc-hr companion's /usr/share/dpkg-stereo/hr/PACKAGE/ARCH/)
never collides. Both twins must also carry one version. Exit 1 names the first differing paths; no package checked is a
failure too. usage: check-twins.py AMD64_DIR I386_DIR"""
import subprocess
import sys
import tempfile
from pathlib import Path


def field(deb, name):
    return subprocess.run(['dpkg-deb', '-f', str(deb), name], capture_output=True, text=True, check=True).stdout.strip()


def tree(deb, scratch):
    root = Path(tempfile.mkdtemp(dir=scratch))
    try:
        subprocess.run(['dpkg-deb', '-x', str(deb), str(root)], check=True)
        found = {}
        for entry in root.rglob('*'):
            rel = entry.relative_to(root).as_posix()
            if entry.is_symlink():
                found[rel] = ('link', str(entry.readlink()))
            elif entry.is_file():
                found[rel] = ('file', entry.read_bytes())
        return found
    finally:
        subprocess.run(['rm', '-rf', str(root)], check=True)


def main():
    if len(sys.argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    amd64, i386 = Path(sys.argv[1]), Path(sys.argv[2])
    checked = shared = 0
    with tempfile.TemporaryDirectory(dir=i386) as scratch:
        for deb in sorted(i386.glob('*_i386.deb')):
            if '-dbgsym_' in deb.name or field(deb, 'Multi-Arch') != 'same':
                continue
            twin = amd64 / deb.name.replace('_i386.deb', '_amd64.deb')
            if not twin.exists():
                print(f'{deb.name}: Multi-Arch: same, and no amd64 twin {twin.name} in {amd64}')
                return 1
            if field(deb, 'Version') != field(twin, 'Version'):
                print(f'{deb.name}: version {field(deb, "Version")} against amd64 {field(twin, "Version")}')
                return 1
            a, b = tree(twin, scratch), tree(deb, scratch)
            common = sorted(set(a) & set(b))
            differ = [rel for rel in common if a[rel] != b[rel]]
            if differ:
                print(f'{deb.name}: paths both architectures ship differ: {differ[:5]}')
                return 1
            print(f'{field(deb, "Package")}: {len(common)} paths both architectures ship, the same bytes or link targets; '
                  f'{len(set(b) - set(a))} only in i386, {len(set(a) - set(b))} only in amd64')
            checked += 1
            shared += len(common)
    if not checked:
        print(f'no Multi-Arch: same i386 package in {i386}')
        return 1
    print(f'i386: {checked} Multi-Arch: same packages with an amd64 twin, the {shared} paths they both ship agree')
    return 0


if __name__ == '__main__':
    sys.exit(main())
