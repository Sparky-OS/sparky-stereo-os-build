#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# prepare-source-6.7.4-3+stereo3d4.sh PUBLISHED_DIR OUT: the published 6.7.4-3+stereo3d1 source with the overlay of this version:
# two of its patches with their descriptions and comments reworded (the same number of lines), and seven patches after its last one.
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
input=$(realpath -e "${1:?published +stereo3d1 source directory}")
out=$(realpath -m "${2:?output directory}")
stamp=${SOURCE_DATE_EPOCH:?use the recipe commit timestamp}
dsc=$input/kwin_6.7.4-3+stereo3d1+lc1.dsc
printf '%s  %s\n' ffec3211ed79804b5a67e7bf6df82bcb299a78d919049273434a0c22cbad97f9 "$dsc" | sha256sum --check
work=$(mktemp -d "${TMPDIR:-/tmp}/kwin-source.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base"
overlay=$work/overlay
mkdir -p "$overlay/patches"
cp "$work/base/debian/patches/series" "$overlay/patches/"
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
for patch in "$here"/overlay-6.7.4-3+stereo3d4/patches/*.patch; do
    name=$(basename "$patch")
    cp "$patch" "$overlay/patches/"
    if ! grep -qxF "$name" "$overlay/patches/series"; then
        printf '%s\n' "$name" >> "$overlay/patches/series"
        printf 'debian/patches/%s\n' "$name" >> "$overlay/sparky-provenance-files"
    fi
done
python3 "$here/../../repo/lc-successor.py" --in-place --reapply-patches \
    --next 4:6.7.4-3+stereo3d4 --source-date-epoch "$stamp" --overlay "$overlay" \
    --item 'kde_stereo_depth_v1 tells a program the kind of display its surface is on with the depth limits (version 8): a framed screen, a screen shown in colours or a worn one.' \
    --item 'The kind of display is what the output is, not the 3D format it is driven in: 3D glasses and split-eye panels are headsets in every mode, a television, monitor or projector is a framed screen in every 3D format, also the ones KWin packs itself, and a screen shown in colours stays one of its own. The depth limits, the X11 property and the wallpaper cut follow it, and a change of the glasses switch in Display Settings reaches running programs.' \
    --item 'A depth group names the output it is about (version 9, selected_output), so a program whose window lies across two screens never takes the size of one with the limits of the other.' \
    --item 'Programs that bound kde_stereo_depth_v1 at an older version get the same events as before. The depth limits every program is told change where the kind of its display changed: a framed screen in a 3D format chosen by hand, glasses in an HDMI 3D mode or in 2D. The README.md of the recipe (sparky-os/packages/kwin in the build tree of the edition) has the values before and after.' \
    --item '4:6.7.4-3+stereo3d2 and +stereo3d3 held the same code and were never published; since then comments and descriptions of two patches are reworded and seven patches have names that say what they do.' \
    "$dsc" "$out"
for archive in kwin_6.7.4.orig.tar.xz kwin_6.7.4.orig.tar.xz.asc; do
    if [[ ! -f $out/$archive ]]; then cp "$input/$archive" "$out/"; fi
    cmp "$input/$archive" "$out/$archive"
done
