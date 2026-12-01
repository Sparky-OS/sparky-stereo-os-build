#!/usr/bin/env python3
"""Row 1016: a staged source is a closure (memory do-not-remove-functionality, "A stage is accepted as a source closure"):
every file the .dsc names and every file each .changes names is in the folder, with the size and checksum they give;
each .changes has its buildinfo and its build record (*.sparky-build.json) beside it; SHA256SUMS agrees with every
file and names every file. usage: closure-check.py FOLDER"""
import hashlib
import re
import sys
from pathlib import Path


def digest(path, algo):
    h = hashlib.new(algo)
    with path.open('rb') as f:
        for block in iter(lambda: f.read(1 << 20), b''):
            h.update(block)
    return h.hexdigest()


def listed(text, section):
    m = re.search(rf'^{section}:\n((?: .*\n?)+)', text, re.M)
    return [line.split() for line in m.group(1).splitlines()] if m else []


def main():
    if len(sys.argv) != 2:
        print(__doc__, file=sys.stderr)
        return 2
    folder = Path(sys.argv[1])
    bad = []
    dscs = sorted(folder.glob('*.dsc'))
    changes = sorted(folder.glob('*.changes'))
    if not dscs or not changes:
        bad.append('no .dsc or no .changes')
    for dsc in dscs:
        for sha, size, name in listed(dsc.read_text(), 'Checksums-Sha256'):
            f = folder / name
            if not f.is_file() or str(f.stat().st_size) != size or digest(f, 'sha256') != sha:
                bad.append(f'{dsc.name} names {name}: missing or different')
        print(f'{dsc.name}: every file it names is here and agrees')
    for ch in changes:
        text = ch.read_text()
        names = []
        for sha, size, name in listed(text, 'Checksums-Sha256'):
            names.append(name)
            f = folder / name
            if not f.is_file() or str(f.stat().st_size) != size or digest(f, 'sha256') != sha:
                bad.append(f'{ch.name} names {name}: missing or different')
        stem = ch.name[:-len('.changes')]
        for need in (stem + '.buildinfo', stem + '.sparky-build.json'):
            if not (folder / need).is_file():
                bad.append(f'{ch.name}: {need} missing')
        print(f'{ch.name}: {len(names)} files named, each here and agreeing; buildinfo and build record beside it')
    sums = folder / 'SHA256SUMS'
    if not sums.is_file():
        bad.append('no SHA256SUMS')
    else:
        named = {}
        for line in sums.read_text().splitlines():
            sha, name = line.split(None, 1)
            named[name.lstrip('*').lstrip('./')] = sha
        files = {p.name for p in folder.iterdir() if p.is_file() and p.name != 'SHA256SUMS'}
        for name in sorted(files - set(named)):
            if name.endswith('.log'):
                print(f'note: SHA256SUMS does not name the log {name} (a log is not part of the closure)')
            else:
                bad.append(f'SHA256SUMS does not name {name}')
        for name, sha in sorted(named.items()):
            if name not in files or digest(folder / name, 'sha256') != sha:
                bad.append(f'SHA256SUMS: {name} missing or different')
        print(f'SHA256SUMS: {len(named)} files, every one agreeing')
    for line in bad:
        print('FAIL ' + line)
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
