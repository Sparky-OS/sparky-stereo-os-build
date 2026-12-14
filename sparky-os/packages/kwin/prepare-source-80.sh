#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# prepare-source-80.sh PUBLISHED_79_DIR OUT
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
input=$(realpath -e "${1:?published +79 source directory}")
out=$(realpath -m "${2:?output directory}")
stamp=${SOURCE_DATE_EPOCH:?use the recipe commit timestamp}
dsc=$input/kwin_6.7.4-2+stereo3d79+lc1.dsc
printf '%s  %s\n' 48525058f604133460e7ce49a3f02273cf5f00c3c8fb48af589d39d40dc495b3 "$dsc" | sha256sum --check
work=$(mktemp -d "${TMPDIR:-/tmp}/kwin-80.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base"
overlay=$work/overlay
mkdir -p "$overlay/patches"
cp "$work/base/debian/patches/series" "$overlay/patches/"
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
for name in r822-0001-test-captions-at-the-screen-plane.patch r822-0002-captions-at-the-screen-plane.patch; do
    cp "$here/overlay-stereo3d80/patches/$name" "$overlay/patches/"
    printf '%s\n' "$name" >> "$overlay/patches/series"
    printf 'debian/patches/%s\n' "$name" >> "$overlay/sparky-provenance-files"
done
python3 "$here/../../repo/lc-successor.py" --in-place --reapply-patches \
    --next 4:6.7.4-2+stereo3d80 --source-date-epoch "$stamp" --overlay "$overlay" \
    --item 'A caption or subtitle shown over the desktop in a layer surface whose namespace is one of [StereoDepth] CaptionScopes (default kaption-overlay, Kaption) stands at the screen plane, the same picture in both eyes, and is no window of the pile: before, it was sunk at the first layer (2 px between the eyes) and put the active window under it in the pile, two layers back, with every window beneath two layers deeper. testStereoDepthCaptions (row 822).' \
    "$dsc" "$out"
for archive in kwin_6.7.4.orig.tar.xz kwin_6.7.4.orig.tar.xz.asc; do
    if [[ ! -f $out/$archive ]]; then cp "$input/$archive" "$out/"; fi
    cmp "$input/$archive" "$out/$archive"
done
