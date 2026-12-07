#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/07
# Copyright 2026 under the GNU GPL3 License
# Sparky Stereo OS, queue row 642: the two programs of the edition that link LibRaw, rebuilt against libraw27 (../libraw), so a
# Nikon High Efficiency raw file opens in every Qt program and gets its preview, through Lean Code with the link and start gate
# (../depth-source/build.sh), in the form of ../kio-extras-thumbnails-642/round.sh:
#   1. libraw: the packages ../libraw/build.sh made (LIBRAW_DEBS), copied into the round's repository
#   2. kf6-kimageformats 6.32.0-1+stereo3d2 (next-source.sh from the published +stereo3d1+lc1)
#   3. libkdcraw 26.04.0-1+stereo3d2 (next-source.sh from the staged +stereo3d1+lc1, LIBKDCRAW_PREVIOUS)
# Usage: round.sh WORK PUBLISHED_TREE ARCHIVE_DIR [STEP...]
#   WORK: the round's folder; a step that left its .done file is not run again
#   PUBLISHED_TREE: the signed published tree (read only); ARCHIVE_DIR: the link gate's folder (sources.json, keyrings)
#   STEP: libraw, kf6-kimageformats, libkdcraw (all three, in this order, by default)
# Environment: LIBRAW_DEBS (the lc folder of ../libraw/build.sh's WORK), LIBKDCRAW_PREVIOUS (the folder holding libkdcraw
#   26.04.0-1+stereo3d1+lc1's source closure), BUILD_NAME_PREFIX (container names, default rp-642-build), THREADS (default 4)
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
DEPTH=$HERE/../depth-source
W=$(mkdir -p "$1" && cd "$1" && pwd) TREE=$(cd "$2" && pwd) ARCHIVE=$(cd "$3" && pwd)
shift 3
STEPS=${*:-libraw kf6-kimageformats libkdcraw}
# A caller's own date for the whole round; without one each source takes the date of its own recipe (below)
ROUND_EPOCH=${SOURCE_DATE_EPOCH:-}
export BUILD_NAME_PREFIX=${BUILD_NAME_PREFIX:-rp-642-build} THREADS=${THREADS:-4}
IMAGE=sparky-lc-migration:20261020
mkdir -p "$W/new"
# the published edition's .deb files as the build container sees them: what the publisher supplies as the destination pool
[ -s "$W/siblings.txt" ] || (cd "$TREE" && find pool -name '*.deb' ! -name '*-lc-hr_*' ! -name '*-dbgsym_*' | LC_ALL=C sort | sed 's|^|/repo/|') > "$W/siblings.txt"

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
open(os.path.join(new, 'Release'), 'w').write('Origin: Sparky Stereo OS\nLabel: row 642 raw photos round\nArchitectures: amd64 all\n'
    f'Date: {email.utils.formatdate(usegmt=True)}\nSHA256:\n {hashlib.sha256(packages).hexdigest()} {len(packages)} Packages\n')
PY
}
collect() { # collect DIR: the debs of a finished build into the round's repository (copied, never linked)
	cp --no-preserve=links "$1"/*.deb "$W/new/"
	index
}
previous() { # previous SOURCE [DIR]: the earlier +lc1 debs of a source, for the link gate (published by default)
	local dir=$W/$1-prev from=${2:-$TREE/pool/main/${1:0:1}/$1}
	mkdir -p "$dir"
	cp "$from"/*+lc1_amd64.deb "$from"/*+lc1_all.deb "$dir/" 2>/dev/null || true
	echo "$dir"
}
build() { # build SOURCE SOURCE_DIR ROUND_SOURCES [PREVIOUS_FROM]
	local new=
	# the index follows what the folder holds now (a file taken out by hand between two runs is out of it)
	ls "$W"/new/*.deb >/dev/null 2>&1 && { index; new=$W/new; }
	rm -rf "$W/$1-work"
	ROUND_SOURCES=$3 "$DEPTH/build.sh" "$1" "$W/$1-work" "$2" "$(previous "$1" "${4:-}")" "$TREE" "$ARCHIVE" "$new" "$W/siblings.txt" \
		|| { echo "== $1: the build failed; the end of its log:"; tail -40 "$W/$1-work/build.log"; exit 1; }
	grep -E 'link check passed|verified [0-9]+ packages' "$W/$1-work/build.log" | tail -4
	collect "$W/$1-work/lc"
}
in_container() { # in_container NAME SCRIPT ARGS...: a recipe script inside the migration container, no network
	local name=$1; shift
	docker run --rm --pull=never --name "$name" --ulimit core=1 --cpus "$THREADS" --platform linux/amd64 --network none -e SOURCE_DATE_EPOCH="$SOURCE_DATE_EPOCH" \
		-v "$TREE":/repo:ro -v "$HERE/../..":/toolkit:ro -v "$W":/work ${LIBKDCRAW_PREVIOUS:+-v "$LIBKDCRAW_PREVIOUS":/previous:ro} --entrypoint bash "$IMAGE" -c 'set -e; "$@"; chown -R 1000:1000 /work' -- "$@"
}
next_source() { # next_source SOURCE DSC_IN_CONTAINER ORIG_DIR_IN_CONTAINER
	rm -rf "$W/$1-src"; mkdir -p "$W/$1-src"
	export SOURCE_DATE_EPOCH=$(python3 "$HERE/../../repo/reproducible.py" epoch "$HERE")
	in_container "${BUILD_NAME_PREFIX}-source-$1" bash -c "TMPDIR=/work/tmp-$1; mkdir -p \$TMPDIR; export TMPDIR; /toolkit/packages/raw-photos-642/next-source.sh $1 $2 /work/$1-src; rm -rf \$TMPDIR; cp $3/${1}_*.orig.tar.* /work/$1-src/" | tail -6
}
for step in $STEPS; do
	[ ! -f "$W/$step.done" ] || { echo "== $step: done before"; continue; }
	echo "== $step"
	# the date of a source is its own recipe's (repo/reproducible.py epoch gives the environment's date when there is one)
	if [ -n "$ROUND_EPOCH" ]; then export SOURCE_DATE_EPOCH=$ROUND_EPOCH; else unset SOURCE_DATE_EPOCH; fi
	case $step in
	libraw)
		: "${LIBRAW_DEBS:?the lc folder in the WORK of ../libraw/build.sh}"
		ls "$LIBRAW_DEBS"/libraw27_0.23.0~git20261207.b94e53d-0+stereo3d1+lc1_amd64.deb >/dev/null
		collect "$LIBRAW_DEBS"
		;;
	kf6-kimageformats)
		dsc=$(cd "$TREE" && ls pool/main/k/kf6-kimageformats/kf6-kimageformats_6.32.0-1+stereo3d1+lc1.dsc)
		next_source "$step" "/repo/$dsc" /repo/pool/main/k/kf6-kimageformats
		build "$step" "$W/$step-src" 'kf6-kimageformats libraw'
		;;
	libkdcraw)
		: "${LIBKDCRAW_PREVIOUS:?the folder holding the source closure of libkdcraw 26.04.0-1+stereo3d1+lc1}"
		next_source "$step" /previous/libkdcraw_26.04.0-1+stereo3d1+lc1.dsc /previous
		# every source built earlier in the round is named, so its published build leaves the candidate's snapshot
		build "$step" "$W/$step-src" 'libkdcraw libraw kf6-kimageformats' "$LIBKDCRAW_PREVIOUS"
		;;
	*) echo "unknown step $step" >&2; exit 2 ;;
	esac
	touch "$W/$step.done"
done
(cd "$W/new" && sha256sum ./*.deb > SHA256SUMS && wc -l SHA256SUMS)
