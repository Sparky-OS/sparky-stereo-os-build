# Sparky Stereo OS, queue row 642 (continuation 15): vlc-stereo +stereo3d30, the +stereo3d29+lc1 source (accepted and staged by row 642) made plain again (repo/plain-from-lc.py), with 0058 to 0062 added at the end of the series and the PipeWire output's 0004 applied to debian/pw (the sound findings: the Ogg demuxer's packets before the first timestamp, a mono stream without a layout, the forced PS demuxer, DSD, a seek to the end of the stream, the PipeWire output's channel positions), built through Lean Code. Runs as root inside a container of the published set (Debian testing, deb-multimedia and the edition's repository pinned at 1001); mounts: /in the +stereo3d29+lc1 source package, /toolkit sparky-os, /patches the hardware-decode VLC patches, /pwpatches the PipeWire output's patches, /prev the +stereo3d29+lc1 .deb files for the link and start gate, /out. Created by Daniel Ramos (Capitain Jack) 2026/12/07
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
PATCHES="0058-demux-ogg-send-the-packets-queued-before-the-first-timestamp.patch 0059-avcodec-audio-take-the-default-layout-when-the-decoder-gives-none.patch 0060-ps-remove-forced-submodule.patch 0061-Add-DSD-FourCCs.patch 0062-avformat-let-libavformat-seek-to-the-end-of-the-stream.patch"
apt-get -y --error-on=any update >/dev/null 2>&1 </dev/null
apt-get -y --no-install-recommends install devscripts quilt xz-utils >/dev/null 2>&1 </dev/null
mkdir -p /out/lc && cd /out/lc && cp /in/* .
dpkg-source -x vlc_3.0.24-1+stereo3d29+lc1.dsc src >/dev/null 2>&1
# back to the authored +stereo3d29: the checked inverse of lean.debian_prepare
python3 /toolkit/repo/plain-from-lc.py --drop-plan src
cd src
for P in $PATCHES; do cp /patches/$P debian/patches/$P; echo $P >> debian/patches/series; done
QUILT_PATCHES=debian/patches quilt push -a
# the PipeWire output is Debian's vlc-plugin-pipewire copied into debian/pw (its patches in vlc-stereo-packaging/patches/pipewire,
# applied with patch -p1 as the packaging's build.sh does): 0004 lists the channels in VLC's order and a mono stream as the front centre
patch -d debian/pw -p1 --no-backup-if-mismatch < /pwpatches/0004-pipewire-fix-channel-order.patch
# +stereo3d29 depends on libmedia-gpu-route 0.2.10 or later (0054); 0058 to 0062 call nothing of it
grep -c '0\.2\.10+lc1' debian/control | grep -qx 2 || { echo "debian/control: the two libmedia-gpu-route relations are not 0.2.10" >&2; exit 1; }
dch --date "$SOURCE_DATE_RFC2822" --newversion 3.0.24-1+stereo3d30 --distribution unstable 'Sound files that played wrong or not at all now play (0058 to 0062, queue row 642): a Speex file written by FFmpeg decoded as a loud noise and an Ogg FLAC file played a tenth of a second, because the Ogg demuxer dropped the packets read before the first timestamp (0058); a mono file whose decoder gives no channel layout, such as TTA, played in the left speaker only (0059, the default layout as before FFmpeg 5.1); a file no demuxer reads was taken by the forced MPEG-PS demuxer and played silence, saying nothing (0060, Thomas Guillem); DSF and DFF (DSD) files had no decoder (0061, Marvin Scholz) and a DFF file was refused because a seek to the end of the stream was (0062); every mono file played in the left speaker only and a multichannel one reached the wrong speakers, because the PipeWire output listed the channels in the order of VLC'"'"'s mask and wrote over the mono position (the PipeWire output'"'"'s 0004, Rémi Denis-Courmont'"'"'s order of VLC master).'

head -8 debian/changelog
PYTHONPATH=/toolkit python3 -m lean.debian_prepare . 3.0.24-1+stereo3d30+lc1 --toolkit /toolkit
# libmedia-gpu-route 0.2.11 is staged, not published (the round takes it): installed first, and offered to the link gate as a sibling
apt-get -y --no-install-recommends install /route/libmedia-gpu-route0_0.2.11+lc1_amd64.deb /route/libmedia-gpu-route-dev_0.2.11+lc1_amd64.deb > /out/route-install.log 2>&1 </dev/null || { tail -20 /out/route-install.log; exit 1; }
ls /route/libmedia-gpu-route0_0.2.11+lc1_amd64.deb > /out/siblings.txt
# +stereo3d29, the link gate's previous build, goes to the round with 0.2.11 (staged): offered to the gate beside it
ls /prevroute/libmedia-gpu-route0_0.2.11+lc1_amd64.deb > /out/previous-siblings.txt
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
cd /out/lc && dpkg-source -x vlc_3.0.24-1+stereo3d30+lc1.dsc src2 >/dev/null 2>&1; chown -R "$B" /out
cd src2
rc=0
bash /run/as-build-user.sh "$B" env SPARKY_LC_PREVIOUS_DIR=/prev SPARKY_LC_PREVIOUS_SIBLINGS_FILE=/out/previous-siblings.txt SPARKY_LC_SIBLINGS_FILE=/out/siblings.txt SPARKY_LC_ARCHIVE_CONFIG="$SPARKY_LC_ARCHIVE_CONFIG" SPARKY_LC_SCRATCH="$SPARKY_LC_SCRATCH" dpkg-buildpackage -us -uc -b -j4 > /out/build.log 2>&1 || rc=$?
echo "dpkg-buildpackage exit $rc" >> /out/build.log
[ "$rc" = 0 ] || { echo BUILD-FAILED; tail -30 /out/build.log; chown -R 1000:1000 /out; exit "$rc"; }
cd /out/lc && PYTHONPATH=/toolkit python3 -m lean.release check-debs /out/lc/*+lc1_*.deb
chown -R 1000:1000 /out
ls /out/lc
