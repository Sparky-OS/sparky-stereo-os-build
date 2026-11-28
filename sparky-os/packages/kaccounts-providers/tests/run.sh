#!/bin/bash
# Sparky Stereo OS: the test of kaccounts-providers +stereo3d1 (queue rows 299 and 683).
# Created by Daniel Ramos (Capitain Jack) 2026/11/28
# Copyright 2026 under the GNU GPL3 License
# Reads the Google entry installed by a package and says whether it asks for Google Drive with every permission of Debian's
# entry, its endpoints and its client unchanged. Run on Debian's package it must fail (no Drive); on ours it must pass. With
# two packages it also compares them file by file: only the Google entry and the package's own records may differ.
# Usage: run.sh DEBIAN_DEB [OURS_DEB]   (exit 0: every check of the last package given passes)
set -euo pipefail
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
dpkg-deb -x "$1" "$WORK/debian"
if [ $# -gt 1 ]; then dpkg-deb -x "$2" "$WORK/ours"; fi
python3 -I - "$WORK" "$#" <<'PY'
import hashlib, os, sys, xml.etree.ElementTree as ET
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
    differ = sorted(p for p in a.keys() | b.keys() if a.get(p) != b.get(p) and not own(p))
    print('files: debian', len(a), 'ours', len(b), 'differing outside the entry and the records:', differ or 'none')
    checks.append(('changes no other file', not differ))
failed = [name for name, ok in checks if not ok]
for name, ok in checks:
    print('PASS' if ok else 'FAIL', name)
sys.exit(1 if failed else 0)
PY
