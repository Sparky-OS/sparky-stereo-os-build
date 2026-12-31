#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/11/02
# Copyright 2026 under the GNU GPL3 License
# Run in a fresh Debian testing build container, with Debian's source and build dependencies.
# SOURCE_DSC and its adjacent archives are the unmodified Debian 2.4.5-1 source.
# Last update 2026/12/24
set -euo pipefail
export TEST_JOBS=4
HERE=$(cd "$(dirname "$0")" && pwd)
REPRO="$HERE/../../repo/reproducible.py"
: "${SOURCE_DATE_EPOCH:?a source is dated by its recipe, never by the clock: export SOURCE_DATE_EPOCH (python3 sparky-os/repo/reproducible.py epoch RECIPE_DIR) or run through build-provenance.sh}"
SOURCE_DATE_RFC2822=$(python3 "$REPRO" rfc2822 "$SOURCE_DATE_EPOCH")
export SOURCE_DATE_EPOCH SOURCE_DATE_RFC2822
TOOLKIT=$(cd "$HERE/../.." && pwd)
: "${SPARKY_LC_ARCHIVE_CONFIG:?Set the signed public archive configuration}"
: "${SPARKY_LC_SCRATCH:?Set archive qualification scratch}"
: "${SOURCE_DSC:?Set SOURCE_DSC to Debian zfs-linux_2.4.5-1.dsc}"
: "${BUILD_ROOT:?Set BUILD_ROOT to a new disposable SSD directory}"
: "${OUT:?Set OUT to a new candidate directory}"
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
export DEB_BUILD_OPTIONS=parallel=4 LC_ALL=C.UTF-8
VERSION=2.4.5-1+stereo3d1
printf '%s  %s\n' 636fdd9fa4162c305f356a5cd5340f60c77e9a69c626d1d4cccbf04e12288b59 "$SOURCE_DSC" | sha256sum -c -
[ ! -e "$BUILD_ROOT/authored" ] && [ ! -e "$OUT/source" ]
mkdir -p "$BUILD_ROOT" "$OUT/source" "$OUT/authored"
python3 "$HERE/../../../tools/copy-recipe.py" "$HERE" "$BUILD_ROOT/recipe"
HERE=$BUILD_ROOT/recipe
cp "$(dirname "$SOURCE_DSC")"/zfs-linux_2.4.5.orig.tar.gz "$(dirname "$SOURCE_DSC")"/zfs-linux_2.4.5.orig.tar.gz.asc "$BUILD_ROOT/"
dpkg-source -x "$SOURCE_DSC" "$BUILD_ROOT/authored"
cd "$BUILD_ROOT/authored"
cp "$HERE"/patches/*.patch debian/patches/
cat "$HERE/patches/series" >> debian/patches/series
dpkg-source --before-build .
# DKMS copies module sources; setuptools also installs generated pyzfs metadata.
cp "$HERE/payload-sources.json" debian/sparky-lean-payload-sources.json
python3 - <<'PY'
from pathlib import Path
p = Path('debian/control')
s = p.read_text()
original = next(line for line in s.splitlines() if line.startswith('Maintainer: '))
s = s.replace(original, 'Maintainer: Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>\nXSBC-Original-' + original, 1)
s = s.replace('Homepage: https://zfsonlinux.org/', 'Homepage: https://sparkylinux.org\nBugs: https://github.com/Sparky-OS/sparky-stereo-os/issues', 1)
p.write_text(s)
PY
dch --date "$SOURCE_DATE_RFC2822" --newversion "$VERSION" --distribution mashtabba \
	'New upstream version 2.4.5, which has the Linux 7.3 changes. Backport the Linux 7.4 compatibility of OpenZFS master by Rob Norris, with his id mapping clean-up that it builds on, and the supported-kernel declaration by Tony Hutter.'
python3 "$REPRO" normalize-tree "$SOURCE_DATE_EPOCH" .
dpkg-source -b .
cp "$BUILD_ROOT"/*.dsc "$BUILD_ROOT"/*.debian.tar.* "$BUILD_ROOT"/*.orig.tar.* "$OUT/authored/"
dpkg-source -x "$BUILD_ROOT/zfs-linux_$VERSION.dsc" "$BUILD_ROOT/lean-source"
PYTHONPATH="$TOOLKIT" python3 -m lean.debian_prepare "$BUILD_ROOT/lean-source" "$VERSION+lc1" --toolkit "$TOOLKIT" --build-dependency clang
cd "$BUILD_ROOT/lean-source"
python3 "$REPRO" normalize-tree "$SOURCE_DATE_EPOCH" .
dpkg-buildpackage -us -uc -j4
PYTHONPATH="$TOOLKIT" python3 -m lean.release check-debs "$BUILD_ROOT"/*+lc1_*.deb
PYTHONPATH="$TOOLKIT" python3 -m lean.release check-identity "$BUILD_ROOT"/*+lc1_*.deb
cp "$BUILD_ROOT"/*+lc1_*.deb "$OUT/"
cp "$BUILD_ROOT"/*+lc1.dsc "$BUILD_ROOT"/*+lc1.debian.tar.* "$BUILD_ROOT"/*.orig.tar.* "$OUT/source/"
cp .sparky-lc/source.json "$OUT/native-source.json"
touch "$OUT/.keep"
(cd "$OUT" && find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
sync
