#!/bin/bash
# Sparky Stereo OS: kdeconnect 26.04.3-2+stereo3d7, the desktop session's security and the reasons a phone can translate.
# Created by Daniel Ramos (Capitain Jack) 2026/12/31
# Copyright 2026 under the GNU GPL3 License
# The +stereo3d6+lc1 source with this folder's series last, built by the catalogue-rebuilds route. No string changes, so
# no catalogue does.
# Usage: build.sh WORK SOURCE_DIR PREVIOUS_DIR
#   SOURCE_DIR: the folder holding kdeconnect_26.04.3-2+stereo3d6+lc1.dsc and every file it names;
#   PREVIOUS_DIR: the +stereo3d6+lc1 .deb files, the link gate's predecessor.
# Settings as catalogue-rebuilds/build.sh: SPARKY_PUBLISHED_TREE, SPARKY_LC_ARCHIVE_DIR, SPARKY_BUILD_IMAGE (and its
#   optional SPARKY_CONTAINER_NAME, SPARKY_CONTAINER_CIDFILE or CONTAINER_IDS with PREFIX).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
[ $# -eq 3 ] || { sed -n '/^# Usage/,/^# Settings/p' "$0" | sed 's/^# \?//' >&2; exit 2; }
code=()
while read -r p; do
	[ -n "$p" ] && code+=("packages/kdeconnect/desktop-session/$p")
done < "$HERE/series"
CODE_PATCH="${code[*]}" exec bash "$HERE/../../catalogue-rebuilds/build.sh" "$1" "$2" kdeconnect_26.04.3-2+stereo3d6+lc1.dsc "$3" \
	"$HERE/../../catalogue-rebuilds/entries/kdeconnect_26.04.3-2+stereo3d7.txt" -
