#!/usr/bin/env python3
"""Row 1016: a successor compared file by file with the packages it replaces (memory do-not-remove-functionality:
every line that left is explained). For each binary package in OLD and NEW (by its Package field, debug symbols left
out): the paths that left, the paths that came, and the control fields that differ among Depends, Pre-Depends,
Recommends, Breaks, Conflicts, Replaces and Provides. usage: compare-debs.py OLD_FOLDER NEW_FOLDER"""
import subprocess
import sys
from pathlib import Path

FIELDS = ('Depends', 'Pre-Depends', 'Recommends', 'Breaks', 'Conflicts', 'Replaces', 'Provides')


def debs(folder: Path) -> dict:
    out = {}
    for deb in sorted(folder.glob('*.deb')):
        if '-dbgsym_' in deb.name:
            continue
        name = subprocess.run(['dpkg-deb', '-f', str(deb), 'Package'], check=True, capture_output=True, text=True).stdout.strip()
        out[name] = deb
    return out


def paths(deb: Path) -> set:
    listing = subprocess.run(['dpkg-deb', '-c', str(deb)], check=True, capture_output=True, text=True).stdout
    found = set()
    for line in listing.splitlines():
        parts = line.split(None, 5)
        if len(parts) == 6:
            found.add(parts[5].split(' -> ')[0])
    return found


def fields(deb: Path) -> dict:
    text = subprocess.run(['dpkg-deb', '-f', str(deb), *FIELDS], check=True, capture_output=True, text=True).stdout
    return dict(line.split(': ', 1) for line in text.splitlines() if ': ' in line)


def main() -> int:
    if len(sys.argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    old, new = debs(Path(sys.argv[1])), debs(Path(sys.argv[2]))
    for name in sorted(set(old) | set(new)):
        if name not in new:
            print(f'{name}: only in the old set ({old[name].name})')
            continue
        if name not in old:
            print(f'{name}: only in the new set ({new[name].name})')
            continue
        a, b = paths(old[name]), paths(new[name])
        print(f'{name}: {old[name].name} -> {new[name].name}: {len(a)} -> {len(b)} paths')
        for p in sorted(a - b):
            print(f'  left: {p}')
        for p in sorted(b - a):
            print(f'  came: {p}')
        fa, fb = fields(old[name]), fields(new[name])
        for k in FIELDS:
            if fa.get(k) != fb.get(k):
                print(f'  {k}: {fa.get(k)!r} -> {fb.get(k)!r}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
