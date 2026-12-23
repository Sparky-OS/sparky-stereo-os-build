#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/22. Copyright 2026 under the GNU GPL3 License.
# Sparky Stereo OS: marble 4:26.04.0-2+stereo3d9+lc1, the successor of the published +stereo3d6+lc1 (queue row 1323).
# +stereo3d7 was the same rebuild without the catalogues, and +stereo3d8 had the text of Marble Maps' button in Marble's
# catalogue (marble) instead of the one Marble Maps reads (marble-maps, src/apps/marble-maps/main.cpp), so it was English in
# every language; neither was published and this one takes their place.
# Debian testing moved qt6-webengine from 6.11.2 to 6.140.0+dfsg-1, so qt6-webengine-private-abi (= 6.11.2), which the
# published marble-maps Depends on, is provided by nothing any more: marble-maps cannot be installed on a new system, and
# on an installed one it holds back Qt WebEngine and all of Debian's abseil 20260817 rebuilds (re2, Arrow, ONNX Runtime,
# Konqueror). The program's code is unchanged: this is the published source with one changelog entry, made by
# repo/lc-successor.py --in-place and built against today's archives, as PipeWire's make-source-14.sh was for libcamera.
# One patch joins the end of its series: ../../translations/marble-order46c-catalogues.patch (ORDER 46c, 20 November 2026), the
# four 3D sentences in nine languages. packages/catalogue-rebuilds named it for a +stereo3d5 that was never built; the +stereo3d5
# of row 1159 and the +stereo3d6 of row 818 were made from the published source, whose series never had it, so every published
# Marble shows those sentences in English.
# Usage: make-source-9.sh PUBLISHED.dsc NEW_OUTPUT_DIR IMAGE
#   PUBLISHED.dsc: marble_26.04.0-2+stereo3d6+lc1.dsc of the published tree (checked by its sum below), its debian.tar.xz
#   and orig tarball beside it. Build the result with release/build-from-lc-dsc.sh, amd64 (the edition's only architecture
#   of Marble).
set -euo pipefail
recipe=$(cd -- "$(dirname -- "$0")" && pwd)
toolkit=$(cd "$recipe/../.." && pwd)
predecessor=$(realpath "${1:?the published marble_26.04.0-2+stereo3d6+lc1.dsc}")
output=$(realpath -m "${2:?new output directory}")
image=${3:?build image}
# the published source of round r1215a, by its sum: nothing else is a predecessor of this recipe
printf '%s  %s\n' 4dfabc7aae903694c70394fc307f5bf7ae805531db242d3cc7f3cde060fc0242 "$predecessor" | sha256sum --check --quiet
(cd "$(dirname "$predecessor")" && printf '%s  %s\n' 4b0aef4a08a41647d82c2b50198252e8e332fb7880f614ce6c5561eb073c9822 \
    marble_26.04.0.orig.tar.xz | sha256sum --check --quiet)
epoch=$(python3 "$toolkit/repo/reproducible.py" epoch "$recipe")
mkdir "$output"
# the overlay: the published series with the catalogue patch at its end
overlay=$(mktemp -d "${TMPDIR:-/var/tmp}/marble-overlay-XXXXXX")
trap 'rm -rf "$overlay"' EXIT
mkdir "$overlay/patches"
tar -xJOf "${predecessor%.dsc}.debian.tar.xz" debian/patches/series > "$overlay/patches/series"
if grep -q order46c "$overlay/patches/series"; then echo "the published series already has the catalogue patch" >&2; exit 1; fi
cp "$toolkit/translations/marble-order46c-catalogues.patch" "$overlay/patches/"
echo marble-order46c-catalogues.patch >> "$overlay/patches/series"
chmod -R a+rX "$overlay"
name="${SPARKY_CONTAINER_PREFIX:-marble}-marble-source"
container_id=$(docker create --pull=never --ulimit core=1 --network none --cpus "${SPARKY_SOURCE_CPUS:-1}" --platform linux/amd64 \
  --name "$name" --user "$(id -u):$(id -g)" -e HOME=/tmp -e SOURCE_DATE_EPOCH="$epoch" \
  -e DEBFULLNAME="Daniel Ramos (Capitain Jack)" -e DEBEMAIL=Capitain_Jack@yahoo.com \
  -v "$(dirname "$predecessor")":/predecessor:ro -v "$toolkit":/toolkit:ro -v "$output":/out -v "$overlay":/overlay:ro \
  "$image" python3 /toolkit/repo/lc-successor.py --in-place --overlay /overlay \
  --work /tmp --source-date-epoch "$epoch" --next 4:26.04.0-2+stereo3d9 \
  --item "Rebuilt against Debian testing's Qt WebEngine 6.140.0+dfsg-1; the published 4:26.04.0-2+stereo3d6+lc1's marble-maps depends on qt6-webengine-private-abi (= 6.11.2), which no archive provides any more (queue row 1323). The Qt Quick item's stereo globe of +stereo3d6 (queue row 818) is kept." \
  --item "The four sentences of the 3D globe (Marble: Stereo &3D and its status line; Marble Maps: the Stereo 3D button and its two tooltips) in German, Spanish, French, Japanese, Korean, Polish, Brazilian Portuguese and both Chinese (debian/patches/marble-order46c-catalogues.patch, ORDER 46c): the patch was written on 20 November 2026 and no source carried it, so they were in English in every published version. Each is in the catalogue its own program reads: the button's text is in marble-maps. No code changed." \
  "/predecessor/$(basename "$predecessor")" /out)
trap 'docker rm "$name" >/dev/null; rm -rf "$overlay"' EXIT
if [[ -n ${SPARKY_CONTAINER_IDS:-} ]]; then printf '%s\n' "$container_id" >> "$SPARKY_CONTAINER_IDS"; fi
docker start -a "$name"
test "$(docker inspect -f '{{.State.ExitCode}}' "$name")" = 0
cp "$(dirname "$predecessor")"/marble_26.04.0.orig.tar.xz "$output/"
