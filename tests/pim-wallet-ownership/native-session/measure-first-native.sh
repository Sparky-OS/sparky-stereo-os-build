#!/bin/bash
set -euo pipefail
uid=$(id -u pimrig)
started=$(date -u '+%F %T UTC')
client() {
    setpriv --reset-env --reuid "$uid" --regid "$uid" --init-groups env \
        LC_ALL=C.UTF-8 XDG_RUNTIME_DIR="/run/user/$uid" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" "$@"
}
(
    for tick in $(seq 340); do
        if test -S "/run/user/$uid/bus"; then break; fi
        if (( tick % 10 == 0 )) && journalctl -b -u sddm.service --since "$started" -o cat --no-pager |
            grep -E 'Authentication error|Authentication for user .* failed' >/dev/null; then
            echo 'The disposable greeter rejected this input attempt.' >&2
            exit 1
        fi
        sleep .1
    done
    if ! test -S "/run/user/$uid/bus"; then
        echo 'User bus did not appear during early measurement.' >&2
        exit 1
    fi
    date -u
    printf 'Early public owner before activation\n'
    client busctl --user status org.freedesktop.secrets | grep -E '^(Exe|PID|UniqueName)=' || :
    time client gdbus call --session --timeout 92 --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus \
        --method org.freedesktop.DBus.StartServiceByName org.freedesktop.secrets 0
    client busctl --user status org.freedesktop.secrets | grep -E '^(Exe|PID|UniqueName)='
) >/run/pim66-early-probe.out 2>&1 &
probe=$!
bash /run/pim66-greeter-input.sh || echo "Greeter input did not complete." >&2
result=0
wait "$probe" || result=$?
cat /run/pim66-early-probe.out
journalctl -b -u sddm.service --since "$started" --no-pager | tail -14
exit "$result"
