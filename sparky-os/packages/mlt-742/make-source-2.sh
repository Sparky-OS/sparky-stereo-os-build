#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/07. Copyright 2026 under the GNU GPL3 License.
# Sparky Stereo OS: MLT 7.42.0-1+stereo3d2+lc1 (queue row 1121, continuation 2), the successor of the staged
# 7.42.0-1+stereo3d1+lc1 with one change: libmlt7's floor on the edition's FFmpeg. Built against FFmpeg 9.1,
# ${shlibs:Depends} gives libavcodec63 (>= 10:9.1), and dpkg-gencontrol keeps only the stronger of two relations on one
# package, so the control's libavcodec63 (>= 10:9.0.2-dmo1+stereo3d6+lc1) left +stereo3d1's Depends and deb-multimedia's
# own 9.1 met it. The floor now names the edition FFmpeg +stereo3d1 was built against (10:9.1-dmo1+stereo3d18+lc1 in the
# published tree r1204b), which sorts above shlibs' 10:9.1, so dpkg-gencontrol keeps it.
# Usage: make-source-2.sh STAGED_STEREO3D1.dsc NEW_OUTPUT_DIR IMAGE
#   STAGED_STEREO3D1.dsc: mlt_7.42.0-1+stereo3d1+lc1.dsc made by make-source.sh (checked by its sum below), its Debian
#   tarball and mlt_7.42.0.orig.tar.gz beside it. Build the result with release/build-from-lc-dsc.sh.
set -euo pipefail
recipe=$(cd -- "$(dirname -- "$0")" && pwd)
toolkit=$(cd "$recipe/../.." && pwd)
predecessor=$(realpath "${1:?the staged mlt_7.42.0-1+stereo3d1+lc1.dsc}")
output=$(realpath -m "${2:?new output directory}")
image=${3:?build image}
printf '%s  %s\n' 6aaf64422040609ec509ca8e138a7d51a40b7a5a55da197444fae4b5c757bbca "$predecessor" | sha256sum --check --quiet
printf '%s  %s\n' 8800e343f43aaa885bd5d9d23553030fa220aa3e2f0c94d9fd6a936d41638cdd "$(dirname "$predecessor")/mlt_7.42.0.orig.tar.gz" | sha256sum --check --quiet
epoch=$(python3 "$toolkit/repo/reproducible.py" epoch "$recipe")
mkdir "$output"
name="${SPARKY_CONTAINER_PREFIX:-mlt}-mlt-742-source-2"
container_id=$(docker create --pull=never --ulimit core=1 --network none --cpus "${SPARKY_SOURCE_CPUS:-4}" --platform linux/amd64 \
  --name "$name" --user "$(id -u):$(id -g)" -e HOME=/tmp -e SOURCE_DATE_EPOCH="$epoch" \
  -e DEBFULLNAME="Daniel Ramos (Capitain Jack)" -e DEBEMAIL=Capitain_Jack@yahoo.com \
  -v "$(dirname "$predecessor")":/predecessor:ro -v "$toolkit":/toolkit:ro -v "$output":/out \
  "$image" python3 /toolkit/repo/lc-successor.py --in-place \
  --work /tmp --source-date-epoch "$epoch" --next 7.42.0-1+stereo3d2 \
  --depends "libavcodec63 (>= 10:9.0.2-dmo1+stereo3d6+lc1)" "libavcodec63 (>= 10:9.1-dmo1+stereo3d18+lc1)" \
  --item "libmlt7 depends on the edition's FFmpeg again: libavcodec63 (>= 10:9.1-dmo1+stereo3d18+lc1), the build +stereo3d1 was made against. Built against FFmpeg 9.1, the shared library dependency libavcodec63 (>= 10:9.1) had replaced the control's older floor (>= 10:9.0.2-dmo1+stereo3d6+lc1), so deb-multimedia's own FFmpeg met it (row 1121)." \
  "/predecessor/$(basename "$predecessor")" /out)
trap 'docker rm "$name" >/dev/null' EXIT
if [[ -n ${SPARKY_CONTAINER_IDS:-} ]]; then printf '%s\n' "$container_id" >> "$SPARKY_CONTAINER_IDS"; fi
docker start -a "$name"
test "$(docker inspect -f '{{.State.ExitCode}}' "$name")" = 0
cp "$(dirname "$predecessor")"/mlt_7.42.0.orig.tar.gz "$output/"
