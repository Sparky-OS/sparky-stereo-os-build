#!/bin/bash
# Row 681: build the mountfolder targets of a kio-extras work tree and run their unit test, for the guest rows.
# The build image mf681-build:forky (Debian testing, the edition's published tree pinned first, kio-extras' build
# dependencies from the published .dsc) is made when missing. The tree is copied without .git: ECM's commit hook writes
# into .git, and the source stays the person's.
# usage: dev-build.sh KIO_EXTRAS_TREE OUT_DIR   (OUT_DIR gets build/ with bin/ and the installable files)
set -euo pipefail
: "${DOCKER_HOST:?the lane socket}" "${LANE:?the lane folder}"
src=$(readlink -f "${1:?kio-extras tree}"); out=$(readlink -f "${2:?out dir}")
tree=${EDITION_TREE:-/var/lib/sparky-lanes/sparky-repo-r1208a}
dsc=$(ls "$tree"/pool/main/k/kio-extras/kio-extras_*.dsc | sort -V | tail -n1)
note_id() { docker inspect -f '{{.Id}}' "$1" >>"$LANE/.container-ids"; }
if ! docker image inspect mf681-build:forky >/dev/null 2>&1; then
	docker run --name mf681-mkbuild --pull=never --ulimit core=1 --cpus 4 --add-host repo.sparkyos.org:127.0.0.1 \
		-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v /K3D/partners/https-only-apt.sh:/run/https-only-apt.sh:ro \
		-v "$tree":/repo:ro mf681-base:testing-20261123 bash -c '
set -euo pipefail
sh /run/https-only-apt.sh >/dev/null
printf "Types: deb deb-src\nURIs: file:/repo\nSuites: mashtabba\nComponents: main\nSigned-By: /repo/sparky-stereo-repo.asc\n" >/etc/apt/sources.list.d/edition.sources
printf "Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n" >/etc/apt/preferences.d/edition
apt-get update -q >/dev/null
DEBIAN_FRONTEND=noninteractive apt-get -y -q install --no-install-recommends deb-multimedia-keyring >/dev/null
k=$(ls /usr/share/keyrings/deb-multimedia-keyring.* | head -n1)
printf "Types: deb\nURIs: https://www.deb-multimedia.org\nSuites: forky\nComponents: main non-free\nSigned-By: %s\n" "$k" >/etc/apt/sources.list.d/multimedia.sources
apt-get update -q >/dev/null
DEBIAN_FRONTEND=noninteractive apt-get -y -q install --no-install-recommends build-essential dpkg-dev devscripts equivs cmake ninja-build git gettext >/var/tmp/a.log 2>&1 || { tail -20 /var/tmp/a.log; exit 1; }
DEBIAN_FRONTEND=noninteractive apt-get -y -q build-dep "/repo/'"${dsc#$tree/}"'" >/var/tmp/b.log 2>&1 || { tail -30 /var/tmp/b.log; exit 1; }
rm -f /etc/apt/sources.list.d/edition.sources /etc/apt/sources.list.d/multimedia.sources; apt-get clean; rm -rf /var/lib/apt/lists/*
echo MF681-BUILD-OK' | tail -3
	docker logs mf681-mkbuild 2>&1 | grep -q MF681-BUILD-OK || { echo "build image failed"; note_id mf681-mkbuild; docker rm mf681-mkbuild >/dev/null; exit 1; }
	docker commit mf681-mkbuild mf681-build:forky >/dev/null
	note_id mf681-mkbuild; docker rm mf681-mkbuild >/dev/null
	grep -qx 'mf681-build:forky' "$LANE/.artifacts" || echo 'mf681-build:forky' >>"$LANE/.artifacts"
fi
mkdir -p "$out/src"
tar -C "$src" --exclude=.git -cf - . | tar -C "$out/src" -xf -
docker rm -f mf681-devbuild >/dev/null 2>&1 || true
rc=0
docker run --name mf681-devbuild --pull=never --ulimit core=1 --cpus 4 --network none --user "$(id -u):$(id -g)" -e HOME=/tmp \
	-v "$out":/w mf681-build:forky bash -c '
set -euo pipefail
cmake -S /w/src -B /w/build -G Ninja -DBUILD_TESTING=ON -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=RelWithDebInfo >/w/cmake.log 2>&1 || { tail -30 /w/cmake.log; exit 1; }
ninja -C /w/build -j4 mountfolderplugin kio-mount-folder kio-mount-folder-admin mountfoldertest adminhelpertest >/w/ninja.log 2>&1 || { grep -B2 -A12 "error" /w/ninja.log | head -60; exit 1; }
cd /w/build && ./bin/mountfoldertest 2>&1 | tail -2 && ./bin/adminhelpertest 2>&1 | tail -2' || rc=$?
note_id mf681-devbuild; docker rm mf681-devbuild >/dev/null
exit $rc
