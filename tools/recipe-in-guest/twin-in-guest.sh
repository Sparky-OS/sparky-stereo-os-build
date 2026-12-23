#!/bin/bash
# Row 1016: a recipe's i386 twin built in an i386 build guest, for the same reason as recipe-in-guest.sh (the Lean Code
# gate needs bubblewrap, which a confined container cannot give). The recipe folder brings the steps as
# build-i386-in-container.sh (the ones its build-i386.sh runs in an i386 container) and the comparison of the twins as
# check-twins.py; the guest's root is an i386 Debian (buildguest-build.sh with PLATFORM=linux/386), booted by the
# edition's own 64-bit kernel, which runs 32-bit programs.
# usage: twin-in-guest.sh RECIPE_DIR WORK AMD64_OUT PREVIOUS_DIR
#   RECIPE_DIR: the recipe's folder in this tree; WORK: an empty folder that receives the i386 packages, buildinfo,
#   changes, build record, logs and exit-status; AMD64_OUT: the amd64 build's OUT (source/ with the +lc1 .dsc and its
#   files, and the amd64 packages); PREVIOUS_DIR: the i386 predecessor packages for the link gate.
# Settings as recipe-in-guest.sh: DOCKER_HOST, PREFIX, CONTAINER_IDS, SCRATCH (holding buildguest-i386/),
# SPARKY_PUBLISHED_TREE, SPARKY_LC_ARCHIVE_DIR, SPARKY_BUILD_IMAGE (the i386 image the guest's root was made from),
# TOOLS_IMAGE.
set -euo pipefail
: "${DOCKER_HOST:?the Docker socket to use}"; export DOCKER_HOST
PREFIX=${PREFIX:-recipeguest}
CONTAINER_IDS=${CONTAINER_IDS:-/dev/null}
T=$(cd "$(dirname "$0")/../.." && pwd)
S=${SCRATCH:?a scratch folder holding buildguest-i386/}
BG=$S/buildguest-i386
. "$T/sparky-os/repo/build-provenance.sh"
: "${SPARKY_LC_ARCHIVE_DIR:?the folder of the link gate, mounted at /archive}"
: "${SPARKY_BUILD_IMAGE:?the i386 image the root of the build guest was made from}"
: "${SPARKY_PUBLISHED_TREE:?the signed published tree, read only, for the link gate at /repo}"
[ $# -eq 4 ] || { sed -n '/^# usage/p' "$0" >&2; exit 2; }
RECIPE=$(cd "$1" && pwd)
WORK=$(mkdir -p "$2" && cd "$2" && pwd)
AMD64=$(cd "$3" && pwd)
PREV=$(cd "$4" && pwd)
[ -f "$RECIPE/build-i386-in-container.sh" ] && [ -f "$RECIPE/check-twins.py" ] ||
	{ echo "$RECIPE has no build-i386-in-container.sh and check-twins.py" >&2; exit 1; }
[ -f "$BG/root.ext4" ] || { echo "no i386 build guest in $BG: buildguest-build.sh with PLATFORM=linux/386 first" >&2; exit 1; }
dsc=$(cd "$AMD64/source" && ls -- *+lc1.dsc)
[ "$(printf '%s\n' "$dsc" | wc -l)" = 1 ] || { echo "$AMD64/source holds no single +lc1 .dsc" >&2; exit 1; }
[ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 1; }
sparky_provenance_init "$SPARKY_BUILD_IMAGE" "$RECIPE"
IN=$S/twinguest-in; RUN=$S/twinguest-run
rm -rf "$IN" "$RUN"; mkdir -p "$IN" "$RUN"
printf '(no entry: the i386 twin is built from the amd64 build'"'"'s source package)\n' >"$IN/entry"
cp "$T/sparky-os/repo/reproducible.py" "$IN/reproducible.py"
cp "$T/tools/https-only-apt.sh" "$IN/https-only-apt.sh"
cp /etc/ssl/certs/ca-certificates.crt "$IN/host-ca.crt"
{
	# what the recipe's build-i386.sh passes besides (PipeWire's versions.sh)
	[ ! -f "$RECIPE/versions.sh" ] || (. "$RECIPE/versions.sh" && printf 'export %q\n' "DEBIAN_VERSION=$DEBIAN_VERSION")
	printf 'export %q\n' "DSC=$dsc" SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json SPARKY_LC_SCRATCH=/work/link-scratch
	n=${#SPARKY_PROV_ARGS[@]}
	for ((i = 0; i < n; i++)); do
		[ "${SPARKY_PROV_ARGS[$i]}" = -e ] && printf 'export %q\n' "${SPARKY_PROV_ARGS[$((i + 1))]}"
	done
} >"$IN/env"
# the guest's init runs the input share's run.sh (buildguest-init.sh); here it is the recipe's own steps, unchanged; a
# failed build leaves its logs, not its tree, for the out share
printf '%s\n' 'set -uo pipefail' 'sysctl -qw net.ipv6.conf.all.disable_ipv6=1 net.ipv6.conf.default.disable_ipv6=1 || true' \
	'[ ! -f /tools/edition-sources.sh ] || sh /tools/edition-sources.sh || exit' \
	'bash /tools/build-i386-in-container.sh; st=$?' '[ "$st" = 0 ] || rm -rf /work/source' 'exit "$st"' >"$IN/run.sh"
cp --sparse=always "$BG/root.ext4" "$RUN/root.ext4"
mkdir -p "$RUN/no-siblings"
kvm_gid=$(stat -c %g /dev/kvm)
name=${PREFIX}-twinguest
docker rm -f "$name" >/dev/null 2>&1 || true
docker run -d --name "$name" --pull=never --ulimit core=1 --cpus 4 --user "$(id -u):$(id -g)" --group-add "$kvm_gid" --device /dev/kvm \
	-v "$BG":/g:ro -v "$RUN":/r -v "$IN":/in:ro -v "$WORK":/out -v "$AMD64/source":/src:ro -v "$PREV":/prev:ro \
	-v "$T/sparky-os":/toolkit:ro -v "$RECIPE":/tools:ro -v "$(readlink -f "$SPARKY_LC_ARCHIVE_DIR")":/archive:ro \
	-v "$(readlink -f "$SPARKY_PUBLISHED_TREE")":/repo:ro -v "$RUN/no-siblings":/siblings:ro \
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
if ! timeout 10800 docker wait "$name" >/dev/null; then
	echo "twin-in-guest: still running after three hours: stopping it"; docker kill "$name" >/dev/null 2>&1 || true
fi
docker logs "$name" >"$WORK/console.log" 2>&1 || true
docker inspect -f '{{.Id}}' "$name" >>"$CONTAINER_IDS"
docker rm "$name" >/dev/null
rm -f "$RUN/root.ext4"
echo "twin-in-guest: $(($(date +%s) - t0)) s; $(grep -a BUILDGUEST-END "$WORK/console.log" | tail -n1)"
st=$(cat "$WORK/exit-status" 2>/dev/null || echo none)
[ "$st" = 0 ] || { tail -40 "$WORK/container.log" 2>/dev/null; exit 1; }
python3 "$RECIPE/check-twins.py" "$AMD64" "$WORK"
