#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# The container's side of build-stereo3d19.sh: the edition's archives and pin, the build dependencies, the build.
[ -f /.dockerenv ] || { echo "runs only inside its container" >&2; exit 2; }
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive DEB_BUILD_OPTIONS=parallel=4
[ "$(dpkg --print-architecture)" = "$ARCH" ] || { echo "not an $ARCH image" >&2; exit 2; }
sh /run/https-only-apt.sh
cp /repo/sparky-stereo-repo.asc /usr/share/keyrings/
printf 'Types: deb\nURIs: file:/repo\nSuites: mashtabba\nComponents: main\nSigned-By: /usr/share/keyrings/sparky-stereo-repo.asc\n' > /etc/apt/sources.list.d/sparky.sources
printf 'Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n' > /etc/apt/preferences.d/sparky
# the edition's own build of a package wins over a newer one the image already holds
printf 'APT::Get::allow-downgrades "true";\nAcquire::Retries "8";\n' > /etc/apt/apt.conf.d/99edition-pin
apt-get -y --error-on=any update
apt-get -y --no-install-recommends install build-essential debhelper devscripts dpkg-dev python3 deb-multimedia-keyring bubblewrap frei0r-plugins
printf 'deb [signed-by=/usr/share/keyrings/deb-multimedia-keyring.pgp] https://www.deb-multimedia.org forky main non-free\n' > /etc/apt/sources.list.d/multimedia.list
apt-get -y --error-on=any update
id builder >/dev/null 2>&1 || useradd --create-home --uid 1000 builder
chown builder:builder /work
runuser -u builder -- dpkg-source -x "/inputs/source/$DSC" /work/tree
apt-get -y --no-install-recommends build-dep /work/tree
apt-get clean
dpkg-query -W 'libshine*' 'libfdk*' 'libx26*' > /work/build-root-codecs.txt
runuser -u builder -- mkdir -p /work/link-scratch
find "/inputs/previous-siblings-$ARCH" -name '*.deb' | sort > /work/previous-siblings.txt
cd /work/tree
bash /run/as-build-user.sh builder env SPARKY_LC_ARCHIVE_CONFIG=/recipe/archive-sources.json SPARKY_LC_SCRATCH=/work/link-scratch \
	SPARKY_LC_PREVIOUS_DIR="/inputs/previous-$ARCH" SPARKY_LC_PREVIOUS_SIBLINGS_FILE=/work/previous-siblings.txt \
	dpkg-buildpackage "$FLAGS" -us -uc -j4
runuser -u builder -- python3 /recipe/check-built.py /work/tree
cd /work
sha256sum ./*.deb ./*.changes ./*.buildinfo > SHA256SUMS
