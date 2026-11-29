#!/bin/sh
set -eu
uid=$(id -u pimrig)
for tick in $(seq 250); do
    if test -S "/run/user/$uid/bus"; then break; fi
    sleep .1
done
test -S "/run/user/$uid/bus"
setpriv --reset-env --reuid "$uid" --regid "$uid" --init-groups env XDG_RUNTIME_DIR="/run/user/$uid" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" XDG_CURRENT_DESKTOP=KDE bash -se <<'USER'
date -u
printf 'Early owner before activation\n'
busctl --user status org.freedesktop.secrets | grep -E '^(PID|Exe|UniqueName)=' || :
time gdbus call --session --timeout 85 --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus --method org.freedesktop.DBus.StartServiceByName org.freedesktop.secrets 0
busctl --user status org.freedesktop.secrets | grep -E '^(PID|Exe|UniqueName)='
gdbus call --session --timeout 8 --dest org.freedesktop.secrets --object-path /org/freedesktop/secrets/collection/kdewallet --method org.freedesktop.DBus.Properties.Get org.freedesktop.Secret.Collection Locked | grep -Fx '(<false>,)'
value=$(openssl rand -hex 12)
printf '%s' "$value" | timeout 8 secret-tool store --label='PIM66 first login control' pim66-case first-login
test "$(timeout 8 secret-tool lookup pim66-case first-login)" = "$value"
unset value
printf 'Secret Service stored and returned its item under PAM without needing any second input.\n'
date -u
USER
