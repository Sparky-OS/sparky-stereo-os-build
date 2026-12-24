#!/bin/bash
# Build the kit's proof guest: root image (ext4), initramfs and kernel, from the published linux-image package.
# usage: guest-build.sh SCRATCH KERNEL [OUT]    (run on the host with DOCKER_HOST set to the container socket)
#   KERNEL: a linux-image .deb (ours), or debian:SUITE (testing, unstable, stable): Debian's own linux-image-amd64 and
#   firmware-mediatek from that suite of the archive, in the same userland (the kernel is the variable).
# Writes SCRATCH/OUT/{root.ext4,initrd.gz,vmlinuz} (OUT default guest). Containers: mt1019-guestroot (root inside, apt with
# the https-only helper), mt1019-guestimg (root, writes the image then hands it to the calling user).
set -euo pipefail
S=${1:?scratch}; kern=${2:?linux-image deb or debian:SUITE}; out=${3:-guest}
L=$(cd "$(dirname "$0")/.." && pwd)
G=$S/$out
case $kern in
debian:*) suite=${kern#debian:}; deb=/dev/null ;;
*) suite=""; deb=$kern ;;
esac
mkdir -p "$G"
uid=$(id -u); gid=$(id -g)
note_id() { docker inspect -f '{{.Id}}' "$1" >>"$L/.container-ids"; }

docker rm -f mt1019-guestroot >/dev/null 2>&1 || true
docker run --pull=never -d --name mt1019-guestroot --ulimit core=1 --platform linux/amd64 \
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v /K3D/partners/https-only-apt.sh:/run/https-only-apt.sh:ro \
	-e SUITE="$suite" -v "$deb":/run/image.deb:ro mt1019-base:testing-20261123 sh -c '
set -e
sh /run/https-only-apt.sh
apt-get update -q >/dev/null
DEBIAN_FRONTEND=noninteractive apt-get -y -q install --no-install-recommends systemd systemd-sysv udev dbus \
  network-manager wpasupplicant hostapd iw iproute2 kmod python3 dnsmasq-base nftables procps util-linux \
  >/var/tmp/apt.log 2>&1 || { tail -20 /var/tmp/apt.log; exit 1; }
if [ -n "$SUITE" ]; then
  echo "deb https://deb.debian.org/debian $SUITE main non-free-firmware" >/etc/apt/sources.list.d/mt1019-kernel.list
  apt-get update -q >/dev/null
  DEBIAN_FRONTEND=noninteractive apt-get -y -q install --no-install-recommends -t "$SUITE" linux-image-amd64 firmware-mediatek \
    >>/var/tmp/apt.log 2>&1 || { tail -20 /var/tmp/apt.log; exit 1; }
  rel=$(ls /usr/lib/modules | sort -V | tail -n1)
  dpkg-query -W -f="\${Package} \${Version}\n" linux-image-amd64 "linux-image-$rel" firmware-mediatek >/boot/MT1019-PACKAGES
else
  mkdir -p /var/tmp/img /usr/lib/modules
  dpkg-deb -x /run/image.deb /var/tmp/img
  cp -a /var/tmp/img/lib/modules/. /usr/lib/modules/
  cp -a /var/tmp/img/boot/. /boot/
  rm -rf /var/tmp/img
  rel=$(ls /usr/lib/modules | sort -V | tail -n1)
fi
depmod -a "$rel"
echo "$rel" >/boot/MT1019-REL
apt-get clean; rm -rf /var/lib/apt/lists/*
mkdir -p /kit /sets /results
cat >/usr/local/sbin/mt1019-mounts <<\MEOF
#!/bin/bash
# the 9p shares are probed asynchronously: wait until the transport lists kit and results (the proof also has sets,
# a card run also has card), give the rest a moment, then mount what is there
modprobe 9pnet_virtio; modprobe 9p
tags() { for f in /sys/bus/virtio/drivers/9pnet_virtio/virtio*/mount_tag; do [ -r "$f" ] && tr -d "\000" <"$f" && echo; done; }
for _ in $(seq 1 300); do
	t=$(tags)
	echo "$t" | grep -qx kit && echo "$t" | grep -qx results && break
	sleep 0.1
done
sleep 1
t=$(tags)
mkdir -p /card
mount -t 9p -o trans=virtio,version=9p2000.L,ro kit /kit
mount -t 9p -o trans=virtio,version=9p2000.L,rw results /results
! echo "$t" | grep -qx sets || mount -t 9p -o trans=virtio,version=9p2000.L,ro sets /sets
! echo "$t" | grep -qx card || mount -t 9p -o trans=virtio,version=9p2000.L,rw card /card
MEOF
chmod 755 /usr/local/sbin/mt1019-mounts
echo "options mac80211_hwsim radios=3 regtest=5" >/etc/modprobe.d/mt1019.conf

mkdir -p /etc/NetworkManager/conf.d
cat >/etc/NetworkManager/conf.d/90-mt1019.conf <<EOF
[keyfile]
unmanaged-devices=*,except:interface-name:wlan0,except:driver:mt7921e
[connectivity]
enabled=false
EOF
cat >/etc/systemd/system/mt1019-proof.service <<EOF
[Unit]
Description=row 1019 kit proof
After=NetworkManager.service network.target
Wants=NetworkManager.service
[Service]
Type=oneshot
ExecStartPre=/usr/local/sbin/mt1019-mounts
ExecStart=/bin/bash /kit/guest/proof.sh
StandardOutput=journal+console
StandardError=journal+console
TimeoutStartSec=1800
[Install]
WantedBy=multi-user.target
EOF
ln -sf /etc/systemd/system/mt1019-proof.service /etc/systemd/system/multi-user.target.wants/mt1019-proof.service
for u in apt-daily.timer apt-daily-upgrade.timer e2scrub_all.timer fstrim.timer; do ln -sf /dev/null /etc/systemd/system/$u; done
echo guest >/etc/hostname
: >/etc/machine-id
echo GUEST-ROOT-OK'
docker wait mt1019-guestroot >/dev/null
docker logs mt1019-guestroot 2>&1 | tail -3
docker logs mt1019-guestroot 2>&1 | grep -q GUEST-ROOT-OK || { echo "guest root build failed"; exit 1; }
docker export mt1019-guestroot >"$G/root.tar"
note_id mt1019-guestroot
docker rm mt1019-guestroot >/dev/null

# the ext4 image: extracted as root inside a throwaway container, the image file handed back to the calling user
docker rm -f mt1019-guestimg >/dev/null 2>&1 || true
docker run --pull=never -d --name mt1019-guestimg --ulimit core=1 --network none -v "$G":/g mt1019-tools:forky sh -c "
set -e
mkdir /r && tar -xf /g/root.tar -C /r
rm -f /g/root.ext4
mke2fs -q -t ext4 -L guestroot -d /r /g/root.ext4 3G
rel=\$(cat /r/boot/MT1019-REL)
cp /r/boot/vmlinuz-\$rel /g/vmlinuz
cp /r/boot/MT1019-* /g/ 2>/dev/null || true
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
docker wait mt1019-guestimg >/dev/null
docker logs mt1019-guestimg 2>&1 | tail -3
docker logs mt1019-guestimg 2>&1 | grep -q GUEST-IMG-OK || { echo "guest image build failed"; exit 1; }
note_id mt1019-guestimg
docker rm mt1019-guestimg >/dev/null
rm -f "$G/root.tar"
{
	echo "built $(date -u +%FT%TZ) from $(basename "$deb") ($(sha256sum "$deb" | cut -c1-64))"
	sha256sum "$G/root.ext4" "$G/initrd.gz" "$G/vmlinuz" | sed "s#$G/##"
} >"$G/BUILD-INFO"
cat "$G/BUILD-INFO"
