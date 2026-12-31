#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/30. Copyright 2026 under the GNU GPL3 License.
# Sparky Stereo OS: marble 4:26.04.0-2+stereo3d11+lc1, the successor of +stereo3d10+lc1: a rebuild, no source change.
# The published source gains one changelog entry, made by repo/lc-successor.py --in-place, and carries this tree's Lean Code
# toolkit; its build record names a commit of the published packaging tree.
# Usage: make-source-11.sh PUBLISHED.dsc NEW_OUTPUT_DIR IMAGE
#   PUBLISHED.dsc: marble_26.04.0-2+stereo3d10+lc1.dsc of the published tree (checked by its sum below), its debian.tar.xz
#   and orig tarball beside it. Build the result with release/build-from-lc-dsc.sh, amd64 (the edition's only architecture
#   of Marble).
set -euo pipefail
recipe=$(cd -- "$(dirname -- "$0")" && pwd)
toolkit=$(cd "$recipe/../.." && pwd)
predecessor=$(realpath "${1:?the published marble_26.04.0-2+stereo3d10+lc1.dsc}")
output=$(realpath -m "${2:?new output directory}")
image=${3:?build image}
# the published source, by its sum: nothing else is a predecessor of this recipe
printf '%s  %s\n' 4da2efe53e515fc7a23a17c31ad371ccf21e3aa0dc265cbc8025346f6b39a7fb "$predecessor" | sha256sum --check --quiet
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
  --work /tmp --source-date-epoch "$epoch" --next 4:26.04.0-2+stereo3d11 \
  --item "No source change: built again from the edition's published packaging tree, which its build record names." \
  "/predecessor/$(basename "$predecessor")" /out)
trap 'docker rm "$name" >/dev/null' EXIT
if [[ -n ${SPARKY_CONTAINER_IDS:-} ]]; then printf '%s\n' "$container_id" >> "$SPARKY_CONTAINER_IDS"; fi
docker start -a "$name"
test "$(docker inspect -f '{{.State.ExitCode}}' "$name")" = 0
cp "$(dirname "$predecessor")"/marble_26.04.0.orig.tar.xz "$output/"
