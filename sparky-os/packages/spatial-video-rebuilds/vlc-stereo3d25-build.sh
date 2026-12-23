# Sparky Stereo OS, queue row 642 (continuation 4): vlc-stereo +stereo3d25, the +stereo3d24+lc1 source (accepted and staged by row 642) made plain again (repo/plain-from-lc.py), with 0048 to 0052 added at the end of the series: upstream's AV1 commits (Wassim Lalaoui's 903ff61665 and a73901c466, Thomas Guillem's b7519c87c4 and 9a22ccb72f) and the edition's 0052 (the hardware-only AV1 decoder built on Linux, taking a film a copy path decodes, and a film no GPU of the computer decodes said once in a session, libmedia-gpu-route 0.2.6), built through Lean Code. Runs as root inside a container of the published set (Debian testing, deb-multimedia and the edition's repository pinned at 1001); mounts: /in the +stereo3d24+lc1 source package, /toolkit sparky-os, /patches the hardware-decode VLC patches, /prev the +stereo3d24+lc1 .deb files for the link and start gate, /out. Created by Daniel Ramos (Capitain Jack) 2026/12/06
# Copyright 2026 under the GNU GPL3 License
set -euo pipefail
REPRO=/toolkit/repo/reproducible.py
: "${SOURCE_DATE_EPOCH:?a source is dated by its recipe, never by the clock: export SOURCE_DATE_EPOCH (python3 sparky-os/repo/reproducible.py epoch RECIPE_DIR) or run through build-provenance.sh}"
SOURCE_DATE_RFC2822=$(python3 "$REPRO" rfc2822 "$SOURCE_DATE_EPOCH")
export SOURCE_DATE_EPOCH SOURCE_DATE_RFC2822
# apt over HTTPS only (ORDER 400b, CVE-2026-109518): the container mounts the host's CA bundle at /run/host-ca.crt and
# tools/https-only-apt.sh at /run/https-only-apt.sh (read-only); a missing helper stops the script
sh /run/https-only-apt.sh || exit 1
export DEBIAN_FRONTEND=noninteractive DEB_BUILD_OPTIONS=parallel=4 DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
PATCHES="0048-avcodec-fix-av1-hardware-decoding-not-being-used.patch 0049-avcodec-feed-the-AV1-profile-to-the-VA-setup.patch 0050-avcodec-vaapi-check-AV1-capabilities.patch 0051-avcodec-vaapi-increase-picture-count-for-AV1.patch 0052-EDITION-ONLY-AV1-decoded-by-a-GPU-of-the-computer-or-said-once.patch"
apt-get -y --error-on=any update >/dev/null 2>&1 </dev/null
apt-get -y --no-install-recommends install devscripts quilt xz-utils >/dev/null 2>&1 </dev/null
mkdir -p /out/lc && cd /out/lc && cp /in/* .
dpkg-source -x vlc_3.0.24-1+stereo3d24+lc1.dsc src >/dev/null 2>&1
# back to the authored +stereo3d24: the checked inverse of lean.debian_prepare
python3 /toolkit/repo/plain-from-lc.py --drop-plan src
cd src
for P in $PATCHES; do cp /patches/$P debian/patches/$P; echo $P >> debian/patches/series; done
QUILT_PATCHES=debian/patches quilt push -a
# 0052 calls media_gpu_route_decoder_told (0.2.6)
sed -i 's/libmedia-gpu-route-dev (>= 0\.2\.4+lc1)/libmedia-gpu-route-dev (>= 0.2.6+lc1)/; s/libmedia-gpu-route0 (>= 0\.2\.4+lc1)/libmedia-gpu-route0 (>= 0.2.6+lc1)/' debian/control
grep -c '0\.2\.6+lc1' debian/control | grep -qx 2 || { echo "debian/control: the two libmedia-gpu-route relations were not raised" >&2; exit 1; }
dch --date "$SOURCE_DATE_RFC2822" --newversion 3.0.24-1+stereo3d25 --distribution unstable 'AV1 films are decoded by a graphics card of the computer where one has an AV1 decoder, and where none has, that is said once in a VLC session and logged for every film (0048 to 0052, queue row 642). VLC 3.0.24 builds its hardware-only AV1 decoder for Windows only, so every AV1 film went to dav1d in software, with nothing said. It is now built on Linux too, with upstream'"'"'s AV1 commits carried: 903ff61665 and a73901c466 by Wassim Lalaoui (a decoder that has hardware, the AV1 profile for the VA setup), b7519c87c4 and 9a22ccb72f by Thomas Guillem (the VA-API capability check, ten more pictures). It also takes a film a copy path decodes, as libmedia-gpu-route names it (the NVIDIA card decodes AV1 by NVDEC and copies the pictures back; copying back is on by default); a decode on another card than the players'"'"' is said, as before. The package depends on libmedia-gpu-route 0.2.6 (media_gpu_route_decoder_told).'

head -14 debian/changelog
PYTHONPATH=/toolkit python3 -m lean.debian_prepare . 3.0.24-1+stereo3d25+lc1 --toolkit /toolkit
# libmedia-gpu-route 0.2.6 is staged, not published: installed first, and offered to the link gate as a sibling
apt-get -y --no-install-recommends install /route/libmedia-gpu-route0_0.2.6+lc1_amd64.deb /route/libmedia-gpu-route-dev_0.2.6+lc1_amd64.deb > /out/route-install.log 2>&1 </dev/null || { tail -20 /out/route-install.log; exit 1; }
ls /route/libmedia-gpu-route0_0.2.6+lc1_amd64.deb > /out/siblings.txt
# +stereo3d24, the link gate's previous build, was staged with 0.2.5: offered to the gate beside it
ls /prevroute/libmedia-gpu-route0_0.2.5+lc1_amd64.deb > /out/previous-siblings.txt
apt-get -y --no-install-recommends build-dep /out/lc/src > /out/build-dep.log 2>&1 </dev/null || { tail -20 /out/build-dep.log; exit 1; }
# the link and start gate of lean.debhelper runs the rebuilt programs in a bubblewrap root, against the archives of sources.json
: "${SPARKY_LC_ARCHIVE_CONFIG:?the signed archive configuration of the link gate (sparky-os/lean/archive.md)}"
: "${SPARKY_LC_SCRATCH:?the scratch directory of the link gate}"
apt-get -y --no-install-recommends install bubblewrap >> /out/build-dep.log 2>&1 </dev/null
mkdir -p "$SPARKY_LC_SCRATCH"
# the build runs as uid 1000: the image's own account of that uid, or builder where it has none
B=$(getent passwd 1000 | cut -d: -f1); [ -n "$B" ] || { useradd --create-home --uid 1000 builder; B=builder; }
chown -R "$B" /out
python3 "$REPRO" normalize-tree "$SOURCE_DATE_EPOCH" /out/lc/src
runuser -u "$B" -- bash -c 'cd /out/lc/src && dpkg-buildpackage -S -us -uc -d > /out/source.log 2>&1'
cd /out/lc && dpkg-source -x vlc_3.0.24-1+stereo3d25+lc1.dsc src2 >/dev/null 2>&1; chown -R "$B" /out
cd src2
rc=0
bash /run/as-build-user.sh "$B" env SPARKY_LC_PREVIOUS_DIR=/prev SPARKY_LC_PREVIOUS_SIBLINGS_FILE=/out/previous-siblings.txt SPARKY_LC_SIBLINGS_FILE=/out/siblings.txt SPARKY_LC_ARCHIVE_CONFIG="$SPARKY_LC_ARCHIVE_CONFIG" SPARKY_LC_SCRATCH="$SPARKY_LC_SCRATCH" dpkg-buildpackage -us -uc -b -j4 > /out/build.log 2>&1 || rc=$?
echo "dpkg-buildpackage exit $rc" >> /out/build.log
[ "$rc" = 0 ] || { echo BUILD-FAILED; tail -30 /out/build.log; chown -R 1000:1000 /out; exit "$rc"; }
cd /out/lc && PYTHONPATH=/toolkit python3 -m lean.release check-debs /out/lc/*+lc1_*.deb
chown -R 1000:1000 /out
ls /out/lc
