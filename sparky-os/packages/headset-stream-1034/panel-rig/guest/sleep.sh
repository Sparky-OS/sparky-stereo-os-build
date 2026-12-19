#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Run with the current APK installed in the disposable API 28 guest.
set -euo pipefail
: "${GUEST:?disposable container}" "${PC_RUN:?PC launch script}" "${RESULTS:?output directory}"
test "$(timeout 8 docker inspect -f '{{.HostConfig.NetworkMode}}' "$GUEST")" = none
guest(){ timeout 60 docker exec "$GUEST" bash /scripts/adb6.sh "$@"; }
guest launch
sleep 1
timeout 50 docker exec "$GUEST" python3 -I /scripts/pair6.py
timeout 110 bash "$PC_RUN" sleep 82 13517 >"$RESULTS/sleep.log" 2>&1 &
row=$!
wake(){ guest x shell input keyevent 224; guest x shell input keyevent 82; }
trap 'wake; wait "$row" || :' EXIT
for _ in {1..80};do
    grep -q 'Checking receiver' "$RESULTS/sleep.log" && break
    sleep .2
done
for _ in {1..30};do
    guest x shell dumpsys activity activities | grep "mResumedActivity" >"$RESULTS/activities" || :
    if grep 'mResumedActivity' "$RESULTS/activities" |grep -q '\.HeadsetActivity';then break;fi
    sleep .1
done
grep -q '\.HeadsetActivity' "$RESULTS/activities"
guest x shell input keyevent 223
sleep 2
guest x shell dumpsys power |grep 'mWakefulness=Asleep'
wait "$row"
sleep 2
wake
trap - EXIT
sleep 2
guest ui >"$RESULTS/wake.ui"
test "$(grep -Fc 'The computer (KWin) reported: Invalid virtual panel properties' "$RESULTS/wake.ui")" = 2
if grep -Fq 'Changing settings' "$RESULTS/wake.ui";then exit 1;fi
echo 'PASS notice on wake in both eyes'
