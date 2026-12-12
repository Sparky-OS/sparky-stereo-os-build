#!/bin/bash
# Copyright 2026 Daniel Campos Ramos, GPL-3.0-or-later
# Usage: next-source-4.sh PUBLISHED_3.dsc OUT
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../../repo" && pwd)
dsc=$(realpath "$1")
out=$(realpath -m "$2")
SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:-$(python3 "$repo/reproducible.py" epoch "$here/..")}
export SOURCE_DATE_EPOCH
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
[ "$(sed -n 's/^Version: //p' "$dsc")" = '0.4.8.1-1+stereo3d3+lc1' ]
mkdir -p "$(dirname "$out")"
work=$(mktemp -d "$(dirname "$out")/fraqtive-source-XXXXXX")
trap 'rm -rf "$work"' EXIT
dpkg-source --no-copy --skip-patches -x "$dsc" "$work/previous" >/dev/null
mkdir -p "$work/overlay/patches"
patches=$work/overlay/patches
cp "$here/../patches/0006-stereo-render-scale.patch" "$patches/08-stereo-render-scale.diff"
cp "$work/previous/debian/patches/series" "$patches/"
echo 08-stereo-render-scale.diff >>"$patches/series"
qt='(>= 6.11.2+dfsg-5+stereo3d27+lc1)'
python3 "$repo/lc-successor.py" --in-place --next 0.4.8.1-1+stereo3d4 --overlay "$work/overlay" --work "$work" \
    --depends ' qt6-base-dev,' " qt6-base-dev $qt," \
    --depends 'Depends: ${shlibs:Depends},' "Depends: \${shlibs:Depends}, libqt6gui6 $qt, libqt6openglwidgets6 $qt, libqt6waylandclient6 $qt," \
    --item 'Offer 150 and 200 percent per eye on Wayland. Keep the 3D view in its slot at every render resolution.' \
    "$dsc" "$out"
cp -n "$(dirname "$dsc")/fraqtive_0.4.8.1.orig.tar.gz" "$out/"
