#!/bin/bash
# Row 681: the QEMU guest for network-folder mount rows. A Debian testing root with the edition's published tree pinned
# first (Pin: release o=Sparky Stereo OS, 1001), Debian testing and deb-multimedia beside it, so Plasma, KWin, Dolphin, KIO
# and kio-extras are the edition's; Debian's kio-fuse, Smb4K, cifs-utils, sshfs, nfs-common, davfs2 and rclone as a person
# would install them; the servers (Samba, OpenSSH, an NFS server, rclone's WebDAV, vsftpd) for the guest's own network
# namespace "srv"; SDDM with a real password login (pam_kwallet opens KDE Wallet with it). No secret is in the image: the
# person's password and the servers' are set at each boot from the run's secrets folder (guest/setup.sh).
# Adapted from row 1016's tests/sparky-stereo-hotspot/plasma/plasmaguest-build.sh.
# usage: guest-build.sh SCRATCH KERNEL_DEB EDITION_TREE   (writes SCRATCH/guest/{root.ext4,initrd.img,vmlinuz,BUILD-INFO})
# Images: mf681-tools:forky (QEMU, e2fsprogs; built here when missing). Containers: mf681-gbroot, mf681-gbimg.
set -euo pipefail
: "${DOCKER_HOST:?the lane socket}"
S=${1:?scratch}; deb=$(readlink -f "${2:?linux-image deb}"); tree=$(readlink -f "${3:?the published tree}")
K=$(cd "$(dirname "$0")" && pwd)
LANE=${LANE:?the lane folder}
G=$S/guest
mkdir -p "$G"
uid=$(id -u); gid=$(id -g)
note_id() { docker inspect -f '{{.Id}}' "$1" >>"$LANE/.container-ids"; }
cleanup() { for c in mf681-gbroot mf681-gbimg mf681-gbtools; do docker inspect "$c" >/dev/null 2>&1 && { note_id "$c"; docker rm -f "$c" >/dev/null; }; done; true; }
trap cleanup EXIT

if ! docker image inspect mf681-tools:forky >/dev/null 2>&1; then
	docker run --name mf681-gbtools --pull=never --ulimit core=1 --cpus 4 \
		-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v /K3D/partners/https-only-apt.sh:/run/https-only-apt.sh:ro \
		mf681-base:testing-20261123 sh -c 'set -e; sh /run/https-only-apt.sh >/dev/null
apt-get update -q >/dev/null
DEBIAN_FRONTEND=noninteractive apt-get -y -q install --no-install-recommends qemu-system-x86 e2fsprogs python3 >/dev/null
apt-get clean; rm -rf /var/lib/apt/lists/*'
	docker commit mf681-gbtools mf681-tools:forky >/dev/null
	note_id mf681-gbtools; docker rm mf681-gbtools >/dev/null
	grep -qx 'mf681-tools:forky' "$LANE/.artifacts" || echo 'mf681-tools:forky' >>"$LANE/.artifacts"
fi

docker run --name mf681-gbroot --pull=never --ulimit core=1 --cpus 4 --platform linux/amd64 \
	--add-host repo.sparkyos.org:127.0.0.1 \
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v /K3D/partners/https-only-apt.sh:/run/https-only-apt.sh:ro \
	-v "$deb":/run/image.deb:ro -v "$tree":/repo:ro -v "$K/guest":/run/kit:ro \
	mf681-base:testing-20261123 bash -c '
set -euo pipefail
sh /run/https-only-apt.sh >/dev/null
printf "Types: deb\nURIs: file:/repo\nSuites: mashtabba\nComponents: main\nSigned-By: /repo/sparky-stereo-repo.asc\n" >/etc/apt/sources.list.d/edition.sources
printf "Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n" >/etc/apt/preferences.d/edition
apt-get update -q >/dev/null
DEBIAN_FRONTEND=noninteractive apt-get -y -q install --no-install-recommends deb-multimedia-keyring >/var/tmp/apt0.log 2>&1 || { tail -20 /var/tmp/apt0.log; exit 1; }
k=$(ls /usr/share/keyrings/deb-multimedia-keyring.* | head -n1)
printf "Types: deb\nURIs: https://www.deb-multimedia.org\nSuites: forky\nComponents: main non-free\nSigned-By: %s\n" "$k" >/etc/apt/sources.list.d/multimedia.sources
apt-get update -q >/dev/null
echo "davfs2 davfs2/suid_file boolean false" | debconf-set-selections
DEBIAN_FRONTEND=noninteractive apt-get -y -q install --no-install-recommends \
  systemd systemd-sysv udev dbus dbus-user-session kmod iproute2 nftables procps util-linux iputils-ping psmisc python3 \
  ca-certificates locales initramfs-tools zstd libglib2.0-bin wl-clipboard qdbus-qt6 keyutils fuse3 strace lsof \
  sddm plasma-desktop plasma-workspace kwin-wayland dolphin konsole kio-extras kio-fuse systemsettings kde-cli-tools \
  polkit-kde-agent-1 xwayland breeze fonts-noto-core fonts-noto-cjk mesa-utils libegl-mesa0 libgl1-mesa-dri \
  kwalletmanager kwallet6 libpam-kwallet5 sparky-stereo-wallet-session sparky-stereo-problems kdenetwork-filesharing \
  smb4k cifs-utils sshfs nfs-common davfs2 rclone smbclient \
  samba openssh-server nfs-kernel-server vsftpd rpcbind pkexec openssl gdb \
  >/var/tmp/apt.log 2>&1 || { tail -40 /var/tmp/apt.log; exit 1; }
rm -f /etc/apt/sources.list.d/sparky-stereo.sources
for l in en_US pl_PL pt_BR fr_FR de_DE es_ES ja_JP ko_KR zh_CN zh_TW; do localedef -i "$l" -f UTF-8 "$l.UTF-8"; done
mkdir -p /var/tmp/img /usr/lib/modules
dpkg-deb -x /run/image.deb /var/tmp/img
cp -a /var/tmp/img/lib/modules/. /usr/lib/modules/ 2>/dev/null || cp -a /var/tmp/img/usr/lib/modules/. /usr/lib/modules/
cp -a /var/tmp/img/boot/. /boot/
rm -rf /var/tmp/img
rel=$(ls /usr/lib/modules | sort -V | tail -n1)
depmod -a "$rel"
echo "$rel" >/boot/MF681-REL
sed -i "s/^MODULES=.*/MODULES=most/" /etc/initramfs-tools/initramfs.conf
printf "virtio_pci\nvirtio_blk\next4\n" >>/etc/initramfs-tools/modules
update-initramfs -c -k "$rel" >/var/tmp/initramfs.log 2>&1 || { tail -20 /var/tmp/initramfs.log; exit 1; }
dpkg-query -W -f="\${Package} \${Version}\n" dolphin kio-extras kio6 libkf6kiocore6 kio-fuse smb4k cifs-utils sshfs nfs-common \
  davfs2 rclone samba smbclient kwin-wayland plasma-workspace plasma-desktop kwallet6 libpam-kwallet5 sddm \
  sparky-stereo-wallet-session sparky-stereo-problems kdenetwork-filesharing libkf6solid6 fuse3 vsftpd pkexec polkitd \
  polkit-kde-agent-1 >/boot/MF681-PACKAGES
rm -f /etc/apt/sources.list.d/edition.sources /etc/apt/sources.list.d/multimedia.sources
apt-get clean; rm -rf /var/lib/apt/lists/*
useradd -m -u 1000 -s /bin/bash -c Person person
mkdir -p /kit /stage /results /secrets /srv/samba/docs /srv/samba/public /srv/nfs /srv/dav /srv/ftp
install -m 755 /run/kit/setup.sh /usr/local/sbin/mf681-setup.image
# the setup.sh of the kit runs when the kit is shared, so a fix there needs no new image; else the copy of the image
printf "#!/bin/sh\n[ -x /kit/guest/setup.sh ] && exec /kit/guest/setup.sh\nexec /usr/local/sbin/mf681-setup.image\n" >/usr/local/sbin/mf681-setup
chmod 755 /usr/local/sbin/mf681-setup
install -m 755 /run/kit/mounts.sh /usr/local/sbin/mf681-mounts
install -m 644 /run/kit/smb.conf /etc/samba/smb.conf
install -D -m 644 /run/kit/sddm-wayland.conf /etc/sddm.conf.d/mf681-wayland.conf
install -m 644 /run/kit/mf681-setup.service /etc/systemd/system/mf681-setup.service
ln -sf /etc/systemd/system/mf681-setup.service /etc/systemd/system/multi-user.target.wants/mf681-setup.service
ln -sf /lib/systemd/system/sddm.service /etc/systemd/system/display-manager.service
ln -sf /lib/systemd/system/graphical.target /etc/systemd/system/default.target
for u in apt-daily.timer apt-daily-upgrade.timer e2scrub_all.timer fstrim.timer smbd.service nmbd.service samba-ad-dc.service \
  ssh.service ssh.socket vsftpd.service nfs-server.service nfs-kernel-server.service rpcbind.service rpcbind.socket; do ln -sf /dev/null /etc/systemd/system/$u; done
# /etc/hosts and /etc/hostname are bind-mounted by Docker and not exported: setup.sh writes the name at each boot
: >/etc/machine-id
echo MF681-ROOT-OK' 2>&1 | tail -5
docker logs mf681-gbroot 2>&1 | grep -q MF681-ROOT-OK || { echo "guest root build failed"; exit 1; }
docker export mf681-gbroot >"$G/root.tar"
docker cp mf681-gbroot:/boot/MF681-PACKAGES "$G/PACKAGES"
note_id mf681-gbroot; docker rm mf681-gbroot >/dev/null

docker run --name mf681-gbimg --pull=never --ulimit core=1 --network none -v "$G":/g mf681-tools:forky bash -c "
set -e
mkdir /r && tar -xf /g/root.tar -C /r
rm -f /g/root.ext4
mke2fs -q -t ext4 -L mf681root -d /r /g/root.ext4 14G
rel=\$(cat /r/boot/MF681-REL)
cp /r/boot/vmlinuz-\$rel /g/vmlinuz
cp /r/boot/initrd.img-\$rel /g/initrd.img
chown $uid:$gid /g/root.ext4 /g/vmlinuz /g/initrd.img
echo MF681-IMG-OK" | tail -3
docker logs mf681-gbimg 2>&1 | grep -q MF681-IMG-OK || { echo "guest image failed"; exit 1; }
note_id mf681-gbimg; docker rm mf681-gbimg >/dev/null
rm -f "$G/root.tar"
{
	echo "built $(date -u +%FT%TZ) from $(basename "$deb") ($(sha256sum "$deb" | cut -c1-64)), the published tree $tree"
	sha256sum "$G/root.ext4" "$G/initrd.img" "$G/vmlinuz" | sed "s#$G/##"
	cat "$G/PACKAGES"
} >"$G/BUILD-INFO"
cat "$G/BUILD-INFO"
