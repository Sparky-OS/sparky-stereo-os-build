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
nm_baseline_text() { printf 'Wi-Fi %s, state %s, autoconnect %s, %s' "$1" "$2" "${3:-unknown}" "${4:+its connection up}${4:-no connection}"; }
nm_baseline_read() {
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
	is=$(nm_baseline_text "$r" "$s" "$a" "$c")
	if [ "$was" = "$is" ] && [ "$c" = "$BL_CON" ]; then say "baseline: as found ($is)"; return 0; fi
	say "baseline: NOT as found: before the run $was; now $is"
	return 1
}

# The options modprobe would give a module (from /etc/modprobe.d and the kernel command line), for insmod, which
# reads none of them.
mod_options() { modprobe -c 2>/dev/null | awk -v m="$1" '$1 == "options" && $2 == m {for (i = 3; i <= NF; i++) printf "%s ", $i}'; }
