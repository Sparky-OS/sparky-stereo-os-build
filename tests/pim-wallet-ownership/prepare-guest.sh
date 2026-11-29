#!/bin/bash
# Run in the prepared Debian/edition container. The image root stays in /bench.
set -euo pipefail
export LC_ALL=C.UTF-8 DEBIAN_FRONTEND=noninteractive

date -u
install -d -m 0755 /bench/rootfs
guest_user=pimrig
useradd -m -s /bin/bash "$guest_user"
# This is a generated password for an isolated guest and is never printed.
umask 077
openssl rand -hex 12 > /bench/guest-login
{ printf '%s:' "$guest_user"; cat /bench/guest-login; } | chpasswd
umask 022

printf '%s\n' pim66-guest > /etc/hostname
printf '%s\n' '/dev/vda / ext4 defaults 0 1' > /etc/fstab
mkdir -p /etc/sddm.conf.d /var/lib/sddm /etc/systemd/system/graphical.target.wants
cat > /etc/sddm.conf.d/95-pim66-fixture.conf <<'CONF'
[Theme]
Current=breeze
CONF
cat > /var/lib/sddm/state.conf <<'CONF'
[Last]
Session=plasma
User=pimrig
CONF
chown sddm:sddm /var/lib/sddm/state.conf

# A guest-only control channel. QEMU exposes the other end as a local Unix socket.
cat > /etc/systemd/system/pim66-control.service <<'UNIT'
[Unit]
Description=Private PIM test console
After=dev-ttyS1.device
Requires=dev-ttyS1.device

[Service]
ExecStart=/bin/bash --noprofile --norc -i
Environment=PS1=pim66control
StandardInput=tty-force
StandardOutput=tty
StandardError=tty
TTYPath=/dev/ttyS1
TTYReset=yes
Restart=on-failure
TimeoutStopSec=2s

[Install]
WantedBy=multi-user.target
UNIT
systemctl enable pim66-control.service sddm.service || test -L /etc/systemd/system/display-manager.service
systemctl set-default graphical.target

if [ "${PIM66_BENCH_QPAINTER:-0}" = 1 ]; then
    install -d -m 0755 /usr/lib/environment.d
    printf '%s\n' 'KWIN_COMPOSE=Q' > /usr/lib/environment.d/90-pim66-fixture-painter.conf
fi

# The fresh replay can seed its own HTTPS fixture trust before making overlays.
if [ -r /bench/fixture-cert.pem ]; then
    if ! command -v update-ca-certificates >/dev/null; then
        dpkg -i /bench/fixture-ca.deb
    fi
    install -Dm0644 /bench/fixture-cert.pem /usr/local/share/ca-certificates/pim66.crt
    update-ca-certificates
fi

# The image uses QEMU user networking only. No default route is installed.
install -d /usr/local/libexec
cat > /usr/local/libexec/pim66-network <<'NETWORK'
#!/bin/sh
set -eu
for path in /sys/class/net/*; do
    iface=${path##*/}
    if [ "$iface" != lo ]; then
        ip link set "$iface" up
        ip addr replace 10.0.2.15/24 dev "$iface"
        exit
    fi
done
exit 1
NETWORK
chmod 755 /usr/local/libexec/pim66-network
cat > /etc/systemd/system/pim66-network.service <<'UNIT'
[Unit]
Description=Address for the private PIM fixtures
After=systemd-udev-settle.service
Wants=systemd-udev-settle.service
Before=sddm.service

[Service]
Type=oneshot
ExecStart=/usr/local/libexec/pim66-network
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
UNIT
systemctl enable pim66-network.service
printf '%s\n' '10.0.2.100 pim66-fixture.test' >> /etc/hosts

kernel=$(basename "$(ls -t /boot/vmlinuz-* | head -1)")
install -m 0644 "/boot/$kernel" /bench/vmlinuz
install -m 0644 "/boot/initrd.img-${kernel#vmlinuz-}" /bench/initrd
dpkg-query -W > /bench/installed.tsv
sha256sum /bench/vmlinuz /bench/initrd
apt-get clean
# Keep mountpoint directory entries and omit their live contents.
# Stream the tar into ext4 so the guest never occupies two full root filesystems.
tar -C / --xattrs --xattrs-include='security.capability' --one-file-system \
    --exclude=./bench --exclude=./repo --exclude='./proc/*' --exclude='./sys/*' \
    --exclude='./dev/*' --exclude='./run/*' --exclude='./tmp/*' --exclude=./var/lib/apt/lists \
    -cf - . | mke2fs -q -F -t ext4 -d - -L pim66-guest /bench/root.img 7G
# Keep the guest tree out of the hand-back. It can be reconstructed from the image recipe.
chown "${PIM66_UID:?}:${PIM66_GID:?}" /bench/{root.img,vmlinuz,initrd,installed.tsv,guest-login}
date -u
