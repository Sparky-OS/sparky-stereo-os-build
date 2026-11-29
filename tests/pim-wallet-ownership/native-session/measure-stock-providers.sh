#!/bin/bash
set -euo pipefail
date -u
hostname
uid=$(id -u pimrig)
client() {
    setpriv --reset-env --reuid "$uid" --regid "$uid" --init-groups env \
        LC_ALL=C.UTF-8 XDG_RUNTIME_DIR="/run/user/$uid" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" \
        XDG_CURRENT_DESKTOP=KDE "$@"
}
dpkg-query -W -f='${Package}\t${Version}\n' gnome-keyring libpam-gnome-keyring kwallet6 libpam-kwallet5 dbus-daemon dbus-user-session
test -z "$(dpkg-divert --list '/usr/share/pam-configs/gnome-keyring')"
test -z "$(dpkg-divert --list '/usr/share/dbus-1/services/org.freedesktop.secrets.service')"
for file in /usr/share/dbus-1/services/org.freedesktop.secrets.service /usr/share/dbus-1/services/org.kde.secretservicecompat.service; do
    dpkg-query -S "$file"
    cat "$file"
done
printf 'Native PAM configuration\n'
grep -E 'kwallet|pam_systemd|gnome_keyring' /etc/pam.d/{sddm,common-auth,common-session}
printf 'User units starting key stores\n'
client systemctl --user is-enabled gnome-keyring-daemon.socket gnome-keyring-daemon.service plasma-kwallet-pam.service || :
client systemctl --user is-active gnome-keyring-daemon.socket gnome-keyring-daemon.service plasma-kwallet-pam.service || :
printf 'Login seat and native service ordering\n'
loginctl list-sessions --no-legend
journalctl -b --no-pager -o short-precise | grep -E 'pam_kwallet5\(|pam_gnome_keyring\(|gkr-pam:|plasma-kwallet-pam.service|gnome-keyring-daemon.service|Activating service.*org.freedesktop.secrets' | tail -35
printf 'Owners before the probe activates a service\n'
for dest in org.freedesktop.secrets org.kde.secretservicecompat; do
    printf '%s\n' "$dest"
    client busctl --user --no-pager status "$dest" 2>/dev/null | grep -E '^(PID|Exe|UniqueName)=' || :
done
printf 'Published Secret Service activation\n'
client gdbus call --session --timeout 12 --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus \
    --method org.freedesktop.DBus.StartServiceByName org.freedesktop.secrets 0
for mapping in org.freedesktop.secrets:login org.kde.secretservicecompat:kdewallet; do
    dest=${mapping%:*}
    collection=${mapping#*:}
    printf '%s collection=%s\n' "$dest" "$collection"
    client busctl --user --no-pager status "$dest" | grep -E '^(PID|Exe|UniqueName)='
    client gdbus call --session --timeout 8 --dest "$dest" --object-path "/org/freedesktop/secrets/collection/$collection" \
        --method org.freedesktop.DBus.Properties.Get org.freedesktop.Secret.Collection Locked | grep -Fx '(<false>,)'
done
