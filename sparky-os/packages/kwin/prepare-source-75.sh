#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# kwin 4:6.7.4-2+stereo3d75: the successor of rows 642 and 1105's staged +74, for rows 1034, 1036 and 1037 (headset-stream/).
# Daniel, 2026-10-22, "agreed": KWin integrates the area for any shrink. A phone's stream fitted to a smaller transmission
# size took one bilinear sample per pixel (+stereo3d73's canvas fit); its eyes now go through the area filter a declared
# window's eyes are drawn with (r1034-0006), with the test of the shrink and its cost (r1034-0007).
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
toolkit=$(cd -- "$here/../.." && pwd)
input=$(realpath -e "${1:?the staged +74 source directory}")
out=$(realpath -m "${2:?output directory}")
stamp=${SOURCE_DATE_EPOCH:?use the recipe commit timestamp}
dsc="$input/kwin_6.7.4-2+stereo3d74+lc1.dsc"
printf '%s  %s\n' 3aa4dbc21d6267cc55bb47601b6277021f1e2beee89d93a440a5c3bb247d23a1 "$dsc" | sha256sum --check
work=$(mktemp -d "${TMPDIR:-/tmp}/kwin-75.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base"
series=(r1034-0006-screencast-a-phone-s-stream-shrunk-by-area-integration.patch
        r1034-0007-autotests-a-phone-s-stream-shrunk-by-area-integration-and-its-cost.patch)
overlay="$work/overlay"
mkdir -p "$overlay/patches"
cp "$work/base/debian/patches/series" "$overlay/patches/series"
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
for name in "${series[@]}"; do
    grep -qx "$name" "$work/base/debian/patches/series" && { echo "+74 already carries $name" >&2; exit 1; }
    cp "$here/headset-stream/$name" "$overlay/patches/"
    printf '%s\n' "$name" >> "$overlay/patches/series"
    printf 'debian/patches/%s\n' "$name" >> "$overlay/sparky-provenance-files"
done
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches \
    --next 4:6.7.4-2+stereo3d75 --source-date-epoch "$stamp" --overlay "$overlay" \
    --item 'A phone'"'"'s or headset'"'"'s stream sent at a smaller transmission size is shrunk by area integration, every pixel of the desktop under a sent pixel counted, as Daniel decided for any shrink on 2026-10-22; it took one bilinear sample per pixel (at a third the middle pixel of each 3x3). The same filter as a declared window'"'"'s eyes; 1:1 and an enlargement are unchanged (rows 1034, 1036 and 1037).' \
    --item 'A network screen'"'"'s half formats and an output replicated into a fitted stream are shrunk the same way; a replicated output'"'"'s eye goes straight into a fitted stream, scaled once (rows 1034, 1036 and 1037).' \
    "$dsc" "$out"
for archive in kwin_6.7.4.orig.tar.xz kwin_6.7.4.orig.tar.xz.asc; do
    if [[ ! -f $out/$archive ]]; then
        cp "$input/$archive" "$out/"
    fi
done
