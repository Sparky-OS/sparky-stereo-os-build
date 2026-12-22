#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/20
# Copyright 2026 under the GNU GPL3 License
# Sparky Stereo OS, rows 1316 and 1318: the next +lc1 source of kio-extras, 4:26.08.3-1+stereo3d9 (+stereo3d7 and +stereo3d8 were built and
# never accepted, so their numbers are not used again), from +stereo3d6+lc1 (row 1311,
# accepted and staged, not published), after the way of ../wide-flat-1311/next-source-kio-extras.sh: the given source
# unpacked; this folder's two patches appended to its series (a folder's preview takes a file's cached thumbnail only when
# it is current and writes its version; the image and JPEG thumbnailers' versions go up); the plain entry, then the Lean Code
# entry, on top of that source's history (repo/lc-successor.py --in-place --overlay), so the old changelog stays a byte
# identical suffix. Nothing else of debian/ changes: the Depends on libstereo-layer1 rises to the layer the build finds
# (dh_makeshlibs -V in stereo-layer), and round.sh builds this source after stereo-layer 1.26.3.
#   next-source-kio-extras.sh GIVEN.dsc OUT
# Run it where dpkg-source is (the Lean Code migration container; round.sh does).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../../repo" && pwd)
DSC=$(readlink -f "$1") OUT=$2
# the date of this source is its recipe's: SOURCE_DATE_EPOCH, else the last commit touching this folder (ORDER 421b)
SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:-$(python3 "$REPO/reproducible.py" epoch "$HERE")}
export SOURCE_DATE_EPOCH
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
GIVEN_VERSION=$(sed -n 's/^Version: //p' "$DSC")
# the newest kio-extras anywhere on 2026-12-20: +stereo3d6+lc1 (row 1311's stage, on the A10 since 04:59 UTC)
[ "${GIVEN_VERSION#*:}" = '26.08.3-1+stereo3d6+lc1' ] || { echo "kio-extras: the successor is made from +stereo3d6+lc1, not $GIVEN_VERSION" >&2; exit 2; }
NEXT=4:26.08.3-1+stereo3d9
PATCHES=(kio-extras-folder-preview-current-thumbnails-1316.patch kio-extras-thumbnailer-versions-1316.patch)
W=$(mktemp -d "${TMPDIR:-/tmp}/wide-flat-1316-XXXXXX")
trap 'rm -rf "${W:?}"' EXIT
dpkg-source --skip-patches -x "$DSC" "$W/given" >/dev/null
mkdir -p "$W/overlay/patches"
cp "$W/given/debian/patches/series" "$W/overlay/patches/series"
[ "$(tail -c1 "$W/overlay/patches/series" | od -An -tx1 | tr -d ' ')" = 0a ] || echo >> "$W/overlay/patches/series"
for p in "${PATCHES[@]}"; do
	cp "$HERE/patches/$p" "$W/overlay/patches/"
	echo "$p" >> "$W/overlay/patches/series"
done
mapfile -t items < <(python3 - "$HERE/changelog/kio-extras.items" <<'PY'
import sys
# one item per paragraph (blank line between), its lines joined by a space
for para in open(sys.argv[1], encoding='utf-8').read().strip().split('\n\n'):
    print(' '.join(l.strip() for l in para.splitlines()))
PY
)
args=()
for i in "${items[@]}"; do args+=(--item "$i"); done
python3 "$REPO/lc-successor.py" --in-place --next "$NEXT" "${args[@]}" --overlay "$W/overlay" --work "$W" "$DSC" "$OUT"
