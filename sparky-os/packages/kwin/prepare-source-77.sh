#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# kwin 4:6.7.4-2+stereo3d77: the successor of the staged +76 (row 688, its accepted milestone 1), for row 688's
# continuation 1 (overlay-stereo3d77/). Only the notice's sentence LOCAL11 changes, in the ten languages: "getting it
# needs you: Get the profile starts it." read badly; it says now "but you have to fetch it: press Get the profile to
# start.", each translation naming the button exactly as LOCAL12 does. No patch and no code change.
#   prepare-source-77.sh STAGED_76_DIR OUT     (SOURCE_DATE_EPOCH: the recipe commit's time)
# Run it where dpkg-source runs (the build image), never on a workstation's own dpkg.
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
toolkit=$(cd -- "$here/../.." && pwd)
input=$(realpath -e "${1:?the staged +76 source directory}")
out=$(realpath -m "${2:?output directory}")
stamp=${SOURCE_DATE_EPOCH:?use the recipe commit timestamp}
dsc="$input/kwin_6.7.4-2+stereo3d76+lc1.dsc"
printf '%s  %s\n' 4609afb9ed3a1532520a84d9a3e88d37ee121f4b2046a926f95a298d7cccdf97 "$dsc" | sha256sum --check
work=$(mktemp -d "${TMPDIR:-/tmp}/kwin-77.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
overlay="$work/overlay"
mkdir -p "$overlay"
cp -r "$here/overlay-stereo3d77/stereo-replica-lang" "$overlay/"
python3 "$toolkit/repo/lc-successor.py" --in-place \
    --next 4:6.7.4-2+stereo3d77 --source-date-epoch "$stamp" --overlay "$overlay" \
    --item 'The notice for a screen whose measured colour profile the person has to fetch says it plainly, in the ten languages: "A colour profile measured for this screen is known, but you have to fetch it: press Get the profile to start." (row 688).' \
    "$dsc" "$out"
for archive in kwin_6.7.4.orig.tar.xz kwin_6.7.4.orig.tar.xz.asc; do
    if [[ ! -f $out/$archive ]]; then
        cp "$input/$archive" "$out/"
    fi
done
