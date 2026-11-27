#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
toolkit=$(cd -- "$here/../.." && pwd)
input=$(realpath -e "${1:?round 933 source directory}")
out=$(realpath -m "${2:?output directory}")
stamp=${SOURCE_DATE_EPOCH:?use the recipe commit timestamp}
dsc="$input/kpipewire_6.7.4-1+stereo3d10.dsc"
printf '%s  %s\n' 67f8161e2285bbe7e56c4eb786077ed2d831c17cd0832aa41ef5dc6c29e0e092 "$dsc" | sha256sum --strict --check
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
# Preserve the public ABI. The private function changed in the accepted +11 fix.
symbols=libkpipewire6.symbols
sed 's/_ZN20PipeWireSourceStream19createFormatsParamsE15spa_pod_builder@Base 6.1.0/_ZN20PipeWireSourceStream19createFormatsParamsER10QByteArray@Base 6.7.4-1+stereo3d11/' \
    "$work/base/debian/$symbols" > "$overlay/$symbols"
for library in libkpipewire6 libkpipewirerecord6; do
    [[ ! -f "$here/$library.symbols" ]] || cp "$here/$library.symbols" "$overlay/"
done
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches \
    --next 6.7.4-1+stereo3d12 --source-date-epoch "$stamp" --overlay "$overlay" \
    --item 'Record desktop sound and microphone with FLAC, AAC or Opus and respect the compositor stereo layout (rows 192 and 773).' \
    "$dsc" "$out"
cp "$input/kpipewire_6.7.4.orig.tar.xz" "$out/"
