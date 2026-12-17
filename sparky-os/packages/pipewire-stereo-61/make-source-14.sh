#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/17. Copyright 2026 under the GNU GPL3 License.
# Sparky Stereo OS: pipewire 1.6.12-1+stereo3d14+lc1, the successor of the published +stereo3d13+lc1 (queue row 1258).
# Debian testing replaced libcamera0.7 with libcamera0.8 (libcamera 0.8.0-4) and rebuilt its pipewire of the same source as
# the binNMU 1.6.12-1+b1; the source is unchanged (pipewire_1.6.12-1, named by source.sha256), so this is the published
# source with one changelog entry, made by repo/lc-successor.py --in-place, and built against today's libcamera, as
# calligra's make-source-2.sh was for poppler (row 1121). The published libspa-0.2-libcamera names libcamera0.7, which no
# archive carries any more: an installed one keeps working, a new installation (an image) cannot install it.
# versions.sh stays the recipe's own generation (+stereo3d13); the recipe's next generation of its own is +stereo3d15.
# Usage: make-source-14.sh PUBLISHED.dsc NEW_OUTPUT_DIR IMAGE
#   PUBLISHED.dsc: pipewire_1.6.12-1+stereo3d13+lc1.dsc of the published tree (checked by its sum below), its
#   debian.tar.xz and orig tarball beside it. Build the result with release/build-from-lc-dsc.sh, amd64 and i386 (the
#   i386 twins come from the same .dsc, as build-i386.sh does), then ../pipewire-bluez5-codec-aac/build.sh 1.6.12
#   1.6.12-1+stereo3d14+lc1 with PIPEWIRE_DIR, since the codec pins libspa-0.2-bluetooth exactly.
set -euo pipefail
recipe=$(cd -- "$(dirname -- "$0")" && pwd)
toolkit=$(cd "$recipe/../.." && pwd)
predecessor=$(realpath "${1:?the published pipewire_1.6.12-1+stereo3d13+lc1.dsc}")
output=$(realpath -m "${2:?new output directory}")
image=${3:?build image}
# the published source of round r1214a, by its sum: nothing else is a predecessor of this recipe
printf '%s  %s\n' eb2499fe91c69347c43307855b5d7e08e88b4dd6866b9d8aeba7feab9e7616d7 "$predecessor" | sha256sum --check --quiet
(cd "$(dirname "$predecessor")" && printf '%s  %s\n' e6d93bbed347c5e341992cc1066b02fddd47965f9ccf121b52b718f2c31df0ad \
    pipewire_1.6.12.orig.tar.gz | sha256sum --check --quiet)
epoch=$(python3 "$toolkit/repo/reproducible.py" epoch "$recipe")
mkdir "$output"
name="${SPARKY_CONTAINER_PREFIX:-pipewire}-pipewire-source"
container_id=$(docker create --pull=never --ulimit core=1 --network none --cpus "${SPARKY_SOURCE_CPUS:-1}" --platform linux/amd64 \
  --name "$name" --user "$(id -u):$(id -g)" -e HOME=/tmp -e SOURCE_DATE_EPOCH="$epoch" \
  -e DEBFULLNAME="Daniel Ramos (Capitain Jack)" -e DEBEMAIL=Capitain_Jack@yahoo.com \
  -v "$(dirname "$predecessor")":/predecessor:ro -v "$toolkit":/toolkit:ro -v "$output":/out \
  "$image" python3 /toolkit/repo/lc-successor.py --in-place \
  --work /tmp --source-date-epoch "$epoch" --next 1.6.12-1+stereo3d14 \
  --item "Rebuild against libcamera 0.8 (libcamera0.8): Debian testing replaced libcamera0.7 and rebuilt its pipewire of the same source as 1.6.12-1+b1, so the published +stereo3d13's libspa-0.2-libcamera could not be installed on a new system any more (queue row 1258). No source change; the camera work of +stereo3d13 (queue row 682) is kept." \
  "/predecessor/$(basename "$predecessor")" /out)
trap 'docker rm "$name" >/dev/null' EXIT
if [[ -n ${SPARKY_CONTAINER_IDS:-} ]]; then printf '%s\n' "$container_id" >> "$SPARKY_CONTAINER_IDS"; fi
docker start -a "$name"
test "$(docker inspect -f '{{.State.ExitCode}}' "$name")" = 0
cp "$(dirname "$predecessor")"/pipewire_1.6.12.orig.tar.gz "$output/"
