#!/bin/bash
# Sparky Stereo OS: dpkg 1.23.12+stereo3d1, Debian's dpkg 1.23.12 with Lean Code shared-file and conffile checks, built with Lean Code.
# Created by Daniel Ramos (Capitain Jack) 2026/11/03
# Copyright 2026 under the GNU GPL3 License
# Runs as root inside a clean Debian testing build container; build.sh starts it. /work is the job folder (empty), /src
# Debian's dpkg_1.23.12.dsc and dpkg_1.23.12.tar.xz as apt-get source downloads them, /toolkit the build tree's sparky-os
# folder and /tools this folder. dpkg-buildpackage runs dpkg's own test suite (make check: the unit, autotest and Perl
# tests); then the functional test suite (tests/, the one with the Multi-Arch cases) runs against the build tree. Lean
# Code's link and start gate runs afterwards on the built archives, outside the build (LINK_GATE_ON_HOST, as snmptt's
# recipe does).
# Last update 2026/12/24
trap 'chown -R 1000:1000 /work/' EXIT
set -euo pipefail
: "${SOURCE_DATE_EPOCH:?a source is dated by its recipe, never by the clock: run this through build-provenance.sh (sparky_provenance_init) or export SOURCE_DATE_EPOCH}" "${SOURCE_DATE_RFC2822:?see SOURCE_DATE_EPOCH}"
export DEBIAN_FRONTEND=noninteractive DEB_BUILD_OPTIONS='parallel=4'
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com LC_ALL=C.UTF-8
UPSTREAM=1.23.12
VERSION=$UPSTREAM+stereo3d1
# Source preparation calls dch before the prepared source's build dependencies
# exist. Install that bootstrap tool explicitly in a minimal build image.
apt-get -y update >/work/apt-update.log 2>&1
apt-get -y --no-install-recommends install devscripts dpkg-dev python3 >/work/bootstrap.log 2>&1
cd /work
echo "3b864baca694e1a4f0358ebc1e6923153579f4e6fd4e321ee1e6c9b7bfe1a14f  /src/dpkg_$UPSTREAM.dsc" | sha256sum -c
mkdir s1 && cd s1
cp /src/dpkg_$UPSTREAM.dsc /src/dpkg_$UPSTREAM.tar.xz .
dpkg-source -x dpkg_$UPSTREAM.dsc t >/dev/null
cd t
# the patch (git format-patch of the commit on dpkg's 1.23.11 tag; they apply to 1.23.12 with no fuzz): the code and its functional test
for p in /tools/patches/*.patch; do
	patch -p1 -F0 -t -N --no-backup-if-mismatch <"$p"
done
grep -q 'leancode_shared_projection' src/main/archives.c
grep -q 'md5hash_conffile' src/main/configure.c
grep -q 't-conffile-leancode' tests/Makefile
grep -q 'test-coinstall-shared-files-leancode:' tests/t-multiarch/Makefile
# dpkg --version names the build: configure takes the version from .dist-version (build-aux/get-version), and dh's
# autoreconf regenerates configure
printf '%s\n' "$VERSION" >.dist-version
python3 - <<'PY'
from pathlib import Path
import os
path = Path('debian/control')
text = path.read_text()
old = next(line for line in text.splitlines() if line.startswith('Maintainer: ')) + '\n'
assert text.count(old) == 1
text = text.replace(old, 'Maintainer: Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>\nXSBC-Original-' + old)
old = next(line for line in text.splitlines() if line.startswith('Homepage: ')) + '\n'
assert text.count(old) == 1
text = text.replace(old, 'Homepage: https://sparkylinux.org\nBugs: https://github.com/Sparky-OS/sparky-stereo-os/issues\n')
# dpkg's own stanza: the contract dpkg-stereo depends on
stanza = text.index('\nPackage: dpkg\n')
end = text.find('\n\n', stanza + 1)
end = len(text) if end < 0 else end
body = text[stanza:end]
assert '\nProvides:' not in body, 'dpkg already provides something: merge by hand'
desc = body.index('\nDescription:')
text = text[:stanza] + body[:desc] + '\nProvides: dpkg-lean-code (= 2)' + body[desc:] + text[end:]
path.write_text(text)
p = Path('debian/changelog')
entry = Path('/tools/changelog-1.23.12-stereo3d1.txt').read_text()
assert entry.startswith('dpkg (1.23.12+stereo3d1) mashtabba;'), entry[:60]
assert p.read_text().startswith('dpkg (1.23.12) unstable;')
p.write_text(entry.rstrip('\n') + '\n\n -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  '
             + os.environ['SOURCE_DATE_RFC2822'] + '\n\n' + p.read_text())
PY
grep -A12 '^Package: dpkg$' debian/control | grep -E '^(Package|Provides|Essential)'
cd ..
python3 /run/reproducible.py normalize-tree "$SOURCE_DATE_EPOCH" t
dpkg-source -b t >/dev/null
rm -rf t
# the Lean Code source
mkdir -p /work/lc && cd /work/lc
cp ../s1/dpkg_$VERSION.dsc ../s1/dpkg_$VERSION.tar.xz .
dpkg-source -x dpkg_$VERSION.dsc /work/lc/authored >/dev/null
PYTHONPATH=/toolkit python3 -m lean.debian_prepare /work/lc/authored $VERSION+lc1 --toolkit /toolkit
n=$(grep -c 'python3 -m lean.debhelper --provenance' /work/lc/authored/debian/rules)
[ "$n" = 1 ]
# The link gate runs on the assembled cohort after the build. Every Perl
# payload goes through the normal projection and consumer-equivalence check.
cat >/work/lc/authored/debian/sparky-builddeb.py <<'PYWRAP'
import sys
from pathlib import Path
root = Path(sys.argv[1])
sys.path.insert(0, str(root / 'debian/sparky-lean-toolkit'))
from lean import debhelper
debhelper.link_gate = lambda built: print('link gate after the build: lean.release check-link', ' '.join(p.name for p in built))
debhelper.build(root, root / 'debian/sparky-lean-toolkit/provenance.sh')
PYWRAP
sed -i "s|^\tPYTHONPATH=\$(CURDIR)/debian/sparky-lean-toolkit python3 -m lean.debhelper --provenance .*\$|\tpython3 \$(CURDIR)/debian/sparky-builddeb.py \$(CURDIR)|" /work/lc/authored/debian/rules
python3 /run/reproducible.py normalize-tree "$SOURCE_DATE_EPOCH" /work/lc/authored
(cd /work/lc/authored && dpkg-source -b . >/dev/null)
dpkg-source -x dpkg_$VERSION+lc1.dsc /work/lc/source >/dev/null
apt-get -y --no-install-recommends build-dep /work/lc/source >/work/build-dep.log 2>&1
# the functional test suite runs under eatmydata, as dpkg's own autopkgtest does (debian/tests/test-func)
apt-get -y --no-install-recommends install eatmydata >>/work/build-dep.log 2>&1
dpkg-query -W -f '${Package} ${Version}\n' gcc dpkg-dev debhelper po4a libmd-dev python3 >/work/build-toolchain.txt
id builder >/dev/null 2>&1 || useradd --create-home --uid 1000 builder
chown -R builder:builder /work/
cd /work/lc/source
# dpkg's test suite (make check) runs inside dpkg-buildpackage
runuser -u builder -- dpkg-buildpackage -us -uc -j4 >/work/build.log 2>&1
# Capability 2 requires the in-process pristine-original decoder.
grep -q '^#define WITH_LIBLZMA 1$' build-tree/config.h
# The conffile functional cases execute the real read-only renderer verifier at
# its fixed trusted path. Runtime installations receive these from dpkg-stereo.
install -d /usr/lib/dpkg-stereo/lean
install -m 644 /toolkit/lean/*.py /toolkit/lean/JvmLexer.java /toolkit/lean/ZigTokens.zig /usr/lib/dpkg-stereo/lean/
install -m 755 /toolkit/packages/dpkg-stereo/lib/conffile-verify /usr/lib/dpkg-stereo/conffile-verify
# the functional test suite against the build tree's programs, as non-root (dpkg's own default mode); dpkg-build-tree has
# the programs, the source tree the shell library dpkg-maintscript-helper reads from DPKG_DATADIR (src/sh)
set +e
runuser -u builder -- env -C /work/lc/source/tests eatmydata make test DPKG_BUILDTREE=/work/lc/source/build-tree DPKG_DATADIR=/work/lc/source/src >/work/functional.log 2>&1
functional_status=$?
echo "functional test suite: exit $functional_status" >/work/functional.exit
set -e
cat /work/functional.exit
[ "$functional_status" = 0 ]
cd /work/lc
PYTHONPATH=/toolkit python3 -m lean.release check-debs /work/lc/*+lc1_*.deb
