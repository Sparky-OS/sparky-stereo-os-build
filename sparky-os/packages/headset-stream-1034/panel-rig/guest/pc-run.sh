#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# The runtime wrapper receives NAME followed by docker run arguments. It sets
# resource limits, mounts panel-rig at /scripts, records the ID and cleans up.
set -euo pipefail
: "${RUNNER:?runtime wrapper}" "${GUEST:?disposable API 28 container}" "${WORK:?guest workspace}" "${KW_IMAGE:?rig image}"
test "$(timeout 8 docker inspect -f '{{.HostConfig.NetworkMode}}' "$GUEST")" = none
case "$1" in
    28) mkdir -p "$WORK/empty"; trial=$WORK/empty;;
    30) trial=${BIN:?KRdp binary directory};;
    stranger|session|sleep) trial=${FAULT_BIN:?disposable test binaries};;
    *) exit 2;;
esac
args=(--network "container:$GUEST" --cap-add NET_ADMIN --tmpfs /tmp:rw,exec,mode=1777
      -v "$WORK:/guest:ro" -v "$trial:/trial:ro" -e RIG_FAILURE="$1" -e KW="$2")
if [[ $1 == stranger ]];then
    args+=(--tmpfs /run/log --tmpfs /run/systemd -e PROBES=3)
    entry=stranger.sh
else
    : "${NODE:?render node}" "${FIXTURES:?receiver directory}" "${RIG:?Flat Headset Rig directory}" "${SDK:?Android SDK}"
    args+=(--device "$NODE" --group-add "${RENDER_GID:-$(stat -c %g "$NODE")}" -e RENDER_GID -e FH_RIG_RENDER_NODE="$NODE"
           -v "$FIXTURES:/fixtures:ro" -v "$RIG:/rig:ro" -v "$SDK:/sdk:ro")
    entry=guest-launch6.sh
fi
export RIG_SCRIPTS=$(cd "$(dirname "$0")/.." && pwd)
deadline=60 bash "$RUNNER" "mobile-$1-$2-$3" "${args[@]}" "$KW_IMAGE" bash "/scripts/guest/$entry"
