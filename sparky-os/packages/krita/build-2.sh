#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/11/28
# Copyright 2026 under the GNU GPL3 License
# Sparky Stereo OS: builds krita 1:6.0.4.1+dfsg-1+stereo3d2+lc1 (queue row 148, Krita's milestone 2: the depth layers):
# make-source-2.sh from the staged 1:6.0.4.1+dfsg-1+stereo3d1+lc1, then release/build-from-lc-dsc.sh with the Lean Code
# link and start gate. The stereo layer 1.24.0 (libstereo-policy's stereo-depth.h) is not published yet: its packages
# are the build's siblings, installed before the build dependencies and taken by the link gate as edition siblings.
# The gate's archive list is this folder's archive-sources.json unless SPARKY_LC_ARCHIVE_DIR names one.
#   build-2.sh WORK PREVIOUS_SOURCE REPO SIBLINGS [PREVIOUS] [IMAGE]
#   WORK             an empty folder: source/ (the .dsc and its files), out/ (packages, buildinfo, changes, build record)
#   PREVIOUS_SOURCE  a folder with the staged krita_6.0.4.1+dfsg-1+stereo3d1+lc1 source (source-stereo3d1.sha256)
#   REPO             the edition's repository, mounted read-only
#   SIBLINGS         a folder with the stereo layer 1.24.0's .deb files (libstereo-{av,dibr,layer,policy}1 and -dev)
#   PREVIOUS         a folder with the published 1:6.0.4+dfsg-1+stereo3d7+lc1 packages the gate compares with ("" for none)
#   IMAGE            the build image (default sparky-lc-migration:20261020)
# Krita's own test suite is not built (BUILD_TESTING=OFF in Debian's rules, as Debian builds it); the lane's proof runs
# the program from the installed packages.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
TOP=$(cd "$HERE/../.." && pwd)
[ $# -ge 4 ] || { sed -n '/^#   build-2.sh/,/^# Krita.s own/p' "$0" | sed 's/^# \?//' >&2; exit 2; }
WORK=$(mkdir -p "$1" && cd "$1" && pwd) SRC=$(realpath "$2") REPO=$(realpath "$3") SIB=$(realpath "$4") PREV=${5:-} IMG=${6:-sparky-lc-migration:20261020}
[ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 1; }
if [ -z "${SPARKY_LC_ARCHIVE_DIR:-}" ]; then
	SPARKY_LC_ARCHIVE_DIR=$WORK/archive
	mkdir -p "$SPARKY_LC_ARCHIVE_DIR"
	cp "$HERE/archive-sources.json" "$SPARKY_LC_ARCHIVE_DIR/sources.json"
	cp /usr/share/keyrings/debian-archive-keyring.pgp /usr/share/keyrings/deb-multimedia-keyring.pgp "$SPARKY_LC_ARCHIVE_DIR/"
	cp "$REPO/sparky-stereo-repo.asc" "$SPARKY_LC_ARCHIVE_DIR/"
fi
export SPARKY_LC_ARCHIVE_DIR
if [ -n "$PREV" ]; then
	export SPARKY_LC_PREVIOUS_DIR=$(realpath "$PREV")
fi
export SPARKY_LC_SIBLINGS_DIR=$SIB SPARKY_LC_INSTALL_SIBLINGS=1
bash "$HERE/make-source-2.sh" "$SRC" "$WORK/source" "$IMG"
SPARKY_DEB_BUILD_OPTIONS=${SPARKY_DEB_BUILD_OPTIONS:-nocheck} \
	bash "$TOP/release/build-from-lc-dsc.sh" "$WORK/source/krita_6.0.4.1+dfsg-1+stereo3d2+lc1.dsc" amd64 "$IMG" "$REPO" "$WORK/out"
