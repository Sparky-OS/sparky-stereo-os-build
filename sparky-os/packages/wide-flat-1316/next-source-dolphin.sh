#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/20
# Copyright 2026 under the GNU GPL3 License
# Sparky Stereo OS, rows 1316 and 1318: the next +lc1 source of dolphin, 4:26.08.0-1+stereo3d14 (+stereo3d11 to +stereo3d13 were built
# and never accepted, so their numbers are not used again), from the published
# 4:26.08.0-1+stereo3d10+lc1, after the way of ../correction-save-746/next-source.sh: the given source unpacked; this
# folder's patch appended to its series ("3D Input Format" on every unmarked picture in the shape of a pair, flat or not, found
# when the context menu opens; the eye swap and the save per file; pictures and videos selected together);
# libstereo-layer-dev raised to 1.26.6 in Build-Depends (the layer with FileChoiceMenu::setFiles() taking the content, the pairs and the files of the other kind); the old
# form of DolphinView::stereoChoiceFiles() and the menu's two calls that one replaces declared retired (retired-stereo-imports/dolphin, after the given source's two); the plain entry,
# then the Lean Code entry, on top of that source's history (repo/lc-successor.py --in-place --overlay), so the old
# changelog stays a byte identical suffix.
#   next-source-dolphin.sh GIVEN.dsc OUT
# Run it where dpkg-source is (the Lean Code migration container; round.sh does).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../../repo" && pwd)
DSC=$(readlink -f "$1") OUT=$2
SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:-$(python3 "$REPO/reproducible.py" epoch "$HERE")}
export SOURCE_DATE_EPOCH
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
GIVEN_VERSION=$(sed -n 's/^Version: //p' "$DSC")
# the newest dolphin anywhere on 2026-12-20: +stereo3d10+lc1, published (round r1215a)
[ "${GIVEN_VERSION#*:}" = '26.08.0-1+stereo3d10+lc1' ] || { echo "dolphin: the successor is made from +stereo3d10+lc1, not $GIVEN_VERSION" >&2; exit 2; }
NEXT=4:26.08.0-1+stereo3d14
W=$(mktemp -d "${TMPDIR:-/tmp}/wide-flat-1316-XXXXXX")
trap 'rm -rf "${W:?}"' EXIT
dpkg-source --skip-patches -x "$DSC" "$W/given" >/dev/null
# without it an older libstereo-layer-dev is "not found", CMake prints no error and Dolphin is built without stereo (ORDER 512)
grep -q -- '-DCMAKE_REQUIRE_FIND_PACKAGE_StereoLayer=ON' "$W/given/debian/rules" || { echo "dolphin: debian/rules does not require the stereo layer" >&2; exit 2; }
mkdir -p "$W/overlay/patches"
cp "$W/given/debian/patches/series" "$W/overlay/patches/series"
[ "$(tail -c1 "$W/overlay/patches/series" | od -An -tx1 | tr -d ' ')" = 0a ] || echo >> "$W/overlay/patches/series"
cp "$HERE/patches/dolphin-input-format-on-pair-shaped-pictures-1316.patch" "$W/overlay/patches/"
echo dolphin-input-format-on-pair-shaped-pictures-1316.patch >> "$W/overlay/patches/series"
# The stereo functions this version stops calling on purpose, each with its reason, after the given source's own (the overlay
# replaces the file): the link gate blocks a lost stereo import unless the source declares it (lean/archive.md)
if [ -f "$W/given/debian/sparky-lean-retired-stereo-imports" ]; then
	cp "$W/given/debian/sparky-lean-retired-stereo-imports" "$W/overlay/sparky-lean-retired-stereo-imports"
	[ "$(tail -c1 "$W/overlay/sparky-lean-retired-stereo-imports" | od -An -tx1 | tr -d ' ')" = 0a ] || echo >> "$W/overlay/sparky-lean-retired-stereo-imports"
fi
cat "$HERE/retired-stereo-imports/dolphin" >> "$W/overlay/sparky-lean-retired-stereo-imports"
mapfile -t items < <(python3 - "$HERE/changelog/dolphin.items" <<'PY'
import sys
# one item per paragraph (blank line between), its lines joined by a space
for para in open(sys.argv[1], encoding='utf-8').read().strip().split('\n\n'):
    print(' '.join(l.strip() for l in para.splitlines()))
PY
)
args=()
for i in "${items[@]}"; do args+=(--item "$i"); done
python3 "$REPO/lc-successor.py" --in-place --next "$NEXT" "${args[@]}" \
	--depends 'libstereo-layer-dev (>= 1.18.1),' 'libstereo-layer-dev (>= 1.26.6),' \
	--overlay "$W/overlay" --work "$W" "$DSC" "$OUT"
