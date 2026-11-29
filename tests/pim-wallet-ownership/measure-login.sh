#!/bin/sh
# Run at the guest console after entering the test password on the SDDM greeter.
set -eu
date -u
user=pimrig
uid=$(id -u "$user")
gid=$(id -g "$user")
bus="unix:path=/run/user/$uid/bus"
as_session() {
    setpriv --reset-env --reuid "$uid" --regid "$gid" --init-groups \
        env XDG_RUNTIME_DIR="/run/user/$uid" DBUS_SESSION_BUS_ADDRESS="$bus" \
        XDG_CURRENT_DESKTOP=KDE "$@"
}
session=$(loginctl list-sessions --no-legend | awk -v name="$user" '$3 == name && $0 ~ /seat0/ {print $1; exit}')
test -n "$session"
loginctl show-session "$session" -p Service -p Type -p Class -p State -p Leader -p Seat
systemctl is-active "user@$uid.service"
systemctl is-active sddm.service
as_session systemctl --user show-environment | grep -E '^(XDG_SESSION_TYPE|XDG_CURRENT_DESKTOP)=' || :
ip -4 route show
ip -6 route show default
test -z "$(ip -4 route show default)"
test -z "$(ip -6 route show default)"
grep -HnE '^.+pam_(kwallet|systemd|gnome_keyring)' /etc/pam.d/sddm /etc/pam.d/common-auth /etc/pam.d/common-session || :
journalctl -b --no-pager -u sddm.service | grep -E 'pam_|Greeter session|Starting Wayland session|Session started' || :
as_session busctl --user --no-pager status org.kde.plasmashell | grep -E '^(PID|Exe)=' || :
printf '%s\n' 'Secret Service owner before explicit service request'
as_session busctl --user --no-pager status org.freedesktop.secrets | grep -E '^(PID|Exe|UniqueName)=' || :
as_session gdbus call --session --timeout 12 --dest org.freedesktop.DBus \
    --object-path /org/freedesktop/DBus \
    --method org.freedesktop.DBus.StartServiceByName org.freedesktop.secrets 0
printf '%s\n' 'Secret Service owner on request'
as_session busctl --user --no-pager status org.freedesktop.secrets | grep -E '^(PID|Exe|UniqueName)='
as_session gdbus call --session --timeout 12 --dest org.freedesktop.secrets \
    --object-path /org/freedesktop/secrets --method org.freedesktop.Secret.Service.ReadAlias default
