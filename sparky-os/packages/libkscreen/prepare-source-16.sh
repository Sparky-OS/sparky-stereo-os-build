#!/bin/bash
# SPDX-FileCopyrightText: 2027 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# Usage: prepare-source-16.sh DIR_OF_15 OUT TOOLKIT; SOURCE_DATE_EPOCH is the recipe's date.
# libkscreen 4:6.7.4-1+stereo3d16 on +15: kscreen-doctor reads and sets a Wayland compositor's screens in its own process whatever
# QT_QPA_PLATFORM says, and the screen service carries every setting of an output both ways. The patches of +12, +13 and +14 come
# again from their overlays and the older changelog entries lose our internal references: no line of code differs, none moves.
set -euo pipefail
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
here=$(cd "$(dirname "$0")" && pwd)
input=$(realpath -e "$1")
out=$(realpath -m "$2")
toolkit=$(realpath -e "$3")
: "${SOURCE_DATE_EPOCH:?set the recipe date}"
dsc="$input/libkscreen_6.7.4-1+stereo3d15+lc1.dsc"
printf '%s  %s\n' 92247f5663f1f399a6e109d2889a5ba9f68b5dc6705e8a17c034322589bec4d7 "$dsc" | sha256sum -c
work=$(mktemp -d "${TMPDIR:-/tmp}/libkscreen-16.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT

# +15 with the older changelog entries cleaned: the tool puts the new entries on top of the changelog it is given
mkdir "$work/clean"
cp "$input"/libkscreen_6.7.4.orig.tar.xz "$input"/libkscreen_6.7.4.orig.tar.xz.asc "$work/clean/"
dpkg-source -x "$dsc" "$work/clean/source" > /dev/null
python3 - "$work/clean/source/debian/changelog" <<'PY'
import re, sys
name = sys.argv[1]
old = open(name).read()
new, count = re.subn(r' \((?:row|ORDER) \d+\)(?=\.)|, ORDER \d+(?=\):)', '', old)
assert count == 8, f'{count} internal references in the changelog, not 8'
assert old.count('\n') == new.count('\n')
assert not re.search(r'\b(?:row|order) \d+', new, re.I)
open(name, 'w').write(new)
PY
PYTHONPATH="$toolkit/repo" python3 -c 'import sys, reproducible; reproducible.pack(sys.argv[1], "source", int(sys.argv[2]))' "$work/clean" "$SOURCE_DATE_EPOCH" > /dev/null

base="$work/clean/source/debian"
overlay="$work/overlay"
mkdir -p "$overlay/patches"
cp "$base/patches/series" "$overlay/patches/series"
cp "$base/sparky-provenance-files" "$overlay/"
for patch in "$here"/overlay-stereo3d12/patches/s12-*.patch "$here"/overlay-stereo3d13/s13-*.patch "$here"/overlay-stereo3d14/s14-*.patch; do
    name=$(basename "$patch")
    grep -qxF "$name" "$base/patches/series"
    [ "$(wc -l < "$patch")" = "$(wc -l < "$base/patches/$name")" ] || { echo "$name: another number of lines than +15's" >&2; exit 1; }
    cp "$patch" "$overlay/patches/"
done
while read -r name; do
    grep -qxF "$name" "$base/patches/series" && { echo "+15 already carries $name" >&2; exit 1; }
    cp "$here/overlay-stereo3d16/$name" "$overlay/patches/"
    printf '%s\n' "$name" >> "$overlay/patches/series"
    printf 'debian/patches/%s\n' "$name" >> "$overlay/sparky-provenance-files"
done < "$here/overlay-stereo3d16/series"
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches --next 4:6.7.4-1+stereo3d16 --source-date-epoch "$SOURCE_DATE_EPOCH" \
    --overlay "$overlay" \
    --item 'kscreen-doctor runs on the wayland platform when it can connect to the compositor WAYLAND_DISPLAY names, whatever QT_QPA_PLATFORM says: it reads and sets the screens in its own process instead of asking the screen service.' \
    --item 'The reader of the screen service'"'"'s answer knows every key the writer puts there: autoRotatePolicy, ddcCiAllowed, edrPolicy, iccProfilePath and maxBpc too.' \
    --item 'A change sent through the screen service keeps every setting it does not change: the custom modes, the colour profiles and their sources, the brightness overrides, the SDR gamut, dimming, sharpness, automatic brightness and the other settings travel with the configuration. They were set back to their defaults.' \
    --item 'The screen service refuses a configuration that leaves these settings out, and a program refuses to send a change to a service that runs since before this update, each with its reason; kscreen-doctor then exits 1.' \
    "$work/clean/libkscreen_6.7.4-1+stereo3d15+lc1.dsc" "$out"
for name in libkscreen_6.7.4.orig.tar.xz libkscreen_6.7.4.orig.tar.xz.asc; do
    [ -e "$out/$name" ] || cp "$input/$name" "$out/"
done
