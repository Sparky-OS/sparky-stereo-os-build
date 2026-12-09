#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# kwin 4:6.7.4-2+stereo3d76: the successor of the published +75 (round r1208a), for row 688 (overlay-stereo3d76/).
# Daniel, 2026-11-18: "the color profile, in our defaults, should always be the internal for the ones that declare it";
# "no, search for saved scripts/profiles and then left to kde". r688-0001 carries Xaver Hugl's upstream change (master
# 8de14844, merge request 10234), adapted: an output with no saved colour profile source whose EDID declares real
# colours starts on its built-in profile. r688-0002: a screen that declares none gets the profile a record of the
# hardware layer saved for it, or the person is offered it through the problems engine; then KDE's sRGB. r688-0003 is
# the test. The messages LOCAL10 to LOCAL16 join stereo-replica-lang, with their subjects in rules.
#   prepare-source-76.sh PUBLISHED_75_DIR OUT     (SOURCE_DATE_EPOCH: the recipe commit's time)
# Run it where dpkg-source runs (the build image), never on a workstation's own dpkg.
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
toolkit=$(cd -- "$here/../.." && pwd)
input=$(realpath -e "${1:?the published +75 source directory}")
out=$(realpath -m "${2:?output directory}")
stamp=${SOURCE_DATE_EPOCH:?use the recipe commit timestamp}
dsc="$input/kwin_6.7.4-2+stereo3d75+lc1.dsc"
printf '%s  %s\n' debebcd3053009b213d68db9e7891b7126276a95c189f6491c19dd31ddf367a5 "$dsc" | sha256sum --check
work=$(mktemp -d "${TMPDIR:-/tmp}/kwin-76.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base"
series=(r688-0001-outputconfigurationstore-default-to-the-built-in-color-profile.patch
        r688-0002-outputconfigurationstore-a-screen-that-declares-no-colours-gets-a-saved-profile.patch
        r688-0003-autotests-the-first-colour-profile-of-an-output.patch)
overlay="$work/overlay"
mkdir -p "$overlay/patches"
cp "$work/base/debian/patches/series" "$overlay/patches/series"
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
cp -r "$here/overlay-stereo3d76/stereo-replica-lang" "$overlay/"
cp "$here/overlay-stereo3d76/rules" "$overlay/rules"
for name in "${series[@]}"; do
    grep -qx "$name" "$work/base/debian/patches/series" && { echo "+75 already carries $name" >&2; exit 1; }
    cp "$here/overlay-stereo3d76/patches/$name" "$overlay/patches/"
    printf '%s\n' "$name" >> "$overlay/patches/series"
    printf 'debian/patches/%s\n' "$name" >> "$overlay/sparky-provenance-files"
done
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches \
    --next 4:6.7.4-2+stereo3d76 --source-date-epoch "$stamp" --overlay "$overlay" \
    --item 'A screen whose EDID declares real colours starts on its built-in colour profile, as Daniel decided on 2026-11-18: Xaver Hugl'"'"'s upstream change (master 8de14844), adapted so that only an output without a saved colour profile source is set, only declared colours count (not the sRGB flag'"'"'s stand-in primaries), and software rendering is included (row 688).' \
    --item 'A screen that declares no colours gets the colour profile the edition saved for it, a record of the hardware layer (sparky-stereo-hardware/display-profiles), before KDE'"'"'s sRGB; a profile that needs the person is offered through the problems engine with a Get the profile button, and a saved file that cannot be used is told there (row 688).' \
    "$dsc" "$out"
for archive in kwin_6.7.4.orig.tar.xz kwin_6.7.4.orig.tar.xz.asc; do
    if [[ ! -f $out/$archive ]]; then
        cp "$input/$archive" "$out/"
    fi
done
