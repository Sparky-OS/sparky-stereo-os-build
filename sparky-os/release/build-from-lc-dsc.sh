#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/11/07
# Copyright 2026 under the GNU GPL3 License
# Builds one architecture of a +lc1 source package from its published .dsc, in a throwaway container, with the Lean Code
# link and start gate and lean.release check-debs: every architecture comes from the one source package, so the
# Multi-Arch: same packages carry the same version and the same files under /usr/share.
# The .dsc is the one release/build-dh-lean.sh (or a recipe's make-source) made; nothing here prepares a source.
#
# Usage: build-from-lc-dsc.sh DSC ARCH IMAGE REPO OUT
#   DSC    the +lc1 .dsc (its orig and debian tarballs beside it)
#   ARCH   amd64 or i386
#   IMAGE  a build image of that architecture (sparky-lc-migration:20261020 or :20261020-i386)
#   REPO   the edition's repository (a flat tree with dists/mashtabba), mounted read-only
#   OUT    receives the .deb, .changes, .buildinfo and build-record files and a SHA256SUMS
# SPARKY_LC_ARCHIVE_DIR (sources.json and its keyrings, mounted at /archive) is required, as for build-dh-lean.sh;
# SPARKY_CONTAINER_PREFIX (optional) starts the container name (a lane's own prefix). SPARKY_LC_PREVIOUS_DIR (earlier +lc1 builds the gate compares with) is optional. CPUS (default 4).
# SPARKY_LC_SIBLINGS_DIR (optional): a folder of .deb files built for this one and not published yet (a library whose new
# version it depends on); the link gate takes them as edition siblings (lean/debhelper.py, SPARKY_LC_SIBLINGS_FILE).
# SPARKY_LC_PREVIOUS_SIBLINGS_DIR (optional, with SPARKY_LC_PREVIOUS_DIR): the published .deb files the earlier build of this
# one needs at a version the archive no longer prefers. Needed when it pins one exactly and Debian has a newer revision: apt
# then takes Debian's, and the gate stops with "provide the matching previous sibling snapshot".
# SPARKY_LC_INSTALL_SIBLINGS=1 (optional, with SPARKY_LC_SIBLINGS_DIR): the siblings are also installed, and kept at their
# version, before the build dependencies, for a source whose Build-Depends names a version the repository has not published yet.
# Their maintainer scripts then run in the build container: name only the packages the build needs ("NAME NAME" instead of 1)
# when one of the siblings does more than install files (an installer that downloads its data).
# SPARKY_DEB_BUILD_OPTIONS (optional): more words for DEB_BUILD_OPTIONS after parallel=4 (nocheck for a source whose own
# test suite the recipe runs elsewhere); SPARKY_DEB_BUILD_PROFILES (optional): DEB_BUILD_PROFILES (noudeb for a source
# whose installer package cannot share a link-gate root with its own library). Both are the recipe's to name and to say why.
# SPARKY_DEB_BUILD_FLAGS (optional): -B instead of -b for amd64, for a source whose Architecture: all packages stay Debian's.
# SPARKY_CONTAINER_IDS (optional): a file that gets the container's full ID; MEMORY (default 8g): the container's memory limit.
# REAL_DIR (optional, as in build-dh-lean.sh): the name of the folder the source is unpacked into, for a source that reads its
# own version from it (plymouth-26.134.222); tree when not given.
# Last update 2026/12/30
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
# the https-only apt helper must be a file: Docker makes a missing bind source an empty directory, and sh given a
# directory exits 0, so a sparse checkout without tools/ would let the container's apt fetch over plain http
[ -f "$HERE/../../tools/https-only-apt.sh" ] || { echo "$HERE/../../tools/https-only-apt.sh is not a file (check out tools/): no build without the https-only apt guard" >&2; exit 2; }
. "$HERE/../repo/build-provenance.sh"
[ $# -eq 5 ] || { sed -n '/^# Usage/,/^# Last/p' "$0" | sed 's/^# \?//' >&2; exit 2; }
DSC=$(realpath "$1") ARCH=$2 IMG=$3 REPO=$(realpath "$4") OUT=$(realpath -m "$5")
ARCHIVE=$(realpath "${SPARKY_LC_ARCHIVE_DIR:?set SPARKY_LC_ARCHIVE_DIR to the link gate folder (sources.json and its keyrings)}")
case $ARCH in amd64) FLAGS=-b ;; i386) FLAGS=-B ;; *) echo "unknown architecture $ARCH" >&2; exit 2 ;; esac
case ${SPARKY_DEB_BUILD_FLAGS:-$FLAGS} in -b | -B) FLAGS=${SPARKY_DEB_BUILD_FLAGS:-$FLAGS} ;; *) echo "SPARKY_DEB_BUILD_FLAGS is -b or -B" >&2; exit 2 ;; esac
[ -f "$ARCHIVE/sources.json" ] || { echo "no $ARCHIVE/sources.json" >&2; exit 2; }
PREV_MOUNT=() PREV_ENV=()
if [ -n "${SPARKY_LC_PREVIOUS_DIR:-}" ]; then
	PREV_MOUNT=(-v "$(realpath "$SPARKY_LC_PREVIOUS_DIR")":/prev:ro) PREV_ENV=(-e SPARKY_LC_PREVIOUS_DIR=/prev)
fi
if [ -n "${SPARKY_LC_PREVIOUS_SIBLINGS_DIR:-}" ]; then
	PREV_MOUNT+=(-v "$(realpath "$SPARKY_LC_PREVIOUS_SIBLINGS_DIR")":/previous-siblings:ro) PREV_ENV+=(-e PREVIOUS_SIBLINGS=1)
fi
if [ -n "${SPARKY_LC_SIBLINGS_DIR:-}" ]; then
	PREV_MOUNT+=(-v "$(realpath "$SPARKY_LC_SIBLINGS_DIR")":/siblings:ro) PREV_ENV+=(-e SIBLINGS=1 -e INSTALL_SIBLINGS="${SPARKY_LC_INSTALL_SIBLINGS:-}")
fi
[ ! -e "$OUT" ] || [ -z "$(ls -A "$OUT")" ] || { echo "$OUT is not empty" >&2; exit 2; }
mkdir -p "$OUT"
# a source is dated by its own newest changelog entry, never by the clock
tmp=$(mktemp -d)
trap '[ -z "${SPARKY_CONTAINER_IDS:-}" ] || [ ! -s "$tmp/id" ] || { cat "$tmp/id"; echo; } >> "$SPARKY_CONTAINER_IDS"; rm -rf "$tmp"' EXIT
tar -xJOf "${DSC%.dsc}.debian.tar.xz" debian/changelog > "$tmp/changelog"
SOURCE_DATE_EPOCH=$(python3 "$HERE/../repo/reproducible.py" changelog "$tmp/changelog")
export SOURCE_DATE_EPOCH SPARKY_SOURCE_DATE_BASIS="the newest changelog entry of $(basename "$DSC")"
sparky_provenance_init "$IMG" "$HERE"
sparky_build_user_init
sparky_build_serve docker run --cidfile "$tmp/id" --ulimit core=1 --rm --name "${SPARKY_CONTAINER_PREFIX:+$SPARKY_CONTAINER_PREFIX-}lc-dsc-$(basename "$DSC" .dsc | tr -c 'A-Za-z0-9_.-' -)-$ARCH" --platform "linux/$ARCH" --cpus "${CPUS:-4}" --memory "${MEMORY:-8g}" \
	"${SPARKY_PROV_ARGS[@]}" -e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH=/work/link-scratch -v "$ARCHIVE":/archive:ro \
	"${PREV_MOUNT[@]}" "${PREV_ENV[@]}" \
	-e DSC="$(basename "$DSC")" -e FLAGS="$FLAGS" -e OWNER="$(id -u):$(id -g)" \
	-e REAL_DIR="${REAL_DIR:-tree}" -e MORE_OPTIONS="${SPARKY_DEB_BUILD_OPTIONS:-}" -e PROFILES="${SPARKY_DEB_BUILD_PROFILES:-}" \
	-v "$(dirname "$DSC")":/src:ro -v "$OUT":/work -v "$HERE/..":/toolkit:ro -v "$REPO":/repo:ro \
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$HERE/../../tools/https-only-apt.sh":/run/https-only-apt.sh:ro "$IMG" bash -c '
	set -euo pipefail
	trap "chown -R $OWNER /work" EXIT
	sh /run/https-only-apt.sh
	echo "Acquire::Retries \"5\";" > /etc/apt/apt.conf.d/80-retries
	export DEBIAN_FRONTEND=noninteractive DEB_BUILD_OPTIONS="parallel=4${MORE_OPTIONS:+ $MORE_OPTIONS}" DEBFULLNAME="Daniel Ramos (Capitain Jack)" DEBEMAIL=Capitain_Jack@yahoo.com
	[ -z "${PROFILES:-}" ] || export DEB_BUILD_PROFILES="$PROFILES"
	cp /repo/sparky-stereo-repo.asc /usr/share/keyrings/
	printf "Types: deb\nURIs: file:/repo\nSuites: mashtabba\nComponents: main\nSigned-By: /usr/share/keyrings/sparky-stereo-repo.asc\n" > /etc/apt/sources.list.d/sparky.sources
	printf "Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n" > /etc/apt/preferences.d/sparky
	# the pin at 1001 means the edition wins also over a newer build: an image made after Debian moved a package the edition
	# also builds (dpkg) holds the newer one, and apt asks for this word before it puts the edition build in its place
	echo "APT::Get::allow-downgrades \"true\";" > /etc/apt/apt.conf.d/99edition-pin
	apt-get -y -qq update >/dev/null
	apt-get -y -qq --no-install-recommends install build-essential debhelper devscripts dpkg-dev python3 deb-multimedia-keyring bubblewrap >/dev/null
	printf "deb [signed-by=/usr/share/keyrings/deb-multimedia-keyring.pgp] https://www.deb-multimedia.org forky main non-free\n" > /etc/apt/sources.list.d/multimedia.list
	apt-get -y -qq update >/dev/null
	id builder >/dev/null 2>&1 || useradd --create-home --uid 1000 builder
	mkdir -p /work/link-scratch /work/build && chown -R builder:builder /work
	cd /work/build
	runuser -u builder -- dpkg-source -x /src/$DSC "$REAL_DIR" >/dev/null
	if [ -n "${SIBLINGS:-}" ] && [ -n "${INSTALL_SIBLINGS:-}" ]; then
		# the staged siblings first, each kept at its own version against the repository pin
		mapfile -t found < <(find /siblings -maxdepth 1 -name "*.deb" ! -name "*-dbgsym_*" ! -name "*-lc-hr_*" | sort)
		staged=()
		for deb in "${found[@]}"; do
			name=$(dpkg-deb -f "$deb" Package)
			case " $INSTALL_SIBLINGS " in " 1 " | *" $name "*) staged+=("$deb") ;; *) continue ;; esac
			printf "Package: %s\nPin: version %s\nPin-Priority: 1002\n\n" "$name" "$(dpkg-deb -f "$deb" Version)"
		done > /etc/apt/preferences.d/staged-siblings
		apt-get -y --no-install-recommends install "${staged[@]}" >/work/siblings-install.log 2>&1 || { tail -20 /work/siblings-install.log; exit 1; }
	fi
	# -B needs no Build-Depends-Indep (for KiCad that is TeX Live, over 2 GB)
	arch_only=(); [ "$FLAGS" != -B ] || arch_only=(--arch-only)
	apt-get -y --no-install-recommends "${arch_only[@]}" build-dep "./$REAL_DIR" >/work/build-dep.log 2>&1 || { tail -20 /work/build-dep.log; exit 1; }
	# the downloaded archives would stay in the container layer, on the disk that holds Docker, for the whole build (several GB
	# for a large source); the installed packages are all the build needs
	apt-get clean
	cd "$REAL_DIR"
	sib=()
	if [ -n "${SIBLINGS:-}" ]; then
		# a sibling this source builds itself (the archive copy of a data package its tests need) is not for the gate: the new build is
		find /siblings -maxdepth 1 -name "*.deb" ! -name "*-dbgsym_*" ! -name "*-lc-hr_*" | sort | while read -r deb; do
			grep -qx "Package: $(dpkg-deb -f "$deb" Package)" debian/control || echo "$deb"
		done > /work/siblings.txt
		sib=(SPARKY_LC_SIBLINGS_FILE=/work/siblings.txt)
	fi
	if [ -n "${PREVIOUS_SIBLINGS:-}" ]; then
		find /previous-siblings -maxdepth 1 -name "*.deb" ! -name "*-dbgsym_*" ! -name "*-lc-hr_*" | sort > /work/previous-siblings.txt
		sib+=(SPARKY_LC_PREVIOUS_SIBLINGS_FILE=/work/previous-siblings.txt)
	fi
	bash /run/as-build-user.sh builder env SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json SPARKY_LC_SCRATCH=/work/link-scratch "${sib[@]}" dpkg-buildpackage -us -uc $FLAGS -j4
	cd /work/build
	PYTHONPATH=/toolkit python3 -m lean.release check-debs /work/build/*.deb
	mv /work/build/*.deb /work/build/*.changes /work/build/*.buildinfo /work/build/*.sparky-build.json /work/ 2>/dev/null || true
	rm -rf /work/build /work/link-scratch'
(cd "$OUT" && sha256sum *.deb *.changes *.buildinfo > SHA256SUMS)
echo "$(basename "$DSC") $ARCH: $(ls "$OUT"/*.deb | wc -l) packages in $OUT"
