#!/bin/bash
# peer-join.sh --iface IF [--joins N] [--timeout S] [--deadline S] [--client nmcli|wpa_supplicant]
#              [--lock FILE] [--lock-wait S] [--scans N] [--ip none|dhcp] [--hold S [--calm-pause S]]
# Runs on the second machine (the one that joins the card's access point). Reads up to four lines on standard input:
# the test network's name, its passphrase, the access point's BSSID, its frequency in MHz. They are kept in this
# run's memory and in one private file on a memory file system while the run lasts (NetworkManager and wpa_supplicant
# read secrets from a file); nothing is printed or logged with them. Prints no address.
#   --client nmcli           (default) a volatile NetworkManager profile (never saved), deleted at the end
#   --client wpa_supplicant  a private wpa_supplicant per join (for a machine or namespace without NetworkManager)
# The test profile joins with the radio's permanent address (cloned-mac-address permanent): NetworkManager scans
# with a random one, and the mirror test names the card's frames by its address.
#   --ip none   (default) a join is connected once the key exchange is done: the radio's steps only (the profile has
#               IPv4 and IPv6 off)
#   --ip dhcp   connected only once an address came by DHCP from the access point (NetworkManager's shared mode on
#               the card's side): adds step 5, which is not about the radio (in the guest, a second join a few
#               seconds after the first sometimes waited past 30 s for its address)
#   --hold S    (row 1019, continuation 22: a join as a person makes it) --joins N becomes up to N calm tries, --calm-pause
#               seconds apart (default 30) after a failed one; the first that connects is held S seconds: a ping to the
#               access point every second the whole time, and with iperf3 on both ends TCP to and from it for 20 s each and
#               a steady UDP stream of 20 Mbit/s for 60 s (the access point's address is never printed); then it leaves.
#               Needs --ip dhcp. Without iperf3 here, or no server there, that part says so.
# In this order:
#   1. the bench lock: the whole run holds FILE (default /var/tmp/a10-bench.lock, the A10's shared lock, taken as
#      `flock FILE` takes it); it waits up to --lock-wait seconds (default 300) and, if the lock stays taken, says so
#      and stops before changing anything (exit 75);
#   2. the baseline: this machine's Wi-Fi radio switch, the interface's state, its connection and its autoconnect
#      flag are read, and every one of them is put back at the end, on any signal, and at the --deadline (seconds,
#      default 600) at the latest; the last line says whether the machine is as it was found;
#   3. the card's beacons as heard here, before any join: --scans readings (default 3) of the BSSID at the given
#      frequency (nl80211probe.py scan);
#   4. N joins, each with its time window ("window START END", realtime microseconds, for the station's reader);
#   5. what this machine's own lines say of each join (peer_steps.py): connected, or the step it stopped at
#      (1 did not see the network, 2 saw it and got no answer to authentication, 3 authenticated and not associated,
#      4 associated and no key exchange, 5 key exchange done and no address), and the tries counted from the kernel's
#      lines (count_joins.py).
set -euo pipefail
umask 077
say() { printf '%s %s\n' "$(date +%H:%M:%S)" "$*"; }
if [ "${MAIN_SESSION_RUNS_THIS:-}" != 1 ]; then
	echo "peer-join.sh: refusing to start: set MAIN_SESSION_RUNS_THIS=1 (run by the main session on Daniel's word)" >&2
	exit 64
fi
[ "$(id -u)" = 0 ] || { echo "peer-join.sh: needs root" >&2; exit 65; }

iface="" joins=5 timeout=40 deadline=600 client=nmcli lock=/var/tmp/a10-bench.lock lock_wait=300 scans=3 ip=none
hold=0 calm_pause=30
while [ $# -gt 0 ]; do
	case $1 in
	--iface) iface=$2; shift 2 ;;
	--joins) joins=$2; shift 2 ;;
	--timeout) timeout=$2; shift 2 ;;
	--deadline) deadline=$2; shift 2 ;;
	--client) client=$2; shift 2 ;;
	--lock) lock=$2; shift 2 ;;
	--lock-wait) lock_wait=$2; shift 2 ;;
	--scans) scans=$2; shift 2 ;;
	--ip) ip=$2; shift 2 ;;
	--hold) hold=$2; shift 2 ;;
	--calm-pause) calm_pause=$2; shift 2 ;;
	*) echo "peer-join.sh: unknown argument $1" >&2; exit 2 ;;
	esac
done
[ -n "$iface" ] && [ -e "/sys/class/net/$iface" ] || { echo "peer-join.sh: no interface '$iface'" >&2; exit 2; }
case $joins$timeout$deadline$lock_wait$scans$hold$calm_pause in *[!0-9]*) echo "peer-join.sh: numbers expected" >&2; exit 2 ;; esac
if [ "$hold" -gt 0 ] && { [ "$ip" != dhcp ] || [ "$client" != nmcli ]; }; then
	echo "peer-join.sh: --hold needs --ip dhcp and --client nmcli (an address to measure with)" >&2; exit 2
fi
case $client in nmcli | wpa_supplicant) ;; *) echo "peer-join.sh: --client is nmcli or wpa_supplicant" >&2; exit 2 ;; esac
case $ip in none) ipargs=(ipv4.method disabled ipv6.method disabled) ;; dhcp) ipargs=(ipv4.method auto ipv6.method disabled) ;;
*) echo "peer-join.sh: --ip is none or dhcp" >&2; exit 2 ;; esac
IFS= read -r ssid
IFS= read -r pass
IFS= read -r bssid || true
IFS= read -r freq || true
case $freq in *[!0-9]*) freq="" ;; esac
[ -n "$ssid" ] && [ -n "$pass" ] || { echo "peer-join.sh: name and passphrase expected on standard input" >&2; exit 2; }
here=$(dirname -- "$(readlink -f -- "$0")")

# 1. the bench lock, before anything changes. An existing lock file is opened without O_CREAT: in a sticky
# world-writable folder (/var/tmp) the kernel refuses root an O_CREAT open of another user's file
# (fs.protected_regular), which `flock FILE` run by that user's jobs may have made.
if [ -e "$lock" ]; then exec 9<"$lock"; else exec 9>>"$lock"; fi || {
	say "could not open the bench lock $lock: nothing was changed"
	exit 75
}
# who holds the lock and for how long (as lib.sh's lock_holder: this script runs on the second machine on its own)
lock_holder() {
	local f ino pid et comm p best="" best_et=-1
	f=$(readlink -f -- "$1" 2>/dev/null) && ino=$(stat -L -c %i -- "$1" 2>/dev/null) ||
		{ echo "holder unknown (no lock file)"; return 0; }
	# the process that took the lock, when it still runs (with flock(1) it is the flock command, gone at once)
	pid=$(awk -v i=":$ino" '$2 == "FLOCK" && substr($6, length($6) - length(i) + 1) == i { print $5; exit }' \
		/proc/locks 2>/dev/null || true)
	if [ -n "$pid" ] && et=$(ps -o etimes= -p "$pid" 2>/dev/null); then
		comm=$(ps -o comm= -p "$pid" 2>/dev/null || true)
		echo "held by process $pid (${comm:-?}), running for $((et + 0)) s"
		return 0
	fi
	# otherwise the oldest other process that has the lock file open (the job that inherited the lock's file
	# descriptor; this script and its own children are left out)
	for p in $(find /proc/[0-9]*/fd -maxdepth 1 -lname "$f" 2>/dev/null | cut -d/ -f3 | sort -u); do
		case $p in "$$" | "${BASHPID:-$$}") continue ;; esac
		case "$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ')" in "$$" | "${BASHPID:-$$}") continue ;; esac
		et=$(ps -o etimes= -p "$p" 2>/dev/null | tr -d ' ') || continue
		[ -n "$et" ] && [ "$et" -gt "$best_et" ] || continue
		best=$p best_et=$et
	done
	if [ -z "$best" ]; then
		echo "holder unknown (no other process has the lock file open)"
		return 0
	fi
	echo "held by a job of process $best ($(ps -o comm= -p "$best" 2>/dev/null || echo ?)), running for $best_et s"
}
if ! flock -n 9; then
	say "the bench lock $lock is held by another job ($(lock_holder "$lock")): waiting for it, $lock_wait s at most"
	if ! flock -w "$lock_wait" 9; then
		say "could not get the bench lock $lock within $lock_wait s: another bench job holds it ($(lock_holder "$lock")); nothing was changed"
		exit 75
	fi
fi
say "bench lock $lock held for this run"
say "peer clock: $(date +%s%6N)"

runtime=/run
[ -d "$runtime" ] && [ -w "$runtime" ] || runtime=${XDG_RUNTIME_DIR:-/tmp}
priv=$(mktemp -d -p "$runtime" mt1019-peer.XXXXXX)
before="" con=mt1019-peer radio_before="" auto_before="" state_before=""
mono_ms() { awk '{printf "%d\n", $1 * 1000}' /proc/uptime; }
dev_state() { nmcli -g GENERAL.STATE device show "$iface" 2>/dev/null | head -n1 | sed 's/ .*//' || true; }
dev_auto() { nmcli -g GENERAL.AUTOCONNECT device show "$iface" 2>/dev/null | head -n1 || true; }

stop_watchdog() {
	[ -n "${watchdog:-}" ] || return 0
	kill $(ps -o pid= --ppid "$watchdog" 2>/dev/null) "$watchdog" 2>/dev/null || true
	watchdog=""
}
baseline_text() { # radio state autoconnect connection
	printf 'Wi-Fi %s, %s, autoconnect %s, %s' "$1" "$2" "${3:-unknown}" "${4:+its own connection up}${4:-no connection}"
}
cleanup() {
	trap - EXIT HUP INT TERM
	stop_watchdog
	if [ "${refused:-0}" = 1 ]; then
		:
	elif [ "$client" = nmcli ]; then
		nmcli connection down "$con" >/dev/null 2>&1 || true
		nmcli connection delete "$con" >/dev/null 2>&1 || true
		[ -z "$auto_before" ] || nmcli device set "$iface" autoconnect "$auto_before" >/dev/null 2>&1 || true
		# the Wi-Fi baseline is disconnected (2026-11-30): no connection is brought back
		if [ -n "$before" ]; then
			say "peer left disconnected: it had a connection when the run started, and the kit brings none back"
		fi
		if [ "$radio_before" = disabled ]; then
			nmcli radio wifi off >/dev/null 2>&1 || { say "NOT RESTORED: run: nmcli radio wifi off"; restore_failed=1; }
		fi
		sleep 2
		radio_now=$(nmcli radio wifi 2>/dev/null || true)
		state_now=$(dev_state) auto_now=$(dev_auto)
		now_con=""
		[ "$state_now" != 100 ] || now_con=$(nmcli -g GENERAL.CON-UUID device show "$iface" 2>/dev/null | head -n1 || true)
		was="$(baseline_text "$radio_before" "state $state_before" "$auto_before" "$before")"
		is="$(baseline_text "$radio_now" "state $state_now" "$auto_now" "$now_con")"
		if [ -n "$now_con" ] || [ "$state_now" = 100 ]; then
			say "peer baseline: NOT as found: a Wi-Fi connection is up after the run ($is); the baseline is disconnected"
			restore_failed=1
		elif [ "$radio_now" != "$radio_before" ] || [ "$auto_now" != "$auto_before" ]; then
			say "peer baseline: NOT as found: before the run $was; now $is"
			restore_failed=1
		elif [ -n "$before" ]; then
			say "peer baseline: disconnected ($is); a connection was up when the run started and is not brought back"
		else
			say "peer baseline: as found ($is)"
		fi
	else
		[ -f "$priv/pid" ] && kill "$(cat "$priv/pid")" 2>/dev/null || true
		if pgrep -f -- "-c $priv/wpa.conf" >/dev/null 2>&1; then
			say "peer baseline: NOT as found: a private wpa_supplicant still runs"; restore_failed=1
		else
			say "peer baseline: as found (no private wpa_supplicant left; $iface is not managed by NetworkManager)"
		fi
	fi
	rm -rf -- "$priv"
	[ "${restore_failed:-0}" = 0 ] || exit 5
}
trap cleanup EXIT HUP INT TERM

# 2. the baseline (NetworkManager): the connection IF has now, read two ways: on the A10 (NetworkManager 1.58,
# ath10k) the first came back empty while it was connected; a connected device whose connection cannot be named
# stops the run instead of losing it
if [ "$client" = nmcli ]; then
	radio_before=$(nmcli radio wifi 2>/dev/null || true)
	state_before=$(dev_state) auto_before=$(dev_auto)
	[ "${MT1019_TEST_SKIP_CONUUID:-}" = 1 ] || before=$(nmcli -g GENERAL.CON-UUID device show "$iface" 2>/dev/null | head -n1 || true)
	[ -n "$before" ] || before=$(nmcli -t -f UUID,DEVICE connection show --active 2>/dev/null |
		awk -F: -v d="$iface" '$2 == d {print $1; exit}' || true)
	if [ -z "$before" ] && [ "$state_before" = 100 ]; then
		refused=1
		echo "peer-join.sh: $iface is connected but its connection could not be named; nothing was changed" >&2
		exit 3
	fi
	say "the peer's own connection on $iface: ${before:+recorded}${before:-none (not connected before the run)}"
	say "peer baseline before the run: $(baseline_text "$radio_before" "state $state_before" "$auto_before" "$before")"
	if [ "$radio_before" = disabled ]; then
		nmcli radio wifi on && say "Wi-Fi radio switched on for the run (it is switched off again at the end)"
		sleep 3
	fi
fi
( exec 9<&-; sleep "$deadline"; kill -TERM $$ 2>/dev/null ) &
watchdog=$!
# this machine's own lines say how each join went: read from here on, at the end
kcursor=$(journalctl -n0 --show-cursor --no-pager 2>/dev/null | sed -n 's/^-- cursor: //p' || true)

# 3. the card's beacons as heard here
if [ -n "$bssid" ] && [ -f "$here/nl80211probe.py" ] && [ "$scans" -gt 0 ]; then
	python3 -I "$here/nl80211probe.py" scan "$iface" "$bssid" "$scans" ${freq:+"$freq"} 2>&1 | sed 's/^/beacons: /' || true
else
	say "beacons: not read (no BSSID given, no nl80211probe.py beside this script, or --scans 0)"
fi

# 4. the joins
# The held link (--hold): ping the whole time, iperf3 TCP both ways and a steady UDP stream when it can; no address
# printed. The access point is the default gateway the DHCP lease gave this interface.
hold_link() {
	local gw t_end pid res
	gw=$(nmcli -g IP4.GATEWAY device show "$iface" 2>/dev/null | head -n1 || true)
	if [ -z "$gw" ]; then
		say "hold: no gateway on $iface after the join: nothing measured"
		sleep "$hold"
		return 0
	fi
	t_end=$(($(mono_ms) + hold * 1000))
	if command -v ping >/dev/null 2>&1; then
		say "hold: $hold s, a ping to the access point every second"
		ping -I "$iface" -i 1 -c "$hold" -q "$gw" >"$priv/ping.txt" 2>&1 &
		pid=$!
	else
		say "hold: $hold s; ping is not installed here: the held link is not pinged"
		sleep "$hold" &
		pid=$!
		: >"$priv/ping.txt"
	fi
	if command -v iperf3 >/dev/null 2>&1; then
		sleep 10
		for spec in "up:-t 20" "down:-R -t 20" "stream:-u -b 20M -t 60"; do
			[ $(($(mono_ms) + 25000)) -lt "$t_end" ] || break
			timeout 90 iperf3 -c "$gw" ${spec#*:} -J >"$priv/iperf-${spec%%:*}.json" 2>/dev/null || true
			res=$(python3 -I - "$priv/iperf-${spec%%:*}.json" "${spec%%:*}" <<'PYEOF'
import json, sys
try:
    d = json.load(open(sys.argv[1]))
except Exception:
    print("not measured (no answer from an iperf3 server at the access point)")
    sys.exit()
if d.get("error"):
    print("not measured (iperf3: %s)" % d["error"].split(":")[0])
    sys.exit()
e = d.get("end", {})
if sys.argv[2] == "stream":
    u = e.get("sum", {})
    print("steady stream of 20 Mbit/s for %.0f s: %.1f Mbit/s arrived, %.2f %% lost, jitter %.2f ms" % (
        u.get("seconds", 0), u.get("bits_per_second", 0) / 1e6, u.get("lost_percent", 0), u.get("jitter_ms", 0)))
else:
    r = e.get("sum_received", {})
    print("TCP %s for %.0f s: %.1f Mbit/s" % ("to the access point" if sys.argv[2] == "up" else "from the access point",
                                             r.get("seconds", 0), r.get("bits_per_second", 0) / 1e6))
PYEOF
)
			say "hold: $res"
			sleep 5
		done
	else
		say "hold: iperf3 is not installed here: throughput and the steady stream not measured"
	fi
	wait "$pid" 2>/dev/null || true
	res=$(sed -n 's/^\([0-9]*\) packets transmitted, \([0-9]*\) received.*, \([0-9.]*\)% packet loss.*/\2 of \1 answered, \3 % lost/p' "$priv/ping.txt")
	if ! command -v ping >/dev/null 2>&1; then
		:
	elif [ -n "$res" ]; then
		say "hold: ping $res$(sed -n 's#^rtt [^=]*= \([0-9.]*\)/\([0-9.]*\)/\([0-9.]*\)/.*#, round trip min \1 ms, average \2 ms, max \3 ms#p' "$priv/ping.txt")"
	else
		say "hold: ping gave no summary: $(head -n 3 "$priv/ping.txt" | tr '\n' ' ' | sed -E 's/[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/<ip>/g; s/([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}/<mac>/g' | cut -c1-200)"
	fi
}

ok=0
: >"$priv/windows"
if [ "$client" = nmcli ]; then
	nmcli connection delete "$con" >/dev/null 2>&1 || true
	args=(connection add save no type wifi con-name "$con" ifname "$iface" autoconnect no ssid "$ssid"
		wifi-sec.key-mgmt wpa-psk wifi-sec.psk-flags 2 802-11-wireless.cloned-mac-address permanent "${ipargs[@]}")
	[ -n "$bssid" ] && args+=(802-11-wireless.bssid "$bssid")
	nmcli "${args[@]}" >/dev/null
	printf '802-11-wireless-security.psk:%s\n' "$pass" >"$priv/secrets"
	for i in $(seq 1 "$joins"); do
		t0=$(mono_ms) w0=$(date +%s%6N)
		if timeout "$((timeout + 5))" nmcli --wait "$timeout" connection up "$con" passwd-file "$priv/secrets" >/dev/null 2>&1; then
			r=connected; ok=$((ok + 1))
		else
			r=failed
		fi
		took=$(($(mono_ms) - t0))
		if [ "$hold" -gt 0 ] && [ "$r" = connected ]; then
			say "join $i: connected after $took ms; held $hold s"
			hold_link
		fi
		nmcli connection down "$con" >/dev/null 2>&1 || true
		w1=$(date +%s%6N)
		echo "$i $w0 $w1 $r" >>"$priv/windows"
		say "join $i: $r after $took ms (window $w0 $w1)"
		if [ "$hold" -gt 0 ]; then
			[ "$r" = connected ] && break
			[ "$i" -lt "$joins" ] && { say "a calm pause of $calm_pause s before the next try"; sleep "$calm_pause"; }
		else
			sleep 2
		fi
	done
else
	{
		printf 'ctrl_interface=%s\nnetwork={\n\tssid="%s"\n\tpsk="%s"\n\tkey_mgmt=WPA-PSK\n\tproto=RSN\n\tpairwise=CCMP\n' \
			"$priv/ctrl" "$ssid" "$pass"
		[ -n "$bssid" ] && printf '\tbssid=%s\n' "$bssid"
		printf '}\n'
	} >"$priv/wpa.conf"
	for i in $(seq 1 "$joins"); do
		t0=$(mono_ms) w0=$(date +%s%6N)
		# -s: its lines go to the system log, where peer_steps.py reads them; fd 9 (the lock) is not handed down
		wpa_supplicant -B -s -i "$iface" -c "$priv/wpa.conf" -P "$priv/pid" >/dev/null 2>&1 9<&-
		state=""
		for _ in $(seq 1 $((timeout * 5))); do
			state=$(wpa_cli -p "$priv/ctrl" -i "$iface" status 2>/dev/null | sed -n 's/^wpa_state=//p' || true)
			[ "$state" = COMPLETED ] && break
			sleep 0.2
		done
		if [ "$state" = COMPLETED ]; then r=connected; ok=$((ok + 1)); else r=failed; fi
		took=$(($(mono_ms) - t0))
		kill "$(cat "$priv/pid")" 2>/dev/null || true
		for _ in $(seq 1 25); do [ -e "/proc/$(cat "$priv/pid" 2>/dev/null || echo 0)" ] || break; sleep 0.2; done
		rm -f -- "$priv/pid"
		w1=$(date +%s%6N)
		echo "$i $w0 $w1 $r ${state:-NONE}" >>"$priv/windows"
		say "join $i: $r after $took ms (last state ${state:-none}) (window $w0 $w1)"
		sleep 2
	done
fi
stop_watchdog
say "peer joins: $ok of $joins connected"

# 5. this machine's own lines, per join and counted
if [ -n "$kcursor" ] && [ -f "$here/peer_steps.py" ]; then
	sleep 1
	journalctl -o json --no-pager --after-cursor="$kcursor" 2>/dev/null |
		python3 -I "$here/peer_steps.py" --iface "$iface" --windows "$priv/windows" ${freq:+--freq "$freq"} ||
			say "the step reading failed"
else
	say "the peer's own steps not read (no journal cursor or no peer_steps.py beside this script)"
fi
if [ -n "$kcursor" ] && [ -n "$bssid" ] && [ -f "$here/count_joins.py" ]; then
	say "the peer's own tries, from its kernel lines (retry gaps no-ack: the card did not acknowledge the try;" \
		"acked-no-answer: acknowledged, no reply heard, read only on 5 GHz; unclear: 90 to 600 ms off 5 GHz, where" \
		"an unacknowledged try at 1 Mb/s can take that long to report):"
	journalctl -k -o json --no-pager --after-cursor="$kcursor" 2>/dev/null |
		python3 -I "$here/count_joins.py" --iface "$iface" --band "$bssid=card-ap" ${freq:+--freq "$freq"} ||
		say "the kernel-line count failed"
else
	say "the peer's own kernel lines not counted (no journal cursor, no BSSID or no count_joins.py beside this script)"
fi
