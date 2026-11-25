#!/bin/bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
sh /run/https-only-apt.sh
install -Dm644 /repo/sparky-stereo-repo.asc /usr/share/keyrings/pim66-edition.asc
printf "%s\n" "deb [signed-by=/usr/share/keyrings/pim66-edition.asc] file:/repo mashtabba main" > /etc/apt/sources.list.d/pim66-edition.list
printf "%s\n" "Package: *" "Pin: release n=mashtabba" "Pin-Priority: 1001" > /etc/apt/preferences.d/pim66-edition
printf "#!/bin/sh\nexit 101\n" > /usr/sbin/policy-rc.d
chmod +x /usr/sbin/policy-rc.d
apt-get -o APT::Update::Error-Mode=any update
apt-get -yq install deb-multimedia-keyring
printf '%s\n' 'deb [signed-by=/usr/share/keyrings/deb-multimedia-keyring.pgp] https://www.deb-multimedia.org forky main non-free' > /etc/apt/sources.list.d/pim66-media.list
if ! test -r /usr/share/keyrings/deb-multimedia-keyring.pgp; then
    key=$(dpkg -L deb-multimedia-keyring | grep '/usr/share/keyrings/.*\(gpg\|asc\)$' | head -1)
    sed -i "s|/usr/share/keyrings/deb-multimedia-keyring.pgp|$key|" /etc/apt/sources.list.d/pim66-media.list
fi
apt-get -o APT::Update::Error-Mode=any update
apt-get -yq --no-install-recommends install \
  systemd-sysv dbus-user-session libglib2.0-bin libsecret-tools gnome-keyring libpam-gnome-keyring kwallet6 libpam-kwallet5 kdialog libkf6config-bin \
  sddm sddm-theme-breeze plasma-workspace plasma-desktop kwin-wayland xserver-xorg-core xserver-xorg-input-libinput xauth xdotool \
  sparky-stereo-look sparky-stereo-problems kio kmail kaccounts-integration kaccounts-providers signon-kwallet-extension signond \
  gvfs gvfs-backends gvfs-daemons python3-dbus python3-gi libvlc5 vlc-plugin-base pinentry-gnome3 \
  openssh-server openssh-client linux-image-amd64 initramfs-tools qemu-system-x86 qemu-utils e2fsprogs socat iproute2 curl openssl gdb debsums locales
dpkg-query -W plasma-workspace kwin-wayland gnome-keyring kwallet6 sddm
export PIM66_UID=${PIM66_UID:?} PIM66_GID=${PIM66_GID:?}
if [ "${PIM66_DEFER_GUEST:-0}" = 0 ]; then
    bash /rig/prepare-guest.sh
fi
