#!/bin/bash
# The build guest for a recipe whose Lean Code gate needs bubblewrap (user namespaces and a proc mount); row 1016.
# In a container that needs seccomp, AppArmor and the system paths unconfined (skill lean-code, lessons 2026-11), which
# this lane's brief forbids; a QEMU guest with the edition's own kernel gives bubblewrap a real kernel instead, and the
# container that runs QEMU stays confined (only /dev/kvm passed).
# usage: buildguest-build.sh SCRATCH KERNEL_DEB [OUT]   (writes SCRATCH/OUT/{root.ext4,initrd.gz,vmlinuz,BUILD-INFO})
# PLATFORM (default linux/amd64) is the root's architecture: linux/386 gives the i386 root an i386 twin is built in
# (twin-in-guest.sh); the edition kernel runs 32-bit programs (CONFIG_IA32_EMULATION), so the same kernel boots it.
# The root is ${BUILD_IMAGE:?a debian:testing image with build-essential and python3} (Debian testing at the snapshot of 2026-11-23 with build-essential and python3) plus
# devscripts (the recipe names it), bubblewrap, iproute2 and kmod, and the kernel's modules; /sbin/init is the build
# script below (the guest exists to run one recipe build and power off). Containers: ${PREFIX}-bgroot, ${PREFIX}-bgimg.
set -euo pipefail
: "${DOCKER_HOST:?the Docker socket to use}"; export DOCKER_HOST
PREFIX=${PREFIX:-recipeguest}
S=${1:?scratch}; deb=${2:?linux-image deb}; out=${3:-buildguest}
# a missing file given to docker -v becomes an empty directory made by the daemon (as root) at that path, inside whatever
# tree holds it (row 602: a published tree gained one), and the build then fails on "cannot read archive magic"
[ -f "$deb" ] || { echo "buildguest-build.sh: $deb is not a file" >&2; exit 1; }
CONTAINER_IDS=${CONTAINER_IDS:-/dev/null}
G=$S/$out
mkdir -p "$G"
uid=$(id -u); gid=$(id -g)
note_id() { docker inspect -f '{{.Id}}' "$1" >>"$CONTAINER_IDS"; }

docker rm -f ${PREFIX}-bgroot >/dev/null 2>&1 || true
docker run -d --name ${PREFIX}-bgroot --pull=never --ulimit core=1 --cpus 4 --platform "${PLATFORM:-linux/amd64}" \
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$(cd "$(dirname "$0")/.." && pwd)/https-only-apt.sh":/run/https-only-apt.sh:ro \
	-v "$deb":/run/image.deb:ro -v "$(cd "$(dirname "$0")" && pwd)/buildguest-init.sh":/run/buildguest-init.sh:ro ${BUILD_IMAGE:?a debian:testing image with build-essential and python3} sh -c '
set -e
sh /run/https-only-apt.sh
apt-get update -q >/dev/null
DEBIAN_FRONTEND=noninteractive apt-get -y -q install --no-install-recommends devscripts bubblewrap iproute2 kmod \
  >/var/tmp/apt.log 2>&1 || { tail -20 /var/tmp/apt.log; exit 1; }
mkdir -p /var/tmp/img /usr/lib/modules
dpkg-deb -x /run/image.deb /var/tmp/img
cp -a /var/tmp/img/lib/modules/. /usr/lib/modules/ 2>/dev/null || cp -a /var/tmp/img/usr/lib/modules/. /usr/lib/modules/
cp -a /var/tmp/img/boot/. /boot/
rm -rf /var/tmp/img
rel=$(ls /usr/lib/modules | sort -V | tail -n1)
depmod -a "$rel"
echo "$rel" >/boot/HS1016-REL
install -m 755 /run/buildguest-init.sh /usr/local/sbin/recipe-buildinit
rm -f /sbin/init && ln -s /usr/local/sbin/recipe-buildinit /sbin/init
dpkg-query -W -f="\${Package} \${Version}\n" build-essential devscripts dpkg-dev bubblewrap python3 >/boot/HS1016-PACKAGES
apt-get clean; rm -rf /var/lib/apt/lists/*
echo buildguest >/etc/hostname
echo BG-ROOT-OK'
docker wait ${PREFIX}-bgroot >/dev/null
docker logs ${PREFIX}-bgroot 2>&1 | tail -3
docker logs ${PREFIX}-bgroot 2>&1 | grep -q BG-ROOT-OK || { echo "build guest root failed"; exit 1; }
docker export ${PREFIX}-bgroot >"$G/root.tar"
docker cp ${PREFIX}-bgroot:/boot/HS1016-PACKAGES "$G/PACKAGES" 2>/dev/null || true
note_id ${PREFIX}-bgroot
docker rm ${PREFIX}-bgroot >/dev/null

# the ext4 image (16 GiB, sparse) and the same small initramfs as the proof guest (virtio_blk, ext4, switch_root):
# INITRD_DIR names a proof guest whose initrd.gz and vmlinuz match KERNEL_DEB; without it the initramfs is made here
# as tests/sparky-stereo-hotspot/guest-build.sh makes it (row 1012), with busybox-static, cpio, kmod, xz-utils and zstd
# in TOOLS_IMAGE: busybox and the modules that reach the root disk
docker rm -f ${PREFIX}-bgimg >/dev/null 2>&1 || true
PG=()
[ -z "${INITRD_DIR:-}" ] || PG=(-v "$INITRD_DIR":/pg:ro)
docker run -d --name ${PREFIX}-bgimg --pull=never --ulimit core=1 --network none -v "$G":/g "${PG[@]}" -v "$(cd "$(dirname "$0")" && pwd)/buildguest-initramfs.sh":/run/initramfs.sh:ro \
	${TOOLS_IMAGE:?an image with qemu-system-x86, e2fsprogs and tar} sh -c "
set -e
mkdir /r && tar -xf /g/root.tar -C /r
rm -f /g/root.ext4
mke2fs -q -t ext4 -L buildroot -d /r /g/root.ext4 16G
rel=\$(cat /r/boot/HS1016-REL)
cp /r/boot/vmlinuz-\$rel /g/vmlinuz
if [ -d /pg ]; then cmp -s /g/vmlinuz /pg/vmlinuz && cp /pg/initrd.gz /g/initrd.gz; else sh /run/initramfs.sh /r \$rel /g/initrd.gz; fi
chown $uid:$gid /g/root.ext4 /g/vmlinuz /g/initrd.gz
echo BG-IMG-OK"
docker wait ${PREFIX}-bgimg >/dev/null
docker logs ${PREFIX}-bgimg 2>&1 | tail -3
docker logs ${PREFIX}-bgimg 2>&1 | grep -q BG-IMG-OK || { echo "build guest image failed"; exit 1; }
[ -s "$G/initrd.gz" ] || { echo "the proof guest's initramfs is for another kernel: build it with guest-build.sh first"; exit 1; }
note_id ${PREFIX}-bgimg
docker rm ${PREFIX}-bgimg >/dev/null
rm -f "$G/root.tar"
{
	echo "built $(date -u +%FT%TZ) from ${BUILD_IMAGE:?a debian:testing image with build-essential and python3} (${PLATFORM:-linux/amd64}) and $(basename "$deb") ($(sha256sum "$deb" | cut -c1-64))"
	sha256sum "$G/root.ext4" "$G/initrd.gz" "$G/vmlinuz" | sed "s#$G/##"
	cat "$G/PACKAGES" 2>/dev/null
} >"$G/BUILD-INFO"
cat "$G/BUILD-INFO"
