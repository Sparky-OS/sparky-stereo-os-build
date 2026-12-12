#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# Run inside the package build container with the exact Debian source inputs.
set -euo pipefail

source_name=${1:?source name}
inputs=${2:?unmodified Debian input directory}
work=${3:?empty source work directory}
toolkit=$(cd "$(dirname "$0")/../.." && pwd)
: "${SOURCE_DATE_EPOCH:?set from the build recipe}"
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com

case "$source_name" in
    libkdegames)
        dsc_sha=eee4a75b022d38a805005319ec5fc4a709162608dbabba85b7d8e7061fd00eff
        ;;
    kmahjongg)
        dsc_sha=0c70222339e41c8d43cb054696417e008cae80946371e1cf5553f959cdc45d4b
        ;;
    *) printf 'Unknown source %s\n' "$source_name" >&2; exit 2 ;;
esac

base=26.08.3-1
dsc="$inputs/${source_name}_${base}.dsc"
printf '%s  %s\n' "$dsc_sha" "$dsc" | sha256sum -c
mkdir -p "$work"
cd "$work"
cp "$inputs/${source_name}_26.08.3.orig.tar.xz" .
cp "$inputs/${source_name}_26.08.3.orig.tar.xz.asc" .
dpkg-source --skip-patches -x "$dsc" source
cd source
mkdir -p debian/patches
for patch in "$toolkit/packages/$source_name/patches/"*.patch; do
    cp "$patch" debian/patches/
    basename "$patch" >> debian/patches/series
done

if [[ "$source_name" == kmahjongg ]]; then
    cp "$toolkit/translations/kmahjongg-stacked-depth.po.patch" debian/patches/
    printf '%s\n' kmahjongg-stacked-depth.po.patch >> debian/patches/series
    python3 - <<'PY'
from pathlib import Path

path = Path("debian/control")
data = path.read_text()
old = "               libkdegames6-dev (>= 4:6.0.0~),"
assert data.count(old) == 1
data = data.replace(old, """               libkdegames6-dev (>= 4:26.08.3-1+stereo3d1+lc1),
               libkscreen-dev (>= 4:6.7.4-1+stereo3d12+lc1),
               libstereo-declare-dev (>= 1.12.2),
               libwayland-bin,
               libwayland-dev,
               pkgconf,
               qt6-base-private-dev,
               wayland-protocols,""")
path.write_text(data)
PY
else
    cat "$toolkit/packages/libkdegames/packaging/stereo.symbols" >> debian/libkdegames6-6.symbols
fi

PYTHONPATH="$toolkit" python3 -m lean.debian_prepare . "4:$base+stereo3d2+lc1" --toolkit "$toolkit"
dpkg-source --before-build .
if [[ "$source_name" == kmahjongg ]]; then
    for lang in de es fr ja ko pl pt_BR zh_CN zh_TW; do
        msgfmt --check "po/$lang/kmahjongg.po" -o /dev/null
    done
fi
python3 "$toolkit/repo/reproducible.py" normalize-tree "$SOURCE_DATE_EPOCH" .
dpkg-buildpackage -S -d -nc -us -uc
