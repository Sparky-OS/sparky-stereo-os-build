#!/bin/sh
set -eu
label=${1:?case name required}
endpoint=${2:?fixture address required}
cpus=${3:-2}
case "$label" in *[!a-z0-9-]*|'') exit 2;; esac
case "$endpoint" in *[!0-9.]*|'') exit 2;; esac
case "$cpus" in
    2) accelerator=tcg,thread=multi ;;
    3) accelerator=tcg,thread=multi,tb-size=1536 ;;
    *) exit 2 ;;
esac
cd /bench
exec >"$label.launch.log" 2>&1
date -u
ip -4 route show
if ip -4 route show default | grep -q .; then
    echo 'Proof container has a default route' >&2
    exit 1
fi
qemu-img create -f qcow2 -F raw -b /bench/root.img "$label.qcow2"
network='user,restrict=on,ipv6=off,model=virtio-net-pci'
for port in 143 443 2525 5232; do
    network="$network,guestfwd=tcp:10.0.2.100:$port-cmd:socat STDIO TCP4:$endpoint:$port"
done
target=graphical.target
case "$label" in
    *-console|*-console-plasma|*-ssh|*-linger|*-missing-socket|*-engine-changed-password|*-engine-own-password)
        target=multi-user.target;;
esac
printf 'qemu_accelerator=%s vcpus=%s\n' "$accelerator" "$cpus"
exec qemu-system-x86_64 -accel "$accelerator" -cpu max -smp "$cpus" -m 4608 \
    -kernel /bench/vmlinuz -initrd /bench/initrd \
    -append "root=/dev/vda rw console=ttyS0 net.ifnames=0 systemd.show_status=0 systemd.unit=$target quiet" \
    -drive "file=$label.qcow2,format=qcow2,if=virtio" \
    -display none -vga virtio -nic "$network" \
    -serial "file:/bench/$label.boot.log" \
    -serial "unix:/bench/$label.control.sock,server=on,wait=off" \
    -qmp "unix:/bench/$label.qmp.sock,server=on,wait=off" \
    -no-reboot
