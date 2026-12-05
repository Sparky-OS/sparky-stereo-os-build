#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/04
# Copyright 2026 under the GNU GPL3 License
# wine 11.0~repack-1+stereo3d1+lc1 (row 609): Debian's signed wine 11.0~repack-1 plus patches/wine-11.0 and the
# libstereo-declare dependencies (prepare-11.0.py), one source package, then amd64 and i386 built from that one source
# in throwaway containers with the link and start gate of Lean Code.
#   build-11.0.sh source WORK DEBIAN_DSC        makes WORK/source/wine_*.dsc and the files it names
#   build-11.0.sh build WORK ARCH IMAGE REPO     builds ARCH (amd64 or i386) from WORK/source into WORK/out-ARCH; amd64
#                                                first: the i386 gate takes WORK/out-amd64's Architecture: all packages
#     DEBIAN_DSC: Debian's wine_11.0~repack-1.dsc beside its two tarballs, signature checked by the caller (gpgv)
#     REPO: the edition's published repository (flat tree with dists/mashtabba), read only
#     IMAGE: the recipe's build image (sparky-lc-migration:20261020 for amd64, its -i386 twin for i386)
# SPARKY_LC_ARCHIVE_DIR (sources.json and its keyrings, mounted at /archive) is required by the build: gate-sources.json
# of this folder with the four public keyrings it names. CONTAINER_PREFIX names the containers (default wine-11.0).
# The build needs no input from outside Debian testing, deb-multimedia and the edition's repository.
# Nothing is installed on the host.
# Last update 2026/12/05
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
TOP=$(cd "$HERE/../.." && pwd)
. "$TOP/repo/build-provenance.sh"
NEXT=11.0~repack-1+stereo3d1+lc1
ORIG=wine_11.0~repack.orig.tar.xz
IMAGE=${IMAGE:-sparky-lc-migration:20261020}
PREFIX=${CONTAINER_PREFIX:-wine-11.0}
case ${1:-} in
source)
	WORK=$(realpath -m "${2:?work folder}") DSC=$(realpath "${3:?Debian .dsc}")
	[ ! -e "$WORK" ] || [ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 2; }
	mkdir -p "$WORK/source"
	sparky_provenance_init "$IMAGE" "$HERE"
	docker run --pull=never --ulimit core=1 --rm --name "$PREFIX-source" --platform linux/amd64 --cpus "${CPUS:-4}" -e TZ=UTC \
		"${SPARKY_PROV_ARGS[@]}" -e OWNER="$(id -u):$(id -g)" \
		-v "$(dirname "$DSC")":/src:ro -v "$WORK":/work -v "$TOP":/toolkit:ro \
		-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$TOP/../tools/https-only-apt.sh":/run/https-only-apt.sh:ro \
		"$IMAGE" bash -c '
		set -euo pipefail
		trap "chown -R $OWNER /work" EXIT
		sh /run/https-only-apt.sh >/dev/null
		export DEBIAN_FRONTEND=noninteractive DEBFULLNAME="Daniel Ramos (Capitain Jack)" DEBEMAIL=Capitain_Jack@yahoo.com
		apt-get -qq update >/dev/null 2>&1
		apt-get -y -qq --no-install-recommends install quilt devscripts python3 >/dev/null 2>&1
		cd /work
		dpkg-source -x /src/'"$(basename "$DSC")"' tree >/dev/null
		python3 /toolkit/packages/wine-stereo/prepare-11.0.py /work/tree --toolkit /toolkit
		cp -L /src/'"$ORIG"' /work/
		python3 /run/reproducible.py normalize-tree "$SOURCE_DATE_EPOCH" /work/tree
		dpkg-source -b tree >/dev/null
		mv /work/wine_'"$NEXT"'.dsc /work/wine_'"$NEXT"'.debian.tar.xz /work/'"$ORIG"' /work/source/
		ls /work/source'
	;;
build)
	WORK=$(realpath "${2:?work folder}") ARCH=${3:?amd64 or i386} IMG=${4:?image} REPO=$(realpath "${5:?repository}")
	ARCHIVE=$(realpath "${SPARKY_LC_ARCHIVE_DIR:?set SPARKY_LC_ARCHIVE_DIR (sources.json and keyrings)}")
	case $ARCH in amd64) FLAGS=-b ;; i386) FLAGS=-B ;; *) echo "unknown architecture $ARCH" >&2; exit 2 ;; esac
	SIBS=()
	if [ "$ARCH" = i386 ]; then
		# libwine:i386 depends on wine-common (>= this version), an Architecture: all package that only the amd64 build
		# makes: the i386 link gate is given the amd64 build's Architecture: all packages of this source as siblings
		compgen -G "$WORK/out-amd64/*_${NEXT}_all.deb" >/dev/null || { echo "build amd64 first: the i386 gate needs its Architecture: all packages in $WORK/out-amd64" >&2; exit 2; }
		SIBS=(-v "$WORK/out-amd64":/amd64:ro)
	fi
	mkdir -p "$WORK/out-$ARCH"
	sparky_provenance_init "$IMG" "$HERE"
	docker run --pull=never --ulimit core=1 --rm --name "$PREFIX-$ARCH" --platform "linux/$ARCH" --cpus "${CPUS:-4}" --memory 12g \
		--security-opt seccomp=unconfined --security-opt apparmor=unconfined --security-opt systempaths=unconfined \
		"${SPARKY_PROV_ARGS[@]}" -e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH=/work/link-scratch \
		-e OWNER="$(id -u):$(id -g)" -e FLAGS="$FLAGS" -e ARCH="$ARCH" -e NEXT="$NEXT" -v "$ARCHIVE":/archive:ro \
		-v "$WORK/source":/src:ro -v "$WORK/out-$ARCH":/work -v "$TOP":/toolkit:ro -v "$REPO":/repo:ro "${SIBS[@]}" \
		-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$TOP/../tools/https-only-apt.sh":/run/https-only-apt.sh:ro "$IMG" bash -c '
		set -euo pipefail
		trap "chown -R $OWNER /work" EXIT
		sh /run/https-only-apt.sh >/dev/null
		export DEBIAN_FRONTEND=noninteractive DEB_BUILD_OPTIONS=parallel=4 DEBFULLNAME="Daniel Ramos (Capitain Jack)" DEBEMAIL=Capitain_Jack@yahoo.com
		cp /repo/sparky-stereo-repo.asc /usr/share/keyrings/
		printf "Types: deb\nURIs: file:/repo\nSuites: mashtabba\nComponents: main\nSigned-By: /usr/share/keyrings/sparky-stereo-repo.asc\n" > /etc/apt/sources.list.d/sparky.sources
		printf "Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n" > /etc/apt/preferences.d/sparky
		apt-get -y -qq update >/dev/null 2>&1
		apt-get -y -qq --no-install-recommends install build-essential devscripts bubblewrap quilt python3 deb-multimedia-keyring >/dev/null 2>&1
		printf "deb [signed-by=/usr/share/keyrings/deb-multimedia-keyring.pgp] https://www.deb-multimedia.org forky main non-free\n" > /etc/apt/sources.list.d/multimedia.list
		apt-get -y -qq update >/dev/null 2>&1
		id builder >/dev/null 2>&1 || useradd --create-home --uid 1000 builder
		SIBLINGS=
		if [ -d /amd64 ]; then
			ls /amd64/*_${NEXT}_all.deb | grep -v -e -dbgsym_ -e -lc-hr_ > /work/siblings.txt
			SIBLINGS=/work/siblings.txt
		fi
		mkdir -p /work/link-scratch /work/build && chown -R builder:builder /work
		cd /work/build
		runuser -u builder -- dpkg-source -x /src/wine_$NEXT.dsc tree >/dev/null
		apt-get -y --no-install-recommends build-dep ./tree > /work/build-dep.log 2>&1 || { tail -20 /work/build-dep.log; exit 1; }
		cd tree
		date -u +"build started %FT%TZ"
		runuser -u builder -- env SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json SPARKY_LC_SCRATCH=/work/link-scratch \
			SPARKY_LC_SIBLINGS_FILE="$SIBLINGS" dpkg-buildpackage -us -uc $FLAGS -j4 > /work/build.log 2>&1 || { tail -40 /work/build.log; exit 1; }
		date -u +"build ended %FT%TZ"
		cd /work/build
		PYTHONPATH=/toolkit python3 -m lean.release check-debs /work/build/*.deb
		rm -rf /work/build/tree /work/link-scratch
		mv /work/build/* /work/'
	;;
*) sed -n '/^# wine/,/^# Last/p' "$0" | sed 's/^# \?//' >&2; exit 2 ;;
esac
