#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/11
# Copyright 2026 under the GNU GPL3 License
# Sparky Stereo OS, queue row 706: speed-dreams 2.4.2+git20261122.15454c9-0+stereo3d1+lc1, upstream's main at 15454c90c
# with its data and FreeSOLID (orig tarball from prepare-source.sh), the packaging of debian/ and the patches of
# patches/ (the race in two eyes fitted to the person's depth limits, Enable 3D and 3D display settings, the first
# start at the screen's mode, the saved display choices kept), through Lean Code, in a disposable container.
#   build.sh ORIG_DIR WORK POOL IMAGE ARCHIVE
#   ORIG_DIR: holds the orig tarball; WORK: an empty folder; POOL: the published edition tree (signed, with
#   sparky-stereo-repo.asc); IMAGE: Debian testing with the Build-Depends of debian/control (the edition's from POOL),
#   devscripts, bubblewrap, clang, nodejs, node-acorn and python3-yaml; ARCHIVE: the link gate's sources.json and the
#   public keyrings it names (mounted at /archive).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
OS=$(cd "$HERE/../.." && pwd)
. "$OS/repo/build-provenance.sh"
ORIG=$(realpath "${1:?orig dir}") WORK=$(realpath -m "${2:?work}")
POOL=$(realpath "${3:?pool}") IMAGE=${4:?image} ARCHIVE=$(realpath "${5:?archive}")
UPSTREAM=2.4.2+git20261122.15454c9
echo "491b0ceeb009e979f8c09517cc264185be53fef39e1c8f7095d9c67d16a4bf72  $ORIG/speed-dreams_$UPSTREAM.orig.tar.xz" | sha256sum -c --quiet
mkdir -p "$WORK"; [ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 1; }
export SPARKY_SOURCE_DATE_BASIS="the newest recipe commit for speed-dreams"
sparky_provenance_init "$IMAGE" "$HERE"
docker run --rm --name "${SPARKY_CONTAINER_PREFIX:-sd706}-speed-dreams-build" --platform linux/amd64 --cpus 4 --ulimit core=1 \
 --security-opt seccomp=unconfined --security-opt apparmor=unconfined --security-opt systempaths=unconfined \
 "${SPARKY_PROV_ARGS[@]}" -e UPSTREAM="$UPSTREAM" -e OWNER="$(id -u):$(id -g)" \
 --mount "type=bind,src=$OS/..,dst=/recipe,readonly" --mount "type=bind,src=$WORK,dst=/work" \
 --mount "type=bind,src=$ORIG,dst=/orig,readonly" --mount "type=bind,src=$POOL,dst=/repo,readonly" \
 --mount "type=bind,src=$ARCHIVE,dst=/archive,readonly" \
 --mount "type=bind,src=/etc/ssl/certs/ca-certificates.crt,dst=/run/host-ca.crt,readonly" \
 --mount "type=bind,src=$OS/../tools/https-only-apt.sh,dst=/run/https-only-apt.sh,readonly" "$IMAGE" bash -c '
set -euo pipefail
trap '\''chown -R "$OWNER" /work'\'' EXIT
sh /run/https-only-apt.sh
export DEBIAN_FRONTEND=noninteractive DEBFULLNAME="Daniel Ramos (Capitain Jack)" DEBEMAIL=Capitain_Jack@yahoo.com
cp /repo/sparky-stereo-repo.asc /usr/share/keyrings/
printf "deb [signed-by=/usr/share/keyrings/sparky-stereo-repo.asc] file:/repo mashtabba main\n" > /etc/apt/sources.list.d/stereo.list
printf "Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n" > /etc/apt/preferences.d/stereo
cp /archive/deb-multimedia-keyring.pgp /usr/share/keyrings/deb-multimedia-keyring.pgp
printf "deb [signed-by=/usr/share/keyrings/deb-multimedia-keyring.pgp] https://www.deb-multimedia.org forky main non-free\n" > /etc/apt/sources.list.d/multimedia.list
apt-get -y update
apt-get -y --no-install-recommends install build-essential debhelper devscripts dpkg-dev python3 python3-yaml bubblewrap \
  clang nodejs node-acorn bc perl quilt
id builder >/dev/null 2>&1 || useradd -u 1000 -m builder
cd /work
cp /orig/speed-dreams_$UPSTREAM.orig.tar.xz .
tar -xJf speed-dreams_$UPSTREAM.orig.tar.xz
cd speed-dreams-$UPSTREAM
cp -a /recipe/sparky-os/packages/speed-dreams/debian debian
mkdir -p debian/patches
for p in /recipe/sparky-os/packages/speed-dreams/patches/*.patch; do cp "$p" debian/patches/; basename "$p" >> debian/patches/series; done
DATE=$(date -u -d "@$SOURCE_DATE_EPOCH" -R)
n=0
while IFS= read -r item; do
	[ -n "$item" ] || continue
	if [ $n = 0 ]; then
		dch --create --package speed-dreams --date "$DATE" -v "$UPSTREAM-0+stereo3d1" -D unstable --force-distribution "$item"
	else
		dch --date "$DATE" -a "$item"
	fi
	n=$((n + 1))
done < /recipe/sparky-os/packages/speed-dreams/changelog/speed-dreams.items
export PYTHONPATH=/recipe/sparky-os
python3 -m lean.debian_prepare "$PWD" "$UPSTREAM-0+stereo3d1+lc1" --toolkit /recipe/sparky-os
python3 /recipe/sparky-os/repo/reproducible.py normalize-tree "$SOURCE_DATE_EPOCH" "$PWD"
apt-get -y --no-install-recommends build-dep "$PWD"
chown -R builder:builder /work
mkdir -p /work/link-scratch
: > /work/siblings.list
runuser -u builder -- env PYTHONPATH=/recipe/sparky-os DEB_BUILD_OPTIONS="parallel=4 nocheck" \
  SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json SPARKY_LC_SCRATCH=/work/link-scratch SPARKY_LC_SIBLINGS_FILE=/work/siblings.list \
  dpkg-buildpackage -us -uc -sa -j4
cd /work
PYTHONPATH=/recipe/sparky-os python3 -m lean.release check-debs ./*.deb
'
