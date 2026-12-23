# Sparky Stereo OS, queue row 642 (continuation 2): vlc-stereo +stereo3d24, the +stereo3d23+lc1 source (accepted and staged by row 642) made plain again (repo/plain-from-lc.py), with 0047 (VLC's own VA-API module decodes on the GPU chosen for players, as libmedia-gpu-route 0.2.4 names it, and only for a profile the driver has; VLC's VDPAU module only where libmedia-gpu-route names an NVIDIA GPU's decoder for the film, said when that is not the players' GPU) added as its own patch at the end of the series, built through Lean Code. Runs as root inside a container of the published set (Debian testing, deb-multimedia and the edition's repository pinned at 1001); mounts: /in the +stereo3d23+lc1 source package, /toolkit sparky-os, /patches the hardware-decode VLC patches, /prev the +stereo3d23+lc1 .deb files for the link and start gate, /out. Created by Daniel Ramos (Capitain Jack) 2026/12/06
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
P=0047-EDITION-ONLY-decode-on-the-players-GPU-and-only-a-profile-the-driver-has.patch
apt-get -y --error-on=any update >/dev/null 2>&1 </dev/null
apt-get -y --no-install-recommends install devscripts quilt xz-utils >/dev/null 2>&1 </dev/null
mkdir -p /out/lc && cd /out/lc && cp /in/* .
dpkg-source -x vlc_3.0.24-1+stereo3d23+lc1.dsc src >/dev/null 2>&1
# back to the authored +stereo3d23: the checked inverse of lean.debian_prepare
python3 /toolkit/repo/plain-from-lc.py --drop-plan src
cd src
cp /patches/$P debian/patches/$P
echo $P >> debian/patches/series
QUILT_PATCHES=debian/patches quilt push -a
# the converter calls media_gpu_route_players (0.2.4), and VLC's VDPAU module follows its copy-back default
sed -i 's/libmedia-gpu-route-dev (>= 0\.1\.0+lc1)/libmedia-gpu-route-dev (>= 0.2.4+lc1)/; s/libmedia-gpu-route0 (>= 0\.1\.0+lc1)/libmedia-gpu-route0 (>= 0.2.4+lc1)/' debian/control
grep -c '0\.2\.4+lc1' debian/control | grep -qx 2 || { echo "debian/control: the two libmedia-gpu-route relations were not raised" >&2; exit 1; }
dch --date "$SOURCE_DATE_RFC2822" --newversion 3.0.24-1+stereo3d24 --distribution unstable 'Films are decoded on the graphics card chosen for players, and a decode elsewhere is said (0047, queue row 642). VLC'"'"'s own VA-API module opened its decoder on the compositor'"'"'s GPU, another card than the one VLC draws on when the players'"'"' GPU does not draw the desktop; it now opens it on the GPU chosen for players, as libmedia-gpu-route 0.2.4 names it (media_gpu_route_players; the package now depends on that version, which also copies decoded pictures back by default). It also took films whose profile the driver lacks (MPEG-4 Part 2 on Mesa), which FFmpeg then decoded in software with nothing said; it now asks the driver first, as VLC 4 does for AV1 (b7519c87c4, Thomas Guillem). VLC'"'"'s VDPAU module, NVIDIA'"'"'s decoder, is taken by the automatic choice only where libmedia-gpu-route names an NVIDIA GPU'"'"'s decoder for the film, and says so when that is not the GPU chosen for players.'
head -14 debian/changelog
PYTHONPATH=/toolkit python3 -m lean.debian_prepare . 3.0.24-1+stereo3d24+lc1 --toolkit /toolkit
# libmedia-gpu-route 0.2.4 is staged, not published: installed first, and offered to the link gate as a sibling
apt-get -y --no-install-recommends install /route/libmedia-gpu-route0_0.2.4+lc1_amd64.deb /route/libmedia-gpu-route-dev_0.2.4+lc1_amd64.deb > /out/route-install.log 2>&1 </dev/null || { tail -20 /out/route-install.log; exit 1; }
ls /route/libmedia-gpu-route0_0.2.4+lc1_amd64.deb > /out/siblings.txt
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
cd /out/lc && dpkg-source -x vlc_3.0.24-1+stereo3d24+lc1.dsc src2 >/dev/null 2>&1; chown -R "$B" /out
cd src2
rc=0
bash /run/as-build-user.sh "$B" env SPARKY_LC_PREVIOUS_DIR=/prev SPARKY_LC_SIBLINGS_FILE=/out/siblings.txt SPARKY_LC_ARCHIVE_CONFIG="$SPARKY_LC_ARCHIVE_CONFIG" SPARKY_LC_SCRATCH="$SPARKY_LC_SCRATCH" dpkg-buildpackage -us -uc -b -j4 > /out/build.log 2>&1 || rc=$?
echo "dpkg-buildpackage exit $rc" >> /out/build.log
[ "$rc" = 0 ] || { echo BUILD-FAILED; tail -30 /out/build.log; chown -R 1000:1000 /out; exit "$rc"; }
cd /out/lc && PYTHONPATH=/toolkit python3 -m lean.release check-debs /out/lc/*+lc1_*.deb
chown -R 1000:1000 /out
ls /out/lc
