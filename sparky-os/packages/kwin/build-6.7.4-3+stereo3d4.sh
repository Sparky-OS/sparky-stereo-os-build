#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
# Offline with build dependencies installed. See README.md for the archive layout.
# build-6.7.4-3+stereo3d4.sh WORK OUT ROUND ARCHIVE PREVIOUS: the source prepare-source-6.7.4-3+stereo3d4.sh made, built against the published round; PREVIOUS
# holds the binaries of 6.7.4-3+stereo3d1, the family the link and start gate compares with.
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
. "$here/../../repo/build-provenance.sh"
work=$(mkdir -p "${1:?work directory}" && realpath "$1")
src=$(realpath -e "${2:?prepared source}")
round=$(realpath -e "${3:?published tree}")
archive=$(realpath -e "${4:?offline archive}")
previous=$(realpath -e "${5:?the published +stereo3d1 binaries, the previous family}")
: "${SPARKY_BUILD_IMAGE:?owned build image}" "${BUILD_NAME_PREFIX:?owned prefix}"
[[ -s $archive/sources.json && -d $round/pool/main/k/kwin && -f $previous/libkwin6_6.7.4-3+stereo3d1+lc1_amd64.deb ]]
if [[ ${SPARKY_PKG_RESUME:-0} == 1 ]]; then
    [[ -f $work/lc/source-closure.sha256 && -d $work/lc/source/obj-x86_64-linux-gnu ]]
    if compgen -G "$work/lc/*.deb" >/dev/null; then
        echo "Move the previous packages out of $work/lc before resuming." >&2
        exit 1
    fi
elif [[ -n $(ls -A "$work") ]]; then
    echo "$work is not empty" >&2
    exit 1
fi
export SPARKY_PROVENANCE_REQUIRED=1
sparky_provenance_init "$SPARKY_BUILD_IMAGE" "$here"
docker run --pull=never --ulimit core=1 -e container=docker --network none --platform linux/amd64 --cpus 4 \
    --name "${BUILD_NAME_PREFIX}-kwin" --user 1000:1000 --init \
    "${SPARKY_OPEN_ARGS[@]}" \
    "${SPARKY_PROV_ARGS[@]}" -e SPARKY_LC_MIN_FREE_GIB=1 -e DPKG_DEB_THREADS_MAX=4 \
    -e SPARKY_KWIN_RESUME="${SPARKY_PKG_RESUME:-0}" \
    -e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH=/work/link-scratch \
    -e SPARKY_LC_PREVIOUS_DIR=/previous \
    --mount "type=bind,src=$archive,dst=/archive,readonly" \
    --mount "type=bind,src=$work,dst=/work" --mount "type=bind,src=$src,dst=/src,readonly" \
    --mount "type=bind,src=$round,dst=/round,readonly" --mount "type=bind,src=$previous,dst=/previous,readonly" --mount "type=bind,src=$here/../..,dst=/toolkit,readonly" \
    --mount type=bind,src=/etc/ssl/certs/ca-certificates.crt,dst=/run/host-ca.crt,readonly \
    --mount "type=bind,src=$here/../../../tools/https-only-apt.sh,dst=/run/https-only-apt.sh,readonly" \
    "$SPARKY_BUILD_IMAGE" bash /toolkit/packages/kwin/build-in-container-6.7.4-3+stereo3d4.sh
