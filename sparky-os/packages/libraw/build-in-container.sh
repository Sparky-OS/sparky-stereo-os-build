#!/bin/bash
# Sparky Stereo OS: libraw 0.23.0~git20261207.b94e53d-0+stereo3d1, LibRaw's master at b94e53da2e (Alex Tutubalin and LibRaw's
# contributors) on Debian's 0.22.3-2 packaging, the library as libraw27 beside Debian's libraw25, built with Lean Code.
# Created by Daniel Ramos (Capitain Jack) 2026/12/07
# Copyright 2026 under the GNU GPL3 License
# Runs inside the Lean Code migration container; build.sh starts it. /work is the job folder, /src Debian's source package,
# /upstream the orig tarball make-orig.sh wrote, /prev Debian's 0.22.3-2 build for the link gate, /tools this folder.
# MODE=symbols (refresh-symbols.sh): a plain build that only writes /work/libraw27.symbols, Debian's way
# (pkgkde-symbolshelper batchpatch over the build log), from Debian's file with its two headers renamed.
trap 'chown -R 1000:1000 /work' EXIT
set -euo pipefail
: "${SOURCE_DATE_EPOCH:?a source is dated by its recipe, never by the clock: run this through build-provenance.sh (sparky_provenance_init) or export SOURCE_DATE_EPOCH}" "${SOURCE_DATE_RFC2822:?see SOURCE_DATE_EPOCH}"
MODE=${MODE:-package}
UPSTREAM=0.23.0~git20261207.b94e53d
VERSION=$UPSTREAM-0+stereo3d1
export DEBIAN_FRONTEND=noninteractive DEB_BUILD_OPTIONS='parallel=4 nocheck'
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
printf 'deb [trusted=yes] file:/repo mashtabba main\n' > /etc/apt/sources.list.d/edition.list
printf 'deb [signed-by=/usr/share/keyrings/deb-multimedia-keyring.pgp] https://www.deb-multimedia.org forky main non-free\n' > /etc/apt/sources.list.d/multimedia.list
printf 'Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n' > /etc/apt/preferences.d/edition
cd /work
mkdir s1 && cd s1
# Debian's 0.22.3-2 source package (the .dsc pins its files): its debian/ folder is the packaging
echo '00ba30a0eb462c5cf75400300fd25ded8c0fa26399b349ab179d86d25905a2bc  /src/libraw_0.22.3-2.dsc' | sha256sum -c
cp /src/libraw_0.22.3-2.dsc /src/libraw_0.22.3-2.debian.tar.xz /src/libraw_0.22.3.orig.tar.gz .
dpkg-source -x libraw_0.22.3-2.dsc debian-0.22.3 >/dev/null
# Debian's source has no patch series: the packaging applies to master as it is
[ ! -e debian-0.22.3/debian/patches ] || { echo "Debian's source now has debian/patches: read it before using it on master" >&2; exit 1; }
echo "c205a6931775fb8f5a8d9f0bdd103014b99bc5790c1e68056050454300ee47fc  /upstream/libraw_$UPSTREAM.orig.tar.xz" | sha256sum -c
cp "/upstream/libraw_$UPSTREAM.orig.tar.xz" .
mkdir t
tar -xJf "libraw_$UPSTREAM.orig.tar.xz" -C t --strip-components=1
cp -a debian-0.22.3/debian t/debian
if [ "$MODE" = symbols ]; then
	sed -e 's/^libraw\.so\.25 libraw25 #MINVER#$/libraw.so.27 libraw27 #MINVER#/' -e 's/^libraw_r\.so\.25 libraw25 #MINVER#$/libraw_r.so.27 libraw27 #MINVER#/' \
		debian-0.22.3/debian/libraw25.symbols > /work/seed.symbols
	python3 /tools/new-soname.py t/debian /work/seed.symbols
else
	python3 /tools/new-soname.py t/debian /tools/libraw27.symbols
fi
cd t
python3 - <<'CHANGELOG'
from pathlib import Path
import os
p = Path('debian/changelog')
entry = Path('/tools/changelog-stereo3d1.txt').read_text()
assert entry.startswith('libraw (0.23.0~git20261207.b94e53d-0+stereo3d1) unstable;'), entry[:70]
assert p.read_text().startswith('libraw (0.22.3-2) unstable;')
p.write_text(entry.rstrip('\n') + '\n\n -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  ' + os.environ['SOURCE_DATE_RFC2822'] + '\n\n' + p.read_text())
CHANGELOG
head -24 debian/changelog
grep -q '^#define LIBRAW_SHLIB_CURRENT 27$' libraw/libraw_version.h
cd ..
apt-get -y update >/dev/null 2>&1
if [ "$MODE" = symbols ]; then
	apt-get -y --no-install-recommends build-dep ./t >/work/build-dep.log 2>&1
	useradd --create-home --uid 1000 builder 2>/dev/null || true
	chown -R 1000:1000 /work
	cd t
	bash /run/as-build-user.sh "$(getent passwd 1000 | cut -d: -f1)" env DPKG_GENSYMBOLS_CHECK_LEVEL=0 dpkg-buildpackage -us -uc -B -j4 > /work/symbols-build.log 2>&1
	runuser -u "$(getent passwd 1000 | cut -d: -f1)" -- pkgkde-symbolshelper batchpatch -v "$UPSTREAM" /work/symbols-build.log
	cp debian/libraw27.symbols /work/libraw27.symbols
	exit 0
fi
python3 /run/reproducible.py normalize-tree "$SOURCE_DATE_EPOCH" t
dpkg-source -b t >/dev/null
ls
mkdir -p /work/lc && cd /work/lc
cp "../s1/libraw_$VERSION.dsc" "../s1/libraw_$VERSION.debian.tar.xz" "../s1/libraw_$UPSTREAM.orig.tar.xz" .
dpkg-source -x "libraw_$VERSION.dsc" /work/lc/source >/dev/null
grep -q '^#define LIBRAW_SHLIB_CURRENT 27$' /work/lc/source/libraw/libraw_version.h || { echo "the extracted source is not LibRaw's library version 27" >&2; exit 1; }
PYTHONPATH=/toolkit python3 -m lean.debian_prepare /work/lc/source "$VERSION+lc1" --toolkit /toolkit
apt-get -y --no-install-recommends build-dep /work/lc/source >/work/build-dep.log 2>&1
# the link and start gate of lean.debhelper runs the rebuilt programs in a bubblewrap root
apt-get -y --no-install-recommends install bubblewrap >>/work/build-dep.log 2>&1
dpkg-query -W -f '${Package} ${Version}\n' gcc g++ autoconf automake libtool liblcms2-dev libjpeg62-turbo-dev pkg-kde-tools >/work/build-toolchain.txt
mkdir -p "$SPARKY_LC_SCRATCH"
python3 /run/reproducible.py normalize-tree "$SOURCE_DATE_EPOCH" /work/lc/source
builder=$(getent passwd 1000 | cut -d: -f1 || true)
[ -n "$builder" ] || { useradd --create-home --uid 1000 builder; builder=builder; }
chown -R 1000:1000 /work
cd /work/lc/source
bash /run/as-build-user.sh "$builder" env SPARKY_LC_PREVIOUS_DIR=/prev SPARKY_LC_ARCHIVE_CONFIG="$SPARKY_LC_ARCHIVE_CONFIG" SPARKY_LC_SCRATCH="$SPARKY_LC_SCRATCH" dpkg-buildpackage -us -uc -j4
cd /work/lc
PYTHONPATH=/toolkit python3 -m lean.release check-debs /work/lc/*+lc1_*.deb
