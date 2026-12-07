#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/07. Copyright 2026 under the GNU GPL3 License.
# Sparky Stereo OS: calligra 1:26.08.0+dfsg-1+stereo3d2+lc1, the successor of the published +stereo3d1+lc1 (queue row 1121).
# Debian testing replaced libpoppler162 with libpoppler166 (poppler 26.11.0-3) and rebuilt its calligra as the binNMU
# 1:26.08.0+dfsg-1+b2; the source is unchanged (calligra_26.08.0+dfsg-1, named by source.sha256), so this is the published
# source with one changelog entry, made by repo/lc-successor.py --in-place, and built against today's poppler.
# Usage: make-source-2.sh PUBLISHED.dsc NEW_OUTPUT_DIR IMAGE
#   PUBLISHED.dsc: calligra_26.08.0+dfsg-1+stereo3d1+lc1.dsc of the published tree (checked by its sum below), its
#   debian.tar.xz and orig tarball beside it. Build the result with release/build-from-lc-dsc.sh.
set -euo pipefail
recipe=$(cd -- "$(dirname -- "$0")" && pwd)
toolkit=$(cd "$recipe/../.." && pwd)
predecessor=$(realpath "${1:?the published calligra_26.08.0+dfsg-1+stereo3d1+lc1.dsc}")
output=$(realpath -m "${2:?new output directory}")
image=${3:?build image}
# the published source of round r1204b, by its sum: nothing else is a predecessor of this recipe
printf '%s  %s\n' 63159f3ee33d23ad6b9905e5a658c3f01600f28003d0b894591b0b8d7adccabb "$predecessor" | sha256sum --check --quiet
(cd "$(dirname "$predecessor")" && printf '%s  %s\n' 56e520d1871a4376f0c2a4796a0225a330d7975bc649a9631b160b2c45f4255c \
    calligra_26.08.0+dfsg.orig.tar.xz | sha256sum --check --quiet)
epoch=$(python3 "$toolkit/repo/reproducible.py" epoch "$recipe")
mkdir "$output"
name="${SPARKY_CONTAINER_PREFIX:-calligra}-calligra-source"
container_id=$(docker create --pull=never --ulimit core=1 --network none --cpus "${SPARKY_SOURCE_CPUS:-4}" --platform linux/amd64 \
  --name "$name" --user "$(id -u):$(id -g)" -e HOME=/tmp -e SOURCE_DATE_EPOCH="$epoch" \
  -e DEBFULLNAME="Daniel Ramos (Capitain Jack)" -e DEBEMAIL=Capitain_Jack@yahoo.com \
  -v "$(dirname "$predecessor")":/predecessor:ro -v "$toolkit":/toolkit:ro -v "$output":/out \
  "$image" python3 /toolkit/repo/lc-successor.py --in-place \
  --work /tmp --source-date-epoch "$epoch" --next 1:26.08.0+dfsg-1+stereo3d2 \
  --item "Rebuild against poppler 26.11 (libpoppler166): Debian testing replaced libpoppler162 and rebuilt its calligra of the same source as 1:26.08.0+dfsg-1+b2, so the published +stereo3d1 could not be installed any more (row 1121). No source change; the Words paper depth of +stereo3d1 is kept." \
  "/predecessor/$(basename "$predecessor")" /out)
trap 'docker rm "$name" >/dev/null' EXIT
if [[ -n ${SPARKY_CONTAINER_IDS:-} ]]; then printf '%s\n' "$container_id" >> "$SPARKY_CONTAINER_IDS"; fi
docker start -a "$name"
test "$(docker inspect -f '{{.State.ExitCode}}' "$name")" = 0
cp "$(dirname "$predecessor")"/calligra_26.08.0+dfsg.orig.tar.xz "$output/"
