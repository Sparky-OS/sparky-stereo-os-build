#!/bin/bash
# Boot the proof guest for one scenario and keep its console. usage: guest-run.sh SCRATCH SCENARIO [MINUTES]
# Container mt1019-guest-SCENARIO: only /dev/kvm passed, no network, the calling user, 2 CPUs; the root image is read
# only (snapshot=on: the guest's writes go to a throwaway overlay); kit and sets shared read only, results writable.
set -euo pipefail
S=${1:?scratch}; scen=${2:?scenario}; minutes=${3:-20}
L=$(cd "$(dirname "$0")/.." && pwd)
RES=${RESULTS:-$S/linux-side/results}
name=mt1019-guest-$scen
mkdir -p "$RES/$scen"
rm -rf -- "${RES:?}/$scen"/*
kvm_gid=$(stat -c %g /dev/kvm)
docker rm -f "$name" >/dev/null 2>&1 || true
docker run --pull=never -d --name "$name" --ulimit core=1 --cpus 2 --network none --user "$(id -u):$(id -g)" --group-add "$kvm_gid" \
	--device /dev/kvm -v "$S/${GUEST_DIR:-guest}":/g:ro -v "$L/kit":/kit:ro -v "${SETS:-$S/sets}":/sets:ro -v "$RES":/results \
	mt1019-tools:forky qemu-system-x86_64 -enable-kvm -cpu host -m 2048 -smp 2 -nographic -no-reboot \
	-machine "${GUEST_MACHINE:-pc}" ${GUEST_EXTRA:-} \
	-kernel /g/vmlinuz -initrd /g/initrd.gz \
	-append "console=ttyS0 root=/dev/vda rw panic=-1 mt1019.scenario=$scen ${GUEST_APPEND:-}" \
	-drive file=/g/root.ext4,if=virtio,format=raw,snapshot=on \
	-virtfs local,path=/kit,mount_tag=kit,security_model=none,readonly=on \
	-virtfs local,path=/sets,mount_tag=sets,security_model=none,readonly=on \
	-virtfs local,path=/results,mount_tag=results,security_model=none >/dev/null
t0=$(date +%s)
if ! timeout "$((minutes * 60))" docker wait "$name" >/dev/null; then
	echo "guest-run: $scen still running after $minutes minutes: stopping it"
	docker kill "$name" >/dev/null 2>&1 || true
fi
docker logs "$name" >"$RES/$scen/console.log" 2>&1 || true
docker inspect -f '{{.Id}}' "$name" >>"$L/.container-ids"
docker rm "$name" >/dev/null
echo "guest-run: $scen took $(($(date +%s) - t0)) s (load $(cut -d' ' -f1-3 /proc/loadavg))"
grep -h -E '^(CHECK (PASS|FAIL)|PROOF )' "$RES/$scen/proof.log" 2>/dev/null || grep -E 'PROOF|CHECK|panic|initramfs' "$RES/$scen/console.log" | tail -20
