#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/07
# Copyright 2026 under the GNU GPL3 License
# Queue row 642 (continuation 15): run vlc-stereo3d30-build.sh in a container of IMAGE (Debian testing with the edition's repository pinned at
# 1001 and deb-multimedia as apt sources), with the build's provenance recorded (build-provenance.sh) and apt over HTTPS
# only (tools/https-only-apt.sh).
# Usage: SPARKY_LC_ARCHIVE_DIR=DIR VLC_PREV_DIR=DIR ROUTE_DIR=DIR PREV_ROUTE_DIR=DIR vlc-stereo3d30-run.sh IMAGE OUT [REPO]
#   ROUTE_DIR  the folder that holds libmedia-gpu-route0 and libmedia-gpu-route-dev 0.2.11+lc1 (staged by row 642, continuation 14; the round takes it): installed before the build dependencies and
#              offered to the link gate as edition siblings
#   DIR    the link gate's folder, mounted at /archive: sources.json (Debian forky, deb-multimedia forky and the edition's published tree as file:///repo) and the public keyrings it names
#   IMAGE  the container image (its apt sources: the edition at pin 1001 over Debian testing and deb-multimedia)
#   OUT    an empty folder for the build (the packages end in OUT/out/lc)
#   SPARKY_CONTAINER_NAME, SPARKY_CIDFILE  the container's name and a file its full ID is written to (optional)
#   REPO   the published repository, a folder (default /var/tmp/sparky-repo-current), mounted at /repo for the link gate
#   PREV_ROUTE_DIR  the folder that holds libmedia-gpu-route0 0.2.11+lc1, which the round takes with +stereo3d29 (it depends
#              on 0.2.10 or later, which the published tree lacks): the link gate installs the previous build beside it
#   VLC_PREV_DIR  the folder that holds the +stereo3d29+lc1 source closure (the .dsc, the files it names and the .deb files;
#                 accepted and staged by row 642, not published yet)
# The recipe's own folder must be committed: the record then says recipeDirty False.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
tree=$(cd "$here/../../.." && pwd)
[ -n "${SPARKY_LC_ARCHIVE_DIR:-}" ] || { echo "SPARKY_LC_ARCHIVE_DIR is not set: the link gate's folder (see sparky-os/lean/archive.md)" >&2; exit 2; }
image=${1:?image} out=${2:?out folder} repo=$(readlink -f "${3:-/var/tmp/sparky-repo-current}")
[ -z "$(ls -A "$out" 2>/dev/null)" ] || { echo "$out is not empty" >&2; exit 1; }
mkdir -p "$out/in" "$out/prev" "$out/out"
pool=${VLC_PREV_DIR:?the +stereo3d29+lc1 source closure}
route=${ROUTE_DIR:?the libmedia-gpu-route 0.2.11+lc1 packages}
mkdir -p "$out/route" "$out/prevroute"
cp "${PREV_ROUTE_DIR:?the libmedia-gpu-route 0.2.11+lc1 packages}"/libmedia-gpu-route0_0.2.11+lc1_amd64.deb "$out/prevroute/"
cp "$route"/libmedia-gpu-route0_0.2.11+lc1_amd64.deb "$route"/libmedia-gpu-route-dev_0.2.11+lc1_amd64.deb "$out/route/"
cp "$pool"/vlc_3.0.24-1+stereo3d29+lc1.dsc "$pool"/vlc_3.0.24-1+stereo3d29+lc1.debian.tar.xz "$pool"/vlc_3.0.24.orig.tar.xz "$pool"/vlc_3.0.24.orig.tar.xz.asc "$out/in/"
cp "$pool"/vlc-stereo_3.0.24-1+stereo3d29+lc1_amd64.deb "$pool"/vlc-stereo-plugin-pipewire_3.0.24-1+stereo3d29+lc1_amd64.deb "$pool"/vlc-stereo-lc-hr_3.0.24-1+stereo3d29+lc1_amd64.deb "$out/prev/"
. "$tree/sparky-os/repo/build-provenance.sh"
sparky_provenance_init "$image" "$here"
docker run --rm --pull=never --ulimit core=1 --cpus 4 --platform linux/amd64 ${SPARKY_CONTAINER_NAME:+--name "$SPARKY_CONTAINER_NAME"} ${SPARKY_CIDFILE:+--cidfile "$SPARKY_CIDFILE"} \
	--security-opt seccomp=unconfined --security-opt apparmor=unconfined --security-opt systempaths=unconfined \
	"${SPARKY_PROV_ARGS[@]}" -e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH=/out/link-scratch \
	--mount "type=bind,src=$SPARKY_LC_ARCHIVE_DIR,dst=/archive,readonly" \
	--mount type=bind,src=/etc/ssl/certs/ca-certificates.crt,dst=/run/host-ca.crt,readonly \
	--mount "type=bind,src=$tree/tools/https-only-apt.sh,dst=/run/https-only-apt.sh,readonly" \
	--mount "type=bind,src=$repo,dst=/repo,readonly" --mount "type=bind,src=$tree/sparky-os,dst=/toolkit,readonly" \
	--mount "type=bind,src=$out/in,dst=/in,readonly" --mount "type=bind,src=$out/prev,dst=/prev,readonly" \
	--mount "type=bind,src=$out/route,dst=/route,readonly" --mount "type=bind,src=$out/prevroute,dst=/prevroute,readonly" \
	--mount "type=bind,src=$out/out,dst=/out" \
	--mount "type=bind,src=$tree/sparky-os/packages/hardware-decode/patches/vlc,dst=/patches,readonly" \
	--mount "type=bind,src=$tree/sparky-os/upstream/vlc/vlc-stereo-packaging/patches/pipewire,dst=/pwpatches,readonly" \
	--mount "type=bind,src=$here/vlc-stereo3d30-build.sh,dst=/run/build.sh,readonly" --entrypoint "" "$image" bash /run/build.sh
