#!/bin/bash
# Sparky Stereo OS: builds dpkg 1.23.12+stereo3d1+lc1 (dpkg, dpkg-dev, libdpkg-perl, libdpkg-dev, dselect and their
# Lean Code HR companions) from Debian's dpkg 1.23.12 source package, with patches/ (the Lean Code shared-file and conffile checks
# and their functional tests, ORDER 363 and ORDER 376) and changelog-1.23.12-stereo3d1.txt.
# Created by Daniel Ramos (Capitain Jack) 2026/11/03
# Copyright 2026 under the GNU GPL3 License
# Usage: build.sh WORK SOURCE_DIR   (SOURCE_DIR: the folder holding Debian's dpkg_1.23.12.dsc and dpkg_1.23.12.tar.xz, as
#   apt-get source downloads them; WORK: a new or empty folder)
# The candidates and their SHA256SUMS land in WORK/out; dpkg's test suites' logs in WORK (build.log, functional.log). Run
# Lean Code's link and start gate (python3 -m lean.release check-link) on WORK/out's archives afterwards.
# Last update 2026/12/24
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/../../repo/build-provenance.sh"
WORK=$(mkdir -p "$1" && cd "$1" && pwd)
SRC=$(cd "$2" && pwd)
: "${BUILD_IMAGE:=sparky-lc-migration:20261020}"
[ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 1; }
name=${SPARKY_CONTAINER_PREFIX:+$SPARKY_CONTAINER_PREFIX-}dpkg-build-$$
sparky_provenance_init "$BUILD_IMAGE"
docker run --ulimit core=1 "${SPARKY_PROV_ARGS[@]}" -d --name "$name" --cpus "${CPUS:-4}" --memory 16g --platform linux/amd64 \
	-v "$WORK":/work -v "$SRC":/src:ro -v "$HERE/../..":/toolkit:ro -v "$HERE":/tools:ro \
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$HERE/../../../tools/https-only-apt.sh":/run/https-only-apt.sh:ro \
	"$BUILD_IMAGE" bash -c 'sh /run/https-only-apt.sh && bash /tools/build-in-container.sh > /work/container.log 2>&1' >/dev/null
status=$(docker wait "$name")
docker rm "$name" >/dev/null
[ "$status" = 0 ] || { echo "the build failed (exit $status): $WORK/container.log" >&2; exit 1; }
mkdir -p "$WORK/out/source"
cp "$WORK"/lc/*+lc1_*.deb "$WORK/out/"
cp "$WORK"/lc/dpkg_1.23.12+stereo3d1+lc1.dsc "$WORK"/lc/dpkg_1.23.12+stereo3d1+lc1.tar.xz "$WORK/out/source/"
(cd "$WORK/out" && find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
