#!/bin/bash
# Row 1012: sparky-os/release/build-dh-lean.sh's build in the build guest instead of a container with seccomp, AppArmor
# and the system paths unconfined (skill lean-code says the link gate's bubblewrap needs them in Docker; a lane's brief
# may forbid them). The same arguments, the same steps (sparky-os/release/build-dh-lean-inner.sh, unchanged), the same
# provenance (build-provenance.sh) and the same results in WORK/out.
# usage: dh-lean-in-guest.sh WORK SOURCE_DIR VERSION REPO
#   as build-dh-lean.sh: WORK holds SOURCE_DIR and its upstream tarballs; REPO the edition's tree (dists/mashtabba)
# Settings: SCRATCH (a folder holding buildguest/, made by buildguest-build.sh), SPARKY_LC_ARCHIVE_DIR (the link gate's
# folder), SPARKY_BUILD_IMAGE (the image the guest's root was made from), TOOLS_IMAGE (qemu-system-x86), DOCKER_HOST,
# PREFIX (container names), CONTAINER_IDS (a file collecting their IDs); optional REAL_DIR, EXTRA, PRESERVE_PLAN (a
# path inside WORK as /work/...), SPARKY_LC_PREVIOUS_DIR, GUEST_MEMORY (MiB, 8192), GUEST_HOURS (4).
# The QEMU container (${PREFIX}-dhguest) is confined: the caller's user, /dev/kvm only, 4 CPUs, Docker's default
# network (QEMU's user networking reaches apt and the gate's public archives through it).
set -euo pipefail
: "${DOCKER_HOST:?the Docker socket to use}"; export DOCKER_HOST
PREFIX=${PREFIX:-recipeguest}
CONTAINER_IDS=${CONTAINER_IDS:-/dev/null}
T=$(cd "$(dirname "$0")/../.." && pwd)
S=${SCRATCH:?a scratch folder holding buildguest/}
BG=$S/buildguest
. "$T/sparky-os/repo/build-provenance.sh"
[ $# -eq 4 ] || { sed -n '/^# usage/,/^#   as/p' "$0" >&2; exit 2; }
WORK=$(realpath "$1") SRC=$2 VERSION=$3 REPO=$(realpath "$4")
[ -d "$WORK/$SRC/debian" ] || { echo "no $WORK/$SRC/debian" >&2; exit 2; }
ARCHIVE=$(realpath "${SPARKY_LC_ARCHIVE_DIR:?set SPARKY_LC_ARCHIVE_DIR to the link gate folder (sparky-os/lean/archive.md)}")
[ -f "$ARCHIVE/sources.json" ] || { echo "no $ARCHIVE/sources.json" >&2; exit 2; }
[ -s "$BG/root.ext4" ] && [ -s "$BG/initrd.gz" ] && [ -s "$BG/vmlinuz" ] || { echo "no build guest in $BG: run buildguest-build.sh" >&2; exit 2; }
[ ! -e "$WORK/out" ] || { echo "$WORK/out exists: a build writes it" >&2; exit 2; }
SOURCE_DATE_EPOCH=$(python3 "$T/sparky-os/repo/reproducible.py" changelog "$WORK/$SRC/debian/changelog")
export SOURCE_DATE_EPOCH SPARKY_SOURCE_DATE_BASIS="the newest changelog entry of $SRC"
sparky_provenance_init "${SPARKY_BUILD_IMAGE:?the image the root of the build guest was made from}"
IN=$S/dhguest-in RUN=$S/dhguest-run RES=$S/dhguest-out
rm -rf "$IN" "$RUN" "$RES"; mkdir -p "$IN" "$RUN" "$RES"
: >"$IN/entry"
cp "$T/sparky-os/repo/reproducible.py" "$IN/reproducible.py"
cp "$T/tools/https-only-apt.sh" "$IN/https-only-apt.sh"
cp /etc/ssl/certs/ca-certificates.crt "$IN/host-ca.crt"
EXTRA_ENV=()
[ -z "${SPARKY_LC_PREVIOUS_DIR:-}" ] || EXTRA_ENV+=(SPARKY_LC_PREVIOUS_DIR=/prev)
MOUNTS=() TAGS=()
add_share() { # add_share HOST_PATH TAG
	MOUNTS+=(-v "$1":/"$2":ro)
	TAGS+=(-virtfs "local,path=/$2,mount_tag=$2,security_model=none,readonly=on")
}
add_share "$WORK" src
add_share "$T/sparky-os" toolkit
add_share "$T/tools/recipe-in-guest/dh-lean" tools
add_share "$ARCHIVE" archive
add_share "$REPO" repo
[ -z "${SPARKY_LC_PREVIOUS_DIR:-}" ] || add_share "$(realpath "$SPARKY_LC_PREVIOUS_DIR")" prev
[ -z "${EXTRA:-}" ] || add_share "$(realpath "$EXTRA")" extra-debs
{
	for kv in "SRC=$SRC" "VERSION=$VERSION" "REAL_DIR=${REAL_DIR:-}" "PRESERVE_PLAN=${PRESERVE_PLAN:-}" "OWNER=$(id -u):$(id -g)" \
		SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json SPARKY_LC_SCRATCH=/work/link-scratch "${EXTRA_ENV[@]}"; do
		printf 'export %q\n' "$kv"
	done
	n=${#SPARKY_PROV_ARGS[@]}
	for ((i = 0; i < n; i++)); do
		[ "${SPARKY_PROV_ARGS[$i]}" = -e ] && printf 'export %q\n' "${SPARKY_PROV_ARGS[$((i + 1))]}"
	done
} >"$IN/env"
cp --sparse=always "$BG/root.ext4" "$RUN/root.ext4"
kvm_gid=$(stat -c %g /dev/kvm)
name=${PREFIX}-dhguest
docker rm -f "$name" >/dev/null 2>&1 || true
docker run --pull=never -d --name "$name" --ulimit core=1 --cpus 4 --user "$(id -u):$(id -g)" --group-add "$kvm_gid" --device /dev/kvm \
	-v "$BG":/g:ro -v "$RUN":/r -v "$IN":/in:ro -v "$RES":/out "${MOUNTS[@]}" \
	${TOOLS_IMAGE:?an image with qemu-system-x86} qemu-system-x86_64 -enable-kvm -cpu host -m "${GUEST_MEMORY:-8192}" -smp 4 -nographic -no-reboot \
	-kernel /g/vmlinuz -initrd /g/initrd.gz -append "console=ttyS0 root=/dev/vda rw panic=-1" \
	-drive file=/r/root.ext4,if=virtio,format=raw \
	-netdev user,id=n0 -device virtio-net-pci,netdev=n0 \
	-virtfs local,path=/in,mount_tag=in,security_model=none,readonly=on \
	-virtfs local,path=/out,mount_tag=out,security_model=none \
	"${TAGS[@]}" >/dev/null
t0=$(date +%s)
if ! timeout "$((${GUEST_HOURS:-4} * 3600))" docker wait "$name" >/dev/null; then
	echo "dh-lean-in-guest: still running after ${GUEST_HOURS:-4} hours: stopping it"; docker kill "$name" >/dev/null 2>&1 || true
fi
docker logs "$name" >"$RES/console.log" 2>&1 || true
docker inspect -f '{{.Id}}' "$name" >>"$CONTAINER_IDS"
docker rm "$name" >/dev/null
rm -f "$RUN/root.ext4"
echo "dh-lean-in-guest: $(($(date +%s) - t0)) s; $(grep -a BUILDGUEST-END "$RES/console.log" | tail -n1)"
st=$(cat "$RES/exit-status" 2>/dev/null || echo none)
mkdir -p "$WORK/out"
[ ! -d "$RES/out" ] || cp -a "$RES/out/." "$WORK/out/"
for f in console.log container.log guest.log; do [ ! -f "$RES/$f" ] || cp "$RES/$f" "$WORK/out/guest-$f"; done
rm -rf "$IN" "$RUN" "$RES"
[ "$st" = 0 ] || { tail -40 "$WORK/out/guest-container.log" 2>/dev/null; exit 1; }
