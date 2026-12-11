#!/bin/bash
# Build the AAC plugin from verified upstream source with native Lean Code.
# Usage: build.sh [PipeWire upstream version] [PipeWire version the plugin is built for]
# The plugin is pinned to the PipeWire it is built for, libspa-0.2-bluetooth (= that version), and its own version is
# that version without a trailing +lc1, then +aac2, then +lc1. The defaults name what ships: the edition's own PipeWire,
# UPSTREAM_VERSION and LC_VERSION of ../pipewire-stereo-61/versions.sh (1.6.12 and 1.6.12-1+stereo3d1+lc1, so the plugin
# is 1.6.12-1+stereo3d1+aac2+lc1). For Debian's PipeWire name both (build.sh 1.6.12 1.6.12-1 gives 1.6.12-1+aac2+lc1).
# PIPEWIRE_DIR: a PipeWire Debian's archive does not carry (the edition's own) comes from a folder holding its .dsc with
#   the files it names and its binary packages, as its build or its stage leaves them: the .dsc's checksums are verified,
#   and its amd64 and all packages are the link gate's siblings, because the plugin's exact Depends names them. Without
#   PIPEWIRE_DIR the source comes from Debian's archive and dscverify checks it against Debian's keyring; the edition's
#   own version without PIPEWIRE_DIR stops here.
# SPARKY_EDITION_REPO (needed when the gate's sources.json names the edition's tree, file:/repo, as the archive folder of
# PipeWire's own build does): the edition's published tree, mounted read only at /repo. Since PipeWire +stereo3d5 the
# amd64 libspa-0.2-modules links the edition's FFmpeg, which only that tree carries, and the codec's exact Depends brings
# libspa-0.2-modules into the closure the gate installs.
# SPARKY_BUILD_IMAGE (default debian:testing, amd64) is the build container's image, as in ../pipewire-stereo-61 (a lane
# names its own tag of the same image); SPARKY_BUILD_CONTAINER names the build container (a lane gives its own prefix);
# SPARKY_CONTAINER_IDS (optional) is a file that receives the container's full ID before it is removed.
# SPARKY_LC_ARCHIVE_DIR (required) is the link gate's folder, mounted at /archive: sources.json naming Debian forky's main
# and non-free and deb-multimedia's forky main and non-free, with the public keyrings it names (sparky-os/lean/archive.md),
# among them deb-multimedia-keyring.pgp: the plugin links the edition's FDK AAC, deb-multimedia's libfdk-aac2, as the
# published 1.6.9-2+aac2+lc1 did (Depends libfdk-aac2 (>= 1:3.0.0)), never Debian's libfdk-aac2t64 beside it. SPARKY_LC_PREVIOUS_DIR
# (optional) holds the predecessor .deb, so the gate checks that the new plugin resolves its libraries as that one did.
# When the predecessor's exact libspa version is gone from the live archive (Debian has moved PipeWire, or the
# predecessor is pinned to Debian's PipeWire and the new plugin to the edition's), the gate cannot solve it here: leave
# SPARKY_LC_PREVIOUS_DIR unset and compare afterwards with lean.release check-link's dated view
# (--previous-archive-config, --previous-published-at; sparky-os/lean/archive.md, "A dated view for an archive transition").
# Workstation paths come from the local configuration: sparky-os/config/build.conf.example.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/../../repo/build-provenance.sh"
# the edition's PipeWire versions, written once in its own recipe
EDITION_PIPEWIRE=$(. "$HERE/../pipewire-stereo-61/versions.sh" && printf '%s %s' "$UPSTREAM_VERSION" "$LC_VERSION")
PWV=${1:-${EDITION_PIPEWIRE% *}}
DEBV=${2:-${EDITION_PIPEWIRE#* }}
CODECV=${DEBV%+lc1}+aac2
OUT=${OUT:-${SPARKY_SCRATCH:?}/bt-aac}
: "${SPARKY_LC_ARCHIVE_DIR:?the folder of the link gate (sources.json and its keyrings); see sparky-os/lean/archive.md}"
ARCHIVE=$(cd "$SPARKY_LC_ARCHIVE_DIR" && pwd)
for need in sources.json deb-multimedia-keyring.pgp; do
    [ -f "$ARCHIVE/$need" ] || { echo "$ARCHIVE has no $need" >&2; exit 2; }
done
[[ $PWV =~ ^[0-9][0-9.]+$ && $DEBV == "$PWV"-* && $DEBV =~ ^[0-9A-Za-z.+~:-]+$ ]] ||
    { echo "Expected matching upstream and PipeWire versions" >&2; exit 2; }
PREV_ARGS=()
if [ -n "${SPARKY_LC_PREVIOUS_DIR:-}" ]; then
    PREV_ARGS=(--mount "type=bind,src=$(cd "$SPARKY_LC_PREVIOUS_DIR" && pwd),dst=/prev,readonly" -e SPARKY_LC_PREVIOUS_DIR=/prev)
fi
EDITION_ARGS=()
if [ -n "${SPARKY_EDITION_REPO:-}" ]; then
    EDITION_ARGS=(--mount "type=bind,src=$(cd "$SPARKY_EDITION_REPO" && pwd -P),dst=/repo,readonly")
elif grep -q '"file:/repo"' "$ARCHIVE/sources.json"; then
    echo "$ARCHIVE/sources.json names the edition's tree (file:/repo): name it in SPARKY_EDITION_REPO" >&2
    exit 2
fi
PIPEWIRE_ARGS=()
if [ -n "${PIPEWIRE_DIR:-}" ]; then
    PIPEWIRE_DIR=$(cd "$PIPEWIRE_DIR" && pwd)
    for need in "pipewire_${DEBV#*:}.dsc" "libspa-0.2-bluetooth_${DEBV#*:}_amd64.deb"; do
        [ -f "$PIPEWIRE_DIR/$need" ] || { echo "$PIPEWIRE_DIR has no $need" >&2; exit 2; }
    done
    PIPEWIRE_ARGS=(--mount "type=bind,src=$PIPEWIRE_DIR,dst=/pipewire,readonly" -e PIPEWIRE_DIR=/pipewire)
elif [ "$DEBV" = "${EDITION_PIPEWIRE#* }" ]; then
    echo "PipeWire $DEBV is the edition's own: name its build or stage folder in PIPEWIRE_DIR" >&2
    exit 2
fi
mkdir -p "$OUT"
OUT=$(realpath "$OUT")
[ ! -e "$OUT/pipewire-bluez5-codec-aac_${CODECV#*:}+lc1_amd64.deb" ] ||
    { echo "Use a fresh output directory; this version already exists" >&2; exit 2; }
IMAGE=${SPARKY_BUILD_IMAGE:-debian:testing}
sparky_provenance_init "$IMAGE"
name=${SPARKY_BUILD_CONTAINER:-pipewire-bluez5-codec-aac-$$}
status=0
docker run --name "$name" --pull=never --ulimit core=1 --cpus "${CPUS:-4}" \
    --security-opt seccomp=unconfined --security-opt apparmor=unconfined --security-opt systempaths=unconfined \
    "${SPARKY_PROV_ARGS[@]}" "${PREV_ARGS[@]}" "${PIPEWIRE_ARGS[@]}" "${EDITION_ARGS[@]}" \
    -e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH=/work/link-scratch \
    --mount "type=bind,src=$ARCHIVE,dst=/archive,readonly" --mount "type=bind,src=$OUT,dst=/out" \
    --mount "type=bind,src=$HERE,dst=/recipe,readonly" --mount "type=bind,src=$HERE/../..,dst=/toolkit,readonly" \
    --mount type=bind,src=/etc/ssl/certs/ca-certificates.crt,dst=/run/host-ca.crt,readonly \
    --mount "type=bind,src=$HERE/../../../tools/https-only-apt.sh,dst=/run/https-only-apt.sh,readonly" \
    -e PWV="$PWV" -e DEBV="$DEBV" -e CODECV="$CODECV" -e HOSTID="$(id -u):$(id -g)" \
    "$IMAGE" bash -c 'sh /run/https-only-apt.sh && bash /recipe/build-in-container.sh' || status=$?
[ -z "${SPARKY_CONTAINER_IDS:-}" ] || docker inspect --format '{{.Id}} {{.Name}}' "$name" >>"$SPARKY_CONTAINER_IDS"
docker rm "$name" >/dev/null
[ "$status" = 0 ] || { echo "the build failed (exit $status)" >&2; exit 1; }
echo "pipewire-bluez5-codec-aac $CODECV+lc1, Depends libspa-0.2-bluetooth (= $DEBV): $OUT"
