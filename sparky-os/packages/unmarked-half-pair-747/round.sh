#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/13
# Copyright 2026 under the GNU GPL3 License
# Sparky Stereo OS, row 747: builds the two sources of the row as packages, each through Lean Code with the link and start
# gate (../depth-source/build.sh), and collects them in a flat repository for the next one:
#   1. stereo-layer 1.25.0-1+lc1 from the fork clone (an unmarked picture given side by side or top and bottom by the person
#      shows its views at their right shape: half size views by the guess, the person's word in the menu)
#   2. gwenview 4:26.04.0-1+stereo3d13+lc1 from row 746's staged +stereo3d12+lc1 (the stereo view takes the size one view is
#      shown at), built against 1.25.0
# The base is the newest accepted generation, row 746's stage (stereo-layer 1.24.1-1+lc1, gwenview +stereo3d12+lc1), not the
# published round: Gwenview's source is made from that stage's. The link gate compares with the published builds (stereo-layer
# 1.24.0-1+lc1, gwenview +stereo3d11+lc1, round r1212a): its previous side is qualified against the published snapshot, which
# holds an older build of the same sources, so a staged predecessor gives "conflicting supplied package: libstereo-av1" (skill
# stereo-pictures, joining-the-per-file-choice.md). The files and imports are compared with the staged generation apart.
# Usage: round.sh WORK STEREO_LAYER_CLONE REV PUBLISHED_TREE BASE_STAGE [STEP...]
#   WORK: the round's folder; a step that left its .done file is not run again
#   PUBLISHED_TREE: the signed published tree (read only), where the build dependencies come from
#   BASE_STAGE: row 746's stage (read only), with stereo-layer/ and gwenview/ folders
#   STEP: layer gwenview (both, in that order, when none is named)
# Environment: BUILD_NAME_PREFIX (container names, default uh747-build), THREADS (default 4), BUILD_WORK (a folder on a disk
#   with room for each source's build folder; the packages are still collected in WORK)
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
DEPTH=$HERE/../depth-source
W=$(mkdir -p "$1" && cd "$1" && pwd) FORK=$(cd "$2" && pwd) REV=$3 TREE=$(cd "$4" && pwd) BASE=$(cd "$5" && pwd)
shift 5
STEPS=${*:-layer gwenview}
BW=$(mkdir -p "${BUILD_WORK:-$W}" && cd "${BUILD_WORK:-$W}" && pwd)
ROUND_EPOCH=${SOURCE_DATE_EPOCH:-}
export BUILD_NAME_PREFIX=${BUILD_NAME_PREFIX:-uh747-build} THREADS=${THREADS:-4}
IMAGE=sparky-lc-migration:20261020
ROUND='stereo-layer gwenview'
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
open(os.path.join(new, 'Release'), 'w').write('Origin: Sparky Stereo OS\nLabel: row 747 round\nArchitectures: amd64 all\n'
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
in_container() { # in_container NAME ARGS...: a recipe script inside the migration container, no network
	local name=$1; shift
	docker run --rm --pull=never --name "$name" --ulimit core=1 --cpus "$THREADS" --platform linux/amd64 --network none -e SOURCE_DATE_EPOCH="$SOURCE_DATE_EPOCH" \
		--mount type=bind,src="$BASE",dst=/base,readonly \
		--mount type=bind,src="$HERE/../..",dst=/toolkit,readonly --mount type=bind,src="$W",dst=/work \
		--entrypoint bash "$IMAGE" -c 'set -e; "$@"; chown -R 1000:1000 /work' -- "$@"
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
	gwenview)
		rm -rf "${W:?}/gwenview-src"; mkdir -p "$W/gwenview-src"
		export SOURCE_DATE_EPOCH=$(python3 "$HERE/../../repo/reproducible.py" epoch "$HERE")
		dsc=/base/gwenview/$(cd "$BASE/gwenview" && ls gwenview_*+stereo3d12+lc1.dsc)
		# every command of the step must succeed: a source that was not made stops the round here, not in the build
		in_container "${BUILD_NAME_PREFIX}-source-gwenview" bash -c "set -e; export TMPDIR=/work/tmp-gwenview; mkdir -p /work/tmp-gwenview; bash /toolkit/packages/unmarked-half-pair-747/next-source.sh $dsc /work/gwenview-src; rmdir /work/tmp-gwenview 2>/dev/null || true; cp /base/gwenview/gwenview_*.orig.tar.* /work/gwenview-src/; ls /work/gwenview-src/*+lc1.dsc" | tail -6
		build gwenview "$W/gwenview-src"
		;;
	*) echo "unknown step $step" >&2; exit 2 ;;
	esac
	touch "$W/$step.done"
done
(cd "$W/new" && sha256sum ./*.deb > SHA256SUMS && wc -l SHA256SUMS)
