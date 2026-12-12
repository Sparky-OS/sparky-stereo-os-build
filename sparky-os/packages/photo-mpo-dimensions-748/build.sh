#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/12
# Copyright 2026 under the GNU GPL3 License
# Sparky Stereo OS, queue row 748: digikam 4:9.1.0-1+stereo3d6+lc1 (with showfoto) from the published +stereo3d5+lc1:
# next-source.sh in the Lean Code migration container with no network, then release/build-from-lc-dsc.sh with the link
# and start gate against the published +stereo3d5+lc1 packages. The gate's archive list is this folder's
# archive-sources.json (Debian testing, deb-multimedia, the edition's tree) unless SPARKY_LC_ARCHIVE_DIR names one.
#   build.sh WORK REPO [IMAGE]
#   WORK   an empty folder on a disk with room (digiKam's build takes about 35 GB): source/ (the .dsc and its files),
#          out/ (packages, buildinfo, changes, build record, SHA256SUMS), archive/ and prev/
#   REPO   the published edition tree with digikam 4:9.1.0-1+stereo3d5+lc1, mounted read-only
#   IMAGE  the build image (default sparky-lc-migration:20261020)
# Environment: SPARKY_CONTAINER_PREFIX (container names), CPUS (default 4).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
TOP=$(cd "$HERE/../.." && pwd)
[ $# -ge 2 ] || { sed -n '/^#   build.sh/,/^# Environment/p' "$0" | sed 's/^# \?//' >&2; exit 2; }
WORK=$(mkdir -p "$1" && cd "$1" && pwd) REPO=$(realpath "$2") IMG=${3:-sparky-lc-migration:20261020}
[ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 1; }
POOL=$REPO/pool/main/d/digikam
GIVEN=$POOL/digikam_9.1.0-1+stereo3d5+lc1.dsc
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
cp "$POOL"/*+stereo3d5+lc1_amd64.deb "$POOL"/*+stereo3d5+lc1_all.deb "$WORK/prev/"
rm -f "$WORK"/prev/*-lc-hr_*.deb
export SPARKY_LC_PREVIOUS_DIR=$WORK/prev
SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:-$(python3 "$TOP/repo/reproducible.py" epoch "$HERE")}
docker run --rm --pull=never --name "${SPARKY_CONTAINER_PREFIX:-pmd748}-source" --ulimit core=1 --cpus "${CPUS:-4}" --platform linux/amd64 \
	--network none -e SOURCE_DATE_EPOCH="$SOURCE_DATE_EPOCH" \
	--mount type=bind,src="$POOL",dst=/given,readonly --mount type=bind,src="$TOP",dst=/toolkit,readonly \
	--mount type=bind,src="$WORK/source",dst=/out --entrypoint bash "$IMG" \
	-c 'set -e; trap "chown -R '"$(id -u):$(id -g)"' /out" EXIT; export TMPDIR=/out/.tmp; mkdir -p "$TMPDIR"; bash /toolkit/packages/photo-mpo-dimensions-748/next-source.sh /given/digikam_9.1.0-1+stereo3d5+lc1.dsc /out; rmdir "$TMPDIR"'
cp "$POOL/digikam_9.1.0.orig.tar.xz" "$WORK/source/"
DSC=$(ls "$WORK"/source/digikam_*+stereo3d6+lc1.dsc)
bash "$TOP/release/build-from-lc-dsc.sh" "$DSC" amd64 "$IMG" "$REPO" "$WORK/out"
