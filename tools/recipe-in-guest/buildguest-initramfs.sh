#!/bin/sh
# The build guest's initramfs when no proof guest's is named (row 1012): busybox and the modules that reach the root
# disk (virtio_blk, ext4 and what they need), as tests/sparky-stereo-hotspot/guest-build.sh makes it.
# usage: buildguest-initramfs.sh ROOT KERNEL_RELEASE OUT.gz   (in TOOLS_IMAGE: busybox-static, cpio, kmod, xz-utils, zstd)
set -eu
R=${1:?the guest root}; rel=${2:?the kernel release}; out=${3:?the initramfs to write}
I=$(mktemp -d)
mkdir -p "$I/bin" "$I/dev" "$I/proc" "$I/sys" "$I/newroot" "$I/mods"
cp /bin/busybox "$I/bin/busybox"
modprobe -d "$R" -S "$rel" -a --show-depends virtio_blk ext4 | awk '$1 == "insmod" {print $2}' >"$I/order.txt"
n=0
while read -r f; do
	f=${f#"$R"}
	n=$((n + 1))
	b=$(printf '%02d' "$n")-$(basename "$f" .xz)
	case $f in
	*.xz) xz -dc "$R$f" >"$I/mods/$b" ;;
	*.zst) zstd -qdc "$R$f" >"$I/mods/$b" ;;
	*) cp "$R$f" "$I/mods/$b" ;;
	esac
done <"$I/order.txt"
cat >"$I/init" <<'INIT'
#!/bin/busybox sh
/bin/busybox mount -t proc proc /proc
/bin/busybox mount -t sysfs sys /sys
/bin/busybox mount -t devtmpfs dev /dev
for m in /mods/*; do /bin/busybox insmod $m 2>/dev/null; done
for i in $(/bin/busybox seq 1 50); do [ -b /dev/vda ] && break; /bin/busybox sleep 0.1; done
/bin/busybox mount -t ext4 -o rw /dev/vda /newroot || { echo 'initramfs: cannot mount /dev/vda'; exec /bin/busybox sh; }
/bin/busybox umount /proc /sys
/bin/busybox mount --move /dev /newroot/dev
exec /bin/busybox switch_root /newroot /sbin/init
INIT
chmod +x "$I/init"
(cd "$I" && find . | cpio -o -H newc --quiet | gzip -9 >"$out")
rm -rf "$I"
