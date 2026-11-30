#!/bin/bash
# restore-modules.sh [IFACE]
# Unload the candidate set that swap-modules.sh loaded and load the shipped modules again, as recorded before the swap.
source "$(dirname -- "$0")/lib.sh"
kit_gate
kit_need_root

iface=${1:-}
state="$KIT_STATE_DIR/modules.state"
if [ ! -e "$state" ]; then
	say "no candidate set is loaded (no $state): nothing to restore"
	exit 0
fi
set_dir=$(head -n1 "$state")
mapfile -t mods < <(tail -n +2 "$state" | cut -f1)
mapfile -t before < <(tail -n +2 "$state" | cut -f2)
mapfile -t taint_before < <(tail -n +2 "$state" | cut -f3)

say "restoring the shipped modules in place of $(basename -- "$set_dir")"
for ((i = ${#mods[@]} - 1; i >= 0; i--)); do
	m=${mods[$i]}
	[ -d "/sys/module/$m" ] || continue
	rmmod -- "$m" || die "rmmod $m failed: the set stays loaded, the state file is kept"
done
for i in "${!mods[@]}"; do
	[ "${before[$i]}" = loaded ] || continue
	modprobe -- "${mods[$i]}" || die "modprobe ${mods[$i]} failed"
done
bad=0
for i in "${!mods[@]}"; do
	[ "${before[$i]}" = loaded ] || continue
	t=$(mod_taint "${mods[$i]}")
	if [ "$t" = "${taint_before[$i]}" ]; then
		say "shipped ${mods[$i]} loaded again (taint '${t}', as before the swap)"
	else
		say "${mods[$i]}: taint '$t', before the swap '${taint_before[$i]}'"
		bad=1
	fi
done
[ "$bad" = 0 ] || die "a module came back different from before the swap"
rm -f -- "$state"
kit_journal "undo modules $set_dir"
if [ -n "$iface" ]; then
	for _ in $(seq 1 40); do [ -e "/sys/class/net/$iface" ] && break; sleep 0.5; done
	[ -e "/sys/class/net/$iface" ] && say "$iface is back (driver $(iface_driver "$iface"))" ||
		say "$iface has not appeared after 20 s"
fi
say "restore done"
