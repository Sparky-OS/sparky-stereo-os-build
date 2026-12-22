#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# prepare-source-82.sh PUBLISHED_81_DIR OUT
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
input=$(realpath -e "${1:?published +81 source directory}")
out=$(realpath -m "${2:?output directory}")
stamp=${SOURCE_DATE_EPOCH:?use the recipe commit timestamp}
dsc=$input/kwin_6.7.4-2+stereo3d81+lc1.dsc
printf '%s  %s\n' 235b8e1ec837bad9b0697ab8bed860583cddb067c71aa5d71f31311adc1448d0 "$dsc" | sha256sum --check
work=$(mktemp -d "${TMPDIR:-/tmp}/kwin-82.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base"
overlay=$work/overlay
mkdir -p "$overlay/patches"
cp "$work/base/debian/patches/series" "$overlay/patches/"
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
for name in r1299-0001-check-the-headset-transmission-bound.patch r1299-0002-render-the-source-sized-eye-at-the-source-scale.patch; do
    cp "$here/overlay-stereo3d82/patches/$name" "$overlay/patches/"
    printf '%s\n' "$name" >> "$overlay/patches/series"
    printf 'debian/patches/%s\n' "$name" >> "$overlay/sparky-provenance-files"
done
python3 "$here/../../repo/lc-successor.py" --in-place --reapply-patches \
    --next 4:6.7.4-2+stereo3d82 --source-date-epoch "$stamp" --overlay "$overlay" \
    --item 'Keep casting when a headset restores a replica with a different desktop size. Render a restored source-sized eye at the desktop scale so the stream fits it once. Check the requested transmission bound for split eyes and keep the exact mode check for ordinary virtual screens.' \
    "$dsc" "$out"
for archive in kwin_6.7.4.orig.tar.xz kwin_6.7.4.orig.tar.xz.asc; do
    if [[ ! -f $out/$archive ]]; then cp "$input/$archive" "$out/"; fi
    cmp "$input/$archive" "$out/$archive"
done
