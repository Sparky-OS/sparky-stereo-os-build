#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/01
# Copyright 2026 under the GNU GPL3 License
# Sparky Stereo OS: Stereo Werkkzeug 0.9 (row 1012) built through the Lean Code toolkit's dh route: the upstream
# tarballs by make-orig.sh (fr_public at its pinned commit, and the eight font libraries as Debian's source packages
# unpack them; checked against origs.sha256), debian/ the tracked one at PACKAGING_COMMIT of CLONE, the preserve plan
# lean-preserve.json for the files read as text by the tree's own generators and checks.
# Usage: build.sh OUT CLONE FR_PUBLIC [PACKAGING_COMMIT]
#   OUT        an empty folder: the source package, the packages, the buildinfo, the changes and the build record
#   CLONE      the edition's build repository
#   FR_PUBLIC  a clone of github.com/Sparky-OS/fr_public that holds make-orig.sh's COMMIT
# Settings: SPARKY_SCRATCH (work folder), SPARKY_LC_ARCHIVE_DIR (the link gate's folder), REPO (the edition's tree,
# /var/tmp/sparky-repo-current), IMAGE (the build container, sparky-lc-migration:20261020), DEBIAN_SOURCES (a folder with
# the eight Debian sources; without it make-orig.sh fetches them from snapshot.debian.org), SPARKY_BUILD_IN_GUEST=1 to
# build in a QEMU guest (tools/recipe-in-guest/dh-lean-in-guest.sh, with its own settings) instead of two containers, of which
# the build user's has open system paths (skill edition-packaging, the-build-launcher-and-the-host.md).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=$(realpath -m "${1:?empty output folder}")
CLONE=$(realpath "${2:?clone of the build repository}")
FR=$(realpath "${3:?clone of Sparky-OS/fr_public}")
PACKAGING_COMMIT=$(git -C "$CLONE" rev-parse --verify "${4:-HEAD}^{commit}")
REPO=$(realpath "${REPO:-/var/tmp/sparky-repo-current}")
IMAGE=${IMAGE:-sparky-lc-migration:20261020}
UPV=0.9
mkdir -p "$OUT"
[ -z "$(ls -A "$OUT")" ] || { echo "$OUT is not empty" >&2; exit 1; }
git -C "$CLONE" diff --quiet "$PACKAGING_COMMIT" -- sparky-os/packages/stereo-werkkzeug || { echo "the recipe in $CLONE differs from $PACKAGING_COMMIT: commit first" >&2; exit 1; }
WORK=$(mktemp -d "${SPARKY_SCRATCH:?}/stereo-werkkzeug.XXXXXX")
trap 'chmod -R u+w "$WORK" 2>/dev/null; rm -rf "$WORK"' EXIT
SRC=stereo-werkkzeug-$UPV
# the upstream tarballs, in a container (the network only when the Debian sources are fetched)
NET=(--network none) SOURCES_MOUNT=() SOURCES_ARG=""
if [ -n "${DEBIAN_SOURCES:-}" ]; then SOURCES_MOUNT=(-v "$(realpath "$DEBIAN_SOURCES")":/debian-sources:ro); SOURCES_ARG=/debian-sources; else NET=(); fi
mkdir "$WORK/orig"
docker run --pull=never --rm --name "${SPARKY_CONTAINER_PREFIX:+$SPARKY_CONTAINER_PREFIX-}stereo-werkkzeug-orig" --platform linux/amd64 --cpus "${CPUS:-4}" --ulimit core=1 \
	"${NET[@]}" -v "$WORK/orig":/out -v "$HERE":/pkg:ro -v "$FR":/fr:ro "${SOURCES_MOUNT[@]}" -e OWNER="$(id -u):$(id -g)" -e SOURCES_ARG="$SOURCES_ARG" \
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$HERE/../../../tools/https-only-apt.sh":/run/https-only-apt.sh:ro "$IMAGE" bash -c '
set -euo pipefail
if [ -z "$SOURCES_ARG" ]; then
	sh /run/https-only-apt.sh
	export DEBIAN_FRONTEND=noninteractive
	apt-get -y update >/dev/null
	apt-get -y --no-install-recommends install git ca-certificates curl xz-utils dpkg-dev >/dev/null
fi
useradd --create-home --uid 1000 builder
chown builder:builder /out
runuser -u builder -- env HOME=/home/builder git config --global --add safe.directory /fr
runuser -u builder -- env HOME=/home/builder TMPDIR=/tmp bash /pkg/make-orig.sh /out /fr $SOURCES_ARG
chown -R "$OWNER" /out'
mkdir "$WORK/$SRC"
tar -xJf "$WORK/orig/stereo-werkkzeug_$UPV.orig.tar.xz" -C "$WORK/$SRC" --strip-components=1
for t in "$WORK"/orig/stereo-werkkzeug_"$UPV".orig-*.tar.xz; do
	c=${t##*.orig-}; c=${c%.tar.xz}
	mkdir "$WORK/$SRC/$c"
	tar -xJf "$t" -C "$WORK/$SRC/$c" --strip-components=1
done
mv "$WORK"/orig/*.tar.xz "$WORK"/
rmdir "$WORK/orig"
git -C "$CLONE" archive --format=tar "$PACKAGING_COMMIT" sparky-os/packages/stereo-werkkzeug/debian | tar -x -C "$WORK/$SRC" --strip-components=3
git -C "$CLONE" show "$PACKAGING_COMMIT:sparky-os/packages/stereo-werkkzeug/lean-preserve.json" >"$WORK/preserve-plan.json"
echo "packaging: $PACKAGING_COMMIT"
DEBV=$(dpkg-parsechangelog -l "$WORK/$SRC/debian/changelog" -S Version)
[ "${DEBV%-*}" = "$UPV" ] || { echo "debian/changelog is $DEBV, not $UPV" >&2; exit 1; }
export PRESERVE_PLAN=/work/preserve-plan.json
if [ "${SPARKY_BUILD_IN_GUEST:-}" = 1 ]; then
	SPARKY_BUILD_IMAGE=${SPARKY_BUILD_IMAGE:-$IMAGE} bash "$HERE/../../../tools/recipe-in-guest/dh-lean-in-guest.sh" "$WORK" "$SRC" "$DEBV+lc1" "$REPO"
else
	IMAGE=$IMAGE bash "$HERE/../../release/build-dh-lean.sh" "$WORK" "$SRC" "$DEBV+lc1" "$REPO"
fi
cp -a "$WORK"/out/. "$OUT"/
sync
echo "built: $(cd "$OUT" && ls)"
