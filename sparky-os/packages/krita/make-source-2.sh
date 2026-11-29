#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/11/28
# Copyright 2026 under the GNU GPL3 License
# Sparky Stereo OS: the +lc1 source of krita 1:6.0.4.1+dfsg-1+stereo3d2 (queue row 148, Krita's milestone 2: the depth
# layers), the successor of the staged 1:6.0.4.1+dfsg-1+stereo3d1+lc1 made by repo/lc-successor.py --in-place
# --overlay: the predecessor's debian/ stays as it is (its changelog a byte identical suffix of the new one) but for this
# tree's Lean Code toolkit and the overlay: the depth layers' three patches (series-stereo3d2) and their catalogue patch
# after the series, debian/control (Build-Depends libstereo-layer-dev (>= 1.24.0~), whose libstereo-policy carries the
# depth layers' shared model, stereo-depth.h) and debian/copyright (the new files). The appended patches are applied by
# dpkg-source itself when it packs the tree (no quilt in the build image). Nothing is built here:
# release/build-from-lc-dsc.sh builds the .dsc (build-2.sh does both).
#   make-source-2.sh PREVIOUS OUT IMAGE
#   PREVIOUS  a folder with krita_6.0.4.1+dfsg-1+stereo3d1+lc1.dsc, its Debian tarball and krita_6.0.4.1+dfsg.orig.tar.xz
#             (checked against source-stereo3d1.sha256)
#   OUT       an empty folder: receives the new .dsc and Debian tarball and the orig tarball
#   IMAGE     an image with dpkg-dev and python3 (the build image)
# The date of the source is this folder's last commit (repo/reproducible.py), never the clock.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
TOP=$(cd "$HERE/../.." && pwd)
[ $# -eq 3 ] || { sed -n '/^#   make-source-2/,/^# The date/p' "$0" | sed 's/^# \?//' >&2; exit 2; }
PREV=$(realpath "$1") OUT=$(mkdir -p "$2" && cd "$2" && pwd) IMG=$3
[ -z "$(ls -A "$OUT")" ] || { echo "$OUT is not empty" >&2; exit 1; }
EPOCH=${SOURCE_DATE_EPOCH:-$(python3 "$TOP/repo/reproducible.py" epoch "$HERE")}
(cd "$PREV" && sha256sum --check --quiet --ignore-missing "$HERE/source-stereo3d1.sha256")
docker run --rm --pull=never --name "${SPARKY_CONTAINER_PREFIX:-krita}-source2-$$" --ulimit core=1 --network none --platform linux/amd64 \
	--user "$(id -u):$(id -g)" -e HOME=/tmp -e SOURCE_DATE_EPOCH="$EPOCH" -e DEBFULLNAME='Daniel Ramos (Capitain Jack)' -e DEBEMAIL=Capitain_Jack@yahoo.com \
	-v "$TOP":/toolkit:ro -v "$HERE":/recipe:ro -v "$PREV":/prev:ro -v "$OUT":/out "$IMG" bash -c '
	set -euo pipefail
	W=$(mktemp -d)
	cd "$W"
	cp /prev/krita_6.0.4.1+dfsg-1+stereo3d1+lc1.dsc /prev/krita_6.0.4.1+dfsg-1+stereo3d1+lc1.debian.tar.xz /prev/krita_6.0.4.1+dfsg.orig.tar.xz .
	dpkg-source -x --skip-patches krita_6.0.4.1+dfsg-1+stereo3d1+lc1.dsc prev >/dev/null
	mkdir -p overlay/patches
	cp prev/debian/patches/series overlay/patches/series
	[ -z "$(tail -c1 overlay/patches/series)" ] || echo >> overlay/patches/series
	while read -r p; do
		[ -n "$p" ] || continue
		cp "/recipe/patches/$p" overlay/patches/
		echo "$p" >> overlay/patches/series
	done < /recipe/patches/series-stereo3d2
	cp /toolkit/translations/krita-order148b-depth-layers.po.patch overlay/patches/
	echo krita-order148b-depth-layers.po.patch >> overlay/patches/series
	python3 - prev/debian/control overlay/control <<"CONTROL"
import sys
from pathlib import Path
s = Path(sys.argv[1]).read_text()
old, new = "libstereo-layer-dev (>= 1.22.0~)", "libstereo-layer-dev (>= 1.24.0~)"
# the depth layers take their arithmetic from libstereo-policy 1.24.0 (stereo-depth.h), which libstereo-layer-dev 1.24.0 brings
assert s.count(old) == 1, old
Path(sys.argv[2]).write_text(s.replace(old, new))
CONTROL
	python3 - prev/debian/copyright overlay/copyright <<"COPYRIGHT"
import sys
from pathlib import Path
s = Path(sys.argv[1]).read_text()
anchor = "\nFiles: libs/ui/opengl/KisStereoCanvasLayer.cpp libs/ui/opengl/KisStereoCanvasLayer.h\n"
assert s.count(anchor) == 1
stanza = """
Files: libs/image/kis_depth_layer.cc libs/image/kis_depth_layer.h libs/ui/canvas/KisStereoDepthComposer.cpp libs/ui/canvas/KisStereoDepthComposer.h libs/ui/input/kis_depth_layer_action.cpp libs/ui/input/kis_depth_layer_action.h
Copyright: 2026 Daniel Campos Ramos <Capitain_Jack@yahoo.com>
License: GPL-2+
"""
Path(sys.argv[2]).write_text(s.replace(anchor, stanza + anchor))
COPYRIGHT
	grep -q "^License: GPL-2+$" overlay/copyright
	mkdir -p "$W/successor"
	PYTHONPATH=/toolkit python3 /toolkit/repo/lc-successor.py --work "$W/successor" --in-place --overlay overlay --next 1:6.0.4.1+dfsg-1+stereo3d2 \
		--item "Sparky Stereo OS: the depth layers (queue row 148, Krita'"'"'s milestone 2). A depth layer is a group of layers at one depth the artist sets, in pixels of separation in the image, three decimals and unclamped; each eye of the stereo canvas sees it moved by half its depth, the left eye to the left for a positive depth (behind the screen), the right eye to the right; layers in no depth layer stay at the screen, and a depth layer inside another is at its own depth, never the sum. The arithmetic is the stereo layer'"'"'s shared model (libstereo-policy'"'"'s stereo-depth.h), the same as GIMP'"'"'s depth layers. Each eye'"'"'s picture is the image composited as Krita composites it, every depth layer moved: a whole move as a copy, a fractional one by the shared model. .kra keeps the depth in the group layer'"'"'s depth-layer attribute, so a Krita without depth layers opens a plain group. Layer > Group > New Depth Layer, Pop the Depth Layer and Sink the Depth Layer; the Layers docker'"'"'s Depth row; the canvas input action Depth Layer: 8 (pop) or 7 (sink) held with a drag over the canvas, 0.1 pixel of separation for each pixel moved, one undo step a gesture (patches 0018 to 0020)." \
		--item "The strings in nine languages besides English (krita-order148b-depth-layers.po.patch)." \
		--item "debian/control: Build-Depends libstereo-layer-dev (>= 1.24.0~)." \
		--item "debian/copyright: the new files." \
		--source-date-epoch "$SOURCE_DATE_EPOCH" krita_6.0.4.1+dfsg-1+stereo3d1+lc1.dsc /out
	cp krita_6.0.4.1+dfsg.orig.tar.xz /out/
'
ls -la "$OUT"
