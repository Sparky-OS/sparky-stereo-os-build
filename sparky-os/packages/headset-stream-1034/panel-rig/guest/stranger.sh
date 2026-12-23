#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
test "$(ls /sys/class/net)" = lo
ip -4 addr show dev lo |grep -q 192.0.2.1 || ip addr add 192.0.2.1/32 dev lo
if [[ $UID = 0 ]];then
    test ! -e /run/systemd/journal/socket
    systemd-machine-id-setup >/dev/null
    mkdir -p /run/systemd/journal /run/log/journal
    SYSTEMD_LOG_TARGET=console /usr/lib/systemd/systemd-journald >/tmp/journal.log 2>&1 &
    journal=$!
    trap 'kill "$journal" || :; wait "$journal" || :' EXIT
    for _ in {1..50};do test ! -S /run/systemd/journal/socket || break;sleep .1;done
    setpriv --reuid=1000 --regid=1000 --clear-groups --no-new-privs --bounding-set=-all -- dbus-run-session -- bash /scripts/guest/stranger.sh
    journalctl -q -o json KRDP_PANEL_FAILURE=pairing | python3 -c '
import json,sys
events=[json.loads(line) for line in sys.stdin]
print("Pairing warnings",len(events))
if len(events)!=1 or events[0]["PRIORITY"]!="4" or "Test headset" not in events[0]["MESSAGE"]:sys.exit("FAIL pairing warning")
print("PASS",events[0]["MESSAGE"])'
    exit
fi
umask 077
mkdir /tmp/row;cd /tmp/row
export HOME=$PWD/home LD_LIBRARY_PATH=/trial QT_QPA_PLATFORM=offscreen XDG_RUNTIME_DIR=$PWD/run
mkdir -m700 "$XDG_RUNTIME_DIR"
python3 -Iu /scripts/guest/emupc6.py >phone.log 2>&1 & proxy=$!
for i in {1..100};do test ! -e prepared || break;sleep .1;done
test -e prepared
/trial/krdp-panel-discovery --interface lo --transport ssdp --description http://192.0.2.1:12299/phone.xml >discovery.log 2>&1 & pc=$!
trap 'kill "$pc" 2>/dev/null || :' EXIT
wait "$proxy" || { tail -3 phone.log; exit 1; }
sleep .4
grep 'Targeted description' phone.log
test "$(grep -c 'Targeted description' phone.log)" = "$PROBES"
! grep -q 'Approved' discovery.log || exit 1
echo "PASS unpaired computer received no grant"
