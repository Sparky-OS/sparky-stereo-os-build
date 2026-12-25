#!/bin/bash
# Boot the proof guest for one scenario and keep its console. usage: guest-run.sh SCRATCH SCENARIO [MINUTES]
# Sparky Stereo OS; modeled on the guest run of the Wi-Fi frames work (not in this repository). Container PREFIX-guest-SCENARIO: only /dev/kvm passed (QEMU's KVM), no
# network, the calling user, 2 CPUs; the root image is read only (snapshot=on: the guest's writes go to a throwaway
# overlay); the kit and the stage shared read only, the results folder writable.
set -euo pipefail
S=${1:?scratch}; scen=${2:?scenario}; minutes=${3:-20}
L=$(cd "$(dirname "$0")" && pwd)
PREFIX=${PREFIX:-hotspot-proof}
: "${BASE_IMAGE:?a debian:testing image pinned by its amd64 digest}"
: "${TOOLS_IMAGE:?an image with qemu-system-x86, e2fsprogs, busybox-static, cpio, kmod, xz-utils and zstd}"
IDS=${CONTAINER_IDS:-/dev/null}
RES=${RESULTS:-$S/results}
STAGE=${STAGE:-$S/stage}
name=${PREFIX}-guest-$scen
# the 2.4 GHz case boots with the world domain (the kernel command line's module option wins over modprobe.d's BR)
[ "$scen" = band24 ] && GUEST_APPEND="${GUEST_APPEND:-} cfg80211.ieee80211_regdom=00"
mkdir -p "$RES/$scen" "$STAGE"
rm -rf -- "${RES:?}/$scen"/*
kvm_gid=$(stat -c %g /dev/kvm)
docker rm -f "$name" >/dev/null 2>&1 || true
# RESULT_DISK=1: a case that suspends the guest writes its results to a second virtio disk at its end (lib.sh)
disk=()
if [ "${RESULT_DISK:-}" = 1 ]; then
	rm -f "$RES/$scen.disk"; truncate -s 256M "$RES/$scen.disk"
	disk=(-drive "file=/results/$scen.disk,if=virtio,format=raw")
	GUEST_APPEND="${GUEST_APPEND:-} hs1016.local=1"
fi
docker run --pull=never -d --name "$name" --ulimit core=1 --cpus 2 --network none --user "$(id -u):$(id -g)" --group-add "$kvm_gid" \
	--device /dev/kvm -v "$S/${GUEST_DIR:-guest}":/g:ro -v "$L":/kit:ro -v "$STAGE":/stage:ro -v "$RES":/results \
	"$TOOLS_IMAGE" qemu-system-x86_64 -enable-kvm -cpu host -m 3072 -smp 2 -nographic -no-reboot \
	-kernel /g/vmlinuz -initrd /g/initrd.gz \
	-append "console=ttyS0 root=/dev/vda rw panic=-1 hs1016.scenario=$scen ${GUEST_APPEND:-}" \
	-drive file=/g/root.ext4,if=virtio,format=raw,snapshot=on "${disk[@]}" \
	-virtfs local,path=/kit,mount_tag=kit,security_model=none,readonly=on \
	-virtfs local,path=/stage,mount_tag=stage,security_model=none,readonly=on \
	-virtfs local,path=/results,mount_tag=results,security_model=none >/dev/null
t0=$(date +%s)
if ! timeout "$((minutes * 60))" docker wait "$name" >/dev/null; then
	echo "guest-run: $scen still running after $minutes minutes: stopping it"
	docker kill "$name" >/dev/null 2>&1 || true
fi
docker logs "$name" >"$RES/$scen/console.log" 2>&1 || true
if [ "${RESULT_DISK:-}" = 1 ]; then
	tar -x --no-same-owner --no-same-permissions -C "$RES" -f "$RES/$scen.disk" 2>"$RES/$scen/results-disk.err" || echo "guest-run: no results on the results disk"
	rm -f "$RES/$scen.disk"
fi
docker inspect -f '{{.Id}}' "$name" >>"$IDS"
docker rm "$name" >/dev/null
echo "guest-run: $scen took $(($(date +%s) - t0)) s (load $(cut -d' ' -f1-3 /proc/loadavg))"
grep -h -E '^(CHECK (PASS|FAIL)|PROOF )' "$RES/$scen/proof.log" 2>/dev/null || grep -E 'PROOF|CHECK|panic|initramfs' "$RES/$scen/console.log" | tail -20
