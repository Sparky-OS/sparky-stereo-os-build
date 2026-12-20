#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -eu
cd /work
export PATH=/sdk/platform-tools:$PATH
pkg=org.kde.kdeconnect_tp.debug
guest(){ adb -s emulator-5580 "$@"; }
launch(){ guest shell am start -W -n "$pkg/org.kde.kdeconnect.plugins.remotedesktop.headset.StandaloneHeadsetActivity" >launch.log; }
case $1 in
 install)
 guest wait-for-device
 test "$(guest shell getprop ro.kernel.qemu)" = 1
 for i in {1..90};do [ "$(guest shell getprop sys.boot_completed)" = 1 ] && break; sleep 1; done
 guest shell am force-stop "$pkg"
 file=/$2.apk
 if test "$2" = 13517;then file=/work/$2.apk; fi
 guest install -r -d "$file"
 guest shell settings put system accelerometer_rotation 0
 guest shell settings put system user_rotation 1
 guest shell input keyevent 82
 launch
 guest shell dumpsys package "$pkg" |grep -m1 versionCode | cut -d' ' -f5-7
 ;;
 ui)
 for attempt in 1 2 3;do
  capture="/data/local/tmp/view-$$-$RANDOM.xml"
  if guest shell uiautomator dump "$capture" |grep -q 'dumped to:';then break;fi
  sleep 1
 done
 guest exec-out cat "$capture" >ui.xml
 python3 - <<'PY'
import xml.etree.ElementTree as ET
for row in ET.parse('ui.xml').iter('node'):
    if row.get('package')=='org.kde.kdeconnect_tp.debug' and row.get('text'):
        print(row.get('text')[:300],row.get('bounds'))
PY
 ;;
 launch) guest shell am force-stop "$pkg"; launch;;
 stop) guest emu kill;;
 *) shift; guest "$@";;
esac
