#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/26. Copyright 2026 under the GNU GPL3 License.
# Sparky Stereo OS: marble 4:26.04.0-2+stereo3d10+lc1, the successor of +stereo3d9+lc1: a rebuild, no source change.
# marble-maps depends on qt6-webengine-private-abi at the exact version it was built against, and Debian testing's
# Qt WebEngine 6.14.1 provides 6.140.1 where the published build names 6.140.0: a new system cannot install marble-maps,
# and on an installed one apt keeps six Qt WebEngine packages back (its classic solver removes marble-maps instead).
# Debian rebuilt its own Marble the same way (4:26.04.0-2+b1). The published source gains one changelog entry, made by
# repo/lc-successor.py --in-place, and the build against today's archives gives the new dependency.
# Usage: make-source-10.sh PUBLISHED.dsc NEW_OUTPUT_DIR IMAGE
#   PUBLISHED.dsc: marble_26.04.0-2+stereo3d9+lc1.dsc of the published tree (checked by its sum below), its debian.tar.xz
#   and orig tarball beside it. Build the result with release/build-from-lc-dsc.sh, amd64 (the edition's only architecture
#   of Marble).
set -euo pipefail
recipe=$(cd -- "$(dirname -- "$0")" && pwd)
toolkit=$(cd "$recipe/../.." && pwd)
predecessor=$(realpath "${1:?the published marble_26.04.0-2+stereo3d9+lc1.dsc}")
output=$(realpath -m "${2:?new output directory}")
image=${3:?build image}
# the published source, by its sum: nothing else is a predecessor of this recipe
printf '%s  %s\n' 3ce3adce08acf7aea17ea6fd9e8aa093f4563123e593bd99005297f474660667 "$predecessor" | sha256sum --check --quiet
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
  --work /tmp --source-date-epoch "$epoch" --next 4:26.04.0-2+stereo3d10 \
  --item "No source change: rebuilt against Debian testing's Qt WebEngine 6.14.1, which provides qt6-webengine-private-abi (= 6.140.1); marble-maps of 4:26.04.0-2+stereo3d9+lc1 depends on (= 6.140.0), which no archive provides any more, so it could not be installed on a new system and held Qt WebEngine back on an installed one." \
  "/predecessor/$(basename "$predecessor")" /out)
trap 'docker rm "$name" >/dev/null' EXIT
if [[ -n ${SPARKY_CONTAINER_IDS:-} ]]; then printf '%s\n' "$container_id" >> "$SPARKY_CONTAINER_IDS"; fi
docker start -a "$name"
test "$(docker inspect -f '{{.State.ExitCode}}' "$name")" = 0
cp "$(dirname "$predecessor")"/marble_26.04.0.orig.tar.xz "$output/"
