#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/11. Copyright 2026 under the GNU GPL3 License.
# Sparky Stereo OS, queue row 692: dreamchess 0.3.0-3+stereo3d1+lc1, Debian testing's source with the three patches of
# patches/ (upstream's picking framebuffer at the window's size; the interface's text as UTF-8 with the glyphs of the
# edition's sentences; the board in stereo, fitted to the person's depth limits), built through Lean Code.
# Usage: build.sh WORK SOURCE_DIR REPO_DIR ARCHIVE_DIR PREVIOUS_SIBLINGS_FILE SIBLINGS_FILE
#   SOURCE_DIR: from prepare-source.sh (source.sha256); REPO_DIR: the published edition (its libstereo-declare-dev);
#   ARCHIVE_DIR: sources.json for the Lean Code link gate (lean/archive.md) and the keyrings it names;
#   PREVIOUS_SIBLINGS_FILE, SIBLINGS_FILE: the edition's packages the gate may take, as /repo paths.
# Environment: DOCKER_HOST, SPARKY_BUILD_IMAGE (a Debian testing image with bubblewrap), BUILD_NAME_PREFIX,
#   DMO_KEYRING (deb-multimedia's keyring; default /usr/share/keyrings/deb-multimedia-keyring.pgp), BUILD_CPUS (default 4).
# The recipe's date is its last commit (build-provenance.sh); at most four threads.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/../../repo/build-provenance.sh"
WORK=$(mkdir -p "$1" && cd "$1" && pwd)
SRC=$(realpath "$2")
REPO=$(realpath "$3")
ARCHIVE=$(realpath "$4")
PREVSIBS=$(realpath "$5")
SIBS=$(realpath "$6")
DMO_KEYRING=${DMO_KEYRING:-/usr/share/keyrings/deb-multimedia-keyring.pgp}
: "${SPARKY_BUILD_IMAGE:?an owned build image}" "${BUILD_NAME_PREFIX:?an owned container prefix}"
[ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 1; }
(cd "$SRC" && sha256sum --check --quiet "$HERE/source.sha256")
sparky_provenance_init "$SPARKY_BUILD_IMAGE"
docker run --pull=never --ulimit core=1 --name "${BUILD_NAME_PREFIX}-dreamchess" --cpus "${BUILD_CPUS:-4}" --platform linux/amd64 \
    --security-opt seccomp=unconfined --security-opt apparmor=unconfined --security-opt systempaths=unconfined \
    "${SPARKY_PROV_ARGS[@]}" -e SPARKY_LC_MIN_FREE_GIB=1 -e DPKG_DEB_THREADS_MAX="${BUILD_CPUS:-4}" -e JOBS="${BUILD_CPUS:-4}" \
    -e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH=/work/link-scratch \
    -e SPARKY_LC_PREVIOUS_SIBLINGS_FILE=/previous-siblings.txt -e SPARKY_LC_SIBLINGS_FILE=/siblings.txt \
    --mount "type=bind,src=$ARCHIVE,dst=/archive,readonly" \
    --mount "type=bind,src=$PREVSIBS,dst=/previous-siblings.txt,readonly" \
    --mount "type=bind,src=$SIBS,dst=/siblings.txt,readonly" \
    --mount "type=bind,src=$WORK,dst=/work" --mount "type=bind,src=$SRC,dst=/src,readonly" \
    --mount "type=bind,src=$REPO,dst=/repo,readonly" \
    --mount "type=bind,src=$HERE/../..,dst=/toolkit,readonly" --mount "type=bind,src=$HERE,dst=/tools,readonly" \
    --mount "type=bind,src=$DMO_KEYRING,dst=/usr/share/keyrings/deb-multimedia-keyring.pgp,readonly" \
    --mount type=bind,src=/etc/ssl/certs/ca-certificates.crt,dst=/run/host-ca.crt,readonly \
    --mount "type=bind,src=$HERE/../../../tools/https-only-apt.sh,dst=/run/https-only-apt.sh,readonly" \
    "$SPARKY_BUILD_IMAGE" bash -c 'sh /run/https-only-apt.sh && bash /tools/build-in-container.sh >> /work/build.log 2>&1'
