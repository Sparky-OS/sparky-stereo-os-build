#!/bin/bash
# Sparky Stereo OS: build mesa 26.3.1-1+stereo3d1+lc1 from make-source-26.3.1-stereo3d1.py's source through Lean Code, with the link and start
# gate against the published +stereo3d29 builds. Created by Daniel Ramos (Capitain Jack) 2026/12/04. Copyright 2026 under the GNU GPL3 License.
# Usage: build-26.3.1-stereo3d1.sh WORK SOURCE_DIR PREVIOUS_DIR ARCHIVE_DIR [PREVIOUS_SIBLINGS_FILE]
#   SOURCE_DIR: the folder make-source-26.3.1-stereo3d1.py wrote, with mesa_26.3.1.orig.tar.xz and its .asc beside the .dsc and the Debian tarball
#   PREVIOUS_DIR: the published +stereo3d29+lc1 .deb files of mesa for that architecture; ARCHIVE_DIR: the link gate's sources.json (sparky-os/lean/archive.md)
#   PREVIOUS_SIBLINGS_FILE: the published edition's other .deb files, one path per line as the container sees them (/repo/pool/...)
# SPARKY_MESA_RESUME=1 resumes a prepared WORK after its package step stopped (same SOURCE_DATE_EPOCH, no clean, no new source).
# SPARKY_MESA_BUILD_IMAGE must contain the source package's build dependencies; /repo is the signed tree for the gate.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/../../repo/build-provenance.sh"
WORK=$(mkdir -p "$1" && cd "$1" && pwd)
SRC=$(cd "$2" && pwd)
PREV=$(cd "$3" && pwd)
ARCHIVE=$(cd "$4" && pwd)
SIBS=${5:+$(readlink -f "$5")}
: "${SPARKY_MESA_BUILD_IMAGE:?image with the Mesa build dependencies}"
: "${SPARKY_REPO_DIR:?the signed published tree}"
[ "${SPARKY_MESA_RESUME:-0}" = 1 ] || [ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 1; }
sparky_provenance_init "$SPARKY_MESA_BUILD_IMAGE"
docker run --rm --pull=never --ulimit core=1 --name "${BUILD_NAME_PREFIX:-mesa-263}-mesa" --cpus "${SPARKY_BUILD_CPUS:-4}" -e SPARKY_BUILD_CPUS="${SPARKY_BUILD_CPUS:-4}" --platform "${SPARKY_PLATFORM:-linux/amd64}" \
	--security-opt seccomp=unconfined --security-opt apparmor=unconfined --security-opt systempaths=unconfined \
	"${SPARKY_PROV_ARGS[@]}" -e SPARKY_MESA_RESUME="${SPARKY_MESA_RESUME:-0}" -e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH=/work/link-scratch -v "$ARCHIVE":/archive:ro \
	${SIBS:+-v "$SIBS":/previous-siblings.txt:ro -e SPARKY_LC_PREVIOUS_SIBLINGS_FILE=/previous-siblings.txt -e SPARKY_LC_SIBLINGS_FILE=/previous-siblings.txt} \
	-v "$WORK":/work -v "$SRC":/src:ro -v "$PREV":/prev:ro -v "$SPARKY_REPO_DIR":/repo:ro -v "$HERE/../..":/toolkit:ro -v "$HERE":/tools:ro \
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$HERE/../../../tools/https-only-apt.sh":/run/https-only-apt.sh:ro \
	"$SPARKY_MESA_BUILD_IMAGE" bash -c 'sh /run/https-only-apt.sh && bash /tools/build-26.3.1-stereo3d1-in-container.sh >> /work/build.log 2>&1'
