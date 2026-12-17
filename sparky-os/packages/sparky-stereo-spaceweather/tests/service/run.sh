#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# run.sh FETCHER FIXTURES OUT [QML_IMPORT_PATH]: the service's cases, as root in a throwaway container with no network.
# NOAA's host is answered on the loopback by noaa-standin.py (a test authority), NetworkManager by fake-nm.py on a private
# system bus, the desktop's notifications by fake-notifications.py and the person's systemd by fake-systemd.py; the
# fetcher runs as an ordinary person. QML_IMPORT_PATH holds org/sparky/spaceweather for the module's case (C18); the
# timeline case (C17) needs libfaketime. Each check prints PASS or FAIL as it happens and is one line in
# OUT/checks.txt; the last line says how many passed and failed; every request the fetcher made is in
# OUT/requests.jsonl. Exit 1 when a check fails, 2 when the run stopped before its last case.
set -uo pipefail
FETCHER=$(realpath "$1") FIX=$(realpath "$2") OUT=$3 QML_IMPORT=${4:-}
HERE=$(cd "$(dirname "$0")" && pwd)
C=/run/sw857
mkdir -p "$C" "$OUT"
chmod 755 "$C"
: > "$OUT/checks.txt"
# the run's own output on a descriptor of its own: a verdict printed while a case's output goes elsewhere (a trap that
# runs inside "fetch > /dev/null") still reaches it
exec 3>&1
failed=0 passes=0 fails=0 finished=0 case_now=start
check() { # NAME CONDITION-EXIT-STATUS DETAIL
	local line
	if [ "$2" = 0 ]; then line="PASS $1"; passes=$((passes + 1)); else line="FAIL $1: $3"; fails=$((fails + 1)); failed=1; fi
	echo "$line" >> "$OUT/checks.txt"
	echo "$line" >&3
}
# a run that stops before its last case says so, with what it had, and exits non-zero
on_exit() {
	local status=$?
	if [ "$finished" != 1 ]; then
		echo "run.sh did not finish: it stopped in case \"$case_now\" (status $status); $passes passed, $fails failed so far: $OUT/checks.txt" >&3
		echo "did not finish: stopped in $case_now" >> "$OUT/checks.txt"
		exit 2
	fi
}
trap on_exit EXIT
# a stop by a signal goes through on_exit too
trap 'exit 143' TERM INT HUP
begin() { case_now=$1; echo "== $1" >> "$OUT/fetcher.log"; }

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
# the same in the background, with $! naming the program itself (a function run with & is a subshell: killing that
# leaves its program running)
as_person_bg() { setpriv --reuid=1000 --regid=1000 --init-groups env -i HOME=$P PATH=/usr/bin:/bin LANG=C.UTF-8 \
	DBUS_SYSTEM_BUS_ADDRESS=$DBUS_SYSTEM_BUS_ADDRESS DBUS_SESSION_BUS_ADDRESS=unix:path=$C/person/session_bus "$@" & }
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
# the aurora grid due now; the Sun's X-ray class keeps its own ten-minute schedule out of the way, so a case about the grid
# never depends on when ten minutes of the run have passed (flare_due makes the X-ray class due)
due_now() { python3 -I -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); d["next"]="2000-01-01T00:00:00Z"; d["lastRequest"]="2000-01-01T00:00:00Z"; d["flareNext"]="2100-01-01T00:00:00Z"; json.dump(d, open(p, "w"))' $CACHE/state.json; }
flare_due() { python3 -I -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); d["flareNext"]="2000-01-01T00:00:00Z"; d["lastRequest"]="2000-01-01T00:00:00Z"; json.dump(d, open(p, "w"))' $CACHE/state.json; }
# requests from line START on to one of the two addresses (grid or flare)
asked() { tail -n +$(( $1 + 1 )) $C/requests.jsonl 2>/dev/null | grep -c "$([ "$2" = grid ] && echo ovation_aurora_latest || echo xray-flares-latest)"; }
fetch() { as_person "$FETCHER" "$@" >> "$OUT/fetcher.log" 2>&1; echo $?; }
notices() { [ -e $C/person/notifications.jsonl ] && wc -l < $C/person/notifications.jsonl || echo 0; }

begin "C1 another look, never opened: nothing fetched, nothing written"
settings '[Weather]' 'Look=Photoreal'
r0=$(requests); s=$(fetch); fetch --now > /dev/null
check C1-off-no-request "$([ "$(requests)" = "$r0" ] && [ "$s" = 0 ]; echo $?)" "requests $(requests) exit $s"
check C1-off-no-cache "$([ ! -e $CACHE ]; echo $?)" "$(ls -la $CACHE 2>&1)"

begin "C2 Real Weather, unmetered: fetched"
# a forecast that lasts past the hour, so the hourly interval is what C2-next-hourly measures (since 0.1.1 a forecast that
# runs out sooner sets the next download, C15)
echo 90 > $C/lead
settings '[Weather]' 'Look=RealWeather'
r0=$(requests); s=$(fetch)
check C2-exit "$s" "exit $s"
check C2-two-requests "$([ $(( $(requests) - r0 )) = 2 ]; echo $?)" "$(( $(requests) - r0 )) requests"
check C2-result-ok "$([ "$(state attempt.result)" = ok ]; echo $?)" "$(state attempt.result) $(state attempt.detail)"
check C2-grid-compact "$([ "$(stat -c %s $CACHE/aurora.grid)" = 65180 ]; echo $?)" "$(stat -c %s $CACHE/aurora.grid 2>&1)"
check C2-flare "$([ "$(state flare.class)" = B3.5 ]; echo $?)" "$(state flare.class)"
check C2-next-hourly "$(python3 -I -c 'import json,sys,datetime as d; s=json.load(open(sys.argv[1])); n=d.datetime.fromisoformat(s["next"].replace("Z","+00:00")); a=d.datetime.fromisoformat(s["attempt"]["time"].replace("Z","+00:00")); sys.exit(0 if (n-a).total_seconds()==3600 else 1)' $CACHE/state.json; echo $?)" "next $(state next)"

begin "C3 the timer again at once: not due"
r0=$(requests); fetch > /dev/null
check C3-not-due "$([ "$(requests)" = "$r0" ]; echo $?)" "$(( $(requests) - r0 )) requests"

begin "C4 Update now within the minute: waits for the minute, then a conditional request answered 304"
r0=$(requests); t0=$(date +%s); fetch --now > /dev/null; t1=$(date +%s)
check C4-waited-the-minute "$([ $((t1 - t0)) -ge 50 ]; echo $?)" "$((t1 - t0)) s"
check C4-not-modified "$([ "$(state attempt.result)" = notModified ]; echo $?)" "$(state attempt.result)"
check C4-conditional-sent "$(tail -n 2 $C/requests.jsonl | python3 -I -c 'import json,sys; l=[json.loads(x) for x in sys.stdin]; sys.exit(0 if all(any(h[0].lower()=="if-none-match" for h in r["headers"]) and r["status"]==304 for r in l) else 1)'; echo $?)" "$(tail -n 2 $C/requests.jsonl | cut -c1-300)"

begin "C5 metered: nothing fetched, said once, the last data kept"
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

begin "C6 unmetered again: fetched by itself at the next tick (NOAA has a newer run)"
echo 2 > $C/generation
echo unmetered > $C/nm; sleep 0.5
r0=$(requests); fetch > /dev/null
check C6-resumed "$([ $(( $(requests) - r0 )) -ge 1 ] && [ "$(state attempt.result)" != held ]; echo $?)" "$(( $(requests) - r0 )) requests, $(state attempt.result)"

begin "C7 the person allows metered downloads"
settings '[Weather]' 'Look=RealWeather' '[SpaceWeather]' 'Metered=true'
echo metered > $C/nm; sleep 0.5; due_now; r0=$(requests); fetch > /dev/null
check C7-metered-allowed "$([ $(( $(requests) - r0 )) -ge 1 ]; echo $?)" "$(( $(requests) - r0 )) requests"
settings '[Weather]' 'Look=RealWeather'; echo unmetered > $C/nm; sleep 0.5

begin "C8 offline (NetworkManager): nothing fetched"
echo offline > $C/nm; sleep 0.5; due_now; r0=$(requests); fetch > /dev/null
check C8-offline "$([ "$(state attempt.result)" = offline ] && [ "$(requests)" = "$r0" ]; echo $?)" "$(state attempt.result), $(( $(requests) - r0 )) requests"
echo unmetered > $C/nm; sleep 0.5

grid_sum=$(sha256sum < $CACHE/aurora.grid)
for case in "notfound:notFound:404" "reset:notAnswering:" "html:badData:" "slow:40:notAnswering:timeout"; do
	IFS=: read -r m a b c <<< "$case"
	if [ "$m" = slow ]; then mode="slow:$a"; want=$b; detail=$c; else mode=$m; want=$a; detail=$b; fi
	begin "C9 $mode"
	echo "$mode" > $C/mode; due_now; rs=$(requests); t0=$(date +%s); fetch > /dev/null; t1=$(date +%s)
	# the stand-in logs a request when its answer ends: wait for the stalled one, or it lands in a later case's count
	if [ "$m" = slow ]; then for _ in $(seq 100); do [ "$(requests)" -gt "$rs" ] && break; sleep 0.5; done; fi
	check "C9-$m-said" "$([ "$(state attempt.result)" = "$want" ] && { [ -z "$detail" ] || [ "$(state attempt.detail)" = "$detail" ]; }; echo $?)" "$(state attempt.result) $(state attempt.detail) in $((t1 - t0)) s"
	check "C9-$m-last-data-kept" "$([ "$(sha256sum < $CACHE/aurora.grid)" = "$grid_sum" ]; echo $?)" "grid changed"
done
echo fresh > $C/mode
c9_log=$(sed -n '/^== C9 notfound/,/^== C10/p' "$OUT/fetcher.log")
check C9-no-qt-warning "$(! grep -q -E 'QIODevice|QNetworkReply' <<< "$c9_log"; echo $?)" "$(grep -E 'QIODevice|QNetworkReply' <<< "$c9_log" | head -1)"

begin "C10 the retry spacing doubles from five minutes, never past the hour"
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

begin "C11 every 15 minutes; only when I press Update now"
settings '[Weather]' 'Look=RealWeather' '[SpaceWeather]' 'Refresh=Quarter'
due_now; fetch > /dev/null
check C11-quarter "$(python3 -I -c 'import json,sys,datetime as d; s=json.load(open(sys.argv[1])); n=d.datetime.fromisoformat(s["next"].replace("Z","+00:00")); a=d.datetime.fromisoformat(s["attempt"]["time"].replace("Z","+00:00")); sys.exit(0 if (n-a).total_seconds()==900 else 1)' $CACHE/state.json; echo $?)" "next $(state next)"
settings '[Weather]' 'Look=RealWeather' '[SpaceWeather]' 'Refresh=Manual'
due_now; r0=$(requests); fetch > /dev/null
check C11-manual-timer-silent "$([ "$(requests)" = "$r0" ]; echo $?)" "$(( $(requests) - r0 )) requests"
as_person touch $CACHE/update-now; fetch > /dev/null
check C11-manual-update-now "$([ $(( $(requests) - r0 )) -ge 1 ] && [ ! -e $CACHE/update-now ]; echo $?)" "$(( $(requests) - r0 )) requests"

begin "C12 another look with the switch on; the switch off with Real Weather"
settings '[Weather]' 'Look=Vector' '[SpaceWeather]' 'Enabled=true'
due_now; r0=$(requests); fetch > /dev/null
check C12-switch-on-wins "$([ $(( $(requests) - r0 )) -ge 1 ]; echo $?)" "$(( $(requests) - r0 )) requests"
settings '[Weather]' 'Look=RealWeather' '[SpaceWeather]' 'Enabled=false' 'Sun=false'
due_now; r0=$(requests); fetch --now > /dev/null
check C12-switch-off-wins "$([ "$(requests)" = "$r0" ]; echo $?)" "$(( $(requests) - r0 )) requests"

begin "C14 no NetworkManager on the system bus: fetched, and the state says the metered state could not be seen"
settings '[Weather]' 'Look=RealWeather'
kill "$nm_pid"; wait "$nm_pid" 2> /dev/null; sleep 0.5
due_now; r0=$(requests); fetch > /dev/null
check C14-not-held "$([ $(( $(requests) - r0 )) -ge 1 ]; echo $?)" "$(( $(requests) - r0 )) requests"
check C14-said "$([ "$(state networkManager)" = False ] && grep -q 'NetworkManager did not answer' "$OUT/fetcher.log"; echo $?)" "networkManager=$(state networkManager)"
python3 -I "$HERE/fake-nm.py" $C/nm >> "$OUT/fake-nm.log" 2>&1 &
nm_pid=$!; sleep 0.5
due_now; fetch > /dev/null
check C14-known-again "$([ "$(state networkManager)" = True ]; echo $?)" "networkManager=$(state networkManager)"

# The cases of 0.1.1 (queue row 857, continuation 2): helpers
delay_s() { python3 -I -c 'import json,sys,datetime as d; s=json.load(open(sys.argv[1])); n=d.datetime.fromisoformat(s["next"].replace("Z","+00:00")); a=d.datetime.fromisoformat(s["attempt"]["time"].replace("Z","+00:00")); print(int((n-a).total_seconds()))' $CACHE/state.json 2>/dev/null || echo none; }
forecast_s() { python3 -I -c 'import json,sys,datetime as d; s=json.load(open(sys.argv[1])); n=d.datetime.fromisoformat(s["grid"]["forecast"].replace("Z","+00:00")); a=d.datetime.fromisoformat(s["attempt"]["time"].replace("Z","+00:00")); print(int((n-a).total_seconds()))' $CACHE/state.json 2>/dev/null || echo none; }
# next == five minutes (one timer tick) before the forecast's own time, to the second (the attempt's time is written
# without its milliseconds)
before_forecast() { local d f; d=$(delay_s); f=$(forecast_s); [ "$d" != none ] && [ "$f" != none ] && [ $((d - f + 300)) -ge -1 ] && [ $((d - f + 300)) -le 0 ]; }
systemd_start() { as_person_bg python3 -I "$HERE/fake-systemd.py" $C/person/systemd.jsonl "$@" >> "$OUT/fake-systemd.log" 2>&1; sd_pid=$!; sleep 0.7; }
# records of the systemd stand-in's log from line START on that have every KEY=VALUE given
sd_match() { [ -e $C/person/systemd.jsonl ] && python3 -I -c 'import json,sys
want=dict(a.split("=", 1) for a in sys.argv[3:])
print(sum(1 for r in map(json.loads, open(sys.argv[1]).readlines()[int(sys.argv[2]):]) if all(str(r.get(k)) == v for k, v in want.items())))' $C/person/systemd.jsonl "$@" || echo 0; }
# the units of the start and stop calls from line START on, in order ("service timer"), and who made them
sd_order() { python3 -I -c 'import json,sys; c=[r for r in map(json.loads, open(sys.argv[1]).readlines()[int(sys.argv[2]):]) if r.get("event")=="call"]
print(" ".join(r["method"][:-4].lower() + ":" + r["unit"].rsplit(".", 1)[1] for r in c))' $C/person/systemd.jsonl "$1" 2>/dev/null; }
sd_callers() { python3 -I -c 'import json,sys; print(" ".join(sorted({r["caller"] for r in map(json.loads, open(sys.argv[1]).readlines()[int(sys.argv[2]):]) if r.get("event")=="call"})))' $C/person/systemd.jsonl "$1" 2>/dev/null; }
sd_count() { [ -e $C/person/systemd.jsonl ] && wc -l < $C/person/systemd.jsonl || echo 0; }
# an observation that is a measured number, not a verdict: one line, never counted as passed or failed
measured() { echo "MEASURED $1: $2" >> "$OUT/checks.txt"; echo "MEASURED $1: $2" >&3; }
systemd_stop() { kill "$sd_pid" 2> /dev/null; wait "$sd_pid" 2> /dev/null; sleep 0.3; }
sd_calls() { [ -e $C/person/systemd.jsonl ] && python3 -I -c 'import json,sys; print(sum(1 for l in open(sys.argv[1]) if (lambda r: r.get("event")=="call" and r["method"]==sys.argv[2] and r["unit"]==sys.argv[3])(json.loads(l))))' $C/person/systemd.jsonl "$1" "$2" || echo 0; }
sd_last_caller() { python3 -I -c 'import json,sys; c=[r for r in map(json.loads, open(sys.argv[1])) if r.get("event")=="call"]; print(c[-1]["caller"] if c else "")' $C/person/systemd.jsonl 2>/dev/null; }
log_since() { tail -n +$(( $1 + 1 )) "$OUT/fetcher.log"; }
TIMER=sparky-stereo-spaceweather.timer

begin "C16 space weather off: the person's systemd stops the timer for the session, one log line, exit 0"
systemd_start
settings '[Weather]' 'Look=Photoreal'
r0=$(requests); l0=$(wc -l < "$OUT/fetcher.log"); s=$(fetch)
said=$(log_since "$l0")
check C16-off-stops-timer "$([ "$(sd_calls StopUnit $TIMER)" = 1 ] && [ "$s" = 0 ] && [ "$(requests)" = "$r0" ]; echo $?)" "StopUnit $(sd_calls StopUnit $TIMER) by $(sd_last_caller), exit $s, $(( $(requests) - r0 )) requests"
check C16-off-said-once "$([ "$(grep -c . <<< "$said")" = 1 ] && grep -q 'its timer is stopped for this session' <<< "$said"; echo $?)" "log: ${said:-nothing}"

begin "C16 space weather on: the timer is left alone"
settings '[Weather]' 'Look=RealWeather'
s0=$(sd_calls StopUnit $TIMER); due_now; fetch > /dev/null
check C16-on-timer-kept "$([ "$(sd_calls StopUnit $TIMER)" = "$s0" ]; echo $?)" "StopUnit $s0 before, $(sd_calls StopUnit $TIMER) after"
systemd_stop

begin "C16 no systemd user manager answering: exit 0, the reason logged"
settings '[Weather]' 'Look=Photoreal'
l0=$(wc -l < "$OUT/fetcher.log"); s=$(fetch)
said=$(log_since "$l0")
check C16-no-systemd-said "$([ "$s" = 0 ] && grep -q 'its timer could not be stopped (org.freedesktop.DBus.Error.ServiceUnknown' <<< "$said"; echo $?)" "exit $s, log: ${said:-nothing}"

begin "C19 refresh only on Update now: the timer stopped at its first start, no start after it in a minute of 20 s ticks"
settings '[Weather]' 'Look=RealWeather' '[SpaceWeather]' 'Refresh=Manual'
l0=$(sd_count); r0=$(requests)
# the stand-in runs as the person: the program's output goes to a file of the person's, then into the run's log
systemd_start --exec "$FETCHER" --journal $C/person/c19-journal.log --login-start 1 --tick 20
sleep 4; first=$(sd_match "$l0" event=run why=timer)
sleep 66; runs=$(sd_match "$l0" event=run why=timer); stops=$(sd_match "$l0" event=call method=StopUnit unit=$TIMER)
systemd_stop
cat $C/person/c19-journal.log >> "$OUT/fetcher.log" 2> /dev/null
check C19-manual-stops-timer "$([ "$stops" = 1 ]; echo $?)" "StopUnit $stops in 70 s"
check C19-manual-no-start-after "$([ "$first" = 1 ] && [ "$runs" = 1 ]; echo $?)" "$first start at the first tick, $runs in 70 s of 20 s ticks"
check C19-manual-no-request "$([ "$(requests)" = "$r0" ]; echo $?)" "$(( $(requests) - r0 )) requests"
as_person touch $CACHE/update-now; fetch > /dev/null
check C19-manual-update-now-works "$([ $(( $(requests) - r0 )) -ge 1 ] && [ ! -e $CACHE/update-now ]; echo $?)" "$(( $(requests) - r0 )) requests"

begin "C21 the timer could not be stopped: said once per login, not at every start"
settings '[Weather]' 'Look=Photoreal'
RT=$C/person/runtime; mkdir -p $RT; chown 1000:1000 $RT; chmod 700 $RT
l0=$(wc -l < "$OUT/fetcher.log")
for _ in 1 2 3; do as_person env XDG_RUNTIME_DIR=$RT "$FETCHER" >> "$OUT/fetcher.log" 2>&1; done
n1=$(log_since "$l0" | grep -c 'its timer could not be stopped')
# the person's last session ended and a new login began: systemd empties the runtime folder
rm -f "$RT/sparky-stereo-spaceweather/timer-not-stopped"
settings '[Weather]' 'Look=RealWeather' '[SpaceWeather]' 'Refresh=Manual'
for _ in 1 2; do as_person env XDG_RUNTIME_DIR=$RT "$FETCHER" >> "$OUT/fetcher.log" 2>&1; done
n2=$(log_since "$l0" | grep -c 'its timer could not be stopped')
check C21-said-once-per-login "$([ "$n1" = 1 ] && [ "$n2" = 2 ]; echo $?)" "$n1 lines in three starts of one login, $n2 after two starts of the next"
settings '[Weather]' 'Look=RealWeather'

begin "C15 hourly: the next download five minutes before the forecast's own time when it runs out before the hour"
settings '[Weather]' 'Look=RealWeather'
echo fresh > $C/mode; echo 50 > $C/lead; echo c15a > $C/generation
due_now; fetch > /dev/null
check C15-next-before-forecast "$(before_forecast && [ "$(delay_s)" -lt 3600 ]; echo $?)" "next in $(delay_s) s, forecast in $(forecast_s) s"

begin "C15 never sooner than the timer's five minutes after the last download"
echo 2 > $C/lead; echo c15b > $C/generation
due_now; fetch > /dev/null
check C15-five-minutes-at-least "$([ "$(delay_s)" = 300 ]; echo $?)" "next in $(delay_s) s, forecast in $(forecast_s) s"

begin "C15 every 15 minutes: the interval, or the forecast's time when that comes first"
settings '[Weather]' 'Look=RealWeather' '[SpaceWeather]' 'Refresh=Quarter'
echo 50 > $C/lead; echo c15c > $C/generation; due_now; fetch > /dev/null
check C15-quarter-interval-first "$([ "$(delay_s)" = 900 ]; echo $?)" "next in $(delay_s) s, forecast in $(forecast_s) s"
echo 14 > $C/lead; echo c15d > $C/generation; due_now; fetch > /dev/null
check C15-quarter-forecast-first "$(before_forecast && [ "$(delay_s)" -lt 900 ]; echo $?)" "next in $(delay_s) s, forecast in $(forecast_s) s"

begin "C15 a forecast already passed when it arrives: five minutes, then the doubling spacing, never a loop"
settings '[Weather]' 'Look=RealWeather'
echo past > $C/mode; echo c15e > $C/generation
r0=$(requests); l0=$(wc -l < "$OUT/fetcher.log"); spacing=""
for _ in 1 2 3 4 5 6; do due_now; fetch > /dev/null; d=$(delay_s); spacing="$spacing $([ "$d" = none ] && echo none || echo $((d / 60)))"; done
check C15-passed-doubling "$([ "$spacing" = " 5 10 20 40 60 60" ]; echo $?)" "minutes:$spacing"
check C15-passed-no-loop "$([ $(( $(requests) - r0 )) = 6 ]; echo $?)" "$(( $(requests) - r0 )) requests in six runs (the grid's; the X-ray class keeps its own schedule)"
check C15-passed-said "$([ "$(log_since "$l0" | grep -c 'had already passed when it arrived')" = 6 ]; echo $?)" "$(log_since "$l0" | grep -c 'had already passed') lines"

begin "C15 a forecast ahead again: the spacing starts over"
echo fresh > $C/mode; echo 50 > $C/lead; echo c15f > $C/generation; due_now; fetch > /dev/null
check C15-passed-resets "$([ "$(state passedForecasts)" = 0 ] && before_forecast; echo $?)" "passedForecasts '$(state passedForecasts)', next in $(delay_s) s, forecast in $(forecast_s) s"

begin "C18 the module: the timer started while space weather is on with a timed refresh, at load and when that becomes true; a run at once when the person switches it on"
QML=/usr/lib/qt6/bin/qml
qml_run() { as_person_bg env QML_IMPORT_PATH="$QML_IMPORT" QT_QPA_PLATFORM=offscreen "$QML" -a core "$HERE/status-probe.qml" >> "$1" 2>&1; q=$!; sleep "${2:-3}"; }
qml_stop() { kill "$q" 2> /dev/null; wait "$q" 2> /dev/null; }
if [ -z "$QML_IMPORT" ] || [ ! -e "$QML_IMPORT/org/sparky/spaceweather/qmldir" ] || [ ! -x "$QML" ]; then
	check C18-module-ran 1 "not run: QML import path '${QML_IMPORT}', qml tool: $(ls "$QML" 2>&1)"
else
	systemd_start
	settings '[Weather]' 'Look=Photoreal'
	l0=$(sd_count); qml_run "$OUT/qml.log"
	check C18-off-at-load-no-start "$([ -z "$(sd_order "$l0")" ]; echo $?)" "calls: '$(sd_order "$l0")'"
	l1=$(sd_count); settings '[Weather]' 'Look=Photoreal' '[SpaceWeather]' 'Enabled=true'; sleep 2
	check C18-switched-on-runs-then-starts "$([ "$(sd_order "$l1")" = "start:service start:timer" ] && [ "$(sd_callers "$l1")" = qml ]; echo $?)" "calls: '$(sd_order "$l1")' by '$(sd_callers "$l1")'"
	l2=$(sd_count); settings '[Weather]' 'Look=Photoreal' '[SpaceWeather]' 'Enabled=true' 'Level=50'; sleep 2
	check C18-change-while-on-no-start "$([ -z "$(sd_order "$l2")" ]; echo $?)" "calls: '$(sd_order "$l2")' for another setting"
	l3=$(sd_count); settings '[Weather]' 'Look=Photoreal' '[SpaceWeather]' 'Enabled=true' 'Level=50' 'Refresh=Manual'; sleep 2
	check C18-manual-chosen-no-start "$([ -z "$(sd_order "$l3")" ]; echo $?)" "calls: '$(sd_order "$l3")'"
	l4=$(sd_count); settings '[Weather]' 'Look=Photoreal' '[SpaceWeather]' 'Enabled=true' 'Level=50' 'Refresh=Hourly'; sleep 2
	check C18-hourly-chosen-starts-timer "$([ "$(sd_order "$l4")" = "start:timer" ]; echo $?)" "calls: '$(sd_order "$l4")'"
	qml_stop
	l5=$(sd_count); qml_run "$OUT/qml.log"; qml_stop
	check C18-on-at-load-starts-timer-only "$([ "$(sd_order "$l5")" = "start:timer" ]; echo $?)" "calls at load: '$(sd_order "$l5")'"
	settings '[Weather]' 'Look=RealWeather' '[SpaceWeather]' 'Enabled=false' 'Sun=false'
	l7=$(sd_count); qml_run "$OUT/qml.log"
	check C18-both-off-at-load-no-start "$([ -z "$(sd_order "$l7")" ]; echo $?)" "calls: '$(sd_order "$l7")'"
	l8=$(sd_count); settings '[Weather]' 'Look=RealWeather' '[SpaceWeather]' 'Enabled=false' 'Sun=true'; sleep 2
	check C18-sun-switched-on-runs-then-starts "$([ "$(sd_order "$l8")" = "start:service start:timer" ]; echo $?)" "calls: '$(sd_order "$l8")'"
	l9=$(sd_count); settings '[Weather]' 'Look=RealWeather' '[SpaceWeather]' 'Enabled=true' 'Sun=true'; sleep 2
	check C18-aurora-switched-on-beside-sun-runs "$([ "$(sd_order "$l9")" = "start:service" ]; echo $?)" "calls: '$(sd_order "$l9")'"
	l10=$(sd_count); settings '[Weather]' 'Look=Photoreal' '[SpaceWeather]' 'Sun=true'; sleep 2
	check C18-sun-in-another-look-no-start "$([ -z "$(sd_order "$l10")" ]; echo $?)" "calls: '$(sd_order "$l10")' (the look has no states)"
	qml_stop
	settings '[Weather]' 'Look=Photoreal'
	qml_run "$OUT/qml.log"
	l6=$(sd_count); settings '[Weather]' 'Look=Photoreal' '[SpaceWeather]' 'Enabled=true' 'Refresh=Manual'; sleep 2
	qml_stop
	check C18-switched-on-manual-no-start "$([ -z "$(sd_order "$l6")" ]; echo $?)" "calls: '$(sd_order "$l6")'"
	systemd_stop
	settings '[Weather]' 'Look=Photoreal'
	qml_run "$OUT/qml-no-systemd.log" 2
	settings '[Weather]' 'Look=Photoreal' '[SpaceWeather]' 'Enabled=true'; sleep 3
	qml_stop
	check C18-failed-start-said "$(grep -q "lastError 'The regular space weather updates could not be started: " "$OUT/qml-no-systemd.log"; echo $?)" "$(grep -m1 lastError "$OUT/qml-no-systemd.log" | tail -1)"
fi

FT=/usr/lib/x86_64-linux-gnu/faketime/libfaketime.so.1
# timeline NAME LEAD MODE SPACINGS COUNT: the fetcher started COUNT times at a fake clock, the ticks SPACINGS seconds apart
# (a comma list, used in turn), NOAA answering in MODE with LEAD minutes; OUT/timeline-NAME.txt has one line a tick (the
# tick, the cached forecast, the attempt's time, requests so far) and OUT/timeline-NAME-summary.txt what it gives
timeline() {
	local name=$1 lead=$2 mode=$3 spacings=$4 count=$5 t0 t k f a r0 i=0
	local -a steps
	IFS=, read -r -a steps <<< "$spacings"
	settings '[Weather]' 'Look=RealWeather'
	echo "$mode" > $C/mode; echo "$lead" > $C/lead; echo "$name" > $C/generation
	rm -f $CACHE/state.json $CACHE/aurora.grid
	# the first tick 10 to 15 minutes ahead (inside the test authority's validity), 2.5 minutes after a NOAA run
	t0=$(( ( $(date +%s) / 300 + 3 ) * 300 + 150 ))
	r0=$(requests); : > "$OUT/timeline-$name.txt"; t=$t0
	for k in $(seq 0 $((count - 1))); do
		echo $t > $C/clock
		as_person env LD_PRELOAD="$FT" FAKETIME="@$(date -u -d @$t '+%Y-%m-%d %H:%M:%S')" TZ=UTC FAKETIME_DONT_FAKE_MONOTONIC=1 \
			"$FETCHER" >> "$OUT/fetcher.log" 2>&1
		f=$(state grid.forecast); a=$(state attempt.time)
		x=$(state flareAttempt.time)
		printf '%s %s %s %s %s\n' "$t" "${f:--}" "${a:--}" "$(requests)" "${x:--}" >> "$OUT/timeline-$name.txt"
		t=$((t + ${steps[i % ${#steps[@]}]})); i=$((i + 1))
	done
	rm -f $C/clock
	python3 -I - "$OUT/timeline-$name.txt" $C/requests.jsonl "$r0" > "$OUT/timeline-$name-summary.txt" <<'PY'
import json, sys
from datetime import datetime
rows = [l.split() for l in open(sys.argv[1])]
iso = lambda s: datetime.fromisoformat(s.replace('Z', '+00:00')).timestamp()
ticks = [int(r[0]) for r in rows]
forecast = [iso(r[1]) if r[1].endswith('Z') else None for r in rows]
asked = [r[2] for r in rows]
requests = [json.loads(l) for l in open(sys.argv[2])][int(sys.argv[3]):]
gaps, hidden = [], 0
for k in range(len(ticks) - 1):
	f = forecast[k]
	if f is None:
		continue
	gap = max(0, ticks[k + 1] - max(ticks[k], f))
	if gap:
		# a gap goes on across ticks until a forecast ahead arrives
		if gaps and gaps[-1][1] == ticks[k]:
			gaps[-1][1] = ticks[k + 1]; gaps[-1][2] += gap
		else:
			gaps.append([max(ticks[k], f), ticks[k + 1], gap])
		hidden += gap
grid = [r for r in requests if r['path'].endswith('ovation_aurora_latest.json')]
flare = [r for r in requests if r['path'].endswith('xray-flares-latest.json')]
span = (ticks[-1] - ticks[0]) / 3600
at = [int((iso(asked[k]) - ticks[0]) // 60) for k in range(len(rows)) if asked[k].endswith('Z') and (k == 0 or asked[k] != asked[k - 1])]
print('ticks %d over %.2f h; grid requests %d (200: %d, 304: %d); all requests %d' % (len(ticks), span, len(grid),
	sum(1 for r in grid if r['status'] == 200), sum(1 for r in grid if r['status'] == 304), len(requests)))
print('minutes without a forecast ahead: %.1f; gaps: %s' % (hidden / 60, ' '.join('%.1f' % (g[2] / 60) for g in gaps) or 'none'))
print('longest %.1f' % (max((g[2] for g in gaps), default=0) / 60))
print('requests at minutes: %s' % ' '.join(map(str, at)))
print('minutes between requests: %s' % ' '.join(str(b - a) for a, b in zip(at, at[1:])))
print('per hour: grid %.2f, X-ray %.2f, all %.2f' % (len(grid) / span, len(flare) / span, len(requests) / span))
print('grid bytes on the wire: %d (%.0f a day at this rate)' % (sum(r['wire_bytes'] for r in grid), sum(r['wire_bytes'] for r in grid) / span * 24))
xat = [int((iso(rows[k][4]) - ticks[0]) // 60) for k in range(len(rows)) if rows[k][4].endswith('Z') and (k == 0 or rows[k][4] != rows[k - 1][4])]
print('X-ray requests at minutes: %s' % ' '.join(map(str, xat)))
print('minutes between X-ray requests: %s' % ' '.join(str(b - a) for a, b in zip(xat, xat[1:])))
print('X-ray bytes on the wire: %d (%.0f a day at this rate)' % (sum(r['wire_bytes'] for r in flare), sum(r['wire_bytes'] for r in flare) / span * 24))
PY
	cat "$OUT/timeline-$name-summary.txt" >> "$OUT/fetcher.log"
}
summary() { sed -n "$2" "$OUT/timeline-$1-summary.txt"; }

begin "C17 the timeline: a five-minute timer over four hours of NOAA runs every five minutes, at a 30, 53 and 90 minute lead"
if [ ! -e "$FT" ]; then
	check C17-timeline-ran 1 "not run: libfaketime missing ($FT)"
else
	for lead in 30 53 90; do
		timeline "c17-$lead" "$lead" runs 300 48
		longest=$(summary "c17-$lead" 's/^longest //p')
		grid_requests=$(summary "c17-$lead" 's/^ticks [0-9]* over [0-9.]* h; grid requests \([0-9]*\).*/\1/p')
		# at most one request for each forecast that runs out within the hour, and one an hour
		most=$(( 4 * 60 / (lead < 60 ? lead - 5 : 60) + 1 ))
		check "C17-continuous-$lead" "$(python3 -I -c 'import sys; sys.exit(0 if float(sys.argv[1]) == 0 else 1)' "${longest:-99}"; echo $?)" "$(summary "c17-$lead" 2p)"
		check "C17-no-loop-$lead" "$([ -n "$grid_requests" ] && [ "$grid_requests" -le "$most" ]; echo $?)" "$(summary "c17-$lead" 1p), at most $most"
		measured "C17-requests-$lead" "$(summary "c17-$lead" 6p); minutes between: $(summary "c17-$lead" 's/^minutes between requests: //p'); $(summary "c17-$lead" 7p)"
	done
fi

begin "C20 the request returns the same forecast as before: asked again after five minutes, never faster"
if [ ! -e "$FT" ]; then
	check C20-timeline-ran 1 "not run: libfaketime missing ($FT)"
else
	# NOAA's file unchanged for half an hour (one body, its forecast 12 minutes ahead): a tick every minute, the
	# timer's five minutes being the program's own rule here
	timeline c20 12 fresh 60 31
	between=$(summary c20 's/^minutes between requests: //p')
	check C20-again-after-five-minutes "$([ "$(awk '{print $2}' <<< "$between")" = 5 ]; echo $?)" "requests at minutes $(summary c20 's/^requests at minutes: //p'), $(summary c20 1p)"
	check C20-never-faster "$(python3 -I -c 'import sys; g=[int(x) for x in sys.argv[1].split()]; sys.exit(0 if g and min(g) >= 5 else 1)' "$between"; echo $?)" "minutes between requests: $between"
fi
echo fresh > $C/mode; settings '[Weather]' 'Look=RealWeather'

begin "C22 only the Sun's activity on: the X-ray class on its own schedule, never the aurora grid"
settings '[Weather]' 'Look=RealWeather' '[SpaceWeather]' 'Enabled=false'
rm -f $CACHE/state.json $CACHE/aurora.grid; echo fresh > $C/mode; echo c22 > $C/generation
r0=$(requests); s=$(fetch)
check C22-sun-only-xray "$([ "$s" = 0 ] && [ "$(asked "$r0" flare)" = 1 ] && [ "$(asked "$r0" grid)" = 0 ] && [ "$(state flare.class)" = B3.5 ]; echo $?)" "exit $s, X-ray $(asked "$r0" flare), grid $(asked "$r0" grid), class '$(state flare.class)'"
check C22-sun-only-no-grid-file "$([ ! -e $CACHE/aurora.grid ]; echo $?)" "$(ls $CACHE)"
check C22-ten-minutes "$(python3 -I -c 'import json,sys,datetime as d; s=json.load(open(sys.argv[1])); f=lambda v: d.datetime.fromisoformat(v.replace("Z","+00:00")); sys.exit(0 if (f(s["flareNext"])-f(s["flareAttempt"]["time"])).total_seconds()==600 else 1)' $CACHE/state.json; echo $?)" "flareNext $(state flareNext), asked $(state flareAttempt.time)"
r1=$(requests); fetch > /dev/null
check C22-not-due "$([ "$(requests)" = "$r1" ]; echo $?)" "$(( $(requests) - r1 )) requests"
flare_due; r2=$(requests); fetch > /dev/null
check C22-due-again "$([ "$(asked "$r2" flare)" = 1 ] && [ "$(asked "$r2" grid)" = 0 ]; echo $?)" "X-ray $(asked "$r2" flare), grid $(asked "$r2" grid)"
check C22-conditional "$(tail -n 1 $C/requests.jsonl | python3 -I -c 'import json,sys; r=json.loads(sys.stdin.read()); sys.exit(0 if any(h[0].lower()=="if-none-match" for h in r["headers"]) and r["wire_bytes"] < 1024 else 1)'; echo $?)" "$(tail -n 1 $C/requests.jsonl | cut -c1-200)"

begin "C23 both on: the X-ray class on its own ten minutes, the grid on its own; only the aurora: the X-ray class with each grid download"
settings '[Weather]' 'Look=RealWeather'
due_now; r0=$(requests); fetch > /dev/null
check C23-grid-alone "$([ "$(asked "$r0" grid)" = 1 ] && [ "$(asked "$r0" flare)" = 0 ]; echo $?)" "grid $(asked "$r0" grid), X-ray $(asked "$r0" flare)"
flare_due; r1=$(requests); fetch > /dev/null
check C23-xray-alone "$([ "$(asked "$r1" flare)" = 1 ] && [ "$(asked "$r1" grid)" = 0 ]; echo $?)" "X-ray $(asked "$r1" flare), grid $(asked "$r1" grid)"
settings '[Weather]' 'Look=RealWeather' '[SpaceWeather]' 'Sun=false'
due_now; r2=$(requests); fetch > /dev/null
check C23-aurora-only-with-grid "$([ "$(asked "$r2" grid)" = 1 ] && [ "$(asked "$r2" flare)" = 1 ] && [ -z "$(state flareNext)" ]; echo $?)" "grid $(asked "$r2" grid), X-ray $(asked "$r2" flare), flareNext '$(state flareNext)'"

begin "C24 Update now asks for both; on Manual nothing else"
settings '[Weather]' 'Look=RealWeather' '[SpaceWeather]' 'Refresh=Manual'
python3 -I -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); d["lastRequest"]="2000-01-01T00:00:00Z"; json.dump(d, open(p, "w"))' $CACHE/state.json
r0=$(requests); fetch > /dev/null
check C24-manual-nothing "$([ "$(requests)" = "$r0" ]; echo $?)" "$(( $(requests) - r0 )) requests"
fetch --now > /dev/null
check C24-update-now-both "$([ "$(asked "$r0" grid)" = 1 ] && [ "$(asked "$r0" flare)" = 1 ] && [ -z "$(state flareNext)" ] && [ -z "$(state next)" ]; echo $?)" "grid $(asked "$r0" grid), X-ray $(asked "$r0" flare), next '$(state next)', flareNext '$(state flareNext)'"

begin "C25 metered holds both; unmetered again: the X-ray class by itself, and the page's pause is over"
settings '[Weather]' 'Look=RealWeather' '[SpaceWeather]' 'Enabled=false'
echo metered > $C/nm; sleep 0.5; flare_due; r0=$(requests); fetch > /dev/null
check C25-metered-xray-held "$([ "$(requests)" = "$r0" ] && [ "$(state attempt.result)" = held ]; echo $?)" "$(( $(requests) - r0 )) requests, $(state attempt.result)"
settings '[Weather]' 'Look=RealWeather'
due_now; flare_due; fetch > /dev/null
check C25-metered-both-held "$([ "$(requests)" = "$r0" ]; echo $?)" "$(( $(requests) - r0 )) requests"
echo unmetered > $C/nm; sleep 0.5
settings '[Weather]' 'Look=RealWeather' '[SpaceWeather]' 'Enabled=false'
fetch > /dev/null
check C25-resumed "$([ "$(asked "$r0" flare)" = 1 ] && [ "$(state attempt.result)" = resumed ]; echo $?)" "X-ray $(asked "$r0" flare), attempt '$(state attempt.result)'"
settings '[Weather]' 'Look=RealWeather'

begin "C26 the X-ray class every ten minutes over two hours, apart from the grid's hourly schedule"
if [ ! -e "$FT" ]; then
	check C26-timeline-ran 1 "not run: libfaketime missing ($FT)"
else
	timeline c26 90 runs 300 25
	xb=$(summary c26 's/^minutes between X-ray requests: //p')
	check C26-every-ten-minutes "$(python3 -I -c 'import sys; g=[int(x) for x in sys.argv[1].split()]; sys.exit(0 if len(g) >= 11 and set(g) == {10} else 1)' "$xb"; echo $?)" "minutes between X-ray requests: $xb"
	check C26-grid-own-schedule "$(python3 -I -c 'import sys; g=[int(x) for x in sys.argv[1].split()]; sys.exit(0 if g and min(g) >= 55 else 1)' "$(summary c26 's/^minutes between requests: //p')"; echo $?)" "grid requests at minutes $(summary c26 's/^requests at minutes: //p')"
	measured C26-requests "$(summary c26 6p); X-ray at minutes $(summary c26 's/^X-ray requests at minutes: //p'); $(summary c26 's/^X-ray bytes.*/&/p')"
fi
echo fresh > $C/mode; settings '[Weather]' 'Look=RealWeather'

begin "C13 every request: the two addresses, no query, the program's own name, no cookie, nothing of the place or machine"
cp $C/requests.jsonl "$OUT/requests.jsonl"; cp $C/person/notifications.jsonl "$OUT/notifications.jsonl" 2>/dev/null || true
python3 -I - "$OUT/requests.jsonl" "$(hostname)" "$(as_person "$FETCHER" --version | awk '{print $2}')" > "$OUT/requests-summary.txt" <<'PY'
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
	if h.get('user-agent') != 'sparky-stereo-spaceweather/' + sys.argv[3]: bad.append(('agent', h.get('user-agent')))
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
# the client name's version is the package's own: the program against its source's changelog (0.1.2 first shipped naming
# itself 0.1.1, which the line above cannot see, since it compares the program with itself)
want=$(sed -n '1s/^[^(]*(\([^)+~]*\).*/\1/p' "$(dirname "$0")/../../debian/changelog")
have=$(as_person "$FETCHER" --version | awk '{print $2}')
check C13-version-is-the-source "$([ -n "$want" ] && [ "$have" = "$want" ]; echo $?)" "the program says $have, the source's changelog $want"

echo "failed=$failed" >> "$OUT/checks.txt"
chown -R 1000:1000 "$OUT"
finished=1
echo "$passes passed, $fails failed: $OUT/checks.txt" >&3
exit $failed
