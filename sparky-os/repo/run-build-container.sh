#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/23
# Copyright 2026 under the GNU GPL3 License
# The docker run of a recipe that installs packages as root, for a launcher that is not a shell script (row 1358; a shell one
# calls sparky_build_user_init and sparky_build_serve of build-provenance.sh itself).
# Usage: run-build-container.sh [--detached NAME] DOCKER-RUN-OPTIONS... IMAGE COMMAND...
#   Exits with the container's status. With --detached the container runs apart (docker run -d --name NAME), is left for the
#   caller to read and remove, and this script exits 0 when it has ended, or with docker run's status when it did not start.
set -euo pipefail
. "$(dirname "$0")/build-provenance.sh"
sparky_build_user_init
if [ "${1:-}" = --detached ]; then
	name=${2:?the container name}; shift 2
	docker run -d --ulimit core=1 --name "$name" "${SPARKY_PROV_ARGS[@]}" "$@" || { status=$?; rm -rf "$SPARKY_BUILD_USER_DIR"; exit "$status"; }
	sparky_build_serve docker wait "$name" > /dev/null
else
	sparky_build_serve docker run --ulimit core=1 "${SPARKY_PROV_ARGS[@]}" "$@"
fi
