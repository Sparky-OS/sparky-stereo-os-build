#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
trap 'echo "PC step line $LINENO failed rc $?"' ERR
echo "PC fixture entering"
umask 077
export WLOG_LEVEL=DEBUG FH_RIG_LOG_RULES='org.kde.krdp*=true;kpipewire*=true;kwin_screencast*=true' FH_RIG_BIN=/fixtures FH_RIG_KWIN=/opt/kwin_wayland FH_RIG_ANY_SIZE=1
export KWIN_VIRTUAL_OUTPUT_SIZES=1560x1440
mkdir /tmp/row; cd /tmp/row
export HOME=$PWD/home
python3 -Iu /scripts/guest/emupc6.py >phone.log 2>&1 & proxy=$!
for i in {1..140};do test ! -e prepared || break; sleep .1; done
test -e prepared || { tail -4 phone.log; exit 1; }
sed -n '1,/^export WAYLAND_DISPLAY=/p' /rig/row.sh >/tmp/setup
echo "Starting compositor"
source /tmp/setup /tmp/row native h264 5
pids+=($proxy)
trap 'cleanup; python3 -I /scripts/summary.py' EXIT
for i in {1..60}; do if qdbus6 org.kde.KWin /KWin supportInformation >support 2>/dev/null; then break; fi; sleep .15; done
script=$(qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.loadScript /rig/place.js rigplace)
qdbus6 org.kde.KWin "/Scripting/Script$script" org.kde.kwin.Script.run
export PATH=/trial:/sdk/platform-tools:$PATH LD_LIBRARY_PATH=/trial
echo "Checking receiver"
adb -s emulator-5580 get-state
WAYLAND_DEBUG=client krdpserver --panel-service >server.log 2>&1 & pids+=($!)
for i in {1..60};do if qdbus6 2>/dev/null|grep -q 'org.kde.krdp.PanelSessions$';then break;fi;sleep .1;done
python3 -Iu /scripts/guest/forward6.py 30 >forward.log 2>&1 & pids+=($!)
krdp-panel-discovery --interface lo --transport ssdp --description http://192.0.2.1:12299/phone.xml >discovery.log 2>&1 & pids+=($!)
/fixtures/rig-picture "$out/paints" >picture.log 2>&1 & pids+=($!)
for i in {1..100}; do if grep -qE 'New client connected' server.log;then break;fi; sleep .1; done
sleep 8
grep -c 'Forwarded KRdp' forward.log || head -4 forward.log
case $RIG_FAILURE in
sleep|other|unicode) grep -q "RIG compositor error" server.log; echo "PASS compositor test error";exit 0;;
session) grep -q 'RIG missing request' server.log; echo 'PASS capture request missing';exit 0;;
esac
grep -q 'New client connected' server.log
if test "$KW" != 82; then
 grep -q 'failed("Virtual panel configuration could not be applied")' server.log
 echo "PASS KWin refused after login"
else
 grep -q 'Started Plasma session' server.log
 grep -q 'acknowledged' server.log && echo "ACK report present" || :
 echo "PASS login and screencast"
fi
