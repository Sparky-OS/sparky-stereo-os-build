#!/bin/bash
# Sparky Stereo OS: builds libkdcraw 26.04.0-1+stereo3d1+lc1 from Debian's 26.04.0-1 source package (amd64: no 32-bit program
# of the edition loads it).
# Created by Daniel Ramos (Capitain Jack) 2026/12/07
# Copyright 2026 under the GNU GPL3 License
# Source package once (upstream's commit b5ed7c4e as the one patch, the changelog entry), then the Lean Code source, then the
# build with the link and start gate against Debian's 26.04.0-1+b1 build (queue row 642). The test of the fix
# (tests/cr3-embedded-preview/run.sh) runs apart from the package build; Debian's packaging stays as Debian has it.
# Usage: build.sh WORK PREVIOUS_DIR SOURCE_DIR   (PREVIOUS_DIR: Debian's libkdcrawqt6-5 and libkdcrawqt6-dev 26.04.0-1+b1 for
#   amd64, fetched with apt-get download, checked against previous.sha256; SOURCE_DIR: Debian's libkdcraw_26.04.0-1.dsc and
#   every file it names, fetched with apt-get source --download-only, checked against source.sha256)
# SPARKY_BUILD_IMAGE names the builder image when it is not sparky-lc-migration:20261020; SPARKY_BUILD_CONTAINER the container.
# Workstation paths come from the local configuration: sparky-os/config/build.conf.example.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/../../repo/build-provenance.sh"
. "$HERE/../../config/local-config.sh"
sparky_need SPARKY_REPO_DIR
: "${SPARKY_LC_ARCHIVE_DIR:?the link gate's folder, mounted at /archive: sources.json (the public archives, and the edition's
  published tree as file:/repo) and the public keyrings it names; see sparky-os/lean/archive.md}"
WORK=$(mkdir -p "$1" && cd "$1" && pwd)
PREV=$(cd "$2" && pwd)
SRC=$(cd "$3" && pwd)
[ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 1; }
(cd "$SRC" && sha256sum --check --quiet "$HERE/source.sha256") || { echo "Debian's source differs from source.sha256" >&2; exit 1; }
(cd "$PREV" && sha256sum --check --quiet "$HERE/previous.sha256") || { echo "Debian's build differs from previous.sha256" >&2; exit 1; }
IMAGE=${SPARKY_BUILD_IMAGE:-sparky-lc-migration:20261020}
name=${SPARKY_BUILD_CONTAINER:-libkdcraw-build-$$}
sparky_provenance_init "$IMAGE"
docker run -d --name "$name" --pull=never --ulimit core=1 --cpus 4 --platform linux/amd64 \
	--security-opt seccomp=unconfined --security-opt apparmor=unconfined --security-opt systempaths=unconfined \
	"${SPARKY_PROV_ARGS[@]}" -e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH=/work/link-scratch -v "$SPARKY_LC_ARCHIVE_DIR":/archive:ro \
	-v "$WORK":/work -v "$SRC":/src:ro \
	-v "$SPARKY_REPO_DIR":/repo:ro -v "$PREV":/prev:ro -v "$HERE/../..":/toolkit:ro -v "$HERE":/tools:ro \
	-v "$HERE/patches":/patches:ro \
	-v /usr/share/keyrings/deb-multimedia-keyring.pgp:/usr/share/keyrings/deb-multimedia-keyring.pgp:ro \
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$HERE/../../../tools/https-only-apt.sh":/run/https-only-apt.sh:ro \
	"$IMAGE" bash -c 'sh /run/https-only-apt.sh && bash /tools/build-in-container.sh > /work/build.log 2>&1' >/dev/null
docker inspect -f '{{.Id}}' "$name" >> "${SPARKY_CONTAINER_IDS:-/dev/null}" 2>/dev/null || true
status=$(docker wait "$name")
docker rm "$name" >/dev/null
[ "$status" = 0 ] || { echo "the build failed (exit $status): $WORK/build.log" >&2; exit 1; }
