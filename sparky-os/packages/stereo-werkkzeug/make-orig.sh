#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/01
# Copyright 2026 under the GNU GPL3 License
# Makes the upstream tarballs of stereo-werkkzeug 0.9 (row 1012), byte for byte the same each time:
#   stereo-werkkzeug_0.9.orig.tar.xz            the parts of fr_public the build reads, at COMMIT (git archive), less
#                                                 Werkkzeug4's five prebuilt Windows files
#   stereo-werkkzeug_0.9.orig-COMPONENT.tar.xz  the eight font libraries the Text operator draws with, each as Debian
#                                                 forky's source package unpacks (dpkg-source -x, Debian's patches
#                                                 applied), pinned by its .dsc's SHA-256, without the folders named below
# and checks them against origs.sha256 beside this script.
# Usage: make-orig.sh OUTDIR FR_PUBLIC_CLONE [DEBIAN_SOURCES]
#   FR_PUBLIC_CLONE  a clone of github.com/Sparky-OS/fr_public that holds COMMIT
#   DEBIAN_SOURCES   a folder that holds the eight .dsc files and the files they name; without it they are fetched over
#                    https from snapshot.debian.org at SNAPSHOT (needs curl)
# Needs git, dpkg-dev (dpkg-source, dpkg-parsechangelog), tar, xz and sha256sum.
set -euo pipefail
umask 022
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=$(mkdir -p "${1:?output folder}" && cd "$1" && pwd)
FR=$(cd "${2:?a clone of Sparky-OS/fr_public}" && pwd)
SOURCES=${3:-}
VERSION=0.9
COMMIT=b5fae2d7ce20c3fbebc0a20bc8a629b1ad5edd0b
SNAPSHOT=20261112T120000Z
# component  pool path  .dsc  its SHA-256  folders left out (Debian's own extra components, tests, demos, tools)
LIBS="freetype f/freetype freetype_2.14.3+dfsg-3.dsc 7cf37005c2db2768b8246508ad484338c0a9910b31ab6dc45a2078ebd7c84f50 ft2demos,ft2docs
harfbuzz h/harfbuzz harfbuzz_14.4.0+ds-1.dsc 8c274afb7501d45ea84f6ae57a818fe92a51ac5b53119b6956f7c9d4d1c7e417 test,perf
sheenbidi s/sheenbidi sheenbidi_3.0.0-1.dsc 7c76cd1b57ed1c77f9c2b5ca7f2f456f26244f0db4ac3c10be1297a80246bf63 Tools
plutovg p/plutovg plutovg_1.3.3-1.dsc bd9a0a4a11d84eda71b67308b80434433cd64e587235808ef14400e9dbdab986 -
plutosvg p/plutosvg plutosvg_0.0.8-1.dsc d17045da684372285fde9b6394da522c2ed024e8b5f13475e6a81fae6993628c -
libpng libp/libpng1.6 libpng1.6_1.6.59-1.dsc 695ab8dc9c70b335ea3fb3c8d7e7f18b05d6a9d73090a05b97785e03198eb201 -
zlib z/zlib zlib_1.3.dfsg+really1.3.2-4.dsc 5735985df9244ebceb03e606342d3d0bf2fd76284f3ccc939a266b43b559a8e1 -
brotli b/brotli brotli_1.2.0-4.1.dsc 1fbe86d3679744118e4ef6e2a2d0856028ecffb47a71a7689f1545b78ecde570 -"
# the parts of fr_public the build and its tests read
PARTS="README.md stereo_werkkzeug altona_wz4/LICENSE.txt altona_wz4/wz4 ktg werkkzeug3/LICENSE.txt werkkzeug3/werkops.cpp
werkkzeug3/werkkzeug.cpp werkkzeug3/kdoc.hpp werkkzeug3/_start.hpp werkkzeug3/_types.hpp werkkzeug3/werkkzeug.hpp
werkkzeug3/data/LICENSE werkkzeug3/data/kkrieger.k"
W=$(mktemp -d "${TMPDIR:-/tmp}/stereo-werkkzeug-orig.XXXXXX")
trap 'chmod -R u+w "$W" 2>/dev/null; rm -rf "$W"' EXIT
pack() { # pack FOLDER_IN_W EPOCH TARBALL
	tar --sort=name --format=gnu --mtime="@$2" --owner=0 --group=0 --numeric-owner --mode='u+rwX,go+rX,go-w' \
		-C "$W" -cf - "$1" | xz -9e -T1 >"$OUT/$3"
}

# the main tarball: fr_public at COMMIT, the listed parts only
[ "$(git -C "$FR" rev-parse --verify "$COMMIT^{commit}" 2>/dev/null)" = "$COMMIT" ] || { echo "$FR does not hold $COMMIT" >&2; exit 1; }
mkdir "$W/stereo-werkkzeug-$VERSION"
# shellcheck disable=SC2086
git -C "$FR" archive --format=tar "$COMMIT" -- $PARTS | tar -x -C "$W/stereo-werkkzeug-$VERSION"
# Werkkzeug4's Windows programs and libraries, built by Farbrausch and kept in their tree: nothing here reads them, and a
# source tarball carries no prebuilt program (Lintian's source-contains-prebuilt-windows-binary)
for f in altona_wz4/wz4/bin/werkkzeug4.exe altona_wz4/wz4/bin/werkkzeug4_x64.exe altona_wz4/wz4/bin/wz4player.exe \
	altona_wz4/wz4/wz4frlib/fr033/w3texlib_vc80_Rel.lib altona_wz4/wz4/wz4player/libv2/libv2.lib; do
	rm "$W/stereo-werkkzeug-$VERSION/$f"
done
left=$(cd "$W/stereo-werkkzeug-$VERSION" && find . -type f -iregex '.*\.\(exe\|dll\|lib\|obj\|o\|pdb\|so\|a\|dylib\)' | sort)
[ -z "$left" ] || { echo "prebuilt files left in the main tarball: $left" >&2; exit 1; }
pack "stereo-werkkzeug-$VERSION" "$(git -C "$FR" log -1 --format=%ct "$COMMIT")" "stereo-werkkzeug_$VERSION.orig.tar.xz"

# the components
mkdir "$W/dl"
while read -r comp pool dsc sum skip; do
	if [ -n "$SOURCES" ]; then
		cp "$SOURCES/$dsc" "$W/dl/"
	else
		curl -fsSL "https://snapshot.debian.org/archive/debian/$SNAPSHOT/pool/main/$pool/$dsc" -o "$W/dl/$dsc"
	fi
	echo "$sum  $W/dl/$dsc" | sha256sum -c --quiet - || { echo "$dsc is not the pinned source" >&2; exit 1; }
	# the files the .dsc names (dpkg-source -x checks each against the .dsc's own checksums)
	for f in $(awk '/^Checksums-Sha256:/ {s = 1; next} /^[^ ]/ {s = 0} s && NF == 3 {print $3}' "$W/dl/$dsc"); do
		if [ -n "$SOURCES" ]; then cp "$SOURCES/$f" "$W/dl/"; else curl -fsSL "https://snapshot.debian.org/archive/debian/$SNAPSHOT/pool/main/$pool/$f" -o "$W/dl/$f"; fi
	done
	(cd "$W/dl" && dpkg-source -q -x "$dsc" "$W/x-$comp" >/dev/null)
	upstream=$(dpkg-parsechangelog -l "$W/x-$comp/debian/changelog" -S Version | sed 's/^[0-9]*://; s/-[^-]*$//; s/+.*//; s/^1\.3\.dfsg//')
	[ "$comp" != zlib ] || upstream=1.3.2
	if [ "$skip" != - ]; then for s in ${skip//,/ }; do rm -rf "${W:?}/x-$comp/$s"; done; fi
	mv "$W/x-$comp" "$W/$comp-$upstream"
	pack "$comp-$upstream" "$(dpkg-parsechangelog -l "$W/$comp-$upstream/debian/changelog" -S Timestamp)" "stereo-werkkzeug_$VERSION.orig-$comp.tar.xz"
	rm -rf "${W:?}/$comp-$upstream"
done <<<"$LIBS"
(cd "$OUT" && sha256sum stereo-werkkzeug_"$VERSION".orig*.tar.xz)
if [ -f "$HERE/origs.sha256" ]; then
	(cd "$OUT" && sha256sum -c "$HERE/origs.sha256")
fi
