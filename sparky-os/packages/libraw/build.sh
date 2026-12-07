#!/bin/bash
# Sparky Stereo OS: builds libraw 0.23.0~git20261207.b94e53d-0+stereo3d1+lc1 (amd64): LibRaw's master at b94e53da2e on Debian's
# 0.22.3-2 packaging, its library as libraw27 beside Debian's libraw25 (queue row 642: Nikon High Efficiency raw files).
# Created by Daniel Ramos (Capitain Jack) 2026/12/07
# Copyright 2026 under the GNU GPL3 License
# Source package once (Debian's debian/ on the orig tarball of make-orig.sh, new-soname.py, the changelog entry), then the
# Lean Code source, then the build with the link and start gate against Debian's 0.22.3-2 build.
# Usage: build.sh WORK PREVIOUS_DIR SOURCE_DIR UPSTREAM_DIR
#   PREVIOUS_DIR: Debian's libraw25, libraw-dev, libraw-bin and libraw-doc 0.22.3-2, fetched with apt-get download, checked
#   against previous.sha256; SOURCE_DIR: Debian's libraw_0.22.3-2.dsc and every file it names, fetched with apt-get source
#   --download-only, checked against source.sha256; UPSTREAM_DIR: the orig tarball make-orig.sh wrote (upstream.sha256)
# MODE=symbols: only the plain build that writes WORK/libraw27.symbols (refresh-symbols.sh says when).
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
UP=$(cd "$4" && pwd)
[ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 1; }
(cd "$SRC" && sha256sum --check --quiet "$HERE/source.sha256") || { echo "Debian's source differs from source.sha256" >&2; exit 1; }
(cd "$PREV" && sha256sum --check --quiet "$HERE/previous.sha256") || { echo "Debian's build differs from previous.sha256" >&2; exit 1; }
(cd "$UP" && sha256sum --check --quiet "$HERE/upstream.sha256") || { echo "the orig tarball differs from upstream.sha256" >&2; exit 1; }
IMAGE=${SPARKY_BUILD_IMAGE:-sparky-lc-migration:20261020}
name=${SPARKY_BUILD_CONTAINER:-libraw-build-$$}
sparky_provenance_init "$IMAGE"
docker run -d --name "$name" --pull=never --ulimit core=1 --cpus 4 --platform linux/amd64 \
	--security-opt seccomp=unconfined --security-opt apparmor=unconfined --security-opt systempaths=unconfined \
	"${SPARKY_PROV_ARGS[@]}" -e MODE="${MODE:-package}" -e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH=/work/link-scratch -v "$SPARKY_LC_ARCHIVE_DIR":/archive:ro \
	-v "$WORK":/work -v "$SRC":/src:ro -v "$UP":/upstream:ro \
	-v "$SPARKY_REPO_DIR":/repo:ro -v "$PREV":/prev:ro -v "$HERE/../..":/toolkit:ro -v "$HERE":/tools:ro \
	-v /usr/share/keyrings/deb-multimedia-keyring.pgp:/usr/share/keyrings/deb-multimedia-keyring.pgp:ro \
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$HERE/../../../tools/https-only-apt.sh":/run/https-only-apt.sh:ro \
	"$IMAGE" bash -c 'sh /run/https-only-apt.sh && bash /tools/build-in-container.sh > /work/build.log 2>&1' >/dev/null
docker inspect -f '{{.Id}}' "$name" >> "${SPARKY_CONTAINER_IDS:-/dev/null}" 2>/dev/null || true
status=$(docker wait "$name")
docker rm "$name" >/dev/null
[ "$status" = 0 ] || { echo "the build failed (exit $status): $WORK/build.log" >&2; exit 1; }
