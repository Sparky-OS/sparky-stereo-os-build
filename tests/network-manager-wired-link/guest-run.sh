#!/bin/bash
# Boot the row 671 guest for one scenario and keep its console. usage: guest-run.sh SCRATCH SCENARIO [MINUTES]
# Container PREFIX-guest-SCENARIO: only /dev/kvm passed, no network, the lane's user, 4 threads. The root image is read
# only (snapshot=on: the guest's writes go to an overlay that lives as long as this QEMU, so a reboot inside the guest
# keeps them and the guest's poweroff ends the run). Five wired cards, each on its own QEMU user network (DHCP from
# QEMU itself, IPv6 off; nothing leaves the container):
#   A 52:54:00:00:00:0a e1000e, comes up with negotiation off (100 Mbit/s full, set by udev before NetworkManager)
#   B 52:54:00:00:00:0b e1000e, as the driver brings it up
#   C 52:54:00:00:00:0c e1000e, as the driver brings it up
#   D 52:54:00:00:00:0d e1000e, comes up with negotiation off, hidden until a row brings it (PCI rescan)
#   V 52:54:00:00:00:0e virtio-net, as the driver brings it up (a virtual card without link negotiation)
# Shares: kit (this folder, read only), pub (PUBLISHED, read only), stage (STAGE, read only), results (writable).
set -euo pipefail
S=${1:?scratch}; scen=${2:?scenario}; minutes=${3:-30}
L=$(cd "$(dirname "$0")" && pwd)
PREFIX=${PREFIX:-wired-link}
: "${TOOLS_IMAGE:?the image tools-image.sh makes}"
: "${PUBLISHED:?the published tree the guest was built from}"
IDS=${CONTAINER_IDS:-/dev/null}
RES=${RESULTS:-$S/results}
STAGE=${STAGE:-$S/stage}
name=${PREFIX}-guest-$scen
mkdir -p "$RES/$scen" "$STAGE"
rm -rf -- "${RES:?}/$scen"/*
kvm_gid=$(stat -c %g /dev/kvm)
gone() {
	if docker inspect "$name" >/dev/null 2>&1; then
		docker logs "$name" >"$RES/$scen/console.log" 2>&1 || true
		docker inspect -f '{{.Id}}' "$name" >>"$IDS"
		docker rm -f "$name" >/dev/null
	fi
}
trap gone EXIT
gone
nics=()
n=0
for card in a:e1000e:0x5 b:e1000e:0x6 c:e1000e:0x7 d:e1000e:0x8 e:virtio-net-pci:0x9; do
	IFS=: read -r id model addr <<<"$card"
	n=$((n + 1))
	nics+=(-netdev "user,id=n$id,ipv6=off" -device "$model,netdev=n$id,mac=52:54:00:00:00:0$id,addr=$addr")
done
docker run -d --name "$name" --pull=never --ulimit core=1 --cpus 4 --network none --user "$(id -u):$(id -g)" \
	--group-add "$kvm_gid" --device /dev/kvm -v "$S/${GUEST_DIR:-guest}":/g:ro -v "$L":/kit:ro \
	-v "$PUBLISHED":/pub:ro -v "$STAGE":/stage:ro -v "$RES":/results \
	"$TOOLS_IMAGE" qemu-system-x86_64 -enable-kvm -cpu host -m 3072 -smp 4 -nographic \
	-kernel /g/vmlinuz -initrd /g/initrd.gz \
	-append "console=ttyS0 root=/dev/vda rw panic=-1 wl671.scenario=$scen wl671.preset=52:54:00:00:00:0a,52:54:00:00:00:0d wl671.hide=52:54:00:00:00:0d ${GUEST_APPEND:-}" \
	-drive file=/g/root.ext4,if=virtio,format=raw,snapshot=on "${nics[@]}" \
	-virtfs local,path=/kit,mount_tag=kit,security_model=none,readonly=on \
	-virtfs local,path=/pub,mount_tag=pub,security_model=none,readonly=on \
	-virtfs local,path=/stage,mount_tag=stage,security_model=none,readonly=on \
	-virtfs local,path=/results,mount_tag=results,security_model=none >/dev/null
t0=$(date +%s)
if ! timeout "$((minutes * 60))" docker wait "$name" >/dev/null; then
	echo "guest-run: $scen still running after $minutes minutes: stopping it"
	docker kill "$name" >/dev/null 2>&1 || true
fi
gone
echo "guest-run: $scen took $(($(date +%s) - t0)) s (load $(cut -d' ' -f1-3 /proc/loadavg))"
grep -h -E '^(CHECK (PASS|FAIL)|PROOF )' "$RES/$scen/proof.log" 2>/dev/null || grep -E 'PROOF|CHECK|panic|initramfs' "$RES/$scen/console.log" | tail -20
