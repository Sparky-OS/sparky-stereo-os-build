#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
toolkit=$(cd -- "$here/../.." && pwd)
input=$(realpath -e "${1:?published +11 source directory}")
out=$(realpath -m "${2:?output directory}")
stamp=${SOURCE_DATE_EPOCH:?use the recipe commit timestamp}
dsc="$input/kpipewire_6.7.4-1+stereo3d11.dsc"
printf '%s  %s\n' 867f0137f2e6999af2c19c8caafbf784b6bd48dce07b7e5107f63c3f9ffab93f "$dsc" | sha256sum --strict --check
work=$(mktemp -d "${TMPDIR:-/tmp}/kpipewire-recording.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
dpkg-source --skip-patches -x "$dsc" "$work/base"
overlay="$work/overlay"
mkdir -p "$overlay/patches"
cp "$here/recording.patch" "$overlay/patches/"
cp "$work/base/debian/patches/series" "$overlay/patches/series"
printf '%s\n' recording.patch >> "$overlay/patches/series"
cp "$work/base/debian/sparky-provenance-files" "$overlay/"
printf '%s\n' debian/patches/recording.patch >> "$overlay/sparky-provenance-files"
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches \
    --next 6.7.4-1+stereo3d12 --source-date-epoch "$stamp" --overlay "$overlay" \
    --item 'Record desktop sound and microphone with FLAC, AAC or Opus and respect the compositor stereo layout (rows 192 and 773).' \
    "$dsc" "$out"
cp "$input/kpipewire_6.7.4.orig.tar.xz" "$out/"
