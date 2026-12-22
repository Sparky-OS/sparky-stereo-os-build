#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/22. Copyright 2026 under the GNU GPL3 License.
# Sparky Stereo OS: marble 4:26.04.0-2+stereo3d7+lc1, the successor of the published +stereo3d6+lc1 (queue row 1323).
# Debian testing moved qt6-webengine from 6.11.2 to 6.140.0+dfsg-1, so qt6-webengine-private-abi (= 6.11.2), which the
# published marble-maps Depends on, is provided by nothing any more: marble-maps cannot be installed on a new system, and
# on an installed one it holds back Qt WebEngine and all of Debian's abseil 20260817 rebuilds (re2, Arrow, ONNX Runtime,
# Konqueror). The source is unchanged, so this is the published source with one changelog entry, made by
# repo/lc-successor.py --in-place and built against today's archives, as PipeWire's make-source-14.sh was for libcamera.
# Usage: make-source-7.sh PUBLISHED.dsc NEW_OUTPUT_DIR IMAGE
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
name="${SPARKY_CONTAINER_PREFIX:-marble}-marble-source"
container_id=$(docker create --pull=never --ulimit core=1 --network none --cpus "${SPARKY_SOURCE_CPUS:-1}" --platform linux/amd64 \
  --name "$name" --user "$(id -u):$(id -g)" -e HOME=/tmp -e SOURCE_DATE_EPOCH="$epoch" \
  -e DEBFULLNAME="Daniel Ramos (Capitain Jack)" -e DEBEMAIL=Capitain_Jack@yahoo.com \
  -v "$(dirname "$predecessor")":/predecessor:ro -v "$toolkit":/toolkit:ro -v "$output":/out \
  "$image" python3 /toolkit/repo/lc-successor.py --in-place \
  --work /tmp --source-date-epoch "$epoch" --next 4:26.04.0-2+stereo3d7 \
  --item "No source change: rebuilt against Debian testing's Qt WebEngine 6.140.0+dfsg-1; the published 4:26.04.0-2+stereo3d6+lc1's marble-maps depends on qt6-webengine-private-abi (= 6.11.2), which no archive provides any more (queue row 1323). The Qt Quick item's stereo globe of +stereo3d6 (queue row 818) is kept." \
  "/predecessor/$(basename "$predecessor")" /out)
trap 'docker rm "$name" >/dev/null' EXIT
if [[ -n ${SPARKY_CONTAINER_IDS:-} ]]; then printf '%s\n' "$container_id" >> "$SPARKY_CONTAINER_IDS"; fi
docker start -a "$name"
test "$(docker inspect -f '{{.State.ExitCode}}' "$name")" = 0
cp "$(dirname "$predecessor")"/marble_26.04.0.orig.tar.xz "$output/"
