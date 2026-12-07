#!/bin/bash
# Sparky Stereo OS: the orig tarball of libraw 0.23.0~git20261207.b94e53d, LibRaw's master at the pinned commit (queue row 642).
# Created by Daniel Ramos (Capitain Jack) 2026/12/07
# Copyright 2026 under the GNU GPL3 License
# LibRaw has published no release with the Nikon High Efficiency decoder (its newest tag is 0.22.3, its 0.22-stable branch ends
# there); the source is master at COMMIT, made the way Debian's 0.22.3 orig was made (the forge's tag tarball, one top folder).
# git archive dates every member at the commit's time and lists them in the tree's order, so two runs give the same bytes;
# upstream.sha256 holds the sum build.sh checks.
# Usage: make-orig.sh CLONE OUT_DIR   (CLONE: a clone of https://github.com/LibRaw/LibRaw.git that has COMMIT)
set -euo pipefail
COMMIT=b94e53da2e0a0a9ea9f5d0b003f1b72a298520c3
VERSION=0.23.0~git20261207.b94e53d
CLONE=$(cd "$1" && pwd)
OUT=$(mkdir -p "$2" && cd "$2" && pwd)
[ "$(git -C "$CLONE" rev-parse --verify "$COMMIT^{commit}")" = "$COMMIT" ] || { echo "$CLONE does not have $COMMIT" >&2; exit 1; }
# the version the tree declares is the one the package version names
grep -q '^#define LIBRAW_SHLIB_CURRENT 27$' <(git -C "$CLONE" show "$COMMIT:libraw/libraw_version.h") || { echo "the commit's library version is not 27" >&2; exit 1; }
tarball=$OUT/libraw_$VERSION.orig.tar.xz
git -C "$CLONE" archive --format=tar --prefix="LibRaw-${COMMIT:0:10}/" "$COMMIT" | xz -T1 -6 -c > "$tarball.new"
mv "$tarball.new" "$tarball"
sha256sum "$tarball"
