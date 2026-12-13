#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# prepare-source-79.sh PUBLISHED_78_DIR OUT
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
input=$(realpath -e "${1:?published +78 source directory}")
out=$(realpath -m "${2:?output directory}")
stamp=${SOURCE_DATE_EPOCH:?use the recipe commit timestamp}
dsc=$input/kwin_6.7.4-2+stereo3d78+lc1.dsc
printf '%s  %s\n' fa473fa2be4c1bdd4e56fc7f17deac45fad84891f5e659646acd527821b9c889 "$dsc" | sha256sum --check
work=$(mktemp -d "${TMPDIR:-/tmp}/kwin-79.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base"
overlay=$work/overlay
mkdir -p "$overlay/patches"
cp "$work/base/debian/patches/series" "$overlay/patches/"
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
for name in r775-0001-test-split-eye-swap.patch r775-0002-offer-split-eye-swap.patch; do
    cp "$here/overlay-stereo3d79/patches/$name" "$overlay/patches/"
    printf '%s\n' "$name" >> "$overlay/patches/series"
    printf 'debian/patches/%s\n' "$name" >> "$overlay/sparky-provenance-files"
done
python3 "$here/../../repo/lc-successor.py" --in-place --reapply-patches \
    --next 4:6.7.4-2+stereo3d79 --source-date-epoch "$stamp" --overlay "$overlay" \
    --item 'Offer Swap left and right eyes in Display Settings for a split-eye virtual panel. The phone stream already honours the output setting. Cover the capability in splitEyePanelModeList (row 775).' \
    "$dsc" "$out"
for archive in kwin_6.7.4.orig.tar.xz kwin_6.7.4.orig.tar.xz.asc; do
    if [[ ! -f $out/$archive ]]; then cp "$input/$archive" "$out/"; fi
    cmp "$input/$archive" "$out/$archive"
done
