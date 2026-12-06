#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/11/26. Copyright 2026 under the GNU GPL3 License.
# Usage: prepare-source-15.sh INPUT_DIR OUT_DIR TOOLKIT
# INPUT_DIR holds the published +14+lc1 source closure (round r1204b's pool). TOOLKIT is sparky-os.
set -euo pipefail
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
here=$(cd "$(dirname "$0")" && pwd)
input=$(realpath "$1")
out=$(realpath -m "$2")
toolkit=$(realpath "$3")
SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:-$(python3 "$toolkit/repo/reproducible.py" epoch "$here")}
export SOURCE_DATE_EPOCH
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches --next 1.21.0-1+stereo3d15 \
    --source-date-epoch "$SOURCE_DATE_EPOCH" --overlay "$here/overlay-stereo3d15" \
    --item 'Send a screen'"'"'s picture at a size of its own over its link (the transmission size), and let the compositor choose a screen'"'"'s mode (automatic mode): kde_output_device_v2 32, kde_output_configuration_v2 30 (row 1034).' \
    "$input/plasma-wayland-protocols_1.21.0-1+stereo3d14+lc1.dsc" "$out"
# Keep the orig inputs beside the new .dsc so the result can be built directly.
for name in plasma-wayland-protocols_1.21.0.orig.tar.xz plasma-wayland-protocols_1.21.0.orig.tar.xz.asc; do
    if [ ! -e "$out/$name" ]; then
        cp "$input/$name" "$out/"
    fi
done
