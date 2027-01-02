#!/bin/bash
# SPDX-FileCopyrightText: 2027 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# Usage: prepare-source-18.sh DIR_OF_17 OUT TOOLKIT; SOURCE_DATE_EPOCH is the recipe's date.
# libkscreen 4:6.7.4-1+stereo3d18 on +17: the screen service answers a change with the compositor's result, a change is sent as it
# was asked, a service that stops is told from one that does not answer, and the sentences about it are in ten languages.
set -euo pipefail
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
here=$(cd "$(dirname "$0")" && pwd)
input=$(realpath -e "$1")
out=$(realpath -m "$2")
toolkit=$(realpath -e "$3")
: "${SOURCE_DATE_EPOCH:?set the recipe date}"
dsc="$input/libkscreen_6.7.4-1+stereo3d17+lc1.dsc"
printf '%s  %s\n' 5a5108ac14eb32023ca083f618ac9df752341026c6882cf245fa85103fc3b871 "$dsc" | sha256sum -c
work=$(mktemp -d "${TMPDIR:-/tmp}/libkscreen-18.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base" > /dev/null
overlay="$work/overlay"
mkdir -p "$overlay/patches"
cp "$work/base/debian/patches/series" "$overlay/patches/series"
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
while read -r name; do
    grep -qxF "$name" "$work/base/debian/patches/series" && { echo "+17 already carries $name" >&2; exit 1; }
    cp "$here/overlay-stereo3d18/$name" "$overlay/patches/"
    printf '%s\n' "$name" >> "$overlay/patches/series"
    printf 'debian/patches/%s\n' "$name" >> "$overlay/sparky-provenance-files"
done < "$here/overlay-stereo3d18/series"
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches --next 4:6.7.4-1+stereo3d18 --source-date-epoch "$SOURCE_DATE_EPOCH" \
    --overlay "$overlay" \
    --item 'In a Wayland session a change through the screen service is answered when the compositor has answered it, and a refusal is reported with its reason, as it is without the service. The service said yes before the result was there.' \
    --item 'What is sent is the change as it was asked. A configuration that follows the screens had their old values again when the service was ready for the change, and those were sent.' \
    --item 'A configuration that names a screen that is not there is refused with the id of that screen; it was reported as applied.' \
    --item 'After a newer screen service took the place of an older one, every setting a program changed since its reading is sent, and every other one stays as the screens have it. Since +stereo3d17 a changed setting was put back when the older service had not told its value.' \
    --item 'A screen service that stops is told from one that does not answer. Stopped with a change in its hands, the error says at once that the change may have been made, and it is not sent again. Stopped before that, or during a reading, the service is started once more; +stereo3d17 did that only when the service had left before it was asked.' \
    --item 'The seven sentences about the screen service are in the catalogues of nine languages.' \
    --item 'Corrections to the entry of +stereo3d17: a call nobody answers ends after about 25 seconds, and the service itself ends a change the compositor does not answer after 20; libkscreen-bin depends on the libkf6screen8 of its own build or a later one.' \
    "$dsc" "$out"
for name in libkscreen_6.7.4.orig.tar.xz libkscreen_6.7.4.orig.tar.xz.asc; do
    [ -e "$out/$name" ] || cp "$input/$name" "$out/"
done
