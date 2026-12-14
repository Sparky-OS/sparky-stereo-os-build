#!/bin/bash
# Sparky Stereo OS: kdeconnect 26.04.3-2+stereo3d6 (queue row 797), the phone's location over KDE Connect.
# Created by Daniel Ramos (Capitain Jack) 2026/12/14
# Copyright 2026 under the GNU GPL3 License
# The published +stereo3d5+lc1 source with three patches last in its series, built by the catalogue-rebuilds route:
# Daniels Šatcs's geolocation plugin (kdeconnect-kde merge request 1032 at babf3970, credited, his design unchanged),
# the edition's sentences that say what the sharing does, and the catalogues of both in ten languages
# (sparky-os/translations/kdeconnect-order797.po.patch). The code half is this folder's series, in its order.
# Usage: build.sh WORK SOURCE_DIR PREVIOUS_DIR
#   SOURCE_DIR: the folder holding kdeconnect_26.04.3-2+stereo3d5+lc1.dsc and every file it names (the published pool);
#   PREVIOUS_DIR: the published +stereo3d5+lc1 .deb files, the link gate's predecessor.
# Settings as catalogue-rebuilds/build.sh: SPARKY_PUBLISHED_TREE, SPARKY_LC_ARCHIVE_DIR, SPARKY_BUILD_IMAGE (and its
#   optional SPARKY_CONTAINER_NAME, SPARKY_CONTAINER_CIDFILE or CONTAINER_IDS with PREFIX).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
[ $# -eq 3 ] || { sed -n '/^# Usage/,/^# Settings/p' "$0" | sed 's/^# \?//' >&2; exit 2; }
code=()
while read -r p; do
	[ -n "$p" ] && code+=("packages/kdeconnect/order797/$p")
done < "$HERE/series"
CODE_PATCH="${code[*]}" exec bash "$HERE/../../catalogue-rebuilds/build.sh" "$1" "$2" kdeconnect_26.04.3-2+stereo3d5+lc1.dsc "$3" \
	"$HERE/../../catalogue-rebuilds/entries/kdeconnect_26.04.3-2+stereo3d6.txt" kdeconnect-order797.po.patch
