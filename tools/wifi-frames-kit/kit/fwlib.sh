# shellcheck shell=bash
# Firmware helpers of the row 1019 kit, sourced after lib.sh.
# The card says which firmware it runs in two kernel lines at every driver start (mt76, mt76_connac2_load_patch() and
# mt76_connac2_load_ram()):
#   mt7921e 0000:06:00.0: HW/SW Version: 0x8a108a10, Build Time: 20260724143257a       (the patch, ROM part)
#   mt7921e 0000:06:00.0: WM Firmware Version: ____000000, Build Time: 20260724143402  (the RAM code)
KIT_FW_DRIVER=${KIT_FW_DRIVER:-mt7921e}
fw_klog() { journalctl -k -b -o cat --no-pager "$@"; }

fw_running_build() {
	local which=$1 line
	if [ "$which" = ram ]; then
		line=$(fw_klog | grep -E "^$KIT_FW_DRIVER .*WM Firmware Version: .*Build Time: " | tail -n1 || true)
	else
		line=$(fw_klog | grep -E "^$KIT_FW_DRIVER .*HW/SW Version: .*Build Time: " | tail -n1 || true)
	fi
	[ -n "$line" ] && printf '%s\n' "${line##*Build Time: }" || echo "(not in this boot's log)"
}

# Reload the driver module; the set's own file when a candidate set is loaded, so a firmware test never undoes a
# module test. The journal cursor taken before the reload is kept for fw_check.
fw_reload() {
	local drv=$1 file=""
	FW_CURSOR=$(journalctl -k -n0 --show-cursor --no-pager 2>/dev/null | sed -n 's/^-- cursor: //p')
	if [ -e "$KIT_STATE_DIR/modules.state" ]; then
		file=$(awk -F'\t' -v m="$drv" '$1 == m {print $2}' "$(head -n1 "$KIT_STATE_DIR/modules.state")/MANIFEST")
		[ -n "$file" ] && file="$(head -n1 "$KIT_STATE_DIR/modules.state")/$file"
	fi
	if [ -d "/sys/module/$drv" ]; then rmmod -- "$drv" || return 1; fi
	if [ -n "$file" ]; then
		say "loading the candidate set's $drv again ($file)"
		local opts
		read -r -a opts <<<"$(mod_options "$drv")"
		insmod "$file" "${opts[@]}"
	else
		say "loading the shipped $drv again"
		modprobe -- "$drv"
	fi
}

fw_check() {
	local want_ram=$1 want_patch=${2:-} got_ram="" got_patch="" lines
	for _ in $(seq 1 60); do
		lines=$(journalctl -k -o cat --no-pager ${FW_CURSOR:+--after-cursor="$FW_CURSOR"} 2>/dev/null || true)
		got_ram=$(printf '%s\n' "$lines" | grep -E "^$KIT_FW_DRIVER .*WM Firmware Version: .*Build Time: " | tail -n1 |
			sed 's/.*Build Time: //')
		got_patch=$(printf '%s\n' "$lines" | grep -E "^$KIT_FW_DRIVER .*HW/SW Version: .*Build Time: " | tail -n1 |
			sed 's/.*Build Time: //')
		[ -n "$got_ram" ] && break
		sleep 0.5
	done
	if [ -z "$got_ram" ]; then
		say "no firmware line from $KIT_FW_DRIVER within 30 s of the reload"
		return 1
	fi
	say "firmware now: $got_ram (patch ${got_patch:-?})"
	[ "$got_ram" = "$want_ram" ] || { say "wanted $want_ram, the card runs $got_ram"; return 1; }
	[ -z "$want_patch" ] || [ "$got_patch" = "$want_patch" ] || { say "wanted patch $want_patch, got $got_patch"; return 1; }
	return 0
}
