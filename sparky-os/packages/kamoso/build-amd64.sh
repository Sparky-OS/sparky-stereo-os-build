#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright 2026 Daniel Campos Ramos
# Builds the edition's Kamoso for amd64 in a throwaway Debian testing container: the edition's published tree pinned first,
# deb-multimedia beside Debian, the stereo-layer and stereo-declare siblings build.sh checks, Debian's build dependencies
# and the ones build.sh adds, all as root; then build.sh as an ordinary user, with the Lean Code link gate.
# Usage: build-amd64.sh WORK LAYER DECLARE [PREVIOUS_DIR]
#   WORK          a new folder; the packages, the +lc1 source, the build record and the logs land in WORK/out and WORK
#   LAYER         a folder holding exactly the stereo-layer packages named in layer-*.sha256
#   DECLARE       a folder holding exactly the stereo-declare packages named in declare-*.sha256
#   PREVIOUS_DIR  the build this one follows (the published kamoso .deb), for the link gate to compare with
# SPARKY_LC_ARCHIVE_DIR (required): the link gate's sources.json and keyrings, mounted at /archive (sparky-os/lean/archive.md).
# SPARKY_EDITION_REPO (required): the edition's published tree, mounted at /repo (the gate's file:/repo and the build's
# edition packages: GStreamer's PipeWire and good plugins, Qt Multimedia, Kirigami).
# SPARKY_EDITION_SIBLINGS (optional): a folder of edition .deb files the link gate takes as supplied inputs, mounted at /siblings.
# Give sparky-stereo-apt of the published tree: its pins (Origin Sparky Stereo OS at 1001) are what an installed edition has, so
# the gate resolves the edition's Qt Multimedia and GStreamer builds while Debian testing carries a higher version of them
# (2026-12-17: Debian's qt6-multimedia 6.11.2-4 against the edition's 6.11.2-3+stereo3d22 made the previous Kamoso fail with an
# undefined QVideoFrameFormat::setStereoMode, a symbol only the edition's library has).
# SOURCE_INPUT (optional): a folder with Debian's kamoso_26.12.0-1 .dsc and archives instead of the deb-src index (Debian
# testing has moved on; snapshot.debian.org keeps them, and build.sh checks them against source.sha256 either way).
# SPARKY_BUILD_IMAGE (default debian:testing, amd64), SPARKY_BUILD_CONTAINER (the container's name; a lane gives its prefix),
# SPARKY_CONTAINER_IDS (optional): a file that receives the container's full ID before it is removed.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd -P)
. "$HERE/../../repo/build-provenance.sh"
[ $# -ge 3 ] && [ $# -le 4 ] || { sed -n '/^# Usage/,/^#   PREVIOUS_DIR/p' "$0" >&2; exit 2; }
: "${SPARKY_LC_ARCHIVE_DIR:?the folder of the link gate (sources.json and its keyrings); see sparky-os/lean/archive.md}"
: "${SPARKY_EDITION_REPO:?the published tree of the edition (dists/ and pool/)}"
WORK=$(mkdir -p "$1" && cd "$1" && pwd -P)
[ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 2; }
LAYER=$(cd "$2" && pwd -P); DECLARE=$(cd "$3" && pwd -P)
ARCHIVE=$(cd "$SPARKY_LC_ARCHIVE_DIR" && pwd -P)
[ -f "$ARCHIVE/sources.json" ] || { echo "$ARCHIVE has no sources.json" >&2; exit 2; }
REPO=$(cd "$SPARKY_EDITION_REPO" && pwd -P)
[ -d "$REPO/dists" ] || { echo "$REPO has no dists/" >&2; exit 2; }
IMAGE=${SPARKY_BUILD_IMAGE:-debian:testing}
[ "$(docker image inspect --format '{{.Architecture}}' "$IMAGE")" = amd64 ] || { echo "$IMAGE is not an amd64 image" >&2; exit 2; }
name=${SPARKY_BUILD_CONTAINER:-kamoso-build-amd64-$$}
extra=() inner_env=()
if [ $# -eq 4 ]; then
	extra+=(--mount "type=bind,src=$(cd "$4" && pwd -P),dst=/prev,readonly"); inner_env+=(SPARKY_LC_PREVIOUS_DIR=/prev)
fi
if [ -n "${SOURCE_INPUT:-}" ]; then
	extra+=(--mount "type=bind,src=$(cd "$SOURCE_INPUT" && pwd -P),dst=/source-input,readonly"); inner_env+=(SOURCE_INPUT=/source-input)
fi
if [ -n "${SPARKY_EDITION_SIBLINGS:-}" ]; then
	extra+=(--mount "type=bind,src=$(cd "$SPARKY_EDITION_SIBLINGS" && pwd -P),dst=/siblings,readonly"); inner_env+=(SPARKY_LC_SIBLINGS_FILE=/work/edition-siblings.txt)
fi
# the build dependencies build.sh adds to Debian's control, read from build.sh itself so the two never differ
added=$(sed -n "s/.*replace('Build-Depends:', 'Build-Depends: \(.*\),')\.replace('\\\\nDepends:'.*/\1/p" "$HERE/build.sh")
[ -n "$added" ] || { echo "build.sh names no added build dependencies (its control edit changed): read it" >&2; exit 2; }
sparky_provenance_init "$IMAGE"
printf '%s\n' "$SOURCE_DATE_EPOCH" >"$WORK/source-date-epoch.txt"
status=0
docker run --name "$name" --pull=never --ulimit core=1 --cpus 4 --memory 12g \
	--security-opt seccomp=unconfined --security-opt apparmor=unconfined --security-opt systempaths=unconfined \
	--add-host repo.sparkyos.org:127.0.0.1 \
	"${SPARKY_PROV_ARGS[@]}" "${extra[@]}" \
	--mount "type=bind,src=$ARCHIVE,dst=/archive,readonly" --mount "type=bind,src=$WORK,dst=/work" \
	--mount "type=bind,src=$REPO,dst=/repo,readonly" \
	--mount "type=bind,src=$LAYER,dst=/layer,readonly" --mount "type=bind,src=$DECLARE,dst=/declare,readonly" \
	--mount "type=bind,src=$HERE/../..,dst=/toolkit,readonly" \
	--mount type=bind,src=/etc/ssl/certs/ca-certificates.crt,dst=/run/host-ca.crt,readonly \
	--mount "type=bind,src=$HERE/../../../tools/https-only-apt.sh,dst=/run/https-only-apt.sh,readonly" \
	-e OWNER="$(id -u):$(id -g)" -e ADDED="$added" -e INNER_ENV="${inner_env[*]}" \
	"$IMAGE" bash -c '
	set -euo pipefail
	trap "chown -R \"$OWNER\" /work" EXIT
	export DEBIAN_FRONTEND=noninteractive
	sh /run/https-only-apt.sh
	sed -i "s/^Types: deb\$/Types: deb deb-src/" /etc/apt/sources.list.d/debian.sources
	printf "Types: deb\nURIs: file:/repo\nSuites: mashtabba\nComponents: main\nSigned-By: /archive/sparky-stereo-repo.gpg\n" \
		>/etc/apt/sources.list.d/edition.sources
	printf "Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n" >/etc/apt/preferences.d/edition
	printf "Types: deb\nURIs: https://www.deb-multimedia.org\nSuites: forky\nComponents: main non-free\nSigned-By: /archive/deb-multimedia-keyring.pgp\n" \
		>/etc/apt/sources.list.d/multimedia.sources
	apt-get -qq update --error-on=any
	# devscripts: lean.debian_prepare writes its changelog entry with dch; node-acorn, nodejs, perl and python3-yaml are the
	# Lean Code checks own build dependencies
	# xvfb and xauth: debian/rules runs the tests under xvfb-run, which build.sh makes stop the build when they fail
	apt-get -y --no-install-recommends install build-essential dpkg-dev devscripts fakeroot python3 bubblewrap \
		node-acorn nodejs perl python3-yaml xvfb xauth >/work/tools.log 2>&1 || { tail -20 /work/tools.log; exit 1; }
	# the siblings build.sh checks by version, before the build dependencies (they need them)
	apt-get -y --no-install-recommends install /layer/*.deb /declare/*.deb >/work/build-dep.log 2>&1 ||
		{ tail -40 /work/build-dep.log; exit 1; }
	if [ -d /source-input ]; then
		apt-get -y --no-install-recommends build-dep /source-input/kamoso_26.12.0-1.dsc >>/work/build-dep.log 2>&1 ||
			{ tail -40 /work/build-dep.log; exit 1; }
	else
		apt-get -y --no-install-recommends build-dep "kamoso=26.12.0-1" >>/work/build-dep.log 2>&1 ||
			{ tail -40 /work/build-dep.log; exit 1; }
	fi
	apt-get -y --no-install-recommends satisfy "$ADDED" >>/work/build-dep.log 2>&1 || { tail -40 /work/build-dep.log; exit 1; }
	if [ -d /siblings ]; then ls /siblings/*.deb >/work/edition-siblings.txt; fi
	dpkg-query -W -f="\${Package}\t\${Version}\t\${Architecture}\n" >/work/build-environment.tsv
	id -u builder >/dev/null 2>&1 || useradd --create-home --uid 1000 builder
	mkdir -p /work/out /work/link-scratch
	chown -R builder:builder /work
	# shellcheck disable=SC2086
	runuser -u builder -- env OUT=/work/out LAYER=/layer DECLARE=/declare SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json \
		SPARKY_LC_SCRATCH=/work/link-scratch QT_QPA_PLATFORM=offscreen $INNER_ENV \
		bash /toolkit/packages/kamoso/build.sh >/work/build.log 2>&1 || { tail -60 /work/build.log; exit 1; }
	rm -rf /work/out/source /work/link-scratch' || status=$?
[ -z "${SPARKY_CONTAINER_IDS:-}" ] || docker inspect --format '{{.Id}}' "$name" >>"$SPARKY_CONTAINER_IDS"
docker rm "$name" >/dev/null
[ "$status" = 0 ] || { echo "the build failed (exit $status): $WORK/build.log" >&2; exit 1; }
echo "kamoso amd64: $(ls "$WORK/out"/*.deb | wc -l) packages in $WORK/out"
