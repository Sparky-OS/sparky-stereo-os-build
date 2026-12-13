#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/12
# Copyright 2026 under the GNU GPL3 License
# Sparky Stereo OS, queue row 748, continuation 1: the next +lc1 source of digikam (and showfoto), 4:9.1.0-1+stereo3d7,
# from the staged 4:9.1.0-1+stereo3d6+lc1 (milestone 1 of the row, not published yet), after the way of
# ../photo-mpo-dimensions-748/next-source.sh: the given source unpacked, digikam-models-from-the-system.patch put into
# its series before the translation catalogue, and the catalogue's additions for it (the .po patch, made by
# catalogue.py) after the catalogue; then the plain entry, then the Lean Code entry, on top of that source's history
# (repo/lc-successor.py --in-place --reapply-patches --overlay), so the old changelog stays a byte identical suffix.
#   next-source.sh GIVEN.dsc OUT
# Run it where dpkg-source and quilt are (build.sh does, outside the migration image, which has no quilt).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../../repo" && pwd)
DSC=$(readlink -f "$1") OUT=$2
SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:-$(python3 "$REPO/reproducible.py" epoch "$HERE")}
export SOURCE_DATE_EPOCH
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
GIVEN_VERSION=$(sed -n 's/^Version: //p' "$DSC")
[ "${GIVEN_VERSION#*:}" = '9.1.0-1+stereo3d6+lc1' ] || { echo "digikam: the successor is made from +stereo3d6+lc1, not $GIVEN_VERSION" >&2; exit 2; }
NEXT=4:9.1.0-1+stereo3d7
PATCH=digikam-models-from-the-system.patch
PO=digikam-models-from-the-system.po.patch
CATALOGUE=digikam-stereo3d.po.patch
W=$(mktemp -d "${TMPDIR:-/tmp}/photo-first-run-models-748-XXXXXX")
trap 'rm -rf "${W:?}"' EXIT
dpkg-source --skip-patches -x "$DSC" "$W/given" >/dev/null
[ "$(tail -n1 "$W/given/debian/patches/series")" = "$CATALOGUE" ] || { echo "digikam: the published series does not end with $CATALOGUE" >&2; exit 2; }
mkdir -p "$W/overlay/patches"
cp "$HERE/patches/$PATCH" "$HERE/patches/$PO" "$W/overlay/patches/"
{ sed '$d' "$W/given/debian/patches/series"; echo "$PATCH"; echo "$CATALOGUE"; echo "$PO"; } > "$W/overlay/patches/series"
mapfile -t items < <(python3 - "$HERE/changelog/digikam.items" <<'PY'
import sys
# one item per paragraph (blank line between), its lines joined by a space
for para in open(sys.argv[1], encoding='utf-8').read().strip().split('\n\n'):
    print(' '.join(l.strip() for l in para.splitlines()))
PY
)
args=()
for i in "${items[@]}"; do args+=(--item "$i"); done
python3 "$REPO/lc-successor.py" --in-place --reapply-patches --next "$NEXT" "${args[@]}" --overlay "$W/overlay" --work "$W" "$DSC" "$OUT"
