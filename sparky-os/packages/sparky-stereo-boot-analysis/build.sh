#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
toolkit=$(cd "$here/../.." && pwd)
out=${OUT:?Set OUT to the workspace output directory}
export DEBEMAIL=Capitain_Jack@yahoo.com DEBFULLNAME="Daniel Ramos (Capitain Jack)"
export SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:?Set SOURCE_DATE_EPOCH from the committed source}
mkdir -p "$out"
work=$(mktemp -d "$out/.boot-analysis.XXXXXX")
source=$work/source
python3 "$toolkit/../tools/copy-recipe.py" "$here" "$source"
python3 "$toolkit/repo/reproducible.py" normalize "$SOURCE_DATE_EPOCH" "$source"
(
    cd "$source"
    export PYTHONPATH="$toolkit"
    python3 -m lean.debian_prepare . 0.1.0+lc1 --build-dependency sparky-stereo-problems
    dpkg-buildpackage -us -uc -sa -j"${JOBS:-4}"
) >"$out/build.log" 2>&1 || { tail -50 "$out/build.log"; exit 1; }
find "$work" -maxdepth 1 -type f -exec cp -t "$out" {} +
(cd "$out" && PYTHONPATH="$toolkit" python3 -m lean.release check-debs ./*.deb)
