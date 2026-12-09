#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/01
# Copyright 2026 under the GNU GPL3 License
# The edition's NetworkManager (row 1016): Debian's network-manager 1.58.1-1 with the secondary channel of an access
# point taken from the band plan (ap-secondary-channel-below.patch), so a hotspot on the upper member of a 40 MHz pair
# (161, 48 ...) is served as wide as asked; the 5.9 GHz channels (channels-5-9-ghz.patch); and (row 671) the profiles
# NetworkManager makes by itself, the automatic wired profile first, negotiate the link (wired-link-negotiation-automatic.patch).
# Run inside a clean distribution build container with the source dependencies installed.
# SOURCE_DSC names the unmodified Debian 1.58.1-1 source and its adjacent archives.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
REPRO="$HERE/../../repo/reproducible.py"
: "${SOURCE_DATE_EPOCH:?a source is dated by its recipe, never by the clock: export SOURCE_DATE_EPOCH (python3 sparky-os/repo/reproducible.py epoch RECIPE_DIR) or run through build-provenance.sh}"
SOURCE_DATE_RFC2822=$(python3 "$REPRO" rfc2822 "$SOURCE_DATE_EPOCH")
export SOURCE_DATE_EPOCH SOURCE_DATE_RFC2822
: "${SPARKY_LC_ARCHIVE_CONFIG:?Set an explicit public signed archive configuration}"
: "${SPARKY_LC_SCRATCH:?Set private archive qualification scratch}"
: "${LEAN_TOOLKIT:?Set the accepted archive-backed Lean Code toolkit}"
[ -f "$LEAN_TOOLKIT/lean/archive.py" ] || { echo 'Archive-backed Lean Code toolkit required' >&2; exit 1; }
: "${SOURCE_DSC:?Set SOURCE_DSC to Debian network-manager_1.58.1-1.dsc}"
: "${BUILD_ROOT:?Set BUILD_ROOT to a new disposable directory}"
: "${OUT:?Set OUT to a new candidate directory}"
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
export DEB_BUILD_OPTIONS='nocheck parallel=4' DEB_BUILD_PROFILES=nocheck
export LC_ALL=C.UTF-8
VERSION=1.58.1-1+stereo3d2
printf '%s  %s\n' 4019446cd3e731da0fe8e45aecde9da2113666072d4d6f80f080dd2cb5135ade "$SOURCE_DSC" | sha256sum -c -
[ ! -e "$BUILD_ROOT/authored" ] && [ ! -e "$OUT/source" ]
mkdir -p "$BUILD_ROOT" "$OUT/source" "$OUT/authored"
cp "$(dirname "$SOURCE_DSC")"/network-manager_1.58.1.orig.tar.* "$BUILD_ROOT/"
dpkg-source -x "$SOURCE_DSC" "$BUILD_ROOT/authored"
cd "$BUILD_ROOT/authored"
cp "$HERE/ap-secondary-channel-below.patch" "$HERE/channels-5-9-ghz.patch" "$HERE/wired-link-negotiation-automatic.patch" debian/patches/
printf '%s\n' ap-secondary-channel-below.patch channels-5-9-ghz.patch wired-link-negotiation-automatic.patch >> debian/patches/series
dpkg-source --before-build .
python3 - <<'PY'
from pathlib import Path
path = Path('debian/control')
text = path.read_text()
old = next(line for line in text.splitlines() if line.startswith('Maintainer: '))
text = text.replace(old, 'Maintainer: Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>\nXSBC-Original-' + old, 1)
home = next(line for line in text.splitlines() if line.startswith('Homepage: '))
text = text.replace(home, 'Homepage: https://sparkylinux.org\nBugs: https://github.com/Sparky-OS/sparky-stereo-os/issues', 1)
path.write_text(text)
PY
dch --date "$SOURCE_DATE_RFC2822" --newversion "$VERSION" --distribution mashtabba \
	'An access point on the upper channel of its 40 MHz pair asks for the secondary channel below, so it is served as wide as asked; the 5.9 GHz channels 169, 173 and 177 are valid channels (row 1016).'
dch --date "$SOURCE_DATE_RFC2822" --append \
	'The automatic wired profile, and a profile made for a card connected with no profile, negotiate the link (auto-negotiate yes, Automatic); the property default and every stored or edited profile are unchanged (row 671).'
python3 "$REPRO" normalize-tree "$SOURCE_DATE_EPOCH" .
dpkg-source -b .
cp "$BUILD_ROOT"/*.dsc "$BUILD_ROOT"/*.debian.tar.* "$BUILD_ROOT"/*.orig.tar.* "$OUT/authored/"
dpkg-source -x "$BUILD_ROOT/network-manager_${VERSION}.dsc" "$BUILD_ROOT/lean-source"
PYTHONPATH="$LEAN_TOOLKIT" python3 -m lean.debian_prepare "$BUILD_ROOT/lean-source" "$VERSION+lc1" --toolkit "$LEAN_TOOLKIT"
cd "$BUILD_ROOT/lean-source"
python3 "$REPRO" normalize-tree "$SOURCE_DATE_EPOCH" .
dpkg-buildpackage -us -uc -j4
PYTHONPATH="$LEAN_TOOLKIT" python3 -m lean.release check-debs "$BUILD_ROOT"/*+lc1_*.deb
cp "$BUILD_ROOT"/*+lc1_*.deb "$BUILD_ROOT"/*+lc1_*.buildinfo "$BUILD_ROOT"/*+lc1_*.changes "$BUILD_ROOT"/*+lc1_*.sparky-build.json "$OUT/"
cp "$BUILD_ROOT"/*+lc1.dsc "$BUILD_ROOT"/*+lc1.debian.tar.* "$BUILD_ROOT"/*.orig.tar.* "$OUT/source/"
cp .sparky-lc/source.json "$OUT/native-source.json"
(cd "$OUT" && find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
