#!/bin/bash
# measure.sh --iface IF --profile NAME --ap LABEL=BSSID [--ap LABEL=BSSID ...] [--joins N] [--via nmcli|wpa_cli]
#            [--hold S] [--timeout S] [--out DIR]
# N joins per access point (one --ap per band: 2.4GHz=..., 5GHz=...) with an existing NetworkManager profile, each
# activation pinned to one BSSID. The profile is used as it is: never read, never edited, no secret printed.
#   --via nmcli    (default) nmcli connection up id NAME ifname IF ap BSSID: the BSSID binds this activation only
#   --via wpa_cli  the profile stays up; the supplicant is pointed at the BSSID (bssid ID BSSID) and reassociates
# Counted from the kernel's own lines (count_joins.py): attempts, answers at the first frame, timeouts, the gap
# between tries (no acknowledgement against no answer), time to associated, time to connected; after each join the
# link's per-chain signal (nl80211probe.py). Addresses never reach the output: an AP is named by its LABEL.
# Since 2026-11-30 the client role against the home router is retired (Daniel: the home network is not to be, or stay,
# connected on the station or the A10; both use cable): the run refuses unless --test-network says that PROFILE is a
# throwaway or named test network, or the profile is the kit's own (named mt1019-...). At the end the run's activation
# is taken down and the device's autoconnect flag is put back as found; no connection is brought back.
source "$(dirname -- "$0")/lib.sh"
kit_gate
kit_need_root

iface="" profile="" joins=5 via=nmcli hold=5 timeout=40 out="" test_network=no
labels=() bssids=()
while [ $# -gt 0 ]; do
	case $1 in
	--iface) iface=$2; shift 2 ;;
	--profile) profile=$2; shift 2 ;;
	--ap) labels+=("${2%%=*}"); bssids+=("${2#*=}"); shift 2 ;;
	--joins) joins=$2; shift 2 ;;
	--via) via=$2; shift 2 ;;
	--hold) hold=$2; shift 2 ;;
	--timeout) timeout=$2; shift 2 ;;
	--out) out=$2; shift 2 ;;
	--test-network) test_network=yes; shift ;;
	*) die "unknown argument $1" ;;
	esac
done
[ -n "$iface" ] && [ -n "$profile" ] && [ ${#labels[@]} -gt 0 ] || die "--iface, --profile and at least one --ap are needed"
[ -e "/sys/class/net/$iface" ] || die "no interface $iface"
case $profile in mt1019-*) test_network=yes ;; esac
[ "$test_network" = yes ] || die "the client role against the home router is retired (2026-11-30: the home network is not to be connected on Wi-Fi); give --test-network with a profile of a throwaway or named test network"
case $joins in '' | *[!0-9]*) die "--joins wants a number" ;; esac
for b in "${bssids[@]}"; do
	[[ $b =~ ^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$ ]] || die "an --ap value is not LABEL=BSSID"
done
case $via in nmcli | wpa_cli) ;; *) die "--via is nmcli or wpa_cli" ;; esac
out=${out:-$PWD/measure-$(date +%Y%m%d-%H%M%S)}
mkdir -p -- "$out"

before=$(nm_active_uuid "$iface")
auto_before=$(nmcli -g GENERAL.AUTOCONNECT device show "$iface" 2>/dev/null | head -n1 || true)
kit_journal "do measure $iface ${before:-none}"
restore_nm() {
	# an activation the run started may still be going on after nmcli gave up: take it down first
	puuid=$(nmcli -g connection.uuid connection show id "$profile" 2>/dev/null | head -n1 || true)
	if [ -n "$puuid" ] && [ "$puuid" != "$before" ]; then
		nmcli connection down uuid "$puuid" >/dev/null 2>&1 || true
	fi
	[ -z "$auto_before" ] || nmcli device set "$iface" autoconnect "$auto_before" >/dev/null 2>&1 || true
	say "$(nm_leave_disconnected "$iface" "$before")"
	kit_journal "undo measure $iface ${before:-none}"
}
trap restore_nm EXIT

{
	echo "# measure.sh $(date -u +%FT%TZ), kernel $(uname -r), driver $(iface_driver "$iface"), via $via, $joins joins per AP"
	for m in mt76 mt76_connac_lib mt792x_lib mt7921_common mt7921e mac80211 cfg80211; do
		[ -d "/sys/module/$m" ] && echo "# module $m taint '$(mod_taint "$m")'"
	done
	if [ -e "$KIT_STATE_DIR/modules.state" ]; then echo "# candidate set loaded: $(basename -- "$(head -n1 "$KIT_STATE_DIR/modules.state")")"; fi
	echo "# firmware path '$(cat /sys/module/firmware_class/parameters/path 2>/dev/null)'"
	echo "# firmware running: $(journalctl -k -b -o cat --no-pager | grep -E 'WM Firmware Version: .*Build Time' | tail -n1 | sed 's/.*Build Time: //')"
	python3 -I "$KIT_DIR/nl80211probe.py" wiphy "$iface" 2>&1 | sed 's/^/# /'
	python3 -I "$KIT_DIR/nl80211probe.py" reg 2>&1 | sed 's/^/# /'
} | mask >"$out/context.txt"

# the pinned access points must be in NetworkManager's scan list, or "nmcli connection up ... ap BSSID" fails at
# once with "device not compatible with connection" and the join measures nothing
in_scan() { nmcli -t -f BSSID device wifi list ifname "$iface" 2>/dev/null | tr -d '\\' | grep -qix -- "$1"; }
for i in "${!labels[@]}"; do
	found=no
	for _ in $(seq 1 15); do
		in_scan "${bssids[$i]}" && { found=yes; break; }
		nmcli device wifi rescan ifname "$iface" >/dev/null 2>&1 || true
		sleep 3
	done
	[ "$found" = yes ] || die "the access point ${labels[$i]} is not in a scan after 45 s: check its BSSID and that it is on"
	say "access point ${labels[$i]} is in the scan list"
done
if [ "$via" = wpa_cli ]; then
	# the profile stays up for the whole run (the supplicant holds its network); each join only moves the supplicant
	nmcli --wait "$timeout" connection up id "$profile" ifname "$iface" >/dev/null 2>&1 || die "the profile did not come up"
	sleep 2
fi
start_epoch=$(date +%s)
printf '#id\tband\tstart_us\tend_us\tresult\tnm_ms\n' >"$out/windows.tsv"
: >"$out/chains.txt"
: >"$out/nm.log"
n=0
for i in "${!labels[@]}"; do
	label=${labels[$i]} bssid=${bssids[$i]}
	for j in $(seq 1 "$joins"); do
		n=$((n + 1))
		[ "$via" = wpa_cli ] || nmcli device disconnect "$iface" >/dev/null 2>&1 || true
		sleep 2
		t0=$(mono_us)
		rc=0
		if [ "$via" = nmcli ]; then
			timeout "$((timeout + 5))" nmcli --wait "$timeout" connection up id "$profile" ifname "$iface" ap "$bssid" \
				>>"$out/nm.raw" 2>&1 || rc=$?
		else
			netid=$(wpa_cli -i "$iface" list_networks | awk -F'\t' 'NR > 1 && $4 ~ /CURRENT/ {print $1; exit}')
			netid=${netid:-0}
			wpa_cli -i "$iface" disconnect >/dev/null
			wpa_cli -i "$iface" bssid "$netid" "$bssid" >/dev/null
			wpa_cli -i "$iface" reassociate >/dev/null
			rc=1
			for _ in $(seq 1 $((timeout * 5))); do
				wpa_cli -i "$iface" status | grep -qx 'wpa_state=COMPLETED' && { rc=0; break; }
				sleep 0.2
			done
		fi
		t1=$(mono_us)
		ms=$(((t1 - t0) / 1000))
		result=connected
		[ "$rc" = 0 ] || result=failed
		say "join $n ($label): $result in $ms ms"
		if [ "$rc" = 0 ]; then
			sleep "$hold"
			printf 'join %d (%s): %s\n' "$n" "$label" "$(python3 -I "$KIT_DIR/nl80211probe.py" station "$iface" 2>&1 | head -n1)" |
				mask >>"$out/chains.txt"
		fi
		t2=$(mono_us)
		printf '%d\t%s\t%d\t%d\t%s\t%d\n' "$n" "$label" "$t0" "$t2" "$result" "$ms" >>"$out/windows.tsv"
	done
done
nmcli device disconnect "$iface" >/dev/null 2>&1 || true
mask <"$out/nm.raw" >"$out/nm.log" && rm -f -- "$out/nm.raw"

# the kernel's lines of the run: counted from the raw journal in memory, kept on disk only with addresses masked
klog=$(journalctl -k -o json --no-pager --since "@$start_epoch")
# wpa_supplicant's SME lines carry each attempt's frequency (and the network's name: kept in memory and in a 0600
# file under /run that is removed right after)
supf=$(mktemp /run/mt1019-sup.XXXXXX)
journalctl -u wpa_supplicant -o json --no-pager --since "@$start_epoch" >"$supf" 2>/dev/null || true
printf '%s\n' "$klog" | python3 -I "$KIT_DIR/count_joins.py" --iface "$iface" --windows "$out/windows.tsv" \
	--supplicant "$supf" --attempts "$out/attempts.tsv" >"$out/summary.txt"
rm -f -- "$supf"
journalctl -k -o short-monotonic --no-pager --since "@$start_epoch" | grep -F "$iface" | mask >"$out/kernel.txt" || true
python3 -I - "$out/chains.txt" >>"$out/summary.txt" <<'EOF'
import re, sys, statistics
vals = {}
for line in open(sys.argv[1], encoding="utf-8"):
    m = re.search(r"\((.*?)\): .*?chains avg \[([-\d, ]+)\]", line)
    if m:
        vals.setdefault(m.group(1), []).append([int(x) for x in m.group(2).split(",")])
for band, rows in vals.items():
    cols = list(zip(*rows))
    print("band %s: per-chain average signal over %d joins: %s dBm (median of each chain)" % (
        band, len(rows), ", ".join("chain %d %d" % (i, statistics.median(c)) for i, c in enumerate(cols))))
EOF
say "results in $out"
cat -- "$out/summary.txt"
