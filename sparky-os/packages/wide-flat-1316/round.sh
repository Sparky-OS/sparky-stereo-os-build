#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/20
# Copyright 2026 under the GNU GPL3 License
# Sparky Stereo OS, rows 1316 and 1318 (row 1311's continuations 4 to 14): builds, through Lean Code with the link and start
# gate (../depth-source/build.sh), in a flat repository:
#   1. layer: stereo-layer 1.26.11-1+lc1 from the fork clone (transparency over black and over white; an unmarked picture judged as it is
#      shown, after its own orientation, on every route; the halves of a picture not decoded whole asked on a scaled decode
#      for a thumbnail, and load() saying why it gives no picture; marks read from every segment or chunk before the picture
#      data; Picture::unmarkedInPairShape(); the per-file menu's swap and save per file, the save
#      answering when it is chosen, in one message for each act that stands any file name, never replacing a read-only file and naming one that is gone; a picture not read told as too large, damaged, or either; a save that must show the same eyes; a kept swap that does not say what a file is),
#      row 747's layer step
#   2. kio-extras: kio-extras 4:26.08.3-1+stereo3d9+lc1 (next-source-kio-extras.sh from +stereo3d6+lc1, row 1311's stage): a
#      folder's preview takes a file's cached thumbnail only when it is current, and the image and JPEG thumbnailers'
#      versions go up, built against step 1's layer (its Depends on libstereo-layer1 then reads >= 1.26.3)
#   3. dolphin: dolphin 4:26.08.0-1+stereo3d15+lc1 (next-source-dolphin.sh from the published +stereo3d10+lc1): "3D Input
#      Format" on every unmarked picture shown in the shape of a pair, decided when the menu is about to be shown, and the
#      menu told which files are shown as pairs and which are of the other kind, built against step 1's layer
#   4. kphotoalbum: kphotoalbum 6.2.0-1+stereo3d7+lc1 (next-source-kphotoalbum.sh from the published +stereo3d4+lc1): its
#      viewer turns only by what the layer did not already turn, built against the layer of its round (1.26.6), which Breaks an older one
# 1.26.1, +stereo3d7 and +stereo3d11 (continuation 4), 1.26.2, +stereo3d8 and +stereo3d12 (continuation 5) were built and
# never accepted; their versions are not used again, nor are 1.26.3's and kphotoalbum +stereo3d5's (continuation 6) and
# 1.26.4's (continuation 7), 1.26.5's and +stereo3d6's (continuation 8), dolphin +stereo3d13's (continuation 6), and 1.26.6's
# and dolphin +stereo3d14's (continuation 9) and 1.26.7's (continuation 10) and 1.26.8's (continuation 11) and 1.26.9's and 1.26.10's (accepted, replaced before they were published); kphotoalbum +stereo3d7 (continuation 9) was built against 1.26.6 and is kept.
# kio-extras +stereo3d9 was built against 1.26.3 and is not rebuilt, nor is dolphin +stereo3d15 (1.26.7): 1.26.7 to 1.26.11 change no symbol, and 1.26.6 added one.
# The bases are the newest generations anywhere: stereo-layer 1.26.0-1+lc1 and kio-extras +stereo3d6+lc1 in row 1311's
# stage (GIVEN_STAGE, accepted, not published), dolphin +stereo3d10+lc1 and kphotoalbum +stereo3d4+lc1 in PUBLISHED_TREE; the link gate compares each with
# that generation's build.
# Usage: round.sh WORK STEREO_LAYER_CLONE REV PUBLISHED_TREE GIVEN_STAGE [STEP...]
#   WORK: the round's folder; a step that left its .done file is not run again
#   PUBLISHED_TREE: the signed published tree (read only), where the build dependencies come from
#   GIVEN_STAGE: row 1311's stage (read only), with stereo-layer/ and kio-extras/ source closures
#   STEP: layer, kio-extras, dolphin, kphotoalbum (all, in this order, by default)
# Environment: BUILD_NAME_PREFIX (container names, default wf1311-build), THREADS (default 4), BUILD_WORK (a folder on a disk
#   with room for the build folder; the packages are still collected in WORK)
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
DEPTH=$HERE/../depth-source
W=$(mkdir -p "$1" && cd "$1" && pwd) FORK=$(cd "$2" && pwd) REV=$3 TREE=$(cd "$4" && pwd) GIVEN=$(cd "$5" && pwd)
shift 5
STEPS=${*:-layer kio-extras dolphin kphotoalbum}
BW=$(mkdir -p "${BUILD_WORK:-$W}" && cd "${BUILD_WORK:-$W}" && pwd)
ROUND_EPOCH=${SOURCE_DATE_EPOCH:-}
export BUILD_NAME_PREFIX=${BUILD_NAME_PREFIX:-wf1311-build} THREADS=${THREADS:-4}
IMAGE=sparky-lc-migration:20261020
mkdir -p "$W/new"
[ -s "$W/siblings.txt" ] || (cd "$TREE" && find pool -name '*.deb' ! -name '*-lc-hr_*' ! -name '*-dbgsym_*' | LC_ALL=C sort | sed 's|^|/repo/|') > "$W/siblings.txt"
# The layer and kio-extras succeed the generations of row 1311's stage, which the published tree does not hold: their edition
# snapshot leaves out the tree's stereo-layer and kio-extras (the gate refuses one package in two versions), and the previous
# folder supplies the staged ones (previous() below)
grep -v -e '/pool/main/s/stereo-layer/' -e '/pool/main/k/kio-extras/' "$W/siblings.txt" > "$W/siblings-given.txt"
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
open(os.path.join(new, 'Release'), 'w').write('Origin: Sparky Stereo OS\nLabel: row 1316 round\nArchitectures: amd64 all\n'
    f'Date: {email.utils.formatdate(usegmt=True)}\nSHA256:\n {hashlib.sha256(packages).hexdigest()} {len(packages)} Packages\n')
PY
}
collect() { # collect WORK_DIR: the debs of a finished build into the round's repository (copied, never linked)
	cp --no-preserve=links "$1"/lc/*.deb "$W/new/"
	index
}
previous() { # previous SOURCE: the +lc1 debs of the generation a source succeeds, for the link gate: row 1311's stage for the
	# layer and kio-extras, the published tree for dolphin and kphotoalbum
	local dir=$W/$1-prev from
	case $1 in
	stereo-layer | kio-extras) from=$GIVEN/$1 ;;
	*) from=$TREE/pool/main/${1:0:1}/$1 ;;
	esac
	mkdir -p "$dir"
	cp "$from"/*+lc1_amd64.deb "$from"/*+lc1_all.deb "$dir/" 2>/dev/null || true
	# kio-extras +stereo3d6 depends on libstereo-layer1 (>= 1.26.0), which only the stage has
	[ "$1" != kio-extras ] || cp "$GIVEN"/stereo-layer/*+lc1_amd64.deb "$dir/"
	echo "$dir"
}
build() { # build SOURCE SOURCE_DIR ROUND_SOURCES [PROFILES]
	local name=${1:?} siblings=$W/siblings.txt
	case $name in stereo-layer | kio-extras) siblings=$W/siblings-given.txt ;; esac
	index
	rm -rf "${BW:?}/${name}-work"
	# no flat repository while it holds no package (an empty folder gave the pattern itself to the link gate, row 746)
	local new=
	! compgen -G "$W/new/*.deb" >/dev/null || new=$W/new
	ROUND_SOURCES=$3 SPARKY_BUILD_PROFILES=${4:-} "$DEPTH/build.sh" "$name" "$BW/$name-work" "$2" "$(previous "$name")" "$TREE" "$W/archive" "$new" "$siblings" \
		|| { echo "== $name: the build failed; the end of its log:"; tail -40 "$BW/$name-work/build.log"; exit 1; }
	grep -E 'link check passed|verified [0-9]+ packages|lc1 link note' "$BW/$name-work/build.log" | tail -8
	collect "$BW/$name-work"
}
in_container() { # in_container NAME SCRIPT ARGS...: a recipe script inside the migration container, no network
	local name=$1; shift
	docker run --rm --pull=never --name "$name" --ulimit core=1 --cpus "$THREADS" --platform linux/amd64 --network none -e SOURCE_DATE_EPOCH="$SOURCE_DATE_EPOCH" \
		-v "$TREE":/repo:ro -v "$GIVEN":/given:ro -v "$HERE/../..":/toolkit:ro -v "$W":/work --entrypoint bash "$IMAGE" -c 'set -e; "$@"; chown -R 1000:1000 /work' -- "$@"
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
		build stereo-layer "$W/stereo-layer-src" '' nocheck
		;;
	kio-extras)
		rm -rf "${W:?}/$step-src"; mkdir -p "$W/$step-src"
		export SOURCE_DATE_EPOCH=$(python3 "$HERE/../../repo/reproducible.py" epoch "$HERE")
		dsc=$(cd "$GIVEN/$step" && ls "$step"_*+stereo3d6+lc1.dsc)
		in_container "${BUILD_NAME_PREFIX}-source-$step" bash -c "TMPDIR=/work/tmp-$step; mkdir -p \$TMPDIR; export TMPDIR; /toolkit/packages/wide-flat-1316/next-source-kio-extras.sh /given/$step/$dsc /work/$step-src; rm -rf \$TMPDIR; cp /given/$step/${step}_*.orig.tar.* /work/$step-src/" | tail -6
		# built after the layer: stereo-layer's published binaries are left out of the candidate side, its new ones are in the flat repository
		build "$step" "$W/$step-src" stereo-layer
		;;
	dolphin)
		rm -rf "${W:?}/$step-src"; mkdir -p "$W/$step-src"
		export SOURCE_DATE_EPOCH=$(python3 "$HERE/../../repo/reproducible.py" epoch "$HERE")
		dsc=$(cd "$TREE" && ls pool/main/"${step:0:1}/$step/$step"_*+stereo3d10+lc1.dsc)
		in_container "${BUILD_NAME_PREFIX}-source-$step" bash -c "TMPDIR=/work/tmp-$step; mkdir -p \$TMPDIR; export TMPDIR; /toolkit/packages/wide-flat-1316/next-source-dolphin.sh /repo/$dsc /work/$step-src; rm -rf \$TMPDIR; cp /repo/pool/main/${step:0:1}/$step/${step}_*.orig.tar.* /work/$step-src/" | tail -6
		build "$step" "$W/$step-src" "stereo-layer kio-extras"
		;;
	kphotoalbum)
		rm -rf "${W:?}/$step-src"; mkdir -p "$W/$step-src"
		export SOURCE_DATE_EPOCH=$(python3 "$HERE/../../repo/reproducible.py" epoch "$HERE")
		dsc=$(cd "$TREE" && ls pool/main/"${step:0:1}/$step/$step"_*+stereo3d4+lc1.dsc)
		in_container "${BUILD_NAME_PREFIX}-source-$step" bash -c "TMPDIR=/work/tmp-$step; mkdir -p \$TMPDIR; export TMPDIR; /toolkit/packages/wide-flat-1316/next-source-kphotoalbum.sh /repo/$dsc /work/$step-src; rm -rf \$TMPDIR; cp /repo/pool/main/${step:0:1}/$step/${step}_*.orig.tar.* /work/$step-src/" | tail -6
		build "$step" "$W/$step-src" "stereo-layer kio-extras dolphin"
		;;
	*) echo "unknown step $step" >&2; exit 2 ;;
	esac
	touch "$W/$step.done"
done
(cd "$W/new" && sha256sum ./*.deb > SHA256SUMS && wc -l SHA256SUMS)
