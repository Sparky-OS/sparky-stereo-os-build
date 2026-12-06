#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# kwin 4:6.7.4-2+stereo3d73: the one successor of row 1034's staged +72, for rows 1034, 1036 and 1037 (headset-stream/).
# A phone's or headset's split-eye screen gets a list of modes (each size split-eye and plain: the panel's own per eye,
# 1280x720, the computer's screens; the panel's whole size stays a plain mode), automatic mode as a state of its
# configuration (the panel's own size per eye, or the replicated screen's), and a transmission size of its own beside its
# mode (kde_output_device_v2 32, kde_output_configuration_v2 30, the copies of plasma-wayland-protocols +15): the picture
# of both eyes is sent at that size, each eye fitted by one factor, never above the panel the device declared; a consumer
# that asks a size of its own (an app that takes one size) keeps it, and a chosen size not given is told through
# sparky-stereo-problems in ten languages (LOCAL8 and LOCAL9 of debian/stereo-replica-lang).
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
toolkit=$(cd -- "$here/../.." && pwd)
input=$(realpath -e "${1:?the staged +72 source directory}")
out=$(realpath -m "${2:?output directory}")
stamp=${SOURCE_DATE_EPOCH:?use the recipe commit timestamp}
dsc="$input/kwin_6.7.4-2+stereo3d72+lc1.dsc"
printf '%s  %s\n' 5e463e0f577ca338909b07aa39a92fd9bb564bea1ac7f951b4ec2abd03b260ac "$dsc" | sha256sum --check
work=$(mktemp -d "${TMPDIR:-/tmp}/kwin-73.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base"
series=(r1034-0001-screencast-a-split-eye-panel-s-stream-at-the-size-its-consumer-asks-for.patch
        r1034-0002-wayland-the-stereo-output-protocols-at-device-32-and-configuration-30.patch
        r1034-0003-A-phone-s-screen-its-modes-automatic-mode-and-its-transmission-size.patch
        r1034-0004-screencast-send-a-phone-s-screen-at-its-transmission-size-and-tell-a-size-not-given.patch
        r1034-0005-autotests-a-phone-s-modes-automatic-mode-and-transmission-size.patch)
overlay="$work/overlay"
mkdir -p "$overlay/patches" "$overlay/stereo-replica-lang"
cp "$work/base/debian/patches/series" "$overlay/patches/series"
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
for name in "${series[@]}"; do
    grep -qx "$name" "$work/base/debian/patches/series" && { echo "+72 already carries $name" >&2; exit 1; }
    cp "$here/headset-stream/$name" "$overlay/patches/"
    printf '%s\n' "$name" >> "$overlay/patches/series"
    printf 'debian/patches/%s\n' "$name" >> "$overlay/sparky-provenance-files"
done
# the told sentence: LOCAL8 (subject) and LOCAL9, appended to KWin's own catalogue of sparky-stereo-problems sentences
for lang in de en es fr ja ko pl pt_BR zh_CN zh_TW; do
    if grep -q '^LOCAL8=' "$work/base/debian/stereo-replica-lang/$lang"; then
        echo "+72 already has LOCAL8 in $lang" >&2
        exit 1
    fi
    cat "$work/base/debian/stereo-replica-lang/$lang" "$here/headset-stream/stereo-replica-lang/$lang" > "$overlay/stereo-replica-lang/$lang"
done
python3 - "$work/base/debian/rules" "$overlay/rules" <<'PY'
import sys
text = open(sys.argv[1]).read()
old = '--subject LOCAL1 --subject LOCAL5=LOCAL6'
assert text.count(old) == 1, 'debian/rules: the catalogue line changed'
open(sys.argv[2], 'w').write(text.replace(old, old + ' --subject LOCAL8=LOCAL9'))
PY
chmod 755 "$overlay/rules"
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches \
    --next 4:6.7.4-2+stereo3d73 --source-date-epoch "$stamp" --overlay "$overlay" \
    --item 'A phone'"'"'s or headset'"'"'s screen offers a list of modes (each size split-eye and plain: the panel'"'"'s own per eye, 1280x720, the computer'"'"'s own screens; its plain mode of the panel'"'"'s whole size stays), chooses its mode automatically until the person chooses one (the panel'"'"'s own size per eye, or the replicated screen'"'"'s), and keeps both per device (row 1034).' \
    --item 'The size at which such a screen'"'"'s picture is sent over its link is a setting of its own beside its mode (kde_output_device_v2 32, kde_output_configuration_v2 30): automatic is the picture'"'"'s own size, never above the panel the device declared; the desktop is never resized by the stream; each eye is fitted by one factor (row 1034, continuation 7'"'"'s stream).' \
    --item 'A size chosen for sending that the phone'"'"'s app cannot take is told through sparky-stereo-problems in ten languages; Display Settings'"'"' version 29 glasses switch reaches KWin, whose output management was advertised at 28 (row 1034).' \
    "$dsc" "$out"
for archive in kwin_6.7.4.orig.tar.xz kwin_6.7.4.orig.tar.xz.asc; do
    if [[ ! -f $out/$archive ]]; then
        cp "$input/$archive" "$out/"
    fi
done
