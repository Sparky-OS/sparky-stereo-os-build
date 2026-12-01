#!/usr/bin/env python3
"""Row 1016: the index of a flat apt repository for a folder of .deb files that may not be written to (the round's pool,
read only, or the lane's stage): OUT/Packages and OUT/Release, the files named as PREFIX/PATH (PATH relative to the folder, subfolders included), so the
folder is mounted at REPO/PREFIX beside OUT. The Release carries the edition's origin ("Sparky Stereo OS"), so a guest's pin for the
edition (1001) ranks these packages as it ranks the published tree's, and the newest version wins among them.
Debug symbol packages are left out; the Release names the architectures the folder holds (i386 too, for a twin). usage: flat-repo.py DEB_FOLDER OUT PREFIX LABEL"""
import hashlib
import subprocess
import sys
from pathlib import Path


def main() -> int:
    if len(sys.argv) != 5:
        print(__doc__, file=sys.stderr)
        return 2
    debs, out, prefix, label = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3], sys.argv[4]
    out.mkdir(parents=True, exist_ok=True)
    stanzas = []
    archs = set()
    for deb in sorted(debs.rglob('*.deb')):
        if '-dbgsym_' in deb.name:
            continue
        control = subprocess.run(['dpkg-deb', '-f', str(deb)], check=True, capture_output=True, text=True).stdout.rstrip('\n')
        archs.add(subprocess.run(['dpkg-deb', '-f', str(deb), 'Architecture'], check=True, capture_output=True, text=True).stdout.strip())
        digest = hashlib.sha256()
        with deb.open('rb') as f:
            for block in iter(lambda: f.read(1 << 20), b''):
                digest.update(block)
        stanzas.append(f'{control}\nFilename: {prefix}/{deb.relative_to(debs).as_posix()}\nSize: {deb.stat().st_size}\nSHA256: {digest.hexdigest()}\n')
    packages = '\n'.join(stanzas)
    (out / 'Packages').write_text(packages)
    sha = hashlib.sha256(packages.encode()).hexdigest()
    (out / 'Release').write_text(f'Origin: Sparky Stereo OS\nLabel: {label}\nSuite: ./\nArchitectures: {" ".join(sorted(archs | {"all"}))}\n'
                                 f'SHA256:\n {sha} {len(packages.encode())} Packages\n')
    print(f'{len(stanzas)} packages from {debs} -> {out}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
