#!/bin/bash
# restore-all.sh
# Undo every change of the kit that is still in force, newest first, as its journal (/run/mt1019-kit/journal) lists:
#   modules SET         -> restore-modules.sh (the shipped modules again)
#   firmware-path       -> restore-firmware.sh (the runtime firmware path and the firmware as before)
#   ap-test IF UUID LVL -> the test access point deleted, wpa_supplicant's debug level LVL, connection UUID up again
#   measure IF UUID     -> connection UUID on IF up again (or the device's autoconnect on)
# A change undone already (its "undo" line follows its "do" line) is skipped. A restart also undoes the modules and
# the firmware path, since neither is written to disk.
source "$(dirname -- "$0")/lib.sh"
kit_gate
kit_need_root

if [ ! -s "$KIT_JOURNAL" ]; then
	say "the kit's journal is empty or absent ($KIT_JOURNAL): nothing to undo"
	exit 0
fi
mapfile -t pending < <(python3 -I - "$KIT_JOURNAL" <<'EOF'
import sys
open_items = []
for line in open(sys.argv[1], encoding="utf-8"):
    _, _, what = line.rstrip("\n").partition("\t")
    verb, _, item = what.partition(" ")
    if verb == "do":
        open_items.append(item)
    elif verb == "undo" and item in open_items:
        # the newest open copy of the same change is the one undone
        idx = len(open_items) - 1 - open_items[::-1].index(item)
        del open_items[idx]
for item in reversed(open_items):
    print(item)
EOF
)
if [ ${#pending[@]} -eq 0 ]; then
	say "every change of the kit is undone already"
	exit 0
fi
say "changes still in force, newest first:"
printf '  %s\n' "${pending[@]}" | mask
fail=0
for item in "${pending[@]}"; do
	read -r kind a b c <<<"$item"
	case $kind in
	modules) bash "$KIT_DIR/restore-modules.sh" || fail=1 ;;
	card) bash "$KIT_DIR/return-card.sh" || fail=1 ;;
	firmware-path) bash "$KIT_DIR/restore-firmware.sh" || fail=1 ;;
	ap-test)
		nmcli connection down mt1019-test-ap >/dev/null 2>&1 || true
		nmcli connection delete mt1019-test-ap >/dev/null 2>&1 || true
		if [ "$c" != unknown ]; then
			busctl set-property fi.w1.wpa_supplicant1 /fi/w1/wpa_supplicant1 fi.w1.wpa_supplicant1 DebugLevel s "$c" || fail=1
		fi
		if [ "$b" != none ]; then nmcli --wait 60 connection up uuid "$b" ifname "$a" >/dev/null || fail=1; fi
		kit_journal "undo $item"
		say "access point test undone on $a"
		;;
	measure)
		if [ "$b" != none ]; then
			nmcli --wait 60 connection up uuid "$b" ifname "$a" >/dev/null || fail=1
		else
			nmcli device set "$a" autoconnect yes >/dev/null || fail=1
		fi
		kit_journal "undo $item"
		say "measurement's connection state undone on $a"
		;;
	fwdebug)
		f=/sys/kernel/debug/ieee80211/$a/mt76/fw_debug
		if [ -e "$f" ]; then echo 0 >"$f" || fail=1; fi
		kit_journal "undo $item"
		say "firmware log to the host off for $a"
		;;
	probes | trace)
		tfs=""
		for d in /sys/kernel/tracing /sys/kernel/debug/tracing; do [ -e "$d/instances" ] && { tfs=$d; break; }; done
		if [ -z "$tfs" ]; then
			say "tracefs is not mounted: nothing of the trace is left"; kit_journal "undo $item"; continue
		fi
		if [ -d "$tfs/instances/mt1019" ]; then
			echo 0 >"$tfs/instances/mt1019/tracing_on" 2>/dev/null || true
			echo 0 >"$tfs/instances/mt1019/events/enable" 2>/dev/null || true
		fi
		if [ "$kind" = probes ]; then
			for n in $(sed -n 's/^[pr]:mt1019\/\([A-Za-z0-9_]*\) .*/\1/p' "$tfs/kprobe_events"); do
				echo "-:mt1019/$n" >>"$tfs/kprobe_events" || fail=1
			done
			say "mt1019 probe definitions removed"
		else
			if [ -d "$tfs/instances/mt1019" ]; then rmdir -- "$tfs/instances/mt1019" || fail=1; fi
			say "trace instance mt1019 removed"
		fi
		kit_journal "undo $item"
		;;
	*) say "unknown journal entry: $kind (left as it is)"; fail=1 ;;
	esac
done
[ "$fail" = 0 ] || die "some changes could not be undone; see the lines above"
say "all changes of the kit are undone"
