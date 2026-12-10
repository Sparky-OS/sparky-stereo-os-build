#!/bin/bash
# Sparky Stereo OS: rebuilds a published +lc1 source package with the edition's translation patch added to its series.
# Created by Daniel Ramos (Capitain Jack) 2026/11/04
# Copyright 2026 under the GNU GPL3 License
# The edition's translated strings live in sparky-os/translations/*.po.patch and reach a person only through a package whose
# debian/patches/series names the patch (dpkg-source(1): the series "lists all patches that have to be applied"; a patch no
# series names never ships). Six of them were never named by any build (ORDER 391). This is the build that names one:
# the published source back to its plain form (sparky-os/repo/plain-from-lc.py), the patch last in the series, one changelog
# entry (entries/NAME_VERSION.txt), the Lean Code source (lean.debian_prepare), then the build with the link and start gate.
# No code, default or dependency changes. Candidates stay in WORK/lc.
# Usage: build.sh WORK SOURCE_DIR DSC PREVIOUS_DIR ENTRY PATCH [PLAIN_OPTION]
#   SOURCE_DIR: the folder holding the published +lc1 .dsc and every file it names; DSC: that .dsc's file name; its checksum
#   comes from SHA256SUMS in SOURCE_DIR when that lists it, else from the signed tree's Sources; PREVIOUS_DIR: the earlier
#   +lc1 .deb files, for the link gate's predecessor; ENTRY: the changelog entry; PATCH: the file name in sparky-os/translations,
#   or - for none (a CODE_PATCH whose strings are in its own files, such as a KDE Connect plugin's JSON);
#   PLAIN_OPTION: as plain-from-lc.py documents.
# Optional environment: SPARKY_CONTAINER_NAME and SPARKY_CONTAINER_CIDFILE (docker run --name and --cidfile), CODE_PATCH (paths under sparky-os separated by spaces, the code half, put before the translations in the series),
#   CONTAINER_IDS (a file: the build container is then named PREFIX-catalogue-PID, kept until it ends and its full ID
#   appended there, for a lane's crash check; not together with SPARKY_CONTAINER_NAME),
#   CONTROL_PACKAGE, CONTROL_FIELD (Depends or Recommends) and CONTROL_ADD (a package added first to that field of that binary
#   package: the dependency the code half needs).
#   INSTALL_PACKAGE and INSTALL_ADD (dh_install lines separated by ";", appended to that binary package's
#   debian/PACKAGE.install: a file of the code half that only the packaging can place, such as an entry under /etc/skel).
#   BUILD_DEPENDS_ADD (build dependencies added to the source, separated by ","), ARCH_PACKAGE and ARCH_SET (any: that binary
#   package becomes architecture dependent, with ${shlibs:Depends}): a code half that compiles in a package that did not.
#   SIBLINGS_DIR (a folder of edition .deb files that the code half's dependency needs and no archive of the link gate
#   carries yet, such as a package of the same round: mounted at /siblings and given to the gate as its siblings).
# Settings: SPARKY_PUBLISHED_TREE (the signed published tree, read only), SPARKY_LC_ARCHIVE_DIR (mounted at /archive:
#   sources.json and the public keyrings it names; see sparky-os/lean/archive.md), SPARKY_BUILD_IMAGE (a debian:testing image
#   with build-essential, devscripts and python3).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/../../repo/build-provenance.sh"
: "${SPARKY_PUBLISHED_TREE:?the signed published tree, read only}"
: "${SPARKY_LC_ARCHIVE_DIR:?the folder of the link gate, mounted at /archive}"
: "${SPARKY_BUILD_IMAGE:?a debian:testing build image}"
[ $# -ge 6 ] || { sed -n '/^# Usage/,/^# Settings/p' "$0" | sed 's/^# \?//' >&2; exit 2; }
WORK=$(mkdir -p "$1" && cd "$1" && pwd)
SRC=$(cd "$2" && pwd)
DSC=$3
PREV=$(cd "$4" && pwd)
ENTRY=$(cd "$(dirname "$5")" && pwd)/$(basename "$5")
PATCH=$6
PLAIN_OPTIONS=${7:-}
# "-": no translation patch (a code half whose strings live in its own files, such as a plugin's JSON); then
# CODE_PATCH must name the code half
if [ "$PATCH" = - ]; then
	[ -n "${CODE_PATCH:-}" ] || { echo "PATCH - needs CODE_PATCH (nothing would be built)" >&2; exit 1; }
else
	[ -f "$HERE/../../translations/$PATCH" ] || { echo "no sparky-os/translations/$PATCH" >&2; exit 1; }
fi
[ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 1; }
python3 - "$SPARKY_PUBLISHED_TREE" "$SRC" "$DSC" >"$WORK/dsc.sha256" <<'PY'
import sys
from pathlib import Path
tree, src, dsc = sys.argv[1:]
sums = Path(src) / 'SHA256SUMS'
if sums.is_file():
    for line in sums.read_text().splitlines():
        parts = line.split()
        if len(parts) == 2 and parts[1].lstrip('*') == dsc:
            print(parts[0])
            sys.exit(0)
text = (Path(tree) / 'dists/mashtabba/main/source/Sources').read_text()
for stanza in text.split('\n\n'):
    for line in stanza.split('Checksums-Sha256:\n', 1)[-1].splitlines():
        parts = line.split()
        if line.startswith(' ') and len(parts) == 3 and parts[2] == dsc:
            print(parts[0])
            sys.exit(0)
sys.exit('not in SHA256SUMS or the published Sources: ' + dsc)
PY
DSC_SHA256=$(cat "$WORK/dsc.sha256")
sparky_provenance_init "$SPARKY_BUILD_IMAGE"
# A caller that must name its containers (a lane's prefix) or keep their ids (a crash told as its own after removal)
# sets SPARKY_CONTAINER_NAME and SPARKY_CONTAINER_CIDFILE (a file that must not exist yet), or CONTAINER_IDS with PREFIX.
NAMING=()
[ -z "${SIBLINGS_DIR:-}" ] || NAMING+=(-v "$(cd "$SIBLINGS_DIR" && pwd)":/siblings:ro)
[ -z "${SPARKY_CONTAINER_NAME:-}" ] || NAMING+=(--name "$SPARKY_CONTAINER_NAME")
[ -z "${SPARKY_CONTAINER_CIDFILE:-}" ] || NAMING+=(--cidfile "$SPARKY_CONTAINER_CIDFILE")
keep=(--rm)
status=0
if [ -n "${CONTAINER_IDS:-}" ]; then
	[ -z "${SPARKY_CONTAINER_NAME:-}" ] || { echo "CONTAINER_IDS and SPARKY_CONTAINER_NAME both name the container: set one of them" >&2; exit 2; }
	CNAME=${PREFIX:-sparky}-catalogue-$$
	keep=(--name "$CNAME")
	( for _ in $(seq 1 60); do id=$(docker inspect -f '{{.Id}}' "$CNAME" 2>/dev/null) && { echo "$id" >>"$CONTAINER_IDS"; exit 0; }; sleep 1; done ) &
fi
docker run --ulimit core=1 "${keep[@]}" --cpus 4 --platform linux/amd64 "${NAMING[@]}" "${SPARKY_PROV_ARGS[@]}" \
	--security-opt seccomp=unconfined --security-opt apparmor=unconfined --security-opt systempaths=unconfined \
	-e DSC="$DSC" -e DSC_SHA256="$DSC_SHA256" -e PLAIN_OPTIONS="$PLAIN_OPTIONS" -e PATCH="$PATCH" -e CODE_PATCH="${CODE_PATCH:-}" -e CONTROL_PACKAGE="${CONTROL_PACKAGE:-}" -e CONTROL_FIELD="${CONTROL_FIELD:-}" -e CONTROL_ADD="${CONTROL_ADD:-}" -e INSTALL_PACKAGE="${INSTALL_PACKAGE:-}" -e INSTALL_ADD="${INSTALL_ADD:-}" \
	-e BUILD_DEPENDS_ADD="${BUILD_DEPENDS_ADD:-}" -e ARCH_PACKAGE="${ARCH_PACKAGE:-}" -e ARCH_SET="${ARCH_SET:-}" \
	-e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH=/work/link-scratch \
	-v "$SPARKY_LC_ARCHIVE_DIR":/archive:ro -v "$SPARKY_PUBLISHED_TREE":/repo:ro \
	-v "$WORK":/work -v "$SRC":/src:ro -v "$PREV":/prev:ro -v "$ENTRY":/entry:ro \
	-v "$HERE/../..":/toolkit:ro -v "$HERE":/tools:ro \
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$HERE/../../../tools/https-only-apt.sh":/run/https-only-apt.sh:ro \
	"$SPARKY_BUILD_IMAGE" bash -c 'sh /run/https-only-apt.sh && bash /tools/build-in-container.sh > /work/container.log 2>&1' || status=$?
if [ -n "${CONTAINER_IDS:-}" ]; then
	wait
	docker rm "$CNAME" >/dev/null
fi
exit "${status:-0}"
