#!/bin/bash
# Row 1016: the step for the main session on the station, paced as a person uses the hotspot. Installs nothing itself
# and never reads a password of Daniel's (not from NetworkManager, not into a pipe).
#   station-step.sh dry-run IFACE [STAGE]     the staged package unpacked into the lane's scratch (not installed): what a
#                                             start would choose now from the card's own scan, channel by channel; the
#                                             card must not be serving the hotspot (NetworkManager cannot scan then)
#   station-step.sh saved IFACE PROFILE       the saved hotspot brought up by NetworkManager itself, with its own secret
#                                             (nothing read here); the engine's life follows it; then a minute, then look
#   station-step.sh start IFACE [CHANNEL]     only with sparky-stereo-hotspot installed: a TEST network through the engine
#                                             (name "Sparky-hotspot-test", a secret this step makes and keeps in
#                                             /run/sparky-stereo-hotspot-step, root only, gone at stop); CHANNEL 0 or
#                                             absent: the engine measures and chooses
#   station-step.sh peer-lines IFACE          the four lines row 1019's peer-join.sh reads on standard input (the test
#                                             network's name, its secret, the card's address, the frequency), only into a
#                                             pipe (refused on a terminal): station-step.sh peer-lines IF | ssh BENCH ...
#   station-step.sh look IFACE                while it runs: what the engine says of the hotspot (also one another
#                                             program started), the life unit, Docker's rules, the stations and their
#                                             flags, the kept sentences; changes nothing; never stops at a step
#   station-step.sh restart IFACE             (continuation 6) with a hotspot up and a phone joined: NetworkManager
#                                             restarted as its upgrade does; before and after, what the engine says, the
#                                             access point, the life and the kept sentences; waits up to 120 s for it back
#   station-step.sh sleep IFACE [SECONDS]     (continuation 7) the same around a suspend through logind, the computer
#                                             woken by its own clock after SECONDS (default 60)
#   station-step.sh crash IFACE               (continuation 7) the same around NetworkManager killed (systemd restarts
#                                             it, as after a crash)
#   station-step.sh stop IFACE                the test hotspot the engine started stops (its rules go with it) and the
#                                             step's secret is removed; a saved hotspot is stopped with nmcli as usual
# Run as root. Output names no network of Daniel's, no address and no secret.
set -uo pipefail
S=/var/lib/sparky-lanes/hotspot-links-the-phone-1016
STEP=/run/sparky-stereo-hotspot-step
TEST_NAME=Sparky-hotspot-test
cmd=${1:?dry-run, saved, start, peer-lines, look, restart, sleep, crash or stop}
iface=${2:?the Wi-Fi interface}
case $iface in *[!A-Za-z0-9._-]*) echo "not an interface name: $iface" >&2; exit 2 ;; esac
[ "$(id -u)" = 0 ] || { echo "run as root" >&2; exit 2; }
installed() { command -v sparky-stereo-hotspot >/dev/null || { echo "sparky-stereo-hotspot is not installed: dpkg -i the staged package first, on Daniel's word" >&2; exit 1; }; }
case $cmd in
dry-run)
	STAGE=${3:-$S/stage/sparky-stereo-hotspot}
	deb=$(ls "$STAGE"/sparky-stereo-hotspot_*_amd64.deb | sort -V | tail -n1)
	d=$S/station-dry-run
	rm -rf "$d" && mkdir -p "$d" && dpkg-deb -x "$deb" "$d"
	echo "package: $(basename "$deb") (unpacked in $d, not installed)"
	if iw dev "$iface" info 2>/dev/null | grep -q "type AP"; then
		echo "$iface serves an access point now: stop the hotspot first (NetworkManager cannot scan while it serves)"; exit 1
	fi
	SPARKY_STEREO_PROBLEMS_CATALOG=$d/usr/lib/systemd/catalog "$d/usr/bin/sparky-stereo-hotspot" choose --iface "$iface"
	;;
saved)
	profile=${3:?the name of the saved hotspot profile}
	nmcli connection up id "$profile" ifname "$iface" >/dev/null && echo "the saved hotspot is up (NetworkManager's own secret; nothing read here)"
	echo "now: a minute for the card to settle, then the phone joins once; hold it while the screen copy runs; then: $0 look $iface"
	;;
start)
	installed
	channel=${3:-0}
	case $channel in *[!0-9]*) echo "not a channel: $channel" >&2; exit 2 ;; esac
	mkdir -p -m 700 "$STEP"
	# the test network's own secret: 20 letters and digits from the kernel's random source, made here, kept in memory
	# (tmpfs, root only) for peer-lines, removed at stop; never printed
	( umask 077; LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 20 >"$STEP/test.psk" )
	{
		printf 'ssid=%s\n' "$TEST_NAME"
		printf 'psk=%s\n' "$(cat "$STEP/test.psk")"
		printf 'channel=%s\n' "$channel"
	} | sparky-stereo-hotspot start --iface "$iface" | grep -v '^active=\|^uuid='
	echo "now: a minute for the card to settle; then the bench peer joins once: $0 peer-lines $iface | (the peer's peer-join.sh)"
	;;
peer-lines)
	[ ! -t 1 ] || { echo "peer-lines writes the test secret: only into a pipe to the bench peer's peer-join.sh" >&2; exit 2; }
	[ -s "$STEP/test.psk" ] || { echo "no test network of this step is up ($0 start $iface first)" >&2; exit 1; }
	info=$(iw dev "$iface" info)
	printf '%s\n%s\n%s\n%s\n' "$TEST_NAME" "$(cat "$STEP/test.psk")" "$(printf '%s\n' "$info" | awk '$1 == "addr" {print $2}')" \
		"$(printf '%s\n' "$info" | awk '$1 == "channel" {gsub(/[(]/, "", $3); print $3}')"
	;;
look)
	# each part says its own result; a part that cannot is said, and the next part still runs
	echo "== the engine"
	if command -v sparky-stereo-hotspot >/dev/null; then
		sparky-stereo-hotspot status --iface "$iface" | grep -v '^uuid=\|^exclude='
		echo "(status exit ${PIPESTATUS[0]})"
	else
		echo "sparky-stereo-hotspot is not installed"
	fi
	echo "== the life unit: $(systemctl is-active "sparky-stereo-hotspot@$iface.service")"
	echo "== Docker's DOCKER-USER rules of the hotspot: $(iptables -w -S DOCKER-USER 2>/dev/null | grep -c "sparky-stereo-hotspot $iface")"
	echo "== stations"
	iw dev "$iface" station dump 2>/dev/null | grep -E "^Station|authorized|authenticated|associated|connected time|signal:" | sed 's/^Station [0-9a-f:]*/device/'
	echo "== kept sentences"
	sparky-stereo-problems list sparky-stereo-hotspot 2>/dev/null || echo "(none, or the problems engine could not be asked)"
	echo "== the unit's journal"
	journalctl -b --no-pager -u "sparky-stereo-hotspot@$iface.service" | tail -n 20
	;;
restart | sleep | crash)
	installed
	ap() { iw dev "$iface" info 2>/dev/null | sed -n 's/.*channel \([0-9]*\) .*width: \([0-9]*\) MHz.*/channel \1, \2 MHz/p'; }
	echo "== before: NetworkManager $(systemctl show -p MainPID --value NetworkManager.service), access point: $(ap)"
	sparky-stereo-hotspot status --iface "$iface" | grep -E '^(state|channel|width|kind)=|^say='
	t0=$(date +%s)
	case $cmd in
	restart) systemctl restart NetworkManager.service ;;
	sleep)
		# a suspend as a person's (through logind), the computer woken by its clock after ${3:-60} s
		echo 0 >/sys/class/rtc/rtc0/wakealarm; echo "+${3:-60}" >/sys/class/rtc/rtc0/wakealarm
		n0=$(journalctl -k -b --no-pager | grep -c 'PM: suspend exit')
		systemctl suspend
		for _ in $(seq 1 $(( ${3:-60} + 120 ))); do [ "$(journalctl -k -b --no-pager | grep -c 'PM: suspend exit')" -gt "$n0" ] && break; sleep 1; done
		echo "== woke: $(journalctl -k -b --no-pager | grep -c 'PM: suspend exit') suspend exits since boot" ;;
	crash) kill -s KILL "$(systemctl show -p MainPID --value NetworkManager.service)" ;;
	esac
	for _ in $(seq 1 120); do iw dev "$iface" info 2>/dev/null | grep -q "type AP" && nmcli -t -f DEVICE connection show --active 2>/dev/null | grep -qx "$iface" && break; sleep 1; done
	sleep 5
	echo "== after $(( $(date +%s) - t0 )) s: NetworkManager $(systemctl show -p MainPID --value NetworkManager.service), access point: $(ap)"
	echo "the hotspot's life: $(systemctl is-active "sparky-stereo-hotspot@$iface.service")"
	sparky-stereo-hotspot status --iface "$iface" | grep -E '^(state|channel|width|kind)=|^say='
	echo "== the kept sentences"; sparky-stereo-problems list sparky-stereo-hotspot
	echo "== the return's journal"; journalctl -b --no-pager -u "sparky-stereo-hotspot-return@$iface.service" --since "@$t0" | tail -8
	;;
stop)
	installed
	sparky-stereo-hotspot stop --iface "$iface"
	rm -f "$STEP/test.psk"
	;;
*)
	sed -n '2,23p' "$0"; exit 2 ;;
esac
