#!/bin/bash
# restore-firmware.sh [IFACE]
# Put the runtime firmware path back to what it was before the kit's first firmware swap, reload the card's driver and
# check that the card runs the firmware it ran before.
source "$(dirname -- "$0")/lib.sh"
kit_gate
kit_need_root
# shellcheck source=fwlib.sh
source "$KIT_DIR/fwlib.sh"

iface=${1:-}
param=/sys/module/firmware_class/parameters/path
state="$KIT_STATE_DIR/firmware.state"
if [ ! -e "$state" ]; then
	say "no firmware swap is recorded (no $state): nothing to restore"
	exit 0
fi
old_path=$(awk -F'\t' '$1 == "path" {print $2}' "$state")
old_ram=$(awk -F'\t' '$1 == "ram_code_build" {print $2}' "$state")
old_patch=$(awk -F'\t' '$1 == "patch_build" {print $2}' "$state")

if [ -n "$old_path" ]; then
	printf '%s' "$old_path" >"$param"
else
	# an empty value is written as one NUL byte: param_set_copystring() keeps the string up to it (kernel/params.c),
	# while a newline would be stored and searched as a folder
	printf '\0' >"$param"
fi
[ "$(cat "$param")" = "$old_path" ] || die "the path reads '$(cat "$param")', expected '$old_path'"
say "firmware path back to '${old_path}'"
fw_reload "$KIT_FW_DRIVER" || die "reloading $KIT_FW_DRIVER failed"
case $old_ram in
"(not in this boot's log)") say "the build before the swap was not in this boot's log: not compared" ;;
*) fw_check "$old_ram" "$old_patch" || die "the card does not run the firmware it ran before the swap" ;;
esac
rm -f -- "$state"
kit_journal "undo firmware-path"
if [ -n "$iface" ]; then
	for _ in $(seq 1 40); do [ -e "/sys/class/net/$iface" ] && break; sleep 0.5; done
	[ -e "/sys/class/net/$iface" ] && say "$iface is back" || say "$iface has not appeared after 20 s"
fi
say "firmware restore done"
