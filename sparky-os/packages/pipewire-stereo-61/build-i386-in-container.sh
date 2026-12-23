#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright 2026 Daniel Campos Ramos
# The steps of PipeWire's i386 build (build-i386.sh runs them in an i386 container). The i386 packages are built from
# the amd64 build's own +lc1 source package with dpkg-buildpackage -B, so the changelog and every /usr/share file are
# the same bytes; the build's options are the amd64 build's (its buildinfo: DEB_BUILD_OPTIONS "parallel=4", no profile,
# so upstream's tests run here too) and its dependencies come from Debian testing, as the amd64 build's did.
# Paths: /src the +lc1 .dsc and its files (read only), /prev Debian's i386 and all build for the link gate,
# /toolkit the build tree's sparky-os, /archive the link gate's archives, /work the job folder.
# Environment: DSC (the +lc1 .dsc's file name), DEBIAN_VERSION, SPARKY_LC_ARCHIVE_CONFIG, SPARKY_LC_SCRATCH, provenance.
set -euo pipefail
exec </dev/null
: "${DSC:?the +lc1 .dsc file name in /src}" "${DEBIAN_VERSION:?Debian version this build replaces}"
export DEBIAN_FRONTEND=noninteractive LC_ALL=C.UTF-8
export DEB_BUILD_OPTIONS='parallel=4'
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
arch=$(dpkg --print-architecture)
[ "$arch" = i386 ] || { echo "this is the i386 build, and this system is $arch" >&2; exit 1; }
version=$(sed -n 's/^Version: //p' "/src/$DSC")
dpkg --compare-versions "$version" gt "$DEBIAN_VERSION" || { echo "$version does not sort above Debian's $DEBIAN_VERSION" >&2; exit 1; }
echo "$arch: $version > $DEBIAN_VERSION"
APT="-o Acquire::ForceIPv4=true -o Acquire::http::Timeout=60 -o Acquire::https::Timeout=60 -o Acquire::Retries=3"
cd /work
dpkg-source -x "/src/$DSC" source >/work/source-extract.log
# shellcheck disable=SC2086
timeout 1200 apt-get $APT -y update --error-on=any >/work/build-dep.log 2>&1 || { tail -20 /work/build-dep.log; exit 1; }
# shellcheck disable=SC2086
timeout 3600 apt-get $APT -y --no-install-recommends build-dep /work/source >>/work/build-dep.log 2>&1 || { tail -40 /work/build-dep.log; exit 1; }
# shellcheck disable=SC2086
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
rm -rf /work/source "$SPARKY_LC_SCRATCH"
