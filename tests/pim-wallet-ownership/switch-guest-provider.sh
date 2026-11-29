#!/bin/sh
# This changes only the disposable guest, to isolate provider ownership.
set -eu
test "$(cat /etc/hostname)" = pim66-guest
test -f /run/pim66-gvfs.sh
mode=${1:?apply or restore}
saved=/run/pim66-owner-switch
activate=/usr/local/share/dbus-1/services/org.freedesktop.secrets.service
daemon=/etc/systemd/user/gnome-keyring-daemon.service
socket=/etc/systemd/user/gnome-keyring-daemon.socket
case "$mode" in
    apply)
        test ! -e "$activate" && test ! -e "$daemon" && test ! -e "$socket"
        install -d -m 0700 "$saved"
        cp -a /etc/pam.d/common-session "$saved/common-session"
        grep -q 'pam_gnome_keyring.so auto_start' /etc/pam.d/common-session
        sed -i '/pam_gnome_keyring\.so auto_start/s/^/# fixture isolates backend ownership: /' /etc/pam.d/common-session
        install -d /usr/local/share/dbus-1/services /etc/systemd/user
        cat > "$activate" <<'SERVICE'
[D-BUS Service]
Name=org.freedesktop.secrets
Exec=/usr/bin/ksecretd
SERVICE
        ln -s /dev/null "$daemon"
        ln -s /dev/null "$socket"
        ;;
    restore)
        cp -a "$saved/common-session" /etc/pam.d/common-session
        test "$(readlink "$daemon")" = /dev/null && unlink "$daemon"
        test "$(readlink "$socket")" = /dev/null && unlink "$socket"
        grep -qx 'Exec=/usr/bin/ksecretd' "$activate"
        unlink "$activate"
        ;;
    *) exit 2 ;;
esac

session=$(loginctl list-sessions --no-legend | awk '$3=="pimrig" && $4=="seat0" {print $1; exit}')
test -n "$session"
loginctl terminate-session "$session"
# End the old login's bus before the next real SDDM password entry.
systemctl stop "user@$(id -u pimrig).service"
systemctl restart sddm.service
date -u
