#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
umask 077
export WLOG_LEVEL=DEBUG FH_RIG_LOG_RULES='org.kde.krdp*=true;kpipewire*=true;kwin_screencast*=true' FH_RIG_BIN=/fixtures FH_RIG_KWIN=/opt/kwin_wayland FH_RIG_ANY_SIZE=1
export QT_MESSAGE_PATTERN='[%{time boot}] %{category}: %{message}'
test "$(ls /sys/class/net)" = lo
mkdir /tmp/row
cd /tmp/row
panel_args=()
trace=()
if [[ ${RIG_FAILURE:-} == closed ]]; then trace=(WAYLAND_DEBUG=client);fi
content=()
sample=()
if [ -n "${REPLICA_SOURCE:-}" ]; then
    case "$REPLICA_SOURCE" in
        1170x1080) export FH_RIG_SOURCE_PICTURES=2340x1080 ;;
        1560x1440) export FH_RIG_SOURCE_PICTURES=3120x1440 ;;
        1920x1080) export FH_RIG_SOURCE_PICTURES=3840x1080 ;;
        *) echo "FAIL unknown replica source size"; exit 2 ;;
    esac
    export KWIN_VIRTUAL_OUTPUT_SIZES="$REPLICA_SOURCE"
    HOME=/tmp/row/home python3 -I /scripts/panel.py --prepare-replica
    python3 -I /scripts/fit.py paint
    content=("$PWD/fit.ppm" 0)
    sample=(--dump-every=60 --dump-max=3)
    panel_args=(--replica)
    trace=(WAYLAND_DEBUG=client)
fi
dpkg-query -W kwin-wayland krdp libfreerdp3-3 libkpipewire6 mesa-libgallium:amd64
sed -n '1,/^export WAYLAND_DISPLAY=/p' /rig/row.sh | sed 's/width=1920, height=1080/width=2340, height=1080/' >/tmp/setup
source /tmp/setup /tmp/row native h264 5
trap 'cleanup; python3 -I /scripts/summary.py' EXIT
for _ in $(seq 1 50); do if qdbus6 org.kde.KWin /KWin supportInformation >support 2>kwin-call.log; then break; fi; sleep .15; done
test -s support || { cat kwin-call.log; exit 2; }
script=$(qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.loadScript /rig/place.js rigplace)
qdbus6 org.kde.KWin "/Scripting/Script$script" org.kde.kwin.Script.run
server_cmd=(krdpserver)
if [[ -n ${RIG_FAILURE:-} ]]; then
    server_cmd=(LD_LIBRARY_PATH=/trial /trial/krdpserver)
fi
if [[ ${RIG_ON_DEMAND:-} == yes ]]; then
    # A private D-Bus daemon has already read the test service file.
    dbus-update-activation-environment WAYLAND_DISPLAY XDG_RUNTIME_DIR HOME QT_LOGGING_RULES WLOG_LEVEL RIG_FAILURE
    ! qdbus6 | grep -q 'org.kde.krdp.PanelSessions$' || exit 1
    echo 'PASS discovery starts without a service owner'
else
env "${trace[@]}" "${server_cmd[@]}" --panel-service >server.log 2>&1 & server=$!; pids+=($server)
for _ in $(seq 1 60); do if qdbus6 2>/dev/null | grep -q 'org.kde.krdp.PanelSessions$'; then break; fi; sleep .1; done
qdbus6 2>/dev/null | grep -q 'org.kde.krdp.PanelSessions$'
fi
python3 -Iu /scripts/panel.py "${panel_args[@]}" >phone.log 2>&1 & phone=$!; pids+=($phone)
await_file() {
  for _ in $(seq 1 90); do if test -f "$1"; then return; fi; kill -0 "$phone" || return 1; sleep .1; done
  echo "Timeout waiting for $1"; return 1
}
await_file prepared
discovery=(krdp-panel-discovery)
if [[ -n ${RIG_NOTICE:-} ]]; then
    discovery=(env LD_LIBRARY_PATH=/trial /trial/krdp-panel-discovery)
fi
"${discovery[@]}" --interface lo --transport "$LINK" --description http://192.0.2.1:12299/phone.xml >discovery.log 2>&1 & pids+=($!)
await_file endpoint
if [[ ${RIG_ON_DEMAND:-} == yes ]];then grep -F 'Activated after discovery' activation; fi
if [ "${WRONG_PIN:-0}" = 1 ]; then printf '%064d' 0 >pin; fi
/fixtures/rig-picture "$out/paints" "${content[@]}" >picture.log 2>&1 & pids+=($!)
port=$(cat endpoint)
if [ "${DELAY_MS:-0}" != 0 ]; then
    echo "Synthetic RDP delay per direction in ms $DELAY_MS"
    python3 -I /rig/link-relay.py 12301 "$port" "delay=$DELAY_MS" link.log >relay.log 2>&1 & pids+=($!)
    # Wait for LISTEN without making another RDP connection.
    python3 -I - <<'READY'
import time
for i in range(80):
    if any(row.split()[1].endswith(':300D') and row.split()[3]=='0A' for row in open('/proc/net/tcp')):
        break
    time.sleep(.05)
else:
    raise SystemExit("Relay did not start")
READY
    port=12301
fi
if [[ ${RIG_FAILURE:-} == closed ]]; then
    (
        for i in {1..50};do
            if grep -q 'Started Plasma session' server.log; then break;fi
            sleep .05
        done
        sleep 1
        node=$(sed -nE 's/.*zkde_screencast_stream_unstable_v1#[0-9]+\.created\(([0-9]+)\).*/\1/p' server.log | head -1)
        test -n "$node" || { grep -E 'stream.*created' server.log | cut -c1-122; exit 1; }
        echo "Destroying the compositor node from the created event"
        pw-cli destroy "$node"
        echo "Removed the test screencast node"
    ) & pids+=($!)
fi
if [[ ${RIG_FAILURE:-} == shared ]]; then
    mkdir second
    timeout -k 1 14 /fixtures/rig-session --decoded=2340x1080 --panel=2340x1080 --millihz=60000 --seconds=6 --layout=native --codec=h264 --out="$out/second" --port="$port" --user=panel --password-file="$out/secret" --certificate="$out/pin" >second.log 2>&1 & pids+=($!)
fi
rc=0
timeout -k 1 14 /fixtures/rig-session --decoded=2340x1080 --panel=2340x1080 --millihz=60000 --seconds=6 "${sample[@]}" --layout=native --codec=h264 --out="$out" --port="$port" --user=panel --password-file="$out/secret" --certificate="$out/pin" >receiver.log 2>&1 || rc=$?
sleep .3
echo "Receiver exit $rc"
if [[ ${RIG_FAILURE:-} == closed ]]; then
    grep -E 'screencast_stream.*closed\(' server.log || echo "No Wayland closed event"
fi
if [[ -n ${RIG_FAILURE:-} ]]; then
    [[ $rc -ne 124 && $rc -ne 137 ]]
    exit
fi
python3 -I /scripts/validate.py
exit "$rc"
