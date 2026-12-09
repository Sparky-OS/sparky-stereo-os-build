#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/09
# Copyright 2026 under the GNU GPL3 License
# A core limit of exactly 1 suppresses the piped core helper; a zero limit does not.
# Runs this recipe's build.sh in a throwaway container, the way release/build-from-lc-dsc.sh builds a +lc1 source: the
# published source's build dependencies from Debian testing with the edition's repository at 1001, a builder account,
# the Lean Code link and start gate (lean.debhelper, from SPARKY_LC_ARCHIVE_DIR), then build.sh's own check-debs; the
# source date and the build record come from repo/build-provenance.sh, which dates the source by this folder's last commit.
# Usage: run.sh PUBLISHED_DIR REPO OUT
#   PUBLISHED_DIR  the folder holding the base .dsc that build.sh names, with its orig and debian tarballs
#   REPO           the edition's repository (a tree with dists/mashtabba), mounted read only
#   OUT            an empty folder: the source package, the .deb files, .changes, .buildinfo, the build record, SHA256SUMS
# SPARKY_LC_ARCHIVE_DIR (required): sources.json and its keyrings, mounted at /archive (sparky-os/lean/archive.md).
# SPARKY_LC_PREVIOUS_DIR (optional): the published +lc1 packages the gate compares with, mounted at /prev.
# IMAGE (default sparky-lc-migration:20261020), CPUS (default 4), SPARKY_CONTAINER_PREFIX (a lane's own prefix).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
TREE=$(cd "$HERE/../../.." && pwd)
[ -f "$TREE/tools/https-only-apt.sh" ] || { echo "$TREE/tools/https-only-apt.sh is not a file: no build without the https-only apt guard" >&2; exit 2; }
. "$TREE/sparky-os/repo/build-provenance.sh"
[ $# -eq 3 ] || { sed -n '/^# Usage/,/^# IMAGE/p' "$0" | sed 's/^# \?//' >&2; exit 2; }
PUB=$(realpath "$1") REPO=$(realpath "$2") OUT=$(realpath -m "$3")
ARCHIVE=$(realpath "${SPARKY_LC_ARCHIVE_DIR:?set SPARKY_LC_ARCHIVE_DIR to the link gate folder (sources.json and its keyrings)}")
[ -f "$ARCHIVE/sources.json" ] || { echo "no $ARCHIVE/sources.json" >&2; exit 2; }
IMG=${IMAGE:-sparky-lc-migration:20261020}
PREV_MOUNT=() PREV_ENV=()
if [ -n "${SPARKY_LC_PREVIOUS_DIR:-}" ]; then
	PREV_MOUNT=(-v "$(realpath "$SPARKY_LC_PREVIOUS_DIR")":/prev:ro) PREV_ENV=(-e SPARKY_LC_PREVIOUS_DIR=/prev)
fi
[ ! -e "$OUT" ] || [ -z "$(ls -A "$OUT")" ] || { echo "$OUT is not empty" >&2; exit 2; }
mkdir -p "$OUT"
sparky_provenance_init "$IMG" "$HERE"
docker run --ulimit core=1 --rm --name "${SPARKY_CONTAINER_PREFIX:+$SPARKY_CONTAINER_PREFIX-}calamares-recipe" --platform linux/amd64 \
	--cpus "${CPUS:-4}" --memory 8g \
	--security-opt seccomp=unconfined --security-opt apparmor=unconfined --security-opt systempaths=unconfined \
	"${SPARKY_PROV_ARGS[@]}" -v "$ARCHIVE":/archive:ro "${PREV_MOUNT[@]}" "${PREV_ENV[@]}" \
	-e OWNER="$(id -u):$(id -g)" -v "$PUB":/published:ro -v "$OUT":/out -v "$TREE/sparky-os":/sparky-os:ro -v "$REPO":/repo:ro \
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$TREE/tools/https-only-apt.sh":/run/https-only-apt.sh:ro "$IMG" bash -c '
	set -euo pipefail
	trap "chown -R $OWNER /out" EXIT
	sh /run/https-only-apt.sh
	export DEBIAN_FRONTEND=noninteractive DEBFULLNAME="Daniel Ramos (Capitain Jack)" DEBEMAIL=Capitain_Jack@yahoo.com
	cp /repo/sparky-stereo-repo.asc /usr/share/keyrings/
	printf "Types: deb\nURIs: file:/repo\nSuites: mashtabba\nComponents: main\nSigned-By: /usr/share/keyrings/sparky-stereo-repo.asc\n" > /etc/apt/sources.list.d/sparky.sources
	printf "Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n" > /etc/apt/preferences.d/sparky
	apt-get -y -qq update >/dev/null
	apt-get -y -qq --no-install-recommends install build-essential debhelper devscripts dpkg-dev python3 deb-multimedia-keyring bubblewrap >/dev/null
	# the edition'"'"'s libraries reach deb-multimedia (libheif-plugin-x265 needs its x265), as build-from-lc-dsc.sh has it
	printf "deb [signed-by=/usr/share/keyrings/deb-multimedia-keyring.pgp] https://www.deb-multimedia.org forky main non-free\n" > /etc/apt/sources.list.d/multimedia.list
	apt-get -y -qq update >/dev/null
	id builder >/dev/null 2>&1 || useradd --create-home --uid 1000 builder
	mkdir -p /work/deps /work/out /work/link-scratch && chown -R builder:builder /work
	base=$(sed -n "s/^base=//p" /sparky-os/packages/calamares/build.sh)
	runuser -u builder -- dpkg-source -x /published/calamares_$base.dsc /work/deps/tree >/dev/null
	apt-get -y --no-install-recommends build-dep /work/deps/tree >/out/build-dep.log 2>&1 || { tail -20 /out/build-dep.log; exit 1; }
	apt-get clean
	runuser -u builder -- env ${SPARKY_LC_PREVIOUS_DIR:+SPARKY_LC_PREVIOUS_DIR=$SPARKY_LC_PREVIOUS_DIR} CALAMARES_SOURCE=/published OUT=/work/out BUILD_JOBS=4 SOURCE_DATE_EPOCH="$SOURCE_DATE_EPOCH" \
		SOURCE_DATE_RFC2822="$SOURCE_DATE_RFC2822" SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json SPARKY_LC_SCRATCH=/work/link-scratch \
		bash /sparky-os/packages/calamares/build.sh > /out/build.log 2>&1 || { tail -40 /out/build.log; exit 1; }
	cd /work/out
	cp -a calamares_* calamares-* /out/ 2>/dev/null || true
	ls /work/out/*.sparky-build.json >/dev/null 2>&1 && cp /work/out/*.sparky-build.json /out/ || true'
(cd "$OUT" && sha256sum calamares*.dsc calamares*.tar.* calamares*.deb calamares*.changes calamares*.buildinfo > SHA256SUMS)
echo "calamares: $(ls "$OUT"/*.deb | wc -l) packages in $OUT"
