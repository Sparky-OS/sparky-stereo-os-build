#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/11/25
# Copyright 2026 under the GNU GPL2-or-later License
# The host side of the build: the facts only the host knows go into the container (build-provenance.sh), and the link gate gets
# its archive folder (sources.json with the public archives and the edition's published tree as file:/repo, and their keyrings).
# Usage: OUT=DIR SPARKY_LC_ARCHIVE_DIR=DIR REPO=PUBLISHED_TREE SCRATCH=DIR IMAGE=... [NAME=...] [EXTRA=DIR] [PREVIOUS=DIR]
#        bash build-in-container.sh
# EXTRA: edition packages the build needs that the published tree does not carry yet (0.4.6: KPipeWire +stereo3d27), offered
# to the link gate as siblings; PREVIOUS: the published binaries this build replaces, the link gate's predecessors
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
GATE=()
if [ -n "${EXTRA:-}" ]; then
	ls "$EXTRA"/*.deb | sed "s|^$EXTRA/|/extra/|" > "$SCRATCH/siblings.txt"
	GATE+=(-v "$EXTRA":/extra:ro -e SPARKY_LC_SIBLINGS_FILE="$SCRATCH/siblings.txt")
fi
[ -z "${PREVIOUS:-}" ] || GATE+=(-v "$PREVIOUS":/prev:ro -e SPARKY_LC_PREVIOUS_DIR=/prev)
sparky_provenance_init "$IMAGE" "$HERE"
# NAME: an optional container name (a caller's own prefix)
docker run --rm ${NAME:+--name "$NAME"} --ulimit core=1 --cpus 4 --user "$(id -u):$(id -g)" -e HOME="$SCRATCH/home" -e OUT="$OUT" -e JOBS=4 \
	"${SPARKY_OPEN_ARGS[@]}" \
	"${SPARKY_PROV_ARGS[@]}" "${GATE[@]}" -e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH="$SCRATCH/link" \
	-v "$SPARKY_LC_ARCHIVE_DIR":/archive:ro -v "$REPO":/repo:ro -v /etc/ssl/certs/ca-certificates.crt:/etc/ssl/certs/ca-certificates.crt:ro \
	-v "$TREE":"$TREE" -v "$OUT":"$OUT" -v "$SCRATCH":"$SCRATCH" -v /etc/passwd:/etc/passwd:ro \
	"$IMAGE" sh -c "mkdir -p $SCRATCH/home $SCRATCH/link; git config --global --add safe.directory '*'; cd '$HERE' && bash ./build.sh"
