#!/bin/bash
# Build the row 1016 proof guest: root image (ext4), initramfs and kernel, from the published linux-image package.
# usage: guest-build.sh SCRATCH KERNEL_DEB PROBLEMS_DEB [OUT]   (on the host, DOCKER_HOST set to the lane's socket)
# Sparky Stereo OS, row 1016; modeled on row 1019's tools/guest-build.sh (lane mt7922-frames-1019). The guest has what a hotspot meets on a person's
# machine: NetworkManager and wpa_supplicant as Debian ships them, Docker (Debian's docker.io, which sets the FORWARD
# policy to drop), polkit, hostapd for the other networks, the upstream-signed regulatory database with Brazil's domain
# (so 5 GHz 149-165 may serve, as on the station's card), and the published problems engine.
# Writes SCRATCH/OUT/{root.ext4,initrd.gz,vmlinuz,BUILD-INFO}. Containers: ${PREFIX}-guestroot, ${PREFIX}-guestimg.
set -euo pipefail
S=${1:?scratch}; deb=${2:?linux-image deb}; problems=${3:?sparky-stereo-problems deb}; out=${4:-guest}
L=$(cd "$(dirname "$0")" && pwd)
PREFIX=${PREFIX:-hotspot-proof}
: "${BASE_IMAGE:?a debian:testing image pinned by its amd64 digest}"
: "${TOOLS_IMAGE:?an image with qemu-system-x86, e2fsprogs, busybox-static, cpio, kmod, xz-utils and zstd}"
IDS=${CONTAINER_IDS:-/dev/null}
HTTPS_ONLY_APT=${HTTPS_ONLY_APT:-$L/../../tools/https-only-apt.sh}
G=$S/$out
mkdir -p "$G"
uid=$(id -u); gid=$(id -g)
note_id() { docker inspect -f '{{.Id}}' "$1" >>"$IDS"; }

docker rm -f ${PREFIX}-guestroot >/dev/null 2>&1 || true
docker run --pull=never -d --name ${PREFIX}-guestroot --ulimit core=1 --cpus 4 --platform linux/amd64 \
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$HTTPS_ONLY_APT":/run/https-only-apt.sh:ro \
	-v "$deb":/run/image.deb:ro -v "$problems":/run/problems.deb:ro "$BASE_IMAGE" sh -c '
set -e
sh /run/https-only-apt.sh
apt-get update -q >/dev/null
DEBIAN_FRONTEND=noninteractive apt-get -y -q install --no-install-recommends systemd systemd-sysv udev dbus \
  network-manager wpasupplicant hostapd iw iproute2 kmod python3 dnsmasq-base nftables iptables docker.io \
  polkitd pkexec wireless-regdb procps util-linux iputils-ping libglib2.0-bin ca-certificates firewalld ufw \
  >/var/tmp/apt.log 2>&1 || { tail -20 /var/tmp/apt.log; exit 1; }
# the firewalls a person may have, off at boot: the firewalld and ufw cases start their own (continuation 2)
rm -f /etc/systemd/system/multi-user.target.wants/firewalld.service /etc/systemd/system/dbus-org.fedoraproject.FirewallD1.service
sed -i "s/^ENABLED=.*/ENABLED=no/" /etc/ufw/ufw.conf
DEBIAN_FRONTEND=noninteractive apt-get -y -q install --no-install-recommends /run/problems.deb >>/var/tmp/apt.log 2>&1 \
  || { tail -20 /var/tmp/apt.log; exit 1; }
mkdir -p /var/tmp/img /usr/lib/modules
dpkg-deb -x /run/image.deb /var/tmp/img
cp -a /var/tmp/img/lib/modules/. /usr/lib/modules/ 2>/dev/null || cp -a /var/tmp/img/usr/lib/modules/. /usr/lib/modules/
cp -a /var/tmp/img/boot/. /boot/
rm -rf /var/tmp/img
rel=$(ls /usr/lib/modules | sort -V | tail -n1)
depmod -a "$rel"
echo "$rel" >/boot/HS1016-REL
update-alternatives --set regulatory.db /lib/firmware/regulatory.db-upstream
dpkg-query -W -f="\${Package} \${Version}\n" network-manager wpasupplicant hostapd docker.io iptables nftables polkitd \
  pkexec wireless-regdb sparky-stereo-problems firewalld ufw >/boot/HS1016-PACKAGES
apt-get clean; rm -rf /var/lib/apt/lists/*
mkdir -p /kit /stage /results
cat >/usr/local/sbin/hs1016-mounts <<\MEOF
#!/bin/bash
# the 9p shares are probed asynchronously: wait until the transport lists kit and results, then mount what is there
modprobe 9pnet_virtio; modprobe 9p
tags() { for f in /sys/bus/virtio/drivers/9pnet_virtio/virtio*/mount_tag; do [ -r "$f" ] && tr -d "\000" <"$f" && echo; done; }
for _ in $(seq 1 300); do
	t=$(tags)
	echo "$t" | grep -qx kit && echo "$t" | grep -qx results && break
	sleep 0.1
done
sleep 1
t=$(tags)
mount -t 9p -o trans=virtio,version=9p2000.L,ro kit /kit
mount -t 9p -o trans=virtio,version=9p2000.L,rw results /results
! echo "$t" | grep -qx stage || mount -t 9p -o trans=virtio,version=9p2000.L,ro stage /stage
MEOF
chmod 755 /usr/local/sbin/hs1016-mounts
echo "options mac80211_hwsim radios=6" >/etc/modprobe.d/hs1016-hwsim.conf
echo "options cfg80211 ieee80211_regdom=BR" >/etc/modprobe.d/hs1016-regdom.conf
mkdir -p /etc/NetworkManager/conf.d
cat >/etc/NetworkManager/conf.d/90-hs1016.conf <<EOF
[keyfile]
unmanaged-devices=*,except:interface-name:wlan0
[connectivity]
enabled=false
EOF
cat >/etc/systemd/system/hs1016-proof.service <<EOF
[Unit]
Description=row 1016 proof
After=NetworkManager.service network.target docker.service polkit.service
Wants=NetworkManager.service
[Service]
Type=oneshot
ExecStartPre=/usr/local/sbin/hs1016-mounts
ExecStart=/bin/bash /kit/guest/proof.sh
StandardOutput=journal+console
StandardError=journal+console
TimeoutStartSec=3600
[Install]
WantedBy=multi-user.target
EOF
ln -sf /etc/systemd/system/hs1016-proof.service /etc/systemd/system/multi-user.target.wants/hs1016-proof.service
for u in apt-daily.timer apt-daily-upgrade.timer e2scrub_all.timer fstrim.timer hostapd.service; do ln -sf /dev/null /etc/systemd/system/$u; done
echo guest >/etc/hostname
: >/etc/machine-id
echo GUEST-ROOT-OK'
docker wait ${PREFIX}-guestroot >/dev/null
docker logs ${PREFIX}-guestroot 2>&1 | tail -3
docker logs ${PREFIX}-guestroot 2>&1 | grep -q GUEST-ROOT-OK || { echo "guest root build failed"; exit 1; }
docker export ${PREFIX}-guestroot >"$G/root.tar"
docker cp ${PREFIX}-guestroot:/boot/HS1016-PACKAGES "$G/PACKAGES" 2>/dev/null || true
note_id ${PREFIX}-guestroot
docker rm ${PREFIX}-guestroot >/dev/null

# the ext4 image: extracted as root inside a throwaway container, the image file handed back to the lane's user
docker rm -f ${PREFIX}-guestimg >/dev/null 2>&1 || true
docker run --pull=never -d --name ${PREFIX}-guestimg --ulimit core=1 --network none -v "$G":/g "$TOOLS_IMAGE" sh -c "
set -e
mkdir /r && tar -xf /g/root.tar -C /r
rm -f /g/root.ext4
mke2fs -q -t ext4 -L guestroot -d /r /g/root.ext4 4G
rel=\$(cat /r/boot/HS1016-REL)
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
note_id ${PREFIX}-guestimg
docker rm ${PREFIX}-guestimg >/dev/null
rm -f "$G/root.tar"
{
	echo "built $(date -u +%FT%TZ) from $(basename "$deb") ($(sha256sum "$deb" | cut -c1-64)) and $(basename "$problems")"
	sha256sum "$G/root.ext4" "$G/initrd.gz" "$G/vmlinuz" | sed "s#$G/##"
	cat "$G/PACKAGES" 2>/dev/null
} >"$G/BUILD-INFO"
cat "$G/BUILD-INFO"
