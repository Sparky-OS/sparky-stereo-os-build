#!/bin/bash
# Sparky Stereo OS: the source steps of a successor of a Debian source package, inside a container; build-in-container.sh runs
# them before its build, make-source.sh runs them alone.
# Created by Daniel Ramos (Capitain Jack) 2026/12/25, from build-in-container.sh of 2026/11/28
# Copyright 2026 under the GNU GPL3 License
# Reads /src (Debian's source package), /recipe (each when there: patches/series, changelog.txt, prepare.py,
# lean-preserve.json, the source's Lean Code preserve plan, and prepare-lean.py) and /toolkit; leaves the plain source package in /work/s1, and the
# prepared Lean Code tree in /work/lc/source.
# Environment: DSC, DSC_SHA256, NAME, SOURCE_DATE_EPOCH and SOURCE_DATE_RFC2822, as build-in-container.sh says.
set -euo pipefail
: "${SOURCE_DATE_EPOCH:?}" "${SOURCE_DATE_RFC2822:?}" "${DSC:?}" "${DSC_SHA256:?}" "${NAME:?}"
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
cd /work
mkdir s1 && cd s1
echo "$DSC_SHA256  /src/$DSC" | sha256sum -c
python3 - <<'COPY'
import hashlib, os, shutil
from pathlib import Path
dsc = Path('/src') / os.environ['DSC']
shutil.copy2(dsc, dsc.name)
for line in dsc.read_text().split('Checksums-Sha256:\n', 1)[1].splitlines():
    if not line.startswith(' '):
        break
    digest, size, name = line.split()
    assert hashlib.sha256((dsc.parent / name).read_bytes()).hexdigest() == digest, name
    shutil.copy2(dsc.parent / name, name)
COPY
dpkg-source -x "$DSC" t >/dev/null
mkdir -p t/debian/patches
[ ! -f t/debian/patches/series ] || [ -z "$(tail -c1 t/debian/patches/series)" ] || echo >> t/debian/patches/series
added=()
if [ -f /recipe/patches/series ]; then
	while read -r p; do
		[ -n "$p" ] || continue
		cp "/toolkit/$p" t/debian/patches/
		basename "$p" >> t/debian/patches/series
		added+=("$(basename "$p")")
	done < /recipe/patches/series
fi
(cd t && dpkg-source --before-build . && dpkg-source --after-build .)
# a change to Debian's packaging the recipe needs (recipe/prepare.py TREE), said and checked there
if [ -f /recipe/prepare.py ]; then
	python3 /recipe/prepare.py t
fi
# the added patches whose own headers say they are ours are named in the package's copyright file; a carried commit is not
if [ "${#added[@]}" -gt 0 ]; then
	python3 /toolkit/repo/provenance-files.py t "${added[@]}"
	grep -q '^debian/' t/debian/sparky-provenance-files || rm t/debian/sparky-provenance-files
fi
# without changelog.txt (no patch of ours) the version stays Debian's, and only the +lc1 entry is added
if [ -f /recipe/changelog.txt ]; then
python3 - <<'CHANGELOG'
from pathlib import Path
import os, re, subprocess
entry = Path('/recipe/changelog.txt').read_text()
m = re.match(r'(\S+) \((\S+)\) unstable; urgency=medium\n\n', entry)
assert m and m.group(1) == os.environ['NAME'], entry[:80]
p = Path('t/debian/changelog')
old = p.read_text()
current = old.split('(', 1)[1].split(')', 1)[0]
subprocess.run(['dpkg', '--compare-versions', m.group(2), 'gt', current], check=True)
p.write_text(entry.rstrip('\n') + '\n\n -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  '
             + os.environ['SOURCE_DATE_RFC2822'] + '\n\n' + old)
Path('/work/version').write_text(m.group(2) + '\n')
CHANGELOG
else
	(cd t && dpkg-parsechangelog -S Version) > /work/version
fi
VERSION=$(cat /work/version)
# an upstream part of our own (an earlier build of ours sorts above Debian's version): Debian's tarballs under that name
OLD_UPSTREAM=${DSC#"${NAME}_"}; OLD_UPSTREAM=${OLD_UPSTREAM%-*}; UPSTREAM=${VERSION#*:}; UPSTREAM=${UPSTREAM%-*}
if [ "$UPSTREAM" != "$OLD_UPSTREAM" ]; then
	for f in "${NAME}_$OLD_UPSTREAM".orig*; do cp "$f" "${NAME}_$UPSTREAM${f#"${NAME}_$OLD_UPSTREAM"}"; done
fi
python3 /run/reproducible.py normalize-tree "$SOURCE_DATE_EPOCH" t
[ ! -f /recipe/changelog.txt ] || dpkg-source -b t >/dev/null     # else Debian's own source package stays as it is
rm -rf t
ls
mkdir -p /work/lc && cd /work/lc
PLAIN_DSC=${NAME}_${VERSION#*:}.dsc
python3 - "$PLAIN_DSC" <<'COPY'
import shutil, sys
from pathlib import Path
dsc = Path('/work/s1') / sys.argv[1]
shutil.copy2(dsc, dsc.name)
for line in dsc.read_text().split('Checksums-Sha256:\n', 1)[1].splitlines():
    if not line.startswith(' '):
        break
    shutil.copy2(dsc.parent / line.split()[2], line.split()[2])
COPY
dpkg-source -x "$PLAIN_DSC" /work/lc/source >/dev/null
# a source whose debian/rules names its own steps instead of dh's sequence brings its own integration (recipe/prepare-lean.py)
if [ -f /recipe/prepare-lean.py ]; then
	SPARKY_TOOLKIT=/toolkit python3 /recipe/prepare-lean.py /work/lc/source "$VERSION+lc1"
else
	plan=()
	[ ! -f /recipe/lean-preserve.json ] || plan=(--preserve-plan /recipe/lean-preserve.json)
	PYTHONPATH=/toolkit python3 -m lean.debian_prepare /work/lc/source "$VERSION+lc1" --toolkit /toolkit "${plan[@]}"
fi
