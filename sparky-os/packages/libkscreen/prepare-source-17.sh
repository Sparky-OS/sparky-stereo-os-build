#!/bin/bash
# SPDX-FileCopyrightText: 2027 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# Usage: prepare-source-17.sh DIR_OF_16 OUT TOOLKIT; SOURCE_DATE_EPOCH is the recipe's date.
# libkscreen 4:6.7.4-1+stereo3d17 on +16: a change asks the screen service for its configuration before it judges whether the
# service is old, kscreen-doctor takes the wayland road only where the compositor manages screens, and libkscreen-bin needs the
# library it was built with.
set -euo pipefail
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
here=$(cd "$(dirname "$0")" && pwd)
input=$(realpath -e "$1")
out=$(realpath -m "$2")
toolkit=$(realpath -e "$3")
: "${SOURCE_DATE_EPOCH:?set the recipe date}"
dsc="$input/libkscreen_6.7.4-1+stereo3d16+lc1.dsc"
printf '%s  %s\n' 6cdc88a7e07b6e1caa7ba09ef0a4a3b74fe079bead30859d3c86133718e0185e "$dsc" | sha256sum -c
work=$(mktemp -d "${TMPDIR:-/tmp}/libkscreen-17.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base" > /dev/null
overlay="$work/overlay"
mkdir -p "$overlay/patches"
cp "$work/base/debian/patches/series" "$overlay/patches/series"
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
while read -r name; do
    grep -qxF "$name" "$work/base/debian/patches/series" && { echo "+16 already carries $name" >&2; exit 1; }
    cp "$here/overlay-stereo3d17/$name" "$overlay/patches/"
    printf '%s\n' "$name" >> "$overlay/patches/series"
    printf 'debian/patches/%s\n' "$name" >> "$overlay/sparky-provenance-files"
done < "$here/overlay-stereo3d17/series"
# the launcher and the tool send the settings with the library they were built with: an older one leaves them out, and dpkg-shlibdeps
# sees no new symbol in that
python3 - "$work/base/debian/control" "$overlay/control" <<'PY'
import sys
control = open(sys.argv[1]).read()
old = 'Package: libkscreen-bin\nArchitecture: any\nMulti-Arch: foreign\nDepends: ${misc:Depends},\n'
assert control.count(old) == 1, 'debian/control: libkscreen-bin'
open(sys.argv[2], 'w').write(control.replace(old, old.replace('Depends: ', 'Depends: libkf6screen8 (>= ${binary:Version}),\n         ')))
PY
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches --next 4:6.7.4-1+stereo3d17 --source-date-epoch "$SOURCE_DATE_EPOCH" \
    --overlay "$overlay" \
    --item 'A change of the screens asks the screen service for its configuration first: the service is called older than the library when its answer shows it, and never because it has not answered yet. A program whose first operation is a change, and one whose screen service was started again, are no longer told to log out and in again.' \
    --item 'A screen service that does not answer a change within 25 seconds is reported as that.' \
    --item 'kscreen-doctor goes on with the platform it was asked for when the compositor WAYLAND_DISPLAY names has no screen management, and ends with the reason after 8 seconds when that compositor does not answer.' \
    --item 'kscreen-doctor says on stderr why a change was not applied, where its other errors go. Since +stereo3d16 --dpms too acts on the Wayland compositor whatever QT_QPA_PLATFORM says.' \
    --item 'libkscreen-bin depends on the libkf6screen8 of its own build: an older one leaves settings out of a change.' \
    "$dsc" "$out"
for name in libkscreen_6.7.4.orig.tar.xz libkscreen_6.7.4.orig.tar.xz.asc; do
    [ -e "$out/$name" ] || cp "$input/$name" "$out/"
done
