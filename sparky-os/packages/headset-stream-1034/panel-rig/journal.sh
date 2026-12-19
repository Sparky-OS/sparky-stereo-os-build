#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# In an isolated rig container only, no host journal or machine ID.
set -euo pipefail
test "$(ls /sys/class/net)" = lo
test ! -e /run/systemd/journal/socket
test "$(stat -fc %T /run/log)" = tmpfs
systemd-machine-id-setup >/dev/null
mkdir -p /run/systemd/journal /run/log/journal
SYSTEMD_LOG_TARGET=console /usr/lib/systemd/systemd-journald >/tmp/journal.log 2>&1 &
journal=$!
trap 'kill "$journal" || :; wait "$journal" || :' EXIT
for _ in {1..50}; do test ! -S /run/systemd/journal/socket || break; sleep .1; done
test -S /run/systemd/journal/socket || { tail /tmp/journal.log; exit 2; }
echo 'rig journal ready' | systemd-cat -t rig -p warning
journalctl --quiet -t rig -o cat -p warning | grep -Fx 'rig journal ready'
if [[ ${RIG_ON_DEMAND:-} == yes ]]; then
    mkdir -p /tmp/activation/dbus-1/services
    export XDG_DATA_DIRS=/tmp/activation:/usr/share
    cat >/tmp/activation/dbus-1/services/org.kde.krdp.PanelSessions.service <<'SERVICE'
[D-BUS Service]
Name=org.kde.krdp.PanelSessions
Exec=/bin/bash /tmp/activate
SERVICE
    cat >/tmp/activate <<'LAUNCH'
set -eu
cd /tmp/row
echo "Activated after discovery" >activation
exec env LD_LIBRARY_PATH=/trial WAYLAND_DEBUG=client /trial/krdpserver --panel-service >server.log 2>&1
LAUNCH
fi
bash /scripts/ns.sh timeout --foreground -k 2 48 dbus-run-session -- bash /scripts/lease.sh
journalctl -q -o json _COMM=krdpserver | python3 -I /scripts/check-failure.py
