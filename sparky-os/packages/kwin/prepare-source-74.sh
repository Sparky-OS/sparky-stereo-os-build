#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# kwin 4:6.7.4-2+stereo3d74: the successor of row 1034's staged +73, for rows 642 and 1105 (window-inside-screen/).
# A window that resizes itself (a player growing to its film's size) is centred on where it stood and kept where the
# person can reach it, as upstream KWin does since 6.8: Vlad Zahorodnii's 18b044c2 and 1073df28 with the upstream
# commits they stand on and upstream's two test fixes made for them, carried as upstream's own patches (s74-0001..0024),
# three Plasma/6.7 fixes on the same files (s74-0025..0027), the edition's own size request of +stereo3d49 put back over
# upstream's new gate (s74-0028), and our own test acknowledging the configure it follows (s74-0029).
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
toolkit=$(cd -- "$here/../.." && pwd)
input=$(realpath -e "${1:?the staged +73 source directory}")
out=$(realpath -m "${2:?output directory}")
stamp=${SOURCE_DATE_EPOCH:?use the recipe commit timestamp}
dsc="$input/kwin_6.7.4-2+stereo3d73+lc1.dsc"
printf '%s  %s\n' 6edd0af6efa89dfc00c049da1454c4f3447154daba63e1b73cffb3162ca8441c "$dsc" | sha256sum --check
work=$(mktemp -d "${TMPDIR:-/tmp}/kwin-74.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base"
mapfile -t series < "$here/window-inside-screen/series"
[ "${#series[@]}" -eq 29 ] || { echo "window-inside-screen/series lists ${#series[@]} patches, not 29" >&2; exit 1; }
# the +stereo3d49 change the carried commits are applied over, and the popup border acd1262777 would remove
grep -qx 's49-0001-xdgshellwindow-A-configure-that-changes-only-states.patch' "$work/base/debian/patches/series"
grep -qx 's49-0002-autotests-A-client-that-resizes-itself-keeps-its-s.patch' "$work/base/debian/patches/series"
grep -qx 's44-0001-scene-Keep-popups-off-the-edges-of-an-output-that.patch' "$work/base/debian/patches/series"
overlay="$work/overlay"
mkdir -p "$overlay/patches"
cp "$work/base/debian/patches/series" "$overlay/patches/series"
for name in "${series[@]}"; do
    grep -qx "$name" "$work/base/debian/patches/series" && { echo "+73 already carries $name" >&2; exit 1; }
    cp "$here/window-inside-screen/$name" "$overlay/patches/"
    printf '%s\n' "$name" >> "$overlay/patches/series"
done
# ORDER 451: the copyright file names our own patches only; a carried upstream commit stays its author's (s74-0001..0027)
cp -r "$work/base/debian/patches/." "$work/prov-patches"
cp "$overlay/patches/"*.patch "$work/prov-patches/"
mkdir -p "$work/prov/debian"
mv "$work/prov-patches" "$work/prov/debian/patches"
python3 "$toolkit/repo/provenance-files.py" "$work/prov" 's74-????-*.patch' > "$work/provenance.txt"
cat "$work/provenance.txt"
[ "$(grep -c '^ours ' "$work/provenance.txt")" -eq 2 ] && grep -q '^ours   s74-0028-' "$work/provenance.txt" && grep -q '^ours   s74-0029-' "$work/provenance.txt"
[ "$(grep -c '^left out ' "$work/provenance.txt")" -eq 27 ]
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
grep '^ours ' "$work/provenance.txt" | awk '{print "debian/patches/" $2}' >> "$overlay/sparky-provenance-files"
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches \
    --next 4:6.7.4-2+stereo3d74 --source-date-epoch "$stamp" --overlay "$overlay" \
    --item 'A window that resizes itself by its own choice (a player growing to its film'"'"'s size) grows about its centre and is kept where the person can reach it, instead of growing from its top-left corner past the screen'"'"'s right and bottom edges: Vlad Zahorodnii'"'"'s 18b044c2 and 1073df28 of KWin 6.8, carried as upstream'"'"'s own commits with the twenty they stand on and upstream'"'"'s two test fixes made for them (rows 642 and 1105).' \
    --item 'Three fixes of KWin'"'"'s Plasma/6.7 branch on the same files: a window above the screen is pulled back by a quarter of the screen'"'"'s height (17b4440514), a crash in CustomTile::moveByPixels (706e4892c6), and flatpak programs with a wrong app ID (b0474eae4c).' \
    --item 'A window that resizes itself while a configure that only changes its states waits keeps its size, as in +stereo3d49, now over upstream'"'"'s new geometry code (s74-0028); the input method test acknowledges the configures it follows (s74-0029).' \
    "$dsc" "$out"
for archive in kwin_6.7.4.orig.tar.xz kwin_6.7.4.orig.tar.xz.asc; do
    if [[ ! -f $out/$archive ]]; then
        cp "$input/$archive" "$out/"
    fi
done
