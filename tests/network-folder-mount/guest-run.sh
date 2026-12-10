#!/bin/bash
# Row 681: boot the guest and keep it up, driven from the host through QEMU's QMP socket (qmp.py: captures, the USB
# tablet, keys) and the command channel (gcmd.sh). Container mf681-guest: the lane's user, /dev/kvm only, no network,
# 4 CPUs; the root image read only (a throwaway overlay per boot); the kit, the stage and the secrets shared read only.
# The guest's display is virtio-vga drawn by Mesa's software renderer inside the guest: no graphics card of the host.
# usage: guest-run.sh start | stop     (QMP: RUN/q/qmp.sock; console: RUN/q/console.log)
# Environment: DOCKER_HOST (the socket), SCRATCH (holds guest/ and secrets/), RUN (where the run's q/ and results/ go;
# default SCRATCH), STAGE (the folder shared as /stage; default SCRATCH/stage), PREFIX (container names; default mf681-),
# IMAGE (default mf681-tools:forky), IDS (a file that gets the container's full id; default LANE/.container-ids).
set -euo pipefail
: "${DOCKER_HOST:?the lane socket}"
S=${SCRATCH:?scratch}; RUN=${RUN:-$S}
IDS=${IDS:-${LANE:?the lane folder, or IDS}/.container-ids}
K=$(cd "$(dirname "$0")" && pwd)
RES=$RUN/results STAGE=${STAGE:-$S/stage} SEC=$S/secrets Q=$RUN/q
name=${PREFIX:-mf681-}guest
case ${1:?start or stop} in
start)
	mkdir -p "$Q" "$RES/cmd" "$STAGE"
	rm -f "$Q/qmp.sock"
	kvm_gid=$(stat -c %g /dev/kvm)
	docker rm -f "$name" >/dev/null 2>&1 || true
	docker run -d --name "$name" --pull=never --ulimit core=1 --cpus 4 --network none --user "$(id -u):$(id -g)" \
		--group-add "$kvm_gid" --device /dev/kvm -v "$S/guest":/g:ro -v "$K":/kit:ro -v "$STAGE":/stage:ro \
		-v "$SEC":/secrets:ro -v "$RES":/results -v "$Q":/q \
		"${IMAGE:-mf681-tools:forky}" qemu-system-x86_64 -enable-kvm -cpu host -m 6144 -smp 4 -no-reboot \
		-display none -vga none -device virtio-vga,xres=1280,yres=800 \
		-device qemu-xhci -device usb-tablet -device usb-kbd -nic none \
		-serial file:/q/console.log -qmp unix:/q/qmp.sock,server=on,wait=off \
		-kernel /g/vmlinuz -initrd /g/initrd.img -append "console=ttyS0 root=/dev/vda rw panic=-1" \
		-drive file=/g/root.ext4,if=virtio,format=raw,snapshot=on \
		-virtfs local,path=/kit,mount_tag=kit,security_model=none,readonly=on \
		-virtfs local,path=/stage,mount_tag=stage,security_model=none,readonly=on \
		-virtfs local,path=/secrets,mount_tag=secrets,security_model=none,readonly=on \
		-virtfs local,path=/results,mount_tag=results,security_model=none >/dev/null
	docker inspect -f '{{.Id}}' "$name" >>"$IDS"
	echo "started $name; QMP $Q/qmp.sock"
	;;
stop)
	docker inspect -f '{{.Id}}' "$name" >>"$IDS" 2>/dev/null || true
	docker rm -f "$name" >/dev/null 2>&1 || true
	echo "stopped $name"
	;;
esac
