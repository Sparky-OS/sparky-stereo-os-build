# Sparky Stereo OS, queue row 642: vlc-stereo +stereo3d23, the +stereo3d22+lc1 source (published by round r1204b) made plain again (repo/plain-from-lc.py), with 0046 (the automatic decoder choice tries VLC's own VA-API and VDPAU modules first, whose pictures the OpenGL output takes where the GPU decoded them, then the copy-back path where copying back is allowed, then software; a film decoded in software where hardware formats were offered, or on another GPU than the one chosen for players, says why once on the picture) added as its own patch at the end of the series, built through Lean Code. Runs as root inside a container of the published set (Debian testing, deb-multimedia and the edition's repository pinned at 1001); mounts: /in the +stereo3d22+lc1 source package, /toolkit sparky-os, /patches the hardware-decode VLC patches, /prev the +stereo3d22+lc1 .deb files for the link and start gate, /out. Created by Daniel Ramos (Capitain Jack) 2026/12/06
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
P=0046-EDITION-ONLY-hardware-modules-first-and-say-software-decoding.patch
apt-get -y --error-on=any update >/dev/null 2>&1 </dev/null
apt-get -y --no-install-recommends install devscripts quilt xz-utils >/dev/null 2>&1 </dev/null
mkdir -p /out/lc && cd /out/lc && cp /in/* .
dpkg-source -x vlc_3.0.24-1+stereo3d22+lc1.dsc src >/dev/null 2>&1
# back to the authored +stereo3d22: the checked inverse of lean.debian_prepare
python3 /toolkit/repo/plain-from-lc.py --drop-plan src
cd src
cp /patches/$P debian/patches/$P
echo $P >> debian/patches/series
QUILT_PATCHES=debian/patches quilt push -a
dch --date "$SOURCE_DATE_RFC2822" --newversion 3.0.24-1+stereo3d23 --distribution unstable 'The graphics card decodes films by default where the output can take its pictures (0046, queue row 642). The automatic decoder choice went to software whenever copying decoded pictures back was not allowed, which is the default on every computer without a measured record, so VLC'"'"'s own VA-API and VDPAU modules were never tried and nothing was said: on AMD Renoir a 3840x2160 HEVC Main 10 film took 86.6 % of a processor core, against 9.6 % with VLC'"'"'s own VA-API module. Now VLC'"'"'s own modules come first, then copying back where the person or the machine'"'"'s record allows it, then software. A film decoded in software although its decoder offered hardware formats, because copying back is off or for a reason libmedia-gpu-route gives, or decoded on another GPU than the one chosen for players, says why once at the bottom of the picture for eight seconds, in the person'"'"'s language (libmedia-gpu-route'"'"'s words), and in the log. An explicit decoder choice keeps its meaning.'
head -14 debian/changelog
PYTHONPATH=/toolkit python3 -m lean.debian_prepare . 3.0.24-1+stereo3d23+lc1 --toolkit /toolkit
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
cd /out/lc && dpkg-source -x vlc_3.0.24-1+stereo3d23+lc1.dsc src2 >/dev/null 2>&1; chown -R "$B" /out
cd src2
rc=0
bash /run/as-build-user.sh "$B" env SPARKY_LC_PREVIOUS_DIR=/prev SPARKY_LC_ARCHIVE_CONFIG="$SPARKY_LC_ARCHIVE_CONFIG" SPARKY_LC_SCRATCH="$SPARKY_LC_SCRATCH" dpkg-buildpackage -us -uc -b -j4 > /out/build.log 2>&1 || rc=$?
echo "dpkg-buildpackage exit $rc" >> /out/build.log
[ "$rc" = 0 ] || { echo BUILD-FAILED; tail -30 /out/build.log; chown -R 1000:1000 /out; exit "$rc"; }
cd /out/lc && PYTHONPATH=/toolkit python3 -m lean.release check-debs /out/lc/*+lc1_*.deb
chown -R 1000:1000 /out
ls /out/lc
