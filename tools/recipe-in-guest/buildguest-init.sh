#!/bin/bash
# PID 1 of row 1016's build guest (tools/buildguest-build.sh installs it as /sbin/init). It gives the catalogue-rebuilds
# recipe's inner script (build-in-container.sh, unchanged) the same paths the recipe's container gives it, or runs the
# run script of recipe-in-guest.sh (in/run.sh) for a per-package recipe:
#   /src /prev /toolkit /tools /archive /repo /siblings   read-only shares, tags of the same names
#   /entry /run/reproducible.py /run/https-only-apt.sh /run/host-ca.crt   copied from the "in" share
#   the environment build.sh passes (-e), from in/env
#   /run/as-build-user.sh   the guest's own: the recipes run their build and gate steps through it. In a container the launcher
#     answers it with a second container (sparky-os/repo/as-build-user.sh, row 1358), because root there must not hold the
#     open system paths of the build host. The guest has its own kernel: its /proc/sys is the guest's, root in it never sees the
#     host's, so the step runs here with runuser, with the same environment and the same empty standard input.
# /work is the guest's own disk (a build on a shared folder would be slow); at the end the job folder, without the two
# unpacked trees (lc/source and the gate's scratch), goes to the "out" share, as build.sh's WORK would hold it.
# The network is QEMU's user networking (apt and the gate's public archives); then the guest powers off.
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
mount -t proc proc /proc
mount -t sysfs sys /sys
mkdir -p /dev/pts /dev/shm
mount -t devpts devpts /dev/pts
mount -t tmpfs tmpfs /dev/shm
mount -t tmpfs tmpfs /run
mount -t tmpfs tmpfs /tmp
ln -sf /proc/self/fd /dev/fd; ln -sf /proc/self/fd/0 /dev/stdin; ln -sf /proc/self/fd/1 /dev/stdout; ln -sf /proc/self/fd/2 /dev/stderr
hostname buildguest
end() { echo "BUILDGUEST-END $1"; sync; echo o >/proc/sysrq-trigger; sleep 30; }
modprobe virtio_net; modprobe 9pnet_virtio; modprobe 9p
ip link set lo up
dev=$(ls /sys/class/net | grep -v '^lo$' | head -n1)
ip link set "$dev" up && ip addr add 10.0.2.15/24 dev "$dev" && ip route add default via 10.0.2.2 || end network
echo 'nameserver 10.0.2.3' >/etc/resolv.conf
tags() { for f in /sys/bus/virtio/drivers/9pnet_virtio/virtio*/mount_tag; do [ -r "$f" ] && tr -d '\000' <"$f" && echo; done; }
for _ in $(seq 1 300); do tags | grep -qx out && tags | grep -qx in && break; sleep 0.1; done
sleep 1
for t in $(tags); do
	case $t in
	out) mkdir -p /guest-out && mount -t 9p -o trans=virtio,version=9p2000.L,rw,msize=1048576 out /guest-out ;;
	in) mkdir -p /guest-in && mount -t 9p -o trans=virtio,version=9p2000.L,ro in /guest-in ;;
	*) mkdir -p "/$t" && mount -t 9p -o trans=virtio,version=9p2000.L,ro,msize=1048576 "$t" "/$t" ;;
	esac
done
[ -d /guest-out ] && [ -f /guest-in/env ] || end shares
cp /guest-in/entry /entry
cp /guest-in/reproducible.py /guest-in/https-only-apt.sh /guest-in/host-ca.crt /run/
cat >/run/as-build-user.sh <<'STEP'
#!/bin/bash
# as-build-user.sh USER COMMAND... in the build guest: no second container is needed (buildguest-init.sh says why)
user=${1:?the build user} && shift
[ $# -gt 0 ] || { echo "as-build-user: no command" >&2; exit 125; }
[ "$(id -u "$user")" -gt 0 ] || { echo "as-build-user: $user is root or has no account" >&2; exit 125; }
exec runuser -u "$user" -- "$@" </dev/null
STEP
# shellcheck disable=SC1091
. /guest-in/env
mkdir -p /work
echo "build guest: $(uname -r), $(nproc) CPUs, $(awk '/MemTotal/ {print $2}' /proc/meminfo) kB; started $(date -u +%FT%TZ)" >/guest-out/guest.log
# a per-package recipe (recipe-in-guest.sh) brings its own run script; the catalogue's inner script otherwise
if [ -f /guest-in/run.sh ]; then
	bash -c 'sh /run/https-only-apt.sh && bash /guest-in/run.sh > /work/container.log 2>&1'
else
	bash -c 'sh /run/https-only-apt.sh && bash /tools/build-in-container.sh > /work/container.log 2>&1'
fi
st=$?
echo "$st" >/work/exit-status
tar -C /work --exclude=./lc/source --exclude=./link-scratch -cf - . | tar -C /guest-out --no-same-owner -xf -
echo "ended $(date -u +%FT%TZ) with status $st" >>/guest-out/guest.log
end "$st"
