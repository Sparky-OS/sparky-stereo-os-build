#!/bin/bash
# Sparky Stereo OS: builds sparky-chrooter 0.1.20+stereo3d2+lc1 from SparkyLinux's published 0.1.20 and its pinned commit (queue row 890).
# Created by Daniel Ramos (Capitain Jack) 2026/12/18
# Copyright 2026 under the GNU GPL3 License
# The shape of the other carried SparkyLinux tools (packages/sparky-about: upstream.json, make-orig.sh, the source built once from
# the verified inputs) with calamares' patches/ folder. SparkyLinux's source package for this tool installs nothing, so the
# published .deb is the pinned input (see build-tool.py).
# Usage: build.sh OUT INPUTS     (OUT an empty folder; INPUTS the folder make-orig.sh filled, never in git)
# Needs SPARKY_LC_ARCHIVE_DIR (the folder of the link gate, mounted at /archive: sources.json and the keyrings it names, sparky-os/lean/archive.md)
# and an image with the build tools: IMAGE (default sparky-lc-migration:20261020; a lane builds its own from debian:testing with
# build-essential, debhelper, devscripts, dpkg-dev, fakeroot, python3, python3-yaml, bubblewrap, nodejs, node-acorn, perl, gcc, patch).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
TREE=$(cd "$HERE/../../.." && pwd)
. "$HERE/../../repo/build-provenance.sh"
: "${SPARKY_LC_ARCHIVE_DIR:?the folder of the link gate, mounted at /archive: sources.json and the public keyrings it names; see sparky-os/lean/archive.md}"
[ $# -eq 2 ] || { sed -n '/^# Usage/,/^# and an image/p' "$0" | sed 's/^# \?//' >&2; exit 2; }
OUT=$(mkdir -p "$1" && cd "$1" && pwd)
INPUTS=$(cd "$2" && pwd)
IMG=${IMAGE:-sparky-lc-migration:20261020}
[ -z "$(ls -A "$OUT")" ] || { echo "$OUT is not empty" >&2; exit 1; }
sparky_provenance_init "$IMG"
sparky_build_user_init
sparky_build_serve docker run --ulimit core=1 --rm --name "${SPARKY_CONTAINER_PREFIX:+$SPARKY_CONTAINER_PREFIX-}sparky-chrooter-build" --cpus "${CPUS:-4}" --platform linux/amd64 \
	"${SPARKY_PROV_ARGS[@]}" -e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH=/scratch/link -e OWNER="$(id -u):$(id -g)" \
	-v "$SPARKY_LC_ARCHIVE_DIR":/archive:ro -v "$OUT":/out -v "$INPUTS":/inputs:ro -v "$TREE":/tree:ro \
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$HERE/../../../tools/https-only-apt.sh":/run/https-only-apt.sh:ro \
	"$IMG" bash -c '
	set -euo pipefail
	trap "chown -R $OWNER /out" EXIT
	sh /run/https-only-apt.sh
	getent passwd 1000 >/dev/null || useradd --uid 1000 --create-home builder
	mkdir -p /scratch/link && chown -R 1000:1000 /scratch /out
	git config --system --add safe.directory /tree
	cd /tree/sparky-os && PYTHONPATH=/tree/sparky-os bash /run/as-build-user.sh 1000 python3 packages/sparky-chrooter/build-tool.py packages/sparky-chrooter /out /inputs > /out/build.log 2>&1' ||
	{ echo "the build failed: $OUT/build.log" >&2; exit 1; }
ls "$OUT"/*.deb
