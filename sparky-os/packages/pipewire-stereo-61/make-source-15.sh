#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/29. Copyright 2026 under the GNU GPL3 License.
# Sparky Stereo OS: pipewire 1.6.12-1+stereo3d15+lc1, the successor of the published +stereo3d14+lc1.
# Debian testing replaced libonnxruntime1.23 with libonnxruntime1.32 (onnxruntime 1.32.0+dfsg-2) and rebuilt its
# pipewire of the same source as the binNMU 1.6.12-1+b2. The source is unchanged, so this is the published source with
# one changelog entry, made by repo/lc-successor.py --in-place as make-source-14.sh makes its own, and built against
# today's ONNX Runtime. The published libspa-0.2-modules-extra (amd64) names libonnxruntime1.23, which no archive
# carries any more: an installed one keeps working, a new installation cannot install it.
# Usage: make-source-15.sh PUBLISHED.dsc NEW_OUTPUT_DIR IMAGE
#   PUBLISHED.dsc: pipewire_1.6.12-1+stereo3d14+lc1.dsc of the published tree (checked by its sum below), its
#   debian.tar.xz and orig tarball beside it. Build the result with release/build-from-lc-dsc.sh, amd64 and i386 (the
#   i386 twins come from the same .dsc), then ../pipewire-bluez5-codec-aac/build.sh 1.6.12 1.6.12-1+stereo3d15+lc1
#   with PIPEWIRE_DIR, since the codec pins libspa-0.2-bluetooth exactly.
set -euo pipefail
recipe=$(cd -- "$(dirname -- "$0")" && pwd)
toolkit=$(cd "$recipe/../.." && pwd)
predecessor=$(realpath "${1:?the published pipewire_1.6.12-1+stereo3d14+lc1.dsc}")
output=$(realpath -m "${2:?new output directory}")
image=${3:?build image}
# the published source, by its sum: nothing else is a predecessor of this recipe
printf '%s  %s\n' 2034ed765d8c83722f6d00331761c7849548ead3249296f1ad47b470a3b05a9b "$predecessor" | sha256sum --check --quiet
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
  --work /tmp --source-date-epoch "$epoch" --next 1.6.12-1+stereo3d15 \
  --item "Rebuild against ONNX Runtime 1.32 (libonnxruntime1.32), which replaced libonnxruntime1.23 in Debian testing. The sound packages, and the edition's main packages that need them, can be installed on a new system again, and an installed system gets the GStreamer updates it was holding back. No source change." \
  "/predecessor/$(basename "$predecessor")" /out)
trap 'docker rm "$name" >/dev/null' EXIT
if [[ -n ${SPARKY_CONTAINER_IDS:-} ]]; then printf '%s\n' "$container_id" >> "$SPARKY_CONTAINER_IDS"; fi
docker start -a "$name"
test "$(docker inspect -f '{{.State.ExitCode}}' "$name")" = 0
cp "$(dirname "$predecessor")"/pipewire_1.6.12.orig.tar.gz "$output/"
