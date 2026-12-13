#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright 2026 Daniel Campos Ramos
# Makes the image build-amd64.sh builds ktextaddons in, with no network: a Debian testing container with the edition's
# published tree pinned first, deb-multimedia beside Debian (its keyring from the tree), the tools the recipe and the
# Lean Code checks need, abidiff for the ABI comparison, and Debian's build dependencies of the source build.sh takes,
# all fetched over HTTPS (tools/https-only-apt.sh), then committed as an image (row 1229, after kamoso's build-amd64.sh).
# Usage: builder.sh IMAGE_NAME SOURCE_DIR LOG_DIR
#   IMAGE_NAME  the image to make (a lane gives its prefix), for example kt1229-builder:20261213
#   SOURCE_DIR  the folder holding Debian's ktextaddons_2.3.0-2.dsc and its archives (its sum is checked here)
#   LOG_DIR     a new folder for the logs and the list of what the image holds
# SPARKY_EDITION_REPO (required): the edition's published tree (dists/, pool/, sparky-stereo-repo.asc), mounted at /repo.
# SPARKY_BUILD_IMAGE (default debian:testing, amd64): the base. SPARKY_CONTAINER_IDS (optional): receives the container's ID.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd -P)
[ $# -eq 3 ] || { sed -n '/^# Usage/,/^#   LOG_DIR/p' "$0" >&2; exit 2; }
NAME=$1
SOURCE=$(cd "$2" && pwd -P)
LOGS=$(mkdir -p "$3" && cd "$3" && pwd -P)
[ -z "$(ls -A "$LOGS")" ] || { echo "$LOGS is not empty" >&2; exit 2; }
: "${SPARKY_EDITION_REPO:?the published tree of the edition (dists/ and pool/)}"
REPO=$(cd "$SPARKY_EDITION_REPO" && pwd -P)
[ -f "$REPO/sparky-stereo-repo.asc" ] || { echo "$REPO has no sparky-stereo-repo.asc" >&2; exit 2; }
sum=$(sed -n "s/^printf '%s  %s\\\\n' \([0-9a-f]\{64\}\) \"\$SOURCE_DSC\".*/\1/p" "$HERE/build.sh")
[ -n "$sum" ] || { echo "build.sh names no source sum: read it" >&2; exit 2; }
dsc=$(cd "$SOURCE" && ls ktextaddons_*.dsc)
printf '%s  %s\n' "$sum" "$SOURCE/$dsc" | sha256sum -c - >/dev/null || { echo "$SOURCE/$dsc is not the source build.sh names" >&2; exit 2; }
IMAGE=${SPARKY_BUILD_IMAGE:-debian:testing}
[ "$(docker image inspect --format '{{.Architecture}}' "$IMAGE")" = amd64 ] || { echo "$IMAGE is not an amd64 image" >&2; exit 2; }
container=${NAME%%:*}-make-$$
status=0
docker run --name "$container" --pull=never --ulimit core=1 --cpus 4 --platform linux/amd64 \
	--add-host repo.sparkyos.org:127.0.0.1 --add-host d2server:127.0.0.1 \
	--mount "type=bind,src=$REPO,dst=/repo,readonly" --mount "type=bind,src=$SOURCE,dst=/source,readonly" \
	--mount "type=bind,src=$LOGS,dst=/logs" \
	--mount type=bind,src=/etc/ssl/certs/ca-certificates.crt,dst=/run/host-ca.crt,readonly \
	--mount "type=bind,src=$HERE/../../../tools/https-only-apt.sh,dst=/run/https-only-apt.sh,readonly" \
	-e OWNER="$(id -u):$(id -g)" -e DSC="$dsc" \
	"$IMAGE" bash -c '
	set -euo pipefail
	trap "chown -R \"$OWNER\" /logs" EXIT
	export DEBIAN_FRONTEND=noninteractive
	sh /run/https-only-apt.sh
	rm -f /etc/apt/sources.list /etc/apt/apt.conf.d/docker-clean
	printf "Types: deb\nURIs: https://deb.debian.org/debian\nSuites: testing\nComponents: main\nSigned-By: /usr/share/keyrings/debian-archive-keyring.pgp\n" \
		>/etc/apt/sources.list.d/debian.sources
	apt-get -qq update --error-on=any
	# the tools first, from Debian: devscripts for dch in lean.debian_prepare; node-acorn, nodejs, perl and python3-yaml are
	# the Lean Code checks own build dependencies; bubblewrap for the link gate; gettext for msgfmt; abigail-tools for abidiff
	apt-get -y --no-install-recommends install build-essential dpkg-dev devscripts fakeroot python3 bubblewrap gnupg \
		node-acorn nodejs perl python3-yaml gettext lintian abigail-tools ca-certificates >/logs/tools.log 2>&1 ||
		{ tail -30 /logs/tools.log; exit 1; }
	mkdir -p /etc/apt/keyrings
	gpg --batch --dearmor --output /etc/apt/keyrings/sparky-stereo.gpg /repo/sparky-stereo-repo.asc
	printf "Types: deb\nURIs: file:/repo\nSuites: mashtabba\nComponents: main\nSigned-By: /etc/apt/keyrings/sparky-stereo.gpg\n" \
		>/etc/apt/sources.list.d/edition.sources
	printf "Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n" >/etc/apt/preferences.d/edition
	apt-get -qq update --error-on=any
	apt-get -y --no-install-recommends install deb-multimedia-keyring >>/logs/tools.log 2>&1 || { tail -20 /logs/tools.log; exit 1; }
	printf "Types: deb\nURIs: https://www.deb-multimedia.org\nSuites: forky\nComponents: main non-free\nSigned-By: /usr/share/keyrings/deb-multimedia-keyring.pgp\n" \
		>/etc/apt/sources.list.d/multimedia.sources
	apt-get -qq update --error-on=any
	date -u >/logs/index-time.txt
	grep -h "^Date:" /var/lib/apt/lists/*_InRelease >>/logs/index-time.txt
	# the edition builds are pinned first, as on an installed edition: where the base image holds a newer Debian
	# build (libglib2.0-0t64 on 2026-12-13), apt goes down to the edition build, and the list of those is kept
	apt-get -y --no-install-recommends --allow-downgrades build-dep "/source/$DSC" >/logs/build-dep.log 2>&1 ||
		{ tail -40 /logs/build-dep.log; exit 1; }
	sed -n "/^The following packages will be DOWNGRADED:/,/^[^ ]/p" /logs/build-dep.log >/logs/downgraded.txt
	dpkg-query -W -f="\${Package}\t\${Version}\t\${Architecture}\n" >/logs/builder-packages.tsv
	id -u builder >/dev/null 2>&1 || useradd --create-home --uid 1000 builder' || status=$?
[ -z "${SPARKY_CONTAINER_IDS:-}" ] || docker inspect --format '{{.Id}}' "$container" >>"$SPARKY_CONTAINER_IDS"
if [ "$status" = 0 ]; then
	docker commit --change 'CMD ["bash"]' "$container" "$NAME" >/dev/null
fi
docker rm "$container" >/dev/null
[ "$status" = 0 ] || { echo "the builder failed (exit $status): $LOGS" >&2; exit 1; }
echo "builder image $NAME: $(wc -l <"$LOGS/builder-packages.tsv") packages"
