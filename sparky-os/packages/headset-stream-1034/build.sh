#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# build KRdp 6.7.4-1+stereo3d16 or KPipeWire 6.7.4-1+stereo3d13 through Lean Code, on KWin build-71.sh's route.
# Usage: SOURCE=krdp|kpipewire [NEXT=N] build.sh WORK SOURCE_DIR PREVIOUS_DIR REPO_DIR ARCHIVE_DIR EXTRA_DIR SIBLINGS_FILE PREVIOUS_SIBLINGS_FILE
#   SOURCE_DIR       what next-source.sh made (the .dsc, its debian.tar.xz and the orig tarball)
#   PREVIOUS_DIR     the binaries this build replaces (Lean Code's previous cohort)
#   EXTRA_DIR        edition packages installed before the build dependencies and offered to the link gate as siblings
#                    (KRdp: KPipeWire +13); may be empty
#   SIBLINGS_FILE, PREVIOUS_SIBLINGS_FILE   lists of container paths (/extra/..., /repo/pool/...) for the link gate; may be empty
# Run with the caller's DOCKER_HOST, SPARKY_BUILD_IMAGE and BUILD_NAME_PREFIX; the source date is the recipe's last commit.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/../../repo/build-provenance.sh"
case "${SOURCE:?Set SOURCE to krdp or kpipewire}:${NEXT:-}" in
    krdp: | krdp:16) version=6.7.4-1+stereo3d16 ;;
    kpipewire: | kpipewire:13) version=6.7.4-1+stereo3d13 ;;
    kpipewire:14) version=6.7.4-1+stereo3d14 ;;
    kpipewire:15) version=6.7.4-1+stereo3d15 ;;
    krdp:17) version=6.7.4-1+stereo3d17 ;;
    kpipewire:16) version=6.7.4-1+stereo3d16 ;;
    krdp:18) version=6.7.4-1+stereo3d18 ;;
    krdp:19) version=6.7.4-1+stereo3d19 ;;
    kpipewire:17) version=6.7.4-1+stereo3d17 ;;
    kpipewire:18) version=6.7.4-1+stereo3d18 ;;
    krdp:20) version=6.7.4-1+stereo3d20 ;;
    krdp:21) version=6.7.4-1+stereo3d21 ;;
    kpipewire:19) version=6.7.4-1+stereo3d19 ;;
    krdp:22) version=6.7.4-1+stereo3d22 ;;
    krdp:23) version=6.7.4-1+stereo3d23 ;;
    krdp:24) version=6.7.4-1+stereo3d24 ;;
    krdp:25) version=6.7.4-1+stereo3d25 ;;
    krdp:26) version=6.7.4-1+stereo3d26 ;;
    kpipewire:20) version=6.7.4-1+stereo3d20 ;;
    krdp:27) version=6.7.4-1+stereo3d27 ;;
    krdp:28) version=6.7.4-1+stereo3d28 ;;
    kpipewire:22) version=6.7.4-1+stereo3d22 ;;
    kpipewire:23) version=6.7.4-1+stereo3d23 ;;
    kpipewire:25) version=6.7.4-1+stereo3d25 ;;
    kpipewire:27) version=6.7.4-1+stereo3d27 ;;
    krdp:30) version=6.7.4-1+stereo3d30 ;;
    krdp:29) version=6.7.4-1+stereo3d29 ;;
    krdp:31) version=6.7.4-1+stereo3d31 ;;
    krdp:32) version=6.7.4-1+stereo3d32 ;;
    krdp:33) version=6.7.4-1+stereo3d33 ;;
    krdp:34) version=6.7.4-1+stereo3d34 ;;
    krdp:35) version=6.7.4-1+stereo3d35 ;;
    krdp:36) version=6.7.4-1+stereo3d36 ;;
    krdp:37) version=6.7.4-1+stereo3d37 ;;
    krdp:38) version=6.7.4-1+stereo3d38 ;;
    krdp:39) version=6.7.4-1+stereo3d39 ;;
    krdp:40) version=6.7.4-1+stereo3d40 ;;
    krdp:41) version=6.7.4-1+stereo3d41 ;;
    krdp:42) version=6.7.4-1+stereo3d42 ;;
    *) exit 2 ;;
esac
WORK=$(mkdir -p "$1" && cd "$1" && pwd)
SRC=$(realpath -e "$2")
PREV=$(realpath -e "$3")
REPO=$(realpath -e "$4")
ARCHIVE=$(realpath -e "$5")
EXTRA=$(realpath -e "$6")
SIBS=$(realpath -e "$7")
PSIBS=$(realpath -e "$8")
: "${SPARKY_BUILD_IMAGE:?an owned build image}" "${BUILD_NAME_PREFIX:?an owned container prefix}"
[ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 1; }
sparky_provenance_init "$SPARKY_BUILD_IMAGE"
sparky_build_user_init
sparky_build_serve docker run --pull=never --ulimit core=1 --name "${BUILD_NAME_PREFIX}-$SOURCE" --cpus 4 --platform linux/amd64 \
    "${SPARKY_PROV_ARGS[@]}" -e SPARKY_LC_MIN_FREE_GIB=1 -e DPKG_DEB_THREADS_MAX=4 -e SOURCE="$SOURCE" -e VERSION="$version" \
    -e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH=/work/link-scratch \
    --mount "type=bind,src=$ARCHIVE,dst=/archive,readonly" \
    --mount "type=bind,src=$SIBS,dst=/siblings.txt,readonly" --mount "type=bind,src=$PSIBS,dst=/previous-siblings.txt,readonly" \
    --mount "type=bind,src=$WORK,dst=/work" --mount "type=bind,src=$SRC,dst=/src,readonly" \
    --mount "type=bind,src=$EXTRA,dst=/extra,readonly" --mount "type=bind,src=$REPO,dst=/repo,readonly" \
    --mount "type=bind,src=$PREV,dst=/prev,readonly" --mount "type=bind,src=$HERE/../..,dst=/toolkit,readonly" \
    --mount "type=bind,src=$HERE,dst=/tools,readonly" \
    --mount type=bind,src=/usr/share/keyrings/deb-multimedia-keyring.pgp,dst=/usr/share/keyrings/deb-multimedia-keyring.pgp,readonly \
    --mount type=bind,src=/etc/ssl/certs/ca-certificates.crt,dst=/run/host-ca.crt,readonly \
    --mount "type=bind,src=$HERE/../../../tools/https-only-apt.sh,dst=/run/https-only-apt.sh,readonly" \
    "$SPARKY_BUILD_IMAGE" bash -c 'sh /run/https-only-apt.sh && bash /tools/build-in-container.sh >> /work/build.log 2>&1'
