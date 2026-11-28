#!/bin/bash
# Sparky Stereo OS: builds kaccounts-providers 4:26.08.2-1+stereo3d1+lc1 from Debian's 4:26.08.2-1 source package.
# Created by Daniel Ramos (Capitain Jack) 2026/11/28
# Copyright 2026 under the GNU GPL3 License
# Source package once (the patch after Debian's packaging, the changelog entry), then the Lean Code source, then the build
# with the link and start gate against Debian's build. The test of the change (tests/run.sh) runs apart from the package
# build: it reads the Google entry of Debian's package and of ours, and compares the two packages file by file.
# The Google entry then asks for Drive with KDE's client, which Google blocked for Drive in June 2024 (KDE bug 480779):
# the package is not published before queue row 977 gives the client its permissions are registered for.
# Usage: build.sh WORK PREVIOUS_DIR SOURCE_DIR   (PREVIOUS_DIR: a folder holding Debian's kaccounts-providers_26.08.2-1 amd64
#   .deb for the link gate; SOURCE_DIR: the folder holding Debian's .dsc, .debian.tar.xz and .orig.tar.xz, checked against
#   Debian testing's signed Sources index)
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
name=${SPARKY_CONTAINER_PREFIX:+$SPARKY_CONTAINER_PREFIX-}kaccounts-providers-build-$$
sparky_provenance_init sparky-lc-migration:20261020
docker run --ulimit core=1 -d --name "$name" --cpus 4 --platform linux/amd64 \
	--security-opt seccomp=unconfined --security-opt apparmor=unconfined --security-opt systempaths=unconfined \
	"${SPARKY_PROV_ARGS[@]}" -e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH=/work/link-scratch -v "$SPARKY_LC_ARCHIVE_DIR":/archive:ro \
	-v "$WORK":/work -v "$SRC":/src:ro \
	-v "$SPARKY_REPO_DIR":/repo:ro -v "$PREV":/prev:ro -v "$HERE/../..":/toolkit:ro -v "$HERE":/tools:ro \
	-v "$HERE/patches":/patches:ro \
	-v /usr/share/keyrings/deb-multimedia-keyring.pgp:/usr/share/keyrings/deb-multimedia-keyring.pgp:ro \
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$HERE/../../../tools/https-only-apt.sh":/run/https-only-apt.sh:ro \
	sparky-lc-migration:20261020 bash -c 'sh /run/https-only-apt.sh && bash /tools/build-in-container.sh > /work/build.log 2>&1' >/dev/null
status=$(docker wait "$name")
if [ -n "${CONTAINER_IDS:-}" ]; then docker inspect -f '{{.Id}}' "$name" >> "$CONTAINER_IDS"; fi
docker rm "$name" >/dev/null
[ "$status" = 0 ] || { echo "the build failed (exit $status): $WORK/build.log" >&2; exit 1; }
