#!/bin/bash
# Sparky Stereo OS: builds boot-repair 4ppa200+stereo3d2+lc1 from SparkyLinux's 4ppa200 source package (queue row 890).
# Created by Daniel Ramos (Capitain Jack) 2026/12/18
# Copyright 2026 under the GNU GPL3 License
# The shape of packages/calamares (a patch folder, a run script that mounts the recipe and the source) and of
# packages/librsvg (a raw source made into the +stereo3d1 source, then the Lean Code source, then the build).
# Usage: build.sh WORK SRC_DIR
#   WORK     an empty folder: the sources, the lc source, the .deb files, .changes, .buildinfo and the build record land in WORK/s1 and WORK/lc
#   SRC_DIR  the folder holding boot-repair_4ppa200.dsc and boot-repair_4ppa200.tar.xz (from the pool of repo.sparkylinux.org; build-in-container.sh checks their sha256)
# Needs SPARKY_LC_ARCHIVE_DIR (the link gate's folder: sources.json and the keyrings it names, sparky-os/lean/archive.md)
# (SPARKY_PUBLISHED_TREE, optional: the published tree, mounted read only at /repo for a sources.json that names file:/repo)
# and an image with the build tools: IMAGE (default sparky-lc-migration:20261020; a lane builds its own from debian:testing with build-essential, debhelper, devscripts, dpkg-dev, fakeroot, python3, python3-yaml, bubblewrap, nodejs, node-acorn, perl, gcc, quilt, patch, xz-utils).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/../../repo/build-provenance.sh"
: "${SPARKY_LC_ARCHIVE_DIR:?the folder of the link gate, mounted at /archive: sources.json and the public keyrings it names; see sparky-os/lean/archive.md}"
[ $# -eq 2 ] || { sed -n '/^# Usage/,/^# and an image/p' "$0" | sed 's/^# \?//' >&2; exit 2; }
WORK=$(mkdir -p "$1" && cd "$1" && pwd)
SRC=$(cd "$2" && pwd)
IMG=${IMAGE:-sparky-lc-migration:20261020}
[ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 1; }
name=${SPARKY_CONTAINER_PREFIX:+$SPARKY_CONTAINER_PREFIX-}boot-repair-build
REPO_MOUNT=(); [ -z "${SPARKY_PUBLISHED_TREE:-}" ] || REPO_MOUNT=(-v "$(realpath "$SPARKY_PUBLISHED_TREE")":/repo:ro)
sparky_provenance_init "$IMG"
docker run --ulimit core=1 --rm --name "$name" --cpus "${CPUS:-4}" --platform linux/amd64 \
	--security-opt seccomp=unconfined --security-opt apparmor=unconfined --security-opt systempaths=unconfined \
	"${SPARKY_PROV_ARGS[@]}" -e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH=/work/link-scratch \
	-v "$SPARKY_LC_ARCHIVE_DIR":/archive:ro -v "$WORK":/work -v "$SRC":/src:ro -v "$HERE/../..":/toolkit:ro -v "$HERE":/tools:ro \
	-v "$HERE/patches":/patches:ro "${REPO_MOUNT[@]}" \
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$HERE/../../../tools/https-only-apt.sh":/run/https-only-apt.sh:ro \
	"$IMG" bash -c 'sh /run/https-only-apt.sh && bash /tools/build-in-container.sh > /work/build.log 2>&1' ||
	{ echo "the build failed: $WORK/build.log" >&2; exit 1; }
ls "$WORK"/lc/*.deb
