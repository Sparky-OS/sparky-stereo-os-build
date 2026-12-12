#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/11/26. Copyright 2026 under the GNU GPL3 License.
# Usage: next-source-27.sh PREVIOUS_26.dsc OUT
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../repo" && pwd)
dsc=$(realpath "$1")
out=$(realpath -m "$2")
SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:-$(python3 "$repo/reproducible.py" epoch "$here")}
export SOURCE_DATE_EPOCH
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
[ "$(sed -n 's/^Version: //p' "$dsc")" = '6.11.2+dfsg-5+stereo3d26+lc1' ]
mkdir -p "$(dirname "$out")"
work=$(mktemp -d "$(dirname "$out")/qt6-base-source-XXXXXX")
trap 'rm -rf "$work"' EXIT
dpkg-source --no-copy --skip-patches -x "$dsc" "$work/previous" >/dev/null
mkdir -p "$work/overlay/patches"
python3 - "$work" <<'PY'
from pathlib import Path
import sys

work = Path(sys.argv[1])
previous = work / "previous/debian"
overlay = work / "overlay"
patch = "o749-0001.patch"
for name, prefix in (("patches/series", ""), ("sparky-provenance-files", "debian/patches/")):
    text = (previous / name).read_text()
    assert prefix + patch not in text.splitlines()
    (overlay / name).write_text(text.rstrip("\n") + "\n" + prefix + patch + "\n")
PY
cp "$here/patches/o749-0001.patch" "$work/overlay/patches/"
python3 "$repo/lc-successor.py" --in-place --next 6.11.2+dfsg-5+stereo3d27 --overlay "$work/overlay" --work "$work" \
    --item 'Scale the eye buffers of a stereo QOpenGLWidget on Wayland independently of its native child geometry.' \
    "$dsc" "$out"
name=qt6-base_6.11.2+dfsg.orig.tar.xz
if [ ! -e "$out/$name" ]; then
    cp "$(dirname "$dsc")/$name" "$out/"
fi
