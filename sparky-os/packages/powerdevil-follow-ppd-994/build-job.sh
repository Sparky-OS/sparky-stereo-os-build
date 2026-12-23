#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/11/29
# Copyright 2026 under the GNU GPL3 License
# Queue row 994: PowerDevil and its Power and Battery applet follow power-profiles-daemon when it restarts (three patches,
# fork branch order994 of PowerDevil, on the published powerdevil 4:6.7.4-1+stereo3d4+lc1).
# The shape is screensavers-links-96/build-job.sh's (skill edition-packaging, one patch on a predecessor).
# Inside an isolated build container: /work owned scratch, /repo the published tree, /predecessor the predecessor's files,
# /toolkit sparky-os, /archive the link gate's folder (sources.json and the public keyrings), /siblings the edition's policy
# package (the link gate applies its pins), /previous the predecessor's packages with that policy package.
set -euo pipefail
trap 'chown -R 1000:1000 /work' EXIT
: "${SOURCE_DATE_EPOCH:?}" "${SOURCE_DATE_RFC2822:?}"
export DEBIAN_FRONTEND=noninteractive DEB_BUILD_OPTIONS=parallel=4
export DEBEMAIL=Capitain_Jack@yahoo.com DEBFULLNAME='Daniel Ramos (Capitain Jack)'
HERE=/toolkit/packages/powerdevil-follow-ppd-994
DSC=powerdevil_6.7.4-1+stereo3d4+lc1.dsc
SHA=e39a3e08b73c78241caf224e6043b7823af753617c542d34ce1787a6fa730c72
VERSION=4:6.7.4-1+stereo3d5
LINE='PowerDevil and the Power and Battery applet follow power-profiles-daemon when it restarts: the applet keeps listening to PowerDevil and an answer older than a change no longer replaces it, PowerDevil reads the new instance and offers nothing while the daemon is away, a hold cookie of an earlier instance is refused, and the inhibition and degradation reasons are read again (queue row 994).'
SRC=/predecessor
cd /work
printf '%s  %s\n' "$SHA" "$SRC/$DSC" | sha256sum -c
python3 - "$SRC/$DSC" <<'PY'
import hashlib,shutil,sys
from pathlib import Path
p=Path(sys.argv[1]);shutil.copy2(p,p.name)
for line in p.read_text().split('Checksums-Sha256:\n',1)[1].splitlines():
    if not line.startswith(' '):break
    digest,size,name=line.split();f=p.parent/name
    assert hashlib.sha256(f.read_bytes()).hexdigest()==digest,name
    shutil.copy2(f,name)
PY
dpkg-source -x "$DSC" source
python3 /toolkit/repo/plain-from-lc.py --save-plan /work/published-preserve.json source
for p in "$HERE"/patches/*.patch; do
	cp "$p" source/debian/patches/
	basename "$p" >> source/debian/patches/series
done
(cd source && dpkg-source --before-build .)
VERSION="$VERSION" LINE="$LINE" python3 - <<'PY'
from pathlib import Path
import os, textwrap
p=Path('source/debian/changelog')
name=p.read_text().split(' ',1)[0]
entry='\n'.join(textwrap.wrap(os.environ['LINE'], 76, initial_indent='  * ', subsequent_indent='    '))
s='%s (%s) unstable; urgency=medium\n\n%s\n\n -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  %s\n\n' % (name, os.environ['VERSION'], entry, os.environ['SOURCE_DATE_RFC2822'])
p.write_text(s+p.read_text())
PY
(cd source && python3 - <<'PYCODE'
from pathlib import Path
import subprocess
p=Path('debian/sparky-provenance-files')
old=p.read_text() if p.exists() else ''
subprocess.run(['python3','/toolkit/repo/provenance-files.py','.','994-*'],check=True)
new=p.read_text()
for line in old.splitlines():
    if line and not line.startswith('#') and line not in new.splitlines():
        new+=line+'\n'
p.write_text(new)
PYCODE
)
python3 /run/reproducible.py normalize-tree "$SOURCE_DATE_EPOCH" source
dpkg-source -b source
PYTHONPATH=/toolkit python3 -m lean.debian_prepare /work/source "$VERSION+lc1" --toolkit /toolkit --preserve-plan /work/published-preserve.json
cp /archive/sparky-stereo-repo.asc /usr/share/keyrings/sparky-stereo-repo.asc
cp /archive/deb-multimedia-keyring.pgp /usr/share/keyrings/deb-multimedia-keyring.pgp
printf 'Types: deb\nURIs: file:/repo\nSuites: mashtabba\nComponents: main\nSigned-By: /usr/share/keyrings/sparky-stereo-repo.asc\n' > /etc/apt/sources.list.d/sparky.sources
printf 'Types: deb\nURIs: https://www.deb-multimedia.org\nSuites: forky\nComponents: main non-free\nSigned-By: /usr/share/keyrings/deb-multimedia-keyring.pgp\n' > /etc/apt/sources.list.d/multimedia.sources
printf 'Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n' > /etc/apt/preferences.d/edition
apt-get -y update > /work/apt-update.log 2>&1
apt-get -y --allow-downgrades --no-install-recommends build-dep /work/source > /work/build-dep.log 2>&1
apt-get -y --no-install-recommends install bubblewrap >> /work/build-dep.log 2>&1
id -u builder >/dev/null 2>&1 || useradd --create-home --uid 1000 builder
mkdir -p /work/link-scratch
ls /siblings/*.deb > /work/siblings.txt
chown -R builder:builder /work
python3 /run/reproducible.py normalize-tree "$SOURCE_DATE_EPOCH" /work/source
cd /work/source
bash /run/as-build-user.sh builder env SPARKY_LC_PREVIOUS_DIR=/previous SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json SPARKY_LC_SCRATCH=/work/link-scratch SPARKY_LC_SIBLINGS_FILE=/work/siblings.txt dpkg-buildpackage -us -uc -j4 > /work/build.log 2>&1
PYTHONPATH=/toolkit python3 -m lean.release check-debs /work/*+lc1_*.deb
