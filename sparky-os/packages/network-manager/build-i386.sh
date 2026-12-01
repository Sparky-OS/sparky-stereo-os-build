#!/bin/bash
# Sparky Stereo OS: builds network-manager 1.58.1-1+stereo3d1+lc1 for i386 from the amd64 build's +lc1 source package.
# Created by Daniel Ramos (Capitain Jack) 2026/12/01
# Copyright 2026 under the GNU GPL3 License
# libnm0, gir1.2-nm-1.0 and libnm-dev are Multi-Arch: same, and Steam's 32-bit set (steam-libs:i386) depends on
# libnm0:i386, so an amd64 build alone is kept back on those systems or takes Steam's set out. Every architecture comes
# from the one source package (dpkg-buildpackage -B on the same .dsc, so the changelog and /usr/share files are the same
# bytes); the steps are build-i386-in-container.sh, the comparison of the twins check-twins.py.
# Usage: build-i386.sh WORK AMD64_OUT PREVIOUS_DIR   (AMD64_OUT: build.sh's OUT, holding source/ with the +lc1 .dsc and
#   its files, and the amd64 packages; PREVIOUS_DIR: Debian's network-manager 1.58.1-1+b1 i386 packages and its
#   1.58.1-1 architecture-independent ones, for the link gate)
# SPARKY_BUILD_IMAGE names the builder image when it is not sparky-lc-migration:20261020-i386. Where a container may not
# run unconfined, tools/recipe-in-guest/twin-in-guest.sh runs the same steps in an i386 QEMU guest.
# Workstation paths come from the local configuration: sparky-os/config/build.conf.example.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd -P)
. "$HERE/../../repo/build-provenance.sh"
. "$HERE/../../config/local-config.sh"
sparky_need SPARKY_REPO_DIR
: "${SPARKY_LC_ARCHIVE_DIR:?the folder of the link gate, mounted at /archive; see sparky-os/lean/archive.md}"
[ $# -eq 3 ] || { sed -n '/^# Usage/,/^#   1.58.1-1 arch/p' "$0" >&2; exit 2; }
WORK=$(mkdir -p "$1" && cd "$1" && pwd -P)
AMD64=$(cd "$2" && pwd -P)
PREV=$(cd "$3" && pwd -P)
REPO=$(cd "$SPARKY_REPO_DIR" && pwd -P)
ARCHIVE=$(cd "$SPARKY_LC_ARCHIVE_DIR" && pwd -P)
[ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 1; }
dsc=$(cd "$AMD64/source" && ls network-manager_*+lc1.dsc)
IMAGE=${SPARKY_BUILD_IMAGE:-sparky-lc-migration:20261020-i386}
name=${SPARKY_BUILD_CONTAINER:-network-manager-build-i386-$$}
sparky_provenance_init "$IMAGE"
docker run -d --name "$name" --pull=never --ulimit core=1 --cpus 4 --platform linux/386 \
	--security-opt seccomp=unconfined --security-opt apparmor=unconfined --security-opt systempaths=unconfined \
	"${SPARKY_PROV_ARGS[@]}" -e DSC="$dsc" -e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH=/work/link-scratch \
	-v "$ARCHIVE":/archive:ro -v "$WORK":/work -v "$AMD64/source":/src:ro -v "$REPO":/repo:ro -v "$PREV":/prev:ro \
	-v "$HERE/../..":/toolkit:ro -v "$HERE":/tools:ro \
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$HERE/../../../tools/https-only-apt.sh":/run/https-only-apt.sh:ro \
	"$IMAGE" bash -c 'trap "chown -R 1000:1000 /work" EXIT; sh /run/https-only-apt.sh && bash /tools/build-i386-in-container.sh' \
	>/dev/null || { docker rm "$name" >/dev/null 2>&1; echo "the build container did not start: $name removed" >&2; exit 1; }
status=$(docker wait "$name")
docker logs "$name" >"$WORK/container.log" 2>&1
docker rm "$name" >/dev/null
[ "$status" = 0 ] || { echo "the build failed (exit $status): $WORK/container.log, $WORK/build.log" >&2; exit 1; }
python3 "$HERE/check-twins.py" "$AMD64" "$WORK"
