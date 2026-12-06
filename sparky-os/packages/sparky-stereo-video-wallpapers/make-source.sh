#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/06
# Copyright 2026 under the GNU GPL3 License
# Jeromy Streets's loop clips and the scripts that make them, the first video wallpapers of the edition (queue row 635):
# release v1.0 of https://github.com/halverneus/stereo-wallpapers, packaged unchanged. This script makes the unpacked
# source and its orig tarball from a clone of that repository and the release's two side-by-side clips, fetched by name
# and refused unless each has the SHA-256 pinned below (the same sums as the release's own SHA256SUMS, also pinned).
# The release's two red-cyan previews are neither fetched nor shipped: the edition ships no red-cyan file, Stereo KWin's
# outputs make that picture for a red-cyan screen. The clips are never committed to a repository: they come from the
# release at the moment the source is made, and travel on in the source package.
# Usage: make-source.sh CLONE WORK [ASSETS]
#   CLONE   a clone of https://github.com/halverneus/stereo-wallpapers that holds the release's commit
#   WORK    work folder: gets WORK/source (the unpacked source with debian/) and WORK/NAME_UPSTREAM.orig.tar.xz for
#           release/build-dh-lean.sh
#   ASSETS  optional: a folder that already holds the release's files (they are fetched once); without it they are
#           fetched into WORK/release-v1.0, which must not exist yet
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
CLONE=${1:?a clone of https://github.com/halverneus/stereo-wallpapers} WORK=${2:?work folder} ASSETS=${3:-}
NAME=sparky-stereo-video-wallpapers UPSTREAM=1.0
RELEASE=https://github.com/halverneus/stereo-wallpapers/releases/download/v1.0
# tag v1.0 (a lightweight tag) names this commit; the release says "Built from ac2812feb870 with build.sh"
COMMIT=ac2812feb8701b8ee9a438d48f02c31ca08a656e
TREE=2d01edf75f233e02f1b7cbe15d53a8081cd52ed0
ARCHIVE_SHA256=5f4ba3adfd1e5c1c983320b7cbb70da8c47d21930d399a6f10d1eb30e5ba1753
# the release's files this source takes, each with its SHA-256 (GitHub's asset digests say the same)
FILES=(SHA256SUMS particles-sbs.mkv waves-sbs.mkv)
declare -A SHA256=(
	[SHA256SUMS]=d808e188e381ae0e1323df90a92af4f23f790842d85a80e6b3c3551a736c5b51
	[particles-sbs.mkv]=2e1762cf192bf7b1a832407e363fe4f9d8c18f90b09f2f76562bfd5ca211316a
	[waves-sbs.mkv]=2df66426707f27998b8be14041993cbd9a99e5e87c676a363e883c8637484d9a
)
# the uncompressed tar of the composed tree, the same bytes on any machine with GNU tar's gnu format
TAR_SHA256=67517c7b0db6c137c68d25c9be76d65d179ab6eb857f987782e697c0f1c8673b

[ "$(git -C "$CLONE" rev-parse "$COMMIT^{commit}")" = "$COMMIT" ] || { echo "the clone does not hold commit $COMMIT" >&2; exit 1; }
[ "$(git -C "$CLONE" rev-parse "$COMMIT^{tree}")" = "$TREE" ] || { echo "commit $COMMIT does not have tree $TREE" >&2; exit 1; }
[ "$(git -C "$CLONE" archive --format=tar --prefix=stereo-wallpapers-ac2812fe/ "$COMMIT" | sha256sum | cut -d' ' -f1)" = "$ARCHIVE_SHA256" ] \
	|| { echo "git archive of $COMMIT is not the pinned one ($ARCHIVE_SHA256)" >&2; exit 1; }
mkdir -p "$WORK"
WORK=$(cd "$WORK" && pwd)
if [ -z "$ASSETS" ]; then
	ASSETS=$WORK/release-v1.0
	mkdir "$ASSETS"   # a new, empty folder: a leftover download is never taken as the release
	for f in "${FILES[@]}"; do
		curl -sSfL --proto '=https' -A curl -o "$ASSETS/$f" "$RELEASE/$f"
	done
fi
for f in "${FILES[@]}"; do
	[ -f "$ASSETS/$f" ] || { echo "$ASSETS/$f is missing" >&2; exit 1; }
	[ "$(sha256sum < "$ASSETS/$f" | cut -d' ' -f1)" = "${SHA256[$f]}" ] || { echo "$ASSETS/$f is not the release's file (SHA-256 differs from ${SHA256[$f]})" >&2; exit 1; }
done
# the release's own list must name both clips with these sums
for f in particles-sbs.mkv waves-sbs.mkv; do
	grep -qx "${SHA256[$f]}  $f" "$ASSETS/SHA256SUMS" || { echo "the release's SHA256SUMS does not list $f with ${SHA256[$f]}" >&2; exit 1; }
done

compose=$(mktemp -d "$WORK/.compose.XXXXXX"); trap 'rm -rf "$compose"' EXIT
top=$NAME-$UPSTREAM
git -C "$CLONE" archive --format=tar --prefix="$top/" "$COMMIT" | tar -xf - -C "$compose"
for f in "${FILES[@]}"; do
	cp "$ASSETS/$f" "$compose/$top/$f"
done
chmod 0644 "$compose/$top/SHA256SUMS" "$compose/$top/particles-sbs.mkv" "$compose/$top/waves-sbs.mkv"
# dated by the release's commit, owned by nobody in particular, in name order: the same tar from any clone
when=$(git -C "$CLONE" show -s --format=%ct "$COMMIT")
tar --sort=name --mtime="@$when" --owner=0 --group=0 --numeric-owner --format=gnu -C "$compose" -cf "$compose/orig.tar" "$top"
got=$(sha256sum < "$compose/orig.tar" | cut -d' ' -f1)
[ "$got" = "$TAR_SHA256" ] || { echo "the composed tar is $got, not the pinned one ($TAR_SHA256)" >&2; exit 1; }
xz -T1 -6 -c "$compose/orig.tar" > "$WORK/${NAME}_$UPSTREAM.orig.tar.xz"
rm -rf "$WORK/source"; mkdir "$WORK/source"
tar -xf "$compose/orig.tar" -C "$WORK/source" --strip-components=1
cp -r "$HERE/debian" "$WORK/source/debian"
echo "$WORK/source and $WORK/${NAME}_$UPSTREAM.orig.tar.xz"
