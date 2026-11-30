#!/bin/bash
# swap-firmware.sh FIRMWARE_DIR [IFACE]
# Make the kernel take the card's firmware from FIRMWARE_DIR (its mediatek/ files) through the runtime firmware path,
# /sys/module/firmware_class/parameters/path, which the loader searches before /lib/firmware
# (drivers/base/firmware_loader/main.c, fw_path[]), then reload the card's PCI driver so it loads that firmware.
# Nothing under /lib/firmware changes. restore-firmware.sh puts the path back and reloads the driver again.
# FIRMWARE_DIR holds mediatek/WIFI_RAM_CODE_MT7922_1.bin, mediatek/WIFI_MT7922_patch_mcu_1_1_hdr.bin, FIRMWARE-INFO and
# SHA256SUMS. KIT_FW_DRIVER (default mt7921e) names the module to reload.
source "$(dirname -- "$0")/lib.sh"
kit_gate
kit_need_root

dir=$(cd -- "${1:?usage: swap-firmware.sh FIRMWARE_DIR [IFACE]}" && pwd)
iface=${2:-}
driver=${KIT_FW_DRIVER:-mt7921e}
param=/sys/module/firmware_class/parameters/path
state="$KIT_STATE_DIR/firmware.state"
[ -w "$param" ] || die "$param is not writable"
case $dir in *$'\n'*) die "the folder name holds a newline" ;; esac
[ ${#dir} -lt 255 ] || die "the folder path is longer than the kernel's 255 characters"
(cd -- "$dir" && sha256sum --quiet -c SHA256SUMS) || die "the folder's SHA256SUMS do not verify"
want_ram=$(awk -F'\t' '$1 == "ram_code_build" {print $2}' "$dir/FIRMWARE-INFO")
want_patch=$(awk -F'\t' '$1 == "patch_build" {print $2}' "$dir/FIRMWARE-INFO")
[ -n "$want_ram" ] || die "FIRMWARE-INFO names no ram_code_build"

# shellcheck source=fwlib.sh
source "$KIT_DIR/fwlib.sh"

kit_state_init
if [ ! -e "$state" ]; then
	# Record the path and the build in use before the kit's first firmware change, once: a second swap keeps them.
	{
		printf 'path\t%s\n' "$(cat "$param")"
		printf 'ram_code_build\t%s\n' "$(fw_running_build ram)"
		printf 'patch_build\t%s\n' "$(fw_running_build patch)"
	} >"$state.new"
	mv -- "$state.new" "$state"
	kit_journal "do firmware-path"
fi
say "firmware before: $(awk -F'\t' '$1 == "ram_code_build" {print $2}' "$state") (as recorded before the kit's first swap)"
say "firmware wanted: $want_ram (patch $want_patch) from $(basename -- "$dir")"

printf '%s' "$dir" >"$param"
[ "$(cat "$param")" = "$dir" ] || die "the kernel did not take the path"
fw_reload "$driver" || die "reloading $driver failed"
fw_check "$want_ram" "$want_patch" || die "the card did not load the wanted firmware; restore-firmware.sh puts the shipped one back"
if [ -n "$iface" ]; then
	for _ in $(seq 1 40); do [ -e "/sys/class/net/$iface" ] && break; sleep 0.5; done
	[ -e "/sys/class/net/$iface" ] && say "$iface is back" || say "$iface has not appeared after 20 s"
fi
say "firmware swap done; undo with restore-firmware.sh"
