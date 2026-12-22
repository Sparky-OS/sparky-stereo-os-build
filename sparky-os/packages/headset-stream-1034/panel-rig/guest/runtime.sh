#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Disposable test runtime. Only a dedicated Docker socket and a fresh prefix.
set -euo pipefail
: "${DOCKER_HOST:?test daemon}" "${PREFIX:?unique prefix}" "${RESULTS:?records directory}" "${RIG_SCRIPTS:?panel-rig}"
name=$PREFIX-${1:?}
shift
[[ $name =~ ^[a-z0-9-]+$ ]]
mkdir -p "$RESULTS"
printf '%s start %s\n' "$name" "$(date -u +%FT%TZ)" >>"$RESULTS/runs"
id=$(timeout 20 docker create --name "$name" --pull=never --ulimit core=1 --cpus 4 -v "$RIG_SCRIPTS:/scripts:ro" "$@")
trap 'timeout 20 docker stop -t 4 "$id" >/dev/null && timeout 10 docker rm "$id" >/dev/null; printf "%s end %s\n" "$name" "$(date -u +%FT%TZ)" >>"$RESULTS/runs"' EXIT
echo "$id" >>"$RESULTS/ids"
timeout "${deadline:-60}" docker start -a "$id"
test "$(timeout 5 docker inspect --format '{{.State.ExitCode}}' "$id")" = 0
