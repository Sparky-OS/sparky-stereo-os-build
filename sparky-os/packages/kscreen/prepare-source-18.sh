#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# Usage: prepare-source-18.sh STAGED_17_DIR OUT TOOLKIT; SOURCE_DATE_EPOCH is the recipe's date (row 1034).
# kscreen 4:6.7.4-1+stereo3d18 on the staged +17: the page of a phone's or headset's screen says the desktop's size per eye
# in its resolution list (as the transmission resolution does) and its split-eye refresh entry asks nothing to be turned on
# by hand; an ordinary screen keeps its labels; the two new strings in the ten languages.
set -euo pipefail
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
here=$(cd "$(dirname "$0")" && pwd)
input=$(realpath -e "$1")
out=$(realpath -m "$2")
toolkit=$(realpath -e "$3")
: "${SOURCE_DATE_EPOCH:?set the recipe date}"
dsc="$input/kscreen_6.7.4-1+stereo3d17+lc1.dsc"
printf '%s  %s\n' 070e8dbcefa196c4fed7932b09bf208f6d9ad4052e1209921480bb111155eaa9 "$dsc" | sha256sum -c
work=$(mktemp -d "${TMPDIR:-/tmp}/kscreen-18.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base" > /dev/null
overlay="$work/overlay"
mkdir -p "$overlay/patches"
cp "$work/base/debian/patches/series" "$overlay/patches/series"
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
for name in $(cat "$here/overlay-stereo3d18/series"); do
    grep -qx "$name" "$work/base/debian/patches/series" && { echo "+17 already carries $name" >&2; exit 1; }
    cp "$here/overlay-stereo3d18/$name" "$overlay/patches/"
    printf '%s\n' "$name" >> "$overlay/patches/series"
    printf 'debian/patches/%s\n' "$name" >> "$overlay/sparky-provenance-files"
done
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches --next 4:6.7.4-1+stereo3d18 --source-date-epoch "$SOURCE_DATE_EPOCH" \
    --overlay "$overlay" \
    --item 'The page of a phone'"'"'s or headset'"'"'s screen says the desktop'"'"'s size per eye in its resolution list, as the transmission resolution does, and its split-eye refresh entry no longer asks to turn the display'"'"'s 3D on by hand; an ordinary screen keeps its labels; translated in the ten languages (row 1034).' \
    "$dsc" "$out"
for name in kscreen_6.7.4.orig.tar.xz kscreen_6.7.4.orig.tar.xz.asc; do
    [ -e "$out/$name" ] || cp "$input/$name" "$out/"
done
