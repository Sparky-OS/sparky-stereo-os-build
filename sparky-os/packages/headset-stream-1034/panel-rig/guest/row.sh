#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Use a networkless disposable API 28 emulator. The caller owns the two container lifetimes.
set -euo pipefail
server=${1:?KRdp build}
kw=${2:?KWin build}
app=${3:?debug build}
operation=${4:-launch}
[[ $server =~ ^(28|30|session|stranger)$ && $kw =~ ^(79|81|82)$ && $app =~ ^(13510|13517)$ && $operation =~ ^(launch|install)$ ]]
: "${GUEST:?disposable container}" "${PC_RUN:?PC launch script}" "${RESULTS:?output directory}"
test "$(timeout 8 docker inspect -f '{{.HostConfig.NetworkMode}}' "$GUEST")" = none
mkdir -p "$RESULTS"
out=$RESULTS/$server-$kw-$app
guest(){ timeout 120 docker exec "$GUEST" bash /scripts/adb6.sh "$@"; }
guest "$operation" "$app"
guest x shell dumpsys package org.kde.kdeconnect_tp.debug |grep "versionCode=$app " >"$out.version"
sleep 1
timeout 50 docker exec "$GUEST" python3 -I /scripts/pair6.py
timeout 110 bash "$PC_RUN" "$server" "$kw" "$app" >"$out.log" 2>&1 &
row=$!
trap 'wait "$row" || :' EXIT
for _ in {1..50};do
    grep -q 'Checking receiver' "$out.log" && break
    kill -0 "$row" 2>/dev/null || break
    sleep .25
done
sleep 4
guest ui >"$out.ui"
wait "$row"
trap - EXIT
grep -E '^(PASS|exited)' "$out.log"
if [[ $server == stranger ]];then
    grep -q 'PASS unpaired computer received no grant' "$out.log"
    grep -q 'Pairing warnings 1' "$out.log"
    needle='This computer is not paired with this phone. Pair them in KDE Connect, then try again.'
elif [[ $server == session ]];then
    needle="The computer could not start screen capture for the headset. The computer's journal names the cause."
elif [[ $kw == 82 ]];then
    grep -q 'PASS login and screencast' "$out.log"
    grep -m1 -E 'Rate steering second: [1-9]' "$out.log" |cut -c1-100
    echo "PASS $server-$kw-$app"
    exit
else
    grep -q 'PASS KWin refused after login' "$out.log"
    needle='The computer (KWin) reported: Virtual panel configuration could not be applied. Changing settings on the phone will not fix this.'
fi
guest ui >"$out.final"
if [[ $server == 28 || $app == 13510 ]];then
    if grep -Fq 'Virtual panel configuration could not be applied' "$out.final";then exit 1;fi
else
    test "$(grep -Fc "$needle" "$out.final")" = 2
    test "$(grep -Fc 'Press Back to leave' "$out.final")" = 2
fi
echo "PASS $server-$kw-$app"
