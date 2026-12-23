#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/10/25 (moved out of build-dh-lean.sh on 2026/12/01, row 1012)
# Copyright 2026 under the GNU GPL3 License
# The build build-dh-lean.sh runs, in its container or in a build guest (tools/recipe-in-guest/dh-lean-in-guest.sh):
# the authored source package first, then lean.debian_prepare to VERSION, the build dependencies from Debian testing
# with the edition's repository pinned at 1001, dpkg-buildpackage and lean.release check-debs.
# Reads: /work (SRC, its upstream tarballs; results in /work/out), /toolkit (sparky-os), /repo, /archive, /run's
# https-only-apt.sh, host-ca.crt and reproducible.py, optional /extra-debs and /prev; the environment SRC, VERSION,
# REAL_DIR, OWNER, SOURCE_DATE_EPOCH, the link gate's SPARKY_LC_* and, optionally, PRESERVE_PLAN: a file under /work
# with the source's Lean Code preserve plan (debian/sparky-lean-preserve.json's form), given to lean.debian_prepare.
# Last update 2026/12/01
set -euo pipefail
sh /run/https-only-apt.sh
export DEBIAN_FRONTEND=noninteractive
export DEBFULLNAME="Daniel Ramos (Capitain Jack)" DEBEMAIL=Capitain_Jack@yahoo.com DEB_BUILD_OPTIONS=parallel=4
cp /repo/sparky-stereo-repo.asc /usr/share/keyrings/
printf "Types: deb\nURIs: file:/repo\nSuites: mashtabba\nComponents: main\nSigned-By: /usr/share/keyrings/sparky-stereo-repo.asc\n" > /etc/apt/sources.list.d/sparky.sources
printf "Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n" > /etc/apt/preferences.d/sparky
apt-get -y update >/dev/null
apt-get -y --no-install-recommends install build-essential debhelper devscripts dpkg-dev python3 deb-multimedia-keyring bubblewrap >/dev/null
# the media stack of the edition sits on deb-multimedia (the packaging skill): its build dependencies resolve only with it
printf "deb [signed-by=/usr/share/keyrings/deb-multimedia-keyring.pgp] https://www.deb-multimedia.org forky main non-free\n" > /etc/apt/sources.list.d/multimedia.list
apt-get -y update >/dev/null
if [ -d /extra-debs ]; then
	mkdir -p /extra && cp /extra-debs/*.deb /extra/ && (cd /extra && dpkg-scanpackages . > Packages 2>/dev/null)
	echo "deb [trusted=yes] file:/extra ./" > /etc/apt/sources.list.d/extra.list
	printf "Package: *\nPin: origin \"\"\nPin-Priority: 1002\n" > /etc/apt/preferences.d/extra
	apt-get -y update >/dev/null
fi
useradd --create-home --uid 1000 builder
chown -R builder:builder /work
cd /work
python3 /run/reproducible.py normalize-tree "$SOURCE_DATE_EPOCH" "/work/$SRC"
runuser -u builder -- dpkg-source -b "$SRC"
dsc=$(ls /work/*.dsc | grep -v "+lc1" | head -1)
runuser -u builder -- mkdir -p /work/out/authored
cp "$dsc" /work/*.debian.tar.xz /work/*.orig.tar.xz /work/out/authored/
# the additional upstream tarballs of a source with components, which its .dsc lists too
find /work -maxdepth 1 -name "*.orig-*.tar.*" -exec cp {} /work/out/authored/ \;
runuser -u builder -- dpkg-source -x "$dsc" /work/lean-source
if [ -n "$REAL_DIR" ]; then
	# a source whose build reads its version from its own directory name (plymouth: generate-version.sh) keeps that
	# name and the build path stays /work/lean-source, a link to it (run-native-batch.py does the same)
	runuser -u builder -- sh -c "mv /work/lean-source /work/$REAL_DIR && ln -s $REAL_DIR /work/lean-source"
fi
runuser -u builder -- env PYTHONPATH=/toolkit python3 -m lean.debian_prepare /work/lean-source "$VERSION" --toolkit /toolkit ${PRESERVE_PLAN:+--preserve-plan "$PRESERVE_PLAN"}
apt-get -y --no-install-recommends build-dep /work/lean-source
python3 /run/reproducible.py normalize-tree "$SOURCE_DATE_EPOCH" /work/lean-source
cd /work/lean-source
bash /run/as-build-user.sh builder dpkg-buildpackage -us -uc -j4
cp .sparky-lc/source.json /work/out/native-source.json
cd /work
PYTHONPATH=/toolkit python3 -m lean.release check-debs /work/*+lc1_*.deb
mv /work/*+lc1* /work/out/
cp /work/*.orig.tar.xz /work/out/
find /work -maxdepth 1 -name "*.orig-*.tar.*" -exec cp {} /work/out/ \;
chown -R "$OWNER" /work
