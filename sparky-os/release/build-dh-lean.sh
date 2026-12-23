#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/10/25
# Copyright 2026 under the GNU GPL3 License
# Builds a new upstream source tree with its debian/ through the Lean Code toolkit, the way run-native-batch.py builds
# the inventoried sources: the authored source package first (dpkg-source -b), then, from that .dsc, lean.debian_prepare
# to VERSION (the +lc1 one), the build dependencies from Debian testing with the edition's repository pinned at 1001,
# dpkg-buildpackage -us -uc and lean.release check-debs. Nothing is installed on the host.
#
# Usage: build-dh-lean.sh WORK SOURCE_DIR VERSION REPO
#   WORK        folder holding SOURCE_DIR and its NAME_UPSTREAM.orig.tar.xz (and any NAME_UPSTREAM.orig-COMPONENT.tar.xz,
#               the additional upstream tarballs of a 3.0 (quilt) source, unpacked in SOURCE_DIR/COMPONENT); results land
#               in WORK/out
#   SOURCE_DIR  the unpacked upstream tree with our debian/ (a folder name inside WORK)
#   VERSION     the Lean Code version, debian/changelog's version plus +lc1
#   REPO        the edition's repository (a flat tree with dists/mashtabba), mounted read-only
# IMAGE (default sparky-lc-migration:20261020) and CPUS (default 4) can be set; REAL_DIR names the directory the unpacked
# source keeps when its build reads its version from it (plymouth: plymouth-26.134.222); EXTRA names a folder of .deb files not yet
# in the repository (a library built just before), offered to apt as a flat source above the repository.
# SPARKY_LC_ARCHIVE_DIR (required) is the link gate's folder, mounted at /archive: sources.json, the signed public archives
# with keyring paths under /archive (sparky-os/lean/archive.md), and those keyrings. lean.debhelper runs the link and start
# gate when the packages are built, and it refuses to run without it. SPARKY_LC_PREVIOUS_DIR, when set, is a folder of the
# earlier +lc1 builds the gate compares with (mounted at /prev).
# PRESERVE_PLAN names a file inside WORK, as the container sees it (/work/...), with the source's Lean Code preserve plan.
# The steps inside the container are build-dh-lean-inner.sh.
# Last update 2026/12/01
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
# the https-only apt helper must be a file: Docker makes a missing bind source an empty directory, and sh given a
# directory exits 0, so a sparse checkout without tools/ would let the container's apt fetch over plain http
[ -f "$HERE/../../tools/https-only-apt.sh" ] || { echo "$HERE/../../tools/https-only-apt.sh is not a file (check out tools/): no build without the https-only apt guard" >&2; exit 2; }
. "$HERE/../repo/build-provenance.sh"
WORK=$(realpath "${1:?work folder}") SRC=${2:?source folder} VERSION=${3:?lc1 version} REPO=$(realpath "${4:?repository}")
IMAGE=${IMAGE:-sparky-lc-migration:20261020}
[ -d "$WORK/$SRC/debian" ] || { echo "no $WORK/$SRC/debian" >&2; exit 2; }
ARCHIVE=$(realpath "${SPARKY_LC_ARCHIVE_DIR:?set SPARKY_LC_ARCHIVE_DIR to the link gate folder: sources.json and its keyrings, mounted at /archive (sparky-os/lean/archive.md)}")
[ -f "$ARCHIVE/sources.json" ] || { echo "no $ARCHIVE/sources.json" >&2; exit 2; }
PREV_MOUNT=() PREV_ENV=()
if [ -n "${SPARKY_LC_PREVIOUS_DIR:-}" ]; then
	PREV_MOUNT=(-v "$(realpath "$SPARKY_LC_PREVIOUS_DIR")":/prev:ro) PREV_ENV=(-e SPARKY_LC_PREVIOUS_DIR=/prev)
fi
mkdir -p "$WORK/out"
# A source is dated by its own newest changelog entry, never by the clock (ORDER 421b); the build record says so.
SOURCE_DATE_EPOCH=$(python3 "$HERE/../repo/reproducible.py" changelog "$WORK/$SRC/debian/changelog")
export SOURCE_DATE_EPOCH SPARKY_SOURCE_DATE_BASIS="the newest changelog entry of $SRC"
sparky_provenance_init "$IMAGE"
NAME=${SPARKY_CONTAINER_PREFIX:+$SPARKY_CONTAINER_PREFIX-}lean-dh-$(basename "$SRC" | sed 's/[^A-Za-z0-9_.-]/-/g')
EXTRA_MOUNT=()
[ -n "${EXTRA:-}" ] && EXTRA_MOUNT=(-v "$(realpath "$EXTRA")":/extra-debs:ro)
# the gate isolates each case with bubblewrap, which needs an unmasked /proc: only the build user's own container has one
# (repo/build-provenance.sh; skill edition-packaging, the-build-launcher-and-the-host.md)
sparky_build_user_init
sparky_build_serve docker run --ulimit core=1 --rm --name "$NAME" --platform linux/amd64 --cpus "${CPUS:-4}" --memory 8g \
	"${SPARKY_PROV_ARGS[@]}" -e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH=/work/link-scratch -v "$ARCHIVE":/archive:ro \
	"${PREV_MOUNT[@]}" "${PREV_ENV[@]}" \
	-v "$WORK":/work -v "$HERE/..":/toolkit:ro -v "$REPO":/repo:ro "${EXTRA_MOUNT[@]}" \
	-e SRC="$SRC" -e VERSION="$VERSION" -e REAL_DIR="${REAL_DIR:-}" -e PRESERVE_PLAN="${PRESERVE_PLAN:-}" -e OWNER="$(id -u):$(id -g)" -v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$HERE/../../tools/https-only-apt.sh":/run/https-only-apt.sh:ro "$IMAGE" bash /toolkit/release/build-dh-lean-inner.sh
