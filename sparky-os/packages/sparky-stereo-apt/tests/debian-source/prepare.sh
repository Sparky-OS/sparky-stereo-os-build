#!/bin/bash
# Queue row 705: the installed machine in the old state, made once and committed by run.sh as the rows' image. Inside a
# Debian testing container (amd64), with the published tree at /repo (read-only) and the https-only helper.
# What an edition installed from an image built before 2026-11-17 has (sparky-os/iso-build at that time):
#   /etc/apt/sources.list     mmdebstrap's line, byte for byte (rootfs.sh: mmdebstrap ... testing $R https://deb.debian.org/debian),
#                             no debian.sources (rootfs.sh removed apt-setup.sh's)
#   deb-multimedia            apt-setup.sh's own copy at sparky-stereo-apt's conffile path, naming the build's key copy in
#                             /etc/apt/keyrings; installing the package with --force-confold then parks the package's file as
#                             .dpkg-dist (the cause of the leftover, reproduced here as the image build did it)
#   SparkyLinux               sparky-apt's own source (its key checked against SparkyLinux's fingerprint first)
#   the edition               the published tree as a file: source at the package's own path, signed by the edition's key;
#                             dpkg never writes that one path (path-exclude), so the package's conffile cannot point apt at
#                             the live repository
#   sparky-stereo-apt         the published version (OLD_VERSION), installed by apt with its dependencies
set -euo pipefail
: "${OLD_VERSION:?the published sparky-stereo-apt version}"
sh /run/https-only-apt.sh >/dev/null
export DEBIAN_FRONTEND=noninteractive
echo 'Acquire::ForceIPv4 "true";' >/etc/apt/apt.conf.d/00ipv4
apt_get() { apt-get -q -o Dpkg::Use-Pty=0 -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold "$@"; }
apt_get update >/dev/null
apt_get install -y --no-install-recommends ca-certificates bsdutils gnupg >/dev/null
# the bootstrap's file, as mmdebstrap 1.7.0 writes it for rootfs.sh's arguments (measured: 82 bytes, no signed-by)
rm -f /etc/apt/sources.list.d/debian.sources
printf 'deb https://deb.debian.org/debian testing main contrib non-free non-free-firmware\n' >/etc/apt/sources.list
# SparkyLinux: the key the image build checks (apt-setup.sh), then sparky-apt brings its own source
cp /keys/sparky-repo.asc /etc/apt/trusted.gpg.d/sparky-repo.asc
[ "$(gpg --show-keys --with-colons /etc/apt/trusted.gpg.d/sparky-repo.asc | awk -F: '$1=="fpr"{print $10; exit}')" = 2517567C137975AC92300A385CA76B26C40956B8 ]
printf 'Types: deb\nURIs: https://repo.sparkylinux.org/\nSuites: core tiamat\nComponents: main\nSigned-By: /etc/apt/trusted.gpg.d/sparky-repo.asc\n' \
	>/etc/apt/sources.list.d/sparky.sources
# the edition: the published tree, its key where sparky-stereo-keyring puts it
cp /repo/sparky-stereo-repo.asc /etc/apt/trusted.gpg.d/sparky-stereo-repo.asc
printf 'Types: deb\nURIs: file:/repo\nSuites: mashtabba\nComponents: main\nSigned-By: /etc/apt/trusted.gpg.d/sparky-stereo-repo.asc\n' \
	>/etc/apt/sources.list.d/sparky-stereo.sources
cp /etc/apt/sources.list.d/sparky-stereo.sources /root/edition.sources
printf 'path-exclude=/etc/apt/sources.list.d/sparky-stereo.sources\n' >/etc/dpkg/dpkg.cfg.d/as705-edition-source
# the edition's pins, as apt-setup.sh puts them before any package (the package's own files, byte for byte)
old=$(ls /repo/pool/main/s/sparky-stereo-apt/sparky-stereo-apt_"${OLD_VERSION}"_all.deb)
mkdir -p /tmp/old && dpkg-deb -x "$old" /tmp/old
cp /tmp/old/etc/apt/preferences.d/sparky-stereo /tmp/old/etc/apt/preferences.d/sparky-stereo-only-ours /etc/apt/preferences.d/
# deb-multimedia as apt-setup.sh wrote it before row 705
mkdir -p /etc/apt/keyrings
dpkg-deb --fsys-tarfile /repo/pool/main/d/deb-multimedia-keyring/deb-multimedia-keyring_*_all.deb |
	tar -xO ./usr/share/keyrings/deb-multimedia-keyring.pgp >/etc/apt/keyrings/deb-multimedia-keyring.pgp
printf 'Types: deb\nURIs: https://www.deb-multimedia.org\nSuites: forky\nComponents: main non-free\nSigned-By: /etc/apt/keyrings/deb-multimedia-keyring.pgp\n' \
	>/etc/apt/sources.list.d/sparky-stereo-deb-multimedia.sources
apt_get update >/dev/null
apt_get install -y --no-install-recommends "sparky-stereo-apt=$OLD_VERSION" >/tmp/install.log 2>&1 || { tail -40 /tmp/install.log; exit 1; }
grep -E 'dpkg-dist|Configuration file' /tmp/install.log || true
dpkg-query -W sparky-stereo-apt sparky-apt sparky-stereo-problems base-files
rm -f /etc/apt/apt.conf.d/00sparky-block-plain-http
apt-get clean
