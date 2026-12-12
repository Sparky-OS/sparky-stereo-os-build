#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Use Debian testing's original source files, verified against the signed index.
set -euo pipefail
[[ ${1:?source name} == extremetuxracer ]]
inputs=${2:?Debian source directory}
work=${3:?empty work directory}
toolkit=$(cd "$(dirname "$0")/../.." && pwd)
: "${SOURCE_DATE_EPOCH:?set from recipe commit}"
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
dsc="$inputs/extremetuxracer_0.8.4-2.dsc"
printf '%s  %s\n' 3ba0eda75af78232993eb25c49cc18164bea13e7ceb6bc333cef95499cba21f1 "$dsc" | sha256sum -c
mkdir -p "$work"
cd "$work"
cp "$inputs/extremetuxracer_0.8.4.orig.tar.xz" .
dpkg-source --skip-patches -x "$dsc" source
cd source
for patch in "$toolkit/packages/extremetuxracer/patches/"*.patch; do
    cp "$patch" debian/patches/
    basename "$patch" >>debian/patches/series
done
sed -i '/^Build-Depends:$/a\ libgl-dev, libglx-dev, libx11-dev, libkscreen-dev (>= 4:6.7.4-1+stereo3d12+lc1),\n libstereo-declare-dev (>= 1.12.2), qt6-base-dev,
 /extremetuxracer-data (>=/a\ kscreen, libkf6kcmutils-bin,' debian/control
PYTHONPATH="$toolkit" python3 -m lean.debian_prepare . 0.8.4-2+stereo3d3+lc1 --toolkit "$toolkit"
dpkg-source --before-build .
python3 "$toolkit/repo/reproducible.py" normalize-tree "$SOURCE_DATE_EPOCH" .
dpkg-buildpackage -S -d -nc -us -uc -sa
