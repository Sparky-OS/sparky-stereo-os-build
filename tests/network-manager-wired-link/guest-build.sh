#!/bin/bash
# Build the row 671 guest: root image (ext4), initramfs and kernel. Debian testing with the edition's NetworkManager
# installed from a published tree (a file: source, the tree's own key, the edition's pin 1001, as an installed
# edition ranks its packages) and the published linux-image package.
# usage: guest-build.sh SCRATCH KERNEL_DEB PUBLISHED_TREE [OUT]   (on the host, DOCKER_HOST set)
# Settings: BASE_IMAGE (debian:testing pinned by its amd64 digest), TOOLS_IMAGE (tools-image.sh), PREFIX, CONTAINER_IDS.
# Writes SCRATCH/OUT/{root.ext4,initrd.gz,vmlinuz,PACKAGES,BUILD-INFO}. Sparky Stereo OS, row 671; the shape of
# row 1016's tests/sparky-stereo-hotspot/guest-build.sh.
set -euo pipefail
S=${1:?scratch}; deb=${2:?linux-image deb}; pub=${3:?published tree}; out=${4:-guest}
L=$(cd "$(dirname "$0")" && pwd)
PREFIX=${PREFIX:-wired-link}
: "${BASE_IMAGE:?a debian:testing image pinned by its amd64 digest}"
: "${TOOLS_IMAGE:?the image tools-image.sh makes}"
IDS=${CONTAINER_IDS:-/dev/null}
HTTPS_ONLY_APT=${HTTPS_ONLY_APT:-$L/../../tools/https-only-apt.sh}
G=$S/$out
mkdir -p "$G"
uid=$(id -u); gid=$(id -g)
gone() {
	if docker inspect "$1" >/dev/null 2>&1; then
		docker inspect -f '{{.Id}}' "$1" >>"$IDS"
		docker rm -f "$1" >/dev/null
	fi
}
trap 'gone ${PREFIX}-guestroot; gone ${PREFIX}-guestimg' EXIT
gone ${PREFIX}-guestroot

# repo.sparkyos.org points nowhere: only the published tree, read from the file system, is used
docker run -d --name ${PREFIX}-guestroot --pull=never --ulimit core=1 --cpus 4 --platform linux/amd64 \
	--add-host repo.sparkyos.org:127.0.0.1 \
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$HTTPS_ONLY_APT":/run/https-only-apt.sh:ro \
	-v "$deb":/run/image.deb:ro -v "$pub":/pub:ro "$BASE_IMAGE" sh -c '
set -e
sh /run/https-only-apt.sh
apt-get update -q >/dev/null
DEBIAN_FRONTEND=noninteractive apt-get -y -q install --no-install-recommends systemd systemd-sysv udev dbus iproute2 \
  kmod ethtool procps iputils-ping util-linux libglib2.0-bin ca-certificates >/var/tmp/apt.log 2>&1 \
  || { tail -20 /var/tmp/apt.log; exit 1; }
mkdir -p /usr/share/keyrings
cp /pub/sparky-stereo-repo.asc /usr/share/keyrings/sparky-stereo-published.asc
printf "Types: deb\nURIs: file:/pub\nSuites: mashtabba\nComponents: main\nSigned-By: /usr/share/keyrings/sparky-stereo-published.asc\n" \
  >/etc/apt/sources.list.d/published.sources
printf "Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n" >/etc/apt/preferences.d/edition
apt-get update -q >/dev/null
DEBIAN_FRONTEND=noninteractive apt-get -y -q install --no-install-recommends network-manager >>/var/tmp/apt.log 2>&1 \
  || { tail -20 /var/tmp/apt.log; exit 1; }
# the published set as a person has it: every package the edition builds is the edition'"'"'s (the pin of 1001 asks
# for it, also where Debian'"'"'s is newer, as Debian'"'"'s GLib 2.90.2-1 was beside the edition'"'"'s 2.90.1-2+stereo3d1+lc1);
# without this the rows'"'"' upgrade plan carries those downgrades and apt-get -y refuses the whole upgrade (exit 100)
DEBIAN_FRONTEND=noninteractive apt-get -y -q --allow-downgrades full-upgrade >>/var/tmp/apt.log 2>&1 \
  || { tail -20 /var/tmp/apt.log; exit 1; }
left=$(apt-get -s full-upgrade | grep -c "^Inst" || true)
[ "$left" = 0 ] || { apt-get -s full-upgrade | grep "^Inst"; echo "the guest is not on the published set: $left packages left"; exit 1; }
mkdir -p /var/tmp/img /usr/lib/modules
dpkg-deb -x /run/image.deb /var/tmp/img
cp -a /var/tmp/img/lib/modules/. /usr/lib/modules/ 2>/dev/null || cp -a /var/tmp/img/usr/lib/modules/. /usr/lib/modules/
cp -a /var/tmp/img/boot/. /boot/
rm -rf /var/tmp/img
rel=$(ls /usr/lib/modules | sort -V | tail -n1)
depmod -a "$rel"
echo "$rel" >/boot/WL671-REL
dpkg-query -W -f="\${Package}:\${Architecture} \${Version}\n" network-manager libnm0 systemd udev ethtool dbus base-files dpkg libglib2.0-0t64 >/boot/WL671-PACKAGES
# offline from here: Debian'"'"'s sources are set aside so apt reads only the file sources the rows add
mv /etc/apt/sources.list.d/debian.sources /etc/apt/debian.sources.offline
apt-get clean; rm -rf /var/lib/apt/lists/*
mkdir -p /kit /stage /results /pub /var/lib/wl671
cat >/usr/local/sbin/wl671-mounts <<\MEOF
#!/bin/bash
# the 9p shares are probed asynchronously: wait until the transport lists kit and results, then mount what is there
modprobe 9pnet_virtio; modprobe 9p
tags() { for f in /sys/bus/virtio/drivers/9pnet_virtio/virtio*/mount_tag; do [ -r "$f" ] && tr -d "\000" <"$f" && echo; done; }
for _ in $(seq 1 300); do
	t=$(tags)
	echo "$t" | grep -qx kit && echo "$t" | grep -qx results && break
	sleep 0.1
done
t=$(tags)
for m in kit pub stage; do
	mountpoint -q /$m || ! echo "$t" | grep -qx $m || mount -t 9p -o trans=virtio,version=9p2000.L,ro $m /$m
done
mountpoint -q /results || mount -t 9p -o trans=virtio,version=9p2000.L,rw results /results
MEOF
chmod 755 /usr/local/sbin/wl671-mounts
# a card that comes up with negotiation off (its MAC in wl671.preset= on the kernel line): set by udev as it appears,
# before NetworkManager takes the device (NetworkManager waits for udev to finish the device)
cat >/usr/local/sbin/wl671-preset <<\PEOF
#!/bin/sh
# usage: wl671-preset IFNAME (from udev); sets 100 Mbit/s full duplex without negotiation when the MAC is listed
mac=$(cat /sys/class/net/"$1"/address 2>/dev/null) || exit 0
for w in $(cat /proc/cmdline); do
	case $w in wl671.preset=*) list=${w#wl671.preset=} ;; esac
done
case ",${list:-}," in *",$mac,"*) /usr/sbin/ethtool -s "$1" autoneg off speed 100 duplex full; echo "wl671-preset: $1 ($mac) exit $?" >/dev/kmsg ;; esac
exit 0
PEOF
chmod 755 /usr/local/sbin/wl671-preset
echo "ACTION==\"add\", SUBSYSTEM==\"net\", KERNEL!=\"lo\", RUN+=\"/usr/local/sbin/wl671-preset \$name\"" >/etc/udev/rules.d/90-wl671-preset.rules
# a card hidden from the start (its MAC in wl671.hide=): its PCI function is removed before NetworkManager starts;
# a row brings it back with a PCI rescan, so NetworkManager meets a wired interface it has never seen
cat >/usr/local/sbin/wl671-hide <<\HEOF
#!/bin/sh
udevadm settle -t 30
for w in $(cat /proc/cmdline); do
	case $w in wl671.hide=*) list=${w#wl671.hide=} ;; esac
done
for d in /sys/class/net/*; do
	mac=$(cat "$d/address")
	case ",${list:-}," in *",$mac,"*) pci=$(readlink -f "$d/device"); echo 1 >"$pci/remove"; echo "wl671-hide: $mac ($pci) removed" >/dev/kmsg ;; esac
done
exit 0
HEOF
chmod 755 /usr/local/sbin/wl671-hide
cat >/etc/systemd/system/wl671-hide.service <<EOF
[Unit]
Description=row 671: hide a card until a row brings it
DefaultDependencies=no
After=systemd-udev-trigger.service systemd-udevd.service
Before=NetworkManager.service network-pre.target
Wants=network-pre.target
[Service]
Type=oneshot
ExecStart=/usr/local/sbin/wl671-hide
[Install]
WantedBy=multi-user.target
EOF
ln -sf /etc/systemd/system/wl671-hide.service /etc/systemd/system/multi-user.target.wants/wl671-hide.service
mkdir -p /etc/NetworkManager/conf.d
# logging only: the device and settings domains say what NetworkManager does with the link and the default profile
printf "[connectivity]\nenabled=false\n[logging]\nlevel=INFO\ndomains=DEVICE:DEBUG,SETTINGS:TRACE\n" >/etc/NetworkManager/conf.d/90-wl671.conf
cat >/etc/systemd/system/wl671-proof.service <<EOF
[Unit]
Description=row 671 proof
After=NetworkManager.service network.target
Wants=NetworkManager.service
[Service]
Type=oneshot
ExecStartPre=/usr/local/sbin/wl671-mounts
ExecStart=/bin/bash /kit/guest/proof.sh
StandardOutput=journal+console
StandardError=journal+console
TimeoutStartSec=3600
[Install]
WantedBy=multi-user.target
EOF
ln -sf /etc/systemd/system/wl671-proof.service /etc/systemd/system/multi-user.target.wants/wl671-proof.service
for u in apt-daily.timer apt-daily-upgrade.timer e2scrub_all.timer fstrim.timer; do ln -sf /dev/null /etc/systemd/system/$u; done
echo guest >/etc/hostname
: >/etc/machine-id
echo GUEST-ROOT-OK'
docker wait ${PREFIX}-guestroot >/dev/null
docker logs ${PREFIX}-guestroot 2>&1 | tail -3
docker logs ${PREFIX}-guestroot 2>&1 | grep -q GUEST-ROOT-OK || { echo "guest root build failed"; exit 1; }
docker export ${PREFIX}-guestroot >"$G/root.tar"
docker cp ${PREFIX}-guestroot:/boot/WL671-PACKAGES "$G/PACKAGES"
gone ${PREFIX}-guestroot

# the ext4 image: extracted as root inside a throwaway container, the files handed back to the lane's user
docker run -d --name ${PREFIX}-guestimg --pull=never --ulimit core=1 --cpus 4 --network none -v "$G":/g "$TOOLS_IMAGE" sh -c "
set -e
mkdir /r && tar -xf /g/root.tar -C /r
rm -f /g/root.ext4
mke2fs -q -t ext4 -L guestroot -d /r /g/root.ext4 4G
rel=\$(cat /r/boot/WL671-REL)
cp /r/boot/vmlinuz-\$rel /g/vmlinuz
# initramfs: busybox and the modules that reach the root disk (virtio_blk, ext4 and what they need)
mkdir -p /i/bin /i/dev /i/proc /i/sys /i/newroot /i/mods
cp /bin/busybox /i/bin/busybox
modprobe -d /r -S \$rel -a --show-depends virtio_blk ext4 | awk '\$1 == \"insmod\" {print \$2}' >/i/order.txt
n=0
while read -r f; do f=\${f#/r}; n=\$((n+1)); b=\$(printf '%02d' \$n)-\$(basename \"\$f\" .xz); case \$f in *.xz) xz -dc \"/r\$f\" >/i/mods/\$b ;; *.zst) zstd -qdc \"/r\$f\" >/i/mods/\$b ;; *) cp \"/r\$f\" /i/mods/\$b ;; esac; done </i/order.txt
cat >/i/init <<'EOF'
#!/bin/busybox sh
/bin/busybox mount -t proc proc /proc
/bin/busybox mount -t sysfs sys /sys
/bin/busybox mount -t devtmpfs dev /dev
for m in /mods/*; do /bin/busybox insmod \$m 2>/dev/null; done
for i in \$(/bin/busybox seq 1 50); do [ -b /dev/vda ] && break; /bin/busybox sleep 0.1; done
/bin/busybox mount -t ext4 -o rw /dev/vda /newroot || { echo 'initramfs: cannot mount /dev/vda'; exec /bin/busybox sh; }
/bin/busybox umount /proc /sys
/bin/busybox mount --move /dev /newroot/dev
exec /bin/busybox switch_root /newroot /sbin/init
EOF
chmod +x /i/init
(cd /i && find . | cpio -o -H newc --quiet | gzip -9 >/g/initrd.gz)
chown $uid:$gid /g/root.ext4 /g/vmlinuz /g/initrd.gz
echo GUEST-IMG-OK"
docker wait ${PREFIX}-guestimg >/dev/null
docker logs ${PREFIX}-guestimg 2>&1 | tail -3
docker logs ${PREFIX}-guestimg 2>&1 | grep -q GUEST-IMG-OK || { echo "guest image build failed"; exit 1; }
gone ${PREFIX}-guestimg
rm -f "$G/root.tar"
{
	echo "built $(date -u +%FT%TZ) from $(basename "$deb") ($(sha256sum "$deb" | cut -c1-64)) and the tree $pub"
	sha256sum "$G/root.ext4" "$G/initrd.gz" "$G/vmlinuz" | sed "s#$G/##"
	cat "$G/PACKAGES"
} >"$G/BUILD-INFO"
cat "$G/BUILD-INFO"
