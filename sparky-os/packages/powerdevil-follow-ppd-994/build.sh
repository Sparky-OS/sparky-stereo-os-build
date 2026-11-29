#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/11/29
# Copyright 2026 under the GNU GPL3 License
# Queue row 994: builds powerdevil 4:6.7.4-1+stereo3d5+lc1 (build-job.sh) from the published +stereo3d4+lc1 source.
# Usage: IMAGE=BUILDER SPARKY_LC_ARCHIVE_DIR=DIR REPO=PUBLISHED_TREE build.sh WORK PREDECESSOR_DIR SIBLINGS_DIR PREVIOUS_DIR
#   PREDECESSOR_DIR  the folder holding the predecessor's +lc1 .dsc with every file it names
#   SIBLINGS_DIR     the edition's policy package sparky-stereo-apt, whose pins the link gate then applies
#   PREVIOUS_DIR     the predecessor's +lc1 .deb files with the same policy package beside them
#   SPARKY_LC_ARCHIVE_DIR  sources.json (Debian forky, deb-multimedia forky, the published tree as file:/repo) and the
#                    public keyrings it names under /archive, plus sparky-stereo-repo.asc and deb-multimedia-keyring.pgp
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/../../repo/build-provenance.sh"
WORK=$(mkdir -p "$1" && cd "$1" && pwd) PRED=$(cd "$2" && pwd) SIB=$(cd "$3" && pwd) PREV=$(cd "$4" && pwd)
: "${SPARKY_LC_ARCHIVE_DIR:?the folder of the link gate (sparky-os/lean/archive.md)}" "${REPO:?the published tree}" "${IMAGE:?a builder image}"
[ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 1; }
sparky_provenance_init "$IMAGE" "$HERE"
docker run --ulimit core=1 --rm --name "${SPARKY_CONTAINER_PREFIX:+$SPARKY_CONTAINER_PREFIX-}powerdevil-994" --cpus 4 --platform linux/amd64 \
	--security-opt seccomp=unconfined --security-opt apparmor=unconfined --security-opt systempaths=unconfined \
	"${SPARKY_PROV_ARGS[@]}" -e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH=/work/link-scratch \
	-v "$SPARKY_LC_ARCHIVE_DIR":/archive:ro -v "$WORK":/work -v "$PRED":/predecessor:ro -v "$SIB":/siblings:ro -v "$PREV":/previous:ro \
	-v "$REPO":/repo:ro -v "$HERE/../..":/toolkit:ro \
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$HERE/../../../tools/https-only-apt.sh":/run/https-only-apt.sh:ro \
	"$IMAGE" bash -c 'sh /run/https-only-apt.sh && bash /toolkit/packages/powerdevil-follow-ppd-994/build-job.sh > /work/job.log 2>&1'
