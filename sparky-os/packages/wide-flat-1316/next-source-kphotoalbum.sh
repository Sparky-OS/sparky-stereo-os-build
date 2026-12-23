#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/22
# Copyright 2026 under the GNU GPL3 License
# Sparky Stereo OS, rows 1316 and 1318: the next +lc1 source of kphotoalbum, 6.2.0-1+stereo3d7, from the published
# 6.2.0-1+stereo3d4+lc1, after the way of ../album-programs-551c/next-source.sh: the given source unpacked; this folder's
# patch appended to its series (the 3D viewer turns only by what the stereo layer did not already turn);
# libstereo-layer-dev raised to 1.26.3 in Build-Depends (the layer with Picture::appliedOrientation(), whose libstereo-layer1
# Breaks a kphotoalbum older than this one); the plain entry, then the Lean Code entry, on top of that source's history
# (repo/lc-successor.py --in-place --overlay), so the old changelog stays a byte identical suffix.
#   next-source-kphotoalbum.sh GIVEN.dsc OUT
# Run it where dpkg-source is (the Lean Code migration container; round.sh does).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../../repo" && pwd)
DSC=$(readlink -f "$1") OUT=$2
SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:-$(python3 "$REPO/reproducible.py" epoch "$HERE")}
export SOURCE_DATE_EPOCH
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
GIVEN_VERSION=$(sed -n 's/^Version: //p' "$DSC")
# the newest kphotoalbum anywhere on 2026-12-22: +stereo3d4+lc1, published (round r1215a)
[ "$GIVEN_VERSION" = '6.2.0-1+stereo3d4+lc1' ] || { echo "kphotoalbum: the successor is made from +stereo3d4+lc1, not $GIVEN_VERSION" >&2; exit 2; }
# +stereo3d5 and +stereo3d6 (continuations 6 and 8) were built, staged and never published: the viewer of the one laid a pair turned by
# its format alone on its side, that of the other did not act on a hand turn of one as it was pressed
NEXT=6.2.0-1+stereo3d7
W=$(mktemp -d "${TMPDIR:-/tmp}/wide-flat-1316-XXXXXX")
trap 'rm -rf "${W:?}"' EXIT
dpkg-source --skip-patches -x "$DSC" "$W/given" >/dev/null
# without it an older libstereo-layer-dev is "not found", CMake prints no error and the program is built without stereo (ORDER 512)
grep -q -- '-DCMAKE_REQUIRE_FIND_PACKAGE_StereoLayer=ON' "$W/given/debian/rules" || { echo "kphotoalbum: debian/rules does not require the stereo layer" >&2; exit 2; }
mkdir -p "$W/overlay/patches"
cp "$W/given/debian/patches/series" "$W/overlay/patches/series"
[ "$(tail -c1 "$W/overlay/patches/series" | od -An -tx1 | tr -d ' ')" = 0a ] || echo >> "$W/overlay/patches/series"
cp "$HERE/patches/kphotoalbum-turn-only-what-is-left-1316.patch" "$W/overlay/patches/"
echo kphotoalbum-turn-only-what-is-left-1316.patch >> "$W/overlay/patches/series"
mapfile -t items < <(python3 - "$HERE/changelog/kphotoalbum.items" <<'PY'
import sys
# one item per paragraph (blank line between), its lines joined by a space
for para in open(sys.argv[1], encoding='utf-8').read().strip().split('\n\n'):
    print(' '.join(l.strip() for l in para.splitlines()))
PY
)
args=()
for i in "${items[@]}"; do args+=(--item "$i"); done
python3 "$REPO/lc-successor.py" --in-place --next "$NEXT" "${args[@]}" \
	--depends 'libstereo-layer-dev (>= 1.19.2),' 'libstereo-layer-dev (>= 1.26.3),' \
	--overlay "$W/overlay" --work "$W" "$DSC" "$OUT"
