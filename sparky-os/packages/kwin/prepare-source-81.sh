#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# prepare-source-81.sh STAGED_80_DIR OUT
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
input=$(realpath -e "${1:?staged +80 source directory (row 822)}")
out=$(realpath -m "${2:?output directory}")
stamp=${SOURCE_DATE_EPOCH:?use the recipe commit timestamp}
dsc=$input/kwin_6.7.4-2+stereo3d80+lc1.dsc
printf '%s  %s\n' bad42c90d1be593a904c5626dec3b9ad27e375bc1965c428a396f2c89c41ac09 "$dsc" | sha256sum --check
work=$(mktemp -d "${TMPDIR:-/tmp}/kwin-81.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base"
overlay=$work/overlay
mkdir -p "$overlay/patches"
cp "$work/base/debian/patches/series" "$overlay/patches/"
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
for name in r824-0001-test-zoom-and-magnifier-in-stereo.patch r824-0002-zoom-and-magnifier-in-stereo.patch \
    r824-0003-test-workspace-capture-stereo-label.patch r824-0004-workspace-capture-stereo-label.patch \
    r824-0005-test-zoom-beside-a-2d-output.patch r824-0006-zoom-other-screens-for-each-eye.patch; do
    cp "$here/overlay-stereo3d81/patches/$name" "$overlay/patches/"
    printf '%s\n' "$name" >> "$overlay/patches/series"
    printf 'debian/patches/%s\n' "$name" >> "$overlay/sparky-provenance-files"
done
python3 "$here/../../repo/lc-successor.py" --in-place --reapply-patches \
    --next 4:6.7.4-2+stereo3d81 --source-date-epoch "$stamp" --overlay "$overlay" \
    --item 'Zoom keeps every level as far apart between the eyes as at 1x (before, a level was multiplied by the zoom: 4 px became 8 at 2x and 16 at 4x), but for the rounding of each eye'\''s shift to a whole pixel of the picture the zoom enlarges (at most half the zoom in each eye); the enlargement is the same in both eyes. The Magnifier'\''s area, its picture and its frame, stands at the popped limit (before, at the screen), or at the part of it [Effect-magnifier] Depth says (0 to 100, default 100), and the windows in it keep their own parallax on its plane, exactly. With a 3D output and a 2D one, what Zoom shows of the other output'\''s area is drawn for each output'\''s own eye: no eye shift on the 2D output (before, the 3D output'\''s windows showed there moved by a level), the levels of the 3D output on it (before, the 2D output'\''s area was flat there and a window on both outputs was split). With no output in 3D, ScreenShot2'\''s CaptureWorkspace of stereo content is a left-first pair and says stereo (before, a picture of two views said it was not). Nothing changes on an output that does not show 3D. testZoomMagnifierStereo, testScreenshotReply (row 824).' \
    "$dsc" "$out"
for archive in kwin_6.7.4.orig.tar.xz kwin_6.7.4.orig.tar.xz.asc; do
    if [[ ! -f $out/$archive ]]; then cp "$input/$archive" "$out/"; fi
    cmp "$input/$archive" "$out/$archive"
done
