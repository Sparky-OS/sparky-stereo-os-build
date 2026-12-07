#!/bin/bash
# Sparky Stereo OS, libraw (queue row 642): red on Debian's LibRaw 0.22.3, green on the edition's libraw27, in one container.
# Created by Daniel Ramos (Capitain Jack) 2026/12/07
# Copyright 2026 under the GNU GPL3 License
# LibRaw's own tools name each file (raw-identify) and decode it at half size into a 16-bit TIFF (dcraw_emu -h -T -4): first
# with Debian's libraw-bin and libraw25 0.22.3-2, then with the edition's libraw-bin and libraw27 installed over them by dpkg
# (inside.sh). A Nikon High Efficiency NEF must fail first and decode second; every other file is a control and must decode
# both times to the same size.
# Usage: run.sh IMAGE DEBIAN_DEBS NEW_DEBS OUT FILE...
#   IMAGE: a Debian testing image with the runtime libraries and python3 (the rig image of a fresh install has them)
#   DEBIAN_DEBS: Debian's libraw25 and libraw-bin 0.22.3-2; NEW_DEBS: the edition's libraw27 and libraw-bin
# NAME_PREFIX names the container (default libraw-he-test). OUT/rows.tsv: build, file, exit code, TIFF size, seconds, raw-identify.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
IMAGE=$1 OLD=$(cd "$2" && pwd) NEW=$(cd "$3" && pwd) OUT=$(mkdir -p "$4" && cd "$4" && pwd)
shift 4
args=() i=0
for f in "$@"; do
	args+=(-v "$(readlink -f "$f"):/files/$i-$(basename "$f"):ro")
	i=$((i + 1))
done
docker run --rm --pull=never --name "${NAME_PREFIX:-libraw-he-test}" --ulimit core=1 --cpus 2 --network none \
	-v "$HERE":/test:ro -v "$OLD":/old:ro -v "$NEW":/new:ro -v "$OUT":/out "${args[@]}" --entrypoint bash "$IMAGE" /test/inside.sh
