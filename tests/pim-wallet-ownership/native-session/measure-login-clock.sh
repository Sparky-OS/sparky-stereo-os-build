#!/bin/bash
# Observe native readiness alongside greeter input in the same guest clock domain.
set -eu
source /run/pim66-native-tests/guest-session.sh
test ! -S "$runtime/bus"
for tick in $(seq 1200); do
    if test -S "$runtime/bus"; then
        date -u +bus_socket_ready_ms=%s%3N
        break
    fi
    sleep .05
done
test -S "$runtime/bus"
for tick in $(seq 150); do
    if client busctl --user status org.kde.plasmashell >/dev/null 2>&1 &&
       client systemctl --user is-active --quiet plasma-plasmashell.service; then
        date -u +desktop_usable_ms=%s%3N
        exit 0
    fi
    sleep .3
done
exit 1
