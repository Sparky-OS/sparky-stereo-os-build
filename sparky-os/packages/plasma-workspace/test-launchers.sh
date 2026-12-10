#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/10
# Copyright 2026 under the GNU GPL3 License
# libtaskmanager's tests alone, on a WORK that build-launchers.sh finished (its packages built and gated), in a fresh
# container of the same builder image. Usage: IMAGE=BUILDER REPO=PUBLISHED_TREE SPARKY_LC_ARCHIVE_DIR=DIR test-launchers.sh WORK
# The container is removed when the script ends, also after a failed step; its full ID stays in WORK/test-container.id.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
: "${IMAGE:?builder image}" "${REPO:?published repository}" "${SPARKY_LC_ARCHIVE_DIR:?archive configuration}"
work=$(cd "${1:?work directory}" && pwd)
[ -d "$work/source" ] || { echo "$work has no built source tree" >&2; exit 1; }
container=${SPARKY_CONTAINER_PREFIX:+$SPARKY_CONTAINER_PREFIX-}workspace-launchers-tests
trap 'docker rm -f "$container" >/dev/null 2>&1 || true' EXIT
docker create --pull=never --ulimit core=1 --name "$container" --cpus 4 --platform linux/amd64 \
    --add-host repo.sparkyos.org:127.0.0.1 -e STANDALONE=1 \
    -v "$SPARKY_LC_ARCHIVE_DIR":/archive:ro -v "$work":/work -v "$REPO":/repo:ro -v "$here/../..":/toolkit:ro \
    -v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro \
    -v "$here/../../../tools/https-only-apt.sh":/run/https-only-apt.sh:ro \
    "$IMAGE" bash -c 'sh /run/https-only-apt.sh && bash /toolkit/packages/plasma-workspace/test-job-launchers.sh >/work/test-job.log 2>&1' \
    >"$work/test-container.id"
docker start -a "$container"
