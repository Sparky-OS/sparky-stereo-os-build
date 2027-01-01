#!/bin/bash
# Sparky Stereo OS: kdeconnect 26.04.3-2+stereo3d8, the reason a remote desktop session ends and the session's password.
# Created by Daniel Ramos (Capitain Jack) 2027/01/01
# Copyright 2027 under the GNU GPL3 License
# The +stereo3d7+lc1 source with this folder's series last, built by the catalogue-rebuilds route. No string changes, so
# no catalogue does. The password needs krdpserver's --password-stdin, so the package depends on the KRdp that has it.
# Usage: build.sh WORK SOURCE_DIR PREVIOUS_DIR KRDP_DIR
#   SOURCE_DIR: the folder holding kdeconnect_26.04.3-2+stereo3d7+lc1.dsc and every file it names;
#   PREVIOUS_DIR: the +stereo3d7+lc1 .deb files, the link gate's predecessor;
#   KRDP_DIR: the folder holding krdp 6.7.4-1+stereo3d42's .deb, for the gate when no archive carries it yet, or - when one does.
# Settings as catalogue-rebuilds/build.sh: SPARKY_PUBLISHED_TREE, SPARKY_LC_ARCHIVE_DIR, SPARKY_BUILD_IMAGE (and its
#   optional SPARKY_CONTAINER_NAME, SPARKY_CONTAINER_CIDFILE or CONTAINER_IDS with PREFIX).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
[ $# -eq 4 ] || { sed -n '/^# Usage/,/^# Settings/p' "$0" | sed 's/^# \?//' >&2; exit 2; }
code=()
while read -r p; do
	[ -n "$p" ] && code+=("packages/kdeconnect/session-end/$p")
done < "$HERE/series"
[ "$4" = - ] || export SIBLINGS_DIR=$4
CONTROL_PACKAGE=kdeconnect CONTROL_FIELD=Depends CONTROL_ADD='krdp (>= 6.7.4-1+stereo3d42)' \
	CODE_PATCH="${code[*]}" exec bash "$HERE/../../catalogue-rebuilds/build.sh" "$1" "$2" kdeconnect_26.04.3-2+stereo3d7+lc1.dsc "$3" \
	"$HERE/../../catalogue-rebuilds/entries/kdeconnect_26.04.3-2+stereo3d8.txt" -
