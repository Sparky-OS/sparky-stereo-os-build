# shellcheck shell=bash
# Shared helpers of the row 1019 kit (MT7922 frames before a connection). Sourced, never run.
# Every script of the kit refuses to start unless MAIN_SESSION_RUNS_THIS=1: the kit changes the radio's driver,
# firmware or mode and is run by the main session on Daniel's word only.

set -euo pipefail
umask 077

KIT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# State lives in /run (memory): a restart puts the shipped modules and firmware back by itself, so a state file
# that a restart removes never describes a change that is still in force.
KIT_STATE_DIR=${KIT_STATE_DIR:-/run/mt1019-kit}
KIT_JOURNAL=${KIT_JOURNAL:-$KIT_STATE_DIR/journal}

kit_gate() {
	if [ "${MAIN_SESSION_RUNS_THIS:-}" != 1 ]; then
		echo "$(basename -- "$0"): refusing to start: this kit changes the Wi-Fi card's driver, firmware or mode." >&2
		echo "It is run by the main session on Daniel's word only: set MAIN_SESSION_RUNS_THIS=1 to say that is the case." >&2
		exit 64
	fi
}

kit_need_root() {
	[ "$(id -u)" = 0 ] || { echo "$(basename -- "$0"): needs root (module, firmware and NetworkManager changes)" >&2; exit 65; }
}

say() { printf '%s %s\n' "$(date +%H:%M:%S)" "$*"; }
die() { printf '%s FAILED: %s\n' "$(date +%H:%M:%S)" "$*" >&2; exit 1; }

# Addresses never reach a terminal, a log or a result file: every printed line goes through this.
mask() { sed -E 's/([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}/<mac>/g'; }

kit_state_init() {
	mkdir -p -- "$KIT_STATE_DIR"
	chmod 700 -- "$KIT_STATE_DIR"
	touch -- "$KIT_JOURNAL"
}

# One line per change the kit made, in order: restore-all.sh reads it backwards.
kit_journal() { kit_state_init; printf '%s\t%s\n' "$(date -u +%FT%TZ)" "$*" >>"$KIT_JOURNAL"; }

# The kernel's monotonic clock in microseconds, the clock journald stamps kernel messages with.
mono_us() { awk '{printf "%d\n", $1 * 1000000}' /proc/uptime; }

# The Wi-Fi interface's driver, read from sysfs.
iface_driver() { basename -- "$(readlink -f "/sys/class/net/$1/device/driver" 2>/dev/null)" 2>/dev/null || true; }

# A module's taint letters: empty for a signed in-tree module, "OE" for one of ours built out of tree and unsigned.
mod_taint() { cat "/sys/module/$1/taint" 2>/dev/null || echo "(not loaded)"; }

# The NetworkManager connection active on an interface (UUID), empty when none.
nm_active_uuid() { # read two ways: on NetworkManager 1.58 (the A10) the device field came back empty while connected
	local u=""
	[ "${MT1019_TEST_SKIP_CONUUID:-}" = 1 ] || u=$(nmcli -g GENERAL.CON-UUID device show "$1" 2>/dev/null | head -n1 || true)
	[ -n "$u" ] || u=$(nmcli -t -f UUID,DEVICE connection show --active 2>/dev/null | awk -F: -v d="$1" '$2 == d {print $1; exit}' || true)
	printf '%s\n' "$u"
}
nm_connected() { nmcli -g GENERAL.STATE device show "$1" 2>/dev/null | grep -q '^100'; }
nm_reconnect() { # IF UUID: three tries of that connection, then NetworkManager's own choice; prints the outcome, 0 if back
	local ifc=$1 u=$2 i
	nmcli device set "$ifc" autoconnect yes >/dev/null 2>&1 || true
	[ -n "$u" ] || { say "$ifc had no connection before; autoconnect left on"; return 0; }
	for i in 1 2 3; do
		nmcli --wait 45 connection up uuid "$u" ifname "$ifc" >/dev/null 2>&1 && nm_connected "$ifc" && { say "the connection on $ifc before is up again"; return 0; }
		sleep 3
	done
	if nmcli --wait 45 device connect "$ifc" >/dev/null 2>&1 && nm_connected "$ifc"; then
		say "$ifc connected again by NetworkManager's own choice (the connection before did not come up)"; return 0
	fi
	say "NOT RESTORED: $ifc is not connected; run: nmcli connection up uuid $u"
	return 1
}

# A machine's Wi-Fi as found (row 1019, continuation 4: the A10's baseline is "disconnected" and stays so): the
# radio switch, the device's state, its autoconnect flag and its connection. nm_baseline_read IF fills BL_*;
# nm_baseline_restore IF puts the autoconnect flag and the radio switch back; nm_baseline_report IF prints
# "baseline: as found (...)" or "baseline: NOT as found: ..." and returns 1 in the second case.
# the fourth argument is the connection's UUID (never printed: only whether that connection, another or none is up)
# or, from nm_baseline_report, the words to print
nm_baseline_text() {
	local con
	case ${4:-} in
	'') con="no connection" ;;
	"another connection up") con=$4 ;;
	*) con="its connection up" ;;
	esac
	printf 'Wi-Fi %s, state %s, autoconnect %s, %s' "$1" "$2" "${3:-unknown}" "$con"
}
nm_state() { nmcli -g GENERAL.STATE device show "$1" 2>/dev/null | head -n1 | sed 's/ .*//' || true; }
# IF [SECONDS]: wait while NetworkManager is between states (40 preparing to 90 secondaries) and print the state it
# settled on; return 1, printing the last state, when it is still between after SECONDS (default 60). Row 1019,
# continuation 6: a baseline read mid-reconnect ("state 50") made the next channel's report say "NOT as found".
nm_settle() {
	local i s=""
	for ((i = 0; i < ${2:-60}; i++)); do
		s=$(nm_state "$1")
		case $s in [4-9]0) sleep 1 ;; *) echo "$s"; return 0 ;; esac
	done
	echo "$s"
	return 1
}
# IF UUID [SECONDS]: bring back the connection that was active before and wait for it (state 100 with that
# connection), up to SECONDS (default 60); one line, return 0 when it is back. Row 1019, continuation 6: after channel
# 44's block the connection was not back and nothing said so before the next block started.
nm_wait_back() {
	local ifc=$1 u=$2 secs=${3:-60} t0 s=""
	t0=$(date +%s)
	nmcli --wait "$secs" connection up uuid "$u" ifname "$ifc" >/dev/null 2>&1 || true
	while :; do
		s=$(nm_state "$ifc")
		if [ "$s" = 100 ] && [ "$(nm_active_uuid "$ifc")" = "$u" ]; then
			echo "the connection active before the run is up again ($(($(date +%s) - t0)) s)"
			return 0
		fi
		[ "$(($(date +%s) - t0))" -lt "$secs" ] || break
		sleep 1
	done
	echo "connection not back (state ${s:-unknown}) after $secs s: NetworkManager keeps trying"
	return 1
}
# FILE: who holds a flock on FILE and for how long, from /proc/locks (the holder's PID) and ps (its running time and
# name); one phrase. Row 1019, continuation 6: a 900 s wait ran out against a series that held the lock longer.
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
nm_baseline_read() {
	BL_SETTLE=""
	if ! BL_SETTLED=$(nm_settle "$1" 60); then
		BL_SETTLE="read while NetworkManager was still between states (state $BL_SETTLED after 60 s)"
	fi
	BL_RADIO=$(nmcli radio wifi 2>/dev/null || true)
	BL_STATE=$(nmcli -g GENERAL.STATE device show "$1" 2>/dev/null | head -n1 | sed 's/ .*//' || true)
	BL_AUTO=$(nmcli -g GENERAL.AUTOCONNECT device show "$1" 2>/dev/null | head -n1 || true)
	BL_CON=$(nm_active_uuid "$1")
}
nm_baseline_restore() {
	[ -z "${BL_AUTO:-}" ] || nmcli device set "$1" autoconnect "$BL_AUTO" >/dev/null 2>&1 || true
	[ "${BL_RADIO:-}" != disabled ] || nmcli radio wifi off >/dev/null 2>&1 || true
}
nm_baseline_report() {
	local was is r s a c
	was=$(nm_baseline_text "$BL_RADIO" "$BL_STATE" "$BL_AUTO" "$BL_CON")
	r=$(nmcli radio wifi 2>/dev/null || true)
	s=$(nmcli -g GENERAL.STATE device show "$1" 2>/dev/null | head -n1 | sed 's/ .*//' || true)
	a=$(nmcli -g GENERAL.AUTOCONNECT device show "$1" 2>/dev/null | head -n1 || true)
	c=$(nm_active_uuid "$1")
	if [ -n "$c" ] && [ -n "${BL_CON:-}" ] && [ "$c" != "$BL_CON" ]; then
		is=$(nm_baseline_text "$r" "$s" "$a" "another connection up")
	else
		is=$(nm_baseline_text "$r" "$s" "$a" "$c")
	fi
	if [ "$was" = "$is" ] && [ "$c" = "$BL_CON" ]; then say "baseline: as found ($is)"; return 0; fi
	say "baseline: NOT as found: before the run $was; now $is"
	return 1
}

# The options modprobe would give a module (from /etc/modprobe.d and the kernel command line), for insmod, which
# reads none of them.
mod_options() { modprobe -c 2>/dev/null | awk -v m="$1" '$1 == "options" && $2 == m {for (i = 3; i <= NF; i++) printf "%s ", $i}'; }
