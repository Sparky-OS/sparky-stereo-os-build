#!/bin/bash
# Row 1016: the catalogue-rebuilds recipe (sparky-os/packages/catalogue-rebuilds/build.sh) with its inner script run in
# the build guest instead of a container with seccomp, AppArmor and the system paths unconfined (this lane's brief
# forbids those; skill lean-code says the gate's bubblewrap needs them in Docker). Everything else is build.sh's: the
# same arguments, the same optional environment (CODE_PATCH, CONTROL_PACKAGE, CONTROL_FIELD, CONTROL_ADD, SIBLINGS_DIR),
# the same settings (SPARKY_PUBLISHED_TREE, SPARKY_LC_ARCHIVE_DIR, SPARKY_BUILD_IMAGE), the .dsc's checksum from
# SHA256SUMS or the published Sources, the provenance of build-provenance.sh, and build-in-container.sh unchanged.
# usage: catalogue-in-guest.sh WORK SOURCE_DIR DSC PREVIOUS_DIR ENTRY PATCH [PLAIN_OPTION]
# The QEMU container (${PREFIX}-catguest) is confined: the lane's user, /dev/kvm only, 4 CPUs, Docker's default network
# (QEMU's user networking reaches apt and the gate's public archives through it).
set -euo pipefail
: "${DOCKER_HOST:?the Docker socket to use}"; export DOCKER_HOST
PREFIX=${PREFIX:-recipeguest}
CONTAINER_IDS=${CONTAINER_IDS:-/dev/null}
T=$(cd "$(dirname "$0")/../.." && pwd)
HERE=$T/sparky-os/packages/catalogue-rebuilds
S=${SCRATCH:?a scratch folder holding buildguest/}
BG=$S/buildguest
. "$T/sparky-os/repo/build-provenance.sh"
: "${SPARKY_PUBLISHED_TREE:?the signed published tree, read only}"
: "${SPARKY_LC_ARCHIVE_DIR:?the folder of the link gate, mounted at /archive}"
: "${SPARKY_BUILD_IMAGE:?the image the root of the build guest was made from}"
[ $# -ge 6 ] || { sed -n '/^# usage/p' "$0" >&2; exit 2; }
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
# build.sh's checksum step, verbatim in effect: SHA256SUMS in SOURCE_DIR, else the published Sources
DSC_SHA256=$(awk -v d="$DSC" '{n=$2; sub(/^\*/, "", n)} NF == 2 && n == d {print $1; exit}' "$SRC/SHA256SUMS" 2>/dev/null || true)
if [ -z "$DSC_SHA256" ]; then
	DSC_SHA256=$(python3 - "$SPARKY_PUBLISHED_TREE" "$DSC" <<'PY'
import sys
from pathlib import Path
tree, dsc = sys.argv[1:]
text = (Path(tree) / 'dists/mashtabba/main/source/Sources').read_text()
for stanza in text.split('\n\n'):
    for line in stanza.split('Checksums-Sha256:\n', 1)[-1].splitlines():
        parts = line.split()
        if line.startswith(' ') and len(parts) == 3 and parts[2] == dsc:
            print(parts[0]); sys.exit(0)
sys.exit('not in SHA256SUMS or the published Sources: ' + dsc)
PY
)
fi
echo "$DSC_SHA256" >"$WORK/dsc.sha256"
sparky_provenance_init "$SPARKY_BUILD_IMAGE" "$HERE"
IN=$S/catguest-in; RUN=$S/catguest-run
rm -rf "$IN" "$RUN"; mkdir -p "$IN" "$RUN"
cp "$ENTRY" "$IN/entry"
cp "$T/sparky-os/repo/reproducible.py" "$IN/reproducible.py"
cp "$T/tools/https-only-apt.sh" "$IN/https-only-apt.sh"
cp /etc/ssl/certs/ca-certificates.crt "$IN/host-ca.crt"
{
	for kv in "DSC=$DSC" "DSC_SHA256=$DSC_SHA256" "PLAIN_OPTIONS=$PLAIN_OPTIONS" "PATCH=$PATCH" "CODE_PATCH=${CODE_PATCH:-}" \
		"CONTROL_PACKAGE=${CONTROL_PACKAGE:-}" "CONTROL_FIELD=${CONTROL_FIELD:-}" "CONTROL_ADD=${CONTROL_ADD:-}" \
		SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json SPARKY_LC_SCRATCH=/work/link-scratch; do
		printf 'export %q\n' "$kv"
	done
	# build-provenance.sh's -e arguments (its --mount of reproducible.py is the copy above)
	n=${#SPARKY_PROV_ARGS[@]}
	for ((i = 0; i < n; i++)); do
		[ "${SPARKY_PROV_ARGS[$i]}" = -e ] && printf 'export %q\n' "${SPARKY_PROV_ARGS[$((i + 1))]}"
	done
} >"$IN/env"
cp --sparse=always "$BG/root.ext4" "$RUN/root.ext4"
SIB=${SIBLINGS_DIR:-$RUN/no-siblings}; mkdir -p "$SIB"; SIB=$(cd "$SIB" && pwd)
kvm_gid=$(stat -c %g /dev/kvm)
name=${PREFIX}-catguest
docker rm -f "$name" >/dev/null 2>&1 || true
docker run --pull=never -d --name "$name" --ulimit core=1 --cpus 4 --user "$(id -u):$(id -g)" --group-add "$kvm_gid" --device /dev/kvm \
	-v "$BG":/g:ro -v "$RUN":/r -v "$IN":/in:ro -v "$WORK":/out -v "$SRC":/src:ro -v "$PREV":/prev:ro \
	-v "$T/sparky-os":/toolkit:ro -v "$HERE":/tools:ro -v "$(readlink -f "$SPARKY_LC_ARCHIVE_DIR")":/archive:ro \
	-v "$(readlink -f "$SPARKY_PUBLISHED_TREE")":/repo:ro -v "$SIB":/siblings:ro \
	${TOOLS_IMAGE:?an image with qemu-system-x86} qemu-system-x86_64 -enable-kvm -cpu host -m 8192 -smp 4 -nographic -no-reboot \
	-kernel /g/vmlinuz -initrd /g/initrd.gz -append "console=ttyS0 root=/dev/vda rw panic=-1" \
	-drive file=/r/root.ext4,if=virtio,format=raw \
	-netdev user,id=n0,ipv6=off -device virtio-net-pci,netdev=n0 \
	-virtfs local,path=/in,mount_tag=in,security_model=none,readonly=on \
	-virtfs local,path=/out,mount_tag=out,security_model=none \
	-virtfs local,path=/src,mount_tag=src,security_model=none,readonly=on \
	-virtfs local,path=/prev,mount_tag=prev,security_model=none,readonly=on \
	-virtfs local,path=/toolkit,mount_tag=toolkit,security_model=none,readonly=on \
	-virtfs local,path=/tools,mount_tag=tools,security_model=none,readonly=on \
	-virtfs local,path=/archive,mount_tag=archive,security_model=none,readonly=on \
	-virtfs local,path=/repo,mount_tag=repo,security_model=none,readonly=on \
	-virtfs local,path=/siblings,mount_tag=siblings,security_model=none,readonly=on >/dev/null
t0=$(date +%s)
if ! timeout 7200 docker wait "$name" >/dev/null; then
	echo "catalogue-in-guest: still running after two hours: stopping it"; docker kill "$name" >/dev/null 2>&1 || true
fi
docker logs "$name" >"$WORK/console.log" 2>&1 || true
docker inspect -f '{{.Id}}' "$name" >>"$CONTAINER_IDS"
docker rm "$name" >/dev/null
rm -f "$RUN/root.ext4"
echo "catalogue-in-guest: $(($(date +%s) - t0)) s; $(grep -a BUILDGUEST-END "$WORK/console.log" | tail -n1)"
st=$(cat "$WORK/exit-status" 2>/dev/null || echo none)
[ "$st" = 0 ] || { tail -40 "$WORK/container.log" 2>/dev/null; exit 1; }
