#!/bin/bash
# A core limit of exactly 1 suppresses the piped core helper; a zero limit does not.
# Sparky Stereo OS: builds the edition's successor of a Debian source package: Debian's source, the recipe's patches
# appended to its series, one changelog entry, the Lean Code source, then the build with the link and start gate.
# Created by Daniel Ramos (Capitain Jack) 2026/11/28
# Copyright 2026 under the GNU GPL3 License
# Usage: build.sh RECIPE WORK SOURCE_DIR DSC PREVIOUS_DIR
#   RECIPE: the package's recipe folder (patches/series: patch paths under sparky-os, in order; changelog.txt: the entry,
#   "NAME (VERSION) unstable; urgency=medium" first); WORK: an empty job folder; SOURCE_DIR: the folder holding Debian's
#   .dsc and every file it names; DSC: the .dsc's name; PREVIOUS_DIR: the predecessor .deb files for the link gate.
# Settings: SPARKY_LC_ARCHIVE_DIR (mounted at /archive: sources.json and its public keyrings), SPARKY_PUBLISHED_TREE (the
#   signed published tree, read only), SPARKY_BUILD_IMAGE (debian:testing with build-essential, devscripts, python3 and the
#   Lean Code checks' tools), DSC_SHA256 (the .dsc's checksum as Debian's signed Sources index gives it).
# Optional: CONTAINER_IDS (a file: the container's full ID is appended), PREFIX (container names).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/../../repo/build-provenance.sh"
: "${SPARKY_LC_ARCHIVE_DIR:?}" "${SPARKY_PUBLISHED_TREE:?}" "${SPARKY_BUILD_IMAGE:?}" "${DSC_SHA256:?}"
[ $# -eq 5 ] || { sed -n '/^# Usage/,/^# Settings/p' "$0" | sed 's/^# \?//' >&2; exit 2; }
RECIPE=$(cd "$1" && pwd); WORK=$(mkdir -p "$2" && cd "$2" && pwd); SRC=$(cd "$3" && pwd); DSC=$4; PREV=$(cd "$5" && pwd)
NAME=${DSC%%_*}
[ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 1; }
sparky_provenance_init "$SPARKY_BUILD_IMAGE" "$RECIPE"
CNAME=${PREFIX:-sparky}-successor-$NAME-$$
docker create --ulimit core=1 --name "$CNAME" --cpus 4 --platform linux/amd64 "${SPARKY_PROV_ARGS[@]}" \
	--security-opt seccomp=unconfined --security-opt apparmor=unconfined --security-opt systempaths=unconfined \
	-e DSC="$DSC" -e DSC_SHA256="$DSC_SHA256" -e NAME="$NAME" \
	-e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH=/work/link-scratch \
	-v "$SPARKY_LC_ARCHIVE_DIR":/archive:ro -v "$SPARKY_PUBLISHED_TREE":/repo:ro \
	-v "$WORK":/work -v "$SRC":/src:ro -v "$PREV":/prev:ro -v "$RECIPE":/recipe:ro \
	-v "$HERE/../..":/toolkit:ro -v "$HERE":/tools:ro \
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$HERE/../../../tools/https-only-apt.sh":/run/https-only-apt.sh:ro \
	"$SPARKY_BUILD_IMAGE" bash -c 'sh /run/https-only-apt.sh && bash /tools/build-in-container.sh > /work/container.log 2>&1' >/dev/null
[ -z "${CONTAINER_IDS:-}" ] || docker inspect -f '{{.Id}}' "$CNAME" >>"$CONTAINER_IDS"
status=0
docker start -a "$CNAME" >/dev/null || status=$?
docker rm "$CNAME" >/dev/null
[ "$status" = 0 ] || { echo "the build failed ($status): $WORK/container.log" >&2; exit "$status"; }
ls "$WORK/lc"
