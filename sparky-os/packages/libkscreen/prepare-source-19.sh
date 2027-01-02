#!/bin/bash
# SPDX-FileCopyrightText: 2027 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# Usage: prepare-source-19.sh DIR_OF_18 OUT TOOLKIT; SOURCE_DATE_EPOCH is the recipe's date.
# libkscreen 4:6.7.4-1+stereo3d19 on +18: a change that was given up is not made later, a compositor that restarts ends the changes it had,
# and on X11 a screen that is not there is refused and a program of before an update keeps its changes.
set -euo pipefail
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
here=$(cd "$(dirname "$0")" && pwd)
input=$(realpath -e "$1")
out=$(realpath -m "$2")
toolkit=$(realpath -e "$3")
: "${SOURCE_DATE_EPOCH:?set the recipe date}"
dsc="$input/libkscreen_6.7.4-1+stereo3d18+lc1.dsc"
printf '%s  %s\n' 5443aaa41d537e00217e07bf086b6b00287e5661938a888531a643f153588360 "$dsc" | sha256sum -c
work=$(mktemp -d "${TMPDIR:-/tmp}/libkscreen-19.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base" > /dev/null
overlay="$work/overlay"
mkdir -p "$overlay/patches"
cp "$work/base/debian/patches/series" "$overlay/patches/series"
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
while read -r name; do
    grep -qxF "$name" "$work/base/debian/patches/series" && { echo "+18 already carries $name" >&2; exit 1; }
    cp "$here/overlay-stereo3d19/$name" "$overlay/patches/"
    printf '%s\n' "$name" >> "$overlay/patches/series"
    printf 'debian/patches/%s\n' "$name" >> "$overlay/sparky-provenance-files"
done < "$here/overlay-stereo3d19/series"
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches --next 4:6.7.4-1+stereo3d19 --source-date-epoch "$SOURCE_DATE_EPOCH" \
    --overlay "$overlay" \
    --item 'A change whose program was told that nobody answered is not made any more when its turn comes. It was made as soon as the compositor went on, and undid a later change that had been told as applied. Changes that wait are made in the order they were asked for; of several that wait together the last one is sent, and its answer is for all of them.' \
    --item 'When the compositor restarts with a change in its hands, the change ends at once with a sentence that says so, and nothing is sent a second time. The program waited without an end. The screens of the compositor that is gone leave the configuration. This is the change of Ambareesh Balaji in the merge request 350 of libkscreen.' \
    --item 'On X11 a configuration that names a screen the X server does not have is refused with the id of that screen. The screen service ended.' \
    --item 'The settings of the screens are asked for only where they are applied, in a Wayland session. On X11 a program that still runs with the library of before an update had its changes refused.' \
    --item 'The sentence about the restarted compositor is in the catalogues of nine languages.' \
    "$dsc" "$out"
for name in libkscreen_6.7.4.orig.tar.xz libkscreen_6.7.4.orig.tar.xz.asc; do
    [ -e "$out/$name" ] || cp "$input/$name" "$out/"
done
