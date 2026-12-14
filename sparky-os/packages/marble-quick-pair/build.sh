#!/bin/bash
# Sparky Stereo OS: marble 4:26.04.0-2+stereo3d6, the published +stereo3d5 source with one patch of its own (queue row 818):
# the Qt Quick item's stereo globe fitted to the person's depth limits, in any window (Plasma's shell included).
# Created by Daniel Ramos (Capitain Jack) 2026/12/14
# Copyright 2026 under the GNU GPL3 License
# The container is the transition rebuild's (../transition-rebuilds/build.sh and build-in-container.sh): the published
# source back to its plain form, this folder's patches added to the end of the series (PATCHES_DIR), the entry, the +lc1
# source, the build with the in-build link and start gate, check-debs.
# Usage: build.sh WORK PUBLISHED_POOL_MARBLE_DIR PREVIOUS_DIR   (with SPARKY_PUBLISHED_TREE, SPARKY_LC_ARCHIVE_DIR and
#   SPARKY_BUILD_IMAGE set, as transition-rebuilds/build.sh says)
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
[ $# -eq 3 ] || { sed -n '/^# Usage/,/^#   SPARKY/p' "$0" | sed 's/^# \?//' >&2; exit 2; }
export PATCHES_DIR="$HERE/patches" SPARKY_RECIPE_DIR="$HERE" SPARKY_CONTAINER_NAME=${SPARKY_CONTAINER_NAME:-}
exec "$HERE/../transition-rebuilds/build.sh" "$1" "$2" marble_26.04.0-2+stereo3d5+lc1.dsc "$3" \
	"$HERE/entries/marble_26.04.0-2+stereo3d6.txt" --no-build-depends
