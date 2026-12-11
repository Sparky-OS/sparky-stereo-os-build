#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/11. Copyright 2026 under the GNU GPL3 License.
# +16 (row 687): the published +15 and overlay-stereo3d16 (patch s16-0001, the colour intensity).
# Usage: prepare-source-16.sh INPUT_DIR OUT_DIR TOOLKIT
# INPUT_DIR holds the published +15+lc1 source closure (round r1208a's pool). TOOLKIT is sparky-os.
set -euo pipefail
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
here=$(cd "$(dirname "$0")" && pwd)
input=$(realpath "$1")
out=$(realpath -m "$2")
toolkit=$(realpath "$3")
SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:-$(python3 "$toolkit/repo/reproducible.py" epoch "$here")}
export SOURCE_DATE_EPOCH
python3 "$toolkit/repo/lc-successor.py" --in-place --reapply-patches --next 1.21.0-1+stereo3d16 \
    --source-date-epoch "$SOURCE_DATE_EPOCH" --overlay "$here/overlay-stereo3d16" \
    --item 'Say how intense an output'"'"'s colours are and let a client choose it (the colour intensity, 10000 as they are, which graphics drivers call digital vibrance): kde_output_device_v2 33, kde_output_configuration_v2 31 (row 687).' \
    "$input/plasma-wayland-protocols_1.21.0-1+stereo3d15+lc1.dsc" "$out"
# Keep the orig inputs beside the new .dsc so the result can be built directly.
for name in plasma-wayland-protocols_1.21.0.orig.tar.xz plasma-wayland-protocols_1.21.0.orig.tar.xz.asc; do
    if [ ! -e "$out/$name" ]; then
        cp "$input/$name" "$out/"
    fi
done
