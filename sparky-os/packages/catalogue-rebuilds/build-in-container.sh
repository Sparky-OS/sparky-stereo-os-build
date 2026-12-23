#!/bin/bash
# Sparky Stereo OS: rebuilds one published +lc1 source package with the edition's translation patch last in its series.
# Created by Daniel Ramos (Capitain Jack) 2026/11/04
# Copyright 2026 under the GNU GPL3 License
# Runs inside a debian:testing build container; build.sh starts it. /work is the job folder, /src the published +lc1 source
# package (its .dsc and every file it names), /prev the earlier +lc1 builds (the link gate's predecessor universe), /entry the
# changelog entry, /toolkit the build tree's sparky-os folder (its translations folder holds PATCH), /repo the edition's
# published tree (read only) and /archive the link gate's sources.json with the public keyrings it names. DSC names the
# published .dsc, DSC_SHA256 its checksum, PLAIN_OPTIONS the plain-from-lc.py option the source's shape needs.
trap 'chown -R 1000:1000 /work' EXIT
set -euo pipefail
: "${SOURCE_DATE_EPOCH:?a source is dated by its recipe, never by the clock: run this through build-provenance.sh (sparky_provenance_init) or export SOURCE_DATE_EPOCH}" "${SOURCE_DATE_RFC2822:?see SOURCE_DATE_EPOCH}"
export DEBIAN_FRONTEND=noninteractive DEB_BUILD_OPTIONS=parallel=4
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
: "${DSC:?}" "${DSC_SHA256:?}" "${PLAIN_OPTIONS?}" "${PATCH:?}"
printf 'deb [signed-by=/archive/sparky-stereo-repo.gpg] file:/repo mashtabba main\n' > /etc/apt/sources.list.d/edition.list
printf 'deb [signed-by=/archive/deb-multimedia-keyring.gpg] https://www.deb-multimedia.org forky main non-free\n' > /etc/apt/sources.list.d/multimedia.list
printf 'Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n' > /etc/apt/preferences.d/edition
cd /work
mkdir plain && cd plain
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
# shellcheck disable=SC2086
python3 /toolkit/repo/plain-from-lc.py $PLAIN_OPTIONS --save-plan /work/published-preserve.json t
# a quilt source with no patch of its own yet has no series to append to
mkdir -p t/debian/patches && touch t/debian/patches/series
[ -z "$(tail -c1 t/debian/patches/series)" ] || echo >> t/debian/patches/series
# the code half the translations belong to, when it was never built either (CODE_PATCH: paths under the toolkit,
# separated by spaces, appended to the series in that order)
for code_patch in ${CODE_PATCH:-}; do
    cp "/toolkit/$code_patch" t/debian/patches/
    basename "$code_patch" >> t/debian/patches/series
done
# the dependency that code half needs: a package added first to one field of one binary package (CONTROL_PACKAGE,
# CONTROL_FIELD Depends or Recommends, CONTROL_ADD)
if [ -n "${CONTROL_ADD:-}" ]; then
    python3 - "$CONTROL_PACKAGE" "$CONTROL_FIELD" "$CONTROL_ADD" <<'CONTROL'
import re, sys
from pathlib import Path
pkg, field, add = sys.argv[1:]
p = Path('t/debian/control')
text = p.read_text()
stanzas = text.split('\n\n')
for i, st in enumerate(stanzas):
    if re.search(r'^Package: ' + re.escape(pkg) + r'$', st, re.M):
        assert st.count('\n' + field + ': ') == 1, st
        stanzas[i] = st.replace('\n' + field + ': ', '\n' + field + ': ' + add + ',\n ', 1)
        break
else:
    sys.exit('no binary package ' + pkg)
p.write_text('\n\n'.join(stanzas))
CONTROL
fi
# a code half that compiles (a C++ part added to a package that was all QML or scripts): build dependencies added to the
# source (BUILD_DEPENDS_ADD, separated by ","), and one binary package turned architecture dependent (ARCH_PACKAGE with
# ARCH_SET any: its Architecture, and ${shlibs:Depends} first in its Depends)
if [ -n "${BUILD_DEPENDS_ADD:-}${ARCH_SET:-}" ]; then
    python3 - "${BUILD_DEPENDS_ADD:-}" "${ARCH_PACKAGE:-}" "${ARCH_SET:-}" <<'CONTROLARCH'
import re, sys
from pathlib import Path
adds, pkg, arch = sys.argv[1:]
p = Path('t/debian/control')
stanzas = p.read_text().split('\n\n')
if adds:
    src = stanzas[0]
    assert src.startswith('Source: ') and src.count('\nBuild-Depends: ') == 1, src
    line = re.search(r'^Build-Depends: .*(?:\n .*)*', src, re.M).group(0)
    stanzas[0] = src.replace(line, line + ', ' + ', '.join(a.strip() for a in adds.split(',') if a.strip()), 1)
if arch:
    assert arch in ('any', 'amd64'), arch
    for i, st in enumerate(stanzas):
        if re.search(r'^Package: ' + re.escape(pkg) + r'$', st, re.M):
            assert st.count('\nArchitecture: ') == 1 and st.count('\nDepends: ') == 1, st
            st = re.sub(r'^Architecture: .*$', 'Architecture: ' + arch, st, count=1, flags=re.M)
            if '${shlibs:Depends}' not in st:
                st = st.replace('\nDepends: ', '\nDepends: ${shlibs:Depends}, ', 1)
            stanzas[i] = st
            break
    else:
        sys.exit('no binary package ' + pkg)
p.write_text('\n\n'.join(stanzas))
CONTROLARCH
fi
# a file of the code half that only the packaging can place (INSTALL_PACKAGE, INSTALL_ADD: dh_install lines separated by
# ";", appended to debian/INSTALL_PACKAGE.install), such as an entry under /etc, which a patch of the series cannot install
if [ -n "${INSTALL_ADD:-}" ]; then
	: "${INSTALL_PACKAGE:?INSTALL_ADD needs INSTALL_PACKAGE}"
	install_file=t/debian/$INSTALL_PACKAGE.install
	[ ! -s "$install_file" ] || [ -z "$(tail -c1 "$install_file")" ] || echo >> "$install_file"
	printf '%s\n' "$INSTALL_ADD" | tr ';' '\n' >> "$install_file"
fi
# the translations, last in the series
if [ "$PATCH" != - ]; then
	cp "/toolkit/translations/$PATCH" t/debian/patches/
	echo "$PATCH" >> t/debian/patches/series
fi
# every patch of the series applies on the tarball (dpkg-source applies and unapplies the series)
(cd t && dpkg-source --before-build . && dpkg-source --after-build .)
python3 - <<'CHANGELOG'
from pathlib import Path
import os, re, subprocess
entry = Path('/entry').read_text()
m = re.match(r'(\S+) \((\S+)\) unstable; urgency=medium\n\n', entry)
assert m and '+lc' not in m.group(2), entry[:80]
p = Path('t/debian/changelog')
old = p.read_text()
assert old.startswith(m.group(1) + ' ('), old[:60]
current = old.split('(', 1)[1].split(')', 1)[0]
subprocess.run(['dpkg', '--compare-versions', m.group(2), 'gt', current], check=True)
p.write_text(entry.rstrip('\n') + '\n\n -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  '
             + os.environ['SOURCE_DATE_RFC2822'] + '\n\n' + old)
Path('/work/version').write_text(m.group(2) + '\n')
CHANGELOG
VERSION=$(cat /work/version)
head -12 t/debian/changelog
python3 /run/reproducible.py normalize-tree "$SOURCE_DATE_EPOCH" t
dpkg-source -b t >/dev/null
rm -rf t
ls
mkdir -p /work/lc && cd /work/lc
NAME=${DSC%%_*}
PLAIN_DSC=${NAME}_${VERSION#*:}.dsc
python3 - "$PLAIN_DSC" <<'COPY'
import shutil, sys
from pathlib import Path
dsc = Path('/work/plain') / sys.argv[1]
shutil.copy2(dsc, dsc.name)
for line in dsc.read_text().split('Checksums-Sha256:\n', 1)[1].splitlines():
    if not line.startswith(' '):
        break
    shutil.copy2(dsc.parent / line.split()[2], line.split()[2])
COPY
dpkg-source -x "$PLAIN_DSC" /work/lc/source >/dev/null
cd /work/lc/source
PYTHONPATH=/toolkit python3 -m lean.debian_prepare /work/lc/source "$VERSION+lc1" --toolkit /toolkit --preserve-plan /work/published-preserve.json
apt-get -y update > /work/apt-update.log 2>&1
apt-get -y --no-install-recommends build-dep /work/lc/source > /work/build-dep.log 2>&1 || { tail -40 /work/build-dep.log; exit 1; }
dpkg-query -W -f='${Package}\t${Version}\n' > /work/build-environment.tsv
# the link and start gate of lean.debhelper runs the rebuilt programs in a bubblewrap root
apt-get -y --no-install-recommends install bubblewrap >> /work/build-dep.log 2>&1
mkdir -p "$SPARKY_LC_SCRATCH"
python3 /run/reproducible.py normalize-tree "$SOURCE_DATE_EPOCH" /work/lc/source
# edition packages the code half needs that no archive of the gate carries yet (build.sh's SIBLINGS_DIR, at /siblings)
SPARKY_LC_SIBLINGS_FILE=
if compgen -G '/siblings/*.deb' >/dev/null; then
	ls /siblings/*.deb > /work/siblings.txt
	SPARKY_LC_SIBLINGS_FILE=/work/siblings.txt
fi
id -u builder >/dev/null 2>&1 || useradd --create-home --uid 1000 builder
chown -R builder:builder /work
cd /work/lc/source
bash /run/as-build-user.sh builder env SPARKY_LC_PREVIOUS_DIR=/prev SPARKY_LC_ARCHIVE_CONFIG="$SPARKY_LC_ARCHIVE_CONFIG" \
	SPARKY_LC_SCRATCH="$SPARKY_LC_SCRATCH" SPARKY_LC_SIBLINGS_FILE="$SPARKY_LC_SIBLINGS_FILE" dpkg-buildpackage -us -uc -j4 > /work/build.log 2>&1 || { tail -60 /work/build.log; exit 1; }
cd /work/lc
PYTHONPATH=/toolkit python3 -m lean.release check-debs /work/lc/*+lc1_*.deb
for deb in /work/lc/*+lc1_*.deb; do
	printf '%s\t%s\n' "$(basename "$deb")" "$(dpkg-deb -f "$deb" Depends)"
done > /work/depends.tsv
