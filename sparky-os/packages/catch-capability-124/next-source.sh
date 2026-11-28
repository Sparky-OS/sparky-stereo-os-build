#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# Usage: SOURCE=krdp|krdc next-source.sh BASE_DIR OUT; SOURCE_DATE_EPOCH is the recipe's date.
# KRdp: BASE_DIR holds the checksummed row 927 closure (krdp_6.7.4-1+stereo3d12).
# KRDC: BASE_DIR holds the checksummed row 124 presentation closure (krdc_26.04.0-1+stereo3d5+lc1).
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
toolkit=$(cd -- "$here/../.." && pwd)
base=$(realpath -e "${1:?Usage: next-source.sh BASE_DIR OUT}")
out=${2:?Usage: next-source.sh BASE_DIR OUT}
case "${SOURCE:?Set SOURCE to krdp or krdc}" in
    krdp)
        dsc="$base/krdp_6.7.4-1+stereo3d12.dsc"
        sha=0b73315babe846ba1ec14284d7b7a44cffc7953358779254f3be55151af90ceb
        # +13 and +14 are row 762's held stages; this successor of row 927's +12 takes the next free number.
        version=6.7.4-1+stereo3d15
        patches=("$here/krdp-capability-decoder.patch" "$toolkit/translations/krdp-order124g.po.patch")
        item='Tell the person, in ten languages through sparky-stereo-problems, when a paired headset refuses a Throw it cannot decode; keep the bare Throw name in the no-picture notice (row 124).'
        ;;
    krdc)
        dsc="$base/krdc_26.04.0-1+stereo3d5+lc1.dsc"
        sha=12290c2715281a92d8c5d39768a1dc8167ab28869490f4795ded71464dd0cb1d
        version=4:26.04.0-1+stereo3d6
        patches=("$here/krdc-order124g.patch" "$toolkit/translations/krdc-order124g.po.patch")
        item='Catch refuses a Throw the phone cannot decode and says why on both screens, the sentence whole and alike in both eyes; it keeps the screen on while it waits for, shows or tells a Throw; the status lines keep the bare Throw name (row 124).'
        ;;
    *) exit 2 ;;
esac
printf '%s  %s\n' "$sha" "$dsc" | sha256sum --strict --check
work=$(mktemp -d "${TMPDIR:-/tmp}/catch-capability-124.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base"
overlay="$work/overlay"
mkdir -p "$overlay/patches"
cp "$work/base/debian/patches/series" "$overlay/patches/series"
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
for patch in "${patches[@]}"; do
    filename=${patch##*/}
    cp "$patch" "$overlay/patches/"
    printf '%s\n' "$filename" >> "$overlay/patches/series"
    printf 'debian/patches/%s\n' "$filename" >> "$overlay/sparky-provenance-files"
done
if [[ "$SOURCE" == krdp ]]; then
    # The engine as a dependency, its catalogs at build time, its records cleared at removal, the messages.
    cp "$here/krdp-overlay/control" "$here/krdp-overlay/rules" "$here/krdp-overlay/krdp.postrm" "$overlay/"
    cp -r "$here/krdp-overlay/catch-capability-lang" "$overlay/"
    printf '%s\n' debian/krdp.postrm 'debian/catch-capability-lang/*' >> "$overlay/sparky-provenance-files"
fi
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches --next "$version" \
    --item "$item" \
    --overlay "$overlay" --source-date-epoch "${SOURCE_DATE_EPOCH:?Build clock is required}" \
    --work "$work" "$dsc" "$out"
