#!/bin/bash
# Created by Paweł "pavroo" Pijanowski and Daniel Ramos (Capitain Jack) 2026/11/01
# Copyright 2026 under the GNU GPL3 License
# Sparky Stereo OS: dkms 3.5.2 on Debian's packaging, through the Lean Code toolkit, in a throwaway Debian testing container
# with the edition's repository pinned at 1001 (release/build-dh-lean.sh).
# debian/ is Debian's packaging as Viorel Cernateanu's merge request !8 has it (salsa.debian.org/debian/dkms, commit
# 03eded2e), with openssl in dkms's Depends, dkms-sign-unsigned and our changelog entries; the upstream tree is dkms-project's tag v3.5.2,
# its commit and tree checked. The orig
# tarball is the tag's git archive, xz, as the edition's other upstream builds make it.
# Usage: build.sh [out-dir]   (default ${SPARKY_STAGING_DIR}/dkms; REPO, default /var/tmp/sparky-repo-current)
# It Build-Depends on sparky-stereo-problems (the catalogs of dkms-sign-unsigned's messages): while the engine is not in
# REPO, EXTRA names a folder holding its .deb (release/build-dh-lean.sh).
# Workstation paths come from the local configuration: sparky-os/config/build.conf.example.
# Last update 2026/12/24
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=$(realpath -m "${1:-${SPARKY_STAGING_DIR:?}/dkms}")
REPO=${REPO:-/var/tmp/sparky-repo-current}
TAG=v3.5.2
COMMIT=7630ccce13767a8bb666cd621b777a442aa3d549
TREE=7d180d669c07b8885e68041e91868a91ce6ac381
DEBV=$(dpkg-parsechangelog -l "$HERE/debian/changelog" -S Version)
UPV=${DEBV%-*}
WORK=$(mktemp -d "${SPARKY_SCRATCH:?}/dkms.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
git clone -q --depth 1 --branch "$TAG" https://github.com/dkms-project/dkms.git "$WORK/up"
[ "$(git -C "$WORK/up" rev-parse HEAD)" = "$COMMIT" ] || { echo "tag $TAG is not $COMMIT" >&2; exit 1; }
[ "$(git -C "$WORK/up" rev-parse 'HEAD^{tree}')" = "$TREE" ] || { echo "tag $TAG's tree is not $TREE" >&2; exit 1; }
git -C "$WORK/up" archive --format=tar --prefix="dkms-$UPV/" "$COMMIT" | xz -6 > "$WORK/dkms_$UPV.orig.tar.xz"
tar -xJf "$WORK/dkms_$UPV.orig.tar.xz" -C "$WORK"
cp -a "$HERE/debian" "$WORK/dkms-$UPV/"
bash "$HERE/../../release/build-dh-lean.sh" "$WORK" "dkms-$UPV" "$DEBV+lc1" "$REPO"
mkdir -p "$OUT"
cp -a "$WORK"/out/. "$OUT"/
sync
echo "built: $(cd "$OUT" && ls)"
