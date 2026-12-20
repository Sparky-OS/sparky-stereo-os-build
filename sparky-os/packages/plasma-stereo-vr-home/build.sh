#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/05. Copyright 2026 under the GNU GPL3 License.
# plasma-stereo-vr-home (queue row 1092), a conventional debhelper source made the edition's way, as sparky-stereo-camera's
# build.sh: the committed recipe is copied, lean.debian_prepare adds the Lean Code stages and the +lc1 entry,
# dpkg-buildpackage builds the source package, the runtime archive and its HR companion. The home is built against the
# KWin the edition installs, +stereo3d82 (0.2.0 was built against +stereo3d71), which is staged and not published yet: KWIN
# names the folder of its packages, checked by kwin-82.sha256, installed in the build image before the build dependencies
# and given to the link gate as siblings.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
TOOLKIT=$(cd "$HERE/../.." && pwd)
OUT=${OUT:?Set OUT to the workspace output directory}
VERSION=0.2.3
KWIN_VERSION=4:6.7.4-2+stereo3d82+lc1
export SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:?the host passes the date of the recipe: build-provenance.sh}
export DEBEMAIL=Capitain_Jack@yahoo.com DEBFULLNAME="Daniel Ramos (Capitain Jack)"
mkdir -p "$OUT"
: "${KWIN:?the staged KWin +stereo3d82 packages, installed before the build dependencies}"
(cd "$KWIN" && sha256sum --check --quiet "$HERE/kwin-82.sha256")
inherited_siblings=${SPARKY_LC_SIBLINGS_FILE:-}
export SPARKY_LC_SIBLINGS_FILE="$OUT/kwin-siblings.txt"
: >"$SPARKY_LC_SIBLINGS_FILE"
while read -r sum filename; do
    realpath "$KWIN/$filename" >>"$SPARKY_LC_SIBLINGS_FILE"
done <"$HERE/kwin-82.sha256"
if [ -n "$inherited_siblings" ]; then
    sort -u "$inherited_siblings" "$SPARKY_LC_SIBLINGS_FILE" -o "$SPARKY_LC_SIBLINGS_FILE"
fi
for package in kwin-common kwin-dev libkwin6; do
    test "$(dpkg-query -W -f='${Version}' "$package")" = "$KWIN_VERSION"
done
WORK=$(mktemp -d "$OUT/.home.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
SRC=$WORK/source   # not named package-version: dch renames a folder that is
python3 "$TOOLKIT/../tools/copy-recipe.py" "$HERE" "$SRC"
python3 "$TOOLKIT/repo/reproducible.py" normalize "$SOURCE_DATE_EPOCH" "$SRC"
(cd "$SRC" && PYTHONPATH="$TOOLKIT" python3 -m lean.debian_prepare . "$VERSION+lc1" --build-dependency sparky-stereo-problems)
(cd "$SRC" && PYTHONPATH="$TOOLKIT" dpkg-buildpackage -us -uc -sa -j"${JOBS:-4}" >"$WORK/build.log" 2>&1) || { cp "$WORK/build.log" "$OUT/build.log"; tail -40 "$WORK/build.log"; exit 1; }
cp "$WORK"/*.deb "$WORK"/*.dsc "$WORK"/*.tar.xz "$WORK"/*.buildinfo "$WORK"/*.changes "$WORK"/*.json "$OUT/" 2>/dev/null || true
cp "$WORK/build.log" "$OUT/build.log"
# the release gate: every archive and its HR companions carry a valid lc1 record, and the build record is written beside them
(cd "$OUT" && PYTHONPATH="$TOOLKIT" python3 -m lean.release check-debs ./*.deb)
