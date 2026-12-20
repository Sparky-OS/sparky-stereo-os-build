#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/20
# Copyright 2026 under the GNU GPL3 License
# Sparky Stereo OS, rows 1311 and 1314: builds stereo-layer 1.26.0-1+lc1 from the fork clone through Lean Code with the link
# and start gate (../depth-source/build.sh), in a flat repository (an unmarked picture in the shape of a pair is flat when its
# halves are certainly two pictures; halves that match are not taken for red-cyan). Row 747's round.sh, with its layer step
# only: no program needs a rebuild for 1.26.0 (README.md says why), so no other source is in the round.
# The base is the newest generation in the published tree and in the accepted stages, 1.25.0-1+lc1 (row 747); the link gate
# compares with the published builds of PUBLISHED_TREE, which hold that same generation.
# Usage: round.sh WORK STEREO_LAYER_CLONE REV PUBLISHED_TREE
#   WORK: the round's folder; a step that left its .done file is not run again
#   PUBLISHED_TREE: the signed published tree (read only), where the build dependencies come from
# Environment: BUILD_NAME_PREFIX (container names, default wf1311-build), THREADS (default 4), BUILD_WORK (a folder on a disk
#   with room for the build folder; the packages are still collected in WORK)
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
DEPTH=$HERE/../depth-source
W=$(mkdir -p "$1" && cd "$1" && pwd) FORK=$(cd "$2" && pwd) REV=$3 TREE=$(cd "$4" && pwd)
shift 4
STEPS=layer
BW=$(mkdir -p "${BUILD_WORK:-$W}" && cd "${BUILD_WORK:-$W}" && pwd)
ROUND_EPOCH=${SOURCE_DATE_EPOCH:-}
export BUILD_NAME_PREFIX=${BUILD_NAME_PREFIX:-wf1311-build} THREADS=${THREADS:-4}
ROUND='stereo-layer'
mkdir -p "$W/new"
[ -s "$W/siblings.txt" ] || (cd "$TREE" && find pool -name '*.deb' ! -name '*-lc-hr_*' ! -name '*-dbgsym_*' | LC_ALL=C sort | sed 's|^|/repo/|') > "$W/siblings.txt"
if [ ! -f "$W/archive/sources.json" ]; then
	mkdir -p "$W/archive"
	cp "$HERE/archive-sources.json" "$W/archive/sources.json"
	cp /usr/share/keyrings/debian-archive-keyring.pgp /usr/share/keyrings/deb-multimedia-keyring.pgp "$W/archive/"
	cp "$TREE/sparky-stereo-repo.asc" "$W/archive/"
fi
# The flat repository of the round, with the edition's Origin: the build container pins that origin at 1001, and a
# repository without it loses to the published version of the same package (../depth-source/README.md).
index() {
	python3 - "$W/new" <<'PY'
import hashlib, os, subprocess, sys, email.utils
new = sys.argv[1]
stanzas = []
for name in sorted(os.listdir(new)):
    if not name.endswith('.deb'):
        continue
    path = os.path.join(new, name)
    control = subprocess.run(['dpkg-deb', '-f', path], check=True, capture_output=True, text=True).stdout.rstrip('\n')
    data = open(path, 'rb').read()
    stanzas.append(f'{control}\nFilename: ./{name}\nSize: {len(data)}\nSHA256: {hashlib.sha256(data).hexdigest()}\n')
packages = '\n'.join(stanzas).encode()
open(os.path.join(new, 'Packages'), 'wb').write(packages)
open(os.path.join(new, 'Release'), 'w').write('Origin: Sparky Stereo OS\nLabel: row 1311 round\nArchitectures: amd64 all\n'
    f'Date: {email.utils.formatdate(usegmt=True)}\nSHA256:\n {hashlib.sha256(packages).hexdigest()} {len(packages)} Packages\n')
PY
}
collect() { # collect WORK_DIR: the debs of a finished build into the round's repository (copied, never linked)
	cp --no-preserve=links "$1"/lc/*.deb "$W/new/"
	index
}
previous() { # previous SOURCE: the published +lc1 debs of a source, for the link gate
	local dir=$W/$1-prev
	mkdir -p "$dir"
	cp "$TREE"/pool/main/"${1:0:1}"/"$1"/*+lc1_amd64.deb "$TREE"/pool/main/"${1:0:1}"/"$1"/*+lc1_all.deb "$dir/" 2>/dev/null || true
	echo "$dir"
}
build() { # build SOURCE SOURCE_DIR [PROFILES]
	local name=${1:?}
	index
	rm -rf "${BW:?}/${name}-work"
	# no flat repository while it holds no package (an empty folder gave the pattern itself to the link gate, row 746)
	local new=
	! compgen -G "$W/new/*.deb" >/dev/null || new=$W/new
	ROUND_SOURCES=$ROUND SPARKY_BUILD_PROFILES=${3:-} "$DEPTH/build.sh" "$name" "$BW/$name-work" "$2" "$(previous "$name")" "$TREE" "$W/archive" "$new" "$W/siblings.txt" \
		|| { echo "== $name: the build failed; the end of its log:"; tail -40 "$BW/$name-work/build.log"; exit 1; }
	grep -E 'link check passed|verified [0-9]+ packages|lc1 link note' "$BW/$name-work/build.log" | tail -8
	collect "$BW/$name-work"
}
for step in $STEPS; do
	[ ! -f "$W/$step.done" ] || { echo "== $step: done before"; continue; }
	echo "== $step"
	# The date of a source is its own recipe's: a date exported for one step must not reach the next (ORDER 551)
	if [ -n "$ROUND_EPOCH" ]; then export SOURCE_DATE_EPOCH=$ROUND_EPOCH; else unset SOURCE_DATE_EPOCH; fi
	case $step in
	layer)
		rm -rf "${W:?}/stereo-layer-src"; mkdir -p "$W/stereo-layer-src"
		# stereo-layer's tests need the KImageFormats plugin, which needs the layer's policy library: nocheck here, the
		# whole suite is run on the same commit outside the package build (the lane's layer-test.sh)
		SOURCE_NAME=${BUILD_NAME_PREFIX}-source-stereo-layer "$DEPTH/stereo-layer-source.sh" "$FORK" "$REV" "$W/stereo-layer-src" | tail -3
		build stereo-layer "$W/stereo-layer-src" nocheck
		;;
	*) echo "unknown step $step" >&2; exit 2 ;;
	esac
	touch "$W/$step.done"
done
(cd "$W/new" && sha256sum ./*.deb > SHA256SUMS && wc -l SHA256SUMS)
