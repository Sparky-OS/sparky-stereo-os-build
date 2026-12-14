#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/14
# Copyright 2026 under the GNU GPL3 License
# A Debian source that uses ktextaddons, rebuilt by the edition against ktextaddons 2.3.0 (row 1229). Upstream 2.2 and 2.3
# changed class layouts and removed exported symbols under unchanged SONAMEs; Debian rebuilt six KDE PIM sources for it
# ("Rebuild against ktextaddons 2.3.0 as it contains an ABI break", 4:26.08.2-3) and not these. The rebuild is Debian's
# own: its source unchanged, the one changelog entry, Build-Depends on libktextaddons-dev (>= 2.3.0~) as Debian's -3
# uploads have it, so the binaries depend on 2.3.0 through the library's symbols file.
# Run inside the image users/builder.sh made, with no network; users/build-amd64.sh starts it.
# RECIPE names the source's recipe folder (its recipe.conf and source.sha256); SOURCE_DIR holds Debian's source package.
set -euo pipefail
REPRO=/toolkit/repo/reproducible.py
: "${SOURCE_DATE_EPOCH:?a source is dated by its recipe, never by the clock: run this through build-provenance.sh}"
SOURCE_DATE_RFC2822=$(python3 "$REPRO" rfc2822 "$SOURCE_DATE_EPOCH")
export SOURCE_DATE_EPOCH SOURCE_DATE_RFC2822
: "${SPARKY_LC_ARCHIVE_CONFIG:?Set an explicit public signed archive configuration}"
: "${SPARKY_LC_SCRATCH:?Set private archive qualification scratch}"
: "${LEAN_TOOLKIT:?Set the accepted archive-backed Lean Code toolkit}"
: "${RECIPE:?the recipe folder}" "${SOURCE_DIR:?the folder of the Debian source package}"
: "${BUILD_ROOT:?Set BUILD_ROOT to a new disposable directory}" "${OUT:?Set OUT to a new candidate directory}"
. "$RECIPE/recipe.conf"
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
export DEB_BUILD_OPTIONS="nocheck parallel=${JOBS:-4}" DEB_BUILD_PROFILES=nocheck
export LC_ALL=C.UTF-8
upstream=${DEBIAN_VERSION#*:}; upstream=${upstream%-*}
(cd "$SOURCE_DIR" && sha256sum --check --quiet "$RECIPE/source.sha256")
installed=$(dpkg-query -W -f '${Version}' libktextaddons-dev)
dpkg --compare-versions "$installed" ge 2.3.0~ || { echo "libktextaddons-dev $installed is older than 2.3.0" >&2; exit 1; }
[ ! -e "$BUILD_ROOT/authored" ] && [ ! -e "$OUT/authored" ]
mkdir -p "$BUILD_ROOT" "$OUT/authored"
cp "$SOURCE_DIR/${SOURCE}_${upstream}.orig.tar.xz" "$SOURCE_DIR/${SOURCE}_${upstream}.orig.tar.xz.asc" "$BUILD_ROOT/"
dpkg-source -x "$SOURCE_DIR/${SOURCE}_${DEBIAN_VERSION#*:}.dsc" "$BUILD_ROOT/authored"
cd "$BUILD_ROOT/authored"
python3 - <<'PY'
import re
from pathlib import Path
path = Path('debian/control')
text = path.read_text()
old = next(line for line in text.splitlines() if line.startswith('Maintainer: '))
text = text.replace(old, 'Maintainer: Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>\nXSBC-Original-' + old, 1)
home = next(line for line in text.splitlines() if line.startswith('Homepage: '))
text = text.replace(home, 'Homepage: https://sparkylinux.org\nBugs: https://github.com/Sparky-OS/sparky-stereo-os/issues', 1)
# Debian's -3 uploads raised this floor; a source that names it only through another -dev package gets it named
if re.search(r'libktextaddons-dev \(>= [^)]*\)', text):
    text = re.sub(r'libktextaddons-dev \(>= [^)]*\)', 'libktextaddons-dev (>= 2.3.0~)', text, count=1)
else:
    text = re.sub(r'(Build-Depends: [^\n]*\n)', r'\1               libktextaddons-dev (>= 2.3.0~),\n', text, count=1)
path.write_text(text)
PY
grep -n 'libktextaddons-dev' debian/control
dch --date "$SOURCE_DATE_RFC2822" --newversion "$VERSION" --distribution mashtabba \
	'Rebuild against ktextaddons 2.3.0, which changed class layouts and removed symbols under the same SONAMEs, as Debian did for KMail and five other KDE PIM sources in 4:26.08.2-3 (row 1229).'
python3 "$REPRO" normalize-tree "$SOURCE_DATE_EPOCH" .
dpkg-source -b .
cp "$BUILD_ROOT"/*.dsc "$BUILD_ROOT"/*.debian.tar.* "$BUILD_ROOT"/*.orig.tar.* "$OUT/authored/"
dpkg-source -x "$BUILD_ROOT/${SOURCE}_${VERSION#*:}.dsc" "$BUILD_ROOT/lean-source"
PYTHONPATH="$LEAN_TOOLKIT" python3 -m lean.debian_prepare "$BUILD_ROOT/lean-source" "$VERSION+lc1" --toolkit "$LEAN_TOOLKIT"
cd "$BUILD_ROOT/lean-source"
python3 "$REPRO" normalize-tree "$SOURCE_DATE_EPOCH" .
dpkg-buildpackage -us -uc -j"${JOBS:-4}"
# the stage is the source closure, in one folder: the archives, the .dsc and every file it names, the buildinfo and the changes
cp "$BUILD_ROOT"/*+lc1_*.deb "$BUILD_ROOT"/*+lc1.dsc "$BUILD_ROOT"/*+lc1.debian.tar.* "$BUILD_ROOT"/*.orig.tar.* \
	"$BUILD_ROOT"/*+lc1_*.buildinfo "$BUILD_ROOT"/*+lc1_*.changes "$OUT/"
(cd "$OUT" && PYTHONPATH="$LEAN_TOOLKIT" python3 -m lean.release check-debs ./*.deb)
cp .sparky-lc/source.json "$OUT/native-source.json"
(cd "$OUT" && find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
