#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# kwin 4:6.7.4-2+stereo3d78: the successor of the staged +77 (row 688, its continuation 1), for row 687
# (overlay-stereo3d78/). Daniel, 2026-11-18: what he missed: "digital vibrance"; every screen gets a colour
# intensity, a chroma scale in Oklab applied once in the output pass, in each eye alike (r687-0001 to r687-0005, the
# accepted probe of milestone 1, with its autotest); clients see and set it through kde_output_device_v2 33 and
# kde_output_configuration_v2 31 (r687-0006, the in-tree protocol copies); a DRM output offers it where OpenGL draws it
# and a stereo pair keeps one value (r687-0007); the iZ3D pair gets it on each eye (r687-0008); the store saves it at
# the protocol's step (r687-0009).
#   prepare-source-78.sh STAGED_77_DIR OUT     (SOURCE_DATE_EPOCH: the recipe commit's time)
# Run it where dpkg-source runs (the build image), never on a workstation's own dpkg.
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
toolkit=$(cd -- "$here/../.." && pwd)
input=$(realpath -e "${1:?the staged +77 source directory}")
out=$(realpath -m "${2:?output directory}")
stamp=${SOURCE_DATE_EPOCH:?use the recipe commit timestamp}
dsc="$input/kwin_6.7.4-2+stereo3d77+lc1.dsc"
printf '%s  %s\n' fe0742bb0575d1a08113668eb4dbc722132cc5554e4ffd1feae6c13ada269e45 "$dsc" | sha256sum --check
work=$(mktemp -d "${TMPDIR:-/tmp}/kwin-78.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base"
series=(r687-0001-outputs-a-colour-intensity-for-every-output.patch
        r687-0002-opengl-the-output-intensity-s-uniforms-in-one-place-and-its-autotest.patch
        r687-0003-autotests-compare-the-output-intensity-at-the-target-s-own-levels.patch
        r687-0004-opengl-a-grey-stays-exactly-as-it-is-under-the-output-intensity.patch
        r687-0005-autotests-the-output-intensity-at-12-bits-too.patch
        r687-0006-wayland-the-colour-intensity-in-kde-output-device-v2-33-and-kde-output.patch
        r687-0007-backends-drm-offer-the-colour-intensity-where-OpenGL-draws-the-output.patch
        r687-0008-opengl-the-iZ3D-pair-gets-the-colour-intensity-on-each-eye.patch
        r687-0009-outputconfigurationstore-save-the-colour-intensity-at-the-protocol-s-s.patch)
overlay="$work/overlay"
mkdir -p "$overlay/patches"
cp "$work/base/debian/patches/series" "$overlay/patches/series"
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
for name in "${series[@]}"; do
    grep -qx "$name" "$work/base/debian/patches/series" && { echo "+77 already carries $name" >&2; exit 1; }
    cp "$here/overlay-stereo3d78/patches/$name" "$overlay/patches/"
    printf '%s\n' "$name" >> "$overlay/patches/series"
    printf 'debian/patches/%s\n' "$name" >> "$overlay/sparky-provenance-files"
done
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches \
    --next 4:6.7.4-2+stereo3d78 --source-date-epoch "$stamp" --overlay "$overlay" \
    --item 'Every screen gets a colour intensity (Daniel, 2026-11-18, what he missed: "digital vibrance"): the chroma of everything it shows scaled in Oklab once in the output pass, 1 as it is, 0 grey, up to 2, lightness, hue and greys kept and the largest scale that fits held at the screen'"'"'s edge; in each eye of every 3D layout alike, the iZ3D pair included, never on the depth of picture and depth; the two outputs of a stereo pair keep one value (row 687).' \
    --item 'Clients see and set it through kde_output_device_v2 33 (capability and event color_intensity) and kde_output_configuration_v2 31 (set_color_intensity), offered on every output KWin draws with OpenGL; saved per screen in kwinoutputconfig.json at the protocol'"'"'s step (row 687).' \
    "$dsc" "$out"
for archive in kwin_6.7.4.orig.tar.xz kwin_6.7.4.orig.tar.xz.asc; do
    if [[ ! -f $out/$archive ]]; then
        cp "$input/$archive" "$out/"
    fi
done
