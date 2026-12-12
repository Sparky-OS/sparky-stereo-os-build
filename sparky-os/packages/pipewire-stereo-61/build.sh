#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright 2026 Daniel Campos Ramos
# The edition's PipeWire: Debian's source as Debian testing ships it, our four patches on top, nothing else changed.
# Runs inside the build container (build-amd64.sh starts it) as an ordinary user with the build dependencies installed.
# Versions: versions.sh. SOURCE_INPUT (optional) is a folder holding the Debian .dsc and its archives; without it the
# source comes from the container's deb-src index. Either way it must match source.sha256.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
TOOLKIT=$(cd "$HERE/../.." && pwd)
. "$HERE/versions.sh"
: "${OUT:?}" "${SOURCE_DATE_EPOCH:?the recipe date from build-provenance.sh}"
export DEBEMAIL=Capitain_Jack@yahoo.com DEBFULLNAME='Daniel Ramos (Capitain Jack)'
export DEB_BUILD_OPTIONS=parallel=4
mkdir -p "$OUT"
cd "$OUT"
HTTPS_ONLY_APT_CONF="$OUT/https-only-apt.conf" sh /run/https-only-apt.sh
export APT_CONFIG="$OUT/https-only-apt.conf"
if [ -n "${SOURCE_INPUT:-}" ]; then
    cp "$SOURCE_INPUT"/*.dsc "$SOURCE_INPUT"/*.tar.* "$OUT/"
else
    apt-get source --download-only "pipewire=$DEBIAN_VERSION"
fi
sha256sum -c "$HERE/source.sha256"
dpkg-source -x "pipewire_$DEBIAN_VERSION.dsc" source
mkdir -p source/debian/patches
for patch in 0001-gst-multiview-format.patch 0002-installed-jack-examples-runpath.patch 0003-param-results-never-complete-pending-work.patch \
    0004-v4l2-offer-the-mode-the-device-holds-first.patch 0005-pwtest-no-crash-collector-for-expected-aborts.patch \
    0006-v4l2-a-format-asked-for-one-at-a-time-is-not-lost.patch \
    0007-videoadapter-read-the-follower-formats-again-before-a-negotiation.patch \
    0008-videoconvert-ffmpeg-the-held-mode-first-passed-through.patch \
    0009-videoconvert-a-dropped-frame-on-the-node-properties.patch \
    0010-gst-pipewiresrc-no-restart-when-the-running-caps-still-fit.patch \
    0011-gst-pipewiresrc-copy-borrowed-memptr-chunks.patch; do
    install -m644 "$HERE/patches/$patch" source/debian/patches/
    printf '%s\n' "$patch" >>source/debian/patches/series
done
# The same private JACK implementation supplies both libraries and examples.
# Its existing exact-version shlibs map avoids a false dependency on jackd2;
# no missing-library/dependency check is disabled.
python3 - source/debian/rules <<'PYRULES'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
old = '\t\t-ppipewire-jack \\\n'
assert s.count(old) == 1
s = s.replace(old, old + '\t\t$(if $(filter pipewire-tests,$(built_binaries)),-ppipewire-tests) \\\n')
local = '\t\t-Ldebian/pipewire-jack.shlibs.local'
assert s.count(local) == 1
s = s.replace(local, '\t\t-Sdebian/pipewire-jack \\\n' + local)
# Row 682: PipeWire's own FFmpeg converter (videoconvert-ffmpeg.c) is built, linked to the edition's FFmpeg, so a camera
# node made through the video adapter can decode its held Motion-JPEG mode for a program that takes only uncompressed video.
# On amd64 only, chosen by debian/rules from the host architecture (one source, one version for both architectures, as
# Multi-Arch: same needs): the converter is part of the camera's node inside the 64-bit PipeWire service, and a 32-bit
# program is a client of that node, so it needs none of it. Built on i386 too, libspa-0.2-modules:i386 depended on the
# FFmpeg i386 libraries, and every system with PipeWire's 32-bit library installed 181 more i386 packages (REVIEW-c7).
old = '\t\t-Dffmpeg=disabled \\\n'
assert s.count(old) == 1
s = s.replace(old, '\t\t-Dffmpeg=$(SPARKY_FFMPEG) \\\n')
anchor = 'override_dh_auto_configure:\n'
assert s.count(anchor) == 1
s = s.replace(anchor, '''# Row 682 (the edition): PipeWire's FFmpeg converter and plugins on amd64 only; the camera's converter runs in the
# 64-bit service, so the i386 twins are built without FFmpeg, as Debian builds both
ifeq ($(DEB_HOST_ARCH),amd64)
SPARKY_FFMPEG = enabled
else
SPARKY_FFMPEG = disabled
endif

# the FFmpeg plugins -Dffmpeg adds (the codec nodes and the filter graph's FFmpeg plugin; the converter is inside
# videoconvert), installed where they are built
override_dh_install:
\tdh_install
ifeq ($(SPARKY_FFMPEG),enabled)
\tdh_install -plibspa-0.2-modules --autodest usr/lib/$(DEB_HOST_MULTIARCH)/spa-0.2/ffmpeg \\
\t\tusr/lib/$(DEB_HOST_MULTIARCH)/spa-0.2/filter-graph/libspa-filter-graph-plugin-ffmpeg.so
endif

''' + anchor)
p.write_text(s)
PYRULES
python3 - source/debian/control <<'PYCONTROL'
import pathlib, sys
c = pathlib.Path(sys.argv[1])
s = c.read_text()
old = 'Build-Depends: '
assert s.count(old) == 1
# the edition's FFmpeg (epoch 10, deb-multimedia's numbering): Debian's older FFmpeg never satisfies these; amd64 only, as
# debian/rules builds the converter (the i386 twins are built without it)
s = s.replace(old, old + 'libavcodec-dev (>= 10:9.1) [amd64], libavfilter-dev (>= 10:9.1) [amd64], libavutil-dev (>= 10:9.1) [amd64], libswscale-dev (>= 10:9.1) [amd64],\n               ', 1)
c.write_text(s)
PYCONTROL
TOOLKIT="$TOOLKIT" VERSION="$VERSION" python3 - source/debian/changelog <<'PY'
import os,pathlib,sys
sys.path.insert(0,os.environ['TOOLKIT']+'/repo')
import reproducible
p=pathlib.Path(sys.argv[1]);date=reproducible.rfc2822(os.environ['SOURCE_DATE_EPOCH'])
p.write_text('pipewire ('+os.environ['VERSION']+') unstable; urgency=medium\n\n  * Preserve negotiated multiview formats in the GStreamer adapter.\n  * Keep installed JACK examples on their exact PipeWire JACK sibling.\n  * Never take a param result as the completion of a link\'s or a node\'s pending work (a frozen screencast after a renegotiation).\n  * Ship the four files both architectures share as authored (Lean Code payload preservation plan), so the second architecture installs over Debian\'s twin pair (queue row 1119).\n  * Offer the mode a camera holds first in the V4L2 source, at the rate it holds, so a program that asks for no mode gets the mode the person chose on the Camera page, or the camera\'s best mode (queue row 682).\n  * Build PipeWire\'s own FFmpeg converter against the edition\'s FFmpeg, so a camera node made through the video adapter decodes its held Motion-JPEG mode for a program that takes only uncompressed video (queue row 682). On amd64 only: the converter runs in the camera\'s node inside the 64-bit service, so the i386 twins are built without FFmpeg, as Debian builds them, and a system with PipeWire\'s 32-bit library installs no 32-bit FFmpeg.\n  * pwtest: a core limit of 1, so the tests that abort on purpose start no crash collector on the build host.\n  * The V4L2 source offers each raw format with and without a modifier also to a caller that asks for one format at a time, as the video adapter asks its follower (queue row 682).\n  * The video adapter reads its follower\'s formats again before a client negotiates, so its converter starts from the mode a camera holds, and gives the converter the list only when it changed; it reads the whole list only when the follower\'s first format (a camera\'s held mode) changed or the follower announced new formats, so a link to a suspended camera negotiates at once instead of reading the camera once for every format the program offers (queue row 682).\n  * The FFmpeg video converter offers a camera\'s held mode first, as it is when compressed, then converted; the same format on both sides is copied into buffers the link allocates; converted formats carry no modifier; once the follower\'s formats are known no raw format of any size follows them; a port cleared in convert mode clears its side\'s format, so a program that named its own mode no longer leaves it to the next program and the converter is never set up against a cleared format (queue row 682).\n  * The FFmpeg video converter\'s outside port asks buffers that hold the camera\'s largest frame for a compressed format (two bytes a pixel, or the follower\'s own buffer size when the other port already has its buffers), from its own format alone, as the video adapter sets it before negotiating its follower; a frame that still does not fit is dropped and said once, never passed on cut (queue row 682).\n  * The FFmpeg video converter puts a frame its copy dropped on its node\'s properties (sparky.video.frame-dropped, with the frame\'s size and the buffer\'s), and the video adapter passes its converter\'s sparky.* properties on to the camera\'s node, where the Camera page says it to the person (queue row 682).\n  * Carry upstream\'s 97699d70 by Viorel Cernateanu: pipewiresrc no longer disconnects and connects its stream again at a reconfigure while the caps it runs with still fit, so a GStreamer camera program that restarts its own pipeline at that moment (Kamoso, after its first frame) no longer waits 30 s for a link that never negotiates (queue row 682).\n  * Carry Cryolitia PukNgae\'s open merge request 3117: pipewiresrc copies a frame whose memory PipeWire lends it (MemPtr) before handing it on, so a frame still being read downstream when PipeWire takes the link\'s buffers away (a pause, a suspend, a renegotiation) no longer reads unmapped memory; memory with its own file descriptor is still shared. Kamoso\'s camera thread crashed this way when an effect was chosen with a camera made through the video adapter (queue row 682).\n\n -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  '+date+'\n\n'+p.read_text())
PY
cd source
# Doxygen reads these sources for pipewire-doc (doc/Doxyfile.in, doc/meson.build): projected before the build, the
# tutorials' code fragments came out empty and the example and header pages showed lean code, unlike Debian's. They are
# comments read by a generator (LEAN-CODE-POLICY.md), so they stay authored in the build tree; the installed headers are
# still projected with their HR companion.
examples='Doxygen reads the examples for pipewire-doc: snippet takes the [title] and [code] markers from their comments and each example page shows the file (doc/Doxyfile.in EXAMPLE_PATH)'
headers='Doxygen documents these headers for pipewire-doc and shows each one as its source page (doc/Doxyfile.in INPUT)'
# Doxygen also reads src/pipewire/*.c (doc/meson.build pipewire_sources) and names each function's definition as
# FILE.c:LINE in pipewire-doc. Projected, these nine gave lean line numbers on 47 pages (564 lines; GLib's trap 13 in the
# edition-packaging skill); the others read there are left whole by the projection or give no such reference.
definitions='Doxygen names the definitions in this file by line in pipewire-doc (doc/meson.build pipewire_sources in doc/Doxyfile.in INPUT)'
definition_files=()
for file in buffers control core impl-core impl-device introspect stream thread timer-queue; do
    definition_files+=(--preserve-source "src/pipewire/$file.c" "$definitions")
done
PYTHONPATH="$TOOLKIT" python3 -m lean.debian_prepare . "$LC_VERSION" \
    --preserve-source 'doc/examples/*.c' "$examples" --preserve-source 'src/examples/*.c' "$examples" \
    --preserve-source 'spa/examples/*.c' "$examples" --preserve-source 'spa/include/spa/*' "$headers" \
    --preserve-source 'src/pipewire/*.h' "$headers" "${definition_files[@]}"
# Every architecture of these Multi-Arch: same packages ships these four files, and dpkg wants their bytes equal across
# architectures. On a machine with Debian's twin pair, dpkg-stereo projects them and records the authored original, and
# the edition dpkg's shared-file check then wants that original from our second architecture: shipped projected, it
# stopped with "trying to overwrite shared" (queue row 1119; lean/LC-PACKAGES.md, files kept as their authors ship them).
python3 - debian/sparky-lean-payload-preserve.json <<'PYPLAN'
import json, sys
why = ('every architecture of this Multi-Arch: same package ships it and dpkg compares their bytes; as authored it '
       'matches what dpkg-stereo recorded for Debian\'s twin pair (queue row 1119)')
plan = {'pipewire': ['/usr/lib/systemd/user/pipewire.service'], 'pipewire-jack': ['/usr/bin/pw-jack'],
        'pipewire-v4l2': ['/usr/bin/pw-v4l2'], 'libspa-0.2-dev': ['/usr/include/spa-0.2/spa/utils/cleanup.h']}
with open(sys.argv[1], 'w') as out:
    json.dump({name: {path: why for path in paths} for name, paths in plan.items()}, out, indent=1, sort_keys=True)
    out.write('\n')
PYPLAN
python3 "$TOOLKIT/repo/reproducible.py" normalize "$SOURCE_DATE_EPOCH" debian
dpkg-buildpackage -us -uc -sa -j4
cd "$OUT"
PYTHONPATH="$TOOLKIT" python3 -m lean.release check-debs ./*"$LC_VERSION"*.deb
