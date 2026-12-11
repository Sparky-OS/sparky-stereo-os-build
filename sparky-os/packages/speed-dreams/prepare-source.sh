#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/11
# Copyright 2026 under the GNU GPL3 License
# Sparky Stereo OS, queue row 706: the upstream source of Speed Dreams as speed-dreams_2.4.2+git20261122.15454c9.orig.tar.xz.
#   prepare-source.sh OUTDIR [CODE_CLONE DATA_CLONE FREESOLID_CLONE]
# Upstream's newest release, v2.4.2, still carries ten GLF font textures (five without a record of their original
# fonts); upstream's main draws its text with TrueType fonts, each with its licence file, since 2025-11-17. So the
# source is main at the commit recorded here, with the two submodules that commit pins (speed-dreams-data and
# freesolid), each checked. The archive's members are sorted, owned by root and dated by the code commit.
set -euo pipefail
OUT=$(readlink -f "${1:?the output folder}")
CODE=${2:-} DATA=${3:-} SOLID=${4:-}
CODE_COMMIT=15454c90c9bb773f2afbc74b32957600a039ea84
DATA_COMMIT=d0096d94626d948868f9fedbac6b293bc40fb8e8
SOLID_COMMIT=2c0071923be6afb487ed4e3b84da501f0a2e7e2d
VERSION=2.4.2+git20261122.15454c9
FORGE=https://forge.a-lec.org/speed-dreams
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
fetch() { # name url commit
	git init --quiet "$WORK/$1"
	git -C "$WORK/$1" fetch --quiet "$2" "$3"
	[ "$(git -C "$WORK/$1" rev-parse FETCH_HEAD)" = "$3" ] || { echo "$1: fetched another commit" >&2; exit 2; }
	echo "$WORK/$1"
}
[ -n "$CODE" ] || CODE=$(fetch code "$FORGE/speed-dreams-code.git" "$CODE_COMMIT")
[ -n "$DATA" ] || DATA=$(fetch data "$FORGE/speed-dreams-data.git" "$DATA_COMMIT")
[ -n "$SOLID" ] || SOLID=$(fetch solid "$FORGE/freesolid.git" "$SOLID_COMMIT")
[ "$(git -C "$CODE" rev-parse "$CODE_COMMIT:speed-dreams-data")" = "$DATA_COMMIT" ] || { echo "the code commit pins another data commit" >&2; exit 2; }
[ "$(git -C "$CODE" rev-parse "$CODE_COMMIT:freesolid")" = "$SOLID_COMMIT" ] || { echo "the code commit pins another freesolid commit" >&2; exit 2; }
ROOT=speed-dreams-$VERSION
mkdir -p "$WORK/tree/$ROOT"
git -C "$CODE" archive --format=tar "$CODE_COMMIT" | tar -x -C "$WORK/tree/$ROOT"
rmdir "$WORK/tree/$ROOT/speed-dreams-data" "$WORK/tree/$ROOT/freesolid"
mkdir "$WORK/tree/$ROOT/speed-dreams-data" "$WORK/tree/$ROOT/freesolid"
git -C "$DATA" archive --format=tar "$DATA_COMMIT" | tar -x -C "$WORK/tree/$ROOT/speed-dreams-data"
git -C "$SOLID" archive --format=tar "$SOLID_COMMIT" | tar -x -C "$WORK/tree/$ROOT/freesolid"
EPOCH=$(git -C "$CODE" log -1 --format=%ct "$CODE_COMMIT")
mkdir -p "$OUT"
tar --sort=name --owner=0 --group=0 --numeric-owner --mtime="@$EPOCH" --format=gnu -C "$WORK/tree" -cf - "$ROOT" |
	xz -T1 -6 > "$OUT/speed-dreams_$VERSION.orig.tar.xz"
sha256sum "$OUT/speed-dreams_$VERSION.orig.tar.xz"
