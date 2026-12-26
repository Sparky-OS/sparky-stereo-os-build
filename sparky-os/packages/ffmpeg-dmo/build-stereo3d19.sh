#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Build ffmpeg-dmo +stereo3d19 for one architecture from its one source package.
# Usage: build-stereo3d19.sh ARCH IMAGE WORK PUBLISHED_REPOSITORY
#   ARCH    amd64 (with the Architecture: all packages) or i386
#   IMAGE   a build image of that architecture (sparky-lc-migration:20261020 or :20261020-i386)
#   WORK    holds source/ (what make-source-stereo3d19.py wrote), previous-ARCH/ (the published +stereo3d18 packages of
#           ARCH, which the link gate compares with) and previous-siblings-ARCH/ (libshine3 for ARCH: the published
#           packages need it and Debian testing no longer has it, so the gate's earlier view gets it as a file)
# The packages, .buildinfo, .changes and build record land in WORK/build-ARCH, the built tree stays in WORK/build-ARCH/tree
# and the container stays too, so that FATE can run in the root the packages were built in.
# CPUS (default 4) bounds the container; SPARKY_CONTAINER_PREFIX starts its name.
set -euo pipefail
[ "$#" = 4 ] || { sed -n '3,14p' "$0" >&2; exit 2; }
HERE=$(cd "$(dirname "$0")" && pwd)
ARCH=$1 IMAGE=$2 WORK=$(realpath "$3") REPO=$(realpath "$4")
case $ARCH in amd64) PLATFORM=linux/amd64 FLAGS=-b ;; i386) PLATFORM=linux/386 FLAGS=-B ;; *) echo "unknown architecture $ARCH" >&2; exit 2 ;; esac
[ -f "$HERE/../../../tools/https-only-apt.sh" ] || { echo "tools/https-only-apt.sh is missing" >&2; exit 2; }
DSC=$(cd "$WORK/source" && ls ffmpeg-dmo_*+stereo3d19+lc1.dsc)
for d in "previous-$ARCH" "previous-siblings-$ARCH"; do
	ls "$WORK/$d"/*.deb >/dev/null || { echo "$WORK/$d holds no package" >&2; exit 2; }
done
[ ! -e "$WORK/build-$ARCH" ] || { echo "$WORK/build-$ARCH exists" >&2; exit 2; }
mkdir -p "$WORK/build-$ARCH"
. "$HERE/../../repo/build-provenance.sh"
# the build carries its source's own date
tar -xJOf "$WORK/source/${DSC%.dsc}.debian.tar.xz" debian/changelog > "$WORK/changelog-$ARCH"
SOURCE_DATE_EPOCH=$(python3 "$HERE/../../repo/reproducible.py" changelog "$WORK/changelog-$ARCH")
export SOURCE_DATE_EPOCH SPARKY_SOURCE_DATE_BASIS="the newest changelog entry of $DSC"
sparky_provenance_init "$IMAGE" "$HERE"
sparky_build_user_init
sparky_build_serve docker run --name "${SPARKY_CONTAINER_PREFIX:-ffmpeg}-ffmpeg19-$ARCH" --pull=never \
	--platform "$PLATFORM" --cpus "${CPUS:-4}" --ulimit core=1 "${SPARKY_PROV_ARGS[@]}" \
	-e DEBFULLNAME='Daniel Ramos (Capitain Jack)' -e DEBEMAIL=Capitain_Jack@yahoo.com \
	-e ARCH="$ARCH" -e FLAGS="$FLAGS" -e DSC="$DSC" \
	--mount "type=bind,src=$WORK/build-$ARCH,dst=/work" --mount "type=bind,src=$WORK,dst=/inputs,readonly" \
	--mount "type=bind,src=$REPO,dst=/repo,readonly" --mount "type=bind,src=$HERE,dst=/recipe,readonly" \
	--mount type=bind,src=/etc/ssl/certs/ca-certificates.crt,dst=/run/host-ca.crt,readonly \
	--mount "type=bind,src=$HERE/../../../tools/https-only-apt.sh,dst=/run/https-only-apt.sh,readonly" \
	"$IMAGE" bash /recipe/build-stereo3d19-in-container.sh
