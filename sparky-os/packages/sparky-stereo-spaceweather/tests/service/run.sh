#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# run.sh FETCHER FIXTURES OUT: the service's cases, as root in a throwaway container with no network. NOAA's host is
# answered on the loopback by noaa-standin.py (a test authority), NetworkManager by fake-nm.py on a private system bus,
# the desktop's notifications by fake-notifications.py; the fetcher runs as an ordinary person. One line per check in
# OUT/checks.txt; every request the fetcher made is in OUT/requests.jsonl; exit 1 when a check fails.
set -uo pipefail
FETCHER=$(realpath "$1") FIX=$(realpath "$2") OUT=$3
HERE=$(cd "$(dirname "$0")" && pwd)
C=/run/sw857
mkdir -p "$C" "$OUT"
chmod 755 "$C"
: > "$OUT/checks.txt"
failed=0
check() { # NAME CONDITION-EXIT-STATUS DETAIL
	if [ "$2" = 0 ]; then echo "PASS $1" >> "$OUT/checks.txt"; else echo "FAIL $1: $3" >> "$OUT/checks.txt"; failed=1; fi
}

# The agency's name on the loopback, behind a test authority the system trusts
openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj /CN=sw857-test-ca -keyout $C/ca.key -out $C/ca.crt 2>/dev/null
openssl req -newkey rsa:2048 -nodes -subj /CN=services.swpc.noaa.gov -keyout $C/srv.key -out $C/srv.csr 2>/dev/null
printf 'subjectAltName=DNS:services.swpc.noaa.gov\n' > $C/ext
openssl x509 -req -in $C/srv.csr -CA $C/ca.crt -CAkey $C/ca.key -CAcreateserial -days 2 -extfile $C/ext -out $C/srv.crt 2>/dev/null
cp $C/ca.crt /usr/local/share/ca-certificates/sw857-test-ca.crt
update-ca-certificates > /dev/null 2>&1
echo '127.0.0.1 services.swpc.noaa.gov' >> /etc/hosts
echo fresh > $C/mode
python3 -I "$HERE/noaa-standin.py" "$FIX" $C $C/srv.crt $C/srv.key > "$OUT/standin.log" 2>&1 &
for _ in $(seq 50); do [ -e $C/standin-ready ] && break; sleep 0.1; done

# A private system bus with the stand-in NetworkManager
cat > $C/system.conf <<'EOF'
<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN" "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
<busconfig><type>system</type><listen>unix:path=/run/sw857/system_bus_socket</listen><auth>EXTERNAL</auth>
<policy context="default"><allow user="*"/><allow own="*"/><allow send_destination="*"/><allow receive_sender="*"/></policy></busconfig>
EOF
dbus-daemon --config-file=$C/system.conf --fork --nopidfile
export DBUS_SYSTEM_BUS_ADDRESS=unix:path=$C/system_bus_socket
echo unmetered > $C/nm
python3 -I "$HERE/fake-nm.py" $C/nm > "$OUT/fake-nm.log" 2>&1 &
nm_pid=$!

# The person and their session bus with the stand-in notification server
id -u person > /dev/null 2>&1 || useradd -m -u 1000 person
P=/home/person
as_person() { setpriv --reuid=1000 --regid=1000 --init-groups env -i HOME=$P PATH=/usr/bin:/bin LANG=C.UTF-8 \
	DBUS_SYSTEM_BUS_ADDRESS=$DBUS_SYSTEM_BUS_ADDRESS DBUS_SESSION_BUS_ADDRESS=unix:path=$C/person/session_bus "$@"; }
mkdir -p $C/person; chown 1000:1000 $C/person
as_person dbus-daemon --session --address=unix:path=$C/person/session_bus --fork --nopidfile
as_person python3 -I "$HERE/fake-notifications.py" $C/person/notifications.jsonl > "$OUT/notifications.log" 2>&1 &
sleep 1

CFG=$P/.config/sparky-stereo-weatherrc
CACHE=$P/.cache/sparky-stereo-spaceweather
settings() { mkdir -p $P/.config; printf '%s\n' "$@" > $CFG; chown -R 1000:1000 $P/.config; }
requests() { [ -e $C/requests.jsonl ] && wc -l < $C/requests.jsonl || echo 0; }
state() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1]));
for k in sys.argv[2].split("."): d=d.get(k, "") if isinstance(d, dict) else ""
print(d)' $CACHE/state.json "$1" 2>/dev/null; }
due_now() { python3 -I -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); d["next"]="2000-01-01T00:00:00Z"; d["lastRequest"]="2000-01-01T00:00:00Z"; json.dump(d, open(p, "w"))' $CACHE/state.json; }
fetch() { as_person "$FETCHER" "$@" >> "$OUT/fetcher.log" 2>&1; echo $?; }
notices() { [ -e $C/person/notifications.jsonl ] && wc -l < $C/person/notifications.jsonl || echo 0; }

echo "== C1 another look, never opened: nothing fetched, nothing written" >> "$OUT/fetcher.log"
settings '[Weather]' 'Look=Photoreal'
r0=$(requests); s=$(fetch); fetch --now > /dev/null
check C1-off-no-request "$([ "$(requests)" = "$r0" ] && [ "$s" = 0 ]; echo $?)" "requests $(requests) exit $s"
check C1-off-no-cache "$([ ! -e $CACHE ]; echo $?)" "$(ls -la $CACHE 2>&1)"

echo "== C2 Real Weather, unmetered: fetched" >> "$OUT/fetcher.log"
settings '[Weather]' 'Look=RealWeather'
r0=$(requests); s=$(fetch)
check C2-exit "$s" "exit $s"
check C2-two-requests "$([ $(( $(requests) - r0 )) = 2 ]; echo $?)" "$(( $(requests) - r0 )) requests"
check C2-result-ok "$([ "$(state attempt.result)" = ok ]; echo $?)" "$(state attempt.result) $(state attempt.detail)"
check C2-grid-compact "$([ "$(stat -c %s $CACHE/aurora.grid)" = 65180 ]; echo $?)" "$(stat -c %s $CACHE/aurora.grid 2>&1)"
check C2-flare "$([ "$(state flare.class)" = B3.5 ]; echo $?)" "$(state flare.class)"
check C2-next-hourly "$(python3 -I -c 'import json,sys,datetime as d; s=json.load(open(sys.argv[1])); n=d.datetime.fromisoformat(s["next"].replace("Z","+00:00")); a=d.datetime.fromisoformat(s["attempt"]["time"].replace("Z","+00:00")); sys.exit(0 if (n-a).total_seconds()==3600 else 1)' $CACHE/state.json; echo $?)" "next $(state next)"

echo "== C3 the timer again at once: not due" >> "$OUT/fetcher.log"
r0=$(requests); fetch > /dev/null
check C3-not-due "$([ "$(requests)" = "$r0" ]; echo $?)" "$(( $(requests) - r0 )) requests"

echo "== C4 Update now within the minute: waits for the minute, then a conditional request answered 304" >> "$OUT/fetcher.log"
r0=$(requests); t0=$(date +%s); fetch --now > /dev/null; t1=$(date +%s)
check C4-waited-the-minute "$([ $((t1 - t0)) -ge 50 ]; echo $?)" "$((t1 - t0)) s"
check C4-not-modified "$([ "$(state attempt.result)" = notModified ]; echo $?)" "$(state attempt.result)"
check C4-conditional-sent "$(tail -n 2 $C/requests.jsonl | python3 -I -c 'import json,sys; l=[json.loads(x) for x in sys.stdin]; sys.exit(0 if all(any(h[0].lower()=="if-none-match" for h in r["headers"]) and r["status"]==304 for r in l) else 1)'; echo $?)" "$(tail -n 2 $C/requests.jsonl | cut -c1-300)"

echo "== C5 metered: nothing fetched, said once, the last data kept" >> "$OUT/fetcher.log"
echo metered > $C/nm; sleep 0.5; due_now
r0=$(requests); n0=$(notices); before=$(stat -c %s $CACHE/aurora.grid); fetch > /dev/null
check C5-no-request "$([ "$(requests)" = "$r0" ]; echo $?)" "$(( $(requests) - r0 )) requests"
check C5-held "$([ "$(state attempt.result)" = held ]; echo $?)" "$(state attempt.result)"
check C5-said-once "$([ $(( $(notices) - n0 )) = 1 ]; echo $?)" "$(( $(notices) - n0 )) notifications"
check C5-grid-kept "$([ "$(stat -c %s $CACHE/aurora.grid)" = "$before" ]; echo $?)" "grid size changed"
m0=$(stat -c %Y $CACHE/state.json); sleep 1.1; fetch > /dev/null; fetch --now > /dev/null
check C5-again-silent "$([ $(( $(notices) - n0 )) = 1 ] && [ "$(requests)" = "$r0" ]; echo $?)" "notifications $(( $(notices) - n0 )) requests $(( $(requests) - r0 ))"
python3 -I -c 'import json,sys,datetime as d; p=sys.argv[1]; s=json.load(open(p)); s["lastRequest"]=d.datetime.now(d.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"); json.dump(s, open(p, "w"))' $CACHE/state.json
t0=$(date +%s); fetch --now > /dev/null; t1=$(date +%s)
check C5-held-at-once "$([ $((t1 - t0)) -le 5 ] && [ "$(state attempt.result)" = held ]; echo $?)" "$((t1 - t0)) s, $(state attempt.result)"
due_now  # the request time put back as C5 found it: a held answer never sets it
echo guess-metered > $C/nm; sleep 0.5; fetch > /dev/null
check C5-guess-yes-held "$([ "$(requests)" = "$r0" ]; echo $?)" "$(( $(requests) - r0 )) requests"

echo "== C6 unmetered again: fetched by itself at the next tick (NOAA has a newer run)" >> "$OUT/fetcher.log"
echo 2 > $C/generation
echo unmetered > $C/nm; sleep 0.5
r0=$(requests); fetch > /dev/null
check C6-resumed "$([ $(( $(requests) - r0 )) -ge 1 ] && [ "$(state attempt.result)" != held ]; echo $?)" "$(( $(requests) - r0 )) requests, $(state attempt.result)"

echo "== C7 the person allows metered downloads" >> "$OUT/fetcher.log"
settings '[Weather]' 'Look=RealWeather' '[SpaceWeather]' 'Metered=true'
echo metered > $C/nm; sleep 0.5; due_now; r0=$(requests); fetch > /dev/null
check C7-metered-allowed "$([ $(( $(requests) - r0 )) -ge 1 ]; echo $?)" "$(( $(requests) - r0 )) requests"
settings '[Weather]' 'Look=RealWeather'; echo unmetered > $C/nm; sleep 0.5

echo "== C8 offline (NetworkManager): nothing fetched" >> "$OUT/fetcher.log"
echo offline > $C/nm; sleep 0.5; due_now; r0=$(requests); fetch > /dev/null
check C8-offline "$([ "$(state attempt.result)" = offline ] && [ "$(requests)" = "$r0" ]; echo $?)" "$(state attempt.result), $(( $(requests) - r0 )) requests"
echo unmetered > $C/nm; sleep 0.5

grid_sum=$(sha256sum < $CACHE/aurora.grid)
for case in "notfound:notFound:404" "reset:notAnswering:" "html:badData:" "slow:40:notAnswering:timeout"; do
	IFS=: read -r m a b c <<< "$case"
	if [ "$m" = slow ]; then mode="slow:$a"; want=$b; detail=$c; else mode=$m; want=$a; detail=$b; fi
	echo "== C9 $mode" >> "$OUT/fetcher.log"
	echo "$mode" > $C/mode; due_now; t0=$(date +%s); fetch > /dev/null; t1=$(date +%s)
	check "C9-$m-said" "$([ "$(state attempt.result)" = "$want" ] && { [ -z "$detail" ] || [ "$(state attempt.detail)" = "$detail" ]; }; echo $?)" "$(state attempt.result) $(state attempt.detail) in $((t1 - t0)) s"
	check "C9-$m-last-data-kept" "$([ "$(sha256sum < $CACHE/aurora.grid)" = "$grid_sum" ]; echo $?)" "grid changed"
done
echo fresh > $C/mode
c9_log=$(sed -n '/^== C9 notfound/,/^== C10/p' "$OUT/fetcher.log")
check C9-no-qt-warning "$(! grep -q -E 'QIODevice|QNetworkReply' <<< "$c9_log"; echo $?)" "$(grep -E 'QIODevice|QNetworkReply' <<< "$c9_log" | head -1)"

echo "== C10 the retry spacing doubles from five minutes, never past the hour" >> "$OUT/fetcher.log"
echo fresh > $C/mode; due_now; fetch > /dev/null
echo notfound > $C/mode
spacing=""
for _ in 1 2 3 4 5 6; do
	due_now; fetch > /dev/null
	spacing="$spacing $(python3 -I -c 'import json,sys,datetime as d; s=json.load(open(sys.argv[1])); n=d.datetime.fromisoformat(s["next"].replace("Z","+00:00")); a=d.datetime.fromisoformat(s["attempt"]["time"].replace("Z","+00:00")); print(int((n-a).total_seconds()//60))' $CACHE/state.json)"
done
check C10-doubling "$([ "$spacing" = " 5 10 20 40 60 60" ]; echo $?)" "minutes:$spacing (failures before: $(state failures))"
echo fresh > $C/mode; due_now; fetch > /dev/null
check C10-success-resets "$([ "$(state failures)" = 0 ]; echo $?)" "failures $(state failures)"

echo "== C11 every 15 minutes; only when I press Update now" >> "$OUT/fetcher.log"
settings '[Weather]' 'Look=RealWeather' '[SpaceWeather]' 'Refresh=Quarter'
due_now; fetch > /dev/null
check C11-quarter "$(python3 -I -c 'import json,sys,datetime as d; s=json.load(open(sys.argv[1])); n=d.datetime.fromisoformat(s["next"].replace("Z","+00:00")); a=d.datetime.fromisoformat(s["attempt"]["time"].replace("Z","+00:00")); sys.exit(0 if (n-a).total_seconds()==900 else 1)' $CACHE/state.json; echo $?)" "next $(state next)"
settings '[Weather]' 'Look=RealWeather' '[SpaceWeather]' 'Refresh=Manual'
due_now; r0=$(requests); fetch > /dev/null
check C11-manual-timer-silent "$([ "$(requests)" = "$r0" ]; echo $?)" "$(( $(requests) - r0 )) requests"
as_person touch $CACHE/update-now; fetch > /dev/null
check C11-manual-update-now "$([ $(( $(requests) - r0 )) -ge 1 ] && [ ! -e $CACHE/update-now ]; echo $?)" "$(( $(requests) - r0 )) requests"

echo "== C12 another look with the switch on; the switch off with Real Weather" >> "$OUT/fetcher.log"
settings '[Weather]' 'Look=Vector' '[SpaceWeather]' 'Enabled=true'
due_now; r0=$(requests); fetch > /dev/null
check C12-switch-on-wins "$([ $(( $(requests) - r0 )) -ge 1 ]; echo $?)" "$(( $(requests) - r0 )) requests"
settings '[Weather]' 'Look=RealWeather' '[SpaceWeather]' 'Enabled=false'
due_now; r0=$(requests); fetch --now > /dev/null
check C12-switch-off-wins "$([ "$(requests)" = "$r0" ]; echo $?)" "$(( $(requests) - r0 )) requests"

echo "== C14 no NetworkManager on the system bus: fetched, and the state says the metered state could not be seen" >> "$OUT/fetcher.log"
settings '[Weather]' 'Look=RealWeather'
kill "$nm_pid"; wait "$nm_pid" 2> /dev/null; sleep 0.5
due_now; r0=$(requests); fetch > /dev/null
check C14-not-held "$([ $(( $(requests) - r0 )) -ge 1 ]; echo $?)" "$(( $(requests) - r0 )) requests"
check C14-said "$([ "$(state networkManager)" = False ] && grep -q 'NetworkManager did not answer' "$OUT/fetcher.log"; echo $?)" "networkManager=$(state networkManager)"
python3 -I "$HERE/fake-nm.py" $C/nm >> "$OUT/fake-nm.log" 2>&1 &
nm_pid=$!; sleep 0.5
due_now; fetch > /dev/null
check C14-known-again "$([ "$(state networkManager)" = True ]; echo $?)" "networkManager=$(state networkManager)"

echo "== C13 every request: the two addresses, no query, the program's own name, no cookie, nothing of the place or machine" >> "$OUT/fetcher.log"
cp $C/requests.jsonl "$OUT/requests.jsonl"; cp $C/person/notifications.jsonl "$OUT/notifications.jsonl" 2>/dev/null || true
python3 -I - "$OUT/requests.jsonl" "$(hostname)" > "$OUT/requests-summary.txt" <<'PY'
import json, sys
rows = [json.loads(l) for l in open(sys.argv[1])]
paths = {'/json/ovation_aurora_latest.json', '/json/goes/primary/xray-flares-latest.json'}
bad = []
names = set()
for r in rows:
	h = {k.lower(): v for k, v in r['headers']}
	names.add(h.get('user-agent'))
	if r['path'] not in paths or '?' in r['path']: bad.append(('path', r['path']))
	if 'cookie' in h: bad.append(('cookie', h['cookie']))
	if h.get('user-agent') != 'sparky-stereo-spaceweather/0.1.0': bad.append(('agent', h.get('user-agent')))
	if h.get('host') != 'services.swpc.noaa.gov': bad.append(('host', h.get('host')))
	joined = json.dumps(r['headers']).lower()
	for word in (sys.argv[2].lower(), 'person', 'tromso', '69.6', '18.9', 'latitude', 'longitude', 'geo'):
		if word in joined or word in r['path'].lower(): bad.append(('leak', word))
print('requests', len(rows))
print('header names', sorted({k.lower() for r in rows for k, _ in r['headers']}))
print('client names', sorted(n for n in names if n))
print('statuses', sorted({str(r['status']) for r in rows}))
print('problems', bad)
sys.exit(1 if bad else 0)
PY
check C13-requests-clean "$?" "$(tail -1 "$OUT/requests-summary.txt")"

echo "failed=$failed" >> "$OUT/checks.txt"
chown -R 1000:1000 "$OUT"
exit $failed
