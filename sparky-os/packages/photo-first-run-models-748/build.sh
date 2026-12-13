#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/12
# Copyright 2026 under the GNU GPL3 License
# Sparky Stereo OS, queue row 748, continuation 1: digikam 4:9.1.0-1+stereo3d7+lc1 (with showfoto) from the staged
# +stereo3d6+lc1 of milestone 1: next-source.sh where dpkg-source and quilt are, then release/build-from-lc-dsc.sh in
# its container with the link and start gate against the +stereo3d6+lc1 packages. The gate's archive list is this
# folder's archive-sources.json (Debian testing, deb-multimedia, the edition's tree) unless SPARKY_LC_ARCHIVE_DIR
# names one.
#   build.sh WORK REPO STAGE [IMAGE]
#   WORK   an empty folder on a disk with room (digiKam's build takes about 35 GB): source/ (the .dsc and its files),
#          out/ (packages, buildinfo, changes, build record, SHA256SUMS), archive/ and prev/
#   REPO   the published edition tree the build's dependencies come from, mounted read-only
#   STAGE  the folder with digikam 4:9.1.0-1+stereo3d6+lc1's source closure and packages (milestone 1's stage)
#   IMAGE  the build image (default sparky-lc-migration:20261020)
# Environment: SPARKY_CONTAINER_PREFIX (container names), CPUS (default 4).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
TOP=$(cd "$HERE/../.." && pwd)
[ $# -ge 3 ] || { sed -n '/^#   build.sh/,/^# Environment/p' "$0" | sed 's/^# \?//' >&2; exit 2; }
WORK=$(mkdir -p "$1" && cd "$1" && pwd) REPO=$(realpath "$2") STAGE=$(realpath "$3") IMG=${4:-sparky-lc-migration:20261020}
[ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 1; }
POOL=$STAGE
GIVEN=$POOL/digikam_9.1.0-1+stereo3d6+lc1.dsc
[ -f "$GIVEN" ] || { echo "no $GIVEN" >&2; exit 2; }
if [ -z "${SPARKY_LC_ARCHIVE_DIR:-}" ]; then
	SPARKY_LC_ARCHIVE_DIR=$WORK/archive
	mkdir -p "$SPARKY_LC_ARCHIVE_DIR"
	cp "$HERE/archive-sources.json" "$SPARKY_LC_ARCHIVE_DIR/sources.json"
	cp /usr/share/keyrings/debian-archive-keyring.pgp /usr/share/keyrings/deb-multimedia-keyring.pgp "$SPARKY_LC_ARCHIVE_DIR/"
	cp "$REPO/sparky-stereo-repo.asc" "$SPARKY_LC_ARCHIVE_DIR/"
fi
export SPARKY_LC_ARCHIVE_DIR
mkdir -p "$WORK/prev" "$WORK/source"
cp "$POOL"/*+stereo3d6+lc1_amd64.deb "$POOL"/*+stereo3d6+lc1_all.deb "$WORK/prev/"
rm -f "$WORK"/prev/*-lc-hr_*.deb
export SPARKY_LC_PREVIOUS_DIR=$WORK/prev
SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:-$(python3 "$TOP/repo/reproducible.py" epoch "$HERE")}
# the source is made where dpkg-source and quilt are, as ../headset-stream-1034 does: --reapply-patches needs quilt,
# which the migration image does not carry
for tool in dpkg-source quilt python3; do command -v "$tool" >/dev/null || { echo "build.sh: $tool is needed to make the source" >&2; exit 2; }; done
mkdir -p "$WORK/source/.tmp"
SOURCE_DATE_EPOCH=$SOURCE_DATE_EPOCH TMPDIR=$WORK/source/.tmp bash "$HERE/next-source.sh" "$GIVEN" "$WORK/source"
rmdir "$WORK/source/.tmp"
cp "$POOL/digikam_9.1.0.orig.tar.xz" "$WORK/source/"
DSC=$(ls "$WORK"/source/digikam_*+stereo3d7+lc1.dsc)
bash "$TOP/release/build-from-lc-dsc.sh" "$DSC" amd64 "$IMG" "$REPO" "$WORK/out"
