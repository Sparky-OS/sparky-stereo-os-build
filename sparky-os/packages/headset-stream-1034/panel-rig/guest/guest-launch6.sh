#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -eu
export HOME=/tmp
test "$(ls /sys/class/net)" = lo
ip -4 addr show dev lo | grep -q 192.0.2.1 || ip addr add 192.0.2.1/32 dev lo
setpriv --reuid=1000 --regid=1000 --groups="${RENDER_GID:-$(stat -c %g "$FH_RIG_RENDER_NODE")}" --no-new-privs --bounding-set=-all -- bash -c 'timeout --foreground -k 2 45 dbus-run-session -- bash /scripts/guest/pc6.sh; exit $?'
echo 'Session finished'
