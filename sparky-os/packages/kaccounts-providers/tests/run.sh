#!/bin/bash
# Sparky Stereo OS: the test of kaccounts-providers +stereo3d1 (queue rows 299 and 683).
# Created by Daniel Ramos (Capitain Jack) 2026/11/28
# Copyright 2026 under the GNU GPL3 License
# Reads the Google entry installed by a package and says whether it asks for Google Drive with every permission of Debian's
# entry, its endpoints and its client unchanged. Run on Debian's package it must fail (no Drive); on ours it must pass. With
# two packages it also compares them file by file: the same paths (and Lean Code's record), and every other file that
# differs is either a rebuilt library with the same libraries needed and the same exported symbols, or a Lean Code
# projection whose authored copy in the HR companion is Debian's file byte for byte.
# Usage: run.sh DEBIAN_DEB [OURS_DEB OURS_LC_HR_DEB]   (exit 0: every check of the last package given passes)
set -euo pipefail
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
dpkg-deb -x "$1" "$WORK/debian"
if [ $# -gt 1 ]; then dpkg-deb -x "$2" "$WORK/ours"; dpkg-deb -x "${3:?the HR companion of OURS_DEB}" "$WORK/hr"; fi
python3 -I - "$WORK" "$#" <<'PY'
import hashlib, lzma, os, subprocess, sys, xml.etree.ElementTree as ET
work, count = sys.argv[1], int(sys.argv[2])
DRIVE = 'https://www.googleapis.com/auth/drive'
ENTRY = 'usr/share/accounts/providers/kde/google.provider'
def entry(root):
    tree = ET.parse(os.path.join(root, ENTRY))
    web = tree.find('.//group[@name="web_server"]')
    settings = {s.get('name'): (s.text or '').strip() for s in web.findall('setting')}
    scopes = [x.strip().strip("'") for x in settings.pop('Scope').strip('[]').split(',') if x.strip()]
    # the client stays as the source has it; only a digest is printed
    client = hashlib.sha256((settings.get('ClientId', '') + settings.get('ClientSecret', '')).encode()).hexdigest()[:12]
    return scopes, settings, client
base_scopes, base_settings, base_client = entry(os.path.join(work, 'debian'))
print('debian:', len(base_scopes), 'scopes, drive' if DRIVE in base_scopes else 'scopes, no drive', 'client', base_client)
target = os.path.join(work, 'ours' if count > 1 else 'debian')
scopes, settings, client = entry(target)
checks = [
    ('asks for ' + DRIVE, DRIVE in scopes),
    ("keeps every scope of Debian's entry", all(s in scopes for s in base_scopes)),
    ('adds no scope but Drive', sorted(set(scopes) - set(base_scopes)) in ([DRIVE], [])),
    ('keeps the endpoints, redirect and options', settings == base_settings),
    ('keeps the client', client == base_client),
]
if count > 1:
    def files(root):
        out = {}
        for base, _, names in os.walk(root):
            for n in names:
                p = os.path.join(base, n)
                rel = os.path.relpath(p, root)
                out[rel] = 'link:' + os.readlink(p) if os.path.islink(p) else hashlib.sha256(open(p, 'rb').read()).hexdigest()
        return out
    a, b = files(os.path.join(work, 'debian')), files(target)
    own = lambda p: p == ENTRY or p.startswith('usr/share/doc/kaccounts-providers/') or p.startswith('usr/share/dpkg-stereo/')
    authored = set()
    for base, _, names in os.walk(os.path.join(work, 'hr')):
        for n in names:
            if n.endswith('.xz'):
                authored.add(hashlib.sha256(lzma.open(os.path.join(base, n)).read()).hexdigest())
    def elf(root, rel):
        path = os.path.join(root, rel)
        if open(path, 'rb').read(4) != b'\x7fELF':
            return None
        needed = [l.split('[')[1].rstrip(']') for l in subprocess.run(['readelf', '-d', path], capture_output=True, text=True).stdout.splitlines() if '(NEEDED)' in l]
        symbols = sorted(l.split()[-1] for l in subprocess.run(['nm', '-D', '--defined-only', path], capture_output=True, text=True).stdout.splitlines() if l.strip())
        return needed, symbols
    paths = sorted(p for p in a.keys() | b.keys() if not own(p))
    missing = [p for p in paths if p not in a or p not in b]
    rebuilt, projected, other = [], [], []
    for p in paths:
        if p in missing or a[p] == b[p]:
            continue
        ea, eb = elf(os.path.join(work, 'debian'), p), elf(target, p)
        if ea is not None and ea == eb:
            rebuilt.append(p)
        elif a[p] in authored:
            projected.append(p)
        else:
            other.append(p)
    print('files: debian', len(a), 'ours', len(b))
    print('  present in only one package:', missing or 'none')
    print('  rebuilt libraries, same NEEDED and exported symbols:', rebuilt or 'none')
    print("  Lean Code projections whose authored copy is Debian's file:", projected or 'none')
    print('  other differences:', other or 'none')
    checks.append(('the same files, and no other change', not missing and not other))
failed = [name for name, ok in checks if not ok]
for name, ok in checks:
    print('PASS' if ok else 'FAIL', name)
sys.exit(1 if failed else 0)
PY
