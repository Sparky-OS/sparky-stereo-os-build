#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright 2026 Daniel Campos Ramos
# Builds the edition's PipeWire for i386 from the amd64 build's +lc1 source package (row 935).
# libpipewire-0.3-0t64, libspa-0.2-modules and the other libraries are Multi-Arch: same, and Steam's and Wine's 32-bit
# sets install them for i386, so an amd64 build alone is kept back on those systems or takes their i386 set out. Every
# architecture comes from the one source package (dpkg-buildpackage -B on the same .dsc, so the changelog and the
# /usr/share files are the same bytes); the steps are build-i386-in-container.sh, the comparison check-twins.py.
# Usage: build-i386.sh WORK AMD64_OUT PREVIOUS_DIR
#   AMD64_OUT     build-amd64.sh's WORK/out: the +lc1 .dsc with its archives, and the amd64 packages
#   PREVIOUS_DIR  Debian's build of DEBIAN_VERSION (versions.sh) for i386 and all, for the link gate
# SPARKY_LC_ARCHIVE_DIR (required) as for build-amd64.sh. SPARKY_BUILD_IMAGE names the builder image when it is not
# sparky-lc-migration:20261020-i386; SPARKY_BUILD_CONTAINER the container; SPARKY_CONTAINER_IDS a file for its full ID.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd -P)
. "$HERE/../../repo/build-provenance.sh"
. "$HERE/versions.sh"
: "${SPARKY_LC_ARCHIVE_DIR:?the folder of the link gate, mounted at /archive; see sparky-os/lean/archive.md}"
[ $# -eq 3 ] || { sed -n '/^# Usage/,/^#   PREVIOUS_DIR/p' "$0" >&2; exit 2; }
WORK=$(mkdir -p "$1" && cd "$1" && pwd -P)
AMD64=$(cd "$2" && pwd -P)
PREV=$(cd "$3" && pwd -P)
ARCHIVE=$(cd "$SPARKY_LC_ARCHIVE_DIR" && pwd -P)
[ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 1; }
dsc=pipewire_$LC_VERSION.dsc
[ -f "$AMD64/$dsc" ] || { echo "$AMD64 has no $dsc" >&2; exit 1; }
IMAGE=${SPARKY_BUILD_IMAGE:-sparky-lc-migration:20261020-i386}
name=${SPARKY_BUILD_CONTAINER:-pipewire-build-i386-$$}
sparky_provenance_init "$IMAGE"
status=0
docker run --name "$name" --pull=never --ulimit core=1 --cpus 4 --memory 12g --platform linux/386 \
	--security-opt seccomp=unconfined --security-opt apparmor=unconfined --security-opt systempaths=unconfined \
	"${SPARKY_PROV_ARGS[@]}" -e DSC="$dsc" -e DEBIAN_VERSION="$DEBIAN_VERSION" \
	-e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH=/work/link-scratch -e OWNER="$(id -u):$(id -g)" \
	--mount "type=bind,src=$ARCHIVE,dst=/archive,readonly" --mount "type=bind,src=$WORK,dst=/work" \
	--mount "type=bind,src=$AMD64,dst=/src,readonly" --mount "type=bind,src=$PREV,dst=/prev,readonly" \
	--mount "type=bind,src=$HERE/../..,dst=/toolkit,readonly" --mount "type=bind,src=$HERE,dst=/tools,readonly" \
	${SPARKY_EDITION_REPO:+--mount "type=bind,src=$SPARKY_EDITION_REPO,dst=/edition,readonly"} \
	--mount type=bind,src=/etc/ssl/certs/ca-certificates.crt,dst=/run/host-ca.crt,readonly \
	--mount "type=bind,src=$HERE/../../../tools/https-only-apt.sh,dst=/run/https-only-apt.sh,readonly" \
	"$IMAGE" bash -c 'trap "chown -R \"$OWNER\" /work" EXIT; sh /run/https-only-apt.sh && sh /tools/edition-sources.sh && bash /tools/build-i386-in-container.sh' \
	>"$WORK/container.log" 2>&1 || status=$?
[ -z "${SPARKY_CONTAINER_IDS:-}" ] || docker inspect --format '{{.Id}}' "$name" >>"$SPARKY_CONTAINER_IDS"
docker rm "$name" >/dev/null
[ "$status" = 0 ] || { tail -40 "$WORK/container.log"; echo "the build failed (exit $status): $WORK/container.log, $WORK/build.log" >&2; exit 1; }
python3 "$HERE/check-twins.py" "$AMD64" "$WORK"
