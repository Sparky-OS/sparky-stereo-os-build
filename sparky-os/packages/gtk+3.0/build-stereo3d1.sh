#!/bin/bash
# Sparky Stereo OS: builds gtk+3.0 3.24.52-3+stereo3d1+lc1 from Debian's 3.24.52-3 source package (kept for the record of
# +stereo3d1; build.sh builds the successors).
# (+stereo3d2 and later will be successors of the published source: release/build-from-lc-dsc.sh.)
# Created by Daniel Ramos (Capitain Jack) 2026/11/26
# Copyright 2026 under the GNU GPL3 License
# Source package once (the stereo GtkGLArea patches after Debian's series, the changelog entry), then the Lean Code source,
# then the build with the link and start gate against Debian's 3.24.52-3 build (queue row 137, milestone 4). Debian's own
# test suite is not run here: the proof runs GTK's suite before and after the patches, as Debian's build runs it.
# Candidates stay in WORK. A guard stops the build below 12 GB free on / or 10 GB on the WORK disk.
# Usage: build.sh WORK PREVIOUS_DIR SOURCE_DIR   (PREVIOUS_DIR: a folder holding Debian's gtk+3.0 3.24.52-3 binary packages;
#   SOURCE_DIR: the folder holding Debian's gtk+3.0_3.24.52-3.dsc, its debian.tar.xz and the orig tarball, checked
#   against Debian testing's signed Sources index)
# Workstation paths come from the local configuration: sparky-os/config/build.conf.example.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/../../repo/build-provenance.sh"
. "$HERE/../../config/local-config.sh"
sparky_need SPARKY_REPO_DIR
# The link gate's archive list is the recipe's own (archive-sources.json: Debian testing, deb-multimedia for the media libraries, the edition's tree as file:/repo), with the public keyrings copied
# beside it; SPARKY_LC_ARCHIVE_DIR still wins when the local configuration names one.
if [ -z "${SPARKY_LC_ARCHIVE_DIR:-}" ]; then
	SPARKY_LC_ARCHIVE_DIR=$(mktemp -d)
	trap 'rm -rf "$SPARKY_LC_ARCHIVE_DIR"' EXIT
	cp "$HERE/archive-sources.json" "$SPARKY_LC_ARCHIVE_DIR/sources.json"
	cp /usr/share/keyrings/debian-archive-keyring.pgp /usr/share/keyrings/deb-multimedia-keyring.pgp "$SPARKY_LC_ARCHIVE_DIR/"
	cp "$SPARKY_REPO_DIR/sparky-stereo-repo.asc" "$SPARKY_LC_ARCHIVE_DIR/"
fi
WORK=$(mkdir -p "$1" && cd "$1" && pwd)
PREV=$(cd "$2" && pwd)
SRC=$(cd "$3" && pwd)
[ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 1; }
name=${SPARKY_CONTAINER_PREFIX:-gtk3}-build-$$
sparky_provenance_init sparky-lc-migration:20261020
sparky_build_user_init
docker run --ulimit core=1 -d --name "$name" --cpus 4 --platform linux/amd64 \
	"${SPARKY_PROV_ARGS[@]}" -e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH=/work/link-scratch -v "$SPARKY_LC_ARCHIVE_DIR":/archive:ro \
	-v "$WORK":/work -v "$SRC":/src:ro \
	-v "$SPARKY_REPO_DIR":/repo:ro -v "$PREV":/prev:ro -v "$HERE/../..":/toolkit:ro -v "$HERE":/tools:ro \
	-v "$HERE/patches":/patches:ro \
	-v /usr/share/keyrings/deb-multimedia-keyring.pgp:/usr/share/keyrings/deb-multimedia-keyring.pgp:ro \
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$HERE/../../../tools/https-only-apt.sh":/run/https-only-apt.sh:ro \
	sparky-lc-migration:20261020 bash -c 'sh /run/https-only-apt.sh && bash /tools/build-in-container.sh > /work/build.log 2>&1' >/dev/null
sparky_build_serve docker wait "$name" > /dev/null &
ended=$!
guard=ok
while kill -0 "$ended" 2> /dev/null; do      # to the container's end: a question to Docker without an answer ends no guard
	root=$(df -BG --output=avail / | tail -1 | tr -dc 0-9)
	disk=$(df -BG --output=avail "$WORK" | tail -1 | tr -dc 0-9)
	if [ "$root" -lt 12 ] || [ "$disk" -lt 10 ]; then
		[ "$guard" = stopped ] || echo "stopping the build: / has ${root} GB and $WORK ${disk} GB free" >&2
		guard=stopped
		docker kill "$name" >/dev/null || true      # asked again in 5 s when Docker did not answer
	fi
	sleep 5
done
status=$(docker wait "$name")
docker rm "$name" >/dev/null
[ "$guard" = ok ] && [ "$status" = 0 ] || { echo "the build failed (exit $status, guard $guard): $WORK/build.log" >&2; exit 1; }
