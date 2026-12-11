#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# Usage: prepare-source-19.sh PUBLISHED_18_DIR OUT TOOLKIT; SOURCE_DATE_EPOCH is the recipe's date (row 687).
# kscreen 4:6.7.4-1+stereo3d19 on the published +18: every screen whose compositor applies it gets a Color intensity row
# below Brightness (libkscreen +stereo3d14), KWin's own sRGB setting stays beside the color profile as Stretch sRGB colors;
# the new strings in the ten languages.
set -euo pipefail
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
here=$(cd "$(dirname "$0")" && pwd)
input=$(realpath -e "$1")
out=$(realpath -m "$2")
toolkit=$(realpath -e "$3")
: "${SOURCE_DATE_EPOCH:?set the recipe date}"
dsc="$input/kscreen_6.7.4-1+stereo3d18+lc1.dsc"
printf '%s  %s\n' 78064326be251191d6304e5d7a947cdd1f7feb8976bb6529f44cae50f83b3eb0 "$dsc" | sha256sum -c
work=$(mktemp -d "${TMPDIR:-/tmp}/kscreen-19.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base" > /dev/null
overlay="$work/overlay"
mkdir -p "$overlay/patches"
cp "$work/base/debian/patches/series" "$overlay/patches/series"
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
for name in $(cat "$here/overlay-stereo3d19/series"); do
    grep -qx "$name" "$work/base/debian/patches/series" && { echo "+18 already carries $name" >&2; exit 1; }
    cp "$here/overlay-stereo3d19/$name" "$overlay/patches/"
    printf '%s\n' "$name" >> "$overlay/patches/series"
    printf 'debian/patches/%s\n' "$name" >> "$overlay/sparky-provenance-files"
done
# the libkscreen with the colour intensity, its check at configure time, and the program's Depends on it
python3 - "$work/base/debian" "$overlay" <<'PY'
import sys, pathlib
base, overlay = map(pathlib.Path, sys.argv[1:])
control = (base / 'control').read_text()
for old, new in (('libkscreen-dev (>= 4:6.7.4-1+stereo3d13~),', 'libkscreen-dev (>= 4:6.7.4-1+stereo3d14~),'),
                 ('libkf6screen8 (>= 4:6.7.4-1+stereo3d13),', 'libkf6screen8 (>= 4:6.7.4-1+stereo3d14),')):
    assert control.count(old) == 1, 'debian/control: ' + old
    control = control.replace(old, new)
(overlay / 'control').write_text(control)
rules = (base / 'rules').read_text()
old = '\tgrep -q "define HAVE_KSCREEN_STEREO_SEQUENTIAL_DISPLAYPORT 1" obj-*/config-stereo.h\n'
assert rules.count(old) == 1, 'debian/rules: the feature checks changed'
(overlay / 'rules').write_text(rules.replace(old, old + '\tgrep -q "define HAVE_KSCREEN_COLOR_INTENSITY 1" obj-*/config-stereo.h\n'))
(overlay / 'rules').chmod(0o755)
PY
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches --next 4:6.7.4-1+stereo3d19 --source-date-epoch "$SOURCE_DATE_EPOCH" \
    --overlay "$overlay" \
    --item 'Every screen whose compositor applies it gets a Color intensity row below Brightness (0 to 200 %, 100 % the picture as it is; the tooltip names digital vibrance), and KWin'"'"'s own sRGB setting stays beside the color profile as Stretch sRGB colors; translated in the ten languages (row 687).' \
    "$dsc" "$out"
for name in kscreen_6.7.4.orig.tar.xz kscreen_6.7.4.orig.tar.xz.asc; do
    [ -e "$out/$name" ] || cp "$input/$name" "$out/"
done
