#!/bin/bash
# SPDX-FileCopyrightText: 2027 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# Usage: prepare-source-20.sh PUBLISHED_19_DIR OUT TOOLKIT; SOURCE_DATE_EPOCH is the recipe's date.
# kscreen 4:6.7.4-1+stereo3d20 on the published +19: the daemon, the display switch overlay, the HDR calibrator and the display
# widget say when a change of the screens was not applied; the title of the notification in the ten languages.
set -euo pipefail
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
here=$(cd "$(dirname "$0")" && pwd)
input=$(realpath -e "$1")
out=$(realpath -m "$2")
toolkit=$(realpath -e "$3")
: "${SOURCE_DATE_EPOCH:?set the recipe date}"
dsc="$input/kscreen_6.7.4-1+stereo3d19+lc1.dsc"
printf '%s  %s\n' 239dda6ed3d8b402c2dda0473861649ebb3bf4919f8e7a0ccad5bd861b74e023 "$dsc" | sha256sum -c
work=$(mktemp -d "${TMPDIR:-/tmp}/kscreen-20.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base" > /dev/null
overlay="$work/overlay"
mkdir -p "$overlay/patches"
cp "$work/base/debian/patches/series" "$overlay/patches/series"
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
for name in $(cat "$here/overlay-stereo3d20/series"); do
    grep -qx "$name" "$work/base/debian/patches/series" && { echo "+19 already carries $name" >&2; exit 1; }
    cp "$here/overlay-stereo3d20/$name" "$overlay/patches/"
    printf '%s\n' "$name" >> "$overlay/patches/series"
    printf 'debian/patches/%s\n' "$name" >> "$overlay/sparky-provenance-files"
done
# the libkscreen whose refusals are shown
python3 - "$work/base/debian/control" "$overlay/control" <<'PY'
import sys
control = open(sys.argv[1]).read()
for old, new in (('libkscreen-dev (>= 4:6.7.4-1+stereo3d14~),', 'libkscreen-dev (>= 4:6.7.4-1+stereo3d17~),'),
                 ('libkf6screen8 (>= 4:6.7.4-1+stereo3d14),', 'libkf6screen8 (>= 4:6.7.4-1+stereo3d17),')):
    assert control.count(old) == 1, 'debian/control: ' + old
    control = control.replace(old, new)
open(sys.argv[2], 'w').write(control)
PY
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches --next 4:6.7.4-1+stereo3d20 --source-date-epoch "$SOURCE_DATE_EPOCH" \
    --overlay "$overlay" \
    --item 'A change of the screens that was not applied is said, with the reason: the daemon logs it and raises a notification, the display switch overlay comes back with it, the HDR calibrator shows it, and the display widget raises the notification. The change looked made before.' \
    "$dsc" "$out"
for name in kscreen_6.7.4.orig.tar.xz kscreen_6.7.4.orig.tar.xz.asc; do
    [ -e "$out/$name" ] || cp "$input/$name" "$out/"
done
