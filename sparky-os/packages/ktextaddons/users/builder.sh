#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright 2026 Daniel Campos Ramos
# Makes the image the users of ktextaddons are rebuilt in with no network (row 1229): the ktextaddons builder image
# (../builder.sh: Debian testing over HTTPS, deb-multimedia, the edition's published tree pinned first, the Lean Code tools)
# plus the edition's ktextaddons 2.3.0 from its stage, served as one more "Sparky Stereo OS" source, and Debian's build
# dependencies of every source named, fetched over HTTPS (tools/https-only-apt.sh), then committed as an image.
# Usage: builder.sh IMAGE_NAME SOURCE_DIR KTEXTADDONS_STAGE LOG_DIR SOURCE...
#   IMAGE_NAME          the image to make (a lane gives its prefix)
#   SOURCE_DIR          the folder holding Debian's source packages (each recipe's source.sha256 is checked here)
#   KTEXTADDONS_STAGE   the stage of the edition's ktextaddons 2.3.0 (its SHA256SUMS is checked)
#   LOG_DIR             a new folder for the logs and the list of what the image holds
#   SOURCE...           recipe folder names under sparky-os/packages (pim-sieve-editor kdepim-addons libksieve)
# BASE_IMAGE (required): the ktextaddons builder image. SPARKY_EDITION_REPO (required): the published tree, at /repo.
# SPARKY_CONTAINER_IDS (optional): receives the container's ID.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd -P)
[ $# -ge 5 ] || { sed -n '/^# Usage/,/^#   SOURCE\.\.\./p' "$0" >&2; exit 2; }
NAME=$1
SOURCE=$(cd "$2" && pwd -P)
STAGE=$(cd "$3" && pwd -P)
LOGS=$(mkdir -p "$4" && cd "$4" && pwd -P)
shift 4
[ -z "$(ls -A "$LOGS")" ] || { echo "$LOGS is not empty" >&2; exit 2; }
: "${BASE_IMAGE:?the ktextaddons builder image}" "${SPARKY_EDITION_REPO:?the published tree of the edition}"
REPO=$(cd "$SPARKY_EDITION_REPO" && pwd -P)
(cd "$STAGE" && sha256sum --check --quiet SHA256SUMS) || { echo "$STAGE differs from its SHA256SUMS" >&2; exit 2; }
dscs=()
for s in "$@"; do
	(cd "$SOURCE" && sha256sum --check --quiet "$HERE/../../$s/source.sha256") || { echo "$s: source differs from source.sha256" >&2; exit 2; }
	dscs+=("$(cd "$SOURCE" && ls "${s}"_*.dsc)")
done
container=${NAME%%:*}-make-$$
status=0
docker run --name "$container" --pull=never --ulimit core=1 --cpus 4 --platform linux/amd64 \
	--add-host repo.sparkyos.org:127.0.0.1 --add-host d2server:127.0.0.1 \
	--mount "type=bind,src=$REPO,dst=/repo,readonly" --mount "type=bind,src=$SOURCE,dst=/source,readonly" \
	--mount "type=bind,src=$STAGE,dst=/stage,readonly" --mount "type=bind,src=$LOGS,dst=/logs" \
	--mount type=bind,src=/etc/ssl/certs/ca-certificates.crt,dst=/run/host-ca.crt,readonly \
	--mount "type=bind,src=$HERE/../../../../tools/https-only-apt.sh,dst=/run/https-only-apt.sh,readonly" \
	-e OWNER="$(id -u):$(id -g)" -e DSCS="${dscs[*]}" \
	"$BASE_IMAGE" bash -c '
	set -euo pipefail
	trap "chown -R \"$OWNER\" /logs" EXIT
	export DEBIAN_FRONTEND=noninteractive
	sh /run/https-only-apt.sh
	apt-get -qq update --error-on=any
	apt-get -y --no-install-recommends install apt-utils >/logs/tools.log 2>&1 || { tail -20 /logs/tools.log; exit 1; }
	# the stage as a source of the edition: its packages beside the published tree, at the edition pin
	mkdir -p /srv/stage-repo && cp /stage/*.deb /srv/stage-repo/
	cd /srv/stage-repo && apt-ftparchive packages . > Packages
	apt-ftparchive -o APT::FTPArchive::Release::Origin="Sparky Stereo OS" -o APT::FTPArchive::Release::Label="Sparky Stereo OS" \
		-o APT::FTPArchive::Release::Suite=mashtabba -o APT::FTPArchive::Release::Codename=mashtabba release . > Release
	printf "Types: deb\nURIs: file:/srv/stage-repo\nSuites: ./\nTrusted: yes\n" > /etc/apt/sources.list.d/stage.sources
	cd /
	apt-get -qq update --error-on=any
	date -u >/logs/index-time.txt
	grep -h "^Date:" /var/lib/apt/lists/*_InRelease >>/logs/index-time.txt
	apt-cache policy libktextaddons-dev >/logs/ktextaddons-policy.txt
	for d in $DSCS; do
		apt-get -y --no-install-recommends --allow-downgrades build-dep "/source/$d" >>/logs/build-dep.log 2>&1 ||
			{ tail -40 /logs/build-dep.log; exit 1; }
	done
	sed -n "/^The following packages will be DOWNGRADED:/,/^[^ ]/p" /logs/build-dep.log >/logs/downgraded.txt
	dpkg-query -W -f="\${Package}\t\${Version}\t\${Architecture}\n" >/logs/builder-packages.tsv
	grep -P "^libktextaddons-dev\t" /logs/builder-packages.tsv' || status=$?
[ -z "${SPARKY_CONTAINER_IDS:-}" ] || docker inspect --format '{{.Id}}' "$container" >>"$SPARKY_CONTAINER_IDS"
if [ "$status" = 0 ]; then
	docker commit --change 'CMD ["bash"]' "$container" "$NAME" >/dev/null
fi
docker rm "$container" >/dev/null
[ "$status" = 0 ] || { echo "the builder failed (exit $status): $LOGS" >&2; exit 1; }
echo "builder image $NAME: $(wc -l <"$LOGS/builder-packages.tsv") packages"
