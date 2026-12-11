#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# Usage: prepare-source-14.sh PUBLISHED_13_DIR OUT TOOLKIT; SOURCE_DATE_EPOCH is the recipe's date (row 687).
# libkscreen 4:6.7.4-1+stereo3d14 on the published +13: an output carries how intense its colours are (the colour
# intensity, kde_output_device_v2 33 and kde_output_configuration_v2 31 of plasma-wayland-protocols +16), through the
# serializer and the backend launcher, and kscreen-doctor has the colorIntensity verb and its line.
set -euo pipefail
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
here=$(cd "$(dirname "$0")" && pwd)
input=$(realpath -e "$1")
out=$(realpath -m "$2")
toolkit=$(realpath -e "$3")
: "${SOURCE_DATE_EPOCH:?set the recipe date}"
dsc="$input/libkscreen_6.7.4-1+stereo3d13+lc1.dsc"
printf '%s  %s\n' 467c9c19deeed061043faaa56c6d4ea5ce82ebe04b511707a911b53518e9c65c "$dsc" | sha256sum -c
work=$(mktemp -d "${TMPDIR:-/tmp}/libkscreen-14.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base" > /dev/null
overlay="$work/overlay"
mkdir -p "$overlay/patches"
cp "$work/base/debian/patches/series" "$overlay/patches/series"
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
for name in $(cat "$here/overlay-stereo3d14/series"); do
    grep -qx "$name" "$work/base/debian/patches/series" && { echo "+13 already carries $name" >&2; exit 1; }
    cp "$here/overlay-stereo3d14/$name" "$overlay/patches/"
    printf '%s\n' "$name" >> "$overlay/patches/series"
    printf 'debian/patches/%s\n' "$name" >> "$overlay/sparky-provenance-files"
done
# the protocol it needs, its check at configure time, and the new symbols at the version that brings them
python3 - "$work/base/debian" "$overlay" "$here/overlay-stereo3d14/libkf6screen8.symbols.new" <<'PY'
import sys, pathlib
base, overlay, new = map(pathlib.Path, sys.argv[1:])
control = (base / 'control').read_text()
old = 'plasma-wayland-protocols (>= 1.21.0-1+stereo3d15~) [linux-any],'
assert control.count(old) == 1, 'debian/control: the protocol dependency changed'
(overlay / 'control').write_text(control.replace(old, 'plasma-wayland-protocols (>= 1.21.0-1+stereo3d16~) [linux-any],'))
rules = (base / 'rules').read_text()
old = '\tgrep -q set_automatic_mode /usr/share/plasma-wayland-protocols/kde-output-management-v2.xml\n'
assert rules.count(old) == 1, 'debian/rules: the protocol checks changed'
(overlay / 'rules').write_text(rules.replace(old, old + '\tgrep -q set_color_intensity /usr/share/plasma-wayland-protocols/kde-output-management-v2.xml\n'))
(overlay / 'rules').chmod(0o755)
symbols = (base / 'libkf6screen8.symbols').read_text().rstrip('\n').split('\n')
head, entries = symbols[:2], symbols[2:]
added = [line for line in new.read_text().split('\n') if line.strip()]
for line in added:
    assert line.split()[0] not in (e.split()[0] for e in entries), line
entries = sorted(entries + added, key=lambda line: line.split()[0])
(overlay / 'libkf6screen8.symbols').write_text('\n'.join(head + entries) + '\n')
PY
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches --next 4:6.7.4-1+stereo3d14 --source-date-epoch "$SOURCE_DATE_EPOCH" \
    --overlay "$overlay" \
    --item 'An output carries how intense its colours are (the colour intensity, 1 as they are, 0 grey, up to 2), from plasma-wayland-protocols +stereo3d16; kscreen-doctor has the colorIntensity verb (in percent) and prints the value (row 687).' \
    "$dsc" "$out"
for name in libkscreen_6.7.4.orig.tar.xz libkscreen_6.7.4.orig.tar.xz.asc; do
    [ -e "$out/$name" ] || cp "$input/$name" "$out/"
done
