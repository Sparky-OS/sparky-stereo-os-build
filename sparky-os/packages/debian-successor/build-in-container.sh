#!/bin/bash
# Sparky Stereo OS: a Debian source package with the edition's patches appended to its series, built with Lean Code.
# Created by Daniel Ramos (Capitain Jack) 2026/11/28
# Copyright 2026 under the GNU GPL3 License
# Runs inside a debian:testing build container; build.sh starts it. /work is the job folder, /src Debian's source package
# (the .dsc and every file it names), /prev the predecessor builds for the link gate (Debian's own .deb files of the same
# version for a first edition build), /recipe the package's recipe folder (patches/series lists the patches, in order, by
# path under the toolkit; changelog.txt is the entry; prepare.py, when there, changes Debian's packaging in the tree it is
# given, for what the toolkit cannot integrate by itself), /toolkit the build tree's sparky-os folder.
# Environment: DSC (the .dsc's name), DSC_SHA256, NAME, SOURCE_DATE_EPOCH and SOURCE_DATE_RFC2822 (build-provenance.sh).
trap 'chown -R 1000:1000 /work' EXIT
set -euo pipefail
: "${SOURCE_DATE_EPOCH:?run through build-provenance.sh (sparky_provenance_init) or export SOURCE_DATE_EPOCH}" "${SOURCE_DATE_RFC2822:?}"
: "${DSC:?}" "${DSC_SHA256:?}" "${NAME:?}"
export DEBIAN_FRONTEND=noninteractive DEB_BUILD_OPTIONS='parallel=4 nocheck'
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
printf 'deb [signed-by=/archive/sparky-stereo-repo.gpg] file:/repo mashtabba main\n' > /etc/apt/sources.list.d/edition.list
printf 'deb [signed-by=/archive/deb-multimedia-keyring.gpg] https://www.deb-multimedia.org forky main non-free\n' > /etc/apt/sources.list.d/multimedia.list
printf 'Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n' > /etc/apt/preferences.d/edition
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
while read -r p; do
	[ -n "$p" ] || continue
	cp "/toolkit/$p" t/debian/patches/
	basename "$p" >> t/debian/patches/series
done < /recipe/patches/series
(cd t && dpkg-source --before-build . && dpkg-source --after-build .)
# a change to Debian's packaging the recipe needs (recipe/prepare.py TREE), said and checked there
if [ -f /recipe/prepare.py ]; then
	python3 /recipe/prepare.py t
fi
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
VERSION=$(cat /work/version)
python3 /run/reproducible.py normalize-tree "$SOURCE_DATE_EPOCH" t
dpkg-source -b t >/dev/null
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
PYTHONPATH=/toolkit python3 -m lean.debian_prepare /work/lc/source "$VERSION+lc1" --toolkit /toolkit
apt-get -y update > /work/apt-update.log 2>&1
apt-get -y --no-install-recommends build-dep /work/lc/source > /work/build-dep.log 2>&1 || { tail -40 /work/build-dep.log; exit 1; }
apt-get -y --no-install-recommends install bubblewrap >> /work/build-dep.log 2>&1
dpkg-query -W -f='${Package}\t${Version}\n' > /work/build-environment.tsv
mkdir -p "$SPARKY_LC_SCRATCH"
python3 /run/reproducible.py normalize-tree "$SOURCE_DATE_EPOCH" /work/lc/source
id -u builder >/dev/null 2>&1 || useradd --create-home --uid 1000 builder
chown -R builder:builder /work
cd /work/lc/source
bash /run/as-build-user.sh builder env SPARKY_LC_PREVIOUS_DIR=/prev SPARKY_LC_ARCHIVE_CONFIG="$SPARKY_LC_ARCHIVE_CONFIG" \
	SPARKY_LC_SCRATCH="$SPARKY_LC_SCRATCH" dpkg-buildpackage -us -uc -j4 > /work/build.log 2>&1 || { tail -60 /work/build.log; exit 1; }
cd /work/lc
PYTHONPATH=/toolkit python3 -m lean.release check-debs /work/lc/*+lc1_*.deb
for deb in /work/lc/*+lc1_*.deb; do
	printf '%s\t%s\n' "$(basename "$deb")" "$(dpkg-deb -f "$deb" Depends)"
done > /work/depends.tsv
rm -rf /work/lc/source
