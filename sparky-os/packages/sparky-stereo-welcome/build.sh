#!/bin/bash
# Created by Paweł "pavroo" Pijanowski and Daniel Ramos (Capitain Jack) 2026/11/25
# Copyright 2026 under the GNU GPL3 License
# Builds sparky-stereo-welcome as a source closure: build-job.sh runs in the build image with the host's provenance
# facts (repo/build-provenance.sh), and writes the package, its source, the buildinfo, the changes and the build record
# into OUT. Run on the host, with Docker:
#   OUT=DIR SPARKY_BUILD_IMAGE=IMAGE build.sh
# IMAGE: Debian testing with python3, python3-pil, gettext, dpkg-dev, debhelper, git and node-acorn. Optional:
# SPARKY_BUILD_PULL (docker run --pull, default missing), SPARKY_CONTAINER_PREFIX (the container's name), CONTAINER_IDS
# (a file: the container's full ID is appended, a partner lane's record).
# Last update 2026/12/10 (queue row 677: the build in a container that writes a source closure)
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=$(mkdir -p "${OUT:-${SPARKY_REPO_DIR:?}}" && cd "${OUT:-${SPARKY_REPO_DIR:?}}" && pwd)
IMAGE=${SPARKY_BUILD_IMAGE:?set SPARKY_BUILD_IMAGE to the build image (see the header)}
# the host's facts for the build record, and the source date from the recipe's last commit (ORDER 394b, ORDER 421b)
. "$HERE/../../repo/build-provenance.sh"
sparky_provenance_init "$IMAGE" "$HERE"
TREE=$(cd "$HERE/../../.." && pwd)
cid=$(mktemp -u "${TMPDIR:-/tmp}/welcome-cid.XXXXXX")
rc=0
docker run --rm --cidfile "$cid" --pull="${SPARKY_BUILD_PULL:-missing}" \
	--name "${SPARKY_CONTAINER_PREFIX:+$SPARKY_CONTAINER_PREFIX-}lean-standalone-sparky-stereo-welcome" \
	--ulimit core=1 --cpus 4 --network none --platform linux/amd64 --user "$(id -u):$(id -g)" "${SPARKY_PROV_ARGS[@]}" \
	-e HOME=/tmp -e OUT="$OUT" -e PYTHONPATH="$TREE/sparky-os" \
	-e GIT_CONFIG_COUNT=1 -e GIT_CONFIG_KEY_0=safe.directory -e GIT_CONFIG_VALUE_0='*' \
	-v "$TREE":"$TREE":ro -v "$OUT":"$OUT" "$IMAGE" bash "$HERE/build-job.sh" || rc=$?
[ -z "${CONTAINER_IDS:-}" ] || [ ! -s "$cid" ] || { cat "$cid"; echo; } >>"$CONTAINER_IDS"
rm -f "$cid"
exit "$rc"
