#!/usr/bin/python3 -I
"""Make a lane's stage as a source closure from a recipe's amd64 OUT and its i386 twin's WORK (row 671).

usage: stage-closure.py AMD64_OUT I386_WORK STAGE KEEP_TEXT

STAGE (new or empty) receives: the +lc1 source (.dsc and every file it names, from AMD64_OUT/source), the authored
source the recipe kept (AMD64_OUT/authored, in authored/), every .deb, .buildinfo, .changes and .sparky-build.json of
both architectures, native-source.json, the build logs (build-amd64.log, build-i386.log), .keep with KEEP_TEXT and
SHA256SUMS over every other file. Files are copied, never linked. It stops when a file the .dsc names is missing or
its SHA-256 differs, when the two architectures name different versions, or when a .changes names a file not staged.
"""
import hashlib
import re
import shutil
import sys
from pathlib import Path


def sha256(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for block in iter(lambda: f.read(1 << 20), b''):
            h.update(block)
    return h.hexdigest()


def named(control_file):
    """(sha256, name) pairs of a .dsc's or .changes' Checksums-Sha256 field"""
    out, inside = [], False
    for line in Path(control_file).read_text().splitlines():
        if line.startswith('Checksums-Sha256:'):
            inside = True
            continue
        if inside:
            if not line.startswith(' '):
                break
            digest, _, name = line.split()
            out.append((digest, name))
    return out


def main():
    if len(sys.argv) != 5:
        print(__doc__)
        return 2
    amd64, i386, stage, keep = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3]), sys.argv[4]
    stage.mkdir(parents=True, exist_ok=True)
    if any(stage.iterdir()):
        print(f'{stage} is not empty', file=sys.stderr)
        return 1
    dscs = list((amd64 / 'source').glob('*+lc1.dsc'))
    if len(dscs) != 1:
        print(f'{amd64}/source holds {len(dscs)} +lc1 .dsc files', file=sys.stderr)
        return 1
    dsc = dscs[0]
    shutil.copy2(dsc, stage)
    for digest, name in named(dsc):
        src = dsc.parent / name
        if not src.is_file() or sha256(src) != digest:
            print(f'{name}: missing or not the file {dsc.name} names', file=sys.stderr)
            return 1
        shutil.copy2(src, stage)
    if (amd64 / 'authored').is_dir():
        shutil.copytree(amd64 / 'authored', stage / 'authored')
    versions = set()
    for folder in (amd64, i386):
        for path in sorted(folder.iterdir()):
            if path.is_file() and re.search(r'\.(deb|buildinfo|changes|sparky-build\.json)$', path.name):
                shutil.copy2(path, stage)
                if path.suffix == '.deb':
                    versions.add(path.name.split('_')[1])
    if len(versions) != 1:
        print(f'the packages name {len(versions)} versions: {sorted(versions)}', file=sys.stderr)
        return 1
    if (amd64 / 'native-source.json').is_file():
        shutil.copy2(amd64 / 'native-source.json', stage)
    for folder, name in ((amd64, 'build-amd64.log'), (i386, 'build-i386.log')):
        log = folder / 'build.log'
        if log.is_file():
            shutil.copy2(log, stage / name)
    for changes in stage.glob('*.changes'):
        for digest, name in named(changes):
            target = stage / name
            if not target.is_file() or sha256(target) != digest:
                print(f'{changes.name} names {name}, which is missing or differs in the stage', file=sys.stderr)
                return 1
    (stage / '.keep').write_text(keep.rstrip('\n') + '\n')
    lines = []
    for path in sorted(p for p in stage.rglob('*') if p.is_file() and p.name not in ('SHA256SUMS', '.keep')):
        lines.append(f'{sha256(path)}  {path.relative_to(stage).as_posix()}')
    (stage / 'SHA256SUMS').write_text('\n'.join(lines) + '\n')
    print(f'{stage}: {len(lines)} files, version {versions.pop()}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
