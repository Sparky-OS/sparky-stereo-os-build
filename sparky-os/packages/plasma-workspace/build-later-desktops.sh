#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/10
# Copyright 2026 under the GNU GPL3 License
# Row 677, continuations 3 and 4: a desktop Plasma creates takes the wallpaper type and the settings the global theme
# names, and a named type that is not installed is said.
# Usage: IMAGE=BUILDER REPO=PUBLISHED_TREE SPARKY_LC_ARCHIVE_DIR=DIR LATER_VERSION=V LATER_PREDECESSOR=DSC \
#   LATER_PREDECESSOR_SHA256=SUM build-later-desktops.sh WORK PREDECESSOR SIBLINGS PREVIOUS
# PREDECESSOR holds the source closure of the generation this one follows, DSC its .dsc and SUM that file's sha256
# (the measured build of continuation 4: the published +stereo3d14 as 4:6.7.4-2+stereo3d16~measured1; the final one:
# lane 679's +stereo3d15 as 4:6.7.4-2+stereo3d16). SIBLINGS
# holds packages the link gate takes beside the published tree (may be empty). PREVIOUS holds the predecessor's
# binaries for the link gate. The container is removed at the end, also when a step fails.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../../repo/build-provenance.sh"
: "${IMAGE:?builder image}" "${REPO:?published repository}" "${SPARKY_LC_ARCHIVE_DIR:?archive configuration}"
: "${LATER_VERSION:?version}" "${LATER_PREDECESSOR:?predecessor .dsc}" "${LATER_PREDECESSOR_SHA256:?its sha256}"
work=$(mkdir -p "${1:?work directory}" && cd "$1" && pwd)
predecessor=$(cd "${2:?predecessor directory}" && pwd)
siblings=$(cd "${3:?sibling packages directory}" && pwd)
previous=$(cd "${4:?previous link gate control directory}" && pwd)
[ -z "$(ls -A "$work")" ] || { echo "$work is not empty" >&2; exit 1; }
sparky_provenance_init "$IMAGE" "$here"
container=${SPARKY_CONTAINER_PREFIX:+$SPARKY_CONTAINER_PREFIX-}workspace-later-desktops
trap 'docker rm -f "$container" >/dev/null 2>&1 || true' EXIT
docker create --pull=never --ulimit core=1 --name "$container" --cpus 4 --platform linux/amd64 \
    --security-opt seccomp=unconfined --security-opt apparmor=unconfined --security-opt systempaths=unconfined \
    --add-host repo.sparkyos.org:127.0.0.1 \
    "${SPARKY_PROV_ARGS[@]}" -e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH=/work/link-scratch \
    -e LATER_VERSION -e LATER_PREDECESSOR -e LATER_PREDECESSOR_SHA256 \
    -v "$SPARKY_LC_ARCHIVE_DIR":/archive:ro -v "$work":/work -v "$predecessor":/predecessor:ro \
    -v "$siblings":/siblings:ro -v "$previous":/previous:ro -v "$REPO":/repo:ro \
    -v "$here/../..":/toolkit:ro -v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro \
    -v "$here/../../../tools/https-only-apt.sh":/run/https-only-apt.sh:ro \
    "$IMAGE" bash -c 'sh /run/https-only-apt.sh && bash /toolkit/packages/plasma-workspace/build-job-later-desktops.sh >/work/job.log 2>&1' \
    >"$work/container.id"
# a partner lane's record of its containers, when CONTAINER_IDS names one
[ -z "${CONTAINER_IDS:-}" ] || cat "$work/container.id" >>"$CONTAINER_IDS"
docker start -a "$container"
