#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/12
# Copyright 2026 under the GNU GPL3 License
# Sparky Stereo OS, row 747: the next +lc1 source of gwenview, 4:26.04.0-1+stereo3d13, from row 746's staged
# 4:26.04.0-1+stereo3d12+lc1, after the way of ../correction-save-746/next-source.sh: the given source unpacked; this
# folder's patch appended to its series; libstereo-layer-dev raised to 1.25.0 in Build-Depends (the layer that gives the size
# one view is shown at, Picture::oneViewSize(), which the patch takes); the plain entry, then the Lean Code entry, on top
# of that source's history (repo/lc-successor.py --in-place --overlay), so the old changelog stays a byte identical suffix.
#   next-source.sh GIVEN.dsc OUT
# Run it where dpkg-source is (the Lean Code migration container; round.sh does).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../../repo" && pwd)
DSC=$(readlink -f "$1") OUT=$2
SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:-$(python3 "$REPO/reproducible.py" epoch "$HERE")}
export SOURCE_DATE_EPOCH
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
GIVEN_VERSION=$(sed -n 's/^Version: //p' "$DSC")
[ "${GIVEN_VERSION#*:}" = '26.04.0-1+stereo3d12+lc1' ] || { echo "gwenview: the successor is made from +stereo3d12+lc1, not $GIVEN_VERSION" >&2; exit 2; }
NEXT=4:26.04.0-1+stereo3d13
W=$(mktemp -d "${TMPDIR:-/tmp}/unmarked-half-747-XXXXXX")
trap 'rm -rf "${W:?}"' EXIT
dpkg-source --skip-patches -x "$DSC" "$W/given" >/dev/null
# without it an older libstereo-layer-dev is "not found", CMake prints no error and Gwenview is built without stereo (ORDER 512)
grep -q -- '-DCMAKE_REQUIRE_FIND_PACKAGE_StereoLayer=ON' "$W/given/debian/rules" || { echo "gwenview: debian/rules does not require the stereo layer" >&2; exit 2; }
mkdir -p "$W/overlay/patches"
cp "$W/given/debian/patches/series" "$W/overlay/patches/series"
[ "$(tail -c1 "$W/overlay/patches/series" | od -An -tx1 | tr -d ' ')" = 0a ] || echo >> "$W/overlay/patches/series"
cp "$HERE/patches/gwenview-stereo-half-size-views.patch" "$W/overlay/patches/"
echo gwenview-stereo-half-size-views.patch >> "$W/overlay/patches/series"
# a stereo call the patch retires by design, declared beside the one the given source declares (skill edition-packaging,
# "A stereo call retired on purpose"): the link gate refuses a lost stereo import its package does not name
cp "$W/given/debian/sparky-lean-retired-stereo-imports" "$W/overlay/sparky-lean-retired-stereo-imports"
cat "$HERE/retired-stereo-imports" >> "$W/overlay/sparky-lean-retired-stereo-imports"
mapfile -t items < <(python3 - "$HERE/changelog/gwenview.items" <<'PY'
import sys
# one item per paragraph (blank line between), its lines joined by a space
for para in open(sys.argv[1], encoding='utf-8').read().strip().split('\n\n'):
    print(' '.join(l.strip() for l in para.splitlines()))
PY
)
args=()
for i in "${items[@]}"; do args+=(--item "$i"); done
python3 "$REPO/lc-successor.py" --in-place --next "$NEXT" "${args[@]}" \
	--depends 'libstereo-layer-dev (>= 1.24.1),' 'libstereo-layer-dev (>= 1.25.0),' \
	--overlay "$W/overlay" --work "$W" "$DSC" "$OUT"
