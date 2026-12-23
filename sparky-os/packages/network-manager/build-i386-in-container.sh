#!/bin/bash
# Sparky Stereo OS: the steps of network-manager's i386 build (build-i386.sh runs them in an i386 container; the build
# tree's tools/recipe-in-guest/twin-in-guest.sh runs them in an i386 QEMU guest where a container may not be unconfined).
# Created by Daniel Ramos (Capitain Jack) 2026/12/01
# Copyright 2026 under the GNU GPL3 License
# libnm0 is Multi-Arch: same and Steam's 32-bit set (steam-libs:i386) depends on libnm0:i386, so an amd64 build alone
# would take libnm0:i386 out of a machine with Steam, or be kept back there (row 1016). The i386 packages are built from
# the amd64 build's own +lc1 source package with dpkg-buildpackage -B, so the changelog and every /usr/share file are the
# same bytes; the build's options and profiles are the amd64 build's (its buildinfo: DEB_BUILD_OPTIONS "nocheck
# parallel=4", DEB_BUILD_PROFILES nocheck) and its dependencies come from Debian testing, as the amd64 build's did.
# Paths: /src the +lc1 .dsc and its files (read only), /prev Debian's i386 network-manager build for the link gate,
# /toolkit the build tree's sparky-os, /archive the link gate's archives, /repo the published tree, /work the job folder.
# Environment: DSC (the +lc1 .dsc's file name), SPARKY_LC_ARCHIVE_CONFIG, SPARKY_LC_SCRATCH and the build provenance.
set -euo pipefail
exec </dev/null
: "${DSC:?the +lc1 .dsc file name in /src}"
export DEBIAN_FRONTEND=noninteractive LC_ALL=C.UTF-8
export DEB_BUILD_OPTIONS='nocheck parallel=4' DEB_BUILD_PROFILES=nocheck
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
arch=$(dpkg --print-architecture)
[ "$arch" = i386 ] || { echo "this is the i386 build, and this system is $arch" >&2; exit 1; }
version=$(sed -n 's/^Version: //p' "/src/$DSC")
for debian in 1.58.1-1+b1 1.58.1-1; do
	dpkg --compare-versions "$version" gt "$debian" || { echo "$version does not sort above Debian's $debian" >&2; exit 1; }
	echo "$arch: $version > $debian"
done
# IPv4 only and bounded waits: a guest behind a container's bridge has no IPv6 route, and a stalled fetch ends with its log
APT="-o Acquire::ForceIPv4=true -o Acquire::http::Timeout=60 -o Acquire::https::Timeout=60 -o Acquire::Retries=3"
cd /work
dpkg-source -x "/src/$DSC" source >/work/source-extract.log
timeout 1200 apt-get $APT -y update >/work/build-dep.log 2>&1 || { tail -20 /work/build-dep.log; exit 1; }
timeout 3600 apt-get $APT -y --no-install-recommends build-dep /work/source >>/work/build-dep.log 2>&1 || { tail -40 /work/build-dep.log; exit 1; }
timeout 1200 apt-get $APT -y --no-install-recommends install bubblewrap >>/work/build-dep.log 2>&1 || { tail -20 /work/build-dep.log; exit 1; }
dpkg-query -W -f='${Package}\t${Version}\t${Architecture}\n' >/work/build-environment.tsv
mkdir -p "$SPARKY_LC_SCRATCH"
id -u builder >/dev/null 2>&1 || useradd --create-home --uid 1000 builder
chown -R builder:builder /work
cd /work/source
bash /run/as-build-user.sh builder env SPARKY_LC_PREVIOUS_DIR=/prev SPARKY_LC_ARCHIVE_CONFIG="$SPARKY_LC_ARCHIVE_CONFIG" \
	SPARKY_LC_SCRATCH="$SPARKY_LC_SCRATCH" dpkg-buildpackage -us -uc -B -j4 >/work/build.log 2>&1 || { tail -60 /work/build.log; exit 1; }
cd /work
PYTHONPATH=/toolkit python3 -m lean.release check-debs /work/*+lc1_i386.deb
rm -rf /work/source
