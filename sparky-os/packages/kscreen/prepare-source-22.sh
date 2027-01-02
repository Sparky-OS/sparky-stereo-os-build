#!/bin/bash
# SPDX-FileCopyrightText: 2027 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# Usage: prepare-source-22.sh DIR_OF_21 OUT TOOLKIT; SOURCE_DATE_EPOCH is the recipe's date.
# kscreen 4:6.7.4-1+stereo3d22 on +21: for the libkscreen that ends a change when the compositor restarts; no code of its own changes.
set -euo pipefail
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
here=$(cd "$(dirname "$0")" && pwd)
input=$(realpath -e "$1")
out=$(realpath -m "$2")
toolkit=$(realpath -e "$3")
: "${SOURCE_DATE_EPOCH:?set the recipe date}"
dsc="$input/kscreen_6.7.4-1+stereo3d21+lc1.dsc"
printf '%s  %s\n' aa0d51f4a414fd7964b5939681ecbaacc8eb50ce7c3c7184a8232efa73588ce4 "$dsc" | sha256sum -c
work=$(mktemp -d "${TMPDIR:-/tmp}/kscreen-22.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base" > /dev/null
overlay="$work/overlay"
mkdir -p "$overlay/patches"
cp "$work/base/debian/patches/series" "$overlay/patches/series"
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
# an upstream author is credited by name and commit, without the private address
patch=s11-0001-kcm-allow-moving-the-displays-pixel-by-pixel-using-a.patch
sed '2s/ <[^>]*>$//' "$work/base/debian/patches/$patch" > "$overlay/patches/$patch"
cmp "$overlay/patches/$patch" "$here/patches/$patch"
# the libkscreen that ends a change when the compositor restarts
python3 - "$work/base/debian/control" "$overlay/control" <<'PY'
import sys
control = open(sys.argv[1]).read()
for old, new in (('libkscreen-dev (>= 4:6.7.4-1+stereo3d18~),', 'libkscreen-dev (>= 4:6.7.4-1+stereo3d19~),'),
                 ('libkf6screen8 (>= 4:6.7.4-1+stereo3d18),', 'libkf6screen8 (>= 4:6.7.4-1+stereo3d19),')):
    assert control.count(old) == 1, 'debian/control: ' + old
    control = control.replace(old, new)
open(sys.argv[2], 'w').write(control)
PY
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches --next 4:6.7.4-1+stereo3d22 --source-date-epoch "$SOURCE_DATE_EPOCH" \
    --overlay "$overlay" \
    --item 'With libkscreen +stereo3d19 a choice in the display switch overlay that the compositor did not answer before it restarted ends with a sentence that says so, and so does a choice in the display widget. They waited without an end.' \
    --item 'The credit of an upstream author in a patch header is the name and the commit.' \
    "$dsc" "$out"
for name in kscreen_6.7.4.orig.tar.xz kscreen_6.7.4.orig.tar.xz.asc; do
    [ -e "$out/$name" ] || cp "$input/$name" "$out/"
done
