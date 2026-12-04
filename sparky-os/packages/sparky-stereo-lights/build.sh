#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/03
# Copyright 2026 under the GNU GPL2+ License
# Last update 2026/12/04 (0.2.1, queue row 602, continuation 3)
# A conventional debhelper source, made the edition's way: the authored source (SOURCE_DSC, or the committed recipe copied),
# lean.debian_prepare adds the Lean Code stages and the +lc1 entry, dpkg-buildpackage builds the source package, the three
# binaries and their HR companions, lean.release check-debs runs the gate and writes the build record.
# Two ways to run it:
#   in the build guest (tools/recipe-in-guest/recipe-in-guest.sh RECIPE_DIR WORK SOURCE_DIR DSC), which gives SOURCE_DSC,
#   BUILD_ROOT, OUT, LEAN_TOOLKIT and the link gate's SPARKY_LC_ARCHIVE_CONFIG and SPARKY_LC_SCRATCH: the gate's bubblewrap needs a
#   real kernel, and a confined container gives it none;
#   anywhere else with OUT and SOURCE_DATE_EPOCH set, from the recipe folder itself.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
TOOLKIT=${LEAN_TOOLKIT:-$(cd "$HERE/../.." && pwd)}
OUT=${OUT:?Set OUT to the workspace output directory}
VERSION=0.2.1
export SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:?the host passes the date of the recipe: build-provenance.sh}
export DEBEMAIL=Capitain_Jack@yahoo.com DEBFULLNAME="Daniel Ramos (Capitain Jack)"
mkdir -p "$OUT"
if [ -n "${BUILD_ROOT:-}" ]; then
	WORK=$BUILD_ROOT; mkdir -p "$WORK"
else
	WORK=$(mktemp -d "$OUT/.lights.XXXXXX"); trap 'rm -rf "$WORK"' EXIT
fi
SRC=$WORK/source   # not named package-version: dch renames a folder that is
if [ -n "${SOURCE_DSC:-}" ]; then
	dpkg-source -x "$SOURCE_DSC" "$SRC"
else
	python3 "$TOOLKIT/../tools/copy-recipe.py" "$HERE" "$SRC"
	python3 "$TOOLKIT/repo/reproducible.py" normalize "$SOURCE_DATE_EPOCH" "$SRC"
fi
(cd "$SRC" && PYTHONPATH="$TOOLKIT" python3 -m lean.debian_prepare . "$VERSION+lc1" --toolkit "$TOOLKIT")
(cd "$SRC" && PYTHONPATH="$TOOLKIT" dpkg-buildpackage -us -uc -sa -j"${JOBS:-4}" >"$WORK/build.log" 2>&1) || { cp "$WORK/build.log" "$OUT/build.log"; tail -60 "$WORK/build.log"; exit 1; }
cp "$WORK"/*.deb "$WORK"/*.dsc "$WORK"/*.tar.xz "$WORK"/*.buildinfo "$WORK"/*.changes "$OUT/"
cp "$WORK"/*.json "$OUT/" 2>/dev/null || true
cp "$WORK/build.log" "$OUT/build.log"
# the release gate: every archive and its HR companions carry a valid lc1 record, and the build record is written beside them
(cd "$OUT" && PYTHONPATH="$TOOLKIT" python3 -m lean.release check-debs ./*.deb)
