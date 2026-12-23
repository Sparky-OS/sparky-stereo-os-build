#!/bin/bash
# Row 1016, continuation 2: boot the Plasma guest and keep it up for a person's session, driven from the host through
# QEMU's QMP socket (tools/qmp.py: screen captures, the USB tablet, keys) and the command channel (scripts dropped in
# RESULTS/plasma/cmd). Container hs1016-plasma: the lane's user, /dev/kvm only, no network, 4 CPUs; the root image read
# only (a throwaway overlay); the kit and the stage shared read only.
# usage: plasma-run.sh start | stop      (QMP socket: SCRATCH/plasma-q/qmp.sock; console: SCRATCH/plasma-q/console.log)
set -euo pipefail
export DOCKER_HOST=${DOCKER_HOST:-unix:///K3D/partners/queue/hotspot-links-the-phone-1016/docker.sock}
S=/var/lib/sparky-lanes/hotspot-links-the-phone-1016
L=$(cd "$(dirname "$0")/.." && pwd)
RES=${RESULTS:-$S/results}
STAGE=${STAGE:-$S/stage-plasma}
Q=$S/plasma-q
name=hs1016-plasma
case ${1:?start or stop} in
start)
	mkdir -p "$Q" "$RES/plasma" "$STAGE"
	rm -f "$Q/qmp.sock"
	kvm_gid=$(stat -c %g /dev/kvm)
	docker rm -f "$name" >/dev/null 2>&1 || true
	docker run --pull=never -d --name "$name" --ulimit core=1 --cpus 4 --network none --user "$(id -u):$(id -g)" --group-add "$kvm_gid" \
		--device /dev/kvm -v "$S/plasmaguest":/g:ro -v "$L/kit":/kit:ro -v "$STAGE":/stage:ro -v "$RES":/results -v "$Q":/q \
		hs1016-tools:forky qemu-system-x86_64 -enable-kvm -cpu host -m 6144 -smp 4 -no-reboot \
		-display none -vga none -device virtio-vga,xres=1280,yres=800 \
		-device qemu-xhci -device usb-tablet -device usb-kbd \
		-serial file:/q/console.log -qmp unix:/q/qmp.sock,server=on,wait=off \
		-kernel /g/vmlinuz -initrd /g/initrd.gz -append "console=ttyS0 root=/dev/vda rw panic=-1" \
		-drive file=/g/root.ext4,if=virtio,format=raw,snapshot=on \
		-virtfs local,path=/kit,mount_tag=kit,security_model=none,readonly=on \
		-virtfs local,path=/stage,mount_tag=stage,security_model=none,readonly=on \
		-virtfs local,path=/results,mount_tag=results,security_model=none >/dev/null
	echo "started $name; QMP $Q/qmp.sock"
	;;
stop)
	docker inspect -f '{{.Id}}' "$name" >>"$L/.container-ids" 2>/dev/null || true
	docker rm -f "$name" >/dev/null 2>&1 || true
	echo "stopped $name"
	;;
esac
