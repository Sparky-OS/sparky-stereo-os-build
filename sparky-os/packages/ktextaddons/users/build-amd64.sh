#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright 2026 Daniel Campos Ramos
# Rebuilds one user of ktextaddons for amd64 with no network, in the image users/builder.sh made: users/build.sh as an
# ordinary user, then its release gate, whose link gate reads a local signed archive (sparky-os/repo/
# link-gate-offline-archive.py's layout) (row 1229).
# Usage: build-amd64.sh RECIPE WORK SOURCE_DIR ARCHIVE
#   RECIPE      the source's recipe folder (sparky-os/packages/NAME: recipe.conf, source.sha256)
#   WORK        a new folder; the stage lands in WORK/out (the source closure, the build record, SHA256SUMS), the logs in WORK
#   SOURCE_DIR  the folder holding Debian's source package (build.sh checks the sums)
#   ARCHIVE     the link gate's offline archive: sources.json, its keyrings and the file: archives it names
# IMAGE (required): the builder image. SPARKY_EDITION_REPO (required): the edition's published tree, mounted at /round.
# SPARKY_BUILD_CONTAINER (the container's name; a lane gives its prefix), SPARKY_CONTAINER_IDS (optional), JOBS (default 4).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd -P)
. "$HERE/../../../repo/build-provenance.sh"
sparky_never_root      # the container below has the number of whoever starts this
[ $# -eq 4 ] || { sed -n '/^# Usage/,/^#   ARCHIVE/p' "$0" >&2; exit 2; }
: "${IMAGE:?the builder image users/builder.sh made}" "${SPARKY_EDITION_REPO:?the published tree of the edition}"
RECIPE=$(cd "$1" && pwd -P)
[ -f "$RECIPE/recipe.conf" ] || { echo "$RECIPE has no recipe.conf" >&2; exit 2; }
WORK=$(mkdir -p "$2" && cd "$2" && pwd -P)
[ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 2; }
SOURCE=$(cd "$3" && pwd -P)
ARCHIVE=$(cd "$4" && pwd -P)
[ -f "$ARCHIVE/sources.json" ] || { echo "$ARCHIVE has no sources.json" >&2; exit 2; }
REPO=$(cd "$SPARKY_EDITION_REPO" && pwd -P)
name=${SPARKY_BUILD_CONTAINER:-$(basename "$RECIPE")-build-amd64-$$}
sparky_provenance_init "$IMAGE" "$RECIPE"
printf '%s\n' "$SOURCE_DATE_EPOCH" >"$WORK/source-date-epoch.txt"
mkdir "$WORK/out" "$WORK/link-scratch"
status=0
docker run --name "$name" --pull=never --ulimit core=1 --cpus "${JOBS:-4}" --memory 14g --platform linux/amd64 --network none \
	"${SPARKY_OPEN_ARGS[@]}" \
	--user "$(id -u):$(id -g)" -e HOME=/work \
	"${SPARKY_PROV_ARGS[@]}" \
	--mount "type=bind,src=$ARCHIVE,dst=/archive,readonly" --mount "type=bind,src=$REPO,dst=/round,readonly" \
	--mount "type=bind,src=$SOURCE,dst=/source,readonly" --mount "type=bind,src=$WORK,dst=/work" \
	--mount "type=bind,src=$HERE/../../..,dst=/toolkit,readonly" \
	-e RECIPE="/toolkit/packages/$(basename "$RECIPE")" -e SOURCE_DIR=/source -e BUILD_ROOT=/work/build -e OUT=/work/out \
	-e LEAN_TOOLKIT=/toolkit -e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH=/work/link-scratch \
	-e JOBS="${JOBS:-4}" -e QT_QPA_PLATFORM=offscreen \
	"$IMAGE" bash -c 'set -o pipefail; cd /work && bash /toolkit/packages/ktextaddons/users/build.sh >/work/build.log 2>&1' || status=$?
[ -z "${SPARKY_CONTAINER_IDS:-}" ] || docker inspect --format '{{.Id}}' "$name" >>"$SPARKY_CONTAINER_IDS"
docker rm "$name" >/dev/null
[ "$status" = 0 ] || { echo "the build failed (exit $status): $WORK/build.log" >&2; tail -30 "$WORK/build.log" >&2; exit 1; }
rm -rf "$WORK/build" "$WORK/link-scratch"
echo "$(basename "$RECIPE") amd64: $(ls "$WORK/out"/*.deb | wc -l) packages in $WORK/out"
