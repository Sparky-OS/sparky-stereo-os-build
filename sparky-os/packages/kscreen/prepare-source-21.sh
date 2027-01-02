#!/bin/bash
# SPDX-FileCopyrightText: 2027 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# Usage: prepare-source-21.sh DIR_OF_20 OUT TOOLKIT; SOURCE_DATE_EPOCH is the recipe's date.
# kscreen 4:6.7.4-1+stereo3d21 on +20: the display switch overlay waits for the answer of a choice and says when it cannot read the
# screens, on the libkscreen whose service reports the compositor's refusals; the older texts without request numbers.
set -euo pipefail
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
here=$(cd "$(dirname "$0")" && pwd)
input=$(realpath -e "$1")
out=$(realpath -m "$2")
toolkit=$(realpath -e "$3")
: "${SOURCE_DATE_EPOCH:?set the recipe date}"
dsc="$input/kscreen_6.7.4-1+stereo3d20+lc1.dsc"
printf '%s  %s\n' 3906640261d6e47a7aacec27f2d65cb753ae3c4f0526610195b5ec1cb6110585 "$dsc" | sha256sum -c
work=$(mktemp -d "${TMPDIR:-/tmp}/kscreen-21.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base" > /dev/null
overlay="$work/overlay"
mkdir -p "$overlay/patches"
cp "$work/base/debian/patches/series" "$overlay/patches/series"
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
python3 "$here/clean-texts-21.py" patches "$work/base/debian" "$overlay"
while read -r name; do
    grep -qxF "$name" "$work/base/debian/patches/series" && { echo "+20 already carries $name" >&2; exit 1; }
    cp "$here/overlay-stereo3d21/$name" "$overlay/patches/"
    printf '%s\n' "$name" >> "$overlay/patches/series"
    printf 'debian/patches/%s\n' "$name" >> "$overlay/sparky-provenance-files"
done < "$here/overlay-stereo3d21/series"
# the libkscreen whose service reports what the compositor refuses
python3 - "$work/base/debian/control" "$overlay/control" <<'PY'
import sys
control = open(sys.argv[1]).read()
for old, new in (('libkscreen-dev (>= 4:6.7.4-1+stereo3d17~),', 'libkscreen-dev (>= 4:6.7.4-1+stereo3d18~),'),
                 ('libkf6screen8 (>= 4:6.7.4-1+stereo3d17),', 'libkf6screen8 (>= 4:6.7.4-1+stereo3d18),')):
    assert control.count(old) == 1, 'debian/control: ' + old
    control = control.replace(old, new)
open(sys.argv[2], 'w').write(control)
PY
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches --next 4:6.7.4-1+stereo3d21 --source-date-epoch "$SOURCE_DATE_EPOCH" \
    --overlay "$overlay" \
    --item 'The display switch overlay waits for the answer of a choice, however long that takes, and comes back with the reason when the choice was refused. It ended a minute after it was shown, and a later refusal was told to nobody.' \
    --item 'When the overlay cannot read the screens, a notification says why. The daemon writes a warning into the journal when it cannot.' \
    --item 'With libkscreen +stereo3d18 a refusal of the compositor reaches the daemon, the overlay, the calibrator and the widget through the screen service too. The entry of +stereo3d20 held only for what the service refuses itself.' \
    --item 'Older entries, patch headers and comments: request numbers and quoted requests removed; what they say of the program is as it was.' \
    "$dsc" "$work/first"
# the older entries: lc-successor.py puts its new entry into the published changelog, so they are cleaned in the source it made
mkdir -p "$out"
cp "$input"/kscreen_6.7.4.orig.tar.xz* "$work/first/"
( cd "$work/first" && dpkg-source -x "kscreen_6.7.4-1+stereo3d21+lc1.dsc" new > /dev/null && python3 "$here/clean-texts-21.py" changelog new/debian/changelog )
python3 - "$toolkit/repo" "$work/first" "$SOURCE_DATE_EPOCH" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import reproducible
reproducible.pack(sys.argv[2], 'new', int(sys.argv[3]))
PY
for suffix in dsc debian.tar.xz successor.json; do cp "$work/first/kscreen_6.7.4-1+stereo3d21+lc1.$suffix" "$out/"; done
cp "$work/first/new/debian/changelog" "$out/kscreen_6.7.4-1+stereo3d21+lc1.changelog"
for name in kscreen_6.7.4.orig.tar.xz kscreen_6.7.4.orig.tar.xz.asc; do
    [ -e "$out/$name" ] || cp "$input/$name" "$out/"
done
