#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -eu
test "$(ls /sys/class/net)" = lo
ip addr add 192.0.2.1/32 dev lo
exec setpriv --reuid=1000 --regid=1000 --groups=125 --no-new-privs --bounding-set=-all -- "$@"
