#!/bin/bash
# Sparky Stereo OS: builds plasma-union 6.8.80~git20261022.2163195c-0+stereo3d2+lc1 (kde-style-union) from Union master
# 2163195c with Debian's plasma-union packaging and the depth commits, through Lean Code.
# Created by Daniel Ramos (Capitain Jack) 2026/10/23
# Copyright 2026 under the GNU GPL3 License
# The orig tarball is made from the upstream commit (dated by the commit), Debian's packaging (debian-salsa, Salsa
# qt-kde-team/kde/plasma-union 1576d67, 6.7.4-2) gets the changelog entry and the patches, then the Lean Code source,
# then the build with its tests and the link and start gate. Candidates stay in WORK.
# Usage: build.sh WORK PREVIOUS_DIR CLONE [STAGED]   (PREVIOUS_DIR: earlier builds for the link gate, empty for the first
#   one; CLONE: a clone of Union holding 2163195c; STAGED: a folder with the libstereo-declare1 and libstereo-declare-dev
#   1.10.0 or later .deb files when they are not in the local repository yet)
# UNION_CONTROL=1 builds the same source without the depth patches, as 6.8.80~git20261022.2163195c-0+control1, for the
#   proof rig's 2D and negative controls only; it is never published.
# Since +stereo3d2 SPARKY_REPO_DIR is the edition's tree as published (dists/mashtabba/main), and the Lean Code link and
# start gate runs in the build: its archive list is this folder's gate-sources.json (Debian testing, deb-multimedia, the
# edition's tree as file:/repo) with the public keyrings copied into WORK/archive, unless SPARKY_LC_ARCHIVE_DIR names one.
# Workstation paths come from the local configuration: sparky-os/config/build.conf.example.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/../../repo/build-provenance.sh"
. "$HERE/../../config/local-config.sh"
sparky_need SPARKY_REPO_DIR
WORK=$(mkdir -p "$1" && cd "$1" && pwd)
PREV=$(cd "$2" && pwd)
CLONE=$(cd "$3" && pwd)
STAGED=()
[ -n "${4:-}" ] && STAGED=(-v "$(cd "$4" && pwd)":/staged:ro)
[ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 1; }
if [ -z "${SPARKY_LC_ARCHIVE_DIR:-}" ]; then
	SPARKY_LC_ARCHIVE_DIR=$WORK/archive
	mkdir -p "$SPARKY_LC_ARCHIVE_DIR"
	cp "$HERE/gate-sources.json" "$SPARKY_LC_ARCHIVE_DIR/sources.json"
	cp /usr/share/keyrings/debian-archive-keyring.pgp /usr/share/keyrings/deb-multimedia-keyring.pgp "$SPARKY_LC_ARCHIVE_DIR/"
	cp "$SPARKY_REPO_DIR/sparky-stereo-repo.asc" "$SPARKY_LC_ARCHIVE_DIR/"
fi
sparky_provenance_init sparky-lc-migration:20261020
# the gate's bubblewrap needs the container unconfined, as every recipe with the gate inside its build (plasma-keyboard)
docker run --ulimit core=1 "${SPARKY_PROV_ARGS[@]}" --rm --cpus 4 --platform linux/amd64 -e UNION_CONTROL="${UNION_CONTROL:-}" -v "$WORK":/work -v "$CLONE":/fork:ro \
	--security-opt seccomp=unconfined --security-opt apparmor=unconfined --security-opt systempaths=unconfined \
	-e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH=/work/link-scratch -v "$SPARKY_LC_ARCHIVE_DIR":/archive:ro \
	-v "$SPARKY_REPO_DIR":/repo:ro -v "$PREV":/prev:ro "${STAGED[@]}" -v "$HERE/../..":/toolkit:ro -v "$HERE":/tools:ro \
	-v /usr/share/keyrings/deb-multimedia-keyring.pgp:/usr/share/keyrings/deb-multimedia-keyring.pgp:ro \
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$HERE/../../../tools/https-only-apt.sh":/run/https-only-apt.sh:ro \
	sparky-lc-migration:20261020 bash -c 'sh /run/https-only-apt.sh && bash /tools/build-in-container.sh > /work/build.log 2>&1'
