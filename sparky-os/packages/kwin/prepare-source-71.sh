#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# kwin 4:6.7.4-2+stereo3d71: the one successor of two accepted lines (queue row 1001, the round after r1128a).
# Row 121's +70 (the paper depth: the element limit per display and on the 3D Depth page) and row 192's
# +68+recording1 (full side-by-side recording streams for the recorder, row 773) were built apart, each without the
# other; row 192's Spectacle needs kwin-stereo-recording. This takes the +70 source and adds the recording patch and its
# Provides exactly as recording/prepare-source.sh adds them to +68.
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
toolkit=$(cd -- "$here/../.." && pwd)
input=$(realpath -e "${1:?the accepted +70 source directory}")
out=$(realpath -m "${2:?output directory}")
stamp=${SOURCE_DATE_EPOCH:?use the recipe commit timestamp}
dsc="$input/kwin_6.7.4-2+stereo3d70+lc1.dsc"
printf '%s  %s\n' 603e464c4fd578d872640f7fd299f8cbed81ee7c3ca5927f488639b10ae9be44 "$dsc" | sha256sum --check
work=$(mktemp -d "${TMPDIR:-/tmp}/kwin-71.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base"
grep -qx 'stereo-capture.patch' "$work/base/debian/patches/series" && { echo "+70 already carries stereo-capture.patch" >&2; exit 1; }
overlay="$work/overlay"
mkdir -p "$overlay/patches"
sed '/^Package: kwin-common$/a Provides: kwin-stereo-recording (= 1)' "$work/base/debian/control" > "$overlay/control"
grep -q '^Provides: kwin-stereo-recording (= 1)$' "$overlay/control"
cp "$here/recording/stereo-capture.patch" "$overlay/patches/"
cp "$work/base/debian/patches/series" "$overlay/patches/series"
printf '%s\n' stereo-capture.patch >> "$overlay/patches/series"
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
printf '%s\n' debian/patches/stereo-capture.patch >> "$overlay/sparky-provenance-files"
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches \
    --next 4:6.7.4-2+stereo3d71 --source-date-epoch "$stamp" --overlay "$overlay" \
    --item 'One build of +70 (row 121, the element limit per display) and +68+recording1 (row 192, full side-by-side recording streams for the recorder, row 773), staged apart, each without the other (queue row 1001).' \
    "$dsc" "$out"
for archive in kwin_6.7.4.orig.tar.xz kwin_6.7.4.orig.tar.xz.asc; do
    if [[ ! -f $out/$archive ]]; then
        cp "$input/$archive" "$out/"
    fi
done
