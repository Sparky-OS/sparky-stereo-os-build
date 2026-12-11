#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright 2026 Daniel Campos Ramos
# Builds the edition's PipeWire for amd64 (and its Architecture: all packages) in a throwaway Debian testing container:
# the build dependencies of Debian's source as root, then build.sh as an ordinary user, with the Lean Code link gate.
# Usage: build-amd64.sh WORK [PREVIOUS_DIR]
#   WORK          a new folder; the packages, the +lc1 source and the logs land in WORK/out and WORK
#   PREVIOUS_DIR  Debian's build of DEBIAN_VERSION (versions.sh), amd64 and all, for the gate to compare with
#                 (apt-get download PKG:amd64=VERSION, so apt checks them against the signed index)
# SPARKY_LC_ARCHIVE_DIR (required): the link gate's sources.json and keyrings, mounted at /archive (sparky-os/lean/archive.md).
# SOURCE_INPUT (optional): a folder with Debian's .dsc and archives instead of the deb-src index.
# SPARKY_BUILD_IMAGE (default debian:testing, amd64), SPARKY_BUILD_CONTAINER (the container's name; a lane gives its prefix),
# SPARKY_CONTAINER_IDS (optional): a file that receives the container's full ID before it is removed.
# The i386 twins come from this build's +lc1 .dsc: build-i386.sh.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd -P)
. "$HERE/../../repo/build-provenance.sh"
. "$HERE/versions.sh"
[ $# -ge 1 ] && [ $# -le 2 ] || { sed -n '/^# Usage/,/^#   PREVIOUS_DIR/p' "$0" >&2; exit 2; }
: "${SPARKY_LC_ARCHIVE_DIR:?the folder of the link gate (sources.json and its keyrings); see sparky-os/lean/archive.md}"
WORK=$(mkdir -p "$1" && cd "$1" && pwd -P)
[ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 2; }
ARCHIVE=$(cd "$SPARKY_LC_ARCHIVE_DIR" && pwd -P)
[ -f "$ARCHIVE/sources.json" ] || { echo "$ARCHIVE has no sources.json" >&2; exit 2; }
IMAGE=${SPARKY_BUILD_IMAGE:-debian:testing}
[ "$(docker image inspect --format '{{.Architecture}}' "$IMAGE")" = amd64 ] || { echo "$IMAGE is not an amd64 image" >&2; exit 2; }
name=${SPARKY_BUILD_CONTAINER:-pipewire-build-amd64-$$}
extra=() inner_env=()
if [ $# -eq 2 ]; then
	extra+=(--mount "type=bind,src=$(cd "$2" && pwd -P),dst=/prev,readonly"); inner_env+=(SPARKY_LC_PREVIOUS_DIR=/prev)
fi
if [ -n "${SOURCE_INPUT:-}" ]; then
	extra+=(--mount "type=bind,src=$(cd "$SOURCE_INPUT" && pwd -P),dst=/source-input,readonly"); inner_env+=(SOURCE_INPUT=/source-input)
fi
# SPARKY_EDITION_REPO: the edition's published tree, for the FFmpeg the converter links (edition-sources.sh)
if [ -n "${SPARKY_EDITION_REPO:-}" ]; then
	extra+=(--mount "type=bind,src=$(cd "$SPARKY_EDITION_REPO" && pwd -P),dst=/edition,readonly")
fi
sparky_provenance_init "$IMAGE"
printf '%s\n' "$SOURCE_DATE_EPOCH" >"$WORK/source-date-epoch.txt"
docker run --name "$name" --pull=never --ulimit core=1 --cpus 4 --memory 12g \
	--security-opt seccomp=unconfined --security-opt apparmor=unconfined --security-opt systempaths=unconfined \
	"${SPARKY_PROV_ARGS[@]}" "${extra[@]}" \
	--mount "type=bind,src=$ARCHIVE,dst=/archive,readonly" --mount "type=bind,src=$WORK,dst=/work" \
	--mount "type=bind,src=$HERE/../..,dst=/toolkit,readonly" \
	--mount type=bind,src=/etc/ssl/certs/ca-certificates.crt,dst=/run/host-ca.crt,readonly \
	--mount "type=bind,src=$HERE/../../../tools/https-only-apt.sh,dst=/run/https-only-apt.sh,readonly" \
	-e OWNER="$(id -u):$(id -g)" -e DEBIAN_VERSION="$DEBIAN_VERSION" -e INNER_ENV="${inner_env[*]}" \
	"$IMAGE" bash -c '
	set -euo pipefail
	trap "chown -R \"$OWNER\" /work" EXIT
	export DEBIAN_FRONTEND=noninteractive
	sh /run/https-only-apt.sh
	sh /toolkit/packages/pipewire-stereo-61/edition-sources.sh
	sed -i "s/^Types: deb\$/Types: deb deb-src/" /etc/apt/sources.list.d/debian.sources
	apt-get -qq update --error-on=any
	# devscripts: lean.debian_prepare writes its changelog entry with dch; it also adds the Lean Code checks own build
	# dependencies (node-acorn, nodejs, perl, python3-yaml) to the prepared source after these are installed
	apt-get -y --no-install-recommends install build-essential dpkg-dev devscripts fakeroot python3 bubblewrap \
		node-acorn nodejs perl python3-yaml >/work/tools.log 2>&1 ||
		{ tail -20 /work/tools.log; exit 1; }
	apt-get -y --no-install-recommends build-dep "pipewire=$DEBIAN_VERSION" >/work/build-dep.log 2>&1 ||
		{ tail -40 /work/build-dep.log; exit 1; }
	# the FFmpeg the converter links: the development packages of the edition (edition-sources.sh), not in the build-dep of Debian
	if [ -d /edition/dists ]; then
		apt-get -y --no-install-recommends install libavcodec-dev libavfilter-dev libavutil-dev libswscale-dev >>/work/build-dep.log 2>&1 ||
			{ tail -40 /work/build-dep.log; exit 1; }
	fi
	dpkg-query -W -f="\${Package}\t\${Version}\t\${Architecture}\n" >/work/build-environment.tsv
	id -u builder >/dev/null 2>&1 || useradd --create-home --uid 1000 builder
	mkdir -p /work/out /work/link-scratch
	chown -R builder:builder /work
	# shellcheck disable=SC2086
	runuser -u builder -- env OUT=/work/out SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json SPARKY_LC_SCRATCH=/work/link-scratch \
		$INNER_ENV bash /toolkit/packages/pipewire-stereo-61/build.sh >/work/build.log 2>&1 || { tail -60 /work/build.log; exit 1; }
	rm -rf /work/out/source /work/link-scratch' || status=$?
[ -z "${SPARKY_CONTAINER_IDS:-}" ] || docker inspect --format '{{.Id}}' "$name" >>"$SPARKY_CONTAINER_IDS"
docker rm "$name" >/dev/null
[ "${status:-0}" = 0 ] || { echo "the build failed (exit $status): $WORK/build.log" >&2; exit 1; }
echo "pipewire $LC_VERSION amd64: $(ls "$WORK/out"/*.deb | wc -l) packages in $WORK/out"
