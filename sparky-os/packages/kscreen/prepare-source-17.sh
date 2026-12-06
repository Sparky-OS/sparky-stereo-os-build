#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# Usage: prepare-source-17.sh PUBLISHED_16_DIR OUT TOOLKIT; SOURCE_DATE_EPOCH is the recipe's date (row 1034).
# kscreen 4:6.7.4-1+stereo3d17 on the published +16: the page of a phone's or headset's screen has "Automatic" first in
# its resolution list (the compositor's choice, the default) and a "Transmission resolution" beside it (Automatic, or
# the panel's own size and its shape at 3/4, 2/3, 1/2 and 1/3, never above the panel), in the ten languages.
set -euo pipefail
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
here=$(cd "$(dirname "$0")" && pwd)
input=$(realpath -e "$1")
out=$(realpath -m "$2")
toolkit=$(realpath -e "$3")
: "${SOURCE_DATE_EPOCH:?set the recipe date}"
dsc="$input/kscreen_6.7.4-1+stereo3d16+lc1.dsc"
printf '%s  %s\n' e1509eada3c6d1dbcb76144db0f9ac7585ef15516d95984564705374acaff090 "$dsc" | sha256sum -c
work=$(mktemp -d "${TMPDIR:-/tmp}/kscreen-17.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base" > /dev/null
overlay="$work/overlay"
mkdir -p "$overlay/patches"
cp "$work/base/debian/patches/series" "$overlay/patches/series"
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
for name in $(cat "$here/overlay-stereo3d17/series"); do
    grep -qx "$name" "$work/base/debian/patches/series" && { echo "+16 already carries $name" >&2; exit 1; }
    cp "$here/overlay-stereo3d17/$name" "$overlay/patches/"
    printf '%s\n' "$name" >> "$overlay/patches/series"
    printf 'debian/patches/%s\n' "$name" >> "$overlay/sparky-provenance-files"
done
python3 - "$work/base/debian" "$overlay" <<'PY'
import sys, pathlib
base, overlay = map(pathlib.Path, sys.argv[1:])
control = (base / 'control').read_text()
for old, new in (('libkscreen-dev (>= 4:6.7.4-1+stereo3d12~),', 'libkscreen-dev (>= 4:6.7.4-1+stereo3d13~),'),
                 ('libkf6screen8 (>= 4:6.7.4-1+stereo3d10),', 'libkf6screen8 (>= 4:6.7.4-1+stereo3d13),')):
    assert control.count(old) == 1, 'debian/control: ' + old
    control = control.replace(old, new)
(overlay / 'control').write_text(control)
rules = (base / 'rules').read_text()
old = '\tgrep -q "define HAVE_KSCREEN_STEREO_GLASSES 1" obj-*/config-stereo.h\n'
assert rules.count(old) == 1, 'debian/rules: the feature checks changed'
(overlay / 'rules').write_text(rules.replace(old, old + '\tgrep -q "define HAVE_KSCREEN_TRANSMISSION_SIZE 1" obj-*/config-stereo.h\n'))
(overlay / 'rules').chmod(0o755)
PY
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches --next 4:6.7.4-1+stereo3d17 --source-date-epoch "$SOURCE_DATE_EPOCH" \
    --overlay "$overlay" \
    --item 'The page of a phone'"'"'s or headset'"'"'s screen offers Automatic first in its resolution list, the compositor'"'"'s choice and the default, and a Transmission resolution beside it: Automatic, or the panel'"'"'s size at five fractions, never above the panel; translated in the ten languages (row 1034).' \
    "$dsc" "$out"
for name in kscreen_6.7.4.orig.tar.xz kscreen_6.7.4.orig.tar.xz.asc; do
    [ -e "$out/$name" ] || cp "$input/$name" "$out/"
done
