#!/bin/bash
# Sparky Stereo OS: sparky-chrooter 0.1.20-1+stereo3d1+lc1, SparkyLinux's 0.1.20-1 with the EFI system partition and the
# firmware's variables in the chroot of a UEFI Live session (queue row 890).
# Created by Daniel Ramos (Capitain Jack) 2026/12/18
# Copyright 2026 under the GNU GPL3 License
# Runs inside the build container; build.sh starts it. /work is the job folder, /src SparkyLinux's source package
# (sparky-chrooter_0.1.20-1.dsc, its orig and debian tarballs from https://repo.sparkylinux.org/pool/main/s/sparky-chrooter/),
# /patches this folder's patches, /tools this folder, /toolkit the build tree's sparky-os.
trap 'chown -R 1000:1000 /work' EXIT
set -euo pipefail
: "${SOURCE_DATE_EPOCH:?a source is dated by its recipe, never by the clock: run this through build-provenance.sh (sparky_provenance_init) or export SOURCE_DATE_EPOCH}" "${SOURCE_DATE_RFC2822:?see SOURCE_DATE_EPOCH}"
export DEBIAN_FRONTEND=noninteractive DEB_BUILD_OPTIONS='parallel=4 nocheck'
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
base=0.1.20-1
cd /work
mkdir s1 && cd s1
# SparkyLinux's source package, by the sha256 of its Sources index (https://repo.sparkylinux.org/dists/core/main/source/Sources.gz)
printf '%s  %s\n' \
	adc7237514f2a270f685e5e30e566e34102b40436f2f37a388e7507ffd0c9261 /src/sparky-chrooter_$base.dsc \
	780c168121e9c4c6da78fd6ae22945b7aa91407e480f19e7ad7352523a573feb /src/sparky-chrooter_0.1.20.orig.tar.xz \
	74f740114c61bcc9c06d03ec379d94d0d452122c702e148d9ee637f39dbd1cb8 /src/sparky-chrooter_$base.debian.tar.xz | sha256sum -c
cp /src/sparky-chrooter_$base.dsc /src/sparky-chrooter_0.1.20.orig.tar.xz /src/sparky-chrooter_$base.debian.tar.xz .
dpkg-source -x sparky-chrooter_$base.dsc t >/dev/null
cd t
# the script is the one of github.com/sparkylinux/sparky-chrooter master at 0.1.20 (a8334cc3...)
echo 'a8334cc374a250e01e35fa5b5b31bd32be4be257c643c225434ab9470752c52c  bin/sparky-chrooter' | sha256sum -c
mkdir -p debian/patches
cp /patches/efi-system-partition-and-variables.patch debian/patches/
echo efi-system-partition-and-variables.patch >> debian/patches/series
python3 - <<'CHANGELOG'
from pathlib import Path
import os
p = Path('debian/changelog')
entry = Path('/tools/changelog-stereo3d1.txt').read_text()
assert entry.startswith('sparky-chrooter (0.1.20-1+stereo3d1) unstable;'), entry[:60]
assert p.read_text().startswith('sparky-chrooter (0.1.20-1) ')
p.write_text(entry.rstrip('\n') + '\n\n -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  ' + os.environ['SOURCE_DATE_RFC2822'] + '\n\n' + p.read_text())
CHANGELOG
head -16 debian/changelog
cd ..
python3 /run/reproducible.py normalize-tree "$SOURCE_DATE_EPOCH" t
dpkg-source -b t >/dev/null
rm -rf t
ls
mkdir -p /work/lc && cd /work/lc
cp ../s1/sparky-chrooter_$base+stereo3d1.dsc ../s1/sparky-chrooter_0.1.20.orig.tar.xz ../s1/sparky-chrooter_$base+stereo3d1.debian.tar.xz .
dpkg-source -x sparky-chrooter_$base+stereo3d1.dsc /work/lc/source >/dev/null
cd /work/lc/source
PYTHONPATH=/toolkit python3 -m lean.debian_prepare /work/lc/source $base+stereo3d1+lc1 --toolkit /toolkit
apt-get -y update >/dev/null 2>&1
apt-get -y --no-install-recommends build-dep /work/lc/source >/work/build-dep.log 2>&1
apt-get -y --no-install-recommends install bubblewrap >>/work/build-dep.log 2>&1
dpkg-query -W -f '${Package} ${Version}\n' debhelper dpkg-dev >/work/build-toolchain.txt
mkdir -p "$SPARKY_LC_SCRATCH"
python3 /run/reproducible.py normalize-tree "$SOURCE_DATE_EPOCH" /work/lc/source
useradd --create-home --uid 1000 builder
chown -R builder:builder /work
cd /work/lc/source
runuser -u builder -- env SPARKY_LC_ARCHIVE_CONFIG="$SPARKY_LC_ARCHIVE_CONFIG" SPARKY_LC_SCRATCH="$SPARKY_LC_SCRATCH" dpkg-buildpackage -us -uc -b -j4
cd /work/lc
PYTHONPATH=/toolkit python3 -m lean.release check-debs /work/lc/*+lc1_*.deb
