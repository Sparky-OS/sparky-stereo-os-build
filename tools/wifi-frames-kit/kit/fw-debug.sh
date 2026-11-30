#!/bin/bash
# fw-debug.sh --iface IF on|off
# The firmware's own log to the host (mt7921 debugfs fw_debug, mt7921/debugfs.c; the driver prints each line of type
# 3 with wiphy_info, mt7921/mcu.c:208-232). On: 1 is written; off: 0. No module load, no restart.
# Undo: "off", or restore-all.sh ("fwdebug PHY" in the journal). Read the lines with journalctl -k; addresses in them
# are masked by trace-joins.sh's kernel.txt when the record runs at the same time.
source "$(dirname -- "$0")/lib.sh"
kit_gate
kit_need_root
iface="" what=""
while [ $# -gt 0 ]; do
	case $1 in
	--iface) iface=$2; shift 2 ;;
	on | off) what=$1; shift ;;
	*) die "unknown argument $1" ;;
	esac
done
[ -n "$iface" ] && [ -n "$what" ] || die "usage: fw-debug.sh --iface IF on|off"
phy=$(cat "/sys/class/net/$iface/phy80211/name" 2>/dev/null) || die "no wiphy for $iface"
mountpoint -q /sys/kernel/debug || mount -t debugfs none /sys/kernel/debug || die "debugfs is not mounted"
f=/sys/kernel/debug/ieee80211/$phy/mt76/fw_debug
[ -e "$f" ] || die "$f does not exist (not an mt7921 card, or debugfs without mt76)"
if [ "$what" = on ]; then
	kit_journal "do fwdebug $phy"
	echo 1 >"$f" || die "writing 1 to $f failed"
	say "firmware log to the host on for $phy (fw-debug.sh --iface $iface off, or restore-all.sh, to stop it)"
else
	echo 0 >"$f" || die "writing 0 to $f failed"
	kit_journal "undo fwdebug $phy"
	say "firmware log to the host off for $phy"
fi
