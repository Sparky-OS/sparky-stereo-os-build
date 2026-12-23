#!/bin/bash
# Row 1016, continuation 2: the guest for the network applet as a person meets it. The proof guest's air and tools
# (mac80211_hwsim, NetworkManager, hostapd, the problems engine) plus a real Plasma Wayland session from the
# edition's published tree (pinned first, as on an edition system; Debian testing and deb-multimedia beside it):
# SDDM logs "person" in by itself (a logind session on seat0, active, local: what polkit's "active" means), KWin on
# the virtual display (virtio-vga), the session's programs on Mesa's software renderer. The published plasma-nm is
# installed (the red); the stage's packages are installed later by the run, through the command channel.
# usage: plasmaguest-build.sh SCRATCH KERNEL_DEB [OUT]   (writes SCRATCH/OUT/{root.ext4,initrd.gz,vmlinuz,BUILD-INFO})
# Containers: hs1016-pgroot, hs1016-pgimg.
set -euo pipefail
export DOCKER_HOST=${DOCKER_HOST:-unix:///K3D/partners/queue/hotspot-links-the-phone-1016/docker.sock}
S=${1:?scratch}; deb=${2:?linux-image deb}; out=${3:-plasmaguest}
L=$(cd "$(dirname "$0")/.." && pwd)
G=$S/$out
mkdir -p "$G"
uid=$(id -u); gid=$(id -g)
note_id() { docker inspect -f '{{.Id}}' "$1" >>"$L/.container-ids"; }
REPO=$(readlink -f /var/tmp/sparky-repo-current)

docker rm -f hs1016-pgroot >/dev/null 2>&1 || true
docker run --pull=never -d --name hs1016-pgroot --ulimit core=1 --cpus 4 --platform linux/amd64 \
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v /K3D/partners/https-only-apt.sh:/run/https-only-apt.sh:ro \
	-v "$deb":/run/image.deb:ro -v "$REPO":/repo:ro -v "$S/archive":/archive:ro \
	-v "$L/kit/guest/plasma-setup.sh":/run/plasma-setup.sh:ro hs1016-base:testing-20261130 sh -c '
set -e
sh /run/https-only-apt.sh
printf "Types: deb\nURIs: file:/repo\nSuites: mashtabba\nComponents: main\nSigned-By: /archive/sparky-stereo-repo.asc\n" >/etc/apt/sources.list.d/edition.sources
printf "Types: deb\nURIs: https://www.deb-multimedia.org\nSuites: forky\nComponents: main non-free\nSigned-By: /archive/deb-multimedia-keyring.gpg\n" >/etc/apt/sources.list.d/multimedia.sources
printf "Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n" >/etc/apt/preferences.d/edition
apt-get update -q >/dev/null
DEBIAN_FRONTEND=noninteractive apt-get -y -q install --no-install-recommends systemd systemd-sysv udev dbus dbus-user-session \
  network-manager wpasupplicant hostapd iw iproute2 kmod python3 dnsmasq-base nftables iptables \
  polkitd pkexec wireless-regdb procps util-linux iputils-ping libglib2.0-bin ca-certificates locales \
  sddm plasma-desktop plasma-workspace kwin-wayland plasma-nm systemsettings kde-cli-tools polkit-kde-agent-1 \
  xwayland breeze fonts-noto-core fonts-noto-cjk mesa-utils libegl-mesa0 libgl1-mesa-dri sparky-stereo-problems \
  >/var/tmp/apt.log 2>&1 || { tail -30 /var/tmp/apt.log; exit 1; }
for l in en_US pl_PL pt_BR fr_FR de_DE es_ES ja_JP ko_KR zh_CN zh_TW; do localedef -i "$l" -f UTF-8 "$l.UTF-8"; done
mkdir -p /var/tmp/img /usr/lib/modules
dpkg-deb -x /run/image.deb /var/tmp/img
cp -a /var/tmp/img/lib/modules/. /usr/lib/modules/ 2>/dev/null || cp -a /var/tmp/img/usr/lib/modules/. /usr/lib/modules/
cp -a /var/tmp/img/boot/. /boot/
rm -rf /var/tmp/img
rel=$(ls /usr/lib/modules | sort -V | tail -n1)
depmod -a "$rel"
echo "$rel" >/boot/HS1016-REL
update-alternatives --set regulatory.db /lib/firmware/regulatory.db-upstream
dpkg-query -W -f="\${Package} \${Version}\n" network-manager plasma-nm plasma-workspace kwin-wayland sddm polkitd pkexec \
  libkf6networkmanagerqt6 sparky-stereo-problems wireless-regdb >/boot/HS1016-PACKAGES
rm -f /etc/apt/sources.list.d/edition.sources /etc/apt/sources.list.d/multimedia.sources
apt-get clean; rm -rf /var/lib/apt/lists/*
useradd -m -u 1000 -s /bin/bash person
mkdir -p /etc/sddm.conf.d
printf "[Autologin]\nUser=person\nSession=plasma\nRelogin=false\n" >/etc/sddm.conf.d/hs1016-autologin.conf
mkdir -p /kit /stage /results
install -m 755 /run/plasma-setup.sh /usr/local/sbin/hs1016-plasma-setup
cat >/usr/local/sbin/hs1016-mounts <<\MEOF
#!/bin/bash
modprobe 9pnet_virtio; modprobe 9p
tags() { for f in /sys/bus/virtio/drivers/9pnet_virtio/virtio*/mount_tag; do [ -r "$f" ] && tr -d "\000" <"$f" && echo; done; }
for _ in $(seq 1 300); do t=$(tags); echo "$t" | grep -qx kit && echo "$t" | grep -qx results && break; sleep 0.1; done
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
printf "[keyfile]\nunmanaged-devices=*,except:interface-name:wlan0\n[connectivity]\nenabled=false\n" >/etc/NetworkManager/conf.d/90-hs1016.conf
cat >/etc/systemd/system/hs1016-plasma.service <<EOF
[Unit]
Description=row 1016: the air for the applet, then the command channel
After=NetworkManager.service polkit.service
Wants=NetworkManager.service
Before=display-manager.service
[Service]
Type=simple
ExecStartPre=/usr/local/sbin/hs1016-mounts
ExecStart=/usr/local/sbin/hs1016-plasma-setup
StandardOutput=journal+console
StandardError=journal+console
[Install]
WantedBy=multi-user.target
EOF
ln -sf /etc/systemd/system/hs1016-plasma.service /etc/systemd/system/multi-user.target.wants/hs1016-plasma.service
ln -sf /lib/systemd/system/sddm.service /etc/systemd/system/display-manager.service
systemctl set-default graphical.target 2>/dev/null || ln -sf /lib/systemd/system/graphical.target /etc/systemd/system/default.target
for u in apt-daily.timer apt-daily-upgrade.timer e2scrub_all.timer fstrim.timer hostapd.service; do ln -sf /dev/null /etc/systemd/system/$u; done
echo guest >/etc/hostname
: >/etc/machine-id
echo PLASMA-ROOT-OK'
docker wait hs1016-pgroot >/dev/null
docker logs hs1016-pgroot 2>&1 | tail -5
docker logs hs1016-pgroot 2>&1 | grep -q PLASMA-ROOT-OK || { echo "plasma guest root build failed"; exit 1; }
docker export hs1016-pgroot >"$G/root.tar"
docker cp hs1016-pgroot:/boot/HS1016-PACKAGES "$G/PACKAGES" 2>/dev/null || true
note_id hs1016-pgroot
docker rm hs1016-pgroot >/dev/null

docker rm -f hs1016-pgimg >/dev/null 2>&1 || true
docker run --pull=never -d --name hs1016-pgimg --ulimit core=1 --network none -v "$G":/g -v "$S/guest":/pg:ro hs1016-tools:forky sh -c "
set -e
mkdir /r && tar -xf /g/root.tar -C /r
rm -f /g/root.ext4
mke2fs -q -t ext4 -L plasmaroot -d /r /g/root.ext4 12G
rel=\$(cat /r/boot/HS1016-REL)
cp /r/boot/vmlinuz-\$rel /g/vmlinuz
cmp -s /g/vmlinuz /pg/vmlinuz && cp /pg/initrd.gz /g/initrd.gz
chown $uid:$gid /g/root.ext4 /g/vmlinuz /g/initrd.gz
echo PLASMA-IMG-OK"
docker wait hs1016-pgimg >/dev/null
docker logs hs1016-pgimg 2>&1 | tail -3
docker logs hs1016-pgimg 2>&1 | grep -q PLASMA-IMG-OK || { echo "plasma guest image failed"; exit 1; }
note_id hs1016-pgimg
docker rm hs1016-pgimg >/dev/null
rm -f "$G/root.tar"
{
	echo "built $(date -u +%FT%TZ) from $(basename "$deb") ($(sha256sum "$deb" | cut -c1-64)), the published tree $(basename "$REPO")"
	sha256sum "$G/root.ext4" "$G/initrd.gz" "$G/vmlinuz" | sed "s#$G/##"
	cat "$G/PACKAGES" 2>/dev/null
} >"$G/BUILD-INFO"
cat "$G/BUILD-INFO"
