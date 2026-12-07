#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/07
# Copyright 2026 under the GNU GPL3 License
# Sparky Stereo OS, queue row 642: the next +lc1 source of kf6-kimageformats or libkdcraw, built against the edition's libraw27
# (LibRaw's master, ../libraw), so a Nikon High Efficiency raw file opens and gets its thumbnail. No code change: the published
# (kf6-kimageformats) or staged (libkdcraw) +lc1 source unpacked; its one libraw-dev Build-Depends raised to the version that has
# the decoder; the plain entry, then the Lean Code entry, on top of its history (repo/lc-successor.py --in-place --depends), so the
# old changelog stays a byte identical suffix of the new one.
#   next-source.sh PACKAGE PREVIOUS.dsc OUT
# Run it where dpkg-source is (the Lean Code migration container; round.sh does).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../../repo" && pwd)
PKG=$1 DSC=$(readlink -f "$2") OUT=$3
# the date of this source is its recipe's: SOURCE_DATE_EPOCH, else the last commit touching this folder (ORDER 421b)
SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:-$(python3 "$REPO/reproducible.py" epoch "$HERE")}
export SOURCE_DATE_EPOCH
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
PREVIOUS_VERSION=$(sed -n 's/^Version: //p' "$DSC")
case $PKG in
kf6-kimageformats)
	[ "$PREVIOUS_VERSION" = '6.32.0-1+stereo3d1+lc1' ] || { echo "$PKG: the successor is made from +stereo3d1+lc1, not $PREVIOUS_VERSION" >&2; exit 2; }
	NEXT=6.32.0-1+stereo3d2
	OLD='libraw-dev (>= 0.20.2~),'
	;;
libkdcraw)
	[ "$PREVIOUS_VERSION" = '26.04.0-1+stereo3d1+lc1' ] || { echo "$PKG: the successor is made from +stereo3d1+lc1, not $PREVIOUS_VERSION" >&2; exit 2; }
	NEXT=26.04.0-1+stereo3d2
	OLD='libraw-dev (>= 0.18),'
	;;
*) echo "unknown package $PKG" >&2; exit 2 ;;
esac
NEW='libraw-dev (>= 0.23.0~),'
mapfile -t items < <(python3 - "$HERE/changelog/$PKG.items" <<'PY'
import sys
# one item per paragraph (blank line between), its lines joined by a space
for para in open(sys.argv[1], encoding='utf-8').read().strip().split('\n\n'):
    print(' '.join(l.strip() for l in para.splitlines()))
PY
)
args=()
for i in "${items[@]}"; do args+=(--item "$i"); done
W=$(mktemp -d "${TMPDIR:-/tmp}/raw-photos-642-XXXXXX")
trap 'rm -rf "$W"' EXIT
python3 "$REPO/lc-successor.py" --in-place --next "$NEXT" "${args[@]}" --depends "$OLD" "$NEW" --work "$W" "$DSC" "$OUT"
