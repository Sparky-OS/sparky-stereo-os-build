#!/bin/bash
# Build a native Debian source closure and its Lean Code runtime archives.
set -euo pipefail
recipe=$(cd "$(dirname "$0")" && pwd)
toolkit=$(cd "$recipe/../.." && pwd)
output=${OUT:?Set OUT to the workspace output directory}
export SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:?The build driver passes the recipe date}
export DEBFULLNAME="Daniel Ramos (Capitain Jack)" DEBEMAIL=Capitain_Jack@yahoo.com
mkdir -p "$output"
work=$(mktemp -d "$output/.wallet-session.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
source_tree=$work/source
python3 "$toolkit/../tools/copy-recipe.py" "$recipe" "$source_tree"
version=$(dpkg-parsechangelog -l "$source_tree/debian/changelog" -S Version)
python3 "$toolkit/repo/reproducible.py" normalize "$SOURCE_DATE_EPOCH" "$source_tree"
(
    cd "$source_tree"
    export PYTHONPATH="$toolkit"
    python3 -m lean.debian_prepare . "$version+lc1"
    dpkg-buildpackage -us -uc -sa -j"${JOBS:-1}"
) >"$output/build.log" 2>&1 || { tail -70 "$output/build.log"; exit 1; }
cp "$work"/*.deb "$work"/*.dsc "$work"/*.tar.xz "$work"/*.buildinfo "$work"/*.changes "$work"/*.sparky-build.json "$output/"
(cd "$output" && PYTHONPATH="$toolkit" python3 -m lean.release check-debs ./*.deb)
