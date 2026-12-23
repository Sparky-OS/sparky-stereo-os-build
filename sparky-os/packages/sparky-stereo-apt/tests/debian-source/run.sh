#!/bin/bash
# Queue row 705, the proof as a person meets it: every row in a fresh container of the old-state image (prepare.sh).
# Usage: run.sh [ROW...]   (no ROW: all of them; rows.sh names them)
# Environment: NEW (a folder with the sparky-stereo-apt .deb under test: the new build is green, the published one red),
#   REPO (the published tree, read-only), OLD_VERSION (the published sparky-stereo-apt in REPO), KEYS (a folder with
#   SparkyLinux's sparky-repo.asc), PREFIX (names of this run's image and containers), EVID (where the logs go),
#   DOCKER_HOST (the socket), HELPER (the https-only apt helper), IMAGE (a Debian testing amd64 image to start from).
# The old-state image is made once (PREFIX-old:OLD_VERSION) and kept; remove it by name when done.
set -u
T=$(cd "$(dirname "$0")" && pwd)
RECIPE=$(cd "$T/../.." && pwd)
SPARKY_OS=$(cd "$T/../../../.." && pwd)
: "${NEW:?} ${REPO:?} ${OLD_VERSION:?} ${KEYS:?} ${PREFIX:?} ${EVID:?} ${IMAGE:?}"
HELPER=${HELPER:-/K3D/partners/https-only-apt.sh}
CIDS=${CIDS:-/dev/null}
OLD=$PREFIX-old:$(printf %s "$OLD_VERSION" | tr "~+" "--")
mkdir -p "$EVID"
common=(--ulimit core=1 --cpus 2 --platform linux/amd64 --add-host repo.sparkyos.org:127.0.0.1
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$HELPER":/run/https-only-apt.sh:ro
	-v "$REPO":/repo:ro -v "$KEYS":/keys:ro -v "$T":/t:ro -v "$RECIPE":/recipe:ro -v "$SPARKY_OS/apt":/edition-apt:ro
	-v "$SPARKY_OS/iso-build/pack.sh":/pack.sh:ro)
gone() { docker inspect -f '{{.Id}}' "$1" >>"$CIDS" 2>/dev/null; docker rm "$1" >/dev/null 2>&1; }
if ! docker image inspect "$OLD" >/dev/null 2>&1; then
	echo "== making $OLD"
	docker run --pull=never --name "$PREFIX-prepare" "${common[@]}" -e OLD_VERSION="$OLD_VERSION" "$IMAGE" bash /t/prepare.sh >"$EVID/prepare.log" 2>&1
	rc=$?
	[ $rc = 0 ] && docker commit -c 'CMD ["bash"]' "$PREFIX-prepare" "$OLD" >/dev/null
	gone "$PREFIX-prepare"
	[ $rc = 0 ] || { tail -30 "$EVID/prepare.log"; exit 2; }
fi
ROWS=("$@")
[ ${#ROWS[@]} -gt 0 ] || mapfile -t ROWS < <(sed -n 's/^\([a-z0-9-]*\))  *# ROW.*/\1/p' "$T/rows.sh")
FAILS=0 old_image=$OLD
for row in "${ROWS[@]}"; do
	name=$PREFIX-$row
	docker run --pull=never --name "$name" "${common[@]}" -v "$NEW":/new:ro "$old_image" bash /t/rows.sh "$row" >"$EVID/$row.log" 2>&1
	rc=$?
	gone "$name"
	grep -E '^(PASS|FAIL) ' "$EVID/$row.log" | sed "s/^/$row: /"
	[ $rc = 0 ] || { echo "$row: exit $rc"; FAILS=$((FAILS + 1)); }
done
echo "rows failing: $FAILS of ${#ROWS[@]}"
[ "$FAILS" = 0 ]
