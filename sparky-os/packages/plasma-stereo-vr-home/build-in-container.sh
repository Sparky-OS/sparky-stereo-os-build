#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/05, from sparky-stereo-camera's (Paweł "pavroo" Pijanowski and Daniel Ramos)
# Copyright 2026 under the GNU GPL3 License
# The host side of the build: the facts only the host knows go into the container (build-provenance.sh), and the link gate gets
# its archive folder (sources.json with the public archives and the edition's published tree as file:/repo, and their keyrings).
# Usage: OUT=DIR SPARKY_LC_ARCHIVE_DIR=DIR REPO=PUBLISHED_TREE IMAGE=... KWIN=DIR SCRATCH=DIR bash build-in-container.sh
# The container is named SPARKY_CONTAINER_PREFIX-build (default plasma-stereo-vr-home-build), never pulls, and its id is
# written to OUT/container-id and, when SPARKY_CONTAINER_IDS names a list, appended to it.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
TREE=$(cd "$HERE/../../.." && pwd)
. "$HERE/../../repo/build-provenance.sh"
sparky_never_root      # the container below has the number of whoever starts this
OUT=${OUT:?Set OUT to the workspace output directory}
: "${SPARKY_LC_ARCHIVE_DIR:?the folder of the link gate, mounted at /archive: see sparky-os/lean/archive.md}"
REPO=${REPO:?the published tree of the edition, mounted read-only at /repo}
IMAGE=${IMAGE:?a builder image with the packages named in debian/control and the staged KWin +stereo3d82}
KWIN=${KWIN:?the folder of the staged KWin +stereo3d82 packages}
SCRATCH=${SCRATCH:?a folder with room for the link gate}
mkdir -p "$OUT" "$SCRATCH"
NAME=${SPARKY_CONTAINER_PREFIX:-plasma-stereo-vr-home}-build
rm -f "$OUT/container-id"
sparky_provenance_init "$IMAGE" "$HERE"
rc=0
docker run --rm --pull=never --name "$NAME" --cidfile "$OUT/container-id" --ulimit core=1 --cpus 4 --user "$(id -u):$(id -g)" -e HOME="$SCRATCH/home" -e OUT="$OUT" -e JOBS=4 \
	"${SPARKY_OPEN_ARGS[@]}" \
	"${SPARKY_PROV_ARGS[@]}" -e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH="$SCRATCH/link" \
	-v "$SPARKY_LC_ARCHIVE_DIR":/archive:ro -v "$REPO":/repo:ro -v /etc/ssl/certs/ca-certificates.crt:/etc/ssl/certs/ca-certificates.crt:ro \
	-v "$TREE":"$TREE" -v "$OUT":"$OUT" -v "$SCRATCH":"$SCRATCH" -v "$KWIN":"$KWIN":ro -e KWIN="$KWIN" -v /etc/passwd:/etc/passwd:ro \
	"$IMAGE" sh -c "mkdir -p $SCRATCH/home $SCRATCH/link; git config --global --add safe.directory '*'; cd '$HERE' && bash ./build.sh" || rc=$?
if [ -n "${SPARKY_CONTAINER_IDS:-}" ] && [ -s "$OUT/container-id" ]; then
	cat "$OUT/container-id" >> "$SPARKY_CONTAINER_IDS"
	echo >> "$SPARKY_CONTAINER_IDS"
fi
exit $rc
