#!/bin/bash
# Observe native readiness alongside greeter input in the same guest clock domain.
set -eu
source /run/pim66-native-tests/guest-session.sh
test ! -S "$runtime/bus"
deadline=$(( $(date -u +%s) + 180 ))
while test "$(date -u +%s)" -lt "$deadline"; do
    if test -S "$runtime/bus"; then
        date -u +bus_socket_ready_ms=%s%3N
        break
    fi
    sleep .1
done
test -S "$runtime/bus"
deadline=$(( $(date -u +%s) + 220 ))
while test "$(date -u +%s)" -lt "$deadline"; do
    if plasma_desktop_ready; then
        date -u +desktop_usable_ms=%s%3N
        exit 0
    fi
    sleep .3
done
exit 1
