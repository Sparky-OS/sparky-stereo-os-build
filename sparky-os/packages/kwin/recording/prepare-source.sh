#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
toolkit=$(cd -- "$here/../../.." && pwd)
input=$(realpath -e "${1:?published +64 source directory}")
out=$(realpath -m "${2:?output directory}")
stamp=${SOURCE_DATE_EPOCH:?use the recipe commit timestamp}
dsc="$input/kwin_6.7.4-2+stereo3d64+lc1.dsc"
printf '%s  %s\n' 974723f18fab298a1021a26e8b5b8315608efc6d96efdf3ef2b1fda628594574 "$dsc" | sha256sum --check
work=$(mktemp -d "${TMPDIR:-/tmp}/kwin-recording.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base"
overlay="$work/overlay"
mkdir -p "$overlay/patches"
cp "$here/stereo-capture.patch" "$overlay/patches/"
cp "$work/base/debian/patches/series" "$overlay/patches/series"
printf '%s\n' stereo-capture.patch >> "$overlay/patches/series"
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
printf '%s\n' debian/patches/stereo-capture.patch >> "$overlay/sparky-provenance-files"
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches \
    --next 4:6.7.4-2+stereo3d64+recording1 --source-date-epoch "$stamp" --overlay "$overlay" \
    --item 'Provide full side-by-side recording streams and identify the two-eye layout on PipeWire for the recorder (row 773).' \
    "$dsc" "$out"
for archive in kwin_6.7.4.orig.tar.xz kwin_6.7.4.orig.tar.xz.asc; do
    if [[ ! -f $out/$archive ]]; then
        cp "$input/$archive" "$out/"
    fi
done
