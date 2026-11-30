#!/bin/bash
# peer-join.sh --iface IF [--joins N] [--timeout S] [--deadline S] [--client nmcli|wpa_supplicant]
# Runs on the second machine (the one that joins the card's access point). Reads three lines on standard input:
# the test network's name, its passphrase, the access point's BSSID. They are kept in this run's memory and in one
# private file on a memory file system while the run lasts (NetworkManager and wpa_supplicant read secrets from a
# file); nothing is printed or logged with them. Joins N times, reports each join, then goes back to the machine's
# own network by itself: at the end, on any signal, and at the --deadline (seconds, default 600) at the latest.
#   --client nmcli           (default) a volatile NetworkManager profile (never saved), deleted at the end
#   --client wpa_supplicant  a private wpa_supplicant per join (for a machine or namespace without NetworkManager)
# Prints no address.
set -euo pipefail
umask 077
say() { printf '%s %s\n' "$(date +%H:%M:%S)" "$*"; }
if [ "${MAIN_SESSION_RUNS_THIS:-}" != 1 ]; then
	echo "peer-join.sh: refusing to start: set MAIN_SESSION_RUNS_THIS=1 (run by the main session on Daniel's word)" >&2
	exit 64
fi
[ "$(id -u)" = 0 ] || { echo "peer-join.sh: needs root" >&2; exit 65; }

iface="" joins=5 timeout=40 deadline=600 client=nmcli
while [ $# -gt 0 ]; do
	case $1 in
	--iface) iface=$2; shift 2 ;;
	--joins) joins=$2; shift 2 ;;
	--timeout) timeout=$2; shift 2 ;;
	--deadline) deadline=$2; shift 2 ;;
	--client) client=$2; shift 2 ;;
	*) echo "peer-join.sh: unknown argument $1" >&2; exit 2 ;;
	esac
done
[ -n "$iface" ] && [ -e "/sys/class/net/$iface" ] || { echo "peer-join.sh: no interface '$iface'" >&2; exit 2; }
IFS= read -r ssid
IFS= read -r pass
IFS= read -r bssid || true
[ -n "$ssid" ] && [ -n "$pass" ] || { echo "peer-join.sh: name and passphrase expected on standard input" >&2; exit 2; }

runtime=/run
[ -d "$runtime" ] && [ -w "$runtime" ] || runtime=${XDG_RUNTIME_DIR:-/tmp}
priv=$(mktemp -d -p "$runtime" mt1019-peer.XXXXXX)
before=""
con=mt1019-peer
mono_ms() { awk '{printf "%d\n", $1 * 1000}' /proc/uptime; }

stop_watchdog() {
	[ -n "${watchdog:-}" ] || return 0
	kill $(ps -o pid= --ppid "$watchdog" 2>/dev/null) "$watchdog" 2>/dev/null || true
	watchdog=""
}
cleanup() {
	trap - EXIT HUP INT TERM
	stop_watchdog
	if [ "${refused:-0}" = 1 ]; then
		:
	elif [ "$client" = nmcli ]; then
		nmcli connection down "$con" >/dev/null 2>&1 || true
		nmcli connection delete "$con" >/dev/null 2>&1 || true
		nmcli device set "$iface" autoconnect yes >/dev/null 2>&1 || true
		if [ -n "$before" ]; then
			# three tries of its own connection, then NetworkManager's own choice, each checked by the device's state
			# (one try left the A10's interface disconnected after airwatch's anchor, 2026-11-30)
			back=no
			for _ in 1 2 3; do
				if nmcli --wait 45 connection up uuid "$before" ifname "$iface" >/dev/null 2>&1 &&
					nmcli -g GENERAL.STATE device show "$iface" 2>/dev/null | grep -q '^100'; then
					back=yes; break
				fi
				sleep 3
			done
			if [ "$back" = no ] && nmcli --wait 45 device connect "$iface" >/dev/null 2>&1 &&
				nmcli -g GENERAL.STATE device show "$iface" 2>/dev/null | grep -q '^100'; then
				back="yes, by NetworkManager's own choice"
			fi
			if [ "$back" = no ]; then
				say "NOT RESTORED: the peer is not back on its own network; run: nmcli connection up uuid $before"
				restore_failed=1
			else
				say "peer back on its own network: $back"
			fi
		else
			nmcli device set "$iface" autoconnect yes >/dev/null 2>&1 || true
			say "peer had no active connection on $iface before the run; autoconnect left on"
		fi
	else
		[ -f "$priv/pid" ] && kill "$(cat "$priv/pid")" 2>/dev/null || true
	fi
	rm -rf -- "$priv"
	[ "${restore_failed:-0}" = 0 ] || exit 5
}
trap cleanup EXIT HUP INT TERM
( sleep "$deadline"; kill -TERM $$ 2>/dev/null ) &
watchdog=$!
# this machine's own kernel lines say whether the card acknowledged each try: mac80211 picks the next try's time from
# the transmit status (see count_joins.py); read from here on, at the end
kcursor=$(journalctl -k -n0 --show-cursor --no-pager 2>/dev/null | sed -n 's/^-- cursor: //p' || true)

ok=0
if [ "$client" = nmcli ]; then
	# the connection IF has now, read two ways: on the A10 (NetworkManager 1.58, ath10k) the first came back empty
	# while it was connected; a connected device whose connection cannot be named stops the run instead of losing it
	before=""
	[ "${MT1019_TEST_SKIP_CONUUID:-}" = 1 ] || before=$(nmcli -g GENERAL.CON-UUID device show "$iface" 2>/dev/null | head -n1 || true)
	[ -n "$before" ] || before=$(nmcli -t -f UUID,DEVICE connection show --active 2>/dev/null |
		awk -F: -v d="$iface" '$2 == d {print $1; exit}' || true)
	if [ -z "$before" ] && nmcli -g GENERAL.STATE device show "$iface" 2>/dev/null | grep -q '^100'; then
		refused=1
		echo "peer-join.sh: $iface is connected but its connection could not be named; nothing was changed" >&2
		exit 3
	fi
	say "the peer's own connection on $iface: ${before:+recorded}${before:-none (not connected before the run)}"
	nmcli connection delete "$con" >/dev/null 2>&1 || true
	args=(connection add save no type wifi con-name "$con" ifname "$iface" autoconnect no ssid "$ssid"
		wifi-sec.key-mgmt wpa-psk wifi-sec.psk-flags 2 ipv4.method auto ipv6.method disabled)
	[ -n "$bssid" ] && args+=(802-11-wireless.bssid "$bssid")
	nmcli "${args[@]}" >/dev/null
	printf '802-11-wireless-security.psk:%s\n' "$pass" >"$priv/secrets"
	for i in $(seq 1 "$joins"); do
		t0=$(mono_ms)
		if timeout "$((timeout + 5))" nmcli --wait "$timeout" connection up "$con" passwd-file "$priv/secrets" >/dev/null 2>&1; then
			say "join $i: connected in $(($(mono_ms) - t0)) ms"
			ok=$((ok + 1))
		else
			say "join $i: failed after $(($(mono_ms) - t0)) ms"
		fi
		nmcli connection down "$con" >/dev/null 2>&1 || true
		sleep 2
	done
else
	{
		printf 'ctrl_interface=%s\nnetwork={\n\tssid="%s"\n\tpsk="%s"\n\tkey_mgmt=WPA-PSK\n\tproto=RSN\n\tpairwise=CCMP\n' \
			"$priv/ctrl" "$ssid" "$pass"
		[ -n "$bssid" ] && printf '\tbssid=%s\n' "$bssid"
		printf '}\n'
	} >"$priv/wpa.conf"
	for i in $(seq 1 "$joins"); do
		t0=$(mono_ms)
		wpa_supplicant -B -i "$iface" -c "$priv/wpa.conf" -P "$priv/pid" >/dev/null 2>&1
		state=""
		for _ in $(seq 1 $((timeout * 5))); do
			state=$(wpa_cli -p "$priv/ctrl" -i "$iface" status 2>/dev/null | sed -n 's/^wpa_state=//p' || true)
			[ "$state" = COMPLETED ] && break
			sleep 0.2
		done
		if [ "$state" = COMPLETED ]; then
			say "join $i: connected in $(($(mono_ms) - t0)) ms"
			ok=$((ok + 1))
		else
			say "join $i: failed after $(($(mono_ms) - t0)) ms (last state ${state:-none})"
		fi
		kill "$(cat "$priv/pid")" 2>/dev/null || true
		for _ in $(seq 1 25); do [ -e "/proc/$(cat "$priv/pid" 2>/dev/null || echo 0)" ] || break; sleep 0.2; done
		rm -f -- "$priv/pid"
		sleep 2
	done
fi
stop_watchdog
say "peer joins: $ok of $joins connected"
here=$(dirname -- "$(readlink -f -- "$0")")
if [ -n "$kcursor" ] && [ -n "$bssid" ] && [ -f "$here/count_joins.py" ]; then
	say "the peer's own tries, from its kernel lines (retry gaps no-ack: the card did not acknowledge the try;" \
		"acked-no-answer: acknowledged, no reply heard):"
	journalctl -k -o json --no-pager --after-cursor="$kcursor" 2>/dev/null |
		python3 -I "$here/count_joins.py" --iface "$iface" --band "$bssid=card-ap" || say "the kernel-line count failed"
else
	say "the peer's own kernel lines not counted (no journal cursor, no BSSID or no count_joins.py beside this script)"
fi
