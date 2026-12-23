#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# Inside build.sh's container: build $SOURCE $VERSION through Lean Code (KWin build-in-container-71.sh's steps).
set -euo pipefail
cp /run/host-ca.crt /etc/ssl/certs/ca-certificates.crt
unset DISPLAY WAYLAND_DISPLAY DBUS_SESSION_BUS_ADDRESS XAUTHORITY
# the packages' own tests run apart from the package build (KRdp's 14 with the joined tree; see README.md)
export DEBIAN_FRONTEND=noninteractive DEB_BUILD_OPTIONS='parallel=4 nocheck'
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
job=/work
trap 'chown -R 1000:1000 "$job"' EXIT
: "${SOURCE:?}" "${VERSION:?}" "${SPARKY_LC_ARCHIVE_CONFIG:?the signed archive configuration}" "${SPARKY_LC_SCRATCH:?the archive gate scratch directory}"
printf 'deb [signed-by=/etc/apt/trusted.gpg.d/sparky-stereo-repo.asc] file:/repo mashtabba main\n' > /etc/apt/sources.list.d/edition.list
printf 'deb [signed-by=/usr/share/keyrings/deb-multimedia-keyring.pgp] https://www.deb-multimedia.org forky main non-free\n' > /etc/apt/sources.list.d/multimedia.list
printf 'deb https://deb.debian.org/debian testing contrib non-free non-free-firmware\n' > /etc/apt/sources.list.d/debian-extra-components.list
printf 'Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n' > /etc/apt/preferences.d/edition
cp /repo/sparky-stereo-repo.asc /etc/apt/trusted.gpg.d/sparky-stereo-repo.asc
mkdir -p "$job/lc" && cd "$job/lc"
closure=("${SOURCE}_${VERSION}.dsc" "${SOURCE}_${VERSION}.debian.tar.xz" "${SOURCE}_6.7.4.orig.tar.xz")
cp "${closure[@]/#//src/}" .
[ ! -f "/src/${SOURCE}_6.7.4.orig.tar.xz.asc" ] || cp "/src/${SOURCE}_6.7.4.orig.tar.xz.asc" .
sha256sum "${closure[@]}" > source-closure.sha256
dpkg-source -x "${SOURCE}_${VERSION}.dsc" source > /dev/null
apt-get -y update -o APT::Update::Error-Mode=any > "$job/apt-update.log" 2>&1
apt-get -y --no-install-recommends install devscripts quilt bubblewrap > "$job/setup.log" 2>&1
if compgen -G '/extra/*.deb' > /dev/null; then
    apt-get -y --no-install-recommends install /extra/*.deb > "$job/extra-install.log" 2>&1
fi
apt-get -y --no-install-recommends build-dep "$job/lc/source" > "$job/build-dep.log" 2>&1
dpkg-query -W 'libkpipewire*' 'libfreerdp*' qt6-base-dev libavcodec-dev 2>/dev/null > "$job/build-versions.txt" || true
mkdir -p "$SPARKY_LC_SCRATCH"
build_user=$(getent passwd 1000 | cut -d: -f1 || true)
if [ -z "$build_user" ]; then
    useradd --create-home --uid 1000 builder
    build_user=builder
fi
chown -R 1000:1000 "$job" "$SPARKY_LC_SCRATCH"
gate=()
[ ! -s /siblings.txt ] || gate+=(SPARKY_LC_SIBLINGS_FILE=/siblings.txt)
[ ! -s /previous-siblings.txt ] || gate+=(SPARKY_LC_PREVIOUS_SIBLINGS_FILE=/previous-siblings.txt)
cd "$job/lc/source"
bash /run/as-build-user.sh "$build_user" env HOME="$job/lc" SPARKY_LC_PREVIOUS_DIR=/prev "${gate[@]}" SPARKY_LC_ARCHIVE_CONFIG="$SPARKY_LC_ARCHIVE_CONFIG" \
    SPARKY_LC_SCRATCH="$SPARKY_LC_SCRATCH" DEB_BUILD_OPTIONS="$DEB_BUILD_OPTIONS" dpkg-buildpackage -b -us -uc -j4
cd "$job/lc"
rm -rf "$job/lc/source" "$SPARKY_LC_SCRATCH"
PYTHONPATH=/toolkit python3 -m lean.release check-debs "$job/lc/"*.deb
