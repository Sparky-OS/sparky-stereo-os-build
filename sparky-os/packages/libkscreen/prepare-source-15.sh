#!/bin/bash
# SPDX-FileCopyrightText: 2027 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# Usage: prepare-source-15.sh PUBLISHED_14_DIR OUT TOOLKIT; SOURCE_DATE_EPOCH is the recipe's date.
# libkscreen 4:6.7.4-1+stereo3d15 on the published +14: the reader of the screen service's answer knows the brightness its
# writer puts there, and kscreen-doctor ends with a message and exit 1 when no configuration can be read.
set -euo pipefail
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
here=$(cd "$(dirname "$0")" && pwd)
input=$(realpath -e "$1")
out=$(realpath -m "$2")
toolkit=$(realpath -e "$3")
: "${SOURCE_DATE_EPOCH:?set the recipe date}"
dsc="$input/libkscreen_6.7.4-1+stereo3d14+lc1.dsc"
printf '%s  %s\n' d333e2319669d07f65e96d038728e6d91ec63fa99ad604900df43f30254c017b "$dsc" | sha256sum -c
work=$(mktemp -d "${TMPDIR:-/tmp}/libkscreen-15.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base" > /dev/null
overlay="$work/overlay"
mkdir -p "$overlay/patches"
cp "$work/base/debian/patches/series" "$overlay/patches/series"
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
while read -r name; do
    grep -qxF "$name" "$work/base/debian/patches/series" && { echo "+14 already carries $name" >&2; exit 1; }
    cp "$here/overlay-stereo3d15/$name" "$overlay/patches/"
    printf '%s\n' "$name" >> "$overlay/patches/series"
    printf 'debian/patches/%s\n' "$name" >> "$overlay/sparky-provenance-files"
done < "$here/overlay-stereo3d15/series"
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches --next 4:6.7.4-1+stereo3d15 --source-date-epoch "$SOURCE_DATE_EPOCH" \
    --overlay "$overlay" \
    --item 'The reader of the screen service'"'"'s answer knows the key brightness, which the writer puts there for an output with brightness control; it refused the whole configuration for it.' \
    --item 'kscreen-doctor says why and exits 1 when the screen configuration cannot be read; it waited for ever.' \
    "$dsc" "$out"
for name in libkscreen_6.7.4.orig.tar.xz libkscreen_6.7.4.orig.tar.xz.asc; do
    [ -e "$out/$name" ] || cp "$input/$name" "$out/"
done
