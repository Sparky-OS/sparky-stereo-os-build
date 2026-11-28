#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
toolkit=$(cd -- "$here/../../.." && pwd)
input=$(realpath -e "${1:?published +3 source directory}")
out=$(realpath -m "${2:?output directory}")
stamp=${SOURCE_DATE_EPOCH:?use the recipe commit timestamp}
dsc="$input/kde-spectacle_6.7.4-1+stereo3d3+lc1.dsc"
printf '%s  %s\n' 2b432ab8bfc642120a023b346f250592260c206b6801c7d2d2845635cc5d1428 "$dsc" | sha256sum --strict --check
work=$(mktemp -d "${TMPDIR:-/tmp}/spectacle-recording.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base"
overlay="$work/overlay"
mkdir -p "$overlay/patches"
cp "$here/recording.patch" "$toolkit/translations/kde-spectacle-recording.po.patch" "$overlay/patches/"
cp "$work/base/debian/patches/series" "$overlay/patches/series"
printf '%s\n' recording.patch kde-spectacle-recording.po.patch >> "$overlay/patches/series"
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches \
    --next 4:6.7.4-1+stereo3d4 --source-date-epoch "$stamp" --overlay "$overlay" \
    --depends 'libkpipewire-dev (>= 5.240.0~)' 'libkpipewire-dev (>= 6.7.4-1+stereo3d12)' \
    --depends 'kwin-common (>= 4:6.7.4-2+stereo3d62~)' 'kwin-common (>= 4:6.7.4-2+stereo3d68+recording1+lc1), kwin-stereo-recording (>= 1)' \
    --item 'Offer desktop sound, microphone, automatic stereo and explicit 2D recording (rows 192 and 773).' \
    "$dsc" "$out"
for archive in kde-spectacle_6.7.4.orig.tar.xz kde-spectacle_6.7.4.orig.tar.xz.asc; do
    [[ -f "$out/$archive" ]] || cp "$input/$archive" "$out/"
done
