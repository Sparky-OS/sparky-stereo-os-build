#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/14
# Copyright 2026 under the GNU GPL3 License
# The host side of the build, offline: the facts only the host knows go into the container (build-provenance.sh), and the link gate
# gets its archive folder (sources.json with the public archives and the edition's published tree as file:/repo, and their keyrings).
# Usage: OUT=DIR SPARKY_LC_ARCHIVE_DIR=DIR REPO=PUBLISHED_TREE IMAGE=BUILDER SCRATCH=DIR [NAME=CONTAINER] [SPARKY_LC_SIBLINGS_FILE=LIST] bash build-in-container.sh
# SPARKY_LC_SIBLINGS_FILE: a file listing .deb files (absolute paths) the link gate takes beside the archive, for a dependency of the
# edition that is staged and not yet published (coolercontrold 5.2.0-5 until a round publishes it); each is mounted read only.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
TREE=$(cd "$HERE/../../.." && pwd)
. "$HERE/../../repo/build-provenance.sh"
sparky_never_root      # the container below has the number of whoever starts this
OUT=${OUT:?Set OUT to the workspace output directory}
: "${SPARKY_LC_ARCHIVE_DIR:?the folder of the link gate, mounted at /archive: see sparky-os/lean/archive.md}"
REPO=${REPO:?the published tree of the edition, mounted read-only at /repo}
IMAGE=${IMAGE:?a builder image with the packages named in debian/control}
SCRATCH=${SCRATCH:?a folder with room for the link gate}
mkdir -p "$OUT" "$SCRATCH"
sparky_provenance_init "$IMAGE" "$HERE"
siblings=()
if [ -n "${SPARKY_LC_SIBLINGS_FILE:-}" ]; then
	siblings=(-e SPARKY_LC_SIBLINGS_FILE="$SPARKY_LC_SIBLINGS_FILE" -v "$SPARKY_LC_SIBLINGS_FILE":"$SPARKY_LC_SIBLINGS_FILE":ro)
	while read -r deb; do [ -n "$deb" ] && siblings+=(-v "$deb":"$deb":ro); done < "$SPARKY_LC_SIBLINGS_FILE"
fi
docker run --rm --pull=never --network none --name "${NAME:-sparky-stereo-cooling-build}" --ulimit core=1 --cpus "${CPUS:-4}" --user "$(id -u):$(id -g)" \
	--add-host repo.sparkyos.org:127.0.0.1 --add-host d2server:127.0.0.1 -e HOME="$SCRATCH/home" -e OUT="$OUT" -e JOBS=4 \
	"${SPARKY_OPEN_ARGS[@]}" \
	"${SPARKY_PROV_ARGS[@]}" "${siblings[@]}" -e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH="$SCRATCH/link" \
	-v "$SPARKY_LC_ARCHIVE_DIR":/archive:ro -v "$REPO":/repo:ro -v /etc/ssl/certs/ca-certificates.crt:/etc/ssl/certs/ca-certificates.crt:ro \
	-v "$TREE":"$TREE":ro -v "$OUT":"$OUT" -v "$SCRATCH":"$SCRATCH" -v /etc/passwd:/etc/passwd:ro \
	"$IMAGE" sh -c "mkdir -p $SCRATCH/home $SCRATCH/link; git config --global --add safe.directory '*'; cd '$HERE' && bash ./build.sh"
